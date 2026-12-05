extends SceneTree

const HOME := "res://scenes/menu/MainMenu.tscn"
const BOOT := "res://scenes/loading/Boot.tscn"

var failed := 0
var output: String
var prefix: String

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_user_data_dir().contains("FuPai-UI-QA-profile"):
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	output = args[0]
	prefix = args[1]
	await process_frame
	var saves = root.get_node("SaveManager")
	var manager = root.get_node("GameManager")
	var loader = root.get_node("SceneLoader")
	var conductor = root.get_node("Conductor")
	if args.size() > 2 and args[2] == "menu":
		saves.has_story = false
		change_scene_to_file(BOOT)
		await scene_changed
		await shot("boot-reference", .15)
		var menu = (load(HOME) as PackedScene).instantiate()
		menu.mobile = true
		change_scene_to_node(menu)
		await scene_changed
		await create_timer(.12).timeout
		var ring: Node2D = menu._mobile_title_ring
		var stroke := ring.get_child(0) as Sprite2D
		var buttons: Array = menu.sheet.get_children().filter(func(child: Node) -> bool: return child is Button)
		var button_center := ((buttons[0] as Button).get_global_rect().get_center().x + (buttons[1] as Button).get_global_rect().get_center().x) * .5
		var viewport := root.get_visible_rect()
		check(absf(ring.position.x - viewport.get_center().x) < 1.0, "wordmark and ring share the viewport center")
		print("Layout viewport=" , viewport, " ring=", ring.position, " button_a=", (buttons[0] as Button).get_global_rect(), " button_b=", (buttons[1] as Button).get_global_rect())
		check(absf(ring.position.x - button_center) < 1.0, "the two buttons share the wordmark axis")
		check(is_equal_approx(ring.scale.x, ring.scale.y), "the ink ring scales as a circle")
		var radius := ring.scale.x * stroke.texture.get_width() * .5
		check(ring.position.y - radius > 0 and ring.position.y + radius < (buttons[0] as Button).get_global_rect().position.y,
			"the full ring fits between the top edge and actions")
		check(ring.get_index() < menu._mobile_wordmark.get_index(), "the static wordmark is in front of the rotating ink")
		var previous := stroke.rotation
		var largest_step := 0.0
		var looped := false
		for frame in 491:
			await process_frame
			largest_step = maxf(largest_step, absf(angle_difference(previous, stroke.rotation)))
			looped = looped or absf(stroke.rotation - previous) > PI
			previous = stroke.rotation
			if frame in [4, 128, 248, 480]:
				await shot("menu-spin-%d" % frame)
		print("Rotation looped=", looped, " largest_step=", largest_step)
		check(looped and largest_step < .05, "the 8-second rotation loops continuously")
		await click(menu.mobile_menu_button)
		check(menu._page_title == "菜单" and not ring.visible, "the upper right button opens the mobile options")
		await shot("mobile-options", .15)
		var go_back := menu.sheet.get_child(-1) as Button
		await click(go_back)
		check(ring.visible and menu._page_title.is_empty(), "returning to the homepage restores the ring")
		saves.has_story = true
		menu.call("_home")
		await shot("menu-with-save", .14)
		await click(menu.sheet.get_child(2) as Button)
		check(menu._page_title == "选择章节" and not ring.visible, "Continue opens chapter selection")
		quit(failed)
		return

	saves.has_story = true
	saves.village_learned = true
	saves.cleared = 2
	saves.seen_cutscenes = {"ch2_stockade_intro": true}
	manager.difficulty = 0
	change_scene_to_file(HOME)
	await scene_changed
	manager.play_chapter(2)
	await loader.scene_revealed
	var stage = current_scene
	var hud = stage.get("hud")
	stage.judge_engine.hp = 1.0
	stage.judge_engine.shield_used = true
	if not await until(func() -> bool: return stage.judge_engine.is_defeated, 7.0):
		quit(1)
		return
	check(not conductor.is_playing and stage.terrain.visible, "an actual missed beat triggers defeat with the terrain still visible")
	await shot("defeat-fall", .30)
	if not await until(func() -> bool: return hud._modal_panel.visible, 2.5):
		quit(1)
		return
	await shot("defeat-dissolve", .14)
	await shot("defeat-final", .34)
	var landscape := hud.get_node("RootControl/DefeatLandscape") as TextureRect
	check(landscape.texture.resource_path.ends_with("stockade_paper.png") and is_equal_approx(landscape.modulate.a, 1.0),
		"the result dissolves into the current chapter illustration")
	check(hud._modal_title.text == "力竭败退" and hud._modal_body.text == "木栅听风", "the result identifies its chapter")
	check(root.gui_get_focus_owner() == hud._retry_btn, "retry has keyboard focus")
	var last_end := -1.0
	for action: Button in [hud._retry_btn, hud._modal_practice_btn, hud._result_home]:
		var bounds := action.get_global_rect()
		check(bounds.position.y > last_end and root.get_visible_rect().encloses(bounds), "%s is separated and on screen" % action.text)
		last_end = bounds.end.y
	await click(hud._modal_practice_btn)
	check(hud._practice_panel.visible, "the practice button opens phrase selection")
	await key(KEY_ESCAPE)
	check(hud._modal_panel.visible and root.gui_get_focus_owner() == hud._modal_practice_btn, "returning from practice restores the result and focus")
	await click(hud._retry_btn)
	await loader.scene_revealed
	check(current_scene != stage and conductor.is_playing, "retry starts a fresh performance")
	var retry = current_scene
	retry.judge_engine.hp = 1.0
	retry.judge_engine.shield_used = true
	if not await until(func() -> bool: return retry.hud._modal_panel.visible, 9.0):
		quit(1)
		return
	await click(retry.hud._result_home)
	await loader.scene_revealed
	check(current_scene.scene_file_path == HOME, "return to the scroll opens the main menu")
	quit(failed)

func until(condition: Callable, seconds: float) -> bool:
	var seconds_left := seconds
	while not condition.call() and seconds_left > 0.0:
		await process_frame
		seconds_left -= root.get_process_delta_time()
	var success := bool(condition.call())
	check(success, "transition completed in %.1f seconds" % seconds)
	return success

func shot(name: String, delay: float = 0.0) -> void:
	if delay > 0.0:
		await create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(output.path_join(prefix + "-" + name + ".png")) == OK, "captured " + name)

func click(control: Control) -> void:
	var point := control.get_global_transform_with_canvas() * (control.size * .5)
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

func check(success: bool, message: String) -> void:
	print("PASS " if success else "FAIL ", message)
	if not success:
		failed += 1
