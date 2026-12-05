extends SceneTree

func _initialize() -> void:
	call_deferred("_record")

func _record() -> void:
	var startup: String = ProjectSettings.get_setting("application/run/main_scene")
	if change_scene_to_file(startup) != OK:
		push_error("Could not start the normal opening scene")
		quit(1)
		return
	while current_scene == null or current_scene.scene_file_path != startup:
		await process_frame
	await create_timer(8.35).timeout
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = root.get_visible_rect().size * Vector2(.5, .77)
		event.pressed = pressed
		root.push_input(event, true)
	var loader := root.get_node("SceneLoader") as CanvasLayer
	while current_scene == null or current_scene.scene_file_path != "res://scenes/menu/MainMenu.tscn" or loader.visible:
		await process_frame
	print("Recorded opening and the real desktop menu.")
	await create_timer(2.0).timeout
	quit()
