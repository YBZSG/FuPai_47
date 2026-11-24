class_name NoteObject
extends Node2D

const RADIUS := 42.0
const CINNABAR := Color("#a03729")
const OCHRE := Color("#a06c20")
const SILVER := Color("#66747b")
const PAPER := Color("#f1ead9")

var note_data: Dictionary = {}
var trail_local_points := PackedVector2Array()
var is_fever_active := false
var _ink := 0.0
var _approach := 0.0
var _hit := 0.0
var _grade := ""
var _seal: Sprite2D
var _seal_ink: ShaderMaterial
var _impact_dir := Vector2.RIGHT
var valley := false
var cue_clearance := 0.0
var stone_turn := 0.0
var opponent_clearance := 0.0
var route_point := Vector2.ZERO
var planted_at := Vector2.ZERO
var plant_height := 125.0

func setup(data: Dictionary, world_pos: Vector2, local_trail: PackedVector2Array = PackedVector2Array()) -> void:
	note_data = data
	route_point = world_pos
	position = world_pos
	trail_local_points = local_trail
	if str(data["type"]) in ["note","hold","slash","frenzy"]:
		_seal = Sprite2D.new()
		_seal.texture = preload("res://assets/art/ink_circle.png")
		_seal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_seal.show_behind_parent = true
		_seal.position = Vector2(0,-72)
		_seal.scale = Vector2.ONE * 110.0 / _seal.texture.get_width()
		_seal_ink = ShaderMaterial.new()
		_seal_ink.shader = preload("res://scenes/gameplay/InkCircle.gdshader")
		_seal.material = _seal_ink
		add_child(_seal)
	hide()

func cue_center() -> Vector2:
	if valley and note_data["enemy_type"] in ["hermit","archer_body"]:
		return Vector2(0,-212)
	return Vector2(cue_clearance,-72.0-141.0*stone_turn-opponent_clearance)

func trigger_hit_feedback(result: String = "perfect", dir: String = "right") -> void:
	_hit = 1.0
	_grade = result
	_impact_dir = _direction(dir)
	queue_redraw()

func _process(delta: float) -> void:
	if note_data.is_empty() or Conductor.is_paused:
		return
	_hit = maxf(0.0, _hit - delta*Conductor.speed*2.65)
	var remaining := float(note_data["time_ms"]) - Conductor.song_time_ms
	var window := 900.0 * GameManager.get_approach_multiplier()
	var resolved := str(note_data["state"]) in ["completed","missed"]
	var presenting_archer := valley and str(note_data["enemy_type"]) in ["archer_volley","archer_body"]
	visible = remaining <= window + (350.0 if presenting_archer else 0.0) and (not resolved or _hit > 0)
	if not visible:
		return
	_ink = clampf(2.0 - 2.0*remaining/window, 0, 1)
	_approach = clampf(remaining/window,0,1)
	if _seal:
		_seal.position = cue_center()
		var kind := str(note_data["type"])
		_seal.visible = not resolved and kind != "slash" and not bool(note_data["hold_body_done"])
		if _seal.visible:
			_seal.modulate.a = _ink
			_seal_ink.set_shader_parameter("pigment", OCHRE if kind == "frenzy" else CINNABAR)
			_seal_ink.set_shader_parameter("progress", 0.26 + 0.74*(1.0 - _approach))
	queue_redraw()

func _draw() -> void:
	if note_data.is_empty() or not visible:
		return
	var center := cue_center()
	var kind := str(note_data["type"])
	var state := str(note_data["state"])
	var enemy := str(note_data["enemy_type"])
	if state not in ["missed","completed"] or (_hit > 0.0 and enemy != "stone"):
		_enemy(enemy)
	if state not in ["missed","completed"]:
		match kind:
			"note": _round_note(center,str(note_data["dir"]),_approach)
			"hold": _hold(center)
			"parry":
				_paper(center,RADIUS)
				Brush.arc_stroke(self,center,RADIUS-4,-1.68,3.45,20,Color(OCHRE,_ink))
				_guide(center,_approach)
				for shot: Dictionary in note_data["volley"]:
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
				_glyph(center,"斩",41,Color(OCHRE,_ink))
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
	if _hit > 0 and not (valley and (enemy in ["stone","archer_body","hermit"] or kind in ["slash","frenzy","parry"])):
		var reach := 1.0 - _hit
		var pigment := Color("#8d4031") if _grade == "miss" else Color("#242e28")
		var at := center + _impact_dir*reach*16
		Brush.arc_stroke(self, at, 36+reach*28, -1.7, (0.38+reach*.58)*TAU, (1-reach)*12+1, Color(pigment,_hit*.82))
		var normal := _impact_dir.orthogonal()
		Brush.line(self,at-_impact_dir*44+normal*8,at+_impact_dir*(36+reach*51)-normal*15,12*_hit+1,Color(pigment,_hit),-5)
		for k in range(5):
			var dir := _impact_dir.rotated((k-2)*0.26)
			draw_circle(at+dir*(38+reach*(31+k*6)), (3.4-float(k%3))*_hit,Color(pigment,_hit*.84))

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

