class_name ChartNote
extends RefCounted

## Identifiers shared by the chart reader and timeline.
const TYPES := ["note", "hold", "parry", "slash", "frenzy"]
const DIRECTIONS := ["up", "down", "left", "right"]

static func route_offset(route: Callable, ms: float, position: Vector2) -> Array:
	var origin: Vector2 = route.call(ms)
	var delta := position - origin
	var forward := JudgementLayout.direction_at(route, ms)
	return [delta.dot(forward), delta.dot(JudgementLayout.normal_at(forward))]

static func route_position(route: Callable, ms: float, offset: Array) -> Vector2:
	var origin: Vector2 = route.call(ms)
	var forward := JudgementLayout.direction_at(route, ms)
	return origin + forward * float(offset[0]) + JudgementLayout.normal_at(forward) * float(offset[1])

static func placement_template(kind: String, beat_ms: float) -> Dictionary:
	var note := {"type":kind,"dir":"right"}
	if kind in ["hold", "parry", "slash", "frenzy"]:
		note["duration_ms"] = beat_ms
	if kind == "slash":
		note["sub_hits"] = [{"offset_ms":0,"dir":"right"},{"offset_ms":beat_ms,"dir":"left"}]
	return note
