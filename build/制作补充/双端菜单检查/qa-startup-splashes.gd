extends SceneTree

const BOOT := "res://scenes/loading/Boot.tscn"
const MENU := "res://scenes/menu/MainMenu.tscn"
var failed := 0
var output: String

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	failed += 0 if ok else 1
	print("PASS " if ok else "FAIL ", label)

func _run() -> void:
	output = OS.get_cmdline_user_args()[0]
	var first := await _measure("first")
	var second := await _measure("second")
	_check(first != second and not first.is_empty() and not second.is_empty(), "separate openings generate different splashes")
	_click_opening()
	await _wait_scene(MENU)
	_check(current_scene.scene_file_path == MENU, "a background splash does not intercept a click into the menu")
	print("DONE failures=", failed)
	quit(0 if failed == 0 else 1)

func _measure(label: String) -> Array:
	_check(change_scene_to_file(BOOT) == OK, label + " opening loads")
	await _wait_scene(BOOT)
	var boot := current_scene
	var layer := boot.get_node("InkSplashes") as Control
	var video := boot.get_node("Backdrop/InkRiver") as VideoStreamPlayer
	_check(video.is_playing() and video.loop, label + " movie starts and loops")
	var splash: Sprite2D = await _wait_splash(layer)
	if splash == null:
		return []
	var landed_at := splash.position
	var result := [landed_at, splash.region_rect, splash.rotation]
	var initial_scale := splash.scale.x
	await create_timer(.23).timeout
	if not is_instance_valid(splash):
		_check(false, label + " first splash remains on screen after landing")
		return result
	var peak := splash.modulate.a
	var ink_size := splash.scale.x
	var center := landed_at / layer.size
	_check(peak > .32 and ink_size > initial_scale * 1.8, label + " splash lands and spreads")
	_check(absf(center.x - .5) >= .22, label + " ink lands outside the title area")
	await _shot(label + "-ink-landing")
	await create_timer(.91).timeout
	_check(is_instance_valid(splash) and splash.modulate.a > 0.0 and splash.modulate.a < peak * .8 and splash.scale.x > ink_size, label + " splash washes outward while fading")
	await _shot(label + "-ink-fading")
	var deadline := Time.get_ticks_msec() + 1900
	while is_instance_valid(splash) and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(not is_instance_valid(splash), label + " faded splash leaves the scene")
	_check(layer.get_child_count() <= 3, label + " overlapping splashes stay sparse")
	return result

func _wait_scene(path: String) -> void:
	var deadline := Time.get_ticks_msec() + 12000
	var loader := root.get_node("SceneLoader") as CanvasLayer
	while current_scene == null or current_scene.scene_file_path != path or loader.visible:
		if Time.get_ticks_msec() >= deadline:
			_check(false, "time limit opening " + path)
			return
		await process_frame

func _wait_splash(layer: Control) -> Sprite2D:
	var deadline := Time.get_ticks_msec() + 1200
	while layer.get_child_count() == 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(layer.get_child_count() > 0, "random timer creates a spot")
	return layer.get_child(0) as Sprite2D if layer.get_child_count() > 0 else null

func _click_opening() -> void:
	var game_space := root.get_visible_rect().size
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = game_space * Vector2(.48, .77)
		event.pressed = pressed
		root.push_input(event, true)

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK, "capture " + name)
