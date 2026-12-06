class_name RouteEditor
extends PanelContainer

signal document_changed(data: Dictionary)
signal playback_requested()
signal playhead_changed(time_ms: float)
signal undo_requested()
signal redo_requested()
signal save_requested()
signal preview_requested(start_ms: float, end_ms: float)
signal open_requested()
signal export_requested()
signal music_requested()
signal note_requested(ms: float, kind: String)
signal home_requested()
var chapter_choice := OptionButton.new()
var bridge_button: Button
var transport := HSlider.new()
var play_time := Label.new()
var route_action: Button
var base_terrain: RouteTerrain
var terrain_inputs: Array = []
var data: Dictionary = {}
var generated: Array = []
var canvas := RouteCanvas.new()
var ranges := OptionButton.new()
var point_time := SpinBox.new()
var point_x := SpinBox.new()
var point_y := SpinBox.new()
var hit_x := SpinBox.new()
var hit_y := SpinBox.new()
var message := Label.new()
var selected := -1
var trial_start := -1.0
var trial_end := -1.0
var trial_label := Label.new()
var note_kind := OptionButton.new()

func _ready() -> void:
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.92, 0.90, 0.85, 0.96)
	paper.set_content_margin_all(8)
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	add_child(root)
	var upper := VBoxContainer.new()
	var toolbar := PanelContainer.new()
	toolbar.add_theme_stylebox_override("panel", paper)
	root.add_child(toolbar)
	toolbar.add_child(upper)
	var bar := HBoxContainer.new()
	upper.add_child(bar)
	bar.add_child(chapter_choice)
	button(bar, "音符 / 检查器", hide)
	button(bar, "选择音乐", func() -> void: music_requested.emit())
	button(bar, "打开本关谱面", func() -> void: open_requested.emit())
	button(bar, "保存并应用", func() -> void: save_requested.emit()).tooltip_text = "Ctrl + S"
	button(bar, "导出 JSON", func() -> void: export_requested.emit())
	button(bar, "返回主菜单", func() -> void: home_requested.emit())

	bar = HBoxContainer.new()
	upper.add_child(bar)
	route_action = button(bar, "启用可编辑路线", _enable)
	button(bar, "按拍补控制点", _fill_beats)
	bar.add_child(ranges)
	ranges.item_selected.connect(func(_index: int) -> void:
		_range()
		playhead_changed.emit(canvas.from_ms))
	button(bar, "播放 / 暂停", func() -> void: playback_requested.emit()).tooltip_text = "Space"
	button(bar, "撤销", func() -> void: undo_requested.emit()).tooltip_text = "Ctrl + Z"
	button(bar, "查看全貌", func() -> void:
		ranges.select(0)
		_range()
		canvas.fit_level()
		canvas.grab_focus())
	button(bar, "正式镜头", func() -> void:
		canvas.overview = false
		canvas.show_scene(false)
		canvas.grab_focus())
	button(bar, "三维布景", func() -> void:
		canvas.bridge_edit = false
		canvas.show_scene(true)
		canvas.grab_focus())
	bridge_button = button(bar, "桥面编排", _open_bridge)
	bridge_button.hide()
	button(bar, "重做", func() -> void: redo_requested.emit()).tooltip_text = "Ctrl + Shift + Z / Ctrl + Y"
	transport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	transport.tooltip_text = "拖动定位到当前范围的拍点；全貌编辑镜头跟随角色，保持缩放"
	transport.value_changed.connect(func(ms: float) -> void: playhead_changed.emit(clampf(canvas.grid.snap(ms, canvas.divisor), canvas.from_ms, canvas.to_ms)))
	bar.add_child(transport)
	play_time.custom_minimum_size.x = 218
	bar.add_child(play_time)

	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	canvas.tooltip_text = "F 聚焦选中项，Home 复位，Delete 删除选中项，Esc 取消。中键平移，滚轮缩放，← / → 或 Shift + 滚轮步进。"
	root.add_child(canvas)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree(): canvas.grab_focus())
	canvas.hit_point_moved.connect(_set_hit_offset)
	canvas.point_selected.connect(_select)
	canvas.point_moved.connect(_move)
	canvas.point_inserted.connect(_insert)
	canvas.step_requested.connect(step_playhead)

	canvas.draw.connect(canvas.draw_object_placements)
	canvas.object_dropped.connect(_place_object)
	canvas.bridge_step_changed.connect(_set_bridge_step)
	canvas.mouse_exited.connect(canvas.clear_object_preview)
	var dock := PanelContainer.new()
	dock.add_theme_stylebox_override("panel", paper)
	root.add_child(dock)
	var lower := VBoxContainer.new()
	dock.add_child(lower)
	var properties := HBoxContainer.new()
	lower.add_child(properties)
	for entry: Array in [["节点 ms", point_time], ["X", point_x], ["Y", point_y], ["判定 X", hit_x], ["Y", hit_y]]:
		var label := Label.new()
		label.text = entry[0]
		properties.add_child(label)
		var input: SpinBox = entry[1]
		input.min_value = 0 if input == point_time else -1000000
		input.max_value = 3600000
		input.step = 0.001
		input.custom_minimum_size.x = 104
		properties.add_child(input)
	button(properties, "应用控制点", _apply)
	button(properties, "删除点", _delete).tooltip_text = "Delete（二维全貌）"
	button(properties, "曲线手柄", _handles)
	button(properties, "应用判定点", func() -> void: _set_hit_offset(Vector2(hit_x.value, hit_y.value)))
	button(properties, "恢复默认偏移", func() -> void:
		hit_x.value = JudgementLayout.DEFAULT_OFFSET.x
		hit_y.value = JudgementLayout.DEFAULT_OFFSET.y
		if data.has("hit_point_offset"):
			var changed := data.duplicate(true)
			changed.erase("hit_point_offset")
			document_changed.emit(changed))

	bar = HBoxContainer.new()
	lower.add_child(bar)
	for kind: String in ChartNote.TYPES:
		note_kind.add_item(ChartTimeline.LABELS[ChartNote.TYPES.find(kind)])
	bar.add_child(note_kind)
	button(bar, "在当前拍加音符", func() -> void:
		note_requested.emit(canvas.grid.snap(canvas.cursor_ms, canvas.divisor), ChartNote.TYPES[note_kind.selected]))
	button(bar, "设为试玩起点", func() -> void:
		trial_start = canvas.cursor_ms
		_update_trial())
	button(bar, "设为试玩终点", func() -> void:
		trial_end = canvas.cursor_ms
		_update_trial())
	button(bar, "试玩", _trial)
	bar.add_child(trial_label)
	var palette := HBoxContainer.new()
	lower.add_child(palette)
	var palette_label := Label.new()
	palette_label.text = "拖入视口："
	palette.add_child(palette_label)
	for i in ChartNote.TYPES.size():
		var template := ObjectTemplate.new()
		template.kind = ChartNote.TYPES[i]
		template.text = ChartTimeline.LABELS[i]
		template.tooltip_text = "拖至视口；优先吸附附近的控制点，否则使用最近拍格，保留落点相对路线的偏移。"
		palette.add_child(template)
	var show_notes := CheckButton.new()
	show_notes.text = "显示已有音符"
	show_notes.toggled.connect(func(enabled: bool) -> void:
		canvas.show_unplaced_objects = enabled
		canvas.queue_redraw())
	palette.add_child(show_notes)
	lower.add_child(message)
	message.clip_text = true

