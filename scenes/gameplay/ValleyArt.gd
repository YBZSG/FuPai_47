class_name ValleyArt
extends RefCounted

const SCENERY := preload("res://assets/art/valley_ink.png")
const DAWN := preload("res://assets/art/valley_dawn.png")
const OPPONENTS := preload("res://assets/art/valley_opponents.png")
const FAMILY := preload("res://assets/art/valley_cast.png")
const PROPS := preload("res://assets/art/training_props.png")
const FLOWERS := preload("res://assets/art/ability_flowers.png")
const CLOTH := preload("res://assets/art/festival_cloth.png")
# 图集的手绘分格略有偏移，以脚底和武器的实际边界裁切。
const FAMILY_FRAMES := [Rect2(8,875,358,308), Rect2(378,875,411,308), Rect2(800,879,450,304)]

static func landscape(index: int) -> AtlasTexture:
	var texture := AtlasTexture.new()
	if index == 4:
		texture.atlas = DAWN
		texture.region = Rect2(Vector2.ZERO,texture.atlas.get_size())
		return texture
	texture.atlas = SCENERY
	var cell := SCENERY.get_size() / 2.0
	texture.region = Rect2(Vector2(index % 2, floori(index / 2.0)) * cell + Vector2(2,2), cell - Vector2(4,4))
	texture.filter_clip = true
	return texture

static func strip_region(texture: Texture2D, index: int) -> Rect2:
	var cell := texture.get_size() / Vector2(3,1)
	return Rect2(Vector2(cell.x * index, 0), cell)

static func draw_opponent(canvas: CanvasItem, origin: Vector2, sage: bool, pose: int, tint: Color = Color.WHITE) -> void:
	var index := pose if sage else pose + 6
	var cell := OPPONENTS.get_size() / Vector2(3,4)
	var row := floori(index / 3.0)
	var src := Rect2(Vector2(index % 3, row) * cell, cell)
	var baseline: float = [0.945,0.897,0.935,0.937][row]
	var size := cell * (0.53 if sage else 0.47)
	canvas.draw_texture_rect_region(OPPONENTS, Rect2(origin - size * Vector2(0.53, baseline), size), src, tint)
