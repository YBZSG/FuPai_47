class_name RhythmLane
extends Node2D

## Rhythm visuals consume judgement states and a path sampler. They own no scoring rules.
var states: Array[Dictionary] = []
var layout := JudgementLayout.new()
var route: Callable
var now_ms := 0.0
var performer := Vector2.ZERO
var approach_ms := 900.0
var feedback_until_ms := -1.0
var last_result := ""
const INK := Color("293f39")
const RED := Color("ad4438")
const GOLD := Color("b18b34")
const PAPER := Color("f8f0dc")

func configure(notes: Array[Dictionary], position_at: Callable, offset: Array) -> void:
	states = notes
	route = position_at
	layout = JudgementLayout.new(offset)
	feedback_until_ms = -1
	visible = true

func set_time(ms: float, performer_position: Vector2, lead_ms: float = 900.0) -> void:
	now_ms = ms
	performer = performer_position
	approach_ms = lead_ms
	queue_redraw()

func target_position() -> Vector2:
	return layout.target(performer,JudgementLayout.direction_at(route,now_ms))

func position_for_time(event_ms: float) -> Vector2:
	return layout.note_position(event_ms,now_ms,route,performer)

func feedback(result: String) -> void:
	last_result = result
	feedback_until_ms = now_ms+180
	queue_redraw()

func _draw() -> void:
	if not route.is_valid(): return
	var rail := PackedVector2Array()
	for i in range(49): rail.append(to_local(position_for_time(now_ms-200+approach_ms*i/48.0)))
	draw_polyline(rail,Color(0.2,0.36,0.31,0.32),2,true)
	for note: Dictionary in states:
		if note["state"] in ["completed","missed"]: continue
		match str(note["type"]):
			"note": _event(float(note["time_ms"]),str(note["dir"]),RED)
			"hold": _hold(note)
			"parry":
				for shot: Dictionary in note["volley"]:
					if shot["state"] == "pending": _event(float(shot["time_ms"]),"",Color("578e9c"))
			"slash":
				for sub: Dictionary in note["sub_hits"]:
					if sub["state"] == "pending": _event(float(sub["time_ms"]),str(sub["dir"]),Color("7c8299"))
			"frenzy": _roll(note)
	var target := to_local(target_position())
	var color := GOLD if now_ms < feedback_until_ms and last_result != "miss" else RED
	draw_circle(target,30,color,false,3,true)
	draw_circle(target,23,Color(color,0.5),false,1,true)
	for axis: Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]: draw_line(target+axis*33,target+axis*40,color,2,true)

func _event(ms: float, direction: String, color: Color) -> void:
	var remaining := ms-now_ms
	if remaining < -200 or remaining > approach_ms: return
	var center := to_local(position_for_time(ms))
	draw_circle(center,18,PAPER,true,-1,true)
	draw_circle(center,18,color,false,3,true)
	if direction.is_empty():
		draw_line(center+Vector2(-8,0),center+Vector2(8,0),color,4,true)
		return
	var axis: Vector2 = {"left":Vector2.LEFT,"right":Vector2.RIGHT,"up":Vector2.UP,"down":Vector2.DOWN}.get(direction,Vector2.RIGHT)
	draw_line(center-axis*9,center+axis*9,INK,3,true)
	draw_line(center+axis*9,center+axis*2+axis.orthogonal()*6,INK,3,true)
	draw_line(center+axis*9,center+axis*2-axis.orthogonal()*6,INK,3,true)

func _hold(note: Dictionary) -> void:
	var start := float(note["time_ms"])
	var end := start+float(note["duration_ms"])
	if start > now_ms+approach_ms or end < now_ms-200: return
	var points := PackedVector2Array()
	var a := maxf(start,now_ms) if note["state"] == "active" else start
	for i in range(25): points.append(to_local(position_for_time(lerpf(a,end,i/24.0))))
	draw_polyline(points,Color(RED,0.45),9,true)
	if note["state"] == "pending": _event(start,str(note["dir"]),RED)
	if note["end_note_state"] == "pending" or note["end_note_dir"] == "": _event(end,str(note["end_note_dir"]),RED)

func _roll(note: Dictionary) -> void:
	var start := float(note["time_ms"])
	var end := float(note["frenzy_end_ms"])
	var offsets: Array = note["roll_offsets_ms"]
	if not offsets.is_empty():
		for i in offsets.size():
			if not note["roll_played"].has(i): _event(start+float(offsets[i]),"",GOLD)
	elif now_ms >= start and now_ms <= end:
		var center := to_local(target_position())
		draw_circle(center,19,Color(GOLD,0.25),true,-1,true)
		draw_circle(center,19,GOLD,false,3,true)
	else: _event(start,"",GOLD)
