class_name RoutePreview
extends RefCounted

## Editor adapter for the existing terrain-generated path. The authored model stays pure.
static func legacy_points(data: Dictionary) -> Array:
	var terrain := RouteTerrain.new()
	terrain.ink_valley = data.get("stage_profile") == "valley"
	var duration := float(data["phrases"][-1]["end_ms"])
	var plan: Array = data.get("route", [[0,"rock",0]])
	terrain.build(plan,duration,func(ms: float) -> float: return horizontal_at(data["speed_segments"],ms))
	var points: Array = []
	# Sample at runtime resolution, then simplify within one world pixel.
	for i in terrain.samples.size():
		var at: Vector2 = terrain.samples[i]
		points.append({"time_ms":minf(i*RouteTerrain.STEP,duration),"position":[at.x,at.y]})
	terrain.free()
	var kept: Array[int] = [0]
	_simplify(points,0,points.size()-1,kept)
	kept.append(points.size()-1)
	kept.sort()
	var reduced: Array = []
	for index: int in kept: reduced.append(points[index])
	return reduced

static func _simplify(points: Array, first: int, last: int, kept: Array[int]) -> void:
	var start := ChartMotionPath.vector(points[first]["position"])
	var finish := ChartMotionPath.vector(points[last]["position"])
	var span := float(points[last]["time_ms"]-points[first]["time_ms"])
	var largest := 1.0
	var split := -1
	for i in range(first+1,last):
		var u := float(points[i]["time_ms"]-points[first]["time_ms"])/span
		var error := start.lerp(finish,u).distance_to(ChartMotionPath.vector(points[i]["position"]))
		if error > largest:
			largest = error
			split = i
	if split >= 0:
		kept.append(split)
		_simplify(points,first,split,kept)
		_simplify(points,split,last,kept)

static func horizontal_at(segments: Array, ms: float) -> float:
	var distance := 0.0
	for i in segments.size():
		var start := float(segments[i]["start_ms"])
		var finish := minf(ms,float(segments[i+1]["start_ms"])) if i+1 < segments.size() else ms
		distance += maxf(0,finish-start)*float(segments[i]["move_speed"])/1000.0
		if finish >= ms: break
	return distance
