from pathlib import Path

menu_path = Path(r"H:\FuPai-Release-0.5.2\source\scenes\menu\MainMenu.gd")
menu = menu_path.read_text(encoding="utf-8")

def replace_once(original: str, replacement: str) -> None:
    global menu
    if menu.count(original) != 1:
        raise ValueError(f"Expected one match: {original}")
    menu = menu.replace(original, replacement, 1)

def replace_method(name: str, replacement: str) -> None:
    global menu
    start = menu.index(f"func {name}(")
    end = menu.index("\nfunc ", start + 5)
    menu = menu[:start] + replacement.rstrip() + "\n" + menu[end:]

replace_once(
    'const MOBILE_HOME_INK := preload("res://assets/art/menu_ink_oval.tres")',
    '''const MOBILE_HOME_INK := preload("res://assets/art/menu_ink_oval.tres")
const Layout := preload("res://scenes/menu/MenuLayout.gd")
const ChapterMenu := preload("res://scenes/menu/ChapterMenu.gd")
const MenuSettings := preload("res://scenes/menu/MenuSettings.gd")''',
)
replace_once("var mast := VBoxContainer.new()", '''var page_root := Control.new()
var page_content := Control.new()
var page_title: Label''')
replace_once("var paper_wash := TextureRect.new()\nvar book_title: Label\n", "")
replace_once("var offset_text: Label\n", "")

replace_method("_ready", '''func _ready() -> void:
	Conductor.stop_song()
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	landscape_ink.shader = preload("res://scenes/menu/InkBreath.gdshader")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
		_home()''')

replace_method("_position_mobile_menu_button", '''func _position_mobile_controls() -> void:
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
	page_root.offset_bottom = -maxf(screen.y - safe.end.y, 0.0) * ui_scale.y''')

replace_method("_page", '''func _page(heading: String, back: Callable = Callable()) -> void:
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
		mount.anchor_left = COVER_TITLE_CENTER_X - half_width
		mount.anchor_right = COVER_TITLE_CENTER_X + half_width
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

	var title := Layout.label(heading, 53, Layout.TEXT, true)
	title.hide()
	sheet.add_child(title)

func _open_page_content(content: Control) -> void:
	sheet.hide()
	page_content.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)''')

replace_once(
    '''	var b := Ink.button(caption, primary, audible)
	if _page_title.is_empty() or _page_title == MOBILE_MENU:''',
    '''	var on_cover := _page_title.is_empty() or _page_title == MOBILE_MENU
	var b := Ink.button(caption, primary, audible) if on_cover else Layout.action(caption, primary)
	if on_cover:''',
)
replace_once(
    '''	if _last_selection.has(_page_title):
		var item := sheet.get_child(_last_selection[_page_title]) as Control''',
    '''	var index := _last_selection.get(_page_title, -1) as int
	if sheet.visible and index > 0 and index < sheet.get_child_count():
		var item := sheet.get_child(index) as Control''',
)
replace_once('var line := Ink.label(words, 27, Ink.SOFT)', 'var line := Layout.label(words, 32, Layout.SUBTLE)')
replace_method("_chapters", '''func _chapters() -> void:
	_page("选择章节", _home)
	var content := ChapterMenu.new()
	content.name = "ChapterMenu"
	_open_page_content(content)''')
replace_once(
    'book_title.text = "卷%s　·　%s" % ["一二三四五六"[i], Campaign.PLACES[i]]',
    'sheet.add_child(Layout.label("卷%s　·　%s" % ["一二三四五六"[i], Campaign.PLACES[i]], 31, Layout.RED))',
)
replace_once('	_action("返回选章", _go_back)\n', "")
replace_once('	_action("返回见闻录", _go_back)\n', "")
replace_once('''	_action("返回", _go_back)

func _journal''', '''
func _journal''')
replace_once('''	_action("返回", _go_back)

func _entry''', '''
func _entry''')
replace_method("_settings", '''func _settings() -> void:
	_page("设置", _return_to_options)
	var content := MenuSettings.new()
	content.name = "Settings"
	content.calibration_requested.connect(_calibrate.bind(_settings))
	_open_page_content(content)''')
replace_once('	calibration_exit = _action("返回",_go_back)\n', '	calibration_exit.grab_focus()\n')

with menu_path.open("w", encoding="utf-8", newline="\n") as output:
    output.write(menu)
