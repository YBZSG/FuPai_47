from pathlib import Path

path = Path(r"H:\FuPai-Release-0.5.2\source\scenes\gameplay\HUD.gd")
text = path.read_text(encoding="utf-8")

def replace(before: str, after: str) -> None:
    global text
    if text.count(before) != 1:
        raise RuntimeError(f"Expected one match: {before}")
    text = text.replace(before, after, 1)

def section(start: str, end: str, content: str) -> None:
    global text
    first = text.index(start)
    last = text.index(end, first + len(start))
    text = text[:first] + content.rstrip() + "\n\n\n" + text[last:]

replace('const MenuLayout := preload("res://scenes/menu/MenuLayout.gd")',
'''const MenuLayout := preload("res://scenes/menu/MenuLayout.gd")
const STAGE_PAPER := preload("res://scenes/gameplay/StagePaper.gdshader")
const BRUSH_TINT := preload("res://scenes/menu/BrushTint.gdshader")''')

replace('var _pause_panel: PanelContainer = null\nvar _modal_panel: PanelContainer = null',
'''var _pause_panel: Control
var _modal_panel: Control
var _result_column: VBoxContainer''')
replace('var _casket_film: Tween\nvar _reward_detail: Label',
'''var _casket_film: Tween
var _open_casket_btn: Button
var _reward_title: Label
var _reward_detail: Label''')
replace('var _practice_panel: PanelContainer', 'var _practice_panel: Control')
replace('var _curtain: ColorRect', 'var _curtain: ColorRect\nvar _paper_mist := ShaderMaterial.new()')
replace(
'''	_diff_btn = _create_ink_button("难度: 侠士")
	_diff_btn.pressed.connect(func() -> void: difficulty_cycled.emit())
	top_bar.add_child(_diff_btn)

	_fever_mode_btn = _create_ink_button("斩: 自动")
	_fever_mode_btn.pressed.connect(func() -> void: auto_fever_toggled.emit())
	top_bar.add_child(_fever_mode_btn)

''', '')

