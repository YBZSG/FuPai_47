class_name RouteCanvas
extends Control

signal hit_point_moved(offset: Vector2)
signal point_selected(index: int)
signal point_moved(index: int, field: String, value: Vector2)
signal point_inserted(time_ms: float, position: Vector2)
var stage: GameStage
signal step_requested(direction: int)
var hit_offset := JudgementLayout.DEFAULT_OFFSET
var dragging_hit := false
var hit_grab_offset := Vector2.ZERO
var points: Array = []
var base_terrain: RouteTerrain
var divisor := 4
var authored := false
var model: ChartMotionPath
var selected := -1
var from_ms := 0.0
var to_ms := 16000.0
var cursor_ms := 0.0
var grid := ChartBeatGrid.new(120.)
var drag_field := ""
var dragging := false
var preview_value := Vector2.ZERO

func _sample_route(ms: float) -> Vector2:
	if not authored and not dragging and base_terrain and base_terrain.runner_track: return base_terrain.runner_track.position_at(ms)
	return model.position_at(ms) if model else Vector2.ZERO

func _hit_frame(ms: float) -> Transform2D:
	var lane := stage._rhythm_lane
	var origin := lane.performer if lane else _sample_route(ms)
	var forward := JudgementLayout.direction_at(lane.route if lane else _sample_route, ms)
	return Transform2D(forward, JudgementLayout.normal_at(forward), origin)

func _target_at(ms: float) -> Vector2:
	return _hit_frame(ms) * hit_offset

func refresh(source: Array, editable: bool) -> void:
	points = source.duplicate(true)
	authored = editable
	model = ChartMotionPath.new(points)
	selected = mini(selected,points.size()-1)
	queue_redraw()

var preview := SubViewport.new()
var overview := true
var view_center := Vector2.ZERO
var view_zoom := 1.0
var panning := false
var pan_origin := Vector2.ZERO
var scene_texture: Texture2D
var scene_view := false
var scene_zoom := 1.0
var scene_pan := Vector2.ZERO
var bridge_edit := false
var bridge_hover := Vector2.INF
var bridge_steps: Array = []
var bridge_note_id := -1
var bridge_step_ms := -INF
signal bridge_step_changed(ms: float, offset: Array)

func bridge_passage() -> CampaignPassage:
	if not is_instance_valid(stage) or stage.chapter_index != 1: return null
	return stage._passage

func show_bridge() -> bool:
	var passage := bridge_passage()
	if passage == null or passage.bridge_edit_range().x >= passage.bridge_edit_range().y: return false
	bridge_edit = true
	show_scene(true)
	if scene_texture != null: return true
	show_scene(false)
	return false

func show_scene(enable: bool) -> void:
	if not is_instance_valid(stage) or not stage.editor_view_ready: return
	scene_view = enable
	panning = false
	if not enable or not bridge_edit: clear_bridge_selection()
	clear_object_preview()
	stage.editor_leave_scene_overview()
	if enable:
		scene_zoom = 1.0
		scene_pan = Vector2.ZERO
	else:
		bridge_edit = false
		scene_texture = null
	refresh_view()

func _ready() -> void:
	focus_mode = Control.FOCUS_CLICK
	var display := SubViewportContainer.new()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.stretch = true
	display.show_behind_parent = true
	add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview.handle_input_locally = false
	preview.gui_disable_input = true
	preview.world_2d = World2D.new()
	display.add_child(preview)
	preview.size_changed.connect(func() -> void: refresh_view.call_deferred())

func fit_level() -> void:
	if not is_instance_valid(stage) or not stage.editor_view_ready: return
	if scene_view:
		stage.editor_leave_scene_overview()
		scene_texture = null
		scene_view = false
		bridge_edit = false
		bridge_hover = Vector2.INF
		clear_bridge_selection()
	if size.x < 2.0 or size.y < 2.0:
		if not resized.is_connected(fit_level): resized.connect(fit_level, CONNECT_ONE_SHOT)
		return
	var bounds := stage.editor_bounds()
	overview = true
	view_center = bounds.get_center()
	view_zoom = minf(size.x / bounds.size.x, size.y / bounds.size.y)
	refresh_view()

