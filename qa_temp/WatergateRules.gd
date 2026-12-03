extends Node

var faults := 0

func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	if not ok: faults += 1

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_user_data_dir().contains("FuPaiWatergate"):
		push_error("Use an isolated FuPaiWatergate QA project for the save migration test.")
		get_tree().quit(2)
		return
	reparent(get_tree().root)
	var old := FileAccess.open(SaveManager.SAVE_PATH,FileAccess.WRITE)
	old.store_string(JSON.stringify({"cleared":6,"difficulty":1,"has_story":true,"best_scores":{"endless":41234,"beacons":101}}))
	old.close()
	SaveManager.load_data()
	check(SaveManager.legacy_endless_score==41234 and SaveManager.get_endless_record("hardcore").is_empty(),"old undated score is kept out of difficulty records")
	check(SaveManager.record_endless_run("standard",19000,14,7,88,"长明",1.2),"first scored run sets a difficulty record")
	SaveManager.record_endless_run("standard",19200,2,8,9,"初守",1.)
	SaveManager.record_endless_run("hardcore",1100,1,2,4,"问津",1.)
	SaveManager.load_data()
	var rec:=SaveManager.get_endless_record("standard")
	check(rec.best_score==19200 and rec.best_boats==14 and rec.best_piers==8 and rec.best_combo==88 and rec.best_rank=="长明","record fields keep independent maxima after reload")
	check(SaveManager.get_endless_record("hardcore").best_boats==1 and SaveManager.get_endless_record("story").is_empty() and SaveManager.legacy_endless_score==41234,"three difficulties and legacy record remain distinct")
	GameManager.endless_mods["lone_blade"]=true
	GameManager.auto_fever=true
	GameManager.play_chapter(5,true)
	while not get_tree().current_scene is EndlessStage: await get_tree().process_frame
	var outer:=get_tree().current_scene as EndlessStage
	var stage:=outer.stage
	var hud:=stage.hud
	var j:=stage.judge_engine
	var berth:=stage._passage.berth
	Conductor.set_process(false)
	Conductor.song_time_ms=0.
	outer._enter_boat(0,5)
	j.set_process(false)
	check(j.shield_used,"lone blade begins with spent shield")
	j.fever_energy=95.
	j._add_fever(5.,0.)
	check(not j.is_fever_active and hud._fever_orb.mouse_filter==Control.MOUSE_FILTER_STOP,"lone blade leaves a clickable manual seal even when saved setting is auto")
	hud.fever_orb_clicked.emit()
	check(j.is_fever_active and j._manual_fever,"manual orb activates fever")
	GameManager.endless_mods["lone_blade"]=false
	j.boat_tier=1; j.score=0; j.combo=0
	j._add_score(1000,1.)
	check(j.score==2160,"manual activation keeps 1.8 and a manual hit at the stern adds 20 percent")
	j._add_score(1000,1.,true)
	check(j.score==3960,"assisted hit receives no last-stand bonus")
	j.is_fever_active=false; j.fever_energy=95.; j.boat_tier=3; j.hp=100.
	j._add_fever(5.,0.)
	GameManager.auto_fever=false
	j.score=0; j._add_score(1000,1.)
	check(j.is_fever_active and j.score==1500,"auto activation keeps 1.5 after a settings change")
	j._update_fever(7000.)
	j.on_boat_departed(0,1,1,0,7000.)
	check(is_equal_approx(j.fever_end_time_ms,12500.),"full-health departure restores 25 energy during active fever")
	j.is_fever_active=false; j.fever_energy=40.; j.hp=65.; j.score=0; j.combo=45
	GameManager.endless_score_mult=1.6
	j.on_boat_departed(0,1,1,0,31500.)
	check(j.hp==75. and j.score==0,"clean mixed-grade boat heals exactly ten")
	j.on_boat_departed(0,0,2,0,31500.)
	check(j.hp==90. and j.score==800,"all-perfect boat heals fifteen and pays 500 times stage multiplier")
	j.on_boat_departed(1,0,3,4,31500.)
	check(j.hp==90. and j.shield_used,"missed boat does not heal and four misses prevent relight")
	j.on_boat_departed(1,0,6,3,31500.)
	check(not j.shield_used,"third boat relights at exactly three group misses")
	j.hp=100.
	j.on_boat_departed(0,1,7,0,31500.)
	check(j.fever_energy==65.,"full health converts to 25 fever")
	GameManager.endless_mods["no_rope"]=true
	j.rope_charges=0; j.score=0
	j.on_harbor_reached(1)
	j.on_boat_departed(0,0,8,0,31500.)
	check(j.rope_charges==0 and j.score==960,"no-rope seal prevents harbor rope resupply and adds 20 percent to the all-perfect boat bonus")
	GameManager.endless_mods["no_rope"]=false
	GameManager.endless_mods["strict_combo"]=true
	j.combo=9; j.max_combo=9
	j._apply_hit(0,GameManager.get_perfect_window_ms()+5.,1000,"note","left","试拍",0.)
	check(j.combo==0 and j.max_combo==9,"strict Good breaks combo without raising the record")
	GameManager.endless_mods["strict_combo"]=false
	GameManager.endless_mods["fade_arrows"]=true
	var note:NoteObject=stage._note_nodes.values()[0]
	check(note._direction_opacity(180.)==0. and note._direction_opacity(245.)>0. and note._direction_opacity(310.)==1.,"arrow is gone 180 ms before contact")
	GameManager.endless_mods["fade_arrows"]=false
	GameManager.endless_auto_fever_scoring=false
	j.is_fever_active=true; j.hp=20.; j.score=0
	for type in ["note","hold","parry"]:
		var raw:Dictionary={"id":97,"type":type,"time_ms":500,"duration_ms":500,"dir":"right","volley_offsets_ms":[0]}
		j.notes.assign([j._build_runtime_note(raw)])
		var goods:=j.good_count
		j._update_notes(800.)
		check(j.score==0 and j.good_count==goods+1 and j.notes[0].state=="completed","late automatic %s protects without points or all-perfect credit"%type)
	j.is_fever_active=false
	j.notes.assign([j._build_runtime_note({"id":95,"type":"hold","time_ms":500,"duration_ms":500,"dir":"up"})])
	j._active_hold_note_id=95
	j.reset_wave_notes([],32000.,0.)
	check(j._active_hold_note_id==-1,"held input owner released at boundary")
	berth.boat_index=0
	berth.pose(31000.,stage._passage)
	var flat_plank:=berth.plank.global_transform.affine_inverse()*berth.children[0].global_position
	check(absf(flat_plank.x)<.36 and absf(flat_plank.z)<.51 and absf(flat_plank.y-.0425)<.035,"child is on the gangplank on the third beat")
	berth.pose(31499.,stage._passage)
	var seated:=berth.hulls[0].to_local(berth.children[0].global_position)
	berth.pose(31998.,stage._passage)
	var outgoing_previous:=berth.hulls[0].global_position
	var incoming_previous:=berth.hulls[1].global_position
	berth.pose(31999.,stage._passage)
	var old_hull:=berth.hulls[0].global_transform
	var new_hull:=berth.hulls[1].global_transform
	var old_child:=berth.children[0].global_position
	berth.boat_index=1
	berth.pose(0.,stage._passage)
	var expected_out:=old_hull.origin*2.-outgoing_previous
	var expected_in:=new_hull.origin*2.-incoming_previous
	check(berth.hulls[0].visible and berth.hulls[1].visible and expected_out.distance_to(berth.hulls[0].global_position)<.0002 and expected_in.distance_to(berth.hulls[1].global_position)<.0002,"both hulls maintain velocity through the music boundary")
	check(absf(seated.z)<.91 and old_child.distance_to(berth.children[0].global_position)<.004,"last passenger stays aboard as the next ship enters")
	for wave: Array in outer.chart_data.waves.values():
		var times:=wave.map(func(n):return int(n.time_ms))
		check(times[0]>=4000 and times.slice(-3)==[30000,30500,31500] and wave[-1].enemy_type=="farewell" and not times.has(31000),"protected introduction, silent third beat, fourth-beat sheathe")
	check(EndlessStage.rank_for_boats(14,true)=="长明" and EndlessStage.rank_for_boats(14,false)=="镇海","fourteen boats require a seal for the highest rank")
	var first_wave:Array[Dictionary]=[]
	first_wave.assign(outer.chart_data.waves.wave_a)
	GameManager.endless_mods["no_rope"]=true
	j.setup(stage.touch_input,first_wave)
	j.boat_tier=1; j.shield_used=true
	for mark:Dictionary in j.notes: mark.state="completed"
	j.notes.back().state="pending"
	Conductor.song_time_ms=31500.
	outer._process(0.)
	check(outer.boats_sent==0,"open final judgement waits for the late input window")
	Conductor.song_time_ms=1.
	outer._enter_boat(1,5)
	check(j.is_defeated and outer.boats_sent==0,"a dropped frame cannot credit a lethal final miss")
	Conductor.stop_song()
	print("DONE failures=",faults)
	get_tree().quit(1 if faults else 0)

