class_name GameHUD
extends CanvasLayer

## 演奏界面、斩意符纸与结算页

signal pause_toggled(is_paused: bool)
signal fever_orb_clicked()
signal retry_requested()
signal practice_requested()
signal practice_selected(index: int, rate: float)
signal next_requested()
signal difficulty_cycled()
signal auto_fever_toggled()

const HP_SEGMENTS: int = 10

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
var _judge_label: InkVerdict = null
var _hint_time := 0.0
var _judge_detail_label: Label = null
var _judge_timer: float = 0.0
var _judge_ink := ShaderMaterial.new()

var _pause_btn: Button = null
var _resume_btn: Button
var _diff_btn: Button = null
var _fever_mode_btn: Button = null
var _fever_orb: Control = null

var _pause_panel: PanelContainer = null
var _modal_panel: PanelContainer = null
var _modal_title: Label = null
var _modal_body: Label = null
var _modal_practice_btn: Button = null
var _retry_btn: Button


var _practice_allowed: bool = true
var _pause_practice: Button
var _next: Button
var _casket: RewardCasket
var _casket_film: Tween
var _reward_detail: Label
var _result_home: Button
var _practice_panel: PanelContainer
var _stage_label: Label
var _curtain: ColorRect
var _hint: Label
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
			_judge_label.scale = Vector2.ONE*press
			_judge_label.modulate.a = smoothstep(0,.14,_judge_timer)
			_judge_detail_label.modulate.a = _judge_label.modulate.a
	_beat_dots.queue_redraw()
	if _fever_orb != null:
		_fever_orb.queue_redraw()


func _build_ui() -> void:
	var root: Control = Control.new()
	root.name = "RootControl"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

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
	root.add_child(margin)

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

	_diff_btn = _create_ink_button("难度: 侠士")
	_diff_btn.pressed.connect(func() -> void: difficulty_cycled.emit())
	top_bar.add_child(_diff_btn)

	_fever_mode_btn = _create_ink_button("斩: 自动")
	_fever_mode_btn.pressed.connect(func() -> void: auto_fever_toggled.emit())
	top_bar.add_child(_fever_mode_btn)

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
	center_box.add_child(_hp_bar_container)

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

	# 中央判定飘字
	_judge_label = InkVerdict.new()
	_judge_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	root.add_child(_judge_label)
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
	root.add_child(_judge_detail_label)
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
	root.add_child(hints)
	hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hints.offset_top = -65.0
	hints.offset_bottom = -14.0
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.text = ""
	hint_label.hide()
	hint_label.add_theme_font_size_override("font_size", 25)
	hint_label.add_theme_color_override("font_color", Ink.BLACK)
	hint_label.add_theme_constant_override("outline_size",4)
	hint_label.add_theme_color_override("font_outline_color",Color("#fcf3dfe8"))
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
	root.add_child(_fever_orb)

	# 暂停遮罩弹窗
	_curtain = ColorRect.new()
	_curtain.color = Color("#17272166")
	root.add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.hide()
	_pause_panel = _build_center_panel(root, "歇一拍", "")
	var p_vbox: VBoxContainer = _pause_panel.get_child(0) as VBoxContainer
	_resume_btn = _create_ink_button("继续游玩")
	_resume_btn.pressed.connect(_on_pause_pressed)
	p_vbox.add_child(_resume_btn)
	var settings_row := VBoxContainer.new()
	settings_row.alignment = BoxContainer.ALIGNMENT_CENTER
	p_vbox.add_child(settings_row)
	_diff_btn.reparent(settings_row)
	_fever_mode_btn.reparent(settings_row)
	var water_quality := _create_ink_button(GameManager.water_quality_caption())
	water_quality.pressed.connect(func() -> void:
		GameManager.cycle_water_quality()
		water_quality.text = GameManager.water_quality_caption())
	settings_row.add_child(water_quality)
	top_bar.move_child(_pause_btn,0)
	_stage_label.reparent(p_vbox)
	p_vbox.move_child(_stage_label,1)
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_info.alignment = BoxContainer.ALIGNMENT_BEGIN
	_hp_bar_container.alignment = BoxContainer.ALIGNMENT_BEGIN
	var abilities := HBoxContainer.new()
	abilities.alignment = BoxContainer.ALIGNMENT_CENTER
	abilities.add_theme_constant_override("separation",18)
	top_bar.add_child(abilities)
	top_bar.move_child(score_box,-1)
	for chapter in range(1,4):
		if not GameManager.has_art(chapter+1): continue
		var seal := TextureRect.new()
		seal.texture = Campaign.seal_prints[chapter]
		seal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		seal.custom_minimum_size = Vector2(50,50)
		seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal.accessibility_name = Campaign.REWARDS[chapter]
		abilities.add_child(seal)
	var restart_btn: Button = _create_ink_button("从关首重试")
	restart_btn.pressed.connect(func() -> void: retry_requested.emit())
	p_vbox.add_child(restart_btn)
	_pause_practice = _create_ink_button("乐句练习")
	_pause_practice.pressed.connect(func() -> void: practice_requested.emit())
	p_vbox.add_child(_pause_practice)
	var leave := _create_ink_button("返回行卷")
	leave.pressed.connect(GameManager.return_home)
	p_vbox.add_child(leave)
	_pause_panel.visible = false

	# 战败 / 结算弹窗
	_modal_panel = _build_center_panel(root, "胜负已分", "")
	var m_vbox: VBoxContainer = _modal_panel.get_child(0) as VBoxContainer
	_modal_title = m_vbox.get_child(0) as Label
	_modal_body = m_vbox.get_child(1) as Label
	_retry_btn = _create_ink_button("从关首重试")
	_retry_btn.pressed.connect(func() -> void: retry_requested.emit())
	m_vbox.add_child(_retry_btn)
	_modal_practice_btn = _create_ink_button("乐句练习")
	_modal_practice_btn.pressed.connect(func() -> void: practice_requested.emit())
	m_vbox.add_child(_modal_practice_btn)
	_casket = RewardCasket.new()
	_casket.custom_minimum_size = Vector2(258,164)
	_casket.pressed.connect(_open_chest)
	m_vbox.add_child(_casket)
	m_vbox.move_child(_casket,2)
	_casket.hide()
	_reward_detail = Ink.label("",24,Ink.SOFT)
	_reward_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reward_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m_vbox.add_child(_reward_detail)
	m_vbox.move_child(_reward_detail,3)
	_reward_detail.hide()
	_next = Ink.button("继续行路", true)
	_next.pressed.connect(func() -> void: next_requested.emit())
	m_vbox.add_child(_next)
	_next.hide()
	_result_home = _create_ink_button("返回行卷")
	_result_home.pressed.connect(GameManager.return_home)
	m_vbox.add_child(_result_home)
	_modal_panel.visible = false


