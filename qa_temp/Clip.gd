extends GameStage

var finger_down := false
var capturing := false
const EXCERPTS := [Vector2(6600,9100), Vector2(31700,34000), Vector2(47200,53600), Vector2(61300,65300), Vector2(79600,82200), Vector2(95700,98200), Vector2(117200,119650)]
var excerpt := 0
var last_tap := -1000.0
var excerpts: Array = EXCERPTS
var music_review := false
var keyboard_review := false
var next_free := 0
var recording_coda := false
var coda_elapsed := 0.
var performance_frames := PackedFloat64Array()
const FREE_BEATS := [900.,1600.,2300.,3000.]
const FREE_KEYS := [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name") == "符拍 (Fupai)":
		get_tree().quit(2)
		return
	if "--half-stride-review" in OS.get_cmdline_user_args():
		GameManager.practice_phrase = 0
		GameManager.practice_rate = .5
	var chapter_slot := OS.get_cmdline_user_args().find("--chapter-film")
	if chapter_slot>=0:
		GameManager.chapter = int(OS.get_cmdline_user_args()[chapter_slot+1])
		GameManager.current_chart_path = Campaign.path_for(GameManager.chapter)
	super()
	keyboard_review = "--keyboard-review" in OS.get_cmdline_user_args() or "--action-keys-review" in OS.get_cmdline_user_args()
	if "--keyboard-review" in OS.get_cmdline_user_args():
		excerpts = [Vector2(300,8200)]
	music_review = "--accompaniment-review" in OS.get_cmdline_user_args()
	if "--painted-creek" in OS.get_cmdline_user_args():
		excerpts = [Vector2(46800,71800)]
	if chapter_slot>=0:
		var opening: float = [0.,31100.,91500.,31000.,90700.,114850.][GameManager.chapter]
		excerpts = [Vector2(opening,opening+4200.)]
		if "--passage-film" in OS.get_cmdline_user_args():
			excerpts=[Vector2(_passage.entrance-450.,_passage.exit_ms+520.)]
		if "--chapter-complete" in OS.get_cmdline_user_args():
			recording_coda=true
			excerpts=[Vector2(0.,INF)]
	if "--gold-review" in OS.get_cmdline_user_args():
		excerpts=[Vector2(94500.,98600.)]
	if "--crossings-review" in OS.get_cmdline_user_args():
		match GameManager.chapter:
			1: excerpts=[Vector2(13250.,17750.)]
			2: excerpts=[Vector2(15600.,20100.),Vector2(40600.,42800.)]
			4: excerpts=[Vector2(59100.,62300.)]
			5: excerpts=[Vector2(73750.,79050.),Vector2(115480.,118850.)]
	if "--cast-review" in OS.get_cmdline_user_args():
		match GameManager.chapter:
			0: excerpts=[Vector2(8150.,9600.),Vector2(52100.,54800.),Vector2(65400.,68700.)]
			1: excerpts=[Vector2(70700.,73300.),Vector2(115850.,119850.)]
			2: excerpts=[Vector2(18180.,20700.),Vector2(83200.,85800.)]
			3: excerpts=[Vector2(31100.,34050.),Vector2(63300.,66000.)]
			4: excerpts=[Vector2(66700.,68700.),Vector2(117850.,119980.)]
			5: excerpts=[Vector2(116100.,119980.)]
	if "--night-orbit-review" in OS.get_cmdline_user_args():
		excerpts=[Vector2(27500.,42500.)]
	if "--night-complete-review" in OS.get_cmdline_user_args():
		excerpts=[Vector2(300.,119650.)]
	if "--bridge-complete-review" in OS.get_cmdline_user_args():
		excerpts=[Vector2(300.,119650.)]
	if "--bridge-performance" in OS.get_cmdline_user_args():
		excerpts=[Vector2(47000.,65000.)]
	if "--stockade-review" in OS.get_cmdline_user_args():
		excerpts=[Vector2(6500.,10000.),Vector2(17500.,21500.),Vector2(36500.,40500.),Vector2(50500.,54500.),Vector2(79500.,84500.),Vector2(95500.,99500.),Vector2(114000.,118000.)]
	if "--depth-review" in OS.get_cmdline_user_args():
		var chapter_excerpts := [Vector2(46500.,65000.),Vector2(66700.,71000.),Vector2(79200.,83200.),Vector2(70700.,75200.),Vector2(47400.,56400.),Vector2(110900.,119650.)]
		excerpts=[chapter_excerpts[GameManager.chapter]]
	if "--style-review" in OS.get_cmdline_user_args():
		excerpts=[Vector2(7300.,9000.),Vector2(31500.,34500.),Vector2(55000.,58000.),Vector2(87000.,90000.),Vector2(117500.,119650.)]
	if "--night-interior-review" in OS.get_cmdline_user_args():
		excerpts=[Vector2(61500.,84500.),Vector2(109500.,119650.)]
	if "--night-footwork-review" in OS.get_cmdline_user_args():
		excerpts=[Vector2(34750.,38000.),Vector2(61750.,65500.),Vector2(79750.,87500.),Vector2(83750.,87500.)]
	if "--night-performance" in OS.get_cmdline_user_args():
		excerpts=[Vector2(62000.,84000.)]
	if "--enemy-review" in OS.get_cmdline_user_args():
		excerpts = [Vector2(5700,9480),Vector2(12610,14300),Vector2(55900,58840),
			Vector2(66100,67400),Vector2(79400,82050),Vector2(117500,119580)]
	if "--valley-cast-review" in OS.get_cmdline_user_args():
		excerpts = [Vector2(5750,9490),Vector2(32500,34500),Vector2(65800,68600),
			Vector2(79400,82050),Vector2(95300,97600),Vector2(117500,119580)]
	if "--strike-review" in OS.get_cmdline_user_args():
		excerpts = [Vector2(560,3200),Vector2(8080,9660),Vector2(33100,35080),Vector2(79650,81750),Vector2(95650,97750)]
	if "--creek-review" in OS.get_cmdline_user_args() or "--creek-performance" in OS.get_cmdline_user_args():
		excerpts = [Vector2(46100,65700)]
	if "--run-review" in OS.get_cmdline_user_args():
		excerpts = [Vector2(300,3300),Vector2(45800,65700)]
	if "--action-keys-review" in OS.get_cmdline_user_args():
		excerpts = [Vector2(300,10500)]
	if "--bank-review" in OS.get_cmdline_user_args():
		excerpts = [Vector2(61800,69500),Vector2(76500,82900)]
	if "--shore-transition-review" in OS.get_cmdline_user_args():
		excerpts = [Vector2(61500,71000)]
	if "--ending-review" in OS.get_cmdline_user_args():
		excerpts=[Vector2(115000.,119970.)]
	if "--push-review" in OS.get_cmdline_user_args():
		excerpts=[Vector2(31200.,34400.)]
	if "--stride-review" in OS.get_cmdline_user_args() or "--half-stride-review" in OS.get_cmdline_user_args():
		excerpts = [Vector2(300,3680)]
	if music_review:
		excerpts = [Vector2(79500,83500),Vector2(79500,83500),Vector2(95500,99500)]
		_sfx_player.volume_db = -80
	if "--choreo-review" in OS.get_cmdline_user_args():
		hud.hide()
		$NotesLayer.hide()
		_combat_ink.hide()
		creek.self_modulate.a = 0.
		RenderingServer.frame_pre_draw.connect(func() -> void:
			creek.water.set_shader_parameter("hit",Vector4(0.,0.,-5.,0.))
		)
		for mesh: MeshInstance3D in creek.view.find_children("*","MeshInstance3D",true,false):
			if mesh.mesh==creek.blade or mesh.mesh==creek.duel.flash_mesh: mesh.hide()
	_start_excerpt()
	capturing = true

func _start_excerpt() -> void:
	_finger(false)
	var start: float = excerpts[excerpt].x
	if music_review: _accompaniment.volume_db = -80 if excerpt==0 else 0
	_reset_notes(start)
	_active_phrase = -1
	Conductor.seek_to(start)
	if "--night-footwork-review" in OS.get_cmdline_user_args() and excerpt==3:
		judge_engine._activate_fever(start)
	last_tap = start - 1000
	camera.position = Vector2(terrain.curve.sample_baked(terrain.sample_distance(start)).x + get_viewport_rect().size.x*(0.5-_get_camera_anchor_x(start)),terrain.ground_at(start)-get_viewport_rect().size.y*.15 + terrain.canopy_camera_offset(start))
	camera.reset_smoothing()

func _finger(pressed: bool) -> void:
	if finger_down == pressed: return
	var ev := InputEventScreenTouch.new()
	ev.index = 1
	ev.position = Vector2(910,785)
	ev.pressed = pressed
	touch_input._unhandled_input(ev)
	finger_down = pressed

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	get_viewport().push_input(event,true)


func _strike(dir: String, ms: float) -> void:
	if keyboard_review:
		var code: Key = TouchInputManager.KEY_DIRECTIONS.find_key(dir)
		_key(code,true)
		_key(code,false)
	else: judge_engine._on_swipe_detected(1,dir,false,ms)


func _finish_recording() -> void:
	set_process(false)
	Conductor.stop_song()
	_sfx_player.stop()
	if _valley: _accompaniment.stop()
	await get_tree().create_timer(.18).timeout
	get_tree().quit()


func _process(delta: float) -> void:
	super(delta)
	if recording_coda and _stage_cleared:
		coda_elapsed+=delta
		if coda_elapsed>=.80:
			print("CAPTURED 1 gameplay excerpts through chapter ",GameManager.chapter+1," clear, score ",judge_engine.score)
			_finish_recording()
		return
	if not capturing or not Conductor.is_playing: return
	var ms := Conductor.song_time_ms
	if "--creek-performance" in OS.get_cmdline_user_args() and ms>=49000. and ms<64000.:
		performance_frames.append(delta*1000.)
	if "--night-performance" in OS.get_cmdline_user_args() and ms>64000.:
		performance_frames.append(delta*1000.)
	if "--bridge-performance" in OS.get_cmdline_user_args() and ms>49000.:
		performance_frames.append(delta*1000.)
	if "--enemy-review" in OS.get_cmdline_user_args() or "--valley-cast-review" in OS.get_cmdline_user_args():
		var enemy_at := _sage.get_global_transform_with_canvas().origin
		if excerpt==0: enemy_at=get_canvas_transform()*terrain.archer_perch(9000.)
		if excerpt==1: enemy_at=player.get_global_transform_with_canvas().origin+Vector2(50,0)
		if excerpt==2 and "--enemy-review" in OS.get_cmdline_user_args(): enemy_at=get_canvas_transform()*(creek.area.position+creek.camera.unproject_position(creek.duel.body.global_position)/Vector2(creek.view.size)*creek.area.size)
		print("ENEMY_FRAME ",Engine.get_frames_drawn()," ",int(ms)," ",roundi(enemy_at.x)," ",roundi(enemy_at.y))
	if "--keyboard-review" in OS.get_cmdline_user_args() and next_free<FREE_KEYS.size() and ms>=FREE_BEATS[next_free]:
		_key(FREE_KEYS[next_free],true)
		_key(FREE_KEYS[next_free],false)
		print("CUT_KEY ",next_free," frame=",Engine.get_frames_drawn()," song=",ms)
		next_free+=1
	if ms >= excerpts[excerpt].y:
		excerpt += 1
		if excerpt == excerpts.size():
			if not performance_frames.is_empty():
				var total := 0.
				for elapsed: float in performance_frames: total+=elapsed
				performance_frames.sort()
				print("CHAPTER_PERFORMANCE samples=",performance_frames.size()," mean_fps=",performance_frames.size()*1000./total," p95_ms=",performance_frames[int(performance_frames.size()*.95)]," max_ms=",performance_frames[-1])
			print("CAPTURED ", excerpts.size(), " gameplay excerpts")
			_finish_recording()
			capturing = false
		else:
			_start_excerpt()
		return
	for n: Dictionary in judge_engine.notes:
		if n["state"] in ["completed","missed"]: continue
		var t := float(n["time_ms"])
		if GameManager.chapter==2 and t==41500. and "--crossings-review" in OS.get_cmdline_user_args():
			continue
		if n["type"] == "parry" and ms >= t-250 and ms <= t+float(n["duration_ms"]):
			if keyboard_review:
				if not touch_input.is_pointer_down(-KEY_SPACE): _key(KEY_SPACE,true)
			else: _finger(true)
			return
		if t>ms: continue
		if not music_review and t==50000 and ms < t+GameManager.get_perfect_window_ms()+18: continue
		if n["type"] == "slash":
			for hit: Dictionary in n["sub_hits"]:
				if hit["state"] == "pending" and ms >= float(hit["time_ms"]):
					_strike(hit["dir"],ms)
					break
			return
		if n["type"] == "frenzy":
			var tap := ms-last_tap>=105.0
			var offsets: Array = n["roll_offsets_ms"]
			if not offsets.is_empty():
				tap = false
				for slot in range(offsets.size()):
					var age := ms-t-float(offsets[slot])
					if age >= 0 and age < 48 and not n["roll_played"].has(slot):
						tap = true
						break
			if tap:
				_finger(true)
				_finger(false)
				last_tap = ms
			return
		if n["type"] == "hold":
			_finger(true)
			if n["state"]=="pending":
				judge_engine._on_swipe_detected(1,n["dir"],false,ms)
			elif ms >= t + float(n["duration_ms"])-8:
				judge_engine._on_swipe_detected(1,n["end_note_dir"],true,ms)
				_finger(false)
			return
		if n["type"]=="note":
			_finger(false)
			_strike(n["dir"],ms)
	if keyboard_review and touch_input.is_pointer_down(-KEY_SPACE): _key(KEY_SPACE,false)
	_finger(false)
