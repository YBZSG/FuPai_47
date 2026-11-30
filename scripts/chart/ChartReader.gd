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
	if not number(source.get("format_version", 1)) or float(source.get("format_version", 1)) not in [1.0, 2.0]:
		return {"errors": ["不支持的谱面版本"]}
	if source.has("performance") and not source["performance"] is Dictionary:
		return {"errors": ["performance 必须为对象"]}
	if source.has("performance"):
		for key: String in ["note_bindings", "phrase_bindings", "clips"]:
			if source["performance"].has(key) and not source["performance"][key] is Dictionary:
				return {"errors": ["演出 %s 必须为对象" % key]}
		for binding: Variant in source["performance"].get("note_bindings", {}).values():
			if not binding is Dictionary: return {"errors": ["音符演出绑定必须是对象"]}
	var migrated := migrate(source)
	var errors := validate(migrated)
	if not errors.is_empty():
		return {"errors": errors}
	return {"errors": [], "document": ChartDocument.new(migrated)}

static func migrate(source: Dictionary) -> Dictionary:
	var result := source.duplicate(true)
	var performance: Dictionary = result.get("performance", {}).duplicate(true) if result.get("performance", {}) is Dictionary else {}
	var bindings: Dictionary = performance.get("note_bindings", {}).duplicate(true) if performance.get("note_bindings", {}) is Dictionary else {}
	var clean: Array = []
	if result.get("notes") is Array:
		for raw: Variant in result["notes"]:
			if not raw is Dictionary:
				clean.append(raw)
				continue
			var binding: Dictionary = bindings.get((str(int(raw["id"])) if number(raw.get("id")) else "invalid"), {}).duplicate(true)
			for key: String in ["enemy_type", "opponent", "portrait_path"]:
				if raw.has(key): binding[key] = raw[key]
			if not binding.is_empty(): bindings[(str(int(raw["id"])) if number(raw.get("id")) else "invalid")] = binding
			clean.append(ChartNote.new(raw).to_dict())
		result["notes"] = clean
	if int(source.get("format_version", 1)) == 1 and not source.has("performance") and source.get("song_id") == "valley":
		performance["clips"] = {"creek_duel": {"adapter": "creek", "scene_path": "res://scenes/gameplay/CreekSet.tscn", "segment": "竹溪踏石与刀扇交锋", "source_start_ms": 48000, "source_end_ms": 64000, "bank_end_ms": 80000}}
		performance["events"] = [{"time_ms": 46550, "type": "enter_3d", "clip_id": "creek_duel"}, {"time_ms": 81800, "type": "exit_3d", "clip_id": "creek_duel"}]
	performance["note_bindings"] = bindings
	performance["phrase_bindings"] = performance.get("phrase_bindings", {})
	performance["events"] = performance.get("events", [])
	performance["clips"] = performance.get("clips", {})
	result["performance"] = performance
	result["format_version"] = 2
	result["stage_profile"] = result.get("stage_profile", "valley" if result.get("song_id") == "valley" else "generic")
	return result

static func number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func validate(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	errors.append_array(JudgementLayout.validate(data.get("hit_point_offset", JudgementLayout.default_value())))
	if not number(data.get("bpm")) or float(data.get("bpm", 0)) <= 0:
		errors.append("bpm 必须为正数")
	if not data.get("song_id") is String or str(data.get("song_id", "")).is_empty(): errors.append("song_id 必填")
	if not data.get("audio_path") is String:
		errors.append("audio_path 必填")
	elif not str(data["audio_path"]).begins_with("procedural:") and not ResourceLoader.exists(str(data["audio_path"])):
		errors.append("音频资源不存在")
	if not number(data.get("audio_offset_ms", 0)): errors.append("audio_offset_ms 必须是数值")
	for field: String in ["notes", "phrases", "speed_segments"]:
		if not data.get(field) is Array:
			errors.append("%s 必须为数组" % field)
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
	if data.has("motion_path"):
		errors.append_array(ChartMotionPath.validate(data["motion_path"], end))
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
			for point: Variant in data["route"]:
				if not point is Array or point.size() != 3:
					errors.append("路线节点必须为 [时间, 地形, 高差]")
					continue
				if not number(point[0]) or not point[1] is String or not number(point[2]):
					errors.append("路线字段无效")
					continue
				if float(point[0]) <= previous: errors.append("路线节点需递增")
				previous = float(point[0])
	if not errors.is_empty(): return errors
	if float(data["speed_segments"][0].get("start_ms", -1)) != 0: errors.append("首速度段必须从 0 开始")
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
		if kind in ["note", "hold"] and raw.get("dir") not in ChartNote.DIRECTIONS: errors.append("音符 %d 方向无效" % id)
		if raw.get("end_note_dir", "") != "" and raw.get("end_note_dir") not in ChartNote.DIRECTIONS: errors.append("音符 %d 尾斩方向无效" % id)
		if kind == "hold" and float(raw.get("duration_ms", 0)) <= 0: errors.append("长按 %d 需要正时值" % id)
		if kind == "slash" and (not raw.get("sub_hits") is Array or raw.get("sub_hits", []).is_empty()): errors.append("连斩 %d 需要子拍" % id)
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
		if not performance.get(key) is Dictionary: errors.append("演出 %s 必须为对象" % key)
	if not performance.get("events") is Array: errors.append("演出 events 必须为数组")
	if not errors.is_empty(): return errors
	for id: String in performance["note_bindings"]:
		if not ids.has(int(id)): errors.append("演出绑定不存在的音符 %s" % id)
	for group: String in ["note_bindings", "phrase_bindings"]:
		for key: String in performance[group]:
			var binding: Variant = performance[group][key]
			if not binding is Dictionary:
				errors.append("演出绑定必须是对象")
			elif binding.has("portrait_path") and (not binding["portrait_path"] is String or not ResourceLoader.exists(str(binding["portrait_path"]))):
				errors.append("立绘资源不存在 %s" % binding["portrait_path"])
			if group == "phrase_bindings" and not phrase_ids.has(key): errors.append("乐句绑定引用不存在的 ID %s" % key)
	for raw: Dictionary in data["notes"]:
		if float(raw.get("time_ms", 0)) >= end: errors.append("音符时间超出乐句结尾")
	var active := ""
	previous = -1
	for event: Variant in performance["events"]:
		if not event is Dictionary or not number(event.get("time_ms")):
			errors.append("演出事件时间无效")
			continue
		if float(event["time_ms"]) < 0 or float(event["time_ms"]) < previous: errors.append("演出事件需按非负时间排序")
		previous = float(event["time_ms"])
		var clip := str(event.get("clip_id", ""))
		if not performance["clips"].has(clip): errors.append("表演资源不存在 %s" % clip)
		match str(event.get("type", "")):
			"enter_3d":
				if active != "": errors.append("3D 表演重叠")
				active = clip
			"exit_3d":
				if active == "" or active != clip: errors.append("3D 退出必须匹配进入")
				active = ""
			_: errors.append("演出事件类型无效")
	if active != "": errors.append("3D 缺少退出行")
	for id: String in performance["clips"]:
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
	return errors
