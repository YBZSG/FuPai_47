class_name GameHUD
extends CanvasLayer

## 演奏界面、斩意符纸与结算页

signal pause_toggled(is_paused: bool)
signal fever_orb_clicked()
signal retry_requested()
signal practice_requested()
signal practice_selected(index: int, rate: float)
signal next_requested()
signal reward_revealed()
signal difficulty_cycled()
signal auto_fever_toggled()
signal harbor_exit_requested()

const HP_SEGMENTS: int = 10
const MenuLayout := preload("res://scenes/menu/MenuLayout.gd")
const STAGE_PAPER := preload("res://scenes/gameplay/StagePaper.gdshader")
const BRUSH_TINT := preload("res://scenes/menu/BrushTint.gdshader")

var _hp_ratio: float = 1.0
var _fever_energy: float = 0.0
var _fever_active: bool = false
var _fever_time_left_ms: float = 0.0
var _beat_pulse: float = 0.0
var _is_paused: bool = false

var _hp_bar_container: HBoxContainer = null
var _hp_segments: Array[TextureRect] = []
var _score_label: Label = null
var _combo_label: Label = null
var _phrase_label: Label = null
var _beat_dots := Control.new()
var _beat_index := 0
var _rhythm_bars := PackedByteArray()
var _score_grid: ChartBeatGrid
var _judge_label: InkVerdict = null
var _compact_verdict := false
var _hint_time := 0.0
var _judge_detail_label: Label = null
var _judge_timer: float = 0.0
var _judge_ink := ShaderMaterial.new()

var _pause_btn: Button = null
var _resume_btn: Button
var _diff_btn: Button = null
var _fever_mode_btn: Button = null
var _fever_orb: Control = null

var _pause_panel: Control
var _modal_panel: Control
var _result_column: VBoxContainer
var _result_spacing: Control
var _result_actions: BoxContainer
var _modal_title: Label = null
var _modal_body: Label = null
var _modal_practice_btn: Button = null
var _retry_btn: Button


var _practice_allowed: bool = true
var _pause_practice: Button
var _next: Button
var _casket: RewardCasket
var _casket_film: Tween
var _open_casket_btn: Button
var _reward_title: Label
var _reward_detail: Label
var _result_home: Button
var _practice_panel: Control
var _stage_label: Label
var _curtain: ColorRect
var _paper_mist := ShaderMaterial.new()
var _hint: Label
var _lamp_rack := Control.new()
var _boat_gauge := Control.new()
var _endless_boats: int = 0
var _lamp_birth := 0.0
var _blood_edges: ColorRect
var _endless_mult: float = 1.0
var _chase_prompt: Label
var _harbor_exit: Button
var _boat_tier: int = 3
var _boat_max_tier: int = 4
var _boat_ropes: int = 1
var _rope_qte_left_ms: float = 0.0
var seal_chapter := 0

func _ready() -> void:
	layer = 10
	_build_ui()
	_refresh_mode_buttons()
	_update_fever_orb_mouse_filter()


func _process(delta: float) -> void:
	if _beat_pulse > 0.0:
		_beat_pulse = maxf(0.0, _beat_pulse - delta * 4.5)
	if not Conductor.is_paused:
		if _hint_time > 0.0:
			_hint_time = maxf(0.0,_hint_time-delta*Conductor.speed)
			_hint.modulate.a = smoothstep(0,.34,_hint_time)
			_hint.visible = _hint_time > 0
		if _judge_timer > 0.0:
			_judge_timer = maxf(0.0,_judge_timer-delta*Conductor.speed)
			var elapsed := .54-_judge_timer
			_judge_ink.set_shader_parameter("written",lerpf(.24,1.08,smoothstep(0,.115,elapsed)))
			var press := 1.0+.060*(1.0-smoothstep(0,.12,elapsed))
			_judge_label.scale = Vector2.ONE*press*(.42 if _compact_verdict else 1.)
			_judge_label.modulate.a = smoothstep(0,.14,_judge_timer)
			_judge_detail_label.modulate.a = _judge_label.modulate.a
	_beat_dots.queue_redraw()
	if _lamp_rack.visible:
		if not Conductor.is_paused: _lamp_birth = maxf(0., _lamp_birth - delta)
		_lamp_rack.queue_redraw()
	if _boat_gauge.visible:
		_boat_gauge.queue_redraw()
	if _fever_orb != null:
		_fever_orb.queue_redraw()


