extends Control

const HOME_COVER := preload("res://assets/art/menu_cover.jpg")
const MOBILE_MENU := "菜单"
const MOBILE_HOME_INK := preload("res://assets/art/menu_ink_oval.tres")

var mast := VBoxContainer.new()
var mount := CenterContainer.new()
var panel := PanelContainer.new()
var calibration_exit: Button
var _back_page: Callable
var _page_title := ""
var _last_selection: Dictionary[String, int] = {}
var tap_pulse: Label
var sheet := BoxContainer.new()
var mobile := OS.has_feature("mobile")
var mobile_menu_button := Ink.button(MOBILE_MENU)
var bg := TextureRect.new()
var paper_wash := TextureRect.new()
var book_title: Label
var beat_hint: Label
var offset_text: Label
var taps: Array[float] = []
var landscape_ink := ShaderMaterial.new()
var wind_time := 0.0
var calibration := false
var last_tap_beat: int = -1

func _ready() -> void:
	Conductor.stop_song()
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	landscape_ink.shader = preload("res://scenes/menu/InkBreath.gdshader")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 题字留在淡纸上，卷首的浓松移到右侧。
	var wash := GradientTexture2D.new()
	wash.gradient = Gradient.new()
	wash.gradient.offsets = PackedFloat32Array([0.0,0.37,0.70])
	wash.gradient.colors = PackedColorArray([Color("#f6efdfed"),Color("#f6efdfd4"),Color("#f6efdf00")])
	paper_wash.texture = wash
	paper_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(paper_wash)
	paper_wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(mast)
	mast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	mast.offset_left = 255
	mast.offset_top = -127
	mast.add_theme_constant_override("separation", 5)
	var title := Ink.label("符拍", 184,Color("#17241d"))
	title.add_theme_font_override("font",Ink.BRUSH)
	mast.add_child(title)
	var rule := ColorRect.new()
	rule.color = Ink.RED
	rule.custom_minimum_size = Vector2(75, 4)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mast.add_child(rule)
	book_title = Ink.label("", 32, Ink.SOFT)
	mast.add_child(book_title)
	add_child(mount)
	mount.anchor_left = 0.44
	mount.anchor_right = 0.97
	mount.anchor_bottom = 1.0
	panel.custom_minimum_size = Vector2(810,650)
	var paper := Ink.folio()
	panel.add_theme_stylebox_override("panel", paper)
	mount.add_child(panel)
	sheet.add_theme_constant_override("separation", 13)
	panel.add_child(sheet)
	sheet.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(mobile_menu_button)
	mobile_menu_button.hide()
	mobile_menu_button.custom_minimum_size = Vector2(166, 110)
	mobile_menu_button.add_theme_font_size_override("font_size", 44)
	mobile_menu_button.pressed.connect(_mobile_menu)
	if mobile:
		mobile_menu_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		resized.connect(_position_mobile_menu_button)
		_position_mobile_menu_button()
	if GameManager.next_intro >= 0:
		_intro(GameManager.next_intro)
		GameManager.next_intro = -1
	else:
		_home()

func _position_mobile_menu_button() -> void:
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var screen := Vector2(get_window().size)
	var ui_scale := get_viewport_rect().size / screen
	var right_inset := maxf(screen.x - safe.end.x, 0.0) * ui_scale.x
	var top_inset := maxf(safe.position.y, 0.0) * ui_scale.y
	mobile_menu_button.offset_right = -44.0 - right_inset
	mobile_menu_button.offset_left = mobile_menu_button.offset_right - mobile_menu_button.custom_minimum_size.x
	mobile_menu_button.offset_top = 12.0 + top_inset
	mobile_menu_button.offset_bottom = mobile_menu_button.offset_top + mobile_menu_button.custom_minimum_size.y

