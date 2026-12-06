class_name ChartTimeline
extends Control

signal seek_requested(time_ms: float)
signal place(time_ms: float, kind: String)
signal select_item(index: int, event: bool)
signal move_item(index: int, event: bool, time_ms: float)
const ROWS := ["note", "hold", "parry", "slash", "frenzy", "enter_3d", "exit_3d"]
const ARROWS := {"up":"上", "down":"下", "left":"左", "right":"右"}
const LABELS := ["方向斩", "长按", "格挡", "连斩", "连点", "进入 3D", "退出 3D"]
const COLORS := [Color("ac493b"), Color("ab7f31"), Color("4d8580"), Color("687d9f"), Color("a96d91"), Color("526b48"), Color("526b48")]
var data: Dictionary = {}
var grid: ChartBeatGrid
var pixels_per_second := 95.0
var divisor := 4
var cursor_ms := 0.0
var selected := -1
var selected_event := false
var dragging := false
var press_x := 0.
var panning := false
var pan_start_scroll := 0
var pan_scroll := 0.
@onready var scroller := get_parent() as ScrollContainer

func _ready() -> void:
	focus_mode = Control.FOCUS_CLICK

func shortcut_cancel() -> bool:
	if dragging:
		dragging = false
		return true
	if panning:
		panning = false
		scroller.scroll_horizontal = pan_start_scroll
		return true
	return false

func refresh(source: Dictionary) -> void:
	data = source
	grid = ChartBeatGrid.new(data["bpm"], PackedFloat64Array(data.get("bar_starts_ms", [])))
	var duration := float(data["phrases"][-1]["end_ms"])
	custom_minimum_size = Vector2(maxf(1100, duration*pixels_per_second/1000.0+160), 440)
	queue_redraw()

func snap_time(x: float) -> float:
	return snap_ms((x-110)*1000./pixels_per_second)

func snap_ms(ms: float) -> float:
	var limit := float(data["phrases"][-1]["end_ms"])
	var last := (ceilf(grid.beat_at(limit)*divisor)-1.) / divisor
	return clampf(grid.snap(ms, divisor), 0., grid.snap(grid.time_at(last), divisor))

static func sub_times(note: Dictionary) -> PackedFloat64Array:
	var times := PackedFloat64Array(note.get("roll_offsets_ms", []))
	for sub: Dictionary in note.get("sub_hits", []):
		var t := float(sub["offset_ms"])
		if not times.has(t): times.append(t)
	if note["type"] == "parry":
		var duration := float(note.get("duration_ms", 0))
		times.append_array(PackedFloat64Array(note.get("volley_offsets_ms", [0., duration/3., duration*2./3., duration])))
	return times