func _build_ui() -> void:
	var root: Control = Control.new()
	root.name = "RootControl"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var performance := Control.new()
	performance.name = "Performance"
	performance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(performance)
	performance.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	if GameManager.endless:
		_blood_edges = ColorRect.new()
		_blood_edges.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_blood_edges.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var shade := ShaderMaterial.new()
		shade.shader = preload("res://scenes/gameplay/EndlessLowHealth.gdshader")
		_blood_edges.material = shade
		_blood_edges.hide()
		performance.add_child(_blood_edges)

	# 安全区外边距
	var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
	var margin_l: int = maxi(36, safe_rect.position.x)
	var margin_t: int = maxi(24, safe_rect.position.y)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", margin_l)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", margin_t)
	margin.add_theme_constant_override("margin_bottom", 28)
	performance.add_child(margin)

	# 顶栏
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_constant_override("separation", 18)
	margin.add_child(top_bar)
	_stage_label = Ink.label("", 30, Ink.BLACK)
	top_bar.add_child(_stage_label)

	# 左侧按钮区（暂停 / 难度 / 自动手动斩）
	_pause_btn = _create_ink_button("暂停")
	_pause_btn.focus_mode = Control.FOCUS_CLICK
	_pause_btn.add_theme_constant_override("outline_size",4)
	_pause_btn.add_theme_color_override("font_outline_color",Color("#f6efdfdf"))
	_pause_btn.pressed.connect(_on_pause_pressed)
	top_bar.add_child(_pause_btn)

	# 中间：10格血条 + 乐句与四拍提示
	var center_box: VBoxContainer = VBoxContainer.new()
	center_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_box.add_theme_constant_override("separation", 6)
	top_bar.add_child(center_box)

	_hp_bar_container = HBoxContainer.new()
	_hp_bar_container.alignment = BoxContainer.ALIGNMENT_CENTER
	_hp_bar_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar_container.add_theme_constant_override("separation", 6)
	_hp_bar_container.visible = not GameManager.endless
	center_box.add_child(_hp_bar_container)

	_boat_gauge.custom_minimum_size = Vector2(360.0, 28.0)
	_boat_gauge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_boat_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boat_gauge.visible = GameManager.endless
	_boat_gauge.draw.connect(_draw_boat_gauge)
	center_box.add_child(_boat_gauge)

	_hp_segments.clear()
	for i in range(HP_SEGMENTS):
		var seg := TextureRect.new()
		var nib := AtlasTexture.new()
		nib.atlas = Ink.SWIPE
		nib.region = Rect2(Vector2(.008,.21)*Ink.SWIPE.get_size(),Vector2(.98,.56)*Ink.SWIPE.get_size())
		seg.texture = nib
		seg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		var red_ink := ShaderMaterial.new()
		red_ink.shader = preload("res://scenes/menu/BrushTint.gdshader")
		seg.material = red_ink
		seg.custom_minimum_size = Vector2(27.0, 14.0)
		seg.self_modulate = Color("#a24032")
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hp_bar_container.add_child(seg)
		_hp_segments.append(seg)

	var sub_info: HBoxContainer = HBoxContainer.new()
	var caption_paper := Ink.box(Color("#f7efdf00"))
	caption_paper.set_content_margin_all(3)
	caption_paper.content_margin_left = 0
	caption_paper.content_margin_right = 12
	var phrase_paper := PanelContainer.new()
	phrase_paper.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	phrase_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phrase_paper.add_theme_stylebox_override("panel",caption_paper)
	center_box.add_child(phrase_paper)
	sub_info.alignment = BoxContainer.ALIGNMENT_CENTER
	sub_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_info.add_theme_constant_override("separation", 20)
	phrase_paper.add_child(sub_info)

	_phrase_label = Label.new()
	_phrase_label.text = ""
	_phrase_label.add_theme_font_size_override("font_size", 35)
	_phrase_label.add_theme_font_override("font",Ink.BRUSH)
	_phrase_label.add_theme_constant_override("outline_size",5)
	_phrase_label.add_theme_color_override("font_outline_color",Color("#f6efdfd0"))
	_phrase_label.add_theme_color_override("font_color", Color(0.14, 0.14, 0.16, 0.9))
	_phrase_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_info.add_child(_phrase_label)

	_beat_dots.custom_minimum_size = Vector2(86,38)
	_beat_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beat_dots.draw.connect(_draw_beat_dots)
	sub_info.add_child(_beat_dots)

	# 右侧：分数与连击
	var score_box: VBoxContainer = VBoxContainer.new()
	score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_box.custom_minimum_size = Vector2(240.0, 0.0)
	top_bar.add_child(score_box)

	_score_label = Label.new()
	_score_label.text = "0"
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_label.add_theme_font_size_override("font_size", 36)
	_score_label.add_theme_color_override("font_color", Color(0.12, 0.12, 0.14, 1.0))
	_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_box.add_child(_score_label)

	_combo_label = Label.new()
	_combo_label.text = ""
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_label.add_theme_font_size_override("font_size", 24)
	_combo_label.add_theme_color_override("font_color", Color(0.76, 0.20, 0.16, 1.0))
	_combo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_box.add_child(_combo_label)

	_lamp_rack.custom_minimum_size = Vector2(240.0, 42.0)
	_lamp_rack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lamp_rack.visible = GameManager.endless
	_lamp_rack.draw.connect(_draw_lamp_rack)
	score_box.add_child(_lamp_rack)

	# 中央判定飘字
	_judge_label = InkVerdict.new()
	_judge_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	performance.add_child(_judge_label)
	_judge_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_judge_label.anchor_top = .24
	_judge_label.anchor_bottom = .24
	_judge_label.offset_left = -150.0
	_judge_label.offset_right = 150.0
	_judge_label.offset_top = -150.0
	_judge_label.offset_bottom = 150.0
	_judge_label.pivot_offset = Vector2(150,150)
	_judge_label.add_theme_font_override("font",Ink.BRUSH)
	_judge_ink.shader = preload("res://scenes/gameplay/FeedbackInk.gdshader")
	_judge_ink.set_shader_parameter("brush_wash",preload("res://assets/art/creek_cliff_ink.png"))
	_judge_label.material = _judge_ink
	_judge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_judge_detail_label = Label.new()
	performance.add_child(_judge_detail_label)
	_judge_detail_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_judge_detail_label.anchor_top = .24
	_judge_detail_label.anchor_bottom = .24
	_judge_detail_label.offset_left = -230
	_judge_detail_label.offset_right = 230
	_judge_detail_label.offset_top = 87
	_judge_detail_label.offset_bottom = 135
	_judge_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_judge_detail_label.add_theme_font_size_override("font_size",27)
	_judge_detail_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 底部操作提示条（仅显示，完全穿透）
	var hint_label: Label = Label.new()
	_hint = hint_label
	var hints := CenterContainer.new()
	performance.add_child(hints)
	hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hints.offset_top = -65.0
	hints.offset_bottom = -14.0
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.text = ""
	hint_label.hide()
	var hint_paper := Ink.box(Color("#f6eedeea"))
	hint_paper.set_content_margin_all(4.)
	hint_paper.content_margin_left = 12.
	hint_paper.content_margin_right = 12.
	hint_label.add_theme_stylebox_override("normal", hint_paper)
	hint_label.add_theme_font_size_override("font_size", 28)
	hint_label.add_theme_color_override("font_color", Ink.BLACK)
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hints.add_child(hint_label)
	_score_label.add_theme_font_override("font",Ink.BRUSH)
	_combo_label.add_theme_font_override("font",Ink.BRUSH)
	for caption: Label in [_score_label,_combo_label,_judge_detail_label]:
		caption.add_theme_constant_override("outline_size",4)
		caption.add_theme_color_override("font_outline_color",Color("#fbf3e3f5"))

	# 右下符纸随斩意上色，手动模式蓄满后方可点击。
	_fever_orb = Control.new()
	_fever_orb.name = "FeverOrb"
	_fever_orb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_fever_orb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_fever_orb.offset_left = -200.0
	_fever_orb.offset_top = -236.0
	_fever_orb.offset_right = -40.0
	_fever_orb.offset_bottom = -24.0
	_fever_orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fever_orb.draw.connect(_draw_fever_orb)
	_fever_orb.gui_input.connect(_on_fever_orb_gui_input)
	performance.add_child(_fever_orb)

	# 暖雾之上承载暂停、练习与关底界面。
	_curtain = ColorRect.new()
	_paper_mist.shader = STAGE_PAPER
	_paper_mist.set_shader_parameter("paper_color", MenuLayout.PAPER_MIST)
	_curtain.material = _paper_mist
	root.add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.hide()
	if GameManager.endless:
		_chase_prompt = Ink.label("", 27, Color("#ffdfaa"))
		_chase_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_chase_prompt.add_theme_color_override("font_outline_color", Color("#142234"))
		_chase_prompt.add_theme_constant_override("outline_size", 7)
		_chase_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_chase_prompt.offset_left = -380.
		_chase_prompt.offset_right = 380.
		_chase_prompt.offset_top = -112.
		_chase_prompt.offset_bottom = -70.
		_chase_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(_chase_prompt)
		_harbor_exit = Ink.button("靠岸收卷", true)
		_harbor_exit.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_harbor_exit.offset_left = -120.
		_harbor_exit.offset_right = 120.
		_harbor_exit.offset_top = -174.
		_harbor_exit.offset_bottom = -108.
		_harbor_exit.pressed.connect(harbor_exit_requested.emit)
		root.add_child(_harbor_exit)
		_harbor_exit.hide()
	_curtain.visibility_changed.connect(func() -> void:
		performance.modulate.a = .30 if _curtain.visible else 1.0)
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

	_result_spacing = Control.new()
	_result_spacing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_spacing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_result_column.add_child(_result_spacing)
	_open_casket_btn = _stage_action("开匣", 352.0)
	_open_casket_btn.pressed.connect(_open_chest)
	_result_column.add_child(_open_casket_btn)
	_open_casket_btn.hide()
	_next = _stage_action("继续行路", 352.0)
	_next.pressed.connect(func() -> void: next_requested.emit())
	_result_column.add_child(_next)
	_next.hide()

	_result_actions = BoxContainer.new()
	_result_actions.add_theme_constant_override("separation", 10)
	_result_column.add_child(_result_actions)
	_retry_btn = _stage_action("重试这段" if GameManager.editor_preview else "从关首重试", 235.0, true)
	_retry_btn.pressed.connect(func() -> void: retry_requested.emit())
	_result_actions.add_child(_retry_btn)
	_result_home = _stage_action("返回编排器" if GameManager.editor_preview else "返回行卷", 220.0, true)
	_result_home.pressed.connect(GameManager.return_home)
	_result_actions.add_child(_result_home)
	_modal_practice_btn = _stage_action("乐句练习", 250.0, true)
	_modal_practice_btn.pressed.connect(func() -> void: practice_requested.emit())
	_result_column.add_child(_modal_practice_btn)

	_casket = RewardCasket.new()
	_casket.name = "Casket"
	_casket.pressed.connect(_open_chest)
	_modal_panel.add_child(_casket)
	_casket.anchor_left = .486
	_casket.anchor_right = .486
	_casket.anchor_top = .52
	_casket.anchor_bottom = .52
	_casket.offset_left = -315.0
	_casket.offset_right = 315.0
	_casket.offset_top = -212.0
	_casket.offset_bottom = 246.0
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
	if GameManager.uses_touch_ui():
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
	return GameManager.water_quality_caption().trim_prefix("水面画质　")


