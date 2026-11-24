class_name ValleyDuel
extends Node2D

var terrain: RouteTerrain
var contacts := PackedFloat32Array()
var pose := 0
var recoil_strength := 1.0
var recoil_until := -1.0
var opacity := 1.0
var leap_pose := -1
const LEAP := preload("res://assets/art/valley_sage_leap.png")

func configure(route: RouteTerrain, chart_notes: Array) -> void:
	terrain = route
	for note: Dictionary in chart_notes:
		var at := float(note["time_ms"])
		if at < 64000: continue
		if str(note["type"]) == "slash":
			for sub: Dictionary in note["sub_hits"]:
				contacts.append(at + float(sub["offset_ms"]))
		else:
			contacts.append(at)

func set_time(ms: float) -> void:
	visible = ms >= 62600
	if not visible: return
	opacity = clampf((ms-62600)/500,0,1)
	# 隐士沿同一条山路先行，最后在峰顶停步，躬身收扇。
	var next := contacts.bsearch(ms)
	var gap := INF
	if next < contacts.size(): gap = contacts[next]-ms
	if next > 0: gap = minf(gap,ms-contacts[next-1])
	var lead_ms := lerpf(245,765,smoothstep(70,900,gap))
	var at := minf(ms + lead_ms,119100)
	var span := terrain._span_at(at)
	leap_pose = -1
	if float(span["lift"]) > 0:
		var phase := terrain._ratio(span,at)
		var flight := clampf((phase-.08)/.84,0,1)
		if phase >= .08 and phase < .92:
			leap_pose = 0 if flight < 0.14 else (1 if flight < 0.76 else 2)
	position = terrain.curve.sample_baked(terrain.sample_distance(at))
	if ms >= 118020:
		pose = 5
	elif ms < recoil_until:
		pose = 4
	else:
		var i := contacts.bsearch(ms-180)
		var lead := contacts[i] - ms if i < contacts.size() else 2000.0
		if lead <= 45: pose = 3
		elif lead <= 310: pose = 2
		elif lead <= 590: pose = 1
		else: pose = 0
	queue_redraw()

func _draw() -> void:
	var remaining := recoil_until-Conductor.song_time_ms
	if remaining > 0 and remaining <= 190 and pose == 4:
		var t := 1.-remaining/190.
		var recoil := smoothstep(.13,.48,t)*(1.-smoothstep(.49,1.,t))*recoil_strength
		draw_set_transform(Vector2(24,-5)*recoil,.12*recoil)
	if leap_pose >= 0:
		var src := ValleyArt.strip_region(LEAP,leap_pose)
		var extent := Vector2(228,228)
		var pivot: float = [0.865,0.81,0.886][leap_pose]
		draw_texture_rect_region(LEAP,Rect2(-extent*Vector2(0.5,pivot),extent),src,Color(1,1,1,opacity))
		return
	ValleyArt.draw_opponent(self,Vector2.ZERO,true,pose,Color(1,1,1,opacity))