func _page(heading: String, back: Callable = Callable()) -> void:
	var selected := get_viewport().gui_get_focus_owner()
	if selected != null and selected.get_parent() == sheet:
		_last_selection[_page_title] = selected.get_index()
	_page_title = heading
	_back_page = back
	var home := heading.is_empty()
	var mobile_home := home and mobile
	var on_cover := home or heading == MOBILE_MENU
	bg.texture = HOME_COVER if on_cover else Ink.landscape(0)
	bg.flip_h = not on_cover
	bg.material = null if on_cover else landscape_ink
	paper_wash.visible = not on_cover
	mast.visible = not on_cover
	mobile_menu_button.visible = mobile_home
	book_title.text = ""
	sheet.vertical = not mobile_home
	if on_cover:
		mount.anchor_left = .16 if mobile_home else .34
		mount.anchor_right = .68 if mobile_home else .61
		mount.anchor_top = .795 if mobile_home else .405
		mount.anchor_bottom = .95 if mobile_home else (.90 if mobile else .85)
		panel.custom_minimum_size = Vector2.ZERO
		panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		sheet.add_theme_constant_override("separation", 84 if mobile_home else 4)
	else:
		mount.anchor_left = .44
		mount.anchor_right = .97
		mount.anchor_top = 0
		mount.anchor_bottom = 1
		mast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
		mast.offset_left = 215
		mast.offset_top = -127
		panel.custom_minimum_size = Vector2(810,650)
		panel.add_theme_stylebox_override("panel",Ink.folio())
		sheet.add_theme_constant_override("separation", 13)
	if calibration:
		Conductor.stop_song()
		calibration = false
	for item: Node in sheet.get_children():
		sheet.remove_child(item)
		item.queue_free()
	var title := Ink.label(heading, 53)
	title.add_theme_font_override("font",Ink.BRUSH)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.visible = not on_cover
	sheet.add_child(title)
	Ink.unfold(sheet.get_parent() as Control)

func _action(caption: String, fn: Callable, primary: bool = false, audible: bool = true) -> Button:
	var b := Ink.button(caption, primary, audible)
	if _page_title.is_empty() or _page_title == MOBILE_MENU:
		var touch_home := mobile and _page_title.is_empty()
		b.custom_minimum_size = Vector2(350, 118) if touch_home else Vector2(260, 88 if mobile else 50)
		b.add_theme_font_size_override("font_size", 52 if touch_home else (38 if mobile else 34))
		var plain := b.get_theme_stylebox("disabled")
		plain.content_margin_top = 2.0
		plain.content_margin_bottom = 2.0
		b.add_theme_stylebox_override("normal", plain)
		if touch_home:
			for state: String in ["focus", "hover", "pressed"]:
				b.add_theme_stylebox_override(state, MOBILE_HOME_INK)
		else:
			b.add_theme_stylebox_override("focus", Ink.brush_fill(.94))
		if mobile:
			b.add_theme_color_override("font_disabled_color", Color("#62655f"))
			b.add_theme_color_override("font_outline_color", Color("#eef0e8b8"))
			b.add_theme_constant_override("outline_size", 3)
		b.add_theme_color_override("font_color", Ink.BLACK)
		b.add_theme_color_override("font_focus_color", Ink.PAPER)
	b.pressed.connect(fn)
	sheet.add_child(b)
	if primary or get_viewport().gui_get_focus_owner() == null:
		b.grab_focus()
	return b

func _go_back() -> void:
	_back_page.call()
	if _last_selection.has(_page_title):
		var item := sheet.get_child(_last_selection[_page_title]) as Control
		if item.focus_mode != Control.FOCUS_NONE:
			item.grab_focus()

func _copy(words: String) -> Label:
	var line := Ink.label(words, 27, Ink.SOFT)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sheet.add_child(line)
	return line

func _home() -> void:
	_page("")
	_action("新游戏", _new_game, not SaveManager.has_story)
	var resume := _action("继续游戏", _chapters, SaveManager.has_story)
	resume.disabled = not SaveManager.has_story
	if resume.disabled: resume.focus_mode = Control.FOCUS_NONE
	if mobile:
		return
	_options()
	_action("路径编排器", SceneLoader.open.bind(GameManager.EDITOR_SCENE))
	_action("退出游戏", get_tree().quit)

func _mobile_menu() -> void:
	_page(MOBILE_MENU, _home)
	_options()
	_action("退出游戏", get_tree().quit)
	_action("返回", _go_back)

func _options() -> void:
	_action("见闻录", _journal)
	_action("节拍校准", _calibrate.bind(_return_to_options))
	_action("设置", _settings)

func _return_to_options() -> void:
	if mobile:
		_mobile_menu()
	else:
		_home()

func _new_game() -> void:
	if not SaveManager.has_story:
		_begin()
		return
	_page("另起一卷",_home)
	_copy("重新建档将覆盖当前故事进度、通关记录和符印。")
	_action("保留旧卷", _go_back, true)
	_action("确认重新建档", _begin)

func _begin() -> void:
	SaveManager.start_story()
	GameManager.play_chapter(0)

