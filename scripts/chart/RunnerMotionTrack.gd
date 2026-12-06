class_name RunnerMotionTrack
extends RefCounted

## Geometry is addressed by arc length; musical time only controls progress.
var curve := Curve2D.new()
var segments: Array = []
var jumps: Array = []
var duration_ms := 0.0

func _init(config: Dictionary, speed_segments: Array, duration := 0.0) -> void:
	duration_ms = duration
	segments = speed_segments.duplicate(true)
	jumps = config.get("jumps", []).duplicate(true)
	curve.bake_interval = 2.
	for point: Dictionary in config.get("path", []):
		curve.add_point(ChartMotionPath.vector(point["position"]), ChartMotionPath.vector(point.get("in", [0,0])), ChartMotionPath.vector(point.get("out", [0,0])))

func distance_at(ms: float) -> float:
	var result := 0.0
	var previous_speed := float(segments[0]["move_speed"])
	for i in segments.size():
		var segment: Dictionary = segments[i]
		var start := float(segment["start_ms"])
		if ms <= start: break
		var stop := minf(ms, float(segments[i+1]["start_ms"])) if i+1 < segments.size() else ms
		var elapsed := maxf(0., stop-start)*.001
		var speed := float(segment["move_speed"])
		var ramp := maxf(0., float(segment.get("ramp_ms", 0.)))*.001
		if ramp > 0.:
			var ramp_time := minf(elapsed, ramp)
			result += previous_speed*ramp_time + (speed-previous_speed)*ramp_time*ramp_time/(2.*ramp) + speed*maxf(0.,elapsed-ramp)
		else: result += speed*elapsed
		previous_speed = speed
	return result

func ground_at(ms: float) -> Vector2:
	return curve.sample_baked(clampf(distance_at(maxf(0.,ms)),0.,curve.get_baked_length()))

func direction_at(ms: float) -> Vector2:
	var s := distance_at(maxf(0.,ms))
	var direction := curve.sample_baked(minf(curve.get_baked_length(),s+3.))-curve.sample_baked(maxf(0.,s-3.))
	return direction.normalized() if direction.length_squared() > .001 else Vector2.RIGHT

func jump_phase_at(ms: float) -> float:
	for jump: Dictionary in jumps:
		var start := float(jump["time_ms"])
		var end := start+float(jump["duration_ms"])
		if ms >= start and ms <= end: return inverse_lerp(start,end,ms)
	return -1.

func span_at(ms: float) -> Dictionary:
	for jump: Dictionary in jumps:
		var start := float(jump["time_ms"])
		var end := start+float(jump["duration_ms"])
		if ms >= start and ms <= end: return {"a":start,"b":end,"lift":float(jump["height"]),"kind":"runner","y0":ground_at(start).y,"y1":ground_at(end).y}
	return {"a":0.,"b":maxf(1.,duration_ms),"lift":0.,"kind":"runner","y0":ground_at(ms).y,"y1":ground_at(ms).y}

func position_at(ms: float) -> Vector2:
	var ground := ground_at(ms)
	var phase := jump_phase_at(ms)
	if phase >= 0.: ground.y -= 4.*phase*(1.-phase)*float(span_at(ms)["lift"])
	return ground

static func validate(config: Variant, speed_segments: Array, duration: float) -> Array[String]:
	if not config is Dictionary or not config.get("path") is Array or config["path"].size() < 2: return ["跑酷路径至少需要两个空间控制点"]
	for point: Variant in config["path"]:
		if not point is Dictionary: return ["跑酷路径控制点必须为对象"]
		for field: String in ["position","in","out"]:
			var value: Variant = point.get(field,[0,0] if field != "position" else null)
			if not value is Array or value.size()!=2 or not _finite(value[0]) or not _finite(value[1]): return ["跑酷路径 %s 需要两个有限坐标" % field]
	if not config.get("jumps",[]) is Array: return ["跳跃轨必须为数组"]
	var last_end := -1.
	for jump: Variant in config.get("jumps",[]):
		if not jump is Dictionary: return ["跳跃事件必须为对象"]
		for field: String in ["time_ms","duration_ms","height"]:
			if not _finite(jump.get(field)): return ["跳跃事件缺少有效的 %s" % field]
		var start := float(jump["time_ms"])
		var end := start+float(jump["duration_ms"])
		if start<0 or start<last_end or end<=start or end>duration or float(jump["height"])<0: return ["跳跃事件重叠或超出曲长"]
		last_end=end
	for i in speed_segments.size():
		var segment: Dictionary = speed_segments[i]
		if not _finite(segment.get("ramp_ms",0)) or float(segment.get("ramp_ms",0))<0: return ["加速过渡时间必须为非负数"]
		if i+1<speed_segments.size() and float(segment.get("ramp_ms",0))>float(speed_segments[i+1]["start_ms"])-float(segment["start_ms"]): return ["加速过渡不能超过下一个速度段"]
	var track := RunnerMotionTrack.new(config,speed_segments,duration)
	if track.curve.get_baked_length() < track.distance_at(duration): return ["跑酷路径长度不足以覆盖整首曲目的行进距离"]
	return []

static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
