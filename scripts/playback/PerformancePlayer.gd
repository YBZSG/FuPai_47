class_name PerformancePlayer
extends Node2D

var timeline: PerformanceTimeline
var active_id := ""
var view: SubViewport
var display: SubViewportContainer
var animation: AnimationPlayer
var clip_data: Dictionary = {}

func configure(document: ChartDocument) -> void:
	timeline = PerformanceTimeline.new(document.data.get("performance", {}))
	set_as_top_level(true)

func set_time(time_ms: float) -> void:
	transform = get_canvas_transform().affine_inverse()
	var window := timeline.at(time_ms)
	var id := str(window.get("clip_id", ""))
	var clip: Dictionary = window.get("clip", {})
	# Creek has its own existing 3D compositor. Generic clips use a viewport and animation.
	if clip.get("adapter", "animation") == "creek": id = ""
	if id != active_id:
		_clear()
		active_id = id
		if id != "": _open(clip)
	if animation and not window.is_empty():
		var seconds := (time_ms-float(window["start_ms"])+float(clip_data.get("offset_ms", 0)))/1000.0
		animation.seek(seconds, true)

func _open(clip: Dictionary) -> void:
	clip_data = clip
	display = SubViewportContainer.new()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.stretch = true
	display.size = get_viewport().get_visible_rect().size
	add_child(display)
	view = SubViewport.new()
	view.size = Vector2i(get_viewport().get_visible_rect().size)
	view.own_world_3d = true
	view.transparent_bg = true
	display.add_child(view)
	var world := load(str(clip["scene_path"])).instantiate() as Node3D
	if world == null:
		push_error("3D 表演场景根节点必须为 Node3D")
		return
	view.add_child(world)
	animation = world.get_node_or_null(NodePath(str(clip.get("animation_player", "AnimationPlayer")))) as AnimationPlayer
	if animation and animation.has_animation(str(clip.get("animation", ""))):
		animation.play(str(clip["animation"]))
		animation.pause()
	else:
		push_error("3D 表演缺少指定动画")

func _clear() -> void:
	animation = null
	if is_instance_valid(display):
		display.hide()
		display.queue_free()
	display = null