func _create_ink_button(label_text: String) -> Button:
	var btn := Ink.button(label_text)
	btn.custom_minimum_size = Vector2(122, 52)
	btn.add_theme_font_size_override("font_size", 31)
	return btn

func update_hp(current_hp: float, max_hp: float) -> void:
	_hp_ratio = clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if _blood_edges: _blood_edges.visible = _hp_ratio <= .20
	var lit_count: int = int(ceil(_hp_ratio * float(HP_SEGMENTS)))
	for i in range(_hp_segments.size()):
		if i < lit_count:
			_hp_segments[i].self_modulate = Color("#94392e") if _hp_ratio > 0.3 else Color(0.95, 0.35, 0.15, 1.0)
		else:
			_hp_segments[i].self_modulate = Color(0.20, 0.19, 0.18, 0.25)


func update_score(score: int, combo: int) -> void:
	if _score_label != null:
		_score_label.text = str(score)
	if _combo_label != null:
		_combo_label.text = "连击 %d" % combo if combo >= 2 else ""


func update_fever(energy: float, _max_energy: float, is_active: bool, time_left_ms: float) -> void:
	_fever_energy = energy
	_fever_active = is_active
	_fever_time_left_ms = time_left_ms
	_update_fever_orb_mouse_filter()
	if _fever_orb != null:
		_fever_orb.queue_redraw()


