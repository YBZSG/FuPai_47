extends SceneTree
var out_dir: String
var stage
var clock
var passage
var events := []
var errors := 0
var actor_ids := {}
var pairing_ok := false

func _initialize() -> void:
	run.call_deferred()

func fail(detail: String) -> void:
	errors+=1
	push_error(detail)

func run() -> void:
	out_dir=OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var manager=root.get_node("GameManager")
	clock=root.get_node("Conductor")
	change_scene_to_file("res://scenes/loading/Boot.tscn")
	await scene_changed
	manager.play_chapter(2,false,false)
	for tick in 1600:
		await process_frame
		if current_scene and current_scene.scene_file_path=="res://scenes/gameplay/GameStage.tscn" and clock.is_playing: break
	stage=current_scene
	if not stage or stage.scene_file_path!="res://scenes/gameplay/GameStage.tscn" or not clock.is_playing:
		fail("Chapter 3 did not enter gameplay")
		quit(1)
		return
	passage=stage._passage
	stage.set_process(false)
	stage.judge_engine.set_process(false)
	clock.set_process(false)
	clock._audio_player.stream_paused=true
	print("STOCKADE shots ",passage.depth_shots)
	for phase in [["paper",3800.,4450.],["guard",17400.,18400.],["volley",39300.,41300.],["chief",83500.,84500.],["chiefpaper",100550.,101620.]]:
		await scan(phase[0],phase[1],phase[2])
	var found := false
	for shot in passage.depth_shots:
		if found: break
		var a: float=shot.x
		var b: float=shot.y
		for id in stage._note_nodes:
			var data: Dictionary=stage._note_nodes[id].note_data
			var contact: float=data.time_ms
			if data.type!="note" or data.enemy_type=="elite":continue
			if contact < lerpf(a,b,.83) or contact>lerpf(a,b,.67)+850.:continue
			await scan("turn",lerpf(a,b,.51)-30.,lerpf(a,b,.91)+60.,int(id),a,b)
			found=true
			break
	if not found:
		# A full chart is required to choose a shared note after the seeks above.
		stage._reset_notes(0.)
		for shot in passage.depth_shots:
			if found:break
			for id in stage._note_nodes:
				var d: Dictionary=stage._note_nodes[id].note_data
				if d.type!="note" or d.enemy_type=="elite":continue
				if d.time_ms<lerpf(shot.x,shot.y,.83) or d.time_ms>lerpf(shot.x,shot.y,.67)+850.:continue
				await scan("turn",lerpf(shot.x,shot.y,.51)-30.,lerpf(shot.x,shot.y,.91)+60.,int(id),shot.x,shot.y)
				found=true
				break
	if not found:fail("No guard note found across a real depth reveal")
	var f=FileAccess.open(out_dir+"/fight.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(events,"\t"));f.close()
	print("FIGHT_DONE samples=",events.size()," errors=",errors)
	quit(1 if errors else 0)

func scan(label:String,from_ms:float,to_ms:float,target:=-1,reveal_a:=0.,reveal_b:=0.) -> void:
	stage._reset_notes(maxf(0.,from_ms-1800.))
	stage._active_phrase=-1
	clock.seek_to(from_ms)
	clock._audio_player.stream_paused=true
	var viewport: Vector2=stage.get_viewport_rect().size
	stage.camera.position=Vector2(stage.terrain.curve.sample_baked(stage.terrain.sample_distance(from_ms)).x+viewport.x*(.5-stage._get_camera_anchor_x(from_ms)),stage.terrain.ground_at(from_ms)-viewport.y*.15)
	stage.camera.reset_smoothing()
	await process_frame
	var saved={}
	for i in ceili((to_ms-from_ms)*60./1000.)+1:
		var ms:=from_ms+i*1000./60.
		clock.song_time_ms=ms
		stage._process(1./60.)
		stage.camera.force_update_scroll()
		var id=target
		if label=="paper": id=1
		if label=="guard": id=17
		if label=="chief": id=105
		if label=="chiefpaper":id=124
		if label=="volley":id=48 if ms<40180. else 49
		var n=stage._note_nodes[id]
		var actor=passage.opponents[int(passage._cast_anchor(n).note_data.id)]
		if label=="volley" and stage._note_nodes.has(48) and stage._note_nodes.has(49):
			if actor.stockade_guard or actor.form!="thrower":fail("Paired volley and body have wrong cast")
			if n.fighter.painted and n.fighter.paper_role!="thrower":fail("Paired volley and body changed costume")
		if label in ["paper","guard","turn"] and not actor.stockade_guard:fail("Guard cast lost at "+str(ms))
		if label in ["chief","chiefpaper"] and (actor.stockade_guard or actor.form!="captain"):fail("Elite lost chief cast")
		var shots: Array=[]
		match label:
			"paper":shots=[3933.,4117.,4233.,4250.,4317.]
			"guard":shots=[17667.,17983.,18000.,18100.]
			"chief":shots=[83667.,83983.,84000.]
			"chiefpaper":shots=[101283.,101483.,101500.]
			"volley":shots=[39733.,40267.,40983.]
			"turn":shots=[lerpf(reveal_a,reveal_b,.53),lerpf(reveal_a,reveal_b,.65),lerpf(reveal_a,reveal_b,.71),lerpf(reveal_a,reveal_b,.85)]
		for k in shots.size():
			if ms<shots[k] or saved.has(k):continue
			saved[k]=true
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var tag="%s-%d"%[label,roundi(ms)]
			var img:=root.get_texture().get_image()
			var p:Vector2=passage.project_point(actor.position)
			var pos:Vector2=stage.get_canvas_transform()*p*Vector2(img.get_size())/viewport
			var height:float=passage.project_point(actor.position+Vector3.UP).distance_to(p)*img.get_height()/viewport.y
			var event={"tag":tag,"id":id,"actor_id":actor.get_instance_id(),"actor":actor.form,"guard":actor.stockade_guard,"paper":n.fighter.paper_role,"painted":n.fighter.painted,"visible":actor.visible,"mix":passage.cast_mix,"time":ms,"foot":[pos.x,pos.y],"px_per_m":height,"state":n.note_data.state,"cell":roundi(n.fighter.stroke_frame(ms))}
			events.append(event)
			if n.fighter.painted and n.fighter.paper_role!=("stockade_guard" if actor.stockade_guard else actor.form):fail("Mismatched paper sheet "+tag)
			if img.save_png(out_dir+"/"+tag+".png")!=OK:fail("Screenshot "+tag)
			print("FRAME ",JSON.stringify(event))
		if n.note_data.type=="note" and absf(ms-float(n.note_data.time_ms))<8.34 and n.note_data.state=="pending":
			stage.judge_engine._on_swipe_detected(1,str(n.note_data.dir),false,ms)
		stage.judge_engine._process(1./60.)
