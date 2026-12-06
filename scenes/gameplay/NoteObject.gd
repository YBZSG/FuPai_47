class_name NoteObject
extends Node2D

const RADIUS := 42.0
const CINNABAR := Color("#a03729")
const OCHRE := Color("#a06c20")
const SILVER := Color("#66747b")
const PAPER := Color("#f1ead9")

var custom_lane := false
var portrait: Sprite2D
var note_data: Dictionary = {}
var trail_local_points := PackedVector2Array()
var is_fever_active := false
var _ink := 0.0
var _approach := 0.0
var _hit := 0.0
var _grade := ""
var _cue_ring: Sprite2D
var _ring_ink: ShaderMaterial
var _impact_dir := Vector2.RIGHT
var valley := false
var cue_top_limit := -INF
var cue_clearance := 0.0
var stone_turn := 0.0
var opponent_clearance := 0.0
var route_point := Vector2.ZERO
var planted_at := Vector2.ZERO
var valley_bamboo_crown := Vector2.INF
const ARROW_FLIGHT_MS := 475.
var fan_source: ValleyDuel
var guard_position := Vector2.ZERO
var archer: ValleyPuppet
var fighter: ChapterFighter
var spatial_world := false
var projected_cue := Vector2.INF
var r2_cue_displacement := Vector2.ZERO
var r2_tail_displacement := Vector2.ZERO
var r2_encounter_cues := false
var projected_trail := PackedVector2Array()
var cue_scale := 1.0
var cue_opacity := 1.0
var rescue_cue_enabled := true
var trail_scales := PackedFloat32Array()
var trail_opacities := PackedFloat32Array()
var launches := PackedFloat64Array()
var arrow_origins := PackedVector2Array()
var feedback_ms := -INF
var valley_straw_root := Vector2.INF
var straw_push_ms := -INF
var straw_release_ms := INF


func setup(data: Dictionary, world_pos: Vector2, local_trail: PackedVector2Array = PackedVector2Array()) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	note_data = data
	if not str(data.get("portrait_path", "")).is_empty():
		portrait = Sprite2D.new()
		portrait.texture = load(data["portrait_path"])
		portrait.scale = Vector2.ONE * 200. / portrait.texture.get_height()
		portrait.position.y = -100.
		add_child(portrait)
	route_point = world_pos
	position = world_pos
	trail_local_points = local_trail
	_cue_ring = Sprite2D.new()
	_cue_ring.texture = preload("res://assets/art/ink_circle.png")
	_cue_ring.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cue_ring.show_behind_parent = true
	_cue_ring.visibility_layer = visibility_layer
	_ring_ink = ShaderMaterial.new()
	_ring_ink.shader = preload("res://scenes/gameplay/InkCircle.gdshader")
	_cue_ring.material = _ring_ink
	_cue_ring.hide()
	add_child(_cue_ring)
	hide()

func cue_center() -> Vector2:
	return authored_cue_center()+r2_cue_displacement


func authored_cue_center() -> Vector2:
	if projected_cue.is_finite(): return projected_cue
	if fighter:
		return Vector2(49,maxf(-239. if fighter.horse else -201.,cue_top_limit))
	if valley and note_data["enemy_type"] == "bamboo":
		if valley_bamboo_crown.is_finite():
			var crown := to_local(valley_bamboo_crown)
			var min_y := minf(cue_top_limit,crown.y-44.)
			return Vector2(crown.x,maxf(crown.y-56.,min_y))
		var y := maxf(-253. if note_data["dir"]=="down" else -306.,cue_top_limit)
		return Vector2(125.+64.*smoothstep(-256.,-170.,y),y)
	if valley and note_data["enemy_type"]=="straw":
		if valley_straw_root.is_finite():
			return to_local(valley_straw_root)+Vector2(0.,-178.)
		return Vector2(68,maxf(-212.,cue_top_limit))
	if valley and note_data["enemy_type"] == "archer_body" and archer and archer.bones.size()>ValleyPuppet.HEAD:
		var head := archer.bones[ValleyPuppet.HEAD]*archer.anchor[ValleyPuppet.HEAD]
		return _archer_frame(Conductor.song_time_ms, false)*head+Vector2(-24.,-74.)
	if valley and note_data["enemy_type"] in ["hermit","archer_body"]:
		return Vector2(0,-212)
	return Vector2(cue_clearance,-72.0-141.0*stone_turn-opponent_clearance)