func _round_note(c: Vector2, dir: String, ratio: float) -> void:
	_paper(c,RADIUS)
	if c.distance_to(cue_center()) > 1.0:
		Brush.arc_stroke(self,c,RADIUS,-1.68,TAU*0.965,12,Color(CINNABAR,_ink),2.4)
	_arrow(c,dir,Color(Ink.BLACK,_ink))
	_guide(c,ratio)

func _hold(c: Vector2) -> void:
	if trail_local_points.size() > 1:
		var path := PackedVector2Array()
		for p: Vector2 in trail_local_points:
			path.append(p+c)
		var active: bool = note_data["state"] == "active"
		Brush.stroke(self,path,17 if active else 12,Color(CINNABAR,_ink*(0.79 if active else 0.46)),2.0)
		var tail := str(note_data["end_note_dir"])
		if not tail.is_empty() and note_data["end_note_state"] == "pending":
			var remaining := float(note_data["time_ms"])+float(note_data["duration_ms"])-Conductor.song_time_ms
			_round_note(path[-1],tail,clampf(remaining/900.0,0,1))
	if not note_data["hold_body_done"]:
		_round_note(c,str(note_data["dir"]),_approach)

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

func _glyph(c: Vector2, value: String, size_px: int, color: Color) -> void:
	draw_string(ThemeDB.get_project_theme().default_font,c+Vector2(-32,size_px*0.34),value,HORIZONTAL_ALIGNMENT_CENTER,64,size_px,color)

func _enemy(kind: String) -> void:
	var resolved := str(note_data["state"]) in ["completed", "missed"]
	var opacity := _ink * (_hit if resolved else 1.0)
	var ink := Color(Ink.BLACK, opacity * 0.83)
	if valley and kind == "stone": return
	var contact := Vector2.ZERO
	if not trail_local_points.is_empty():
		var progress := clampf((Conductor.song_time_ms - float(note_data["time_ms"])) / float(note_data["duration_ms"]), 0.0, 1.0)
		var sample := progress * (trail_local_points.size() - 1)
		var index := floori(sample)
		contact = trail_local_points[index].lerp(trail_local_points[mini(index + 1, trail_local_points.size() - 1)], sample - index)
	if valley and kind != "stone":
		match kind:
			"bamboo", "straw":
				var prop := 2 if kind == "straw" else (1 if resolved and _grade != "miss" else 0)
				var base := planted_at - position
				if prop == 2:
					base = contact + Vector2(50,0)
				draw_set_transform(base,0.08 * _hit if prop == 2 else 0.0)
				draw_texture_rect_region(ValleyArt.PROPS,Rect2(-plant_height*0.45,-plant_height*0.965,plant_height*0.9,plant_height),ValleyArt.strip_region(ValleyArt.PROPS,prop),Color(0.86,0.88,0.79,opacity))
				draw_set_transform(Vector2.ZERO)
			"archer_volley", "archer_body":
				var lead := float(note_data["time_ms"]) - Conductor.song_time_ms
				var pose := 0
				if resolved: pose = 4 if _grade != "miss" else 5
				elif lead <= 70: pose = 3
				elif lead <= 350: pose = 2
				elif lead <= 640: pose = 1
				var approach := 900.0 * GameManager.get_approach_multiplier()
				var body_ink := _hit if resolved else clampf((approach+350.0-lead)/140.0,0,1)
				var base := planted_at-position
				if resolved and kind == "archer_body" and _grade != "miss":
					var travel := 1.0-_hit
					var launch := clampf((travel-.12)/.88,0,1)
					var facing := -1. if _impact_dir.x < 0 else 1.
					var offset := Vector2(facing*(62+31*absf(_impact_dir.x))*launch,
						-(28+34*maxf(0,-_impact_dir.y))*4.*launch*(1.-launch))
					draw_set_transform(base+offset, facing*.54*launch)
					ValleyArt.draw_opponent(self,Vector2.ZERO,false,pose,Color(1,1,1,1.-smoothstep(.47,1.,travel)))
					draw_set_transform(Vector2.ZERO)
				else:
					ValleyArt.draw_opponent(self,base,false,pose,Color(1,1,1,body_ink))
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
