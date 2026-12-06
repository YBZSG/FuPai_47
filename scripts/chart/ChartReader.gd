class_name ChartReader
extends RefCounted

static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"errors": ["谱面文件不存在 %s" % path]}
	return parse(FileAccess.get_file_as_string(path))

static func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"errors": ["第 %d 行 %s" % [json.get_error_line(), json.get_error_message()]]}
	if not json.data is Dictionary:
		return {"errors": ["谱面根必须为对象"]}
	var source: Dictionary = json.data
	var errors := validate(source)
	if not errors.is_empty(): return {"errors": errors}
	return {"errors": [], "document": ChartDocument.new(source)}

static func load_recording(path: String) -> AudioStream:
	if path.begins_with("res://"):
		return load(path) as AudioStream if ResourceLoader.exists(path) else null
	if not FileAccess.file_exists(path): return null
	match path.get_extension().to_lower():
		"ogg": return AudioStreamOggVorbis.load_from_file(path)
		"mp3": return AudioStreamMP3.load_from_file(path)
		"wav": return AudioStreamWAV.load_from_file(path)
	return null

static func _valid_bridge_offset(value: Variant) -> bool:
	return value is Array and value.size() == 2 and number(value[0]) and number(value[1])

static func number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func validate(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if not number(data.get("format_version", 1)) or float(data.get("format_version", 1)) not in [1.0, 2.0]:
		return ["不支持的谱面版本"]
	if not data.get("performance", {}) is Dictionary: return ["performance 必须为对象"]
	errors.append_array(JudgementLayout.validate(data.get("hit_point_offset", JudgementLayout.default_value())))
	if not number(data.get("bpm")) or float(data.get("bpm", 0)) <= 0:
		errors.append("bpm 必须为正数")
	if not data.get("song_id") is String or str(data.get("song_id", "")).is_empty(): errors.append("song_id 必填")
	if not data.get("audio_path") is String:
		errors.append("audio_path 必填")
	elif not str(data["audio_path"]).begins_with("procedural:") and load_recording(str(data["audio_path"])) == null:
		errors.append("音频资源不存在")
	if data.has("bar_starts_ms"):
		var bars: Variant = data["bar_starts_ms"]
		if not bars is Array or bars.size() < 2:
			errors.append("小节拍点至少需要两个时间")
		else:
			var previous_bar := -1.0
			for mark: Variant in bars:
				if not number(mark) or float(mark) < 0.0 or float(mark) <= previous_bar:
					errors.append("小节拍点必须按非负时间递增")
					break
				previous_bar = float(mark)
	if not number(data.get("audio_offset_ms", 0)): errors.append("audio_offset_ms 必须是数值")
	for field: String in ["notes", "phrases", "speed_segments"]:
		if not data.get(field) is Array:
			errors.append("%s 必须为数组" % field)
	var lesson: Variant = data.get("rhythm_lesson", {})
	if not lesson is Dictionary or (not lesson.is_empty() and (not lesson.get("name") is String or not lesson.get("count") is String)):
		errors.append("节奏课需要名称 name 与数拍说明 count")
	if not errors.is_empty(): return errors
	if data["phrases"].is_empty() or data["speed_segments"].is_empty(): errors.append("乐句与速度段不能为空")
	var phrase_ids: Dictionary = {}
	var end := 0.0
	for phrase: Variant in data["phrases"]:
		if not phrase is Dictionary or not number(phrase.get("start_ms")) or not number(phrase.get("end_ms")):
			errors.append("乐句需要数值 start_ms 与 end_ms")
			continue
		if float(phrase["start_ms"]) < end or float(phrase["end_ms"]) <= float(phrase["start_ms"]): errors.append("乐句重叠、逆序或长度无效")
		end = float(phrase["end_ms"])
		var pid := str(phrase.get("id", ""))
		if not pid.is_empty() and phrase_ids.has(pid): errors.append("乐句 ID 重复 %s" % pid)
		phrase_ids[pid] = true
	if data.has("stage_cues_ms"):
		var marks: Variant = data["stage_cues_ms"]
		if not marks is Array or marks.size() < 2:
			errors.append("演出时间轴至少需要两个锚点")
		else:
			var cue := -1.0
			var song := -1.0
			for m: Variant in marks:
				if not m is Array or m.size()!=2 or not number(m[0]) or not number(m[1]) or float(m[0])<=cue or float(m[1])<=song:
					errors.append("演出锚点的原时间和录音时间必须分别递增")
					break
				cue = float(m[0])
				song = float(m[1])
	if data.has("motion_path"):
		errors.append_array(ChartMotionPath.validate(data["motion_path"], end))
	if data.has("bridge_steps"):
		if data.get("song_id") != "bridge": errors.append("桥面落脚点仅用于桥头行")
		var steps: Variant = data["bridge_steps"]
		if not steps is Array:
			errors.append("桥面落脚点必须为数组")
		else:
			var last_step := -1.0
			for step: Variant in steps:
				if not step is Dictionary or not number(step.get("time_ms")) or float(step["time_ms"]) <= last_step or float(step["time_ms"]) < 0.0 or float(step["time_ms"]) >= end or not _valid_bridge_offset(step.get("bridge_offset")):
					errors.append("桥面落脚点需要递增拍点和有效桥面偏移")
					break
				last_step = float(step["time_ms"])
	var previous := -1.0
	for segment: Variant in data["speed_segments"]:
		if not segment is Dictionary or not number(segment.get("start_ms")) or not number(segment.get("move_speed")) or not number(segment.get("camera_anchor_x")):
			errors.append("速度段字段无效")
			continue
		if float(segment["start_ms"]) <= previous or float(segment["move_speed"]) <= 0: errors.append("速度段需按时间递增且速度为正")
		previous = float(segment["start_ms"])
	if data.has("route"):
		if not data["route"] is Array or data["route"].is_empty(): errors.append("路线必须为非空数组")
		else:
			previous = -1
			var route: Array = data["route"]
			for point: Variant in route:
				if not point is Array or point.size() not in [3, 4]:
					errors.append("路线节点需要时间、地形、高差，屋顶可另附出檐和落地时间")
					continue
				if not number(point[0]) or not point[1] is String or not number(point[2]):
					errors.append("路线字段无效")
					continue
				if float(point[0]) <= previous: errors.append("路线节点需递增")
				previous = float(point[0])
			if errors.is_empty():
				if float(route[0][0]) != 0: errors.append("路线必须从 0 开始")
				var last_landing := -1.
				for i in route.size():
					var point: Array = route[i]
					if point[1] == "roof" and float(point[0]) < last_landing:
						errors.append("两段屋顶跳跃时间重叠")
					if point.size() == 3: continue
					var exit: Variant = point[3]
					if data["song_id"] != "bridge" or point[1] != "roof" or not exit is Dictionary or not number(exit.get("leave_ms")) or not number(exit.get("land_ms")):
						errors.append("桥头行的屋顶节点可附数值时间 leave_ms 和 land_ms")
						continue
					if i+1 == route.size() or float(route[i+1][0]) >= float(exit.leave_ms) or float(exit.leave_ms) >= float(exit.land_ms) or float(exit.land_ms) > end:
						errors.append("屋顶需要依次到达下一节点、出檐、落地，落地时间不得晚于曲终")
					last_landing = float(exit.land_ms)
	if not errors.is_empty(): return errors
	if float(data["speed_segments"][0].get("start_ms", -1)) != 0: errors.append("首速度段必须从 0 开始")
	if data.has("runner_motion"):
		errors.append_array(RunnerMotionTrack.validate(data["runner_motion"],data["speed_segments"],end))
		if data.has("motion_path"): errors.append("空间跑酷路径与旧时间路径只能启用一种")
	var ids: Dictionary = {}
	for raw: Variant in data["notes"]:
		if not raw is Dictionary:
			errors.append("音符必须是对象")
			continue
		if not number(raw.get("id")) or float(raw.get("id", 0)) != int(raw.get("id", 0)) or int(raw.get("id", 0)) <= 0:
			errors.append("音符 ID 必须为正整数")
			continue
		var id := int(raw["id"])
		if ids.has(id): errors.append("音符 ID 重复 %d" % id)
		ids[id] = true
		var kind := str(raw.get("type", ""))
		if kind not in ChartNote.TYPES: errors.append("音符 %d 类型无效" % id)
		if not number(raw.get("time_ms")) or float(raw.get("time_ms", -1)) < 0: errors.append("音符 %d 时间无效" % id)
		if not number(raw.get("duration_ms", 0)) or float(raw.get("duration_ms", 0)) < 0: errors.append("音符 %d 时值无效" % id)
		if raw.has("bridge_offset") and (data.get("song_id") != "bridge" or kind != "note" or not _valid_bridge_offset(raw["bridge_offset"]) or raw.has("route_offset")):
			errors.append("音符 %d 的桥面偏移无效，不能与二维路线偏移并用" % id)
		if raw.has("route_offset"):
			var offset: Variant = raw["route_offset"]
			if not offset is Array or offset.size() != 2 or not number(offset[0]) or not number(offset[1]):
				errors.append("音符 %d 的路线偏移需为两个有限数值" % id)
		if kind in ["note", "hold"] and raw.get("dir") not in ChartNote.DIRECTIONS: errors.append("音符 %d 方向无效" % id)
		if raw.get("end_note_dir", "") != "" and raw.get("end_note_dir") not in ChartNote.DIRECTIONS: errors.append("音符 %d 尾斩方向无效" % id)
		if kind == "hold" and float(raw.get("duration_ms", 0)) <= 0: errors.append("长按 %d 需要正时值" % id)
		if kind == "slash" and (not raw.get("sub_hits") is Array or raw.get("sub_hits", []).is_empty()): errors.append("连斩 %d 需要子拍" % id)
		if raw.has("portrait_path") and not _portrait_valid(raw["portrait_path"]):
			errors.append("音符 %d 的立绘需要 Texture2D 资源" % id)
		var last := -1.0
		for sub: Variant in raw.get("sub_hits", []) if raw.get("sub_hits", []) is Array else []:
			if not sub is Dictionary or not number(sub.get("offset_ms")) or sub.get("dir") not in ChartNote.DIRECTIONS:
				errors.append("音符 %d 子拍无效" % id)
				continue
			if float(sub["offset_ms"]) <= last: errors.append("音符 %d 子拍需递增" % id)
			last = float(sub["offset_ms"])
		for field: String in ["volley_offsets_ms", "roll_offsets_ms"]:
			if not raw.get(field, []) is Array:
				errors.append("%s 必须为数组" % field)
				continue
			last = -1
			for offset: Variant in raw.get(field, []):
				if not number(offset):
					errors.append("%s 需要数值" % field)
					continue
				if float(offset) <= last or float(offset) < 0: errors.append("%s 需为非负递增数值" % field)
				last = float(offset)
		if not number(raw.get("fever_max_taps", 10)) or float(raw.get("fever_max_taps", 10)) <= 0: errors.append("连点上限需为正数")
	var performance: Dictionary = data.get("performance", {})
	for key: String in ["note_bindings", "phrase_bindings", "clips"]:
		if not performance.get(key, {}) is Dictionary: errors.append("演出 %s 必须为对象" % key)
	if not performance.get("events", []) is Array: errors.append("演出 events 必须为数组")
	if not errors.is_empty(): return errors
	for id: String in performance.get("note_bindings", {}):
		if not ids.has(int(id)): errors.append("演出绑定不存在的音符 %s" % id)
	for group: String in ["note_bindings", "phrase_bindings"]:
		for key: String in performance.get(group, {}):
			var binding: Variant = performance[group][key]
			if not binding is Dictionary:
				errors.append("演出绑定必须是对象")
			else:
				for field: String in ["id", "type", "dir", "time_ms", "duration_ms", "end_note_dir", "sub_hits", "roll_offsets_ms", "volley_offsets_ms", "fever_max_taps", "keep_silver", "route_offset", "bridge_offset"]:
					if binding.has(field): errors.append("请在音符属性中修改 %s，演出绑定仅设置角色与镜头" % field)
				if binding.has("portrait_path") and not _portrait_valid(binding["portrait_path"]):
					errors.append("立绘资源不存在 %s" % binding["portrait_path"])
			if group == "phrase_bindings" and not phrase_ids.has(key): errors.append("乐句绑定引用不存在的 ID %s" % key)
	for raw: Dictionary in data["notes"]:
		if float(raw.get("time_ms", 0)) >= end: errors.append("音符时间超出乐句结尾")
	var active := ""
	previous = -1
	for event: Variant in performance.get("events", []):
		if not event is Dictionary or not number(event.get("time_ms")):
			errors.append("演出事件时间无效")
			continue
		if float(event["time_ms"]) < 0 or float(event["time_ms"]) < previous: errors.append("演出事件需按非负时间排序")
		previous = float(event["time_ms"])
		var clip := str(event.get("clip_id", ""))
		if not performance.get("clips", {}).has(clip): errors.append("表演资源不存在 %s" % clip)
		match str(event.get("type", "")):
			"enter_3d":
				if active != "": errors.append("3D 表演重叠")
				active = clip
			"exit_3d":
				if active == "" or active != clip: errors.append("3D 退出必须匹配进入")
				active = ""
			_: errors.append("演出事件类型无效")
	if active != "": errors.append("3D 缺少退出行")
	for id: String in performance.get("clips", {}):
		var clip: Variant = performance["clips"][id]
		if not clip is Dictionary:
			errors.append("表演 %s 必须是对象" % id)
			continue
		var path := str(clip.get("scene_path", ""))
		if not ResourceLoader.exists(path):
			errors.append("表演 %s 场景资源不存在" % id)
			continue
		var scene := load(path) as PackedScene
		if scene == null:
			errors.append("表演 %s 必须引用场景资源" % id)
			continue
		if clip.get("adapter", "animation") not in ["creek", "animation"]:
			errors.append("未知 3D adapter")
			continue
		if str(clip.get("segment", "")).is_empty(): errors.append("表演 %s 必须注明段落 segment" % id)
		if clip.get("adapter", "animation") == "animation":
			var root := scene.instantiate()
			var player := root.get_node_or_null(NodePath(str(clip.get("animation_player", "AnimationPlayer")))) as AnimationPlayer
			if not root is Node3D or player == null or not player.has_animation(str(clip.get("animation", ""))):
				errors.append("表演 %s 需要 Node3D 根与有效动画" % id)
			root.free()
	if errors.is_empty() and data.get("stage_profile", data["song_id"]) == "valley":
		errors.append_array(_validate_creek(data, end))
	return errors

static func _portrait_valid(path: Variant) -> bool:
	return path is String and (path.is_empty() or (ResourceLoader.exists(path) and load(path) is Texture2D))

static func _validate_creek(data: Dictionary, duration: float) -> Array[String]:
	var grid: Variant = data.get("performance_grid")
	if not grid is Dictionary or not number(grid.get("step_ms")) or float(grid["step_ms"]) <= 0.:
		return ["竹溪配乐需要有效的 performance_grid.step_ms"]
	if not grid.get("strength") is Array or grid["strength"].is_empty() or not grid.get("midi") is Array or grid["midi"].size() != grid["strength"].size():
		return ["竹溪配乐的强弱与音高采样数必须相同且非空"]
	var route := RouteTerrain.chart_layout(data, 0)
	var first := -1.
	var last := -1.
	var steps := 0
	var cues := PackedFloat64Array()
	var songs := PackedFloat64Array()
	for mark: Array in data.get("stage_cues_ms", []):
		cues.append(mark[0])
		songs.append(mark[1])
	for i in route.size():
		var at := float(route[i][0])
		if at >= duration: break
		if route[i][1] != "stone": continue
		if first < 0.: first = at
		elif not is_equal_approx(last, at): return ["竹溪布景需要连续的踏石路段"]
		last = minf(duration, route[i+1][0]) if i+1 < route.size() else duration
		steps += ceili((RouteTerrain.map_time(last,songs,cues) - RouteTerrain.map_time(at,songs,cues) - .001) / 1000.)
	# CreekSet supplies Stone00 through Stone16; each move needs its landing.
	if steps < 1 or steps > 16: return ["竹溪布景支持连续的一至十六步踏石，请调整地形段或切换为普通舞台"]
	var document := ChartDocument.gameplay_data(data)
	for event: Dictionary in data.get("performance", {}).get("events", []):
		var clip: Dictionary = data["performance"]["clips"][event["clip_id"]]
		if event["type"] == "enter_3d" and clip.get("adapter") == "creek":
			first = float(clip.get("source_start_ms", first))
			last = float(clip.get("source_end_ms", last))
			break
	if last <= first: return ["踏石演出的结束时间必须晚于开始"]
	var contacts := 0
	for note: Dictionary in document["notes"]:
		if note.get("opponent") != "fan_master": continue
		contacts += 1
		if float(note["time_ms"]) < first or float(note["time_ms"]) > last:
			return ["音符 %d 的隐士交锋须落在踏石段内（%.0f–%.0f ms）" % [int(note["id"]), first, last]]
	if contacts > 3: return ["溪战已有三段专用交锋动作，新增普通音符时请移除 opponent 绑定"]
	return []