func _chapters() -> void:
	_page("选择章节",_home)
	for i in range(mini(SaveManager.cleared + 1, 6)):
		_action("%s　·　%s" % [Campaign.PLACES[i], Campaign.TITLES[i]], _intro.bind(i), i == mini(SaveManager.cleared, 5))
	_action("返回", _go_back)

func _intro(i: int) -> void:
	_page(Campaign.TITLES[i],_chapters)
	bg.texture = Ink.landscape(Campaign.PLATES[i])
	book_title.text = "卷%s　·　%s" % ["一二三四五六"[i], Campaign.PLACES[i]]
	var lesson: Dictionary = Campaign.chart(Campaign.path_for(i))["rhythm_lesson"]
	_copy(Campaign.INTROS[i] + "\n\n本卷新节奏　%s\n%s" % [lesson["name"], lesson["count"]])
	_action("入卷演奏", GameManager.play_chapter.bind(i), true)
	if i < SaveManager.cleared:
		_action("重温剧情", GameManager.play_chapter.bind(i, false, true))
	_action("返回选章", _go_back)

func _endless() -> void:
	_page("追舟 · 无尽模式", _return_to_options)
	bg.texture = Ink.landscape(Campaign.PLATES[5])
	if SaveManager.cleared == 6:
		var diff_key := GameManager.get_difficulty_key()
		var rec := SaveManager.get_endless_record(diff_key)
		var best_score := int(rec.get("best_score", 0))
		var best_rescued := int(rec.get("best_boats", 0))
		var best_piers := int(rec.get("best_piers", 0))
		var best_rank := str(rec.get("best_rank", "问津"))
		var mult := GameManager.get_endless_mod_multiplier()
		var legacy := "　旧版最高 %d 分" % SaveManager.legacy_endless_score if SaveManager.legacy_endless_score > 0 else ""
		_copy("水门已开，沿岸追舟击敌。暖金提灯拍可抢救乡人并抢前船位。\n最高救起 %d 人 · 过 %d 渡 · %d 分 · %s%s\n符禁 %d / 3　×%.2f" % [
			best_rescued, best_piers, best_score, best_rank, legacy, GameManager.active_endless_mod_names().size(), mult])
		_action("难度　%s" % GameManager.get_difficulty_name(), func() -> void:
			GameManager.cycle_difficulty()
			_endless()
		)
		for item: Dictionary in GameManager.ENDLESS_MOD_DEFS:
			var mod_id := str(item["id"])
			var active := bool(GameManager.endless_mods.get(mod_id, false))
			var mark := "■" if active else "□"
			var label := "%s %s（+%d%%）· %s" % [mark, str(item["name"]), int(round(float(item["bonus"]) * 100.0)), str(item["desc"])]
			var option := _action(label, func() -> void:
				GameManager.toggle_endless_mod(mod_id)
				_endless()
			)
			option.disabled = not active and GameManager.active_endless_mod_names().size() >= 3
		_action("开闸追舟", GameManager.play_chapter.bind(5, true), true)
	else:
		_copy("通关第六章《江上留一拍》后开放。")
	_action("返回", _go_back)

func _journal() -> void:
	_page("见闻录", _return_to_options)
	if not SaveManager.village_learned:
		_copy("走完宁村与山径的序章，第一则见闻便会写入此卷。")
	else:
		for i in range(mini(SaveManager.cleared + 1, 6)):
			if i == SaveManager.cleared and i > 0:
				break
			_action(Campaign.ENTRIES[i][0], _entry.bind(i))
	_action("返回", _go_back)

func _entry(i: int) -> void:
	_page(Campaign.ENTRIES[i][0],_journal)
	bg.texture = Ink.landscape(Campaign.PLATES[i])
	_copy(Campaign.ENTRIES[i][1])
	if i < SaveManager.cleared:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",22)
		sheet.add_child(row)
		var seal := TextureRect.new()
		seal.texture = Campaign.seal_prints[i]
		seal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		seal.custom_minimum_size = Vector2(104,104)
		seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(seal)
		var legend := VBoxContainer.new()
		legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		legend.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(legend)
		var name_label := Ink.label(Campaign.REWARDS[i],34)
		name_label.add_theme_font_override("font",Ink.BRUSH)
		legend.add_child(name_label)
		var detail := Ink.label(Campaign.REWARD_DETAILS[i],23,Ink.SOFT)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		legend.add_child(detail)
		_copy("本章最高分　%d" % int(SaveManager.best_scores.get(Campaign.IDS[i], 0)))
	_action("返回见闻录", _go_back)

