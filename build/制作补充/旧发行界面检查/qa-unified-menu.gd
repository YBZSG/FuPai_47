extends SceneTree

const MENU := "res://scenes/menu/MainMenu.tscn"
var label: String
var output: String
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	label = args[0]
	output = args[1]
	if not OS.get_user_data_dir().contains("FuPai-Release-0.5.2-QA"):
		quit(2)
		return

	var save := root.get_node("SaveManager")
	var game := root.get_node("GameManager")
	save.set("has_story", true)
	save.set("village_learned", true)
	save.set("cleared", 2)
	game.set("audio_offset_ms", 0.0)
	game.set("auto_fever", true)
	game.set("difficulty", 1)
	game.set("water_quality", 0)

	change_scene_to_file(MENU)
	await frames()
	var menu := current_scene
	var home := menu.get("sheet") as Control
	var fresh := home.get_child(1) as Button
	var resume := home.get_child(2) as Button
	var axis := (fresh.get_global_rect().get_center().x + resume.get_global_rect().get_center().x) * .5
	check(absf(axis - root.get_visible_rect().size.x * .48) < 2.5, "homepage buttons sit on the cover title axis")
	await shot("home")

	await click(resume)
	var chapter_menu := menu.find_child("ChapterMenu", true, false)
	check(chapter_menu != null, "Continue opens the chapter picker")
	var chapter_one := named_button(chapter_menu, "Chapter1")
	var chapter_two := named_button(chapter_menu, "Chapter2")
	var chapter_three := named_button(chapter_menu, "Chapter3")
	var locked := named_button(chapter_menu, "Chapter4")
	var play := named_button(chapter_menu, "Play")
	var replay := named_button(chapter_menu, "Replay")
	var landscape := chapter_menu.find_child("Landscape", true, false) as TextureRect
	check(chapter_menu.get("selected") == 2 and chapter_three.has_focus(), "selects the current chapter on open")
	check(locked.disabled and not chapter_three.disabled and chapter_menu.get("rows").size() == 6, "six chapters show the correct unlock state")
	check(landscape.texture.resource_path.ends_with("stockade_paper.png") and landscape.material is ShaderMaterial, "chapter image uses its art and brush mask")
	check(not replay.is_visible_in_tree(), "replay is hidden for the current uncleared chapter")
	check(root.get_visible_rect().encloses(play.get_global_rect()), "play action is fully inside the window")
	await shot("chapters-current")
	await click(locked)
	check(chapter_menu.get("selected") == 2, "tapping a locked chapter keeps the preview")
	if OS.has_feature("mobile"):
		await click(chapter_one)
	else:
		await press(KEY_UP)
		check(chapter_two.has_focus(), "keyboard moves to the previous chapter")
		await press(KEY_UP)
		check(chapter_one.has_focus(), "keyboard can reach the first chapter")
	check(chapter_menu.get("selected") == 0 and landscape.texture.resource_path.ends_with("bamboo_path.png"),
		"chapter selection updates the masked image")
	check(replay.is_visible_in_tree(), "cleared chapter offers story replay")
	check(root.get_visible_rect().encloses(replay.get_global_rect()), "replay action is fully inside the window")
	await shot("chapters-replay")

	if OS.has_feature("mobile"):
		await click(menu.get("calibration_exit"))
		check(menu.get("_page_title") == "", "touch Back returns to the home screen")
		await click(menu.get("mobile_menu_button"))
	else:
		await press(KEY_BACKSPACE)
		check(menu.get("_page_title") == "" and part(home, "继续游戏").has_focus(), "Back restores Continue focus")

	await click(part(home, "设置"))
	var settings := menu.find_child("Settings", true, false)
	check(settings != null and menu.get("_page_title") == "设置", "opens unified settings")
	var difficulty := named_button(settings, "Difficulty")
	var manual := named_button(settings, "ManualFever")
	var automatic := named_button(settings, "AutoFever")
	var water := named_button(settings, "WaterQuality")
	var calibrate := named_button(settings, "Calibrate")
	var slider := settings.find_child("AudioOffset", true, false) as HSlider
	var offset := settings.find_child("OffsetValue", true, false) as Label
	check(difficulty.has_focus() and difficulty.text.contains("侠士"), "settings uses the saved difficulty")
	await shot("settings")
	await click(difficulty)
	check(game.get("difficulty") == 2 and difficulty.text.contains("斗士"), "difficulty cycles and refreshes its value")
	await click(manual)
	check(not game.get("auto_fever") and manual.button_pressed and not automatic.button_pressed, "manual selection saves the state")
	await click(automatic)
	check(game.get("auto_fever") and automatic.button_pressed and not manual.button_pressed, "automatic selection follows the same toggle")
	await click(water)
	check(game.get("water_quality") != 0 and not water.text.contains("自动"), "water quality setting cycles")
	await click(slider, Vector2(.75, .50))
	check(game.get("audio_offset_ms") >= 85.0 and game.get("audio_offset_ms") <= 120.0 and offset.text.begins_with("+"),
		"touch or mouse sets the audio offset and live label")
	var save_file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://fupai_save.json"))
	check(is_equal_approx(float(save_file["audio_offset_ms"]), game.get("audio_offset_ms")), "offset persists to the isolated save file")

	await click(calibrate)
	check(menu.get("calibration") and menu.get("taps").is_empty(), "calibration opens without recording its button press")
	await shot("calibration")
	await click(menu.get("calibration_exit"))
	check(menu.get("_page_title") == "设置" and not menu.get("calibration"), "fixed Back exits calibration into settings")
	await click(menu.get("calibration_exit"))
	check(menu.get("_page_title") == ("菜单" if OS.has_feature("mobile") else ""), "settings Back returns to the correct platform menu")
	await click(part(home, "见闻录"))
	check(menu.get("_page_title") == "见闻录", "journal uses the same subpage navigation")
	await shot("journal")
	await click(menu.get("calibration_exit"))
	print("Returned from journal: ", menu.get("_page_title"))
	if OS.has_feature("mobile"):
		await click(part(home, "返回"))
	print("Back to home: ", menu.get("_page_title"))
	await click(part(home, "继续游戏"))
	var current_picker := menu.find_child("ChapterMenu", true, false)
	print("Pressing Play in chapter ", current_picker.get("selected"))
	await click(named_button(current_picker, "Play"))
	print("Play input processed")
	if OS.has_feature("mobile"):
		var loader := root.get_node("SceneLoader")
		check(loader.get("_path") == "res://scenes/gameplay/GameStage.tscn" and game.get("chapter") == 2,
			"touch Play requests the selected chapter from the game loader")
		print("MENU_INTEGRATION failures=", failures)
		quit(0 if failures == 0 else 1)
		return
	var countdown := 0
	while (current_scene == menu or root.get_node("SceneLoader").visible) and countdown < 900:
		await process_frame
		countdown += 1
	check(current_scene != menu and game.get("chapter") == 2, "normal Play opens the selected chapter")
	print("MENU_INTEGRATION failures=", failures)
	quit(0 if failures == 0 else 1)

