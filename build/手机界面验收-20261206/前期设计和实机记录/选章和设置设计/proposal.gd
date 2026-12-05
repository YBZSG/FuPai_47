extends SceneTree

const BODY := preload("res://assets/fonts/LXGWWenKaiLite-Regular.ttf")
const CHAPTER_PREVIEW := preload("res://assets/art/campaign/stockade_paper.png")
const MARK := Color("#963d2e")
const TEXT := Color("#252925")
const SUBTLE := Color("#575e58")
const INACTIVE := Color("#777c76")
const DIVIDER := Color("#bbbeb660")
const LIGHT := Color("#faf8f1")
const CHAPTER_NUMBERS := "一二三四五六"

var stage: Control
var viewport_size: Vector2
var output: String
var prefix: String

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0]
	prefix = args[1]
	await process_frame
	viewport_size = root.get_visible_rect().size
	shell("选择章节")
	chapters()
	await save("chapters")
	stage.free()
	shell("设置")
	settings()
	await save("settings")
	quit()

func shell(heading: String) -> void:
	stage = Control.new()
	root.add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color_rect(Rect2(Vector2.ZERO, viewport_size), Color("#f0f0eb"))
	var landscape := picture(Ink.landscape(0), Rect2(Vector2.ZERO, viewport_size))
	landscape.flip_h = true
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	vec4 sample_color = texture(TEXTURE, UV);
	float grey = dot(sample_color.rgb, vec3(0.2126, 0.7152, 0.0722));
	float strength = mix(.13, .34, smoothstep(.30, 1.0, UV.x));
	COLOR = vec4(mix(vec3(.945, .945, .924), vec3(grey), strength), 1.0);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	landscape.material = material
	var x := viewport_size.x * .078
	put("‹  返回", Rect2(x, 56, 160, 62), 34, TEXT)
	put(heading, Rect2(x, 143, 650, 111), 81, TEXT, true)
	color_rect(Rect2(x + 3, 256, 62, 4), MARK)

func chapters() -> void:
	var x := viewport_size.x * .078
	var list_width := viewport_size.x * .355
	var right_x := viewport_size.x * .50
	var right_width := viewport_size.x * .422
	var left_y := 326.0
	for i in 6:
		var y := left_y + i * 94
		var selected := i == 2
		var locked := i > 2
		if selected:
			ink(Rect2(x - 11, y + 3, list_width - 171, 81))
		elif i != 1:
			rule(x, y + 86, list_width)
		var title_color := LIGHT if selected else (INACTIVE if locked else TEXT)
		var other_color := Color("#e7e6de") if selected else (INACTIVE if locked else SUBTLE)
		put("卷" + CHAPTER_NUMBERS[i], Rect2(x + 20, y, 111, 86), 28, other_color)
		put(Campaign.TITLES[i], Rect2(x + 136, y, list_width - 280, 86), 39, title_color, true)
		var status := "未解锁" if locked else ("当前进度" if selected else "已通关")
		put(status, Rect2(x + list_width - 153, y, 128, 86), 27, MARK if selected else other_color, false, HORIZONTAL_ALIGNMENT_RIGHT)
	var landscape := picture(CHAPTER_PREVIEW, Rect2(right_x - 36, 179, right_width + 72, 433))
	landscape.stretch_mode = TextureRect.STRETCH_SCALE
	var stroke := ShaderMaterial.new()
	stroke.shader = preload("res://scenes/menu/ChapterBrushReveal.gdshader")
	stroke.set_shader_parameter("brush_mask", preload("res://assets/art/menu_ink_oval.png"))
	stroke.set_shader_parameter("panel_aspect", landscape.size.x / landscape.size.y)
	landscape.material = stroke

	put("卷三 · 西山木寨", Rect2(right_x, 627, right_width, 46), 30, MARK)
	put("木栅听风", Rect2(right_x, 671, right_width, 74), 61, TEXT, true)
	var intro := put(Campaign.INTROS[2], Rect2(right_x, 757, right_width - 38, 80), 32, TEXT)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	action("入卷演奏", Rect2(right_x - 5, 865, 316, 79))