# Match the drawn symbol: one guard or slash marker represents its next unresolved beat.
func r2_body_cue_ms() -> float:
	if str(note_data["state"]) in ["completed", "missed"]: return INF
	match str(note_data["type"]):
		"hold":
			if note_data["state"] != "pending": return INF
		"parry", "slash":
			var steps: Array = note_data["volley"] if note_data["type"] == "parry" else note_data["sub_hits"]
			for step: Dictionary in steps:
				if step["state"] == "pending": return float(step["time_ms"])
			return INF
	return float(note_data["time_ms"])


func r2_tail_cue_ms() -> float:
	if note_data["type"] != "hold" or note_data["state"] in ["completed", "missed"]: return INF
	if note_data["end_note_state"] != "pending" or str(note_data["end_note_dir"]).is_empty(): return INF
	var trail := projected_trail if spatial_world else trail_local_points
	if trail.size() < 2: return INF
	return float(note_data["time_ms"])+float(note_data["duration_ms"])


func r2_tail_center() -> Vector2:
	var trail := projected_trail if spatial_world else trail_local_points
	return authored_cue_center()+trail[-1]


func _r2_hold_tail_on_screen() -> bool:
	return r2_tail_cue_ms()-Conductor.song_time_ms <= 900. * GameManager.get_approach_multiplier()


func is_light_impact() -> bool:
	if _grade=="good": return true
	match note_data["type"]:
		"slash": return note_data["sub_hits"][-1]["state"]!="hit"
		"frenzy": return note_data["frenzy_taps"]!=note_data["fever_max_taps"]
	return false

func trigger_hit_feedback(result: String = "perfect", dir: String = "right") -> void:
	feedback_ms = Conductor.song_time_ms
	_hit = 1.0
	_grade = result
	_impact_dir = _direction(dir)
	queue_redraw()

func prepare_archer(shots: Array, route: RouteTerrain) -> void:
	archer = ValleyPuppet.new(&"archer")
	var at := float(note_data["time_ms"])+(1400. if note_data["enemy_type"]=="archer_volley" else 0.)
	var encounter := int(note_data["id"])
	planted_at = route.archer_perch(at,0.,encounter)
	var left := route.archer_perch(at,(archer.anchor[ValleyPuppet.FOOT_L].x-181.)*.47,encounter).y
	var right := route.archer_perch(at,(archer.anchor[ValleyPuppet.FOOT_R].x-181.)*.47,encounter).y
	planted_at.y = (left+right)*.5
	archer.sole_heights = (Vector2(left,right)-Vector2.ONE*planted_at.y)/.47
	for shot: Dictionary in shots:
		var launch := float(shot["time_ms"])-ARROW_FLIGHT_MS
		launches.append(launch)
		archer.archer_pose(launch,1.,0.,0.,0.,1.)
		arrow_origins.append(planted_at+(archer.arrow_tip-Vector2(181,337))*.47)


func _archer_visible_from() -> float:
	return launches[0]-640. if not launches.is_empty() else float(note_data["time_ms"])-1250.