func update_phrase(phrase_name: String) -> void:
	if _phrase_label != null and _phrase_label.text != phrase_name:
		_phrase_label.text = phrase_name

func set_lesson_hint(words: String, elapsed: float = 0.0, duration: float = 3.2) -> void:
	_hint.text = words
	_hint_time = maxf(0.0,duration-elapsed)
	_hint.modulate.a = smoothstep(0,.34,_hint_time)
	_hint.visible = _hint_time > 0

func on_beat(beat_in_measure: int) -> void:
	_beat_pulse = 1.0
	_beat_index = posmod(beat_in_measure,4)

func set_rhythm_score(chart: Dictionary) -> void:
	_score_grid = ChartBeatGrid.new(chart["bpm"], PackedFloat64Array(chart.get("bar_starts_ms", [])))
	_rhythm_bars.resize(ceili(_score_grid.beat_at(chart["phrases"][-1]["end_ms"]) / 4.0))
	_rhythm_bars.fill(0)
	for note: Dictionary in chart["notes"]:
		var offsets := PackedFloat64Array([0.0])
		if note["type"] == "hold":
			offsets.append(float(note["duration_ms"]))
		elif note["type"] == "slash":
			offsets.clear()
			for stroke: Dictionary in note["sub_hits"]:
				offsets.append(float(stroke["offset_ms"]))
		for offset in offsets:
			var eighth := roundi(_score_grid.beat_at(float(note["time_ms"]) + offset) * 2.0)
			if eighth >= 0 and eighth >> 3 < _rhythm_bars.size(): _rhythm_bars[eighth >> 3] |= 1 << (eighth % 8)
	# The recording demonstrates bars three and four before the player echoes them.
	for bar in mini(2, _rhythm_bars.size()-2): _rhythm_bars[bar] = _rhythm_bars[bar+2]
	_beat_dots.custom_minimum_size.x = 146.0

func _draw_beat_dots() -> void:
	if not _rhythm_bars.is_empty():
		var phase := clampf(_score_grid.beat_at(Conductor.song_time_ms) * 2.0, 0.0, _rhythm_bars.size() * 8.0 - .001)
		var eighth := floori(phase)
		var mask := _rhythm_bars[eighth >> 3]
		var y := _beat_dots.size.y * .5 - 2.
		var night := seal_chapter in [3,5]
		var ink := Ink.PAPER if night else Ink.BLACK
		var edge := Ink.BLACK if night else Ink.PAPER
		var accent := Color("#ffd080") if night else Ink.RED
		for slot in 8:
			var point := Vector2(10. + 18.*slot, y)
			var radius := 5.8 if slot % 2 == 0 else 3.8
			var current := slot == eighth % 8
			if mask & (1 << slot):
				if current: radius += 1.8 * (1.-fmod(phase,1.))
				_beat_dots.draw_circle(point, radius + 1.5, edge, true, -1, true)
				_beat_dots.draw_circle(point, radius, accent if current else ink, true, -1, true)
			elif slot % 2 == 0:
				_beat_dots.draw_arc(point, radius, 0., TAU, 24, edge, 4., true)
				_beat_dots.draw_arc(point, radius, 0., TAU, 24, ink, 1.7, true)
			if current:
				_beat_dots.draw_line(point + Vector2(-5,10), point + Vector2(5,10), edge, 4., true)
				_beat_dots.draw_line(point + Vector2(-4,10), point + Vector2(4,10), accent, 2., true)
		return
	for i in 4:
		var at := Vector2(9+19*i,_beat_dots.size.y*.5)
		var active := _beat_index == i
		var radius := 4.4+(2.7*_beat_pulse if active else 0.0)
		var col := Ink.RED if active else Color("#596252")
		if i==2:
			_beat_dots.draw_arc(at,radius,-.9,4.96,20,col,1.8,true)
		else:
			_beat_dots.draw_circle(at,radius,col,true,-1,true)

func reserve_verdict_corner() -> void:
	_compact_verdict=true
	if _judge_label==null: return
	# A compact verdict stays with the HUD, not over the attacker and next cue.
	_judge_label.anchor_left=.78
	_judge_label.anchor_right=.78
	_judge_label.anchor_top=.085
	_judge_label.anchor_bottom=.085
	_judge_label.scale=Vector2.ONE*.42
	_judge_detail_label.anchor_left=.78
	_judge_detail_label.anchor_right=.78
	_judge_detail_label.anchor_top=.085
	_judge_detail_label.anchor_bottom=.085
	_judge_detail_label.offset_top=39.
	_judge_detail_label.offset_bottom=67.
	_judge_detail_label.add_theme_font_size_override("font_size",21)


