extends SceneTree

var failures := 0
var output: String
var skip_opening: bool


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if not OS.get_user_data_dir().contains("FuPai-Release-0.5.2-QA"):
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	output = args[0]
	skip_opening = args[1] == "skip"
	var saves := root.get_node("SaveManager")
	var manager := root.get_node("GameManager")
	var conductor := root.get_node("Conductor")
	saves.set("has_story", true)
	saves.set("village_learned", true)
	saves.set("cleared", 2)
	saves.set("seen_cutscenes", {"ch2_stockade_intro": true})
	manager.set("difficulty", 1)
	manager.set("auto_fever", true)
	manager.set("water_quality", 0)
	manager.set("audio_offset_ms", 0.0)
	change_scene_to_file("res://scenes/menu/MainMenu.tscn")
	await scene_changed

	var loader := root.get_node("SceneLoader")
	manager.call("play_chapter", 2)
	await loader.scene_revealed
	var stage := current_scene
	var hud = stage.get("hud")
	check(conductor.is_playing and stage._outro_id == "ch2_stockade_outro", "first-clear fixture loads the actual third chapter")
	await click(hud._pause_btn)
	check(hud._pause_panel.visible and conductor.is_paused and hud._resume_btn.has_focus(), "pause freezes the song and focuses Continue")
	check((hud._curtain.material as ShaderMaterial).shader.resource_path.ends_with("StagePaper.gdshader"),
		"pause draws the continuous stage wash")
	var main_action: Control = hud._resume_btn
	var stage_bounds := root.get_visible_rect()
	check(main_action.get_global_rect().end.x < stage_bounds.size.x * .30, "pause action stays within the left column")
	check(stage_bounds.encloses(main_action.get_global_rect()), "pause action stays on-screen")
	var stopped_at: float = conductor.song_time_ms
	await shot("pause", .38)
	check(is_equal_approx(stopped_at, conductor.song_time_ms), "transport stays frozen while pause is shown")

	await tap(KEY_DOWN)
	check(get_viewport_focus() != main_action, "pause controls can be reached from the keyboard")
	await click(hud._diff_btn)
	check(int(manager.difficulty) == 2, "difficulty adjusts in pause")
	await click(hud._fever_mode_btn)
	check(not manager.auto_fever and hud._fever_mode_btn.text == "手动", "pause updates the selected skill mode")
	await click(hud._pause_practice)
	check(hud._practice_panel.visible and not hud._pause_panel.visible, "phrase practice opens inside the same pause layout")
	await shot("practice", .30)
	await tap(KEY_ESCAPE)
	check(hud._pause_panel.visible and conductor.is_paused, "return from practice stays paused")
	await click(hud._resume_btn)
	check(not hud._pause_panel.visible and not conductor.is_paused, "Continue resumes the real stage")

	# Seed the score in the isolated profile and seek the soundtrack to its natural end.
	stage.judge_engine.set_process(false)
	stage.judge_engine.score = 82740
	stage.judge_engine.max_combo = 96
	stage.judge_engine.perfect_count = 126
	stage.judge_engine.good_count = 17
	conductor.call("seek_to", 118850.0)
	if not await wait_until(func() -> bool: return stage._stage_cleared, 8000):
		quit(1)
		return
	check(hud._modal_panel.visible and hud._casket.visible and saves.cleared == 3, "the normal song finish grants the seal")
	check(hud._open_casket_btn.visible and hud._open_casket_btn.has_focus() and not hud._next.visible,
		"the closed casket is the focused first-clear action")
	var casket_rect: Rect2 = hud._casket.get_global_rect()
	check(stage_bounds.encloses(casket_rect), "the whole animation bounds stay on-screen")
	await shot("casket-closed", .34)

	if skip_opening:
		await click(hud._casket)
	else:
		await tap(KEY_ENTER)
	check(hud._casket.screening and hud._casket.disabled and not hud._open_casket_btn.visible,
		"the opening is entered once by the normal focus or click")
	await shot("casket-lid", .56)
	check(hud._casket.opened > .25 and hud._casket.opened < .78, "the original lid passes through a visible intermediate frame")
	check(float(hud._paper_mist.get_shader_parameter("reward_light")) > .0, "the reflected warm light fades in with the lid")
	if skip_opening:
		await tap(KEY_BACKSPACE)
	else:
		await shot("casket-seal", .66)
		check(hud._casket.opened >= .70 and hud._casket.screening, "the seal is revealed before navigation")
	if not await wait_until(func() -> bool: return stage.story != null and not hud.visible, 10000):
		quit(1)
		return
	check(not hud._casket.screening and is_equal_approx(hud._casket.opened, 1.0), "the reveal completes at the original story handoff")
	await create_timer(.31).timeout
	await click(stage.story.skip)
	if not await wait_until(func() -> bool: return stage.story == null and hud.visible, 7500):
		quit(1)
		return
	check(hud._next.visible and hud._next.has_focus() and hud._result_home.visible, "next, retry, and return remain accessible after the outro")
	check(hud._reward_title.text == "听风符" and hud._reward_detail.text.contains("10 毫秒"), "reward text and effect come from the third chapter")
	check(hud._casket.visible and hud._casket.get_global_rect().is_equal_approx(casket_rect), "the displayed casket has continuous scale and position")
	check(is_equal_approx(hud._casket.unfolded, 1.0), "paper lighting reaches its resting state")
	await shot("casket-reward", .42)
	print("APPROVED_UI_QA failures=", failures)
	quit(1 if failures > 0 else 0)


func wait_until(condition: Callable, timeout: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	var done := bool(condition.call())
	check(done, "transition completes before its timeout")
	return done


func get_viewport_focus() -> Control:
	return root.gui_get_focus_owner()


func tap(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func click(button: Control) -> void:
	var point := button.get_global_transform_with_canvas() * (button.size * .5)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.pressed = down
		event.button_index = MOUSE_BUTTON_LEFT
		root.push_input(event, true)
		await process_frame
	await process_frame


func shot(name: String, delay: float) -> void:
	await create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(output.path_join(name + ".png")) == OK, "capture %s %s" % [name, image.get_size()])


func check(ok: bool, caption: String) -> void:
	print("PASS " if ok else "FAIL ", caption)
	if not ok:
		failures += 1
