class_name RunnerScenery
extends Node2D

## All decorative depth planes consume one unshaken camera transform.
const BUILDINGS := preload("res://assets/art/campaign/wayside_buildings.png")
const FOREGROUND := preload("res://assets/art/valley_fern_bank.png")
var track: RunnerMotionTrack
var camera_center := Vector2.ZERO
var viewport_size := Vector2(1920,1080)
var now_ms := 0.
var foreground := false

func set_frame(ms: float, center: Vector2, size: Vector2) -> void:
	now_ms=ms
	camera_center=center
	viewport_size=size
	queue_redraw()

func _draw() -> void:
	if not track: return
	var view := Rect2(camera_center-viewport_size*.5,viewport_size)
	if foreground:
		var width := 1600.
		var phase := fposmod(camera_center.x*1.25,width)
		for i in range(-1,ceili(viewport_size.x/width)+1):
			draw_texture_rect(FOREGROUND,Rect2(view.position.x+i*width-phase,view.end.y-160.,width,230.),false,Color(.64,.70,.60,.44))
		return
	draw_rect(view,Color("eee6d6"))
	# Repeated distant silhouettes contain no nearby interaction landmarks.
	for band in range(3):
		var rate: float = [.10,.20,.34][band]
		var spacing: float = [1700.,1200.,900.][band]
		var baseline := view.position.y+viewport_size.y*(.48+.07*band)
		var first := floori(camera_center.x*rate/spacing)-2
		for i in range(first,first+ceili(viewport_size.x/spacing)+5):
			var x := view.position.x+i*spacing-camera_center.x*rate
			var height := (190.-band*35.)*(1.+.22*sin(i*1.73))
			var ridge := PackedVector2Array([Vector2(x-200.,baseline+160.),Vector2(x+spacing*.22,baseline-height*.54),Vector2(x+spacing*.42,baseline-height),Vector2(x+spacing*.68,baseline-height*.39),Vector2(x+spacing+200.,baseline+160.)])
			draw_colored_polygon(ridge,[Color("d4d8c8"),Color("b8c5b5"),Color("9daf9f")][band])
	var cell := BUILDINGS.get_size()/Vector2(3,2)
	var first_building := floori(camera_center.x*.65/820.)-2
	for i in range(first_building,first_building+ceili(viewport_size.x/820.)+5):
		var x := view.position.x+i*820.-camera_center.x*.65
		var source := Rect2(Vector2(posmod(i,3),posmod(i,2))*cell+Vector2.ONE,cell-Vector2(2,2))
		var height := 270.+70.*sin(i*1.2)
		draw_texture_rect_region(BUILDINGS,Rect2(x,track.ground_at(now_ms).y-height+20.,height*cell.x/cell.y,height),source,Color(.77,.81,.70,.8))
	var s := track.distance_at(now_ms)
	var points := PackedVector2Array()
	for distance in range(floori(maxf(0.,s-viewport_size.x)/40.),ceili(minf(track.curve.get_baked_length(),s+viewport_size.x*1.4)/40.)+1):
		points.append(track.curve.sample_baked(distance*40.))
	if points.size()<2: return
	var fill := points.duplicate()
	fill.append(Vector2(points[-1].x,view.end.y+2000.))
	fill.append(Vector2(points[0].x,view.end.y+2000.))
	draw_colored_polygon(fill,Color("c5c7ac"))
	draw_polyline(points,Color("526450"),5.,true)
	for distance in range(floori(maxf(0.,s-viewport_size.x)/110.),ceili(minf(track.curve.get_baked_length(),s+viewport_size.x*1.4)/110.)):
		var at := track.curve.sample_baked(distance*110.)+Vector2(0,10.)
		draw_line(at,at+Vector2(32.,2.),Color("8c987c"),3.,true)
