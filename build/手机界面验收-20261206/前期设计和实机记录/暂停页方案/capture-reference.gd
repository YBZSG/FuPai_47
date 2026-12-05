extends SceneTree

func _initialize() -> void:
	render.call_deferred()

func render() -> void:
	if not OS.get_user_data_dir().contains("FuPai-Release-0.5.2-QA"):
		quit(2)
		return
	var saves := root.get_node("SaveManager")
	saves.set("has_story", true)
	saves.set("village_learned", true)
	saves.set("cleared", 3)
	change_scene_to_file("res://scenes/menu/MainMenu.tscn")
	await scene_changed
	var loader := root.get_node("SceneLoader")
	root.get_node("GameManager").call("play_chapter", 2)
	await loader.scene_revealed
	await create_timer(.30).timeout
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0]
	var error := root.get_texture().get_image().save_png(path)
	print(path, " ", error_string(error))
	quit(0 if error == OK else 1)