func focus_view(reset: bool) -> void:
	if not is_instance_valid(stage) or not stage.editor_view_ready: return
	if scene_view:
		var item := selected_bridge_item()
		var at := _bridge_pixel(item) if not reset and not item.is_empty() else Vector2.INF
		if at.is_finite() and size.y > 0.0:
			scene_pan += (at - size * 0.5) / size.y
		else:
			scene_zoom = 1.0
			scene_pan = Vector2.ZERO
		refresh_view()
	elif not overview:
		refresh_view()
	elif reset or selected < 0 or selected >= points.size():
		fit_level()
	else:
		view_center = ChartMotionPath.vector(points[selected]["position"])
		refresh_view()

func cancel_drag() -> bool:
	var active := dragging or dragging_hit or panning
	if dragging:
		dragging = false
		points = placement_model.points.duplicate(true)
		model = placement_model
		drag_field = ""
	if dragging_hit:
		dragging_hit = false
		hit_offset = preview_value
	if panning:
		panning = false
		if scene_view: scene_pan = pan_origin
		else: view_center = pan_origin
		refresh_view()
	if active: queue_redraw()
	return active

func refresh_view(follow := false, snap := true) -> void:
	if not is_instance_valid(stage) or not stage.editor_view_ready: return
	stage.hud.visible = not overview
	stage.editor_overview = overview
	stage.editor_view_center = view_center
	stage.editor_view_zoom = view_zoom
	stage.editor_follow = follow
	stage.editor_seek(cursor_ms, snap)
	bridge_hover = Vector2.INF
	view_center = stage.editor_view_center
	if scene_view:
		var bridge := bridge_passage()
		if bridge_edit and bridge != null:
			scene_texture = bridge.editor_bridge_frame(size, scene_zoom, scene_pan)
		else:
			scene_texture = stage.editor_scene_texture(size, scene_zoom, scene_pan)
	queue_redraw()

func screen(point: Vector2) -> Vector2:
	return stage.editor_project(point)

func route_point(at: Vector2, seed: Vector2) -> Vector2:
	if overview: return stage.get_canvas_transform().affine_inverse() * at
	# Invert the current camera projection near the point being dragged.
	var point := seed
	for _step in range(9):
		var pixel := screen(point)
		var difference := at - pixel
		if difference.length_squared() < 0.25: break
		var horizontal := (screen(point + Vector2(8, 0)) - pixel) / 8.0
		var vertical := (screen(point + Vector2(0, 8)) - pixel) / 8.0
		var determinant := horizontal.cross(vertical)
		if absf(determinant) < 0.002: break
		var adjustment := Vector2(difference.cross(vertical), horizontal.cross(difference)) / determinant
		point += adjustment.limit_length(160.0)
	return point

