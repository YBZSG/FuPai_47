class_name RouteCanvas
extends Control

signal point_selected(index: int)
signal point_moved(index: int, field: String, value: Vector2)
signal point_inserted(time_ms: float, position: Vector2)
var camera_preview := PathCameraRig.new()
var points: Array = []
var authored := false
var model: ChartMotionPath
var selected := -1
var from_ms := 0.0
var to_ms := 16000.0
var cursor_ms := 0.0
var snap_ms := 125.0
var scale_factor := 0.2
var origin := Vector2.ZERO
var drag_field := ""
var dragging := false
var panning := false
var preview_value := Vector2.ZERO

func _ready() -> void:
	add_child(camera_preview)
	camera_preview.configure(_sample_route)

func _sample_route(ms: float) -> Vector2:
	return model.position_at(ms) if model else Vector2.ZERO

func refresh(source: Array, editable: bool, reset_view: bool = false) -> void:
	points = source.duplicate(true)
	authored = editable
	model = ChartMotionPath.new(points)
	selected = mini(selected,points.size()-1)
	if reset_view: fit()
	queue_redraw()

func screen(world: Vector2) -> Vector2:
	return world*scale_factor+origin

func world(at: Vector2) -> Vector2:
	return (at-origin)/scale_factor

func fit() -> void:
	if model == null or size.x <= 1: return
	var bounds := Rect2(model.position_at(from_ms),Vector2.ONE)
	for step in range(101): bounds = bounds.expand(model.position_at(lerpf(from_ms,to_ms,step/100.0)))
	bounds = bounds.grow(100)
	scale_factor = maxf(0.01,minf((size.x-70)/bounds.size.x,(size.y-70)/bounds.size.y))
	origin = size*0.5-bounds.get_center()*scale_factor
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("f8f5ec"))
	if model == null: return
	var grid := pow(10.0,ceil(log(70.0/scale_factor)/log(10.0)))
	var top_left := world(Vector2.ZERO)
	var bottom_right := world(size)
	for x in range(floori(top_left.x/grid),ceili(bottom_right.x/grid)+1):
		var sx := screen(Vector2(x*grid,0)).x
		draw_line(Vector2(sx,0),Vector2(sx,size.y),Color("e0dfd4"))
		draw_string(ThemeDB.fallback_font,Vector2(sx+3,18),str(roundi(x*grid)),HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("657164"))
	for y in range(floori(top_left.y/grid),ceili(bottom_right.y/grid)+1):
		var sy := screen(Vector2(0,y*grid)).y
		draw_line(Vector2(0,sy),Vector2(size.x,sy),Color("e0dfd4"))
		draw_string(ThemeDB.fallback_font,Vector2(3,sy-3),str(roundi(y*grid)),HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("657164"))
	var line := PackedVector2Array()
	for step in range(401): line.append(screen(model.position_at(lerpf(from_ms,to_ms,step/400.0))))
	draw_polyline(line,Color("386d5e"),3,true)
	for i in points.size():
		var point: Dictionary = points[i]
		var ms := float(point["time_ms"])
		if ms < from_ms or ms > to_ms: continue
		var at := screen(ChartMotionPath.vector(point["position"]))
		if authored:
			draw_circle(at,7 if selected == i else 4,Color("a44732") if selected == i else Color("386d5e"))
			if selected == i:
				draw_string(ThemeDB.fallback_font,at+Vector2(10,-12),"%d ms" % ms,HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("3b4439"))
				for field: String in ["in","out"]:
					var handle := at+ChartMotionPath.vector(point.get(field,[0,0]))*scale_factor
					draw_line(at,handle,Color("ab8c4b"),2)
					draw_rect(Rect2(handle-Vector2(4,4),Vector2(8,8)),Color("ab8c4b"))
	var viewport_size := Vector2(1920,1080)
	var camera_center := camera_preview.target_at(cursor_ms,viewport_size,0.3)
	var frame := Rect2(screen(camera_center-viewport_size*0.5),viewport_size*scale_factor)
	draw_rect(frame,Color(0.2,0.45,0.37,0.05))
	draw_rect(frame,Color("79998b"),false,1.5)
	draw_string(ThemeDB.fallback_font,frame.position+Vector2(5,20),"镜头取景",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("587769"))
	var cursor := screen(model.position_at(cursor_ms))
	draw_string(ThemeDB.fallback_font,cursor+Vector2(12,25),"主角 %.2f s" % (cursor_ms/1000),HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("805c24"))
	draw_circle(cursor,10,Color("c38e32"),false,3)
	draw_line(cursor+Vector2(0,-30),cursor+Vector2(0,25),Color("c38e32"),2)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			var anchor := world(event.position)
			scale_factor = clampf(scale_factor*(1.2 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1/1.2),0.005,5.0)
			origin = event.position-anchor*scale_factor
			queue_redraw()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_MIDDLE: panning = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT and authored:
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
			for i in points.size():
				if screen(ChartMotionPath.vector(points[i]["position"])).distance_to(event.position) < 12:
					selected = i
					dragging = true
					drag_field = "position"
					preview_value = ChartMotionPath.vector(points[i]["position"])
					point_selected.emit(i)
					queue_redraw()
					return
			if event.double_click:
				var nearest_ms := from_ms
				var distance := INF
				for step in range(401):
					var ms := lerpf(from_ms,to_ms,step/400.0)
					var error := screen(model.position_at(ms)).distance_to(event.position)
					if error < distance:
						distance = error
						nearest_ms = ms
				point_inserted.emit(clampf(snappedf(nearest_ms,snap_ms),from_ms,to_ms),world(event.position))
	elif event is InputEventMouseMotion:
		if panning:
			origin += event.relative
			queue_redraw()
		elif dragging:
			preview_value = world(event.position)
			if drag_field != "position": preview_value -= ChartMotionPath.vector(points[selected]["position"])
			points[selected][drag_field] = [preview_value.x,preview_value.y]
			model = ChartMotionPath.new(points)
			queue_redraw()