func _process(delta: float) -> void:
	if note_data.is_empty() or Conductor.is_paused:
		return
	_hit = maxf(0.0, _hit - delta*Conductor.speed*2.65)
	var remaining := float(note_data["time_ms"]) - Conductor.song_time_ms
	var window := 900.0 * GameManager.get_approach_multiplier()
	var resolved := str(note_data["state"]) in ["completed","missed"]
	var pursuit := not str(note_data.get("chase_source", "")).is_empty() and remaining <= float(note_data["chase_lead_ms"])
	visible = rescue_cue_enabled and (remaining<=window or pursuit or (archer!=null and Conductor.song_time_ms>=_archer_visible_from())) and (not resolved or _hit>0)
	if valley and note_data["enemy_type"]=="straw":
		if note_data["state"]=="active" and not is_finite(straw_push_ms): straw_push_ms=Conductor.song_time_ms
		if resolved and not is_finite(straw_release_ms): straw_release_ms=feedback_ms
	if not visible:
		return
	if fighter:
		cue_top_limit = get_viewport().get_camera_2d().get_screen_center_position().y-get_viewport_rect().size.y*.35-position.y
	if archer: update_archer_pose(Conductor.song_time_ms,resolved)
	_ink = clampf(2.0 - 2.0*remaining/window, 0, 1)
	_approach = clampf(remaining/window,0,1)
	if fan_source and fan_source.visible:
		for i in note_data["volley"].size():
			var lead := float(note_data["volley"][i]["time_ms"])-Conductor.song_time_ms
			if lead<=ARROW_FLIGHT_MS and lead>=0. and not arrow_origins[i].is_finite():
				arrow_origins[i] = fan_source.fan_position()
	if _cue_ring:
		var kind := str(note_data["type"])
		_cue_ring.visible = not custom_lane and not resolved and kind not in ["slash","parry"] and not bool(note_data["hold_body_done"]) and (not r2_encounter_cues or is_finite(r2_body_cue_ms()))
		if _cue_ring.visible:
			_cue_ring.position = cue_center()
			_cue_ring.scale = Vector2.ONE * (110.0 / _cue_ring.texture.get_width()) * cue_scale
			_cue_ring.modulate.a = _ink * cue_opacity * (_direction_opacity(remaining) if kind in ["note","hold"] else 1.)
			var rescue_role := str(note_data.get("rescue_role", ""))
			var ring_col := Color("#e09e2d") if rescue_role != "" or note_data["enemy_type"] == "chase_mark" else (OCHRE if kind == "frenzy" else CINNABAR)
			_ring_ink.set_shader_parameter("pigment", ring_col)
			_ring_ink.set_shader_parameter("progress", 0.26 + 0.74*(1.0 - _approach))
	queue_redraw()

