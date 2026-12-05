extends Control

const HOME_COVER := preload("res://assets/art/menu_cover.jpg")
const COVER_TITLE_CENTER_X := .48
const MOBILE_WORDMARK_CENTER := Vector2(785.5, 273.0)
const MOBILE_RING_DIAMETER := 550.0
const INK_RING := preload("res://assets/art/ink_circle.png")
const COVER_WORDMARK := preload("res://scenes/loading/CoverWordmark.tscn")
const MOBILE_MENU := "菜单"
const MOBILE_HOME_INK := preload("res://assets/art/menu_ink_oval.tres")
const Layout := preload("res://scenes/menu/MenuLayout.gd")
const ChapterMenu := preload("res://scenes/menu/ChapterMenu.gd")
const MenuSettings := preload("res://scenes/menu/MenuSettings.gd")

var page_root := Control.new()
var page_content := Control.new()
var page_title: Label
var mount := CenterContainer.new()
var panel := PanelContainer.new()
var calibration_exit: Button
var _back_page: Callable
var _page_title := ""
var _last_selection: Dictionary[String, int] = {}
var tap_pulse: Label
var sheet := BoxContainer.new()
var mobile := GameManager.uses_touch_ui()
var mobile_menu_button := Ink.button(MOBILE_MENU)
var bg := TextureRect.new()
var _mobile_title_ring: Node2D
var _mobile_wordmark: TextureRect
var beat_hint: Label
var taps: Array[float] = []
var landscape_ink := ShaderMaterial.new()
var wind_time := 0.0
var calibration := false
var last_tap_beat: int = -1

var idle_seconds := 0.0
var standby := false
var wake_hint := Layout.label("轻触或按任意键继续", 32, Layout.TEXT)

func _ready() -> void:
	Conductor.stop_song()
	SceneLoader.play_standby()
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	landscape_ink.shader = preload("res://scenes/menu/InkBreath.gdshader")
	landscape_ink.set_shader_parameter("paper_color", Layout.PAPER_BACKGROUND)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if mobile:
		_mobile_title_ring = Node2D.new()
		_mobile_title_ring.name = "TitleRing"
		add_child(_mobile_title_ring)
		_mobile_title_ring.hide()
		var stroke := Sprite2D.new()
		stroke.texture = INK_RING
		stroke.modulate.a = .24
		_mobile_title_ring.add_child(stroke)
		var start := deg_to_rad(-24.0)
		stroke.rotation = start
		stroke.create_tween().set_loops().tween_property(stroke, "rotation", start + TAU, 8.0).from(start)
		_mobile_wordmark = COVER_WORDMARK.instantiate() as TextureRect
		_mobile_wordmark.self_modulate = Layout.COVER_TINT
		add_child(_mobile_wordmark)
		_mobile_wordmark.hide()
	add_child(wake_hint)
	wake_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	wake_hint.offset_top = -108.0
	wake_hint.offset_bottom = -44.0
	wake_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wake_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wake_hint.hide()
	add_child(mount)
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mount.add_child(panel)
	panel.add_child(sheet)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mobile_menu_button)
	mobile_menu_button.hide()
	mobile_menu_button.custom_minimum_size = Vector2(166, 110)
	mobile_menu_button.add_theme_font_size_override("font_size", 44)
	mobile_menu_button.pressed.connect(_mobile_menu)
	if mobile:
		mobile_menu_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		resized.connect(_position_mobile_controls)

	add_child(page_root)
	page_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_root.add_child(page_content)
	page_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page_content.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var mast := Layout.column(page_root, .078, .50, .132)
	page_title = Layout.label("", 81, Layout.TEXT, true)
	mast.add_child(page_title)
	Layout.space(mast, 8)
	var rule := ColorRect.new()
	rule.color = Layout.RED
	rule.custom_minimum_size = Vector2(62, 4)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mast.add_child(rule)

	calibration_exit = Layout.action("‹  返回")
	calibration_exit.name = "Back"
	calibration_exit.alignment = HORIZONTAL_ALIGNMENT_LEFT
	calibration_exit.custom_minimum_size = Vector2(166, 76)
	calibration_exit.add_theme_font_override("font", Layout.BODY)
	calibration_exit.add_theme_font_size_override("font_size", 34)
	calibration_exit.pressed.connect(_go_back)
	page_root.add_child(calibration_exit)
	calibration_exit.anchor_left = .078
	calibration_exit.anchor_right = .078
	calibration_exit.offset_left = -8
	calibration_exit.offset_right = 158
	calibration_exit.offset_top = 49
	calibration_exit.offset_bottom = 125
	if mobile:
		_position_mobile_controls()
	if GameManager.next_intro >= 0:
		_intro(GameManager.next_intro)
		GameManager.next_intro = -1
	else:
		_home()

