extends SceneTree

const Layout := preload("res://scenes/menu/MenuLayout.gd")
const COVER := preload("res://assets/art/menu_cover.jpg")
const RING := preload("res://assets/art/ink_circle.png")
const STOCKADE := preload("res://assets/art/campaign/stockade_paper.png")
const PAPER := preload("res://scenes/gameplay/StagePaper.gdshader")
const RING_DIAMETER := 550.0
const TITLE_CENTER := Vector2(785.5, 273)

var page: Control
var screen: Vector2
var output: String

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	output = OS.get_cmdline_user_args()[0]
	await process_frame
	screen = root.get_visible_rect().size
	page = Control.new()
	page.clip_contents = true
	page.z_index = 10
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mobile_menu()
	await capture("01-mobile-menu-reference.png")
	page.free()
	page = Control.new()
	page.z_index = 10
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	defeat()
	await capture("02-defeat-reference.png")
	quit()

func mobile_menu() -> void:
	var zoom := maxf(screen.x / (TITLE_CENTER.x * 2.0), screen.y / COVER.get_height())
	var image_size := COVER.get_size() * zoom
	var top := clampf(screen.y * .392 - TITLE_CENTER.y * zoom, screen.y - image_size.y, 0.0)
	var image_position := Vector2(screen.x * .5 - TITLE_CENTER.x * zoom, top)
	var cover := picture(COVER, Rect2(image_position, image_size))
	cover.self_modulate = Layout.COVER_TINT
	var ring := Sprite2D.new()
	var pivot := Node2D.new()
	page.add_child(pivot)
	pivot.position = image_position + TITLE_CENTER * zoom
	var diameter := minf(RING_DIAMETER * zoom, pivot.position.y * 1.94)
	pivot.scale = Vector2.ONE * (diameter / RING.get_width())
	ring.texture = RING
	ring.rotation_degrees = -24.0
	ring.self_modulate.a = .24
	pivot.add_child(ring)
	var title := AtlasTexture.new()
	title.atlas = COVER
	title.region = Rect2(548, 151, 511, 244)
	title.filter_clip = true
	var wordmark := picture(title, Rect2(image_position + title.region.position * zoom, title.get_size() * zoom))
	var mask := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
void fragment() {
	float lightness = dot(COLOR.rgb, vec3(.2126, .7152, .0722));
	COLOR.a *= 1.0 - smoothstep(.52, .75, lightness);
}"""
	mask.shader = shader
	wordmark.material = mask
	wordmark.self_modulate = Layout.COVER_TINT
	var center := screen.x * .5
	var y := screen.y * .8725
	var left := Ink.button("新游戏", true, false)
	left.add_theme_stylebox_override("normal", preload("res://assets/art/menu_ink_oval.tres"))
	put_button(left, Rect2(center - 392, y - 59, 350, 118), 52)
	put_button(Ink.button("继续游戏", false, false), Rect2(center + 42, y - 59, 350, 118), 52)
	var more := Ink.button("菜单", false, false)
	more.custom_minimum_size = Vector2(166, 110)
	put_button(more, Rect2(screen.x - 210, 12, 166, 110), 44)

func defeat() -> void:
	var image_size := STOCKADE.get_size()
	var zoom := maxf(screen.x / image_size.x, screen.y / image_size.y)
	var size := image_size * zoom
	var scene := picture(STOCKADE, Rect2((screen - size) * .5, size))
	scene.self_modulate = Color(1.02, .99, .95)
	var mist := ColorRect.new()
	var material := ShaderMaterial.new()
	material.shader = PAPER
	material.set_shader_parameter("paper_color", Layout.PAPER_MIST)
	mist.material = material
	page.add_child(mist)
	mist.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var x := screen.x * .067
	var y := screen.y * .193
	var title := Layout.label("力竭败退", 83, Layout.TEXT, true)
	title.position = Vector2(x, y)
	page.add_child(title)
	var mark := AtlasTexture.new()
	mark.atlas = Ink.SWIPE
	mark.region = Ink.brush_fill().region_rect
	var stroke := picture(mark, Rect2(x + title.size.x + 10, y + 29, 85, 12))
	var pigment := ShaderMaterial.new()
	pigment.shader = preload("res://scenes/menu/BrushTint.gdshader")
	stroke.material = pigment
	stroke.self_modulate = Layout.RED
	stroke.rotation_degrees = -23.0
	var chapter := Layout.label("木栅听风", 36, Layout.SUBTLE, true)
	chapter.position = Vector2(x, y + 103)
	page.add_child(chapter)
	var start := y + 227.0
	put_button(Ink.button("从关首重试", true, false), Rect2(x, start, 334, 86), 37)
	for index in 2:
		var button := Ink.button(["乐句练习", "返回行卷"][index], false, false)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		put_button(button, Rect2(x, start + 104 + index * 82, 330, 76), 37)

func picture(texture: Texture2D, box: Rect2) -> TextureRect:
	var art := TextureRect.new()
	art.texture = texture
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.position = box.position
	art.size = box.size
	page.add_child(art)
	return art

func put_button(button: Button, box: Rect2, font: int) -> void:
	button.add_theme_font_size_override("font_size", font)
	button.position = box.position
	button.size = box.size
	page.add_child(button)

func capture(file_name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var path := output.path_join(file_name)
	print(path, " ", error_string(root.get_texture().get_image().save_png(path)))