func _draw() -> void:
	if note_data.is_empty() or not visible:
		return
	var center := cue_center()
	if r2_cue_displacement.length_squared()>25. and note_data["state"] not in ["completed","missed"]:
		var anchor := authored_cue_center()
		var ray := anchor-center
		if ray.length()>48.:
			draw_line(center+ray.normalized()*46.,anchor,Color(.55,.41,.23,_ink*.67),2.3,true)
	var kind := str(note_data["type"])
	var state := str(note_data["state"])
	var enemy := str(note_data["enemy_type"])
	if enemy != "chase_mark" and portrait == null and (state not in ["missed","completed"] or (_hit > 0.0 and enemy != "stone")):
		_enemy(enemy)
	if fighter and kind=="parry":
		for at: Vector2 in fighter.pebbles:
			var tip := to_local(at)
			Brush.line(self,tip+Vector2(9.,4.),tip,8.,Color(Ink.BLACK,_ink),-.8)
	if custom_lane: return
	if state not in ["missed","completed"]:
		var original_ink := _ink
		if kind not in ["note","hold"]:
			draw_set_transform(center*(1.-cue_scale),0.,Vector2.ONE*cue_scale)
			_ink *= cue_opacity
		match kind:
			"note":
				if note_data.get("chase_action", "") == "choice":
					_round_note(center-Vector2(85.,0.),"left",_approach,cue_scale,cue_opacity)
					_round_note(center+Vector2(85.,0.),"right",_approach,cue_scale,cue_opacity)
				else:
					_round_note(center,str(note_data["dir"]),_approach,cue_scale,cue_opacity*_direction_opacity(float(note_data["time_ms"])-Conductor.song_time_ms))
			"hold": _hold(center)
			"parry":
				_paper(center,RADIUS)
				Brush.arc_stroke(self,center,RADIUS-4,-1.68,3.45,20,Color(OCHRE,_ink))
				var guard_approach := _approach
				if r2_encounter_cues:
					guard_approach = clampf((r2_body_cue_ms()-Conductor.song_time_ms)/900.,0.,1.)
				_guide(center,guard_approach)
				for i in note_data["volley"].size():
					var shot: Dictionary = note_data["volley"][i]
					if fighter or spatial_world: continue
					if valley and enemy in ["archer_volley","leaf_fan"]:
						var u := 1.-(float(shot["time_ms"])-Conductor.song_time_ms)/ARROW_FLIGHT_MS
						if shot["state"]=="pending" and u>=0. and u<=1. and arrow_origins[i].is_finite():
							var start := to_local(arrow_origins[i])
							var end := to_local(guard_position) if enemy=="leaf_fan" else center
							var tip := start.lerp(end,u)-Vector2(0,24.*sin(PI*u))
							var axis := (end-start-Vector2(0,24.*PI*cos(PI*u))).normalized()
							if enemy=="leaf_fan":
								var width := 3.+2.*cos(PI*u)
								draw_colored_polygon(PackedVector2Array([tip,tip-axis*12.+axis.orthogonal()*width,
									tip-axis*31.,tip-axis*14.-axis.orthogonal()*width]),Color("#435747"))
								continue
							Brush.line(self,tip-axis*36.,tip,5.,Ink.BLACK,-1.)
							draw_colored_polygon(PackedVector2Array([tip+axis*4.,tip-axis*8.+axis.orthogonal()*4.,tip-axis*8.-axis.orthogonal()*4.]),Ink.BLACK)
						continue
					var lead := (float(shot["time_ms"]) - Conductor.song_time_ms)/900.0
					if shot["state"] == "pending" and lead >= 0 and lead <= 1:
						var tip := center+Vector2(lead*355,4*sin(lead*PI))
						if enemy == "leaf_fan":
							Brush.line(self,tip,tip+Vector2(37,-12),13,Color("#435747",_ink),5)
						else:
							Brush.line(self,tip,tip+Vector2(34,-7),8,Color(Ink.BLACK,_ink),-2)
			"slash": _slash(center)
			"frenzy":
				_paper(center,RADIUS)
				var n := int(note_data["frenzy_taps"])
				draw_texture_rect(Ink.ZHAN, Rect2(center-Vector2(34,34),Vector2(68,68)), false, Color("#764619",_ink))
				for k in range(int(note_data["fever_max_taps"])):
					var a := -PI/2 + TAU*k/int(note_data["fever_max_taps"])
					var dot := center+Vector2.from_angle(a)*(RADIUS+10)
					var offsets: Array = note_data["roll_offsets_ms"]
					if offsets.is_empty():
						draw_circle(dot,2.8,OCHRE if k<n else Color("#a49372"))
					else:
						var until := float(note_data["time_ms"])+float(offsets[k])-Conductor.song_time_ms
						var glow := 1.0-clampf(absf(until)/165.0,0,1)
						draw_circle(dot,3.0+glow*4.0,OCHRE if note_data["roll_played"].has(k) or glow>.25 else Color("#a49372"),true,-1,true)
						if until>0 and until<240:
							draw_arc(dot,6+until*.035,0,TAU,16,Color(OCHRE,.75),2,true)
		_ink = original_ink
		draw_set_transform(Vector2.ZERO)
	if _hit > 0 and not (valley and (enemy in ["bamboo","stone","archer_body","hermit"] or kind in ["slash","frenzy","parry"])):
		draw_set_transform(center*(1.-cue_scale),0.,Vector2.ONE*cue_scale)
		var reach := 1.0 - _hit
		var pigment := Color("#8d4031") if _grade == "miss" else Color("#242e28")
		var at := center + _impact_dir*reach*16
		Brush.arc_stroke(self, at, 36+reach*28, -1.7, (0.38+reach*.58)*TAU, (1-reach)*12+1, Color(pigment,_hit*.82))
		var normal := _impact_dir.orthogonal()
		Brush.line(self,at-_impact_dir*44+normal*8,at+_impact_dir*(36+reach*51)-normal*15,12*_hit+1,Color(pigment,_hit),-5)
		for k in range(5):
			var dir := _impact_dir.rotated((k-2)*0.26)
			draw_circle(at+dir*(38+reach*(31+k*6)), (3.4-float(k%3))*_hit,Color(pigment,_hit*.84))
		draw_set_transform(Vector2.ZERO)

func _direction(dir: String) -> Vector2:
	match dir:
		"up": return Vector2.UP
		"down": return Vector2.DOWN
		"left": return Vector2.LEFT
	return Vector2.RIGHT

func _paper(c: Vector2, radius: float) -> void:
	draw_circle(c,radius*0.83,Color(PAPER,0.97*_ink),true,-1,true)
	if is_fever_active:
		Brush.arc_stroke(self,c,radius+4,-1.1,TAU*0.94,9,Color(1,0.98,0.91,_ink))

