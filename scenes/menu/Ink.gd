class_name Ink
extends RefCounted

const BRUSH := preload("res://assets/fonts/brush.ttf")
const ZHAN := preload("res://assets/art/zhan_ink.svg")
const SWIPE := preload("res://assets/art/menu_brush.png")
const LEAF := preload("res://assets/art/album_leaf.png")
static var ui_sounds := {}
static var _ui_click_seq := 0
const LANDSCAPES := preload("res://assets/art/landscapes.png")
const TRAVELER := preload("res://assets/art/traveler_ink.png")
const BLACK := Color("#26332e")
const SOFT := Color("#53635a")
const RED := Color("#963e31")
const PAPER := Color("#f5eddf")

static func landscape(index: int) -> AtlasTexture:
	if index == 0: return ValleyArt.landscape(0)
	var image := AtlasTexture.new()
	image.atlas = LANDSCAPES
	image.region = Rect2((index % 2) * 683 + 2, floori(index / 2.0) * 384 + 2, 679, 380)
	image.filter_clip = true
	return image

static func box(fill: Color, border: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(1)
	s.content_margin_left = 26
	s.content_margin_right = 26
	s.content_margin_top = 9
	s.content_margin_bottom = 9
	return s

static func folio() -> StyleBoxTexture:
	var page := StyleBoxTexture.new()
	page.texture = LEAF
	var factor := float(LEAF.get_width())/1122.0
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		page.set_texture_margin(side, [125.,109.,160.,117.][side]*factor)
		page.set_content_margin(side,[78.,61.,111.,61.][side])
	return page

static func brush_fill(alpha: float = 1.0) -> StyleBoxTexture:
	var fill := StyleBoxTexture.new()
	fill.texture = SWIPE
	var sx := float(SWIPE.get_width())/2172.0
	fill.region_rect = Rect2(7*sx,147*sx,2159*sx,413*sx)
	fill.modulate_color = Color(1,1,1,alpha)
	fill.set_content_margin_all(8)
	return fill

static func button(caption: String, primary: bool = false, audible: bool = true) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size = Vector2(302, 63)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font",BRUSH)
	b.add_theme_font_size_override("font_size", 37)
	var empty := StyleBoxEmpty.new()
	empty.set_content_margin_all(8)
	var rest: StyleBox = brush_fill(.91) if primary else empty
	b.add_theme_stylebox_override("normal",rest)
	b.add_theme_stylebox_override("hover",brush_fill(.86))
	b.add_theme_stylebox_override("pressed",brush_fill())
	b.add_theme_stylebox_override("disabled",empty)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = RED
	focus.border_width_left = 3
	b.add_theme_stylebox_override("focus",focus)
	b.add_theme_color_override("font_color", PAPER if primary else BLACK)
	b.add_theme_color_override("font_hover_color", PAPER)
	b.add_theme_color_override("font_pressed_color", PAPER)
	b.add_theme_color_override("font_disabled_color", Color("#817e72"))
	if audible: b.pressed.connect(func() -> void: sound(b,"seal" if primary else "page"))
	return b

static func unfold(item: Control) -> void:
	item.pivot_offset = item.size*.5
	item.scale = Vector2(.985,.95)
	item.modulate.a = .58
	var tween := item.create_tween().set_parallel(true)
	tween.tween_property(item,"scale",Vector2.ONE,.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(item,"modulate:a",1.0,.16)

static func sound(from: Node, kind: String) -> void:
	if not ui_sounds.has(kind): ui_sounds[kind] = BeatGenerator.create_ui_sound(kind)
	_ui_click_seq += 1
	var voice := AudioStreamPlayer.new()
	voice.stream = ui_sounds[kind]
	voice.volume_db = -12.5
	voice.pitch_scale = 0.986 if (_ui_click_seq % 2 == 0) else 1.014
	from.get_tree().root.add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()

static func label(caption: String, font_size: int, color: Color = BLACK) -> Label:
	var item := Label.new()
	item.text = caption
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	return item