func _trial() -> void:
	var start := trial_start if trial_start >= 0 else canvas.from_ms
	var end := trial_end if trial_end >= 0 else canvas.to_ms
	if start >= end:
		message.text = "试玩起点需要早于终点。"
		return
	preview_requested.emit(start, end)

func _update_trial() -> void:
	var start := trial_start if trial_start >= 0 else canvas.from_ms
	var end := trial_end if trial_end >= 0 else canvas.to_ms
	trial_label.text = "%.2f–%.2f 秒" % [start / 1000.0, end / 1000.0]

func _fill_beats() -> void:
	var changed := data.duplicate(true)
	var points: Array = changed.get("motion_path", generated.duplicate(true))
	var beat := ceili(canvas.grid.beat_at(canvas.from_ms) * canvas.divisor)
	var last := floori(canvas.grid.beat_at(canvas.to_ms) * canvas.divisor)
	var index := 0
	for tick in range(beat, last + 1):
		var ms := canvas.grid.snap(canvas.grid.time_at(float(tick) / canvas.divisor), canvas.divisor)
		while index + 1 < points.size() and float(points[index + 1]["time_ms"]) <= ms: index += 1
		if index + 1 >= points.size() or ms <= float(points[index]["time_ms"]): continue
		_split(points, index, ms)
	changed["motion_path"] = points
	selected = -1
	_publish(changed)

