extends SceneTree
var out := OS.get_environment("FUPAI_VERIFY_DIR")
var faults := 0
var log_file: FileAccess

func _initialize() -> void:
	log_file = FileAccess.open(out.path_join("package-trace.txt"), FileAccess.WRITE)
	log_file.store_line("init"); log_file.flush()
	review.call_deferred()

func check(ok: bool, msg: String) -> void:
	log_file.store_line(str(ok)+" "+msg); log_file.flush()
	if not ok: faults += 1

func shot(id: String) -> void:
	RenderingServer.force_draw(false)
	var image := root.get_texture().get_image()
	check(image.save_png(out.path_join(id+".png")) == OK, "frame "+id)

func review() -> void:
	var loader := root.get_node("SceneLoader")
	var clock := root.get_node("Conductor")
	var game := root.get_node("GameManager")
	log_file.store_line("boot "+str(current_scene)+" loader "+str(loader)); log_file.flush()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	current_scene.get_node("%Enter").pressed.emit()
	await loader.scene_revealed
	await create_timer(.5).timeout
	check(current_scene.scene_file_path.ends_with("MainMenu.tscn") and loader.standby_music.playing,"boot and home audio")
	await shot("01-home")
	current_scene._process(46.)
	await process_frame
	await process_frame
	await shot("02-idle")
	var wake := InputEventKey.new()
	wake.keycode = KEY_SPACE
	wake.pressed = true
	root.push_input(wake,true)
	current_scene._chapters()
	loader.open(game.EDITOR_SCENE)
	await loader.scene_revealed
	var editor: Node = current_scene
	for i in 6:
		var id: String = ["valley","bridge","stockade","lantern","watergate","beacons"][i]
		editor._load("res://data/charts/"+id+".json")
		var d: Dictionary = editor.document.data
		check(d.song_id == id and load(d.audio_path) is AudioStreamMP3, "packed "+id)
		editor._route_seek(d.notes[-3].time_ms)
		editor._toggle_audio()
		await create_timer(.19).timeout
		check(clock.is_playing and not loader.standby_music.playing, "editor audition "+id)
		editor._toggle_audio()
		if i==4:
			editor._open_route()
			await shot("03-route")
	# Open an actual level at the former missing-glyph phrase, the creek contact and the ferry coda.
	for i in [1,0,4,5]:
		var id: String = ["valley","bridge","stockade","lantern","watergate","beacons"][i]
		editor._load("res://data/charts/"+id+".json")
		var d: Dictionary = editor.document.data
		var at: float = d.bar_starts_ms[5] if i==1 else (d.notes.filter(func(n): return n.get("opponent")=="fan_master")[2].time_ms if i==0 else float(d.phrases[-1].end_ms)-350.)
		editor._route_seek(at)
		editor._preview()
		await loader.scene_revealed
		await process_frame
		var stage: Node = current_scene
		stage.judge_engine.set_process(false)
		clock.seek_to(at)
		await create_timer(.09).timeout
		check(stage._stream.resource_path.ends_with(id+".mp3") and not loader.standby_music.playing, "on-stage "+id)
		if i==1: check(stage._active_phrase==0 and stage._chart_data.phrases[0].name=="沿街寻粮","bridge title")
		if i==5:
			clock.seek_to(stage.terrain.song_at_cue(119940.))
			stage._process(1./60.)
			clock.set_paused(true)
			await process_frame
			await process_frame
			var child: Node = stage._passage.porters[1]
			var skel: Skeleton3D = stage._passage.hero.traveler.skeleton
			var finger := skel.to_global(skel.get_bone_global_pose(skel.find_bone("Middle3.L")).origin)
			var gap := finger.distance_to(child.offered_palm("R"))
			check(gap < .035, "packed finale hand contact %.4f m" % gap)
		await shot("04-"+id)
		game.return_home()
		await loader.scene_revealed
		editor=current_scene
	log_file.store_line("PACKAGED_REVIEW failures="+str(faults)); log_file.flush()
	quit(1 if faults else 0)