func _settings() -> void:
	_page("演奏设置", _return_to_options)
	var difficulty := _action("难度　"+GameManager.get_difficulty_name(),GameManager.cycle_difficulty)
	difficulty.pressed.connect(func() -> void: difficulty.text = "难度　"+GameManager.get_difficulty_name())
	var fever := _action("斩意　自动" if GameManager.auto_fever else "斩意　手动",func() -> void: GameManager.set_auto_fever(not GameManager.auto_fever))
	fever.pressed.connect(func() -> void: fever.text = "斩意　自动" if GameManager.auto_fever else "斩意　手动")
	var water_quality := _action(GameManager.water_quality_caption(), GameManager.cycle_water_quality)
	water_quality.pressed.connect(func() -> void: water_quality.text = GameManager.water_quality_caption())
	offset_text = _copy("音频偏移　%+d ms" % roundi(GameManager.audio_offset_ms))
	var slider := HSlider.new()
	slider.min_value = -200
	slider.max_value = 200
	slider.step = 1
	slider.value = GameManager.audio_offset_ms
	slider.custom_minimum_size.y = 42
	slider.draw.connect(func() -> void:
		if slider.has_focus():
			slider.draw_style_box(slider.get_theme_stylebox("focus","Button"), Rect2(Vector2.ZERO,slider.size)))
	slider.value_changed.connect(func(v: float) -> void:
		GameManager.audio_offset_ms = v
		offset_text.text = "音频偏移　%+d ms" % roundi(v)
		SaveManager.save_data())
	sheet.add_child(slider)
	_action("节拍校准", _calibrate.bind(_settings))
	_action("试演初版四拍鼓谱", GameManager.play_original)
	_action("返回", _go_back)

func _calibrate(back: Callable) -> void:
	_page("节拍校准",back)
	var help := _copy("听到木鱼就轻点屏幕，或按空格。")
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tap_pulse = Ink.label("拍",107)
	tap_pulse.add_theme_font_override("font",Ink.BRUSH)
	tap_pulse.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(tap_pulse)
	beat_hint = Ink.label("0 / 6",34)
	beat_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(beat_hint)
	calibration_exit = _action("返回",_go_back)
	taps.clear()
	last_tap_beat = -1
	calibration = true
	Conductor.play_stream(BeatGenerator.calibration_clicks(),120,0,0,1,true)

func _process(delta: float) -> void:
	wind_time += delta
	landscape_ink.set_shader_parameter("breath",wind_time)
	if calibration:
		var pulse := 1.0-smoothstep(0,.46,Conductor.get_beat_progress())
		tap_pulse.pivot_offset = tap_pulse.size*.5
		tap_pulse.scale = Vector2.ONE*(1.0+.078*pulse)
		tap_pulse.modulate = Ink.SOFT.lerp(Ink.RED,pulse)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.is_action_pressed(&"ui_cancel") and _back_page.is_valid():
		get_viewport().set_input_as_handled()
		_go_back()
		return
	if not calibration or event.device == InputEvent.DEVICE_ID_EMULATION: return
	if event is InputEventKey:
		if not event.pressed or event.echo: return
		if event.keycode != KEY_SPACE: return
	elif event is InputEventMouseButton or event is InputEventScreenTouch:
		if not event.pressed: return
		if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT: return
		if calibration_exit.get_global_rect().has_point(event.position): return
	else: return
	get_viewport().set_input_as_handled()
	_record_tap(Conductor.playback_time_ms())

func _record_tap(ms: float) -> void:
	if not calibration or ms < 0: return
	var beat := roundi(ms / 500.0)
	var slot := posmod(beat, 8)
	if slot == last_tap_beat: return
	last_tap_beat = slot
	taps.append(beat*500.0-ms)
	beat_hint.text = "%d / 6" % taps.size()
	if taps.size() == 6:
		taps.sort()
		GameManager.audio_offset_ms = clampf(roundf((taps[2]+taps[3])*.5),-200,200)
		SaveManager.save_data()
		_page("校准完成",_back_page)
		var value := Ink.label("%+d ms" % roundi(GameManager.audio_offset_ms),47)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sheet.add_child(value)
		_action("完成",_go_back,true)
		_action("重新校准",_calibrate.bind(_back_page))