func _build_center_panel(parent: Control, title_text: String, body_text: String) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_left = -389
	panel.offset_right = 389
	panel.offset_top = -390
	panel.offset_bottom = 390
	panel.mouse_filter = Control.MOUSE_FILTER_STOP

	panel.add_theme_stylebox_override("panel",Ink.folio())
	parent.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var title: Label = Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font",Ink.BRUSH)
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color(0.12, 0.12, 0.14, 1.0))
	vbox.add_child(title)

	var body: Label = Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = body_text
	body.visible = not body_text.is_empty()
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_size_override("font_size", 22)
	body.add_theme_color_override("font_color", Color(0.24, 0.22, 0.20, 1.0))
	vbox.add_child(body)

	return panel


func _create_ink_button(label_text: String) -> Button:
	var btn := Ink.button(label_text)
	btn.custom_minimum_size = Vector2(122, 52)
	btn.add_theme_font_size_override("font_size", 31)
	return btn

func update_hp(current_hp: float, max_hp: float) -> void:
	_hp_ratio = clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)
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
	if _phrase_label != null:
		_phrase_label.text = phrase_name

func set_lesson_hint(words: String, elapsed: float = 0.0) -> void:
	_hint.text = words
	_hint_time = maxf(0.0,3.2-elapsed)
	_hint.modulate.a = smoothstep(0,.34,_hint_time)
	_hint.visible = _hint_time > 0

func on_beat(beat_in_measure: int) -> void:
	_beat_pulse = 1.0
	_beat_index = posmod(beat_in_measure,4)

func _draw_beat_dots() -> void:
	for i in 4:
		var at := Vector2(9+19*i,_beat_dots.size.y*.5)
		var active := _beat_index == i
		var radius := 4.4+(2.7*_beat_pulse if active else 0.0)
		var col := Ink.RED if active else Color("#596252")
		if i==2:
			_beat_dots.draw_arc(at,radius,-.9,4.96,20,col,1.8,true)
		else:
			_beat_dots.draw_circle(at,radius,col,true,-1,true)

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
	_modal_title.text = "力竭败退"
	_modal_body.text = ""
	_modal_body.hide()
	_modal_practice_btn.visible = _practice_allowed
	_curtain.show()
	_modal_panel.visible = true
	_retry_btn.grab_focus()
	Ink.unfold(_modal_panel)


