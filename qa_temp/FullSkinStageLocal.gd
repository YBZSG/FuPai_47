extends GameStage

var out: String
var sequence := false
var ankle_error := 0.
var ankle_observations := 0
var final_cue: NoteObject
var times := {
	0: [53000., 57000., 61000.],
	1: [19700., 20000., 117750.],
	2: [18800., 84000.],
	3: [32000., 32562.5, 64300.],
	4: [114130., 117850., 119930.],
	5: [117090., 117570., 118670., 119800.],
}

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	GameManager.chapter = int(args[1])
	GameManager.current_chart_path = Campaign.path_for(GameManager.chapter)
	GameManager.practice_phrase = -1
	GameManager.endless = false
	SaveManager.has_story = false
	sequence = args.has("sequence")
	super()
	Conductor.stop_song()
	Conductor.set_process(false)
	judge_engine.set_process(false)
	player.set_process(false)
	set_process(false)
	hud.hide()
	notes_layer.hide()
	for note: NoteObject in _note_nodes.values():
		note.hide()
		note.set_process(false)
		if GameManager.chapter==5 and float(note.note_data["time_ms"])==117500.:
			final_cue=note
	run.call_deferred()

func run() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var chapter := GameManager.chapter
	if sequence:
		var a := 116750. if chapter == 5 else 31850.
		for i in 18: sample(a+(i-18)*1000./60.)
		for i in (202 if chapter==5 else 84):
			var ms := a+i*1000./60.
			sample(ms)
			if is_instance_valid(_passage):
				var child: BridgePorter = _passage.porters[1] if chapter==5 else null
				if child:
					var skeleton := child.clothing.skeleton
					var seam := 0.
					for side in ["L","R"]:
						var bone := skeleton.find_bone("ClothAnkle"+side)
						var shoe := child.rig["Shoe"+side] as MeshInstance3D
						var joint := skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)
						seam = maxf(seam, shoe.global_position.distance_to(joint))
					ankle_error = maxf(ankle_error,seam)
					ankle_observations += 2
			await snap("%d-motion-%03d" % [chapter,i])
	else:
		for ms: float in times[chapter]:
			for i in range(18,-1,-1): sample(ms-i*1000./60.)
			await snap("%d-game-%d" % [chapter,roundi(ms)])
			if chapter==4 and ms>117000.:
				var boatman := _passage.porters[1]
				var focus := boatman.global_position+Vector3.UP*.78
				var lens := _passage.lens
				lens.global_position=focus+boatman.global_basis.orthonormalized()*Vector3(-2.20,.42,-3.11)
				lens.look_at(focus)
				lens.fov=35.
				await snap("boatman-"+str(roundi(ms)))
	if ankle_observations>0: print("CHILD BOOTS ", ankle_observations, " checks, max ", ankle_error, " m")
	print("ON STAGE ",chapter," ",sequence)
	get_tree().quit()

func sample(ms: float) -> void:
	Conductor.song_time_ms=ms
	path_follow.progress=terrain.sample_distance(ms)
	var foot := path_follow.position
	player.set_running_motion(ms,Conductor.get_ms_per_beat(),1.,terrain)
	if GameManager.chapter==5 and ms>=117500.:
		var last := final_cue
		last.note_data["state"]="completed"
		last._grade="perfect"
		last.feedback_ms=117500.
	player._process(1./60.)
	var size := get_viewport_rect().size
	var ground := lerpf(terrain.ground_at(ms),terrain.ground_at(ms+1450.),.4)
	camera.global_position=Vector2(foot.x+size.x*(.5-_get_camera_anchor_x(ms)),ground-size.y*.15+terrain.canopy_camera_offset(ms))
	camera.force_update_scroll()
	var area := Rect2(camera.get_screen_center_position()-size*.5,size)
	if GameManager.chapter == 0:
		creek.set_view(ms,foot,area,player,_sage)
		return
	_passage.set_time(ms,area,foot)
	for note: NoteObject in _note_nodes.values():
		if absf(ms-float(note.note_data["time_ms"]))>1300.: continue
		note.position=note.route_point
		_passage.update_note(note,ms)
	_passage.hero.finish_hero_pose(ms,player)
	if sequence and GameManager.chapter==5:
		var child := _passage.porters[1]
		var focus := child.global_position+Vector3.UP*.57
		var lens := _passage.lens
		lens.global_position=focus+child.global_basis.orthonormalized()*Vector3(2.99,.50,-1.50)
		lens.look_at(focus)
		lens.fov=36.
		_passage.mirror.fov=lens.fov
		var sight := -lens.basis.z
		_passage.mirror.position=Vector3(lens.position.x,-21.2-lens.position.y,lens.position.z)
		_passage.mirror.look_at(_passage.mirror.position+Vector3(sight.x,-sight.y,sight.z))

func snap(key: String) -> void:
	await RenderingServer.frame_post_draw
	assert(get_viewport().get_texture().get_image().save_png(out.path_join(key+".png"))==OK)




