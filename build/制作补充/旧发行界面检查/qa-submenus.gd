extends SceneTree

const MENU := "res://scenes/menu/MainMenu.tscn"
var output: String
var platform: String
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	platform = args[0]
	output = args[1]
	if not OS.get_user_data_dir().contains("FuPai-Release-0.5.2-QA"):
		quit(2)
		return
	var saves := root.get_node("SaveManager")
	saves.set("has_story", true)
	saves.set("cleared", 6)
	change_scene_to_file(MENU)
	await process_frame
	await process_frame
	var menu := current_scene
	var start := button(menu, "新游戏")
	var resume := button(menu, "继续游戏")
	if OS.has_feature("mobile"):
		var center := (start.get_global_rect().get_center().x + resume.get_global_rect().get_center().x) * 0.5
		var title_axis: float = menu.size.x * .48
		check(absf(center - title_axis) < 2.0, "mobile action midpoint %.2f equals title axis %.2f" % [center, title_axis])
	await shot("home")
	await click(resume)
	check(menu.get("_page_title") == "选择章节", "Continue opens chapter selection")
	check(menu.get("sheet").get_child_count() == 8, "completed playthrough offers all six chapters")
	await shot("chapters")
	await click(menu.get("sheet").get_child(6))
	await shot("chapter-detail")
	await click(button(menu, "返回选章"))
	await click(button(menu, "返回"))
	if OS.has_feature("mobile"):
		await click(menu.get("mobile_menu_button"))
	await click(button(menu, "设置"))
	check(menu.get("_page_title") == "演奏设置", "settings entry opens performance settings")
	await shot("settings")
	print("MENU_CAPTURE failures=", failures)
	quit(0 if failures == 0 else 1)

func check(ok: bool, name: String) -> void:
	print("PASS " if ok else "FAIL ", name)
	if not ok:
		failures += 1

func button(menu: Node, label: String) -> Button:
	for child: Node in menu.get("sheet").get_children():
		if child is Button and child.text == label:
			return child
	assert(false, "missing menu button: " + label)
	return null

func click(target: Control) -> void:
	var local := target.get_global_transform_with_canvas() * (target.size * .5)
	for pressed: bool in [true, false]:
		if OS.has_feature("mobile"):
			var input := InputEventScreenTouch.new()
			input.position = root.get_final_transform() * local
			input.index = 0
			input.pressed = pressed
			Input.parse_input_event(input)
			Input.flush_buffered_events()
		else:
			var input := InputEventMouseButton.new()
			input.position = local
			input.button_index = MOUSE_BUTTON_LEFT
			input.pressed = pressed
			root.push_input(input, true)
		await process_frame
	await process_frame

func shot(page: String) -> void:
	await create_timer(.47).timeout
	await RenderingServer.frame_post_draw
	var screenshot := root.get_texture().get_image()
	var path := output.path_join(platform + "-" + page + ".png")
	check(screenshot.save_png(path) == OK, path + " " + str(screenshot.get_size()))