func settings() -> void:
	var left_x := viewport_size.x * .078
	var left_width := viewport_size.x * .36
	var right_x := viewport_size.x * .515
	var right_width := viewport_size.x * .407
	put("演奏", Rect2(left_x, 316, left_width, 69), 50, TEXT, true)
	rule(left_x, 394, left_width)
	setting_row("难度", "侠士  ›", left_x, left_width, 408)
	put("斩意", Rect2(left_x, 510, 212, 70), 37)
	put("手动", Rect2(left_x + left_width - 244, 510, 112, 70), 33, SUBTLE, false, HORIZONTAL_ALIGNMENT_CENTER)
	action("自动", Rect2(left_x + left_width - 126, 510, 120, 65), 32)
	rule(left_x, 590, left_width)
	put("画面", Rect2(left_x, 638, left_width, 63), 50, TEXT, true)
	rule(left_x, 708, left_width)
	setting_row("水面画质", ("自动（轻量）  ›" if prefix == "mobile" else "自动（高）  ›"), left_x, left_width, 726)
	put("试演初版四拍鼓谱  ›", Rect2(left_x, 898, left_width, 58), 31, SUBTLE)
	put("音频", Rect2(right_x, 316, right_width, 69), 50, TEXT, true)
	rule(right_x, 394, right_width)
	put("音频偏移", Rect2(right_x, 408, 270, 70), 37)
	put("+0 ms", Rect2(right_x + right_width - 170, 408, 170, 70), 35, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT)
	var track_y := 537.0
	color_rect(Rect2(right_x, track_y - 2, right_width, 4), Color("#9da099"))
	color_rect(Rect2(right_x, track_y - 2, right_width * .5, 4), MARK)
	var mark := ColorRect.new()
	mark.color = MARK
	mark.position = Vector2(right_x + right_width * .5, track_y) - Vector2(9, 9)
	mark.size = Vector2(18, 18)
	mark.pivot_offset = mark.size * .5
	mark.rotation_degrees = 45
	stage.add_child(mark)
	put("−200", Rect2(right_x, 563, 120, 45), 27, SUBTLE)
	put("0", Rect2(right_x + right_width * .5 - 55, 563, 110, 45), 27, SUBTLE, false, HORIZONTAL_ALIGNMENT_CENTER)
	put("+200", Rect2(right_x + right_width - 120, 563, 120, 45), 27, SUBTLE, false, HORIZONTAL_ALIGNMENT_RIGHT)
	action("节拍校准", Rect2(right_x - 6, 680, 313, 76))
	put("跟随木鱼节拍校准音频延迟", Rect2(right_x, 773, right_width, 54), 30, SUBTLE)

func setting_row(name: String, value: String, x: float, width: float, y: float) -> void:
	put(name, Rect2(x, y, width * .49, 70), 37)
	put(value, Rect2(x + width * .46, y, width * .54 - 14, 70), 35, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT)
	rule(x, y + 83, width)

func put(caption: String, bounds: Rect2, font_size: int, tint := TEXT, brush := false,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var item := Ink.label(caption, font_size, tint)
	item.add_theme_font_override("font", Ink.BRUSH if brush else BODY)
	item.horizontal_alignment = align
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.position = bounds.position
	item.size = bounds.size
	stage.add_child(item)
	return item

func picture(asset: Texture2D, bounds: Rect2) -> TextureRect:
	var item := TextureRect.new()
	item.texture = asset
	item.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	item.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	item.position = bounds.position
	item.size = bounds.size
	stage.add_child(item)
	return item

func color_rect(bounds: Rect2, tint: Color) -> void:
	var item := ColorRect.new()
	item.color = tint
	item.position = bounds.position
	item.size = bounds.size
	stage.add_child(item)

func rule(x: float, y: float, width: float) -> void:
	color_rect(Rect2(x, y, width, 1.5), DIVIDER)

func ink(bounds: Rect2) -> void:
	var item := Panel.new()
	item.position = bounds.position
	item.size = bounds.size
	item.add_theme_stylebox_override("panel", Ink.brush_fill(.95))
	stage.add_child(item)

func action(caption: String, bounds: Rect2, font_size := 43) -> void:
	ink(bounds)
	put(caption, bounds, font_size, LIGHT, true, HORIZONTAL_ALIGNMENT_CENTER)

func save(page: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var path := output.path_join(prefix + "-" + page + ".png")
	var result := root.get_texture().get_image().save_png(path)
	print(path, " ", error_string(result))
