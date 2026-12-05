extends SceneTree

var output: String

func _initialize() -> void:
	capture.call_deferred()

func capture() -> void:
	if not OS.get_user_data_dir().contains("FuPai-Release-0.5.2-QA"):
		quit(2)
		return
	output = OS.get_cmdline_user_args()[0]
	var saves := root.get_node("SaveManager")
	saves.set("has_story", true)
	saves.set("village_learned", true)
	saves.set("cleared", 3)
	change_scene_to_file("res://scenes/menu/MainMenu.tscn")
	await scene_changed
	var loader := root.get_node("SceneLoader")
	root.get_node("GameManager").call("play_chapter", 2)
	await loader.scene_revealed
	var hud = current_scene.get("hud")
	hud.show_clear_modal(82740, 96, 126, 17, 0)
	hud.show_reward(true, 2)
	await create_timer(.38).timeout
	await shot("stockade-result-closed")
	var chest: Control = hud._casket
	var point := chest.get_global_transform_with_canvas() * (chest.size * .5)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await create_timer(1.13).timeout
	await shot("stockade-result-opening")
	await create_timer(1.45).timeout
	await shot("stockade-result-reward")
	quit()

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := output.path_join(name + ".png")
	var err := root.get_texture().get_image().save_png(path)
	print(path, " ", error_string(err))