func _split(points: Array, index: int, ms: float) -> void:
	var a: Dictionary = points[index]
	var b: Dictionary = points[index + 1]
	var start := ChartMotionPath.vector(a["position"])
	var finish := ChartMotionPath.vector(b["position"])
	var outgoing := ChartMotionPath.vector(a.get("out", [0, 0]))
	var incoming := ChartMotionPath.vector(b.get("in", [0, 0]))
	var u := inverse_lerp(float(a["time_ms"]), float(b["time_ms"]), ms)
	var at := start.lerp(finish, u)
	var inserted := {"time_ms": ms, "position": [at.x, at.y]}
	if not (outgoing.is_zero_approx() and incoming.is_zero_approx()):
		var p := start.lerp(start + outgoing, u)
		var q := (start + outgoing).lerp(finish + incoming, u)
		var r := (finish + incoming).lerp(finish, u)
		var left := p.lerp(q, u)
		var right := q.lerp(r, u)
		at = left.lerp(right, u)
		a["out"] = [p.x - start.x, p.y - start.y]
		b["in"] = [r.x - finish.x, r.y - finish.y]
		inserted = {"time_ms": ms, "position": [at.x, at.y], "in": [left.x - at.x, left.y - at.y], "out": [right.x - at.x, right.y - at.y]}
	points.insert(index + 1, inserted)

func button(parent: Node, caption: String, action: Callable) -> Button:
	var item := Button.new()
	item.text = caption
	item.pressed.connect(action)
	parent.add_child(item)
	return item

func refresh(source: Dictionary, reset_view := false, dirty := false) -> void:
	data = source.duplicate(true)
	var chapter := maxi(0, Campaign.IDS.find(data["song_id"]))
	var inputs := [data["song_id"], data.get("stage_profile"), data.get("route"), data.get("stage_cues_ms"), data["speed_segments"], data["phrases"][-1]["end_ms"]]
	if inputs != terrain_inputs:
		terrain_inputs = inputs
		if base_terrain: base_terrain.free()
		base_terrain = RouteTerrain.new()
		base_terrain.hide()
		add_child(base_terrain)
		var base := data.duplicate()
		base.erase("motion_path")
		base_terrain.build_chart(base, chapter, false, false)
		generated = RoutePreview.legacy_points(base_terrain)
	canvas.base_terrain = base_terrain
	var old_range := ranges.selected
	ranges.clear()
	ranges.add_item("全曲")
	for phrase: Dictionary in data["phrases"]: ranges.add_item(str(phrase.get("name","乐句")))
	ranges.select(clampi(old_range,0,ranges.item_count-1) if not reset_view else 0)
	route_action.text = "恢复地形路线" if data.has("motion_path") else "启用可编辑路线"
	canvas.hit_offset = JudgementLayout.new(data.get("hit_point_offset",JudgementLayout.default_value())).offset
	hit_x.value = canvas.hit_offset.x
	hit_y.value = canvas.hit_offset.y
	canvas.selected = selected
	canvas.grid = ChartBeatGrid.new(data["bpm"], PackedFloat64Array(data.get("bar_starts_ms", [])))
	canvas.refresh(data.get("motion_path",generated),data.has("motion_path"))
	canvas.placement_notes = data["notes"]
	canvas.bridge_steps = data.get("bridge_steps", [])
	if reset_view or canvas.selected_bridge_item().is_empty(): canvas.clear_bridge_selection()
	bridge_button.visible = str(data["song_id"]) == Campaign.IDS[1]
	canvas.placement_model = canvas.model
	canvas.placement_end_ms = float(data["phrases"][-1]["end_ms"])
	selected = canvas.selected
	_range(reset_view)
	message.text = "已启用独立行进路径，保存与游玩测试均读取此线。" if data.has("motion_path") else "当前为原有路线。拖动或双击添加控制点即可编排。"
	if dirty: message.text += "　·　未保存"
	_show_point()

func _show_point() -> void:
	var editable := canvas.authored and selected >= 0
	for field: SpinBox in [point_time, point_x, point_y]: field.editable = editable
	if editable:
		var point: Dictionary = canvas.points[selected]
		point_time.set_value_no_signal(point["time_ms"])
		point_x.value = point["position"][0]
		point_y.value = point["position"][1]
	else:
		point_time.set_value_no_signal(0)
		point_x.value = 0
		point_y.value = 0

func _range(_reset_view: bool = true) -> void:
	canvas.from_ms = 0
	canvas.to_ms = float(data["phrases"][-1]["end_ms"])
	if ranges.selected > 0:
		var phrase: Dictionary = data["phrases"][ranges.selected-1]
		canvas.from_ms = float(phrase["start_ms"])
		canvas.to_ms = float(phrase["end_ms"])
	transport.set_block_signals(true)
	transport.min_value = canvas.from_ms
	transport.max_value = canvas.to_ms
	transport.step = 1.
	transport.set_value_no_signal(canvas.cursor_ms)
	transport.set_block_signals(false)
	_update_trial()
	canvas.queue_redraw()

