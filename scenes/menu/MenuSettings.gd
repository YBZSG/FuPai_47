extends Control

signal calibration_requested

const Layout := preload("res://scenes/menu/MenuLayout.gd")


func _ready() -> void:
	var left := Layout.column(self, .078, .438, .292)
	left.name = "GameplaySettings"
	var right := Layout.column(self, .515, .922, .292)
	right.name = "AudioSettings"

	left.add_child(Layout.label("演奏", 50, Layout.TEXT, true))
	Layout.space(left, 12)
	Layout.rule(left)
	var difficulty := _value_button("Difficulty", GameManager.get_difficulty_name())
	difficulty.pressed.connect(func() -> void:
		GameManager.cycle_difficulty()
		difficulty.text = GameManager.get_difficulty_name() + "  ›")
	_add_row(left, "难度", difficulty)

	var fever_choice := HBoxContainer.new()
	fever_choice.add_theme_constant_override("separation", 12)
	var manual := _fever_button("手动", false)
	var automatic := _fever_button("自动", true)
	fever_choice.add_child(manual)
	fever_choice.add_child(automatic)
	var update_fever := _update_fever.bind(manual, automatic)
	GameManager.auto_fever_changed.connect(update_fever)
	update_fever.call(GameManager.auto_fever)
	_add_row(left, "斩意", fever_choice)
	var assist := _value_button("AssistMode", "开" if GameManager.assist_mode else "关")
	assist.pressed.connect(func() -> void:
		GameManager.assist_mode = not GameManager.assist_mode
		assist.text = ("开" if GameManager.assist_mode else "关") + "  ›"
		SaveManager.save_data())
	_add_row(left, "辅助模式", assist)

	Layout.space(left, 16)
	left.add_child(Layout.label("画面", 50, Layout.TEXT, true))
	Layout.space(left, 12)
	Layout.rule(left)
	var water := _value_button("WaterQuality", _water_value())
	water.pressed.connect(func() -> void:
		GameManager.cycle_water_quality()
		water.text = _water_value() + "  ›")
	_add_row(left, "水面画质", water)
	var miss_position := _value_button("MissPosition", "右上" if GameManager.miss_in_corner else "中央")
	miss_position.pressed.connect(func() -> void:
		GameManager.miss_in_corner = not GameManager.miss_in_corner
		miss_position.text = ("右上" if GameManager.miss_in_corner else "中央") + "  ›"
		SaveManager.save_data())
	_add_row(left, "“失”字位置", miss_position)

	Layout.space(left, 16)
	var demo := _value_button("OriginalChart", "试演初版四拍鼓谱")
	demo.alignment = HORIZONTAL_ALIGNMENT_LEFT
	demo.add_theme_font_size_override("font_size", 31)
	demo.add_theme_color_override("font_color", Layout.SUBTLE)
	demo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	demo.pressed.connect(GameManager.play_original)
	left.add_child(demo)

	_add_audio(right)
	difficulty.grab_focus()


func _update_fever(enabled: bool, manual: Button, automatic: Button) -> void:
	manual.set_pressed_no_signal(not enabled)
	automatic.set_pressed_no_signal(enabled)
	manual.add_theme_color_override("font_color", Layout.TEXT if enabled else Layout.PAPER)
	automatic.add_theme_color_override("font_color", Layout.PAPER if enabled else Layout.TEXT)
	manual.add_theme_color_override("font_focus_color", Layout.TEXT if enabled else Layout.PAPER)
	automatic.add_theme_color_override("font_focus_color", Layout.PAPER if enabled else Layout.TEXT)


func _add_audio(right: VBoxContainer) -> void:
	right.add_child(Layout.label("音频", 50, Layout.TEXT, true))
	Layout.space(right, 12)
	Layout.rule(right)
	var values := HBoxContainer.new()
	values.custom_minimum_size.y = 83
	right.add_child(values)
	var title := Layout.label("音频偏移", 37)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	values.add_child(title)
	var current_value := Layout.label("%+d ms" % roundi(GameManager.audio_offset_ms), 35)
	current_value.name = "OffsetValue"
	values.add_child(current_value)

	var slider := HSlider.new()
	slider.name = "AudioOffset"
	slider.accessibility_name = "音频偏移"
	slider.min_value = -200
	slider.max_value = 200
	slider.step = 1
	slider.value = GameManager.audio_offset_ms
	slider.custom_minimum_size.y = 64
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#9da099")
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var filled := track.duplicate() as StyleBoxFlat
	filled.bg_color = Layout.RED
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", filled)
	slider.add_theme_stylebox_override("grabber_area_highlight", filled)
	var thumb := _slider_thumb()
	for state: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(state, thumb)
	slider.draw.connect(func() -> void:
		if slider.has_focus():
			slider.draw_style_box(Layout.focus_line(), Rect2(Vector2.ZERO, slider.size)))
	slider.value_changed.connect(func(value: float) -> void:
		GameManager.audio_offset_ms = value
		current_value.text = "%+d ms" % roundi(value)
		SaveManager.save_data())
	right.add_child(slider)

	var ticks := HBoxContainer.new()
	right.add_child(ticks)
	for index in 3:
		var tick := Layout.label(["−200", "0", "+200"][index], 27, Layout.SUBTLE)
		tick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tick.horizontal_alignment = index as HorizontalAlignment
		ticks.add_child(tick)

	Layout.space(right, 58)
	var calibrate := Layout.action("节拍校准", true)
	calibrate.name = "Calibrate"
	calibrate.pressed.connect(func() -> void: calibration_requested.emit())
	right.add_child(calibrate)
	Layout.space(right, 12)
	right.add_child(Layout.label("跟随木鱼节拍校准音频延迟", 30, Layout.SUBTLE))


func _add_row(parent: VBoxContainer, title: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 82
	parent.add_child(row)
	var caption := Layout.label(title, 37)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	row.add_child(control)
	Layout.rule(parent)


func _value_button(node_name: String, value: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = value + "  ›"
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.custom_minimum_size = Vector2(236, 74)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", Layout.BODY)
	button.add_theme_font_size_override("font_size", 35)
	for color: String in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(color, Layout.TEXT)
	var empty := StyleBoxEmpty.new()
	for state: String in ["normal", "pressed", "hover"]:
		button.add_theme_stylebox_override(state, empty)
	button.add_theme_stylebox_override("focus", Layout.focus_line())
	return button


func _fever_button(words: String, automatic: bool) -> Button:
	var button := Layout.action(words)
	button.name = "AutoFever" if automatic else "ManualFever"
	button.custom_minimum_size = Vector2(121, 68)
	button.toggle_mode = true
	button.add_theme_font_size_override("font_size", 32)
	button.pressed.connect(func() -> void: GameManager.set_auto_fever(automatic))
	return button


func _water_value() -> String:
	return GameManager.water_quality_caption().trim_prefix("水面画质　")


func _slider_thumb() -> ImageTexture:
	var thumb := Image.create_empty(21, 21, false, Image.FORMAT_RGBA8)
	for y in 21:
		for x in 21:
			if absi(x - 10) + absi(y - 10) <= 10:
				thumb.set_pixel(x, y, Layout.RED)
	return ImageTexture.create_from_image(thumb)
