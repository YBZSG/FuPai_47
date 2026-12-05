extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var save := root.get_node("SaveManager")
	save.set("has_story", true)
	save.set("village_learned", true)
	save.set("cleared", 2)
	change_scene_to_file("res://scenes/menu/MainMenu.tscn")
	await process_frame
	await process_frame
	var loader := root.get_node("SceneLoader")
	var game := root.get_node("GameManager")
	game.call("play_chapter", 2)
	print("Direct baseline request without opening the chapter screen")
	var deadline := Time.get_ticks_msec() + 23000
	var last := 0
	while loader.get("visible") and Time.get_ticks_msec() <= deadline:
		var now := Time.get_ticks_msec()
		if now >= last:
			print("Stage loading state: ", current_scene.scene_file_path if current_scene != null else "changing",
				" setup=", loader.get("_pending_setup"), " progress=", loader.get("_progress").value)
			last = now + 3000
		await process_frame
	print("BASELINE_STAGE_COMPLETE=", not loader.get("visible"))
	quit(0 if not loader.get("visible") else 1)