func check(ok: bool, name: String) -> void:
	print("PASS " if ok else "FAIL ", name)
	if not ok:
		failures += 1

func part(parent: Node, text: String) -> Button:
	for child: Node in parent.get_children():
		if child is Button and child.text == text:
			return child
	assert(false, "missing " + text)
	return null

func named_button(parent: Node, node_name: String) -> Button:
	return parent.find_child(node_name, true, false) as Button

func frames() -> void:
	for index in 4:
		await process_frame

func press(code: Key) -> void:
	for down: bool in [true, false]:
		var input := InputEventKey.new()
		input.keycode = code
		input.pressed = down
		root.push_input(input, true)
		await process_frame
	await frames()

func click(target: Control, ratio := Vector2(.5, .5)) -> void:
	var local := target.get_global_transform_with_canvas() * (target.size * ratio)
	for down: bool in [true, false]:
		if OS.has_feature("mobile"):
			var input := InputEventScreenTouch.new()
			input.position = root.get_final_transform() * local
			input.index = 0
			input.pressed = down
			Input.parse_input_event(input)
			Input.flush_buffered_events()
		else:
			var input := InputEventMouseButton.new()
			input.position = local
			input.button_index = MOUSE_BUTTON_LEFT
			input.pressed = down
			root.push_input(input, true)
		await process_frame
	await frames()

func shot(page: String) -> void:
	await create_timer(.27).timeout
	await RenderingServer.frame_post_draw
	var screenshot := root.get_texture().get_image()
	var path := output.path_join(label + "-" + page + ".png")
	check(screenshot.save_png(path) == OK, "captured " + page + " at " + str(screenshot.get_size()))
