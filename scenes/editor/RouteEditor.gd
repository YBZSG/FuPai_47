class_name RouteEditor
extends PanelContainer

signal document_changed(data: Dictionary)
signal playback_requested()
signal playhead_changed(time_ms: float)
signal undo_requested()
signal redo_requested()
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
	button(bar,"返回编谱",hide)
	button(bar,"从当前路线生成控制点",_enable)
	bar.add_child(ranges)
	ranges.item_selected.connect(func(_index: int) -> void: _range())
	button(bar,"适应视图",canvas.fit)
	button(bar,"播放 / 暂停",func() -> void: playback_requested.emit())
	button(bar,"撤销",func() -> void: undo_requested.emit())
	button(bar,"重做",func() -> void: redo_requested.emit())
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
	for entry: Array in [["时间 ms",point_time],["世界 X",point_x],["世界 Y",point_y]]:
		var label := Label.new()
		label.text = entry[0]
		properties.add_child(label)
		var input: SpinBox = entry[1]
		input.min_value = -1000000 if input != point_time else 0
		input.max_value = 3600000
		input.step = 1
		input.custom_minimum_size.x = 170
		properties.add_child(input)
	point_time.value_changed.connect(func(ms: float) -> void: playhead_changed.emit(ms))
	button(properties,"应用控制点",_apply)
	button(properties,"在此时间加点",func() -> void: _insert(point_time.value,canvas.model.position_at(point_time.value)))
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
	button(hit_properties,"判定点复位",func() -> void: _set_hit_offset(JudgementLayout.DEFAULT_OFFSET))
	root.add_child(message)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func button(parent: Node, caption: String, action: Callable) -> void:
	var item := Button.new()
	item.text = caption
	item.pressed.connect(action)
	parent.add_child(item)

func refresh(source: Dictionary, reset_view: bool = false) -> void:
	data = source.duplicate(true)
	if not data.has("motion_path") and (reset_view or generated.is_empty()): generated = RoutePreview.legacy_points(data)
	var old_range := ranges.selected
	ranges.clear()
	ranges.add_item("全曲")
	for phrase: Dictionary in data["phrases"]: ranges.add_item(str(phrase.get("name","乐句")))
	ranges.select(clampi(old_range,0,ranges.item_count-1) if not reset_view else 1)
	canvas.hit_offset = JudgementLayout.new(data.get("hit_point_offset",JudgementLayout.default_value())).offset
	canvas.note_data = data["notes"]
	hit_x.value = canvas.hit_offset.x
	hit_y.value = canvas.hit_offset.y
	canvas.selected = selected
	canvas.snap_ms = 60000.0/float(data["bpm"])/4.0
	canvas.refresh(data.get("motion_path",generated),data.has("motion_path"))
	selected = canvas.selected
	_range(reset_view)
	message.text = "已启用独立行进路径，保存与游玩测试均读取此线。" if data.has("motion_path") else "当前为地形生成路线预览。点击生成控制点后开始编排。"
	if selected >= 0 and selected < canvas.points.size(): _select(selected)

func _range(reset_view: bool = true) -> void:
	canvas.from_ms = 0
	canvas.to_ms = float(data["phrases"][-1]["end_ms"])
	if ranges.selected > 0:
		var phrase: Dictionary = data["phrases"][ranges.selected-1]
		canvas.from_ms = float(phrase["start_ms"])
		canvas.to_ms = float(phrase["end_ms"])
	if reset_view: canvas.fit()
	canvas.queue_redraw()

func _enable() -> void:
	if data.has("motion_path"):
		message.text = "当前已经启用独立路径。"
		return
	var changed := data.duplicate(true)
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
	var point: Dictionary = canvas.points[index]
	point_time.value = float(point["time_ms"])
	point_x.value = float(point["position"][0])
	point_y.value = float(point["position"][1])
	canvas.cursor_ms = point_time.value
	canvas.queue_redraw()

func _move(index: int, field: String, value: Vector2) -> void:
	if not data.has("motion_path"): return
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