func _draw() -> void:
	if not is_instance_valid(stage) or not stage.editor_view_ready or model == null: return
	if scene_view:
		if scene_texture:
			draw_texture_rect(scene_texture, Rect2(Vector2.ZERO, size), false)
		var title := "首段桥面 · 单击选中，双击设落脚点 · F 聚焦 / Home 复位 / Delete 删除" if bridge_edit else "三维布景 · 仅查看 · Home 复位"
		draw_rect(Rect2(4, 4, minf(size.x - 8, 650), 30), Color("263630"))
		draw_string(get_theme_default_font(), Vector2(12, 25), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		if bridge_edit: _draw_bridge()
		return
	if not overview: return
	var ink := Color(0.30, 0.52, 0.53, 0.29)
	if overview:
		var spacing := 120.0 * pow(2.0, maxf(0.0, ceilf(log(0.45 / view_zoom) / log(2.0)))) * view_zoom
		var origin := screen(Vector2.ZERO)
		for x in range(ceili(size.x / spacing) + 1):
			var px := fposmod(origin.x, spacing) + x * spacing
			draw_line(Vector2(px, 0), Vector2(px, size.y), ink)
		for y in range(ceili(size.y / spacing) + 1):
			var py := fposmod(origin.y, spacing) + y * spacing
			draw_line(Vector2(0, py), Vector2(size.x, py), ink)
	var local_from := 0.0 if overview else maxf(from_ms, cursor_ms - 9000.0)
	var local_to := float(points[-1]["time_ms"]) if overview and not points.is_empty() else minf(to_ms, cursor_ms + 9000.0)
	if local_to > local_from:
		var line := PackedVector2Array()
		var segments := clampi(ceili((local_to - local_from) / 40.0), 180, 12000)
		for i in range(segments + 1):
			line.append(screen(_sample_route(lerpf(local_from, local_to, float(i) / segments))))
		draw_polyline(line, Color(0.24, 0.54, 0.48, 0.85), 2, true)
	if overview:
		draw_circle(screen(stage.path_follow.global_position), 6, Color("f2a152"), true, -1, true)
	if not authored and not overview: return
	for i in points.size():
		var point: Dictionary = points[i]
		if float(point["time_ms"]) < local_from or float(point["time_ms"]) > local_to: continue
		var position := ChartMotionPath.vector(point["position"])
		var at := screen(position)
		if not Rect2(Vector2.ZERO, size).grow(20).has_point(at): continue
		draw_circle(at, 7 if selected == i else 4, Color("a44732") if selected == i else Color("386d5e"), true, -1, true)
		if selected != i: continue
		for field: String in ["in", "out"]:
			var offset := ChartMotionPath.vector(point.get(field, [0, 0]))
			if offset.is_zero_approx(): continue
			var handle := screen(position + offset)
			draw_line(at, handle, Color("ab8c4b"), 2, true)
			draw_rect(Rect2(handle - Vector2(4, 4), Vector2(8, 8)), Color("ab8c4b"))
	if stage._rhythm_lane:
		draw_circle(screen(_target_at(cursor_ms)), 12, Color("b3453a"), false, 2, true)

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse or model == null or not is_instance_valid(stage) or not stage.editor_view_ready: return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
		grab_focus()
	if scene_view:
		if event is InputEventMouseButton:
			if bridge_edit and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				var note := _pick_bridge_item(placement_notes, event.position)
				var step := _pick_bridge_item(bridge_steps, event.position)
				clear_bridge_selection()
				if not note.is_empty() and (step.is_empty() or _bridge_pixel(note).distance_squared_to(event.position) <= _bridge_pixel(step).distance_squared_to(event.position)):
					bridge_note_id = int(note["id"])
				elif not step.is_empty():
					bridge_step_ms = float(step["time_ms"])
				if event.double_click and bridge_note_id < 0:
					var candidate := _bridge_candidate(event.position, cursor_ms)
					if not candidate.is_empty():
						bridge_step_ms = cursor_ms
						bridge_step_changed.emit(cursor_ms, candidate["offset"])
				queue_redraw()
			if bridge_edit and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
				var step := _pick_bridge_item(bridge_steps, event.position)
				if not step.is_empty(): bridge_step_changed.emit(step["time_ms"], [])
			if event.button_index == MOUSE_BUTTON_MIDDLE:
				panning = event.pressed
				if panning: pan_origin = scene_pan
			if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
				if bridge_edit and event.shift_pressed:
					step_requested.emit(direction)
				else:
					scene_zoom = clampf(scene_zoom * pow(1.2, -direction), 0.25, 4.0)
					refresh_view()
		elif event is InputEventMouseMotion:
			if panning:
				scene_pan -= event.relative / size.y
				refresh_view()
			elif bridge_edit:
				var candidate := _bridge_candidate(event.position, cursor_ms)
				bridge_hover = candidate.get("position", Vector2.INF)
				queue_redraw()
		accept_event()
		return
	if not overview: return
	if overview and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		panning = event.pressed
		if panning: pan_origin = view_center
		accept_event()
		return
	if overview and event is InputEventMouseMotion and panning:
		view_center -= event.relative / view_zoom
		refresh_view()
		accept_event()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if dragging_hit and not event.pressed:
			dragging_hit = false
			if hit_offset != preview_value: hit_point_moved.emit(hit_offset)
			accept_event()
			return
		var hit := screen(_target_at(cursor_ms))
		if stage._rhythm_lane and event.pressed and hit.distance_to(event.position) < 17:
			dragging_hit = true
			hit_grab_offset = hit - event.position
			preview_value = hit_offset
			accept_event()
			return
	if event is InputEventMouseMotion and dragging_hit:
		var frame := _hit_frame(cursor_ms)
		hit_offset = frame.affine_inverse() * route_point(event.position + hit_grab_offset, _target_at(cursor_ms))
		queue_redraw()
		accept_event()
		return
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			var direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
			if overview and not event.shift_pressed:
				var previous := view_zoom
				view_zoom = clampf(view_zoom * pow(1.2, -direction), minf(view_zoom, 0.025), 4.0)
				view_center += (event.position - size * 0.5) * (1.0 / previous - 1.0 / view_zoom)
				refresh_view()
			else:
				step_requested.emit(direction)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and (authored or overview):
			if not event.pressed:
				if dragging:
					dragging = false
					point_moved.emit(selected,drag_field,preview_value)
				return
			if selected >= 0:
				var point: Dictionary = points[selected]
				for field: String in ["in","out"]:
					var offset := ChartMotionPath.vector(point.get(field,[0,0]))
					if offset.length() > 0 and screen(ChartMotionPath.vector(point["position"])+offset).distance_to(event.position) < 12:
						dragging = true
						drag_field = field
						preview_value = offset
						return
			var nearest := -1
			var radius_squared := 144.0
			for i in points.size():
				if not overview and (float(points[i]["time_ms"]) < from_ms or float(points[i]["time_ms"]) > to_ms): continue
				var distance := screen(ChartMotionPath.vector(points[i]["position"])).distance_squared_to(event.position)
				if distance >= radius_squared: continue
				nearest = i
				radius_squared = distance
			if nearest >= 0:
				selected = nearest
				dragging = true
				drag_field = "position"
				preview_value = ChartMotionPath.vector(points[selected]["position"])
				point_selected.emit(selected)
				queue_redraw()
				return
			if event.double_click:
				var ms := clampf(grid.snap(cursor_ms, divisor), from_ms, to_ms)
				point_inserted.emit(ms, route_point(event.position, _sample_route(ms)))
	elif event is InputEventMouseMotion and dragging:
		var point := ChartMotionPath.vector(points[selected]["position"])
		var handle := Vector2.ZERO if drag_field == "position" else point
		preview_value = route_point(event.position, handle + preview_value) - handle
		points[selected][drag_field] = [preview_value.x,preview_value.y]
		model = ChartMotionPath.new(points)
		queue_redraw()

signal object_dropped(payload: Dictionary, time_ms: float, offset: Array)
var placement_notes: Array = []
var placement_model: ChartMotionPath
var placement_end_ms := 0.0
var show_unplaced_objects := false
var object_preview: Dictionary = {}
var dragging_object := false

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		var payload: Variant = get_viewport().gui_get_drag_data()
		dragging_object = is_visible_in_tree() and payload is Dictionary and payload.get("route_object", false)
	elif what == NOTIFICATION_DRAG_END:
		if dragging_object and not get_viewport().gui_is_drag_successful():
			if bridge_edit: clear_bridge_selection()
			elif selected >= 0: point_selected.emit(-1)
		dragging_object = false
		clear_object_preview()

func clear_object_preview() -> void:
	if object_preview.is_empty(): return
	object_preview.clear()
	queue_redraw()

func _get_drag_data(at_position: Vector2) -> Variant:
	if not _placement_ready(): return null
	var closest: Dictionary = {}
	var distance := 100.0
	for note: Dictionary in placement_notes:
		var at := Vector2.INF
		if bridge_edit:
			if not note.has("bridge_offset"): continue
			var bridge := bridge_passage()
			if bridge == null: return null
			var point := bridge.bridge_position(note["time_ms"], note["bridge_offset"])
			if not point.is_finite(): continue
			at = bridge.editor_bridge_project(point, size)
		else:
			if not note.has("route_offset") or not _object_visible(float(note["time_ms"])): continue
			at = screen(_object_position(note))
		var gap := at.distance_squared_to(at_position)
		if gap < distance:
			closest = note
			distance = gap
	if closest.is_empty(): return null
	cancel_drag()
	var preview := Label.new()
	preview.text = ChartTimeline.LABELS[ChartNote.TYPES.find(closest["type"])]
	set_drag_preview(preview)
	return {"route_object":true,"kind":closest["type"],"id":closest["id"]}

func _can_drop_data(at_position: Vector2, payload: Variant) -> bool:
	if not payload is Dictionary or not payload.get("route_object", false) or payload.get("kind") not in ChartNote.TYPES or not _placement_ready():
		clear_object_preview()
		return false
	object_preview = _object_candidate(at_position, payload)
	if not object_preview.is_empty(): object_preview["kind"] = payload["kind"]
	queue_redraw()
	return not object_preview.is_empty()

func _drop_data(at_position: Vector2, payload: Variant) -> void:
	if not _placement_ready(): return
	var candidate := _object_candidate(at_position, payload)
	clear_object_preview()
	if not candidate.is_empty():
		var placement: Dictionary = payload.duplicate()
		placement["bridge"] = bridge_edit
		object_dropped.emit(placement, candidate["ms"], candidate["offset"])

func _placement_ready() -> bool:
	return (bridge_edit if scene_view else overview) and model != null and placement_end_ms > 0.0 and is_instance_valid(stage) and stage.editor_view_ready

func _object_visible(ms: float) -> bool:
	return overview or (ms >= maxf(from_ms, cursor_ms - 9000.) and ms <= minf(to_ms, cursor_ms + 9000.))

func _placement_route(ms: float) -> Vector2:
	if authored: return model.position_at(ms)
	return base_terrain.position_at_time(ms) if is_instance_valid(base_terrain) else _sample_route(ms)

func _object_position(note: Dictionary) -> Vector2:
	var ms := float(note["time_ms"])
	return ChartNote.route_position(_placement_route, ms, note["route_offset"]) if note.has("route_offset") else _placement_route(ms)

func _placement_at(at: Vector2) -> Dictionary:
	if not Rect2(Vector2.ZERO, size).has_point(at): return {}
	var start := 0.0 if overview else maxf(from_ms, cursor_ms - 9000.)
	var finish := placement_end_ms if overview else minf(to_ms, cursor_ms + 9000.)
	var first_tick := ceili(grid.beat_at(start) * divisor - .000001)
	var last_tick := floori(grid.beat_at(finish) * divisor + .000001)
	var ms := -1.0
	var best := 18.0 * 18.0
	if authored:
		for point: Dictionary in points:
			var time := float(point["time_ms"])
			if time < start or time > finish or time >= placement_end_ms: continue
			var distance := screen(ChartMotionPath.vector(point["position"])).distance_squared_to(at)
			if distance <= best:
				best = distance
				ms = time
	var on_node := ms >= 0.0
	if not on_node:
		best = INF
		for tick in range(first_tick, last_tick + 1):
			var time := grid.snap(grid.time_at(float(tick) / divisor), divisor)
			if time < 0.0 or time >= placement_end_ms: continue
			var distance := screen(_placement_route(time)).distance_squared_to(at)
			if distance < best:
				best = distance
				ms = time
	if ms < 0.0: return {}
	var anchor := _placement_route(ms)
	var position := route_point(at, anchor)
	if not position.is_finite() or not screen(position).is_finite() or screen(position).distance_to(at) > 4.0: return {}
	return {"ms":ms,"anchor":anchor,"position":position,"offset":ChartNote.route_offset(_placement_route, ms, position),"on_node":on_node}

func clear_bridge_selection() -> bool:
	if bridge_note_id < 0 and not is_finite(bridge_step_ms): return false
	bridge_note_id = -1
	bridge_step_ms = -INF
	queue_redraw()
	return true

func selected_bridge_item() -> Dictionary:
	if not bridge_edit: return {}
	if bridge_note_id >= 0:
		for note: Dictionary in placement_notes:
			if int(note["id"]) == bridge_note_id and note.has("bridge_offset"): return note
	elif is_finite(bridge_step_ms):
		for step: Dictionary in bridge_steps:
			if absf(float(step["time_ms"]) - bridge_step_ms) < 0.001: return step
	return {}

func _bridge_pixel(item: Dictionary) -> Vector2:
	var bridge := bridge_passage()
	if bridge == null: return Vector2.INF
	return bridge.editor_bridge_project(bridge.bridge_position(item["time_ms"], item["bridge_offset"]), size)

func _pick_bridge_item(items: Array, at: Vector2) -> Dictionary:
	var closest: Dictionary = {}
	var gap := 12.0 * 12.0
	for item: Dictionary in items:
		if not item.has("bridge_offset"): continue
		var distance := _bridge_pixel(item).distance_squared_to(at)
		if distance <= gap:
			closest = item
			gap = distance
	return closest

func _bridge_candidate(at: Vector2, ms: float) -> Dictionary:
	var bridge := bridge_passage()
	if bridge == null or not Rect2(Vector2.ZERO, size).has_point(at): return {}
	var range_ms := bridge.bridge_edit_range()
	if ms < range_ms.x or ms > range_ms.y: return {}
	var surface := bridge.editor_bridge_pick(at, size)
	if not surface.is_finite(): return {}
	return _bridge_bind(surface, ms)

func _bridge_bind(surface: Vector3, ms: float) -> Dictionary:
	var bridge := bridge_passage()
	var offset := bridge.bridge_offset_at(ms, surface)
	if offset.is_empty(): return {}
	var anchor := bridge.bridge_position(ms, [0.0, 0.0])
	if not anchor.is_finite(): return {}
	return {"ms": ms, "offset": offset, "position": bridge.editor_bridge_project(surface, size),
		"anchor": bridge.editor_bridge_project(anchor, size), "on_node": false}

func _object_candidate(at: Vector2, payload: Dictionary) -> Dictionary:
	if not bridge_edit: return _placement_at(at)
	if payload.get("kind") != "note": return {}
	var bridge := bridge_passage()
	if bridge == null or not Rect2(Vector2.ZERO, size).has_point(at): return {}
	var surface := bridge.editor_bridge_pick(at, size)
	if not surface.is_finite(): return {}
	var span := bridge.bridge_edit_range()
	if payload.has("id"):
		for note: Dictionary in placement_notes:
			if int(note["id"]) != int(payload["id"]): continue
			var ms := float(note["time_ms"])
			return _bridge_bind(surface, ms) if ms >= span.x and ms <= span.y else {}
		return {}
	var closest := {}
	var best := 18.0 * 18.0
	for point: Dictionary in points:
		var ms := float(point["time_ms"])
		if ms < span.x or ms > span.y: continue
		var anchor := bridge.bridge_position(ms, [0., 0.])
		if not anchor.is_finite(): continue
		var distance := bridge.editor_bridge_project(anchor, size).distance_squared_to(at)
		if distance >= best: continue
		var candidate := _bridge_bind(surface, ms)
		if candidate.is_empty(): continue
		best = distance
		closest = candidate
	if not closest.is_empty():
		closest["on_node"] = true
		return closest
	best = INF
	for tick in range(ceili(grid.beat_at(span.x) * divisor), floori(grid.beat_at(span.y) * divisor) + 1):
		var ms := grid.time_at(float(tick) / divisor)
		var anchor := bridge.bridge_position(ms, [0., 0.])
		if not anchor.is_finite(): continue
		var distance := anchor.distance_squared_to(surface)
		if distance >= best: continue
		var candidate := _bridge_bind(surface, ms)
		if candidate.is_empty(): continue
		best = distance
		closest = candidate
	return closest

func _draw_bridge() -> void:
	if bridge_passage() == null: return
	for step: Dictionary in bridge_steps:
		var at := _bridge_pixel(step)
		if at.is_finite():
			draw_circle(at, 7., Color("78d5c9"), true, -1., true)
			draw_circle(at, 8., Color("263630"), false, 2., true)
	for note: Dictionary in placement_notes:
		if not note.has("bridge_offset"): continue
		var at := _bridge_pixel(note)
		if at.is_finite():
			draw_circle(at, 8., Color("fff2d9"), true, -1., true)
			draw_circle(at, 5., Color("a44732"), true, -1., true)
	if bridge_hover.is_finite() and object_preview.is_empty():
		draw_circle(bridge_hover, 7., Color("78d5c9"), false, 2., true)
	var item := selected_bridge_item()
	if not item.is_empty():
		var at := _bridge_pixel(item)
		if at.is_finite(): draw_circle(at, 12., Color("ffbd61"), false, 2., true)

func draw_object_placements() -> void:
	if not _placement_ready(): return
	if bridge_edit:
		if not object_preview.is_empty(): _draw_placement_preview(object_preview["position"], object_preview["anchor"])
		return
	var view := Rect2(Vector2.ZERO, size)
	for note: Dictionary in placement_notes:
		var placed := note.has("route_offset")
		if not placed and (not overview or not show_unplaced_objects): continue
		if not _object_visible(float(note["time_ms"])): continue
		var at := screen(_object_position(note))
		if not view.grow(12.).has_point(at): continue
		var index := ChartNote.TYPES.find(note["type"])
		if index < 0: continue
		var ink: Color = ChartTimeline.COLORS[index]
		if placed:
			draw_circle(at, 7., Color("fff2d9"), true, -1., true)
			draw_circle(at, 5., ink, true, -1., true)
		else:
			draw_circle(at, 3., Color(ink, .62), false, 1.5, true)
	if object_preview.is_empty(): return
	_draw_placement_preview(screen(object_preview["position"]), screen(object_preview["anchor"]))

func _draw_placement_preview(at: Vector2, anchor: Vector2) -> void:
	var ink := Color("ffbd61")
	draw_line(anchor, at, ink, 2., true)
	draw_circle(anchor, 7., ink, false, 2., true)
	draw_circle(at, 10., Color(ink, .45), true, -1., true)
	draw_circle(at, 10., ink, false, 2., true)
	var label := "%s · %s %.3f 秒" % [ChartTimeline.LABELS[ChartNote.TYPES.find(object_preview["kind"])], "节点" if object_preview["on_node"] else "拍格", float(object_preview["ms"]) / 1000.]
	var font := get_theme_default_font()
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var caption := Vector2(clampf(at.x + 14., 4., maxf(4., size.x - width - 12.)), clampf(at.y - 16., 22., maxf(22., size.y - 4.)))
	draw_rect(Rect2(caption + Vector2(-5., -16.), Vector2(width + 10., 22.)), Color("263630"))
	draw_string(font, caption, label, HORIZONTAL_ALIGNMENT_LEFT, -1., 14, Color("fff2d9"))