func _position_mobile_controls() -> void:
	var safe := DisplayServer.get_display_safe_area()
	var screen := Vector2(get_window().size)
	var ui_scale := get_viewport_rect().size / screen
	var right_inset := maxf(screen.x - safe.end.x, 0.0) * ui_scale.x
	var top_inset := maxf(safe.position.y, 0.0) * ui_scale.y
	mobile_menu_button.offset_right = -44.0 - right_inset
	mobile_menu_button.offset_left = mobile_menu_button.offset_right - mobile_menu_button.custom_minimum_size.x
	mobile_menu_button.offset_top = 12.0 + top_inset
	mobile_menu_button.offset_bottom = mobile_menu_button.offset_top + mobile_menu_button.custom_minimum_size.y
	page_root.offset_left = maxf(safe.position.x, 0.0) * ui_scale.x
	page_root.offset_top = top_inset
	page_root.offset_right = -right_inset
	page_root.offset_bottom = -maxf(screen.y - safe.end.y, 0.0) * ui_scale.y
	wake_hint.offset_top = page_root.offset_bottom - 108.0
	wake_hint.offset_bottom = page_root.offset_bottom - 44.0
	if bg.texture == HOME_COVER:
		_fit_mobile_cover()

func _fit_mobile_cover() -> void:
	# The wordmark is painted into the cover a little left of the image midpoint.
	var cover_scale := maxf(size.x / (2.0 * MOBILE_WORDMARK_CENTER.x), size.y / HOME_COVER.get_height())
	var cover_size := HOME_COVER.get_size() * cover_scale
	var center_y := size.y * (.392 if _page_title.is_empty() else .275)
	var top := clampf(center_y - MOBILE_WORDMARK_CENTER.y * cover_scale, size.y - cover_size.y, 0.0)
	bg.size = cover_size
	bg.position = Vector2(size.x * .5 - MOBILE_WORDMARK_CENTER.x * cover_scale, top)
	_mobile_title_ring.position = bg.position + MOBILE_WORDMARK_CENTER * cover_scale
	var diameter := minf(MOBILE_RING_DIAMETER * cover_scale, _mobile_title_ring.position.y * 1.94)
	_mobile_title_ring.scale = Vector2.ONE * (diameter / INK_RING.get_width())
	var wordmark_rect := (_mobile_wordmark.texture as AtlasTexture).region
	_mobile_wordmark.position = bg.position + wordmark_rect.position * cover_scale
	_mobile_wordmark.size = wordmark_rect.size * cover_scale

func _page(heading: String, back: Callable = Callable()) -> void:
	var selected := get_viewport().gui_get_focus_owner()
	if selected != null and selected.get_parent() == sheet:
		_last_selection[_page_title] = selected.get_index()
	idle_seconds = 0.0
	standby = false
	wake_hint.hide()
	_page_title = heading
	_back_page = back
	var home := heading.is_empty()
	var mobile_home := home and mobile
	var on_cover := home or heading == MOBILE_MENU
	bg.texture = HOME_COVER if on_cover else Ink.landscape(0)
	bg.flip_h = not on_cover
	bg.material = null if on_cover else landscape_ink
	bg.self_modulate = Layout.COVER_TINT if on_cover else Color.WHITE
	if mobile:
		_mobile_title_ring.visible = mobile_home
		_mobile_wordmark.visible = mobile_home
		if on_cover:
			bg.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			bg.stretch_mode = TextureRect.STRETCH_SCALE
			_fit_mobile_cover()
		else:
			bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	page_root.visible = not on_cover
	mount.visible = on_cover
	mobile_menu_button.visible = mobile_home
	calibration_exit.visible = back.is_valid()
	page_title.text = heading

	for item: Node in page_content.get_children():
		page_content.remove_child(item)
		item.queue_free()
	for item: Node in sheet.get_children():
		sheet.remove_child(item)
		item.queue_free()
	sheet.show()
	var parent: Control = panel if on_cover else page_root
	if sheet.get_parent() != parent:
		sheet.reparent(parent, false)
	sheet.vertical = not mobile_home
	sheet.alignment = BoxContainer.ALIGNMENT_CENTER if on_cover else BoxContainer.ALIGNMENT_BEGIN
	if on_cover:
		var half_width := .26 if mobile_home else .135
		var center := .5 if mobile else COVER_TITLE_CENTER_X
		mount.anchor_left = center - half_width
		mount.anchor_right = center + half_width
		mount.anchor_top = .795 if mobile_home else .405
		mount.anchor_bottom = .95 if mobile_home else (.90 if mobile else .85)
		sheet.add_theme_constant_override("separation", 84 if mobile_home else 4)
	else:
		sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sheet.anchor_left = .078
		sheet.anchor_right = .49
		sheet.anchor_top = .302
		sheet.anchor_bottom = .93
		sheet.add_theme_constant_override("separation", 13)
	if calibration:
		Conductor.stop_song()
		calibration = false
		SceneLoader.play_standby()

	var title := Layout.label(heading, 53, Layout.TEXT, true)
	title.hide()
	sheet.add_child(title)