func _draw() -> void:
	if data.is_empty(): return
	draw_rect(Rect2(Vector2.ZERO,size), Color("f6f1e6"))
	var scale_x := pixels_per_second/1000.0
	if data.has("rhythm_lesson"):
		for i in 2:
			var start := 110.+grid.time_at(i*8.)*scale_x
			var width := (grid.time_at((i+1)*8.)-grid.time_at(i*8.))*scale_x
			draw_rect(Rect2(start,0,width,35),Color("e3e9d9") if i == 0 else Color("ede0cd"))
			draw_string(get_theme_default_font(),Vector2(start+22,25),"先听" if i == 0 else "跟拍", HORIZONTAL_ALIGNMENT_LEFT,-1,17,Ink.SOFT)
	var beats := ceili(grid.beat_at((size.x-110)/scale_x))
	for beat in range(beats+1):
		var x := 110+grid.time_at(beat)*scale_x
		draw_line(Vector2(x,36),Vector2(x,430),Color("cec7b8"),2 if beat%4 == 0 else 1)
		if beat%4 == 0: draw_string(get_theme_default_font(),Vector2(x+3,25),str(beat/4+1),HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("48534a"))
		for division in range(1,divisor):
			var sx := 110+grid.time_at(beat+float(division)/divisor)*scale_x
			draw_line(Vector2(sx,36),Vector2(sx,430),Color("e5dfd3"))
	for row in ROWS.size():
		var y := 75+row*52
		draw_line(Vector2(0,y+26),Vector2(size.x,y+26),Color("d5cfc3"))
		draw_string(get_theme_default_font(),Vector2(6,y+5),LABELS[row],HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("25392f"))
	for event in [false,true]:
		var items: Array = data.get("performance", {}).get("events", []) if event else data["notes"]
		for i in items.size():
			var item: Dictionary = items[i]
			var row := ROWS.find(str(item["type"]))
			if row < 0: continue
			var at := Vector2(110+float(item["time_ms"])*pixels_per_second/1000,75+row*52)
			var width := maxf(12,float(item.get("duration_ms",0))*pixels_per_second/1000)
			draw_rect(Rect2(at-Vector2(5,13),Vector2(width,26)),COLORS[row])
			if not event:
				for t: float in sub_times(item):
					var tick := at + Vector2(t*pixels_per_second/1000.,0)
					draw_line(tick-Vector2(0,9), tick+Vector2(0,9), Color("fff4d8"), 2.)
			if selected == i and selected_event == event: draw_rect(Rect2(at-Vector2(7,15),Vector2(width+4,30)),Color("172f23"),false,2)
			var label := str(item.get("clip_id", "")) if event else str(ARROWS.get(item.get("dir", ""), ""))
			draw_string(get_theme_default_font(),at+Vector2(-5,-16),label,HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("35483d"))
	var cursor_x := 110+cursor_ms*pixels_per_second/1000.0
	draw_line(Vector2(cursor_x,32),Vector2(cursor_x,430),Color("a03228"),2)

func _gui_input(input: InputEvent) -> void:
	if input is InputEventKey and input.pressed and not input.echo and input.keycode == KEY_ESCAPE:
		if shortcut_cancel(): accept_event()
		return
	if input is InputEventMouseButton and input.button_index == MOUSE_BUTTON_MIDDLE:
		if not input.pressed:
			panning = false
		elif scroller != null and not dragging:
			grab_focus()
			pan_start_scroll = scroller.scroll_horizontal
			pan_scroll = pan_start_scroll
			panning = true
		accept_event()
		return
	if input is InputEventMouseMotion and panning:
		var scrollbar := scroller.get_h_scroll_bar()
		pan_scroll = clampf(pan_scroll - input.relative.x, 0., maxf(0., scrollbar.max_value - scrollbar.page))
		scroller.scroll_horizontal = roundi(pan_scroll)
		accept_event()
		return
	if input is InputEventMouseButton and input.button_index == MOUSE_BUTTON_LEFT:
		if panning:
			accept_event()
			return
		if not input.pressed:
			if dragging and absf(input.position.x-press_x) > 3.: move_item.emit(selected,selected_event,snap_time(input.position.x))
			dragging = false
			return
		var row := clampi(roundi((input.position.y-75)/52),0,6)
		if input.position.x < 110: return
		if input.position.y < 44:
			seek_requested.emit(snap_time(input.position.x))
			return
		var is_event := row >= 5
		press_x = input.position.x
		var items: Array = data.get("performance", {}).get("events", []) if is_event else data["notes"]
		var nearest := -1
		var distance := 14.
		for i in items.size():
			if items[i]["type"] != ROWS[row]: continue
			var x := 110+float(items[i]["time_ms"])*pixels_per_second/1000.0
			if absf(x-input.position.x) <= distance:
				distance = absf(x-input.position.x)
				nearest = i
		if nearest >= 0:
			selected = nearest
			selected_event = is_event
			dragging = true
			select_item.emit(nearest,is_event)
			queue_redraw()
			return
		place.emit(snap_time(input.position.x),ROWS[row])