section('\t# 暂停遮罩弹窗\n', 'func _create_ink_button(',
'''	# 暖雾之上承载暂停、练习与关底界面。
	_curtain = ColorRect.new()
	_paper_mist.shader = STAGE_PAPER
	_paper_mist.set_shader_parameter("paper_color", MenuLayout.PAPER_MIST)
	_curtain.material = _paper_mist
	root.add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.hide()
	_build_pause_menu(root)
	_build_result_menu(root)

	sub_info.alignment = BoxContainer.ALIGNMENT_BEGIN
	_hp_bar_container.alignment = BoxContainer.ALIGNMENT_BEGIN
	var abilities := HBoxContainer.new()
	abilities.alignment = BoxContainer.ALIGNMENT_CENTER
	abilities.add_theme_constant_override("separation", 18)
	top_bar.add_child(abilities)
	top_bar.move_child(score_box, -1)
	for chapter in range(1, 4):
		if not GameManager.has_art(chapter + 1):
			continue
		var seal := TextureRect.new()
		seal.texture = Campaign.seal_prints[chapter]
		seal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		seal.custom_minimum_size = Vector2(50, 50)
		seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal.accessibility_name = Campaign.REWARDS[chapter]
		abilities.add_child(seal)


func _build_pause_menu(root: Control) -> void:
	_pause_panel = _stage_panel(root, "PauseMenu", 390.0, .126)
	var column := _pause_panel.get_child(0) as VBoxContainer
	var heading := MenuLayout.label("歇一拍", 98, MenuLayout.TEXT, true)
	column.add_child(heading)
	_add_cinnabar_mark(heading)
	_stage_label.reparent(column)
	_stage_label.add_theme_font_override("font", Ink.BRUSH)
	_stage_label.add_theme_font_size_override("font_size", 40)
	_stage_label.add_theme_color_override("font_color", MenuLayout.TEXT)
	MenuLayout.space(column, 24)
	_resume_btn = _stage_action("继续游玩", 322.0)
	_resume_btn.pressed.connect(_on_pause_pressed)
	column.add_child(_resume_btn)
	MenuLayout.space(column, 18)

	var settings := VBoxContainer.new()
	settings.visible = not GameManager.editor_preview
	settings.add_theme_constant_override("separation", 0)
	column.add_child(settings)
	_diff_btn = _pause_setting(settings, "难度", GameManager.get_difficulty_name())
	_diff_btn.pressed.connect(func() -> void: difficulty_cycled.emit())
	_fever_mode_btn = _pause_setting(settings, "斩意", "自动")
	_fever_mode_btn.pressed.connect(func() -> void: auto_fever_toggled.emit())
	var water := _pause_setting(settings, "水面画质", _water_quality_value())
	water.pressed.connect(func() -> void:
		GameManager.cycle_water_quality()
		water.text = _water_quality_value())

	MenuLayout.space(column, 30)
	var restart := _stage_action("重试这段" if GameManager.editor_preview else "从关首重试", 250.0, true)
	restart.pressed.connect(func() -> void: retry_requested.emit())
	column.add_child(restart)
	_pause_practice = _stage_action("乐句练习", 250.0, true)
	_pause_practice.pressed.connect(func() -> void: practice_requested.emit())
	column.add_child(_pause_practice)
	var leave := _stage_action("返回编排器" if GameManager.editor_preview else "返回行卷", 250.0, true)
	leave.pressed.connect(GameManager.return_home)
	column.add_child(leave)
	_pause_panel.hide()


func _build_result_menu(root: Control) -> void:
	_modal_panel = _stage_panel(root, "ResultMenu", 530.0, .188)
	_result_column = _modal_panel.get_child(0) as VBoxContainer
	_modal_title = MenuLayout.label("胜负已分", 72, MenuLayout.TEXT, true)
	_result_column.add_child(_modal_title)
	_reward_title = MenuLayout.label("", 96, MenuLayout.TEXT, true)
	_result_column.add_child(_reward_title)
	_add_cinnabar_mark(_reward_title)
	_reward_title.hide()
	_reward_detail = MenuLayout.label("", 32, MenuLayout.TEXT, true)
	_reward_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_column.add_child(_reward_detail)
	_reward_detail.hide()

	_modal_body = MenuLayout.label("", 25, MenuLayout.SUBTLE)
	_modal_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_column.add_child(_modal_body)
	_modal_body.hide()

	var space := Control.new()
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_result_column.add_child(space)
	_open_casket_btn = _stage_action("开匣", 352.0)
	_open_casket_btn.pressed.connect(_open_chest)
	_result_column.add_child(_open_casket_btn)
	_open_casket_btn.hide()
	_next = _stage_action("继续行路", 352.0)
	_next.pressed.connect(func() -> void: next_requested.emit())
	_result_column.add_child(_next)
	_next.hide()

	var other_actions := HBoxContainer.new()
	other_actions.add_theme_constant_override("separation", 10)
	_result_column.add_child(other_actions)
	_retry_btn = _stage_action("重试这段" if GameManager.editor_preview else "从关首重试", 235.0, true)
	_retry_btn.pressed.connect(func() -> void: retry_requested.emit())
	other_actions.add_child(_retry_btn)
	_result_home = _stage_action("返回编排器" if GameManager.editor_preview else "返回行卷", 220.0, true)
	_result_home.pressed.connect(GameManager.return_home)
	other_actions.add_child(_result_home)
	_modal_practice_btn = _stage_action("乐句练习", 250.0, true)
	_modal_practice_btn.pressed.connect(func() -> void: practice_requested.emit())
	_result_column.add_child(_modal_practice_btn)

	_casket = RewardCasket.new()
	_casket.name = "Casket"
	_casket.pressed.connect(_open_chest)
	_modal_panel.add_child(_casket)
	_casket.anchor_left = .50
	_casket.anchor_right = .50
	_casket.anchor_top = .52
	_casket.anchor_bottom = .52
	_casket.offset_left = -344.0
	_casket.offset_right = 344.0
	_casket.offset_top = -280.0
	_casket.offset_bottom = 240.0
	_casket.hide()
	_modal_panel.hide()


func _stage_panel(root: Control, panel_name: String, width: float, top: float) -> Control:
	var panel := Control.new()
	panel.name = panel_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	column.anchor_left = .054
	column.anchor_right = .054
	column.anchor_top = top
	column.anchor_bottom = .862
	column.offset_right = width
	if OS.has_feature("mobile"):
		var apply_insets := func() -> void:
			var safe := DisplayServer.get_display_safe_area()
			var scale_to_ui := panel.get_viewport_rect().size / Vector2(get_window().size)
			column.offset_left = maxf(0.0, safe.position.x * scale_to_ui.x - panel.size.x * column.anchor_left)
			column.offset_top = maxf(0.0, safe.position.y * scale_to_ui.y - panel.size.y * top)
			column.offset_right = column.offset_left + width
		panel.resized.connect(apply_insets)
		apply_insets.call()
	return panel


func _add_cinnabar_mark(heading: Label) -> void:
	heading.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var brush := AtlasTexture.new()
	brush.atlas = Ink.SWIPE
	brush.region = Ink.brush_fill().region_rect
	brush.filter_clip = true
	var stroke := TextureRect.new()
	stroke.texture = brush
	stroke.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stroke.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stroke.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	stroke.offset_left = 12.0
	stroke.offset_right = 102.0
	stroke.offset_top = 31.0
	stroke.offset_bottom = 44.0
	stroke.rotation_degrees = -23.0
	var ink := ShaderMaterial.new()
	ink.shader = BRUSH_TINT
	stroke.material = ink
	stroke.self_modulate = MenuLayout.RED
	heading.add_child(stroke)


func _stage_action(words: String, width: float, align_left := false) -> Button:
	var button := MenuLayout.action(words)
	button.custom_minimum_size = Vector2(width, 57 if align_left else 70)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT if align_left else HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_stylebox_override("focus", Ink.brush_fill(.95))
	button.add_theme_color_override("font_focus_color", MenuLayout.PAPER)
	return button


func _pause_setting(parent: VBoxContainer, title: String, value: String) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)
	var caption := MenuLayout.label(title, 35, MenuLayout.TEXT, true)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)

	var button := MenuLayout.action(value)
	button.accessibility_description = title
	button.custom_minimum_size = Vector2(188, 58)
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var clear := StyleBoxEmpty.new()
	clear.set_content_margin_all(4)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, clear)
	button.add_theme_color_override("font_hover_color", MenuLayout.RED)
	button.add_theme_color_override("font_pressed_color", MenuLayout.RED)
	row.add_child(button)
	MenuLayout.rule(parent)
	return button


func _water_quality_value() -> String:
	return GameManager.water_quality_caption().trim_prefix("水面画质　")''')

