extends SceneTree

func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var boot_path := String(ProjectSettings.get_setting("application/run/main_scene"))
	if change_scene_to_file(boot_path) != OK:
		quit(1)
		return
	await scene_changed
	var wordmark := current_scene.get_node("Title") as TextureRect
	var backdrop := current_scene.get_node("Backdrop/InkRiver") as VideoStreamPlayer
	if not wordmark.texture or not backdrop.stream:
		quit(2)
		return
	print("PASS ", boot_path, " loads its title and animated backdrop")
	var enter := current_scene.get_node("%Enter") as Button
	enter.pressed.emit()
	var loader := root.get_node("SceneLoader")
	await loader.scene_revealed
	if current_scene.scene_file_path != "res://scenes/menu/MainMenu.tscn":
		quit(3)
		return
	print("PASS the standby screen enters the main menu in the default F drive project")
	quit(0)
