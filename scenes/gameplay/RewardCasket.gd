class_name RewardCasket
extends BaseButton

const FILM := preload("res://assets/art/reward_casket.png")
const PAPER_TRACK := preload("res://assets/art/seals/casket_paper.tres")
const FRAMES := 36
const FPS := 24
const CELL := Vector2(480, 384)

var opened := 0.0:
	set(value):
		opened = value
		queue_redraw()
var unfolded := 0.0:
	set(value):
		unfolded = value
		queue_redraw()
var caption := "开匣":
	set(value):
		caption = value
		accessibility_name = value
var screening := false
var chapter := 0

var _shadow := _spot(Color("#30271768"))
var _lamp := _spot(Color("#f5cf8ba0"))


func _ready() -> void:
	accessibility_name = caption
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_NONE


func _draw() -> void:
	var index := mini(FRAMES - 1, floori(opened * FRAMES))
	var frame := Rect2(Vector2(index % 6, floori(index / 6.0)) * CELL, CELL)
	var scale_factor := minf(size.x / CELL.x, size.y / CELL.y)
	var extent := CELL * scale_factor
	var corner := (size - extent) * .5

	# Keep the base on the same ground line as the lid opens.
	var shadow_center := corner + Vector2(247, 360) * scale_factor
	var shadow_radius := Vector2(205, 29) * scale_factor
	draw_texture_rect(_shadow, Rect2(shadow_center - shadow_radius, shadow_radius * 2.0), false)
	draw_texture_rect_region(FILM, Rect2(corner, extent), frame)

	# Warm reflected light reveals the paper without washing out the lacquer.
	var light := smoothstep(9.0, 23.0, float(index)) * lerpf(1.0, .63, unfolded)
	var lamp_center := corner + Vector2(242, 276) * scale_factor
	var lamp_radius := Vector2(132, lerpf(19.0, 67.0, opened)) * scale_factor
	draw_texture_rect(_lamp, Rect2(lamp_center - lamp_radius, lamp_radius * 2.0), false, Color(1, 1, 1, light))

	if index >= 15:
		# Keep each seal registered to the four corners of the original moving paper.
		var pose: Transform2D = PAPER_TRACK.track_get_key_value(0, index)
		draw_set_transform_matrix(Transform2D(
			pose.x * scale_factor, pose.y * scale_factor, corner + pose.origin * scale_factor))
		var ink := Campaign.seal_prints[chapter]
		var part := Vector2(1.0, smoothstep(14.0, 23.0, float(index)))
		draw_texture_rect_region(ink, Rect2(Vector2.ZERO, part),
			Rect2(Vector2.ZERO, ink.get_size() * part), Color("#eadbc0").lerp(Color.WHITE, unfolded))
		draw_set_transform(Vector2.ZERO)


static func _spot(color: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, .42, 1.0])
	gradient.colors = PackedColorArray([color, Color(color, color.a * .38), Color(color, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(.5, .5)
	texture.fill_to = Vector2(1.0, .5)
	return texture