func shortcut_focus(reset: bool) -> void:
	canvas.focus_view(reset)

func shortcut_delete() -> void:
	if get_viewport().gui_is_dragging() or canvas.cancel_drag(): return
	if canvas.scene_view:
		var item := canvas.selected_bridge_item()
		if item.is_empty(): return
		if canvas.bridge_note_id < 0:
			_set_bridge_step(float(item["time_ms"]), [])
		else:
			var changed := data.duplicate(true)
			var notes: Array = changed["notes"]
			for i in notes.size():
				if int(notes[i]["id"]) != canvas.bridge_note_id: continue
				changed.get("performance", {}).get("note_bindings", {}).erase(str(canvas.bridge_note_id))
				notes.remove_at(i)
				document_changed.emit(changed)
				break
	elif canvas.overview and selected >= 0:
		_delete()

func shortcut_cancel() -> bool:
	var viewport := get_viewport()
	var canceled := viewport.gui_is_dragging()
	if canceled:
		viewport.gui_cancel_drag()
		canvas.clear_object_preview()
	if canvas.cancel_drag() or canceled: return true
	if canvas.scene_view:
		if canvas.clear_bridge_selection(): return true
	elif selected >= 0:
		_select(-1)
		return true
	return canceled

func step_playhead(direction: int) -> void:
	var start := canvas.from_ms
	var finish := canvas.to_ms
	if canvas.bridge_edit:
		var bridge := canvas.bridge_passage()
		if bridge == null: return
		var span := bridge.bridge_edit_range()
		start = maxf(start, span.x)
		finish = minf(finish, span.y)
		if start >= finish: return
	var tick := canvas.grid.beat_at(canvas.cursor_ms) * canvas.divisor
	var next := floorf(tick + .00001) + 1.0 if direction > 0 else ceilf(tick - .00001) - 1.0
	var start_tick := ceilf(canvas.grid.beat_at(start) * canvas.divisor - .00001)
	var end_tick := floorf(canvas.grid.beat_at(finish) * canvas.divisor + .00001)
	if ranges.selected > 0 and is_equal_approx(finish, canvas.to_ms):
		end_tick = ceilf(canvas.grid.beat_at(finish) * canvas.divisor - .00001) - 1.0
	if end_tick < start_tick: return
	var ms := canvas.grid.time_at(clampf(next, start_tick, end_tick) / canvas.divisor)
	playhead_changed.emit(clampf(canvas.grid.snap(ms, canvas.divisor), start, finish))

func set_cursor(ms: float) -> void:
	canvas.cursor_ms = ms
	if ranges.selected > 0 and (ms < canvas.from_ms or ms >= canvas.to_ms):
		for i in data["phrases"].size():
			var p: Dictionary = data["phrases"][i]
			if ms >= float(p["start_ms"]) and ms < float(p["end_ms"]):
				ranges.select(i+1)
				_range()
				break
	transport.set_value_no_signal(ms)
	var beat := maxf(0., canvas.grid.beat_at(ms))
	play_time.text = "%.2f 秒　·　第 %d 小节 %.2f 拍" % [ms / 1000., floori(beat/4.)+1, fposmod(beat,4.)+1.]
	canvas.queue_redraw()

func _enable() -> void:
	var changed := data.duplicate(true)
	if data.has("motion_path"):
		changed.erase("motion_path")
		selected = -1
		document_changed.emit(changed)
	else:
		changed["motion_path"] = generated.duplicate(true)
		_publish(changed)

func _publish(changed: Dictionary) -> void:
	var errors := ChartMotionPath.validate(changed["motion_path"],float(changed["phrases"][-1]["end_ms"]))
	if not errors.is_empty():
		canvas.refresh(data.get("motion_path",generated),data.has("motion_path"))
		message.text = str(errors)
		return
	document_changed.emit(changed)

func _select(index: int) -> void:
	selected = index
	canvas.selected = index
	_show_point()
	canvas.queue_redraw()

func _move(index: int, field: String, value: Vector2) -> void:
	var source: Array = data.get("motion_path", generated)
	var point: Dictionary = source[index]
	if ChartMotionPath.vector(point.get(field,[0,0])).is_equal_approx(value): return
	var changed := data.duplicate(true)
	if not changed.has("motion_path"): changed["motion_path"] = source.duplicate(true)
	changed["motion_path"][index][field] = [value.x, value.y]
	_publish(changed)

