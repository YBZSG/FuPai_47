class_name ValleyDuel
extends Node2D

var terrain: RouteTerrain
var contacts := PackedFloat64Array()
var gestures := PackedFloat64Array()
var impacts: Array[Vector2] = []
var opacity := 1.
var bow_progress := 0.
var puppet := ValleyPuppet.new(&"sage")
var salute := ValleyPuppet.new(&"salute")
const INK_SCALE := .53
const PIVOT := Vector2(185,338)

func configure(route: RouteTerrain, chart_notes: Array) -> void:
	terrain = route
	for note: Dictionary in chart_notes:
		var at := float(note["time_ms"])
		if at < terrain.song_at_cue(64000.): continue
		if note["type"]=="slash":
			for sub: Dictionary in note["sub_hits"]:
				contacts.append(at+float(sub["offset_ms"]))
				gestures.append(at+float(sub["offset_ms"]))
		elif note["type"]=="parry":
			contacts.append(at)
			var duration := float(note["duration_ms"])
			for offset: float in note.get("volley_offsets_ms",[0.,duration/3.,duration*2./3.,duration]):
				gestures.append(at+offset-NoteObject.ARROW_FLIGHT_MS)
		else:
			contacts.append(at)
			gestures.append(at)
	gestures.sort()

func take_hit(ms: float, strength: float) -> void:
	impacts.append(Vector2(ms,strength))

func set_time(ms: float) -> void:
	var cue_ms := terrain.cue_at_song(ms)
	visible = cue_ms>=62600. and not contacts.is_empty()
	if not visible: return
	opacity = smoothstep(62600.,63100.,cue_ms)
	var next := contacts.bsearch(ms)
	# Open the distance during a musical rest. Both sides of a short phrase
	# influence the same stride, so crossing its midpoint cannot brake a jump.
	var leaving := smoothstep(0.,2250.,ms-contacts[next-1]) if next>0 else 1.
	var arriving := smoothstep(0.,2250.,contacts[next]-ms) if next<contacts.size() else 1.
	var at := terrain.song_at_cue(minf(cue_ms+lerpf(245.,765.,leaving*arriving),119100.))
	if ms>=contacts[-1]:
		# One closing step decelerates into the salute; the planted sole stays on the summit.
		var last_cue := terrain.cue_at_song(contacts[-1])
		var settle := clampf((cue_ms-last_cue)/730.,0.,1.)
		at = terrain.song_at_cue(last_cue+lerpf(245.,1065.,smoothstep(0.,1.,settle))+730.*settle*pow(1.-settle,2.))
	position = terrain.curve.sample_baked(terrain.sample_distance(at))
	var phase := terrain.jump_phase_at(at)
	var prep := 0.
	var cast := 0.
	var upcoming := gestures.bsearch(ms)
	if upcoming<gestures.size():
		var lead := gestures[upcoming]-ms
		prep = (1.-smoothstep(135.,550.,lead))*smoothstep(9.,120.,lead)
	var low := 0.
	var total := 0.
	# Adjacent half-beats can overlap. Blend both fan arcs before the earlier one recovers.
	for k in range(gestures.bsearch(ms-240.),mini(upcoming+1,gestures.size())):
		var age := ms-gestures[k]
		var envelope := smoothstep(-125.,0.,age)*(1.-smoothstep(35.,240.,age))
		cast += (1.-cast)*envelope
		total += envelope
		if k%2==1: low+=envelope
	var mix_low := low/total if total>0. else 0.
	var recoil := 0.
	for i in range(impacts.size()-1,-1,-1):
		var age := ms-impacts[i].x
		if age<0. or age>340.:
			impacts.remove_at(i)
		else: recoil+=impacts[i].y*smoothstep(0.,65.,age)*(1.-smoothstep(80.,310.,age))
	bow_progress = smoothstep(118160.,118720.,cue_ms)
	var step := position.x/(INK_SCALE*ValleyPuppet.SAGE_STRIDE)
	var planted := Vector4.ZERO
	if phase>=0.:
		var span := terrain._span_at(at)
		var launch := lerpf(span["a"],span["b"],.08)
		var landing := lerpf(span["a"],span["b"],.92)
		planted.x=(terrain.curve.sample_baked(terrain.sample_distance(launch)).x-position.x)/INK_SCALE
		planted.y=(terrain.curve.sample_baked(terrain.sample_distance(landing)).x-position.x)/INK_SCALE
		planted.z=(terrain.ground_at(launch)-terrain.ground_at(at))/INK_SCALE
		planted.w=(terrain.ground_at(landing)-terrain.ground_at(at))/INK_SCALE
	puppet.sage_pose(ms,step,phase,prep*(1.-bow_progress),cast*(1.-bow_progress),
		minf(recoil,1.38)*(1.-bow_progress),bow_progress,mix_low,planted)
	if bow_progress>0.:
		# Both paintings share the moving hands, head and planted shoes throughout the bow.
		var support := ValleyPuppet.FOOT_L if fposmod(step,1.)<.5 else ValleyPuppet.FOOT_R
		var offset := puppet.bones[support]*puppet.anchor[support]-salute.anchor[support]
		for i in puppet.anchor.size():
			var current := puppet.bones[i]*puppet.anchor[i]
			var goal := salute.anchor[i]+offset
			if i in [ValleyPuppet.HEAD,ValleyPuppet.RIBBON,ValleyPuppet.CHEST]:
				goal.y+=1.4*sin(ms*.004)
			var point := current.lerp(goal,bow_progress)
			puppet.joint(i,point-puppet.anchor[i],puppet.bones[i].get_rotation()*(1.-bow_progress))
			salute.joint(i,point-salute.anchor[i])
	queue_redraw()

func painted_joint(joint: int) -> Vector2:
	return (puppet.bones[joint]*puppet.anchor[joint]-PIVOT)*INK_SCALE

func match_bank_hands(grip: Vector2, tip: Vector2, back_hand: Vector2, spread: float, weight: float) -> void:
	# Keep the same hinge and wrist silhouettes across the two drawings of the cast.
	var grip_shift := (grip-painted_joint(ValleyPuppet.GRIP))*(weight/INK_SCALE)
	var rear_shift := (back_hand-painted_joint(ValleyPuppet.HAND))*(weight/INK_SCALE)
	puppet.bones[ValleyPuppet.GRIP].origin += grip_shift
	puppet.bones[ValleyPuppet.SLEEVE].origin += .60*grip_shift
	puppet.bones[ValleyPuppet.HAND].origin += rear_shift
	puppet.bones[ValleyPuppet.ELBOW].origin += .60*rear_shift
	var axis := tip-grip
	puppet.fan_turn=lerp_angle(puppet.fan_turn,Vector2.UP.angle_to(axis)-ValleyPuppet.FAN_REST_ANGLE,weight)
	puppet.fan_radius=lerpf(puppet.fan_radius,axis.length()/INK_SCALE,weight)
	puppet.fan_open=lerpf(puppet.fan_open,spread,weight)

func fan_position() -> Vector2:
	return to_global(painted_joint(ValleyPuppet.GRIP))

func _draw() -> void:
	var frame := Transform2D(0.,Vector2.ONE*INK_SCALE,0.,-PIVOT*INK_SCALE)
	# Match the two drawings on the same joints at the dip of the head.
	var drawing := puppet if bow_progress<.84 else salute
	drawing.draw(self,frame,Color(1.,1.,1.,opacity))