func _guide(c: Vector2, ratio: float) -> void:
	# 外笔从开口写到几乎合圆。落笔的位置、箭头与判定时刻使用同一音频时钟。
	var r := RADIUS+6+ratio*37
	Brush.arc_stroke(self,c,r,-2.45,(0.25+0.72*(1-ratio))*TAU,4.0,Color(Ink.BLACK,_ink*(0.33+0.38*(1-ratio))))

func _arrow(c: Vector2, dir: String, color: Color) -> void:
	var d := _direction(dir)
	var tip := c+d*23
	Brush.line(self,c-d*22,tip,8,color,0.6)
	Brush.line(self,tip-d*16+d.orthogonal()*13,tip,7,color,0.8)
	Brush.line(self,tip,tip-d*15-d.orthogonal()*13,7,color,-0.5)

func _direction_opacity(remaining: float) -> float:
	if note_data["enemy_type"] == "chase_mark": return 1.
	return smoothstep(180.,310.,remaining) if GameManager.has_endless_mod("fade_arrows") else 1.


func _round_note(c: Vector2, dir: String, ratio: float, size: float = 1., opacity: float = 1.) -> void:
	# Keep brush vertices around zero; a distant projection can have a large centre.
	draw_set_transform(c,0.,Vector2.ONE*size)
	var original_ink := _ink
	_ink *= opacity
	_paper(Vector2.ZERO,RADIUS)
	if c.distance_to(cue_center()) > 1.0:
		Brush.arc_stroke(self,Vector2.ZERO,RADIUS,-1.68,TAU*0.965,12,Color(CINNABAR,_ink),2.4)
	_arrow(Vector2.ZERO,dir,Color(Ink.BLACK,_ink))
	_guide(Vector2.ZERO,ratio)
	_ink = original_ink
	draw_set_transform(Vector2.ZERO)

func _hold(c: Vector2) -> void:
	if trail_local_points.size() > 1:
		var path := PackedVector2Array()
		var trail := projected_trail if spatial_world else trail_local_points
		var tail_offset := r2_tail_displacement if r2_encounter_cues and _r2_hold_tail_on_screen() else r2_cue_displacement
		for i in trail.size():
			var displacement := r2_cue_displacement.lerp(tail_offset,float(i)/maxi(1,trail.size()-1))
			path.append(trail[i]+c-r2_cue_displacement+displacement)
		var active: bool = note_data["state"] == "active"
		var trail_ink := Color("#a6a18c") if spatial_world else Ink.BLACK
		if spatial_world:
			Brush.depth_stroke(self,path,6.5 if active else 4.5,Color(trail_ink,_ink*.30),trail_scales,trail_opacities)
			if active: Brush.depth_stroke(self,path,3.5,Color(CINNABAR,_ink*.36),trail_scales,trail_opacities)
		else:
			Brush.stroke(self,path,10 if active else 7,Color(trail_ink,_ink*.32),2.0)
			if active: Brush.stroke(self,path,6,Color(CINNABAR,_ink*.42),2.0)
		var tail := str(note_data["end_note_dir"])
		if not tail.is_empty() and note_data["end_note_state"] == "pending" and (not r2_encounter_cues or _r2_hold_tail_on_screen()):
			var remaining := float(note_data["time_ms"])+float(note_data["duration_ms"])-Conductor.song_time_ms
			_round_note(path[-1],tail,clampf(remaining/900.0,0,1),trail_scales[-1] if spatial_world else 1.,(trail_opacities[-1] if spatial_world else 1.)*_direction_opacity(remaining))
	if not note_data["hold_body_done"] and (not r2_encounter_cues or is_finite(r2_body_cue_ms())):
		_round_note(c,str(note_data["dir"]),_approach,cue_scale,cue_opacity*_direction_opacity(float(note_data["time_ms"])-Conductor.song_time_ms))

