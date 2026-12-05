extends Control

const Layout := preload("res://scenes/menu/MenuLayout.gd")
const BRUSH_REVEAL := preload("res://scenes/menu/ChapterBrushReveal.gdshader")
const BRUSH_MASK := preload("res://assets/art/menu_ink_oval.png")
const VOLUMES := "一二三四五六"

var rows: Array[Button] = []
var selected := -1
var art := TextureRect.new()
var volume: Label
var chapter_title: Label
var introduction: Label
var lesson: Label
var replay: Button


func _ready() -> void:
	var list := Layout.column(self, .078, .433, .302)
	list.name = "Chapters"
	var preview := Layout.column(self, .50, .922, .166)
	preview.name = "Preview"

	for index in Campaign.TITLES.size():
		list.add_child(_chapter_row(index))
		Layout.rule(list)

	art.name = "Landscape"
	var art_space := Control.new()
	art_space.custom_minimum_size.y = 426
	art_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(art_space)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mask := ShaderMaterial.new()
	mask.shader = BRUSH_REVEAL
	mask.set_shader_parameter("brush_mask", BRUSH_MASK)
	art.material = mask
	art.resized.connect(func() -> void: mask.set_shader_parameter("panel_aspect", art.size.aspect()))
	art_space.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.offset_left = -36
	art.offset_right = 36

	Layout.space(preview, 12)
	volume = Layout.label("", 30, Layout.RED)
	preview.add_child(volume)
	chapter_title = Layout.label("", 61, Layout.TEXT, true)
	preview.add_child(chapter_title)
	Layout.space(preview, 8)
	introduction = Layout.label("", 32)
	introduction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview.add_child(introduction)
	Layout.space(preview, 12)
	lesson = Layout.label("", 26, Layout.SUBTLE)
	lesson.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview.add_child(lesson)

	Layout.space(preview, 16)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 18)
	preview.add_child(actions)
	var enter := Layout.action("入卷演奏", true)
	enter.name = "Play"
	enter.pressed.connect(_play.bind(false))
	actions.add_child(enter)
	replay = Layout.action("重温剧情")
	replay.name = "Replay"
	replay.custom_minimum_size.x = 225
	replay.pressed.connect(_play.bind(true))
	actions.add_child(replay)

	rows[mini(SaveManager.cleared, rows.size() - 1)].grab_focus()


func _chapter_row(index: int) -> Button:
	var row := Button.new()
	row.name = "Chapter%d" % (index + 1)
	row.accessibility_name = "卷%s　%s" % [VOLUMES[index], Campaign.TITLES[index]]
	row.custom_minimum_size.y = 92
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.disabled = index > SaveManager.cleared
	row.focus_mode = Control.FOCUS_NONE if row.disabled else Control.FOCUS_ALL
	rows.append(row)

	var empty := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		row.add_theme_stylebox_override(state, empty)
	row.add_theme_stylebox_override("focus", empty)

	var stroke := Panel.new()
	stroke.name = "Stroke"
	stroke.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stroke.add_theme_stylebox_override("panel", Ink.brush_fill(.95))
	row.add_child(stroke)
	stroke.anchor_right = .76
	stroke.anchor_bottom = 1.0
	stroke.offset_top = 4
	stroke.offset_bottom = -6
	stroke.hide()

	var labels := HBoxContainer.new()
	labels.name = "Labels"
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(labels)
	labels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	labels.offset_left = 20
	labels.offset_right = -25

	var number := Layout.label("卷" + VOLUMES[index], 28, Layout.INACTIVE if row.disabled else Layout.SUBTLE)
	number.name = "Volume"
	number.custom_minimum_size.x = 112
	labels.add_child(number)
	var title := Layout.label(Campaign.TITLES[index], 39, Layout.INACTIVE if row.disabled else Layout.TEXT, true)
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.add_child(title)

	var status_text := "已通关" if index < SaveManager.cleared else ("未解锁" if row.disabled else "当前进度")
	var status_color := Layout.INACTIVE if row.disabled else Layout.SUBTLE
	if index == SaveManager.cleared:
		status_color = Layout.RED
	var status := Layout.label(status_text, 27, status_color)
	labels.add_child(status)

	row.pressed.connect(_select.bind(index))
	row.focus_entered.connect(_select.bind(index))
	return row


func _select(index: int) -> void:
	if index == selected:
		return
	if selected >= 0:
		_highlight(rows[selected], false)
	selected = index
	_highlight(rows[index], true)

	art.texture = load(Campaign.landscape_path(index))
	volume.text = "卷%s · %s" % [VOLUMES[index], Campaign.PLACES[index]]
	chapter_title.text = Campaign.TITLES[index]
	introduction.text = Campaign.INTROS[index]
	var rhythm: Dictionary = Campaign.chart(Campaign.path_for(index))["rhythm_lesson"]
	lesson.text = "本卷新节奏　%s\n%s" % [rhythm["name"], rhythm["count"]]
	replay.visible = index < SaveManager.cleared


func _highlight(row: Button, active: bool) -> void:
	var stroke: Panel = row.get_node("Stroke")
	stroke.visible = active
	var number: Label = row.get_node("Labels/Volume")
	number.add_theme_color_override("font_color", Layout.PAPER if active else Layout.SUBTLE)
	var title: Label = row.get_node("Labels/Title")
	title.add_theme_color_override("font_color", Layout.PAPER if active else Layout.TEXT)


func _play(with_story: bool) -> void:
	GameManager.play_chapter(selected, false, with_story)
