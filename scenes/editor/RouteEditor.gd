class_name RouteEditor
extends PanelContainer

signal document_changed(data: Dictionary)
signal playback_requested()
signal playhead_changed(time_ms: float)
signal undo_requested()
signal redo_requested()
signal save_requested()
signal preview_requested()
signal home_requested()
var chapter_choice := OptionButton.new()
var lesson_label := Label.new()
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

func _ready() -> void:
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("ebe5d8")
	paper.set_content_margin_all(12)
	add_theme_stylebox_override("panel",paper)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 20
	offset_right = -20
	offset_top = 20
	offset_bottom = -20
	z_index = 50
	var root := VBoxContainer.new()
	add_child(root)
	var bar := HBoxContainer.new()
	root.add_child(bar)
	bar.add_child(chapter_choice)
	button(bar,"音符时间轴",hide)
	button(bar,"保存",func() -> void: save_requested.emit())
	button(bar,"从光标试玩",func() -> void: preview_requested.emit())
	button(bar,"返回主菜单",func() -> void: home_requested.emit())
	root.add_child(lesson_label)
	bar = HBoxContainer.new()
	root.add_child(bar)
	route_action = button(bar,"生成路径控制点",_enable)
	bar.add_child(ranges)
	ranges.item_selected.connect(func(_index: int) -> void:
		_range()
		playhead_changed.emit(canvas.from_ms))
	button(bar,"适应视图",canvas.fit)
	button(bar,"播放 / 暂停",func() -> void: playback_requested.emit())
	button(bar,"撤销",func() -> void: undo_requested.emit())
	button(bar,"重做",func() -> void: redo_requested.emit())
	transport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	transport.tooltip_text = "拖动定位到当前乐句的拍点"
	transport.value_changed.connect(func(ms: float) -> void: playhead_changed.emit(clampf(canvas.grid.snap(ms, canvas.divisor), canvas.from_ms, canvas.to_ms)))
	bar.add_child(transport)
	play_time.custom_minimum_size.x = 270
	bar.add_child(play_time)
	var help := Label.new()
	help.text = "拖动控制点编排主角行进线，双击线附近加点。拖动红色判定点调整位置，蓝线显示音符轨道。滚轮缩放，中键平移。"
	root.add_child(help)
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.custom_minimum_size.y = 350
	canvas.clip_contents = true
	root.add_child(canvas)
	canvas.hit_point_moved.connect(_set_hit_offset)
	canvas.point_selected.connect(_select)
	canvas.point_moved.connect(_move)
	canvas.point_inserted.connect(_insert)
	var properties := HBoxContainer.new()
	root.add_child(properties)
	for entry: Array in [["控制点时间 ms",point_time],["世界 X",point_x],["世界 Y",point_y]]:
		var label := Label.new()
		label.text = entry[0]
		properties.add_child(label)
		var input: SpinBox = entry[1]
		input.min_value = -1000000 if input != point_time else 0
		input.max_value = 3600000
		input.step = 1
		input.custom_minimum_size.x = 170
		properties.add_child(input)
	button(properties,"应用控制点",_apply)
	button(properties,"在光标处加点",func() -> void:
		var ms := clampf(canvas.grid.snap(canvas.cursor_ms, canvas.divisor), canvas.from_ms, canvas.to_ms)
		_insert(ms, canvas.model.position_at(ms)))
	button(properties,"删除点",_delete)
	button(properties,"曲线手柄",_handles)
	var hit_properties := HBoxContainer.new()
	root.add_child(hit_properties)
	for entry: Array in [["判定点偏移 X",hit_x],["Y",hit_y]]:
		var label := Label.new()
		label.text = entry[0]
		hit_properties.add_child(label)
		var input: SpinBox = entry[1]
		input.min_value = -100000
		input.max_value = 100000
		input.step = 1
		input.custom_minimum_size.x = 160
		hit_properties.add_child(input)
	button(hit_properties,"应用判定点",func() -> void: _set_hit_offset(Vector2(hit_x.value,hit_y.value)))
	button(hit_properties,"恢复关卡判定",func() -> void:
		var changed := data.duplicate(true)
		changed.erase("hit_point_offset")
		document_changed.emit(changed))
	root.add_child(message)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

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
	canvas.chapter = chapter
	canvas.speed_segments = data["speed_segments"]
	var lesson: Dictionary = data.get("rhythm_lesson", {})
	var bpm := "%.0f BPM" % float(data["bpm"])
	lesson_label.text = bpm if lesson.is_empty() else "%s　·　%s　　%s" % [bpm, lesson["name"], lesson["count"]]
	var old_range := ranges.selected
	ranges.clear()
	ranges.add_item("全曲")
	for phrase: Dictionary in data["phrases"]: ranges.add_item(str(phrase.get("name","乐句")))
	ranges.select(clampi(old_range,0,ranges.item_count-1) if not reset_view else 1)
	route_action.text = "恢复地形路线" if data.has("motion_path") else "生成路径控制点"
	canvas.fixed_hit = data.has("hit_point_offset")
	canvas.hit_offset = JudgementLayout.new(data.get("hit_point_offset",JudgementLayout.default_value())).offset
	canvas.note_data = data["notes"]
	hit_x.value = canvas.hit_offset.x
	hit_y.value = canvas.hit_offset.y
	canvas.selected = selected
	canvas.grid = ChartBeatGrid.new(data["bpm"], PackedFloat64Array(data.get("bar_starts_ms", [])))
	canvas.refresh(data.get("motion_path",generated),data.has("motion_path"))
	selected = canvas.selected
	_range(reset_view)
	message.text = "已启用独立行进路径，保存与游玩测试均读取此线。" if data.has("motion_path") else "当前为地形生成路线预览。点击生成控制点后开始编排。"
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

func _range(reset_view: bool = true) -> void:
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
	if reset_view: canvas.fit()
	canvas.queue_redraw()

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
	playhead_changed.emit(point_time.value)
	canvas.queue_redraw()

func _move(index: int, field: String, value: Vector2) -> void:
	if not data.has("motion_path"): return
	var point: Dictionary = data["motion_path"][index]
	if ChartMotionPath.vector(point.get(field,[0,0])).is_equal_approx(value): return
	var changed := data.duplicate(true)
	changed["motion_path"][index][field] = [snappedf(value.x,1),snappedf(value.y,1)]
	_publish(changed)

func _insert(ms: float, position: Vector2) -> void:
	if not data.has("motion_path"):
		message.text = "请先生成控制点。"
		return
	var changed := data.duplicate(true)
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
