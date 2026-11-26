class_name CampaignRider
extends Node2D

var marks: Array[NoteObject] = []
var starts := PackedFloat64Array()
var active: NoteObject
var opacity := 0.

func reset() -> void:
	marks.clear()
	starts.clear()
	active=null
	hide()

func set_time(ms: float,terrain: RouteTerrain) -> void:
	if marks.is_empty(): return
	var next := starts.bsearch(ms)
	var i := clampi(next-1,0,marks.size()-1)
	var end := starts[i]+float(marks[i].note_data["duration_ms"])
	if next<marks.size() and ms>=maxf(end+100.,(end+starts[next])*.5):
		i=next
	active=marks[i]
	var from := starts[i]
	var to := from+float(active.note_data["duration_ms"])
	var gap := maxf(0.,maxf(from-ms,ms-to))
	opacity = 1.-smoothstep(820.,1460.,gap)
	visible = opacity>.002
	if visible:
		# Ride the same continuous quay or bridge that carries the duel.
		var lead := 430.+120.*smoothstep(130.,840.,gap)
		var at := ms+lead
		position=Vector2(terrain.curve.sample_baked(terrain.sample_distance(at)).x,terrain.ground_at(at))
		queue_redraw()

func _draw() -> void:
	if active:
		active.fighter.paint(self,active,Vector2.ZERO,opacity)
