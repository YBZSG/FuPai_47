class_name ValleyUnderbrush
extends Node2D

const FOREST := preload("res://assets/art/valley_fern_bank.png")
const RIVERBANK := preload("res://assets/art/valley_sedge_bank.png")
const FIELD_WIDTH := 1370.0
var travel := 0.0
var clock_ms := 0.0
var clearance := 0.0
var creek := 0.0
var wind := ShaderMaterial.new()

func _ready() -> void:
	wind.shader = preload("res://scenes/gameplay/ValleyBank.gdshader")
	material = wind

func _draw() -> void:
	var cam := get_viewport().get_camera_2d()
	if not cam: return
	var vp := get_viewport_rect().size / cam.zoom
	var center := cam.get_screen_center_position()
	var bottom_left := center + Vector2(-vp.x, vp.y) * 0.5
	var band_height := lerpf(345.0,285.0,creek)
	var dip := smoothstep(110.0, 610.0, clearance) * 300.0
	var origin := (center.x-cam.offset.x)*(1.-1.49)
	wind.set_shader_parameter("field_start", (bottom_left.x-origin) / FIELD_WIDTH)
	wind.set_shader_parameter("field_width", vp.x / FIELD_WIDTH)
	wind.set_shader_parameter("wind_phase", clock_ms * 0.0013)
	var band := Rect2(bottom_left + Vector2(0, 32.0 + dip - band_height), Vector2(vp.x, band_height))
	if creek < 1.0:
		draw_texture_rect(FOREST, band, false, Color(1,1,1,1.0-creek))
	if creek > 0.0:
		draw_texture_rect(RIVERBANK, band, false, Color(1,1,1,creek))
