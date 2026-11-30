class_name ChartTimeline
extends Control

signal place(time_ms: float, kind: String)
signal select_item(index: int, event: bool)
signal move_item(index: int, event: bool, time_ms: float)
const ROWS := ["note", "hold", "parry", "slash", "frenzy", "enter_3d", "exit_3d"]
const LABELS := ["方向斩", "长按", "格挡", "连斩", "连点", "进入 3D", "退出 3D"]
const COLORS := [Color("ac493b"), Color("ab7f31"), Color("4d8580"), Color("687d9f"), Color("a96d91"), Color("526b48"), Color("526b48")]
var data: Dictionary = {}
var pixels_per_second := 95.0
var divisor := 4
var cursor_ms := 0.0
var selected := -1
var selected_event := false
var dragging := false

func refresh(source: Dictionary) -> void:
	data = source
	var duration := float(data["phrases"][-1]["end_ms"])
	custom_minimum_size = Vector2(maxf(1100, duration*pixels_per_second/1000.0+160), 440)
	queue_redraw()

func snap_time(x: float) -> float:
	var step := 60000.0 / float(data["bpm"]) / divisor
	return maxf(0, snappedf((x-110)*1000.0/pixels_per_second, step))

func _draw() -> void:
	if data.is_empty(): return
	draw_rect(Rect2(Vector2.ZERO,size), Color("f6f1e6"))
	var beat_ms := 60000.0/float(data["bpm"])
	var beats := ceili((size.x-110)*1000.0/pixels_per_second/beat_ms)
	for beat in range(beats+1):
		var x := 110+beat*beat_ms*pixels_per_second/1000.0
		draw_line(Vector2(x,36),Vector2(x,430),Color("cec7b8"),2 if beat%4 == 0 else 1)
		if beat%4 == 0: draw_string(ThemeDB.fallback_font,Vector2(x+3,25),str(beat/4+1),HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("48534a"))
		for division in range(1,divisor):
			var sx := x+division*beat_ms/divisor*pixels_per_second/1000.0
			draw_line(Vector2(sx,36),Vector2(sx,430),Color("e5dfd3"))
	for row in ROWS.size():
		var y := 52+row*54
		draw_line(Vector2(0,y+27),Vector2(size.x,y+27),Color("d5cfc3"))
		draw_string(ThemeDB.fallback_font,Vector2(6,y+5),LABELS[row],HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("25392f"))
	for event in [false,true]:
		var items: Array = data["performance"]["events"] if event else data["notes"]
		for i in items.size():
			var item: Dictionary = items[i]
			var row := ROWS.find(str(item["type"]))
			if row < 0: continue
			var at := Vector2(110+float(item["time_ms"])*pixels_per_second/1000,52+row*54)
			var width := maxf(12,float(item.get("duration_ms",0))*pixels_per_second/1000)
			draw_rect(Rect2(at-Vector2(5,13),Vector2(width,26)),COLORS[row])
			if selected == i and selected_event == event: draw_rect(Rect2(at-Vector2(7,15),Vector2(width+4,30)),Color("172f23"),false,2)
			var label := str(item.get("clip_id", "")) if event else str(int(item["id"]))+" "+str(item.get("dir",""))
			draw_string(ThemeDB.fallback_font,at+Vector2(0,-17),label,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("35483d"))
	var cursor_x := 110+cursor_ms*pixels_per_second/1000.0
	draw_line(Vector2(cursor_x,32),Vector2(cursor_x,430),Color("a03228"),2)

func _gui_input(input: InputEvent) -> void:
	if input is InputEventMouseButton and input.button_index == MOUSE_BUTTON_LEFT:
		if not input.pressed:
			if dragging: move_item.emit(selected,selected_event,snap_time(input.position.x))
			dragging = false
			return
		var row := clampi(roundi((input.position.y-52)/54),0,6)
		if input.position.x < 110: return
		var is_event := row >= 5
		var items: Array = data["performance"]["events"] if is_event else data["notes"]
		for i in items.size():
			if items[i]["type"] != ROWS[row]: continue
			var x := 110+float(items[i]["time_ms"])*pixels_per_second/1000.0
			if absf(x-input.position.x) <= 14:
				selected = i
				selected_event = is_event
				dragging = true
				select_item.emit(i,is_event)
				queue_redraw()
				return
		place.emit(snap_time(input.position.x),ROWS[row])