func _insert(ms: float, position: Vector2) -> void:
	var changed := data.duplicate(true)
	if not changed.has("motion_path"): changed["motion_path"] = generated.duplicate(true)
	for i in changed["motion_path"].size():
		if absf(float(changed["motion_path"][i]["time_ms"]) - ms) < 0.001:
			changed["motion_path"][i]["position"] = [position.x, position.y]
			selected = i
			_publish(changed)
			return
	changed["motion_path"].append({"time_ms":ms,"position":[position.x,position.y]})
	changed["motion_path"].sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return float(a["time_ms"]) < float(b["time_ms"]))
	selected = -1
	_publish(changed)

func _apply() -> void:
	if selected < 0 or selected >= canvas.points.size() or not data.has("motion_path"): return
	var changed := data.duplicate(true)
	var point: Dictionary = changed["motion_path"][selected]
	point["time_ms"] = point_time.value
	point["position"] = [point_x.value,point_y.value]
	_publish(changed)

func _delete() -> void:
	if not data.has("motion_path"): return
	if selected <= 0 or selected >= canvas.points.size()-1:
		message.text = "保留起点和终点，可以修改它们的位置。"
		return
	var changed := data.duplicate(true)
	changed["motion_path"].remove_at(selected)
	selected = -1
	_publish(changed)

func _handles() -> void:
	if selected < 0 or selected >= canvas.points.size() or not data.has("motion_path"): return
	var changed := data.duplicate(true)
	var points: Array = changed["motion_path"]
	var point: Dictionary = points[selected]
	var pos := ChartMotionPath.vector(point["position"])
	if selected > 0: point["in"] = [(float(points[selected-1]["position"][0])-pos.x)/3,0]
	if selected+1 < points.size(): point["out"] = [(float(points[selected+1]["position"][0])-pos.x)/3,0]
	_publish(changed)

func _set_hit_offset(offset: Vector2) -> void:
	var changed := data.duplicate(true)
	changed["hit_point_offset"] = [offset.x,offset.y]
	var errors := JudgementLayout.validate(changed["hit_point_offset"])
	if not errors.is_empty():
		message.text = str(errors)
		return
	document_changed.emit(changed)

func _place_object(payload: Dictionary, ms: float, offset: Array) -> void:
	var changed := data.duplicate(true)
	var notes: Array = changed["notes"]
	var note: Dictionary
	if payload.has("id"):
		for existing: Dictionary in notes:
			if int(existing["id"]) == int(payload["id"]):
				note = existing
				break
		if note.is_empty(): return
	else:
		var beat := canvas.grid.beat_at(ms)
		note = ChartNote.placement_template(payload["kind"], minf(canvas.grid.time_at(beat + 1.) - ms, canvas.placement_end_ms - ms))
		var id := 1
		for existing: Dictionary in notes: id = maxi(id, int(existing["id"]) + 1)
		note["id"] = id
		notes.append(note)
	note["time_ms"] = ms
	if payload.get("bridge", false):
		note.erase("route_offset")
		note["bridge_offset"] = offset
	else:
		note.erase("bridge_offset")
		note["route_offset"] = offset
	document_changed.emit(changed)

func _open_bridge() -> void:
	if not canvas.show_bridge():
		message.text = "首段桥面还未载入。"
		return
	var span: Vector2 = canvas.bridge_passage().bridge_edit_range()
	ranges.select(0)
	_range()
	if canvas.cursor_ms < span.x or canvas.cursor_ms > span.y:
		playhead_changed.emit((span.x + span.y) * 0.5)
	canvas.grab_focus()
	message.text = "拖入方向斩；双击设当前拍落脚点，右键删除落脚点。单击选中后可按 F 聚焦、Delete 删除。"

func _set_bridge_step(ms: float, offset: Array) -> void:
	var changed := data.duplicate(true)
	var steps: Array = changed.get("bridge_steps", [])
	for index in range(steps.size() - 1, -1, -1):
		if absf(float(steps[index]["time_ms"]) - ms) < 0.001: steps.remove_at(index)
	if not offset.is_empty(): steps.append({"time_ms": ms, "bridge_offset": offset})
	steps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time_ms"]) < float(b["time_ms"]))
	if steps.is_empty(): changed.erase("bridge_steps")
	else: changed["bridge_steps"] = steps
	document_changed.emit(changed)

class ObjectTemplate extends Button:
	var kind := ""

	func _get_drag_data(_at_position: Vector2) -> Variant:
		var preview := Label.new()
		preview.text = text
		preview.add_theme_color_override("font_color", Color("a44732"))
		set_drag_preview(preview)
		return {"route_object":true,"kind":kind}
