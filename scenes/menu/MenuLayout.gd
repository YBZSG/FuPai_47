extends RefCounted

const BODY := preload("res://assets/fonts/LXGWWenKaiLite-Regular.ttf")
const TEXT := Color("#272822")
const SUBTLE := Color("#5b5b53")
const INACTIVE := Color("#77776c")
const RED := Color("#963d2e")
const PAPER := Color("#faf8f1")
const PAPER_BACKGROUND := Color("#f1eee6")
const COVER_TINT := Color(1.027, 1.014, .978, 1.0)


static func column(parent: Control, left: float, right: float, top: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	parent.add_child(box)
	box.anchor_left = left
	box.anchor_right = right
	box.anchor_top = top
	box.anchor_bottom = .93
	return box


static func label(words: String, pixels: int, color := TEXT, brush := false) -> Label:
	var caption := Ink.label(words, pixels, color)
	caption.add_theme_font_override("font", Ink.BRUSH if brush else BODY)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return caption


static func space(parent: Container, height: float) -> void:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size.y = height
	parent.add_child(gap)


static func rule(parent: Container) -> void:
	var separator := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = Color("#bbbeb680")
	line.thickness = 2
	separator.add_theme_stylebox_override("separator", line)
	separator.add_theme_constant_override("separation", 2)
	parent.add_child(separator)


static func paper_panel() -> StyleBoxFlat:
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(PAPER_BACKGROUND, .96)
	paper.border_color = Color("#dad3c4")
	paper.set_border_width_all(1)
	paper.set_corner_radius_all(4)
	paper.shadow_color = Color(TEXT, .24)
	paper.shadow_size = 15
	paper.set_content_margin_all(48)
	return paper


static func focus_line() -> StyleBoxFlat:
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_width_bottom = 3
	focus.border_color = RED
	return focus


static func action(words: String, primary := false) -> Button:
	var action_button := Ink.button(words, primary)
	action_button.custom_minimum_size = Vector2(310, 78)
	action_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	action_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	action_button.add_theme_stylebox_override("focus", focus_line())
	action_button.add_theme_color_override("font_color", PAPER if primary else TEXT)
	action_button.add_theme_color_override("font_focus_color", PAPER if primary else TEXT)
	return action_button