func protect_cue(viewport_point: Vector2, radius: float) -> void:
	var local := _judge_label.get_global_transform_with_canvas().affine_inverse()*viewport_point
	_judge_ink.set_shader_parameter("cue",local)
	_judge_ink.set_shader_parameter("cue_radius",radius)

func show_judgement(result: String, detail: String) -> void:
	if _judge_label == null:
		return
	_judge_timer = .54
	_judge_label.modulate.a = 1.0
	_judge_ink.set_shader_parameter("written", .24)
	_judge_detail_label.text = detail if result=="miss" else ""
	var night := GameManager.chapter in [3,5]
	_judge_label.outline_pigment = Ink.BLACK if night else Color("#f6efdeed")
	match result:
		"perfect":
			_judge_label.text = "极"
			_judge_label.pigment = Color("#e4d8b7") if night else Ink.BLACK
		"good":
			_judge_label.text = "良"
			_judge_label.pigment = Color("#b6c7b6") if night else Color("#225547")
		"parry":
			_judge_label.text = "格"
			_judge_label.pigment = Color("#e6c77d") if night else Color("#8b5b1d")
		"frenzy":
			_judge_label.text = "斩"
			_judge_label.pigment = Color("#e8bc69") if night else Color("#9b561a")
		_:
			_judge_label.text = "失"
			_judge_label.pigment = Color("#e79278") if night else Ink.RED
	_judge_label.queue_redraw()
	_judge_detail_label.add_theme_color_override("font_color",Color("#e7c2ae") if night else Color(0.18,0.16,0.16,.9))
	_judge_detail_label.add_theme_color_override("font_outline_color",Ink.BLACK if night else Color("#fbf3e3f5"))


func show_seal_assist(words: String) -> void:
	if not _judge_detail_label.text.is_empty(): _judge_detail_label.text += "　·　"
	_judge_detail_label.text += words

func refresh_settings() -> void:
	_refresh_mode_buttons()
	_update_fever_orb_mouse_filter()


func show_defeat_modal() -> void:
	var landscape := TextureRect.new()
	landscape.name = "DefeatLandscape"
	landscape.texture = load(Campaign.landscape_path(GameManager.chapter))
	landscape.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	landscape.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	landscape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	landscape.self_modulate = Color(1.02, .99, .95)
	landscape.modulate.a = 0.0
	var root := _modal_panel.get_parent() as Control
	root.add_child(landscape)
	root.move_child(landscape, _curtain.get_index())
	landscape.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	landscape.create_tween().tween_property(landscape, "modulate:a", 1.0, .36).set_trans(Tween.TRANS_SINE)

	_modal_title.text = "力竭败退"
	_modal_body.text = Campaign.TITLES[GameManager.chapter]
	_modal_body.show()
	if not GameManager.endless:
		_modal_title.add_theme_font_size_override("font_size", 83)
		_add_cinnabar_mark(_modal_title)
		_modal_body.add_theme_font_override("font", Ink.BRUSH)
		_modal_body.add_theme_font_size_override("font_size", 36)
		_result_column.anchor_left = .067
		_result_column.anchor_right = .067
		_result_spacing.size_flags_vertical = Control.SIZE_FILL
		_result_spacing.custom_minimum_size.y = 57
		_result_actions.vertical = true
		_modal_practice_btn.reparent(_result_actions, false)
		_result_actions.move_child(_modal_practice_btn, 1)
		_retry_btn.custom_minimum_size = Vector2(334, 86)
		_retry_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		_retry_btn.add_theme_stylebox_override("normal", Ink.brush_fill(.91))
		_retry_btn.add_theme_color_override("font_color", MenuLayout.PAPER)
		for button: Button in [_modal_practice_btn, _result_home]:
			button.custom_minimum_size = Vector2(330, 76)
			button.add_theme_stylebox_override("focus", MenuLayout.focus_line())
			button.add_theme_color_override("font_focus_color", MenuLayout.TEXT)
	_modal_practice_btn.visible = _practice_allowed
	_curtain.show()
	_modal_panel.visible = true
	_retry_btn.grab_focus()
	Ink.unfold(_result_column)


func show_clear_modal(score: int, max_combo: int, perfects: int, goods: int, misses: int) -> void:
	_modal_title.text = "编排试玩完成" if GameManager.editor_preview else Campaign.TITLES[GameManager.chapter]
	_curtain.show()
	_modal_body.show()
	_modal_body.text = "总分　%d　　最高连击　%d\n极 %d　良 %d　失 %d" % [score, max_combo, perfects, goods, misses]
	_modal_practice_btn.visible = false
	_modal_panel.visible = true
	if GameManager.editor_preview: _result_home.grab_focus()
	Ink.unfold(_result_column)


func _refresh_mode_buttons() -> void:
	if _diff_btn != null:
		_diff_btn.disabled = GameManager.endless
		_diff_btn.text = GameManager.get_difficulty_name()
	if _fever_mode_btn != null:
		_fever_mode_btn.disabled = GameManager.has_endless_mod("lone_blade")
		_fever_mode_btn.text = "孤刀 · 手动" if _fever_mode_btn.disabled else ("自动" if GameManager.auto_fever else "手动")