func _slash(c: Vector2) -> void:
	var left := 0
	var next: Dictionary = {}
	for sub: Dictionary in note_data["sub_hits"]:
		if sub["state"] == "pending":
			if next.is_empty():
				next = sub
			left += 1
	if next.is_empty():
		return
	_ink *= _direction_opacity(float(next["time_ms"])-Conductor.song_time_ms)
	var d := _direction(str(next["dir"]))
	var a := c+d*(RADIUS+5)
	var b := c+d.rotated(TAU/3)*(RADIUS+5)
	var e := c+d.rotated(-TAU/3)*(RADIUS+5)
	draw_colored_polygon(PackedVector2Array([a,b,e]),Color(PAPER,_ink*.92))
	for pair: Array in [[a,b],[b,e],[e,a]]:
		Brush.line(self,pair[0],pair[1],10,Color(SILVER,_ink),1.6)
	_arrow(c,str(next["dir"]),Color(Ink.BLACK,_ink))
	_guide(c,clampf((float(next["time_ms"])-Conductor.song_time_ms)/900.0,0,1))
	for k in range(left):
		draw_circle(c+Vector2((k-(left-1)*0.5)*13,52),3,Color(SILVER,_ink))

func _enemy(kind: String) -> void:
	var resolved := str(note_data["state"]) in ["completed", "missed"]
	var opacity := _ink * (_hit if resolved else 1.0)
	if not str(note_data.get("chase_source", "")).is_empty():
		var remaining := float(note_data["time_ms"]) - Conductor.song_time_ms
		var body := 1. - smoothstep(float(note_data["chase_lead_ms"])-380., float(note_data["chase_lead_ms"]), remaining)
		opacity = body * (_hit if resolved else 1.)
	if fighter:
		if not fighter.horse: fighter.paint(self,self,opacity)
		return
	if spatial_world: return
	var ink := Color(Ink.BLACK, opacity * 0.83)
	if valley and kind == "stone": return
	var contact := Vector2.ZERO
	if not trail_local_points.is_empty():
		var motion_ms := Conductor.song_time_ms
		if valley and kind=="straw": motion_ms=minf(motion_ms,straw_release_ms) if is_finite(straw_push_ms) else float(note_data["time_ms"])
		var progress := clampf((motion_ms - float(note_data["time_ms"])) / float(note_data["duration_ms"]), 0.0, 1.0)
		var sample := progress * (trail_local_points.size() - 1)
		var index := floori(sample)
		contact = trail_local_points[index].lerp(trail_local_points[mini(index + 1, trail_local_points.size() - 1)], sample - index)
	if valley and kind != "stone":
		match kind:
			"straw":
				var now := Conductor.song_time_ms
				var engaged := is_finite(straw_push_ms)
				var push := smoothstep(0.,140.,now-straw_push_ms) if engaged else 0.
				var stem := ValleyArt.strip_region(ValleyArt.PROPS,2)
				var lean := (.14+.058*sin((now-straw_push_ms)*.012))*push if engaged else .012*sin(now*.005)
				if is_finite(straw_release_ms):
					var age := (now-straw_release_ms)/1000.
					var last_lean := (.14+.058*sin((straw_release_ms-straw_push_ms)*.012))*push if engaged else 0.
					lean = last_lean*cos(age*20.)*exp(-age*7.)
					if _grade!="miss": lean+=.29*sin(age*18.)*exp(-age*6.)
				var braced := to_local(valley_straw_root) if valley_straw_root.is_finite() else contact+Vector2(50.,0.)
				draw_set_transform(braced,lean)
				draw_texture_rect_region(ValleyArt.PROPS,Rect2(-56.25,-120.625,112.5,125),stem,Color(0.86,0.88,0.79,opacity))
				draw_set_transform(Vector2.ZERO)
			"archer_volley", "archer_body":
				if archer: _draw_archer(resolved)
		return
	match kind:
		"stone":
			draw_set_transform(Vector2(0,3),0,Vector2(1,0.27))
			draw_circle(Vector2.ZERO, 43, Color("#799caa",_ink))
			draw_circle(Vector2(0,-7), 30, Color("#596963",_ink))
			draw_set_transform(Vector2.ZERO)
		"bamboo":
			for i in range(3):
				var base := Vector2(i*14-16,0)
				Brush.line(self,base,base+Vector2(11,-78-i*6),6,Color("#3f5843",_ink),1)
				Brush.line(self,base+Vector2(5,-48),base+Vector2(25,-62),5,Color("#526b51",_ink))
		"straw":
			draw_set_transform(contact, _hit * 0.12)
			Brush.line(self,Vector2(0,1),Vector2(0,-76),10,ink)
			Brush.line(self,Vector2(-36,-55),Vector2(36,-55),10,ink)
			draw_circle(Vector2(0,-79),12,Color("#967b50", opacity))
			draw_set_transform(Vector2.ZERO)
		_:
			var pose := Player.Pose.GUARD
			if resolved:
				pose = Player.Pose.RECOIL if _grade != "miss" else Player.Pose.RUN_B
			elif str(note_data["state"]) == "active" and not trail_local_points.is_empty():
				pose = Player.Pose.PUSH_LEFT if floori(Conductor.song_time_ms / 250.0) % 2 == 0 else Player.Pose.PUSH_RIGHT
			elif kind in ["archer_body", "archer_volley"]:
				pose = Player.Pose.SHEATHE if _approach > 0.50 else Player.Pose.PUSH_START
			elif _hit > 0.25:
				pose = Player.Pose.RECOIL
			elif _approach < 0.17:
				pose = Player.Pose.LOW_CUT
			elif _approach < 0.64:
				pose = Player.Pose.RISING_CUT
			draw_set_transform(contact + Vector2(16, 0), 0, Vector2(-0.76, 0.76))
			Player.draw_pose(self, pose, Color(0.62,0.66,0.58,opacity))
			if kind in ["archer_body","archer_volley"]:
				Brush.arc_stroke(self, Vector2(36,-64), 31, -1.18, 2.36, 5, ink)
				draw_line(Vector2(48,-92),Vector2(48,-36),ink,1.5,true)
			elif kind == "pole":
				Brush.line(self,Vector2(-28,-54),Vector2(85,-66),7,ink)
			draw_set_transform(Vector2.ZERO)