func show_clear_modal(score: int, max_combo: int, perfects: int, goods: int, misses: int) -> void:
	_modal_title.text = Campaign.TITLES[GameManager.chapter]
	_curtain.show()
	_modal_body.show()
	_modal_body.text = "总分　%d　　最高连击　%d\n极 %d　良 %d　失 %d" % [score, max_combo, perfects, goods, misses]
	_modal_practice_btn.visible = false
	_modal_panel.visible = true
	Ink.unfold(_modal_panel)


func _refresh_mode_buttons() -> void:
	if _diff_btn != null:
		_diff_btn.text = "难度　%s" % GameManager.get_difficulty_name()
	if _fever_mode_btn != null:
		_fever_mode_btn.text = "斩意　自动" if GameManager.auto_fever else "斩意　手动"


func _update_fever_orb_mouse_filter() -> void:
	if _fever_orb == null:
		return
	# 架构铁律 3：仅在能量满且设为手动开启 Fever 时拦截点击，其余状态必须 MOUSE_FILTER_IGNORE
	var can_manual_click: bool = (
		_fever_energy >= JudgeEngine.MAX_FEVER
		and not _fever_active
		and not GameManager.auto_fever
	)
	_fever_orb.mouse_filter = Control.MOUSE_FILTER_STOP if can_manual_click else Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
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
		Ink.unfold(_pause_panel)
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
	_modal_body.text = "总分　%d　　最高　%d\n完整轮次　%d" % [points, best, laps]

func show_reward(first: bool, index: int) -> void:
	_next.show()
	_next.text = "返回行卷" if index == 5 else "进入下一章"
	_result_home.visible = index != 5
	if index == 4:
		_modal_body.text += "\n敌将逼近，你退下桥头。船家伸手，把你拉进舟中。"
	elif index == 5:
		_modal_body.text += "\n第四拍落定。你在村口停了一拍，等孩子跟上。\n已解锁无尽模式"
	if first:
		_casket.chapter = index
		_casket.show()
		_casket.grab_focus()
	else:
		_modal_body.text += "\n已藏符印　%s" % Campaign.REWARDS[index]
		_next.grab_focus()

func _open_chest() -> void:
	if _casket.disabled: return
	_casket.disabled = true
	_casket.focus_mode = Control.FOCUS_NONE
	_casket.mouse_default_cursor_shape = Control.CURSOR_ARROW
	var siblings: Array[Control] = []
	for item: Control in _casket.get_parent().get_children():
		if item != _casket and item.visible:
			siblings.append(item)
			item.hide()
	_casket.screening = true
	_casket.caption = ""
	_casket.custom_minimum_size = Vector2(550,455)
	Ink.sound(_casket,"page")
	_casket_film = _casket.create_tween()
	_casket_film.tween_property(_casket,"opened",1.0,float(RewardCasket.FRAMES)/RewardCasket.FPS)
	_casket_film.parallel().tween_callback(Ink.sound.bind(_casket,"seal")).set_delay(19.0/RewardCasket.FPS)
	_casket_film.tween_callback(func() -> void: _casket.caption = Campaign.REWARDS[_casket.chapter])
	_casket_film.tween_property(_casket,"unfolded",1.0,.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_casket_film.tween_interval(.53)
	_casket_film.tween_callback(func() -> void:
		_casket.screening = false
		_casket.custom_minimum_size = Vector2(258,164)
		for item in siblings: item.show()
		_reward_detail.text = Campaign.REWARD_DETAILS[_casket.chapter]
		_reward_detail.show()
		_next.grab_focus())

func show_practice(phrases: Array[Dictionary], last: int) -> void:
	_pause_panel.hide()
	_modal_panel.hide()
	_curtain.show()
	_practice_panel = _build_center_panel($RootControl, "乐句练习", "")
	Ink.unfold(_practice_panel)
	var col := _practice_panel.get_child(0) as VBoxContainer
	var choice := OptionButton.new()
	choice.custom_minimum_size.y = 60
	for i in range(last + 1):
		choice.add_item(str(phrases[i]["name"]))
	choice.select(last)
	col.add_child(choice)
	choice.grab_focus()
	var speed := OptionButton.new()
	for rate: String in ["原速　1.00×","慢练　0.75×","拆拍　0.50×"]:
		speed.add_item(rate)
	speed.select(1)
	speed.custom_minimum_size.y = 60
	col.add_child(speed)
	var start := Ink.button("开始循环", true)
	start.pressed.connect(func() -> void: practice_selected.emit(choice.selected, [1.0,0.75,0.5][speed.selected]))
	col.add_child(start)
	var back := Ink.button("返回")
	back.pressed.connect(_close_practice)
	col.add_child(back)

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