func _update_fever_orb_mouse_filter() -> void:
	if _fever_orb == null:
		return
	# 架构铁律 3：仅在能量满且设为手动开启 Fever 时拦截点击，其余状态必须 MOUSE_FILTER_IGNORE
	var can_manual_click: bool = (
		_fever_energy >= JudgeEngine.MAX_FEVER
		and not _fever_active
		and (not GameManager.auto_fever or GameManager.has_endless_mod("lone_blade"))
	)
	_fever_orb.mouse_filter = Control.MOUSE_FILTER_STOP if can_manual_click else Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action_pressed(&"ui_accept") and GameManager.endless and _harbor_exit.visible and not Conductor.is_paused:
		get_viewport().set_input_as_handled()
		harbor_exit_requested.emit()
		return
	if event.keycode == KEY_F:
		if not Conductor.is_playing or Conductor.is_paused or _fever_orb.mouse_filter != Control.MOUSE_FILTER_STOP:
			return
		get_viewport().set_input_as_handled()
		fever_orb_clicked.emit()
		return
	if not event.is_action_pressed(&"ui_cancel"): return
	get_viewport().set_input_as_handled()
	if is_instance_valid(_practice_panel) and _practice_panel.visible:
		var choice := get_viewport().gui_get_focus_owner() as OptionButton
		if choice and choice.get_popup().visible:
			choice.get_popup().hide()
		else:
			_close_practice()
	elif _casket.screening:
		_casket_film.custom_step(INF)
	elif _modal_panel.visible:
		if event.keycode == KEY_BACKSPACE: GameManager.return_home()
	elif Conductor.is_playing and (not Conductor.is_paused or _is_paused):
		_on_pause_pressed()


func _on_pause_pressed() -> void:
	if not Conductor.is_playing or (Conductor.is_paused and not _is_paused):
		return
	_is_paused = not _is_paused
	_pause_panel.visible = _is_paused
	if _is_paused:
		_resume_btn.grab_focus()
		Ink.unfold(_pause_panel.get_child(0) as Control)
	_curtain.visible = _is_paused
	pause_toggled.emit(_is_paused)


func _on_fever_orb_gui_input(event: InputEvent) -> void:
	if _fever_orb.mouse_filter != Control.MOUSE_FILTER_STOP:
		return
	if event is InputEventScreenTouch:
		var t_ev: InputEventScreenTouch = event as InputEventScreenTouch
		if t_ev.pressed:
			fever_orb_clicked.emit()
			_fever_orb.accept_event()
	elif event is InputEventMouseButton:
		var m_ev: InputEventMouseButton = event as InputEventMouseButton
		if m_ev.pressed and m_ev.button_index == MOUSE_BUTTON_LEFT:
			fever_orb_clicked.emit()
			_fever_orb.accept_event()


func _draw_fever_orb() -> void:
	var canvas := _fever_orb
	var scale_factor := minf(canvas.size.x/152.,canvas.size.y/212.)
	canvas.draw_set_transform((canvas.size-Vector2(152,212)*scale_factor)*.5,0.,Vector2.ONE*scale_factor)
	canvas.draw_texture_rect(preload("res://assets/art/seals/tally_paper.svg"),Rect2(0,0,152,184),false)
	var ink := Campaign.seal_prints[seal_chapter]
	var mark := Rect2(31,31,90,90)
	var fill := clampf(_fever_energy/JudgeEngine.MAX_FEVER,0.,1.)
	canvas.draw_texture_rect(ink,mark,false,Color(.43,.40,.34,.43))
	if fill > 0.:
		var strip := Vector2(1.,fill)
		var top := Vector2(0.,1.-fill)
		canvas.draw_texture_rect_region(ink,Rect2(mark.position+mark.size*top,mark.size*strip),
			Rect2(ink.get_size()*top,ink.get_size()*strip))
	var rail := Rect2(36,125,80,4)
	canvas.draw_rect(rail,Color("#c7b694"))
	canvas.draw_rect(Rect2(rail.position,rail.size*Vector2(fill,1.)),Color("#ad762d") if _fever_active else Ink.RED)
	canvas.draw_string(Ink.BRUSH,Vector2(0,152),Campaign.REWARDS[seal_chapter],HORIZONTAL_ALIGNMENT_CENTER,152,27,Ink.BLACK)
	var status := "斩意 %d%%" % roundi(fill*100.)
	if _fever_active:
		status = "斩意 %.1f秒" % (_fever_time_left_ms/1000.)
	elif canvas.mouse_filter == Control.MOUSE_FILTER_STOP:
		status = "点符或按 F" if OS.has_feature("pc") else "点符起势"
	if _fever_active or canvas.mouse_filter == Control.MOUSE_FILTER_STOP:
		canvas.draw_arc(Vector2(76,76),48.,-1.46,-1.46+TAU*(.74+.16*_beat_pulse),48,Color("#b88838"),2.8,true)
	var strip := PackedVector2Array([Vector2(8,177),Vector2(145,176),Vector2(140,192),
		Vector2(144,207),Vector2(9,207),Vector2(13,191)])
	canvas.draw_colored_polygon(strip,Color("#304339f5"))
	canvas.draw_string(canvas.get_theme_default_font(),Vector2(0,200),status,HORIZONTAL_ALIGNMENT_CENTER,152,23,Ink.PAPER)
	canvas.draw_set_transform(Vector2.ZERO)

