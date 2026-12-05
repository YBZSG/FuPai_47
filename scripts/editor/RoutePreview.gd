class_name RoutePreview
extends RefCounted

## Editor adapter for the existing terrain-generated path. The authored model stays pure.
static func legacy_points(terrain: RouteTerrain) -> Array:
	var points: Array = []
	# Sample at runtime resolution, then simplify within one world pixel.
	for i in terrain.samples.size():
		var ms := terrain.sample_times[i]
		var at := terrain.samples[i]
		if terrain.ink_valley and terrain.cue_at_song(ms) >= Player.SALUTE_STOP_MS-Player.SALUTE_STEP_MS:
			at = terrain.position_at_time(terrain.song_at_cue(Player.salute_motion_time(terrain.cue_at_song(ms))))
		points.append({"time_ms":terrain.sample_times[i],"position":[at.x,at.y]})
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
