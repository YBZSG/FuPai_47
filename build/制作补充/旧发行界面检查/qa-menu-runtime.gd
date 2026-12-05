extends SceneTree

const BOOT := "res://scenes/loading/Boot.tscn"
const MENU := "res://scenes/menu/MainMenu.tscn"

var faults := 0
var output: String
var mobile: bool
var saves
var loader

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		faults += 1
	print("PASS " if ok else "FAIL ", label)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	mobile = args[0] == "mobile"
	output = args[1]
	_check(OS.has_feature("mobile") == mobile, "actual product feature matches platform under test")
	print("QA user dir: ", OS.get_user_data_dir())
	if not OS.get_user_data_dir().contains("FuPai-Release-0.5.2-QA"):
		push_error("The test requires a separate user directory.")
		quit(2)
		return
	saves = root.get_node("SaveManager")
	loader = root.get_node("SceneLoader")
	saves.has_story = false
	saves.cleared = 0
	var opening: String = ProjectSettings.get_setting("application/run/main_scene")
	_check(opening == BOOT and change_scene_to_file(opening) == OK, "normal project startup opens the title screen")
	if not await _wait_for(BOOT):
		quit(1)
		return
	await create_timer(.65).timeout
	var video := current_scene.get_node("Backdrop/InkRiver") as VideoStreamPlayer
	var t0 := video.stream_position
	_check(video.is_playing() and video.loop, "RAEA video is playing with looping enabled")
	if not mobile:
		await _shot("fupai-startup-check-1")
		await create_timer(2.0).timeout
		await _shot("fupai-startup-check-2")
		_check(video.stream_position > t0 + 1.5, "video playback advances during the title screen")
		_key(KEY_ENTER)
	else:
		await _shot("fupai-mobile-startup")
		await _touch(current_scene.get_node("Enter"), Vector2(.24, .72))
	if not await _wait_for(MENU):
		quit(1)
		return
	var menu = current_scene
	var common := ["新游戏", "继续游戏"]
	var desktop := common + ["见闻录", "节拍校准", "设置", "路径编排器", "退出游戏"]
	_check(_labels(menu) == (common if mobile else desktop), "home contains the expected complete platform-specific entries")
	_check(menu.mobile_menu_button.visible == mobile and menu.sheet.vertical != mobile, "home applies platform-specific direction and menu visibility")
	_check(menu.sheet.get_child(2).disabled and menu.sheet.get_child(1).has_focus(), "fresh profile disables Continue and focuses New Game")
	_check(menu.panel.get_theme_stylebox("panel") is StyleBoxEmpty, "cover menu displays on the bare artwork")
	await _shot("fupai-mobile-menu" if mobile else "fupai-windows-menu")
	if mobile:
		await _touch(menu.mobile_menu_button)
		_check(menu._page_title == "菜单", "tap in the upper-right opens the mobile menu")
		_check(_labels(menu) == ["见闻录", "节拍校准", "设置", "退出游戏", "返回"],
			"all mobile ancillary entries are accessible")
		await _shot("fupai-mobile-options")
		if menu._page_title != "菜单":
			quit(1)
			return
		for entry: String in ["见闻录", "节拍校准", "设置"]:
			await _touch(_button(menu, entry))
			_check(menu._page_title != "菜单", entry + " opens")
			await _touch(menu.get("calibration_exit"))
			_check(menu._page_title == "菜单", entry + " returns to mobile options")
		await _touch(_button(menu, "返回"))
		_check(menu._page_title.is_empty(), "mobile menu returns to the compact entry")
	else:
		_key(KEY_S)
		await process_frame
		_check(menu.sheet.get_child(3).has_focus(), "desktop keyboard focus skips disabled Continue")
		_key(KEY_ENTER)
		await process_frame
		_check(menu._page_title == "见闻录", "desktop Enter opens the focused entry")
		_key(KEY_BACKSPACE)
		await process_frame
		_check(menu._page_title.is_empty() and menu.sheet.get_child(3).has_focus(), "desktop Backspace returns to home and restores focus")

	saves.has_story = true
	menu._home()
	await process_frame
	if mobile:
		await _shot("fupai-mobile-menu-saved")
	await _touch(_button(menu, "继续游戏"))
	_check(menu._page_title == "选择章节", "saved profile can continue to chapter selection")
	await _touch(menu.get("calibration_exit"))
	await _touch(_button(menu, "新游戏"))
	_check(menu._page_title == "另起一卷", "new game with an existing save asks for confirmation")
	await _touch(_button(menu, "保留旧卷"))
	_check(saves.has_story and menu._page_title.is_empty(), "cancel preserves the existing save")
	saves.has_story = false
	menu._home()
	await process_frame
	await _touch(_button(menu, "新游戏"))
	await _wait_for("res://scenes/menu/VillagePrelude.tscn")
	_check(saves.has_story, "fresh New Game creates progress and opens the village tutorial")
	print("DONE failures=", faults)
	quit(0 if faults == 0 else 1)

func _wait_for(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 18000
	while current_scene == null or current_scene.scene_file_path != path or loader.visible:
		if Time.get_ticks_msec() > deadline:
			_check(false, "wait for " + path)
			return false
		await process_frame
	await process_frame
	_check(true, "opened " + path)
	return true

func _labels(menu: Control) -> Array[String]:
	var names: Array[String] = []
	for child: Node in menu.sheet.get_children():
		if child is Button:
			names.append(child.text)
	return names

func _button(menu: Control, text: String) -> Button:
	for child: Node in menu.sheet.get_children():
		if child is Button and child.text == text:
			return child
	assert(false, "missing button " + text)
	return null

func _key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		root.push_input(event, true)

func _touch(control: Control, point := Vector2(.5, .5)) -> void:
	var local := control.get_global_transform_with_canvas() * (control.size * point)
	for pressed: bool in [true, false]:
		if mobile:
			var touch := InputEventScreenTouch.new()
			touch.position = root.get_final_transform() * local
			touch.index = 0
			touch.pressed = pressed
			Input.parse_input_event(touch)
			Input.flush_buffered_events()
		else:
			var click := InputEventMouseButton.new()
			click.position = local
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			root.push_input(click, true)
		await process_frame
	await process_frame

func _shot(name: String) -> void:
	await create_timer(.28).timeout
	await RenderingServer.frame_post_draw
	var screenshot := root.get_texture().get_image()
	var code := screenshot.save_png(output.path_join(name + ".png"))
	_check(code == OK, "capture " + name + " " + str(screenshot.get_size()))