func set_stage_title(title: String) -> void:
	_stage_label.text = title
	if GameManager.chapter in [3,5]:
		for caption: Label in [_phrase_label,_score_label,_combo_label]:
			caption.add_theme_color_override("font_color",Color("#e8dfc7"))
			caption.add_theme_color_override("font_outline_color",Color("#203441c0"))
			caption.add_theme_constant_override("outline_size",2)
		_phrase_label.add_theme_constant_override("outline_size",4)
		_combo_label.add_theme_color_override("font_color",Color("#edba89"))
		_pause_btn.add_theme_color_override("font_outline_color",Color("#203441e8"))
		for state: String in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			_pause_btn.add_theme_color_override(state,Color("#e8dfc7"))

func set_practice_available(allowed: bool) -> void:
	_practice_allowed = allowed
	_pause_practice.visible = allowed

func hide_performance() -> void:
	for c: Node in $RootControl.get_children():
		if c is Control and c != _modal_panel:
			(c as Control).hide()

func show_endless_result(points: int, laps: int, best: int) -> void:
	_modal_title.text = "无尽收卷"
	_modal_body.show()
	_modal_body.text = "总分　%d　　最高　%d\n送走船数　%d" % [points, best, laps]


func set_endless_boats(boats: int, total_mult: float) -> void:
	if boats > _endless_boats: _lamp_birth = .65
	_endless_boats = boats
	_endless_mult = total_mult
	_lamp_rack.visible = true
	_lamp_rack.queue_redraw()


func set_chase_prompt(words: String) -> void:
	if _chase_prompt.text != words: _chase_prompt.text = words


func set_harbor_available(available: bool) -> void:
	_harbor_exit.visible = available



func set_chasing_boat_state(tier: int, max_tier: int, rope_charges: int, rope_qte_left_ms: float) -> void:
	_boat_tier = tier
	_boat_max_tier = maxi(max_tier, 1)
	_boat_ropes = rope_charges
	_rope_qte_left_ms = rope_qte_left_ms
	_boat_gauge.visible = true
	_hp_bar_container.visible = false
	_boat_gauge.queue_redraw()


func _draw_boat_gauge() -> void:
	var w := _boat_gauge.size.x
	var cy := 14.0
	var tier_names: Array[String] = ["船尾绳", "船尾", "船中", "船首", "领跑"]
	var label: String = tier_names[clampi(_boat_tier, 0, tier_names.size() - 1)]
	if _rope_qte_left_ms > 0.0:
		label = "抓绳! %.1fs" % (_rope_qte_left_ms / 1000.0)
	var font := _boat_gauge.get_theme_default_font()
	var left_x := 16.0
	var right_x := w - 122.0
	_boat_gauge.draw_line(Vector2(left_x, cy), Vector2(right_x, cy), Color(0.86, 0.80, 0.68, 0.38), 3.0, true)
	for i in range(_boat_max_tier + 1):
		var px := lerpf(left_x, right_x, float(i) / float(_boat_max_tier))
		var active := i <= _boat_tier
		var dot_col := Color(0.98, 0.74, 0.34, 0.95) if active else Color(0.55, 0.52, 0.48, 0.45)
		if _boat_tier <= 1 and i == _boat_tier:
			dot_col = Color(0.92, 0.28, 0.20, 0.98)
		_boat_gauge.draw_circle(Vector2(px, cy), 6.2 if i == _boat_tier else 3.8, dot_col)
	var status_col := Color(0.96, 0.36, 0.24, 1.0) if (_boat_tier <= 1 or _rope_qte_left_ms > 0.0) else Color(0.95, 0.86, 0.68, 0.95)
	var rope_tag := "  绳×%d" % _boat_ropes if _boat_ropes > 0 else "  无绳"
	_boat_gauge.draw_string(font, Vector2(right_x + 12.0, cy + 8.0), label + rope_tag, HORIZONTAL_ALIGNMENT_LEFT, 122.0, 21, status_col)


func _draw_lamp_rack() -> void:
	var w := _lamp_rack.size.x
	var cy := 20.0
	var x := w - 12.0
	var small_count := _endless_boats % 10
	var big_count := _endless_boats / 10
	var glow := 0.25 + 0.14 * _beat_pulse

	if _lamp_birth > 0. and small_count == 0:
		var spread := smoothstep(0., .65, _lamp_birth)
		for i in 9:
			_lamp_rack.draw_circle(Vector2(x-(9-i)*18.*spread,cy-12.*sin(PI*spread)), 3.7, Color(1.,.83,.44,spread))
	if big_count > 3:
		_lamp_rack.draw_string(Ink.BRUSH, Vector2(0.,cy+6.), "河灯 %d　舟灯 %d" % [big_count,small_count], HORIZONTAL_ALIGNMENT_RIGHT,w,24,Color("#ffdb91"))
		return
	# 小船灯（1–9）
	for i in small_count:
		_lamp_rack.draw_circle(Vector2(x, cy), 9.5 + 2.0 * _beat_pulse + (7.*_lamp_birth if i == 0 else 0.), Color(0.98, 0.74, 0.34, glow))
		_lamp_rack.draw_circle(Vector2(x, cy), 3.6, Color(1.0, 0.91, 0.66, 0.96))
		x -= 18.0
	# 十进制长明河灯（每满 10 船聚为一盏）
	for i in big_count:
		x -= 6.0
		_lamp_rack.draw_circle(Vector2(x, cy), 14.5 + 3.0 * _beat_pulse, Color(0.98, 0.62, 0.24, glow * 1.15))
		_lamp_rack.draw_circle(Vector2(x, cy), 6.5, Color(1.0, 0.86, 0.52, 0.98))
		_lamp_rack.draw_string(Ink.BRUSH, Vector2(x - 10.0, cy + 7.0), "拾", HORIZONTAL_ALIGNMENT_CENTER, 20.0, 16, Color(0.28, 0.12, 0.06, 0.95))
		x -= 22.0
	if _endless_boats == 0:
		_lamp_rack.draw_string(_lamp_rack.get_theme_default_font(), Vector2(0.0, cy + 6.0), "船上候灯", HORIZONTAL_ALIGNMENT_RIGHT, w, 18, Color(0.91, 0.87, 0.78, 0.72))
	elif _endless_mult > 1.01:
		var mult_text := "×%.2f" % _endless_mult
		_lamp_rack.draw_string(_lamp_rack.get_theme_default_font(), Vector2(0.0, cy + 6.0), mult_text, HORIZONTAL_ALIGNMENT_LEFT, maxf(64.0, x), 18, Color(0.93, 0.73, 0.54, 0.88))