func update_archer_pose(ms: float, resolved: bool) -> void:
	var next := launches.bsearch(ms)
	var last := launches[next-1] if next>0 else -INF
	var age := ms-last
	var pull := 1.-smoothstep(0.,75.,age)
	if next<launches.size():
		var begin := last+62. if next>0 else launches[next]-515.
		pull += smoothstep(begin,launches[next]-17.,ms)
	var snap := smoothstep(0.,32.,age)*(1.-smoothstep(39.,160.,age))
	var lead := float(note_data["time_ms"])-ms
	var duck := (1.-smoothstep(55.,415.,lead)) if lead>0. else 1.-smoothstep(30.,235.,-lead)
	if note_data["enemy_type"]=="archer_volley": duck=0.
	var hit_age := ms-feedback_ms
	var struck: bool = resolved and _grade!="miss" and note_data["enemy_type"]=="archer_body"
	var hurt := smoothstep(0.,92.,hit_age)*(1.-smoothstep(145.,360.,hit_age)) if struck else 0.
	var side := -1. if _impact_dir.x<0. else 1.
	archer.archer_pose(ms,minf(pull,1.),snap,duck,hurt,side,smoothstep(35.,320.,hit_age) if struck else 0.)
	archer.arrow_ready = next<launches.size() and pull>=.25 and age>=75.

func _archer_frame(ms: float, resolved: bool) -> Transform2D:
	var hit_age := ms-feedback_ms
	var struck: bool = resolved and _grade!="miss" and note_data["enemy_type"]=="archer_body"
	var side := -1. if _impact_dir.x<0. else 1.
	var lift := smoothstep(35.,320.,hit_age) if struck else 0.
	var base := planted_at-position+Vector2(side*83.*lift,-36.*sin(PI*lift))
	var frame := Transform2D(side*.33*lift,Vector2.ONE*.47,0.,base)
	frame.origin-=frame.basis_xform(Vector2(181,337))
	return frame


func _draw_archer(resolved: bool) -> void:
	var ms := Conductor.song_time_ms
	var hit_age := ms-feedback_ms
	var frame := _archer_frame(ms,resolved)
	var alpha := smoothstep(0.,165.,ms-_archer_visible_from())*(1.-smoothstep(155.,373.,hit_age) if resolved else 1.)
	archer.draw(self,frame,Color(1.,1.,1.,alpha))
