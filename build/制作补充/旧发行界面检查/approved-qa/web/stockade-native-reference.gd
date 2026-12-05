extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_user_data_dir().contains("FuPai-Release-0.5.2-QA"):
		push_error("Visual comparison requires an isolated profile.")
		quit(2)
		return
	var manager = root.get_node("GameManager")
	var saves = root.get_node("SaveManager")
	var conductor = root.get_node("Conductor")
	var loader = root.get_node("SceneLoader")
	saves.has_story = true
	saves.village_learned = true
	saves.cleared = 2
	saves.seen_cutscenes = {"ch2_stockade_intro": true}
	manager.difficulty = 0
	change_scene_to_file("res://scenes/menu/MainMenu.tscn")
	await scene_changed
	manager.play_chapter(2)
	await loader.scene_revealed
	current_scene.judge_engine.set_process(false)
	for frame in [[31000.0, "turning"], [35500.0, "depth"], [84260.0, "duel"]]:
		conductor.seek_to(frame[0])
		await create_timer(.26).timeout
		await RenderingServer.frame_post_draw
		var path := "H:/FuPai-Release-0.5.2/approved-qa/web/stockade-native-%s.png" % frame[1]
		var status := root.get_texture().get_image().save_png(path)
		print(path, " ", status, " at ", conductor.song_time_ms)
	quit()
