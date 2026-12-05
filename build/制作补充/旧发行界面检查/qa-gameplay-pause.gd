extends SceneTree

func _initialize() -> void:
	capture.call_deferred()

func capture() -> void:
	var saves := root.get_node("SaveManager")
	saves.set("has_story", true)
	saves.set("village_learned", true)
	saves.set("cleared", 2)
	change_scene_to_file("res://scenes/menu/MainMenu.tscn")
	await scene_changed
	var loader := root.get_node("SceneLoader")
	root.get_node("GameManager").call("play_chapter", 1)
	await loader.scene_revealed
	var pause_button: Button = current_scene.get("hud").get("_pause_btn")
	var point := pause_button.get_global_transform_with_canvas() * (pause_button.size * .5)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await create_timer(.38).timeout
	var paused := current_scene.get("hud").get("_pause_panel") as Control
	if not paused.is_visible_in_tree():
		push_error("Gameplay pause menu did not open")
		quit(1)
		return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0]
	var err := root.get_texture().get_image().save_png(path)
	print("Gameplay pause menu: ", path, " ", error_string(err))
	quit(0 if err == OK else 1)
