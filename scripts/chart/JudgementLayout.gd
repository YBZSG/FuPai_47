class_name JudgementLayout
extends RefCounted

## Shared spatial contract for the editable target and timed note positions.
const DEFAULT_OFFSET := Vector2(130,-130)
var offset := DEFAULT_OFFSET

func _init(value: Array = []) -> void:
	if not value.is_empty(): offset = Vector2(float(value[0]),float(value[1]))

func target(performer_position: Vector2) -> Vector2:
	return performer_position+offset

func note_position(event_ms: float, now_ms: float, route: Callable, performer_position: Vector2) -> Vector2:
	var current_route: Vector2 = route.call(now_ms)
	var event_route: Vector2 = route.call(event_ms)
	return event_route+(performer_position-current_route)+offset

static func validate(value: Variant) -> Array[String]:
	if not value is Array or value.size() != 2: return ["hit_point_offset 需要两个坐标值"]
	for coordinate: Variant in value:
		if not (coordinate is float or coordinate is int) or not is_finite(float(coordinate)): return ["判定点坐标必须为有限数值"]
	return []

static func default_value() -> Array:
	return [DEFAULT_OFFSET.x,DEFAULT_OFFSET.y]
