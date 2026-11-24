extends Node

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name") == "符拍 (Fupai)":
		get_tree().quit(2)
		return
	record.call_deferred()

func press_at(point: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = point
	for down: bool in [true,false]:
		e.pressed = down
		get_viewport().push_input(e,true)

func click(button: Control) -> void:
	press_at(button.get_global_transform_with_canvas()*(button.size*.5))

func record() -> void:
	reparent(get_tree().root)
	get_tree().change_scene_to_file("res://scenes/menu/MainMenu.tscn")
	await get_tree().create_timer(.8).timeout
	var menu = get_tree().current_scene
	click(menu.sheet.get_child(5))
	await get_tree().process_frame
	for beat in range(1,7):
		while Conductor.song_time_ms < beat*500+26: await get_tree().process_frame
		if beat % 2 == 0:
			var key := InputEventKey.new()
			key.keycode = KEY_SPACE
			key.pressed = true
			get_viewport().push_input(key,true)
			key.pressed = false
			get_viewport().push_input(key,true)
		else:
			press_at(Vector2(1350,510))
	if menu.calibration or menu.taps.size()!=6:
		push_error("input did not complete calibration")
		get_tree().quit(1)
		return
	await get_tree().create_timer(.8).timeout
	click(menu.sheet.get_child(2))
	await get_tree().create_timer(.56).timeout
	# Start a new story through the cover even when the isolated QA account already has a save.
	click(menu.sheet.get_child(1))
	await get_tree().process_frame
	if is_instance_valid(menu) and get_tree().current_scene == menu:
		await get_tree().create_timer(.25).timeout
		click(menu.sheet.get_child(-1))
	await get_tree().create_timer(.40).timeout
	var village = get_tree().current_scene
	click(village.guide)
	await get_tree().scene_changed
	var stage := get_tree().current_scene as GameStage
	stage._reset_notes(115600)
	Conductor.seek_to(115600)
	for note: Dictionary in stage.judge_engine.notes:
		while Conductor.song_time_ms < float(note["time_ms"]): await get_tree().process_frame
		stage.judge_engine._on_swipe_detected(0,note["dir"],false,Conductor.song_time_ms)
	while not stage._stage_cleared: await get_tree().process_frame
	await get_tree().create_timer(.85).timeout
	click(stage.hud._casket)
	await get_tree().create_timer(2.85).timeout
	if stage.hud._casket.opened<.999 or stage.hud._casket.screening or not stage.hud._next.visible:
		push_error("opening did not return to result")
		get_tree().quit(1)
		return
	print("CAPTURED cover, six live input events, result, hinged opening and reward")
	get_tree().quit()
