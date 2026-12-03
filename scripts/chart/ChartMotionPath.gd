class_name ChartMotionPath
extends RefCounted

## Time-addressed authored curve. Independent of scenes, enemies and judgement.
var points: Array = []
var times := PackedFloat64Array()

func _init(source: Array = []) -> void:
	points = source.duplicate(true)
	for point: Dictionary in points: times.append(float(point["time_ms"]))

static func vector(value: Array) -> Vector2:
	return Vector2(float(value[0]),float(value[1]))

func position_at(ms: float) -> Vector2:
	if points.is_empty(): return Vector2.ZERO
	if ms <= float(points[0]["time_ms"]): return vector(points[0]["position"])
	if ms >= times[-1]: return vector(points[-1]["position"])
	var i := times.bsearch(ms) - 1
	var a: Dictionary = points[i]
	var b: Dictionary = points[i+1]
	var u := inverse_lerp(times[i], times[i+1], ms)
	var start := vector(a["position"])
	var finish := vector(b["position"])
	var outgoing := vector(a.get("out", [0,0]))
	var incoming := vector(b.get("in", [0,0]))
	if outgoing == Vector2.ZERO and incoming == Vector2.ZERO: return start.lerp(finish, u)
	return start.bezier_interpolate(start+outgoing, finish+incoming, finish, u)

static func validate(source: Variant, duration_ms: float) -> Array[String]:
	var errors: Array[String] = []
	if not source is Array or source.size() < 2: return ["行进路径至少需要两个控制点"]
	var previous_ms := -1.0
	for point: Variant in source:
		if not point is Dictionary or not _number(point.get("time_ms")):
			errors.append("行进路径控制点需要数值 time_ms")
			continue
		var ms := float(point["time_ms"])
		if ms < 0 or ms <= previous_ms or ms > duration_ms: errors.append("路径控制点时间必须递增且位于曲长内")
		previous_ms = ms
		for field: String in ["position","in","out"]:
			var value: Variant = point.get(field, [0,0] if field != "position" else null)
			if not value is Array or value.size() != 2 or not _number(value[0]) or not _number(value[1]): errors.append("路径 %s 需要两个有限数值" % field)
		if not errors.is_empty(): continue
	if not errors.is_empty(): return errors
	if float(source[0]["time_ms"]) != 0 or float(source[-1]["time_ms"]) != duration_ms: errors.append("行进路径必须覆盖 0 到乐曲结束")
	return errors

static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

func bake_times(duration_ms: float, max_step_ms: float = 50.0) -> Array[float]:
	var times: Array[float] = []
	for i in range(ceili(duration_ms/max_step_ms)+1): times.append(minf(i*max_step_ms,duration_ms))
	for point: Dictionary in points:
		var ms := float(point["time_ms"])
		if not times.has(ms): times.append(ms)
	times.sort()
	var baked: Array[float] = [times[0]]
	for i in range(times.size()-1): _refine(times[i],times[i+1],baked,0)
	return baked

func _refine(start_ms: float, end_ms: float, output: Array[float], depth: int) -> void:
	var start := position_at(start_ms)
	var finish := position_at(end_ms)
	var error := 0.0
	for u: float in [0.25,0.5,0.75]: error = maxf(error,position_at(lerpf(start_ms,end_ms,u)).distance_to(start.lerp(finish,u)))
	if error > 0.5 and depth < 12:
		var middle := (start_ms+end_ms)*0.5
		_refine(start_ms,middle,output,depth+1)
		_refine(middle,end_ms,output,depth+1)
	else: output.append(end_ms)