func _open_page_content(content: Control) -> void:
	sheet.hide()
	page_content.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _action(caption: String, fn: Callable, primary: bool = false, audible: bool = true) -> Button:
	var on_cover := _page_title.is_empty() or _page_title == MOBILE_MENU
	var b := Ink.button(caption, primary, audible) if on_cover else Layout.action(caption, primary)
	if on_cover:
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
	var index := _last_selection.get(_page_title, -1) as int
	if sheet.visible and index > 0 and index < sheet.get_child_count():
		var item := sheet.get_child(index) as Control
		if item.focus_mode != Control.FOCUS_NONE:
			item.grab_focus()

func _copy(words: String) -> Label:
	var line := Layout.label(words, 32, Layout.SUBTLE)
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
	_page("选择章节", _home)
	var content := ChapterMenu.new()
	content.name = "ChapterMenu"
	_open_page_content(content)

func _intro(i: int) -> void:
	_page(Campaign.TITLES[i],_chapters)
	bg.texture = Ink.landscape(Campaign.PLATES[i])
	sheet.add_child(Layout.label("卷%s　·　%s" % ["一二三四五六"[i], Campaign.PLACES[i]], 31, Layout.RED))
	var lesson: Dictionary = Campaign.chart(Campaign.path_for(i))["rhythm_lesson"]
	_copy(Campaign.INTROS[i] + "\n\n本卷新节奏　%s\n%s" % [lesson["name"], lesson["count"]])
	_action("入卷演奏", GameManager.play_chapter.bind(i), true)
	if i < SaveManager.cleared:
		_action("重温剧情", GameManager.play_chapter.bind(i, false, true))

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

func _journal() -> void:
	_page("见闻录", _return_to_options)
	if not SaveManager.village_learned:
		_copy("走完宁村与山径的序章，第一则见闻便会写入此卷。")
	else:
		for i in range(mini(SaveManager.cleared + 1, 6)):
			if i == SaveManager.cleared and i > 0:
				break
			_action(Campaign.ENTRIES[i][0], _entry.bind(i))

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

func _settings() -> void:
	_page("设置", _return_to_options)
	var content := MenuSettings.new()
	content.name = "Settings"
	content.calibration_requested.connect(_calibrate.bind(_settings))
	_open_page_content(content)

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
	calibration_exit.grab_focus()
	taps.clear()
	last_tap_beat = -1
	calibration = true
	SceneLoader.standby_music.stream_paused = true
	Conductor.play_stream(BeatGenerator.calibration_clicks(),120,0,0,1,true)

func _process(delta: float) -> void:
	if _page_title.is_empty() and not standby:
		idle_seconds += delta
		if idle_seconds >= 45.0:
			standby = true
			mount.hide()
			mobile_menu_button.hide()
			wake_hint.show()
	wind_time += delta
	landscape_ink.set_shader_parameter("breath",wind_time)
	if calibration:
		var pulse := 1.0-smoothstep(0,.46,Conductor.get_beat_progress())
		tap_pulse.pivot_offset = tap_pulse.size*.5
		tap_pulse.scale = Vector2.ONE*(1.0+.078*pulse)
		tap_pulse.modulate = Ink.SOFT.lerp(Ink.RED,pulse)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event.is_pressed():
		idle_seconds = 0.0
	if standby:
		if event.is_pressed():
			standby = false
			wake_hint.hide()
			mount.show()
			mobile_menu_button.visible = mobile
			(sheet.get_child(2 if SaveManager.has_story else 1) as Button).grab_focus()
		get_viewport().set_input_as_handled()
		return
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
