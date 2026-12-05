extends SceneTree

var faults := 0
var output: String

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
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
	var manager := root.get_node("GameManager")
	manager.call("play_chapter", 2)
	await loader.scene_revealed
	var hud = current_scene.get("hud")
	var conductor := root.get_node("Conductor")
	await click(hud._pause_btn)
	check(hud._pause_panel.is_visible_in_tree() and conductor.get("is_paused") and hud._resume_btn.has_focus(), "pause freezes the song and focuses Continue")
	var paper := hud._pause_panel.get_theme_stylebox("panel") as StyleBoxFlat
	check(paper != null and paper.bg_color.is_equal_approx(Color(Color("#f1eee6"), .96)), "pause uses the warm-gray paper palette")
	check(hud._resume_btn.get_theme_stylebox("focus") is StyleBoxTexture, "focus uses the ink stroke")
	await photo("desktop-pause")
	await click(hud._diff_btn)
	var prior_fever := manager.get("auto_fever") as bool
	await click(hud._fever_mode_btn)
	check(conductor.get("is_paused") and manager.get("auto_fever") != prior_fever, "quick settings update while the song stays paused")
	await click(hud._pause_practice)
	check(hud._practice_panel.is_visible_in_tree() and not hud._pause_panel.visible, "practice opens from pause")
	await photo("desktop-practice")
	await key(KEY_ESCAPE)
	check(hud._pause_panel.visible and conductor.get("is_paused"), "Escape closes practice into pause")
	await click(hud._resume_btn)
	check(not hud._pause_panel.visible and not conductor.get("is_paused"), "Continue resumes the stage")
	await click(hud._pause_btn)
	var window := root as Window
	window.size = Vector2i(1280, 576)
	await photo("wide-pause")
	check(root.get_visible_rect().encloses(hud._pause_panel.get_global_rect()), "pause panel fits a 20:9 landscape window")
	print("PAUSE_QA failures=", faults)
	quit(0 if faults == 0 else 1)

func check(ok: bool, name: String) -> void:
	print("PASS " if ok else "FAIL ", name)
	if not ok:
		faults += 1

func click(button: Button) -> void:
	var point := button.get_global_transform_with_canvas() * (button.size * .5)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await process_frame

func key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame

func photo(name: String) -> void:
	await create_timer(.40).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var file := output.path_join(name + ".png")
	check(image.save_png(file) == OK, "capture " + name + " at " + str(image.get_size()))