# The shared VBox carries the text animation independently of the background and casket.
text = text.replace('Ink.unfold(_modal_panel)', 'Ink.unfold(_result_column)')
replace('Ink.unfold(_pause_panel)', 'Ink.unfold(_pause_panel.get_child(0) as Control)')
replace('_diff_btn.text = "难度　%s" % GameManager.get_difficulty_name()', '_diff_btn.text = GameManager.get_difficulty_name()')
replace('_fever_mode_btn.text = "孤刀　手动斩意" if _fever_mode_btn.disabled else ("斩意　自动" if GameManager.auto_fever else "斩意　手动")',
        '_fever_mode_btn.text = "孤刀 · 手动" if _fever_mode_btn.disabled else ("自动" if GameManager.auto_fever else "手动")')
replace('		_casket.show()\n		_casket.grab_focus()', '		_casket.show()\n		_open_casket_btn.show()\n		_open_casket_btn.grab_focus()')

section('func _open_chest() -> void:', 'func _close_practice() -> void:',
'''func _open_chest() -> void:
	if _casket.disabled:
		return
	_casket.disabled = true
	_casket.mouse_default_cursor_shape = Control.CURSOR_ARROW
	_open_casket_btn.hide()
	var visible_controls: Array[Control] = []
	for item: Control in _result_column.get_children():
		if item.visible:
			visible_controls.append(item)
			item.hide()
	_casket.screening = true
	_casket.caption = ""
	Ink.sound(_casket, "page")
	_casket_film = _casket.create_tween()
	_casket_film.tween_property(_casket, "opened", 1.0, float(RewardCasket.FRAMES) / RewardCasket.FPS)
	_casket_film.parallel().tween_property(_paper_mist, "shader_parameter/reward_light", 1.0, .90).set_delay(.36)
	_casket_film.parallel().tween_callback(Ink.sound.bind(_casket, "seal")).set_delay(19.0 / RewardCasket.FPS)
	_casket_film.tween_callback(func() -> void: _casket.caption = Campaign.REWARDS[_casket.chapter])
	_casket_film.tween_property(_casket, "unfolded", 1.0, .32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_casket_film.tween_interval(.53)
	_casket_film.tween_callback(func() -> void:
		_casket.screening = false
		for item: Control in visible_controls:
			item.show()
		_modal_title.add_theme_font_size_override("font_size", 46)
		_reward_title.text = _casket.caption
		_reward_title.show()
		_reward_detail.text = Campaign.REWARD_DETAILS[_casket.chapter]
		_reward_detail.show()
		if _next.visible:
			_next.grab_focus()
		reward_revealed.emit())


func show_practice(phrases: Array[Dictionary], last: int) -> void:
	_pause_panel.hide()
	_modal_panel.hide()
	_curtain.show()
	_practice_panel = _stage_panel($RootControl, "PracticeMenu", 450.0, .155)
	var column := _practice_panel.get_child(0) as VBoxContainer
	var title := MenuLayout.label("乐句练习", 78, MenuLayout.TEXT, true)
	column.add_child(title)
	_add_cinnabar_mark(title)
	MenuLayout.space(column, 34)
	var choice := OptionButton.new()
	for index in range(last + 1):
		choice.add_item(str(phrases[index]["name"]))
	choice.select(last)
	var speed := OptionButton.new()
	for rate: String in ["原速　1.00×", "慢练　0.75×", "拆拍　0.50×"]:
		speed.add_item(rate)
	speed.select(1)
	for selector: OptionButton in [choice, speed]:
		selector.custom_minimum_size.y = 70
		selector.add_theme_font_override("font", MenuLayout.BODY)
		selector.add_theme_font_size_override("font_size", 32)
		selector.add_theme_color_override("font_color", MenuLayout.TEXT)
		selector.add_theme_color_override("font_focus_color", MenuLayout.TEXT)
		var surface := Ink.box(Color(MenuLayout.PAPER_BACKGROUND, .66), Color("#a89675"))
		for state: String in ["normal", "hover", "pressed"]:
			selector.add_theme_stylebox_override(state, surface)
		selector.add_theme_stylebox_override("focus", MenuLayout.focus_line())
		column.add_child(selector)
	choice.grab_focus()
	MenuLayout.space(column, 18)
	var start := _stage_action("开始循环", 322.0)
	start.pressed.connect(func() -> void: practice_selected.emit(choice.selected, [1.0, 0.75, 0.5][speed.selected]))
	column.add_child(start)
	var back := _stage_action("返回", 200.0, true)
	back.pressed.connect(_close_practice)
	column.add_child(back)
	Ink.unfold(column)''')

path.write_text(text, encoding="utf-8", newline="\n")