static func _boat_numeral(count: int) -> String:
	const DIGITS := "零壹贰叁肆伍陆柒捌玖"
	if count < 10: return DIGITS[count]
	if count >= 100: return str(count)
	return ("" if count < 20 else DIGITS[count / 10]) + "拾" + ("" if count % 10 == 0 else DIGITS[count % 10])


func show_endless_watergate_result(summary: Dictionary) -> void:
	var rescued := int(summary.get("rescued", summary.get("boats", 0)))
	var best_rescued := int(summary.get("best_rescued", summary.get("best_boats", rescued)))
	var piers := int(summary.get("piers", 0))
	var closest_miss := str(summary.get("closest_miss", ""))
	_modal_title.text = "今夜救起 %s 人 · 渡口灯未熄" % _boat_numeral(rescued)
	var highlights := HBoxContainer.new()
	highlights.name = "WatergateScore"
	highlights.alignment = BoxContainer.ALIGNMENT_CENTER
	highlights.add_theme_constant_override("separation", 18)
	var column := _modal_body.get_parent() as VBoxContainer
	column.add_child(highlights)
	column.move_child(highlights, _modal_body.get_index())
	highlights.add_child(_watergate_seal(summary.rank, false))
	highlights.add_child(Ink.label("总分　%d" % summary.score, 35))
	if summary.is_new_record:
		highlights.add_child(_watergate_seal("新铭", true))

	_modal_body.show()
	_modal_body.add_theme_font_size_override("font_size", 26)
	_modal_body.add_theme_constant_override("line_spacing", 7)
	var miss_line := "\n惜别　%s" % closest_miss if closest_miss != "" else ""
	_modal_body.text = "救起　%d 人（最高 %d）　　渡口　%d\n最高分　%d　　最高连击　%d\n极 %d　良 %d　漏 %d　　符禁　%s%s" % [
		rescued, best_rescued, piers, summary.best_score, summary.max_combo,
		summary.perfect, summary.good, summary.miss,
		"无" if summary.mods.is_empty() else " · ".join(summary.mods), miss_line
	]
	_retry_btn.text = "同路再试"

func _watergate_seal(words: String, record: bool) -> Label:
	var pigment := Ink.RED if record else Ink.BLACK
	var seal := Ink.label(words, 29 if record else 38, Ink.PAPER if record else pigment)
	seal.name = "RecordSeal" if record else "RankSeal"
	seal.accessibility_name = "新纪录" if record else "段位　%s" % words
	seal.add_theme_font_override("font", Ink.BRUSH)
	seal.custom_minimum_size = Vector2(76, 44) if record else Vector2(110, 60)
	seal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var imprint := StyleBoxTexture.new()
	imprint.texture = preload("res://assets/art/seals/watergate_imprints.svg")
	imprint.region_rect = Rect2(104 if record else 0, 0, 104, 56)
	imprint.modulate_color = pigment
	seal.add_theme_stylebox_override("normal", imprint)
	return seal

func show_reward(first: bool, index: int, story_follows: bool = false) -> void:
	_next.visible = not story_follows
	_next.text = "返回行卷" if index == 5 else "进入下一章"
	_result_home.visible = not story_follows and index != 5
	_retry_btn.visible = not story_follows
	if index == 4:
		_modal_body.text += "\n堡外桥头，船家伸手接住了少年。"
	elif index == 5:
		_modal_body.text += "\n第四拍落定。少年在堡外桥头等孩子跟上。"
	if first:
		_casket.chapter = index
		_casket.show()
		_open_casket_btn.show()
		_open_casket_btn.grab_focus()
	else:
		_modal_body.text += "\n已藏符印　%s" % Campaign.REWARDS[index]
		if _next.visible: _next.grab_focus()

func resume_result(index: int) -> void:
	_next.show()
	_retry_btn.show()
	_result_home.visible = index != 5
	_next.grab_focus()

func _open_chest() -> void:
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
	_casket_film.parallel().tween_method(func(amount: float) -> void:
		_paper_mist.set_shader_parameter("reward_light", amount), 0.0, 1.0, .90).set_delay(.36)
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
	Ink.unfold(column)


func _close_practice() -> void:
	_practice_panel.hide()
	_practice_panel.queue_free()
	if _is_paused:
		_pause_panel.show()
		_pause_practice.grab_focus()
	else:
		_modal_panel.show()
		_modal_practice_btn.grab_focus()

func show_demo_clear() -> void:
	_modal_title.text = "四拍鼓谱　·　试演完成"
	_retry_btn.grab_focus()
