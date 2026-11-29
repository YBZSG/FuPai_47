class_name Player
extends Node2D

## 身法跟随地形乐句；招式的接触姿势由判定事件直接触发。

signal defeat_anim_finished()

enum ActionState {
	RUN,
	SLASH,
	HOLD_PUSH,
	PARRY,
	FRENZY,
	HURT,
	DEFEAT,
	RECOVER,
}

enum Pose {
	RUN_A, RUN_B, RUN_C, RUN_D, FORWARD_CUT, PUSH_START, GUARD, KNEEL,
	COIL, SPRING, TUCK, REACH, RISING_CUT, LOW_CUT, BACK_CUT, SHEATHE,
	PUSH_LEFT, PUSH_RIGHT, DEFLECT, RECOIL,
	BRANCH_COIL, AIR_RISE, AIR_TUCK, AIR_REACH, AIR_FORWARD, AIR_UP, AIR_DOWN, AIR_BACK,
	AIR_GUARD, AIR_PUSH, AIR_RECOIL, LAND,
}

const DAO_KEYS := preload("res://assets/art/traveler_dao_keys.png")
const KEY_CELL := Vector2(384,320)
const KEY_PIVOT := Vector2(160,298)

const AIR := preload("res://assets/art/traveler_air.png")
const AIR_CUTS := {"right": Pose.AIR_FORWARD,"up": Pose.AIR_UP,"down": Pose.AIR_DOWN,"left": Pose.AIR_BACK}
# 手绘各格的握刀与脚尖稍有越界。以腰部横坐标及脚底基线逐格取景。
const AIR_FRAMES := [Rect2(60,88,250,242),Rect2(381,61,314,260),Rect2(779,63,268,190),Rect2(1099,66,311,281),
	Rect2(10,413,403,229),Rect2(441,355,255,310),Rect2(792,377,225,329),Rect2(1087,415,332,239),
	Rect2(71,752,234,281),Rect2(405,757,282,265),Rect2(741,744,321,274),Rect2(1089,803,341,238)]
const AIR_PIVOTS := [Vector2(128,228),Vector2(185,250),Vector2(133,216),Vector2(149,266),
	Vector2(196,235),Vector2(124,294),Vector2(109,254),Vector2(169,249),
	Vector2(127,272),Vector2(143,272),Vector2(157,249),Vector2(127,225)]
const ACTIONS := preload("res://assets/art/traveler_ink_actions.png")
const CUT_POSES := {"right": Pose.FORWARD_CUT, "up": Pose.RISING_CUT, "down": Pose.LOW_CUT, "left": Pose.BACK_CUT}
const FRENZY_SEQUENCE := ["up", "left", "right", "down"]
# 各格内的纵向支点。腾空收腿共用伸腿时的虚拟脚底，以保持重心连续。
const ACTION_BASELINES := [336, 332, 318, 332, 319, 315, 319, 315, 321, 321, 322, 321]

var state: ActionState = ActionState.RUN
var is_fever: bool = false
var jump_phase: float = -1.0
var saluting := false
var stage_fx := false

var _state_timer: float = 0.0
var _slash_dir: String = "right"
var _slash_alpha: float = 0.0
var _guard_held := false
var _ready_dir := ""
var _ready_ms := INF
var _cut_pose := Vector4.ZERO
var _cut_weight := 0.
var _cut_turn := 1.
var _free_swing := false
var _parry_flash: float = 0.0
var _hurt_flash: float = 0.0
var _defeat_progress: float = 0.0
var _defeat_emitted: bool = false
var stride_phase := 0.0
var run_drive := .72
var run_feet := PackedVector2Array([InkRun.sole(0.),InkRun.sole(.5)])
var jump_feet := PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
var ground_angle := 0.0
var _frenzy_step: int = 0
var footwork_weight := 0.
var footwork_phase := 0.
var _footwork_timer := 0.
var guard_weight := 0.
var push_weight := 0.


func set_running_motion(ms: float, beat_ms: float, rate: float, route: RouteTerrain) -> void:
	# Slow phrases step on eighth notes. The run uses three contacts in two beats.
	# Both subdivisions are sampled from song time so pause and seek keep the feet.
	var tempo := 60000.*rate/beat_ms
	var cycle_ms := beat_ms if tempo<75. else beat_ms*4./3.
	stride_phase = ms*4./cycle_ms
	var dist := route.sample_distance(ms)
	footwork_phase=fposmod(dist/InkRun.ADVANCE_CYCLE,1.)
	var start := maxf(0.,ms-100.)
	var route_speed := (route.sample_distance(ms+100.)-route.sample_distance(start))*1000./(ms+100.-start)
	run_drive = .75*smoothstep(140.,455.,route_speed*rate)+.25*smoothstep(55.,155.,tempo)
	for i in 2:
		var phase := fposmod(stride_phase*.25+.5*i,1.)
		var outline := InkRun.sole(phase,run_drive)
		# In stance the time of the planted sole stays constant as the body passes.
		var mark_ms := ms+outline.x*cycle_ms/InkRun.CYCLE
		run_feet[i] = Vector2(route.sample_distance(mark_ms)-dist,outline.y).lerp(
			InkRun.advance_sole(fposmod(footwork_phase+.5*i,1.)),footwork_weight)

	jump_phase=route.jump_phase_at(ms)
	if jump_phase>=0.:
		var keys := InkRun.leap_key(jump_phase,InkRun.LEAP_FEET)
		var span := route._span_at(ms)
		var now_x := route.curve.sample_baked(dist).x
		for i in 2:
			var foot := Vector2(keys.x,keys.y) if i==0 else Vector2(keys.z,keys.w)
			foot.y=minf(0.,foot.y)
			var lock := smoothstep(.85,.92,jump_phase)*(1.-smoothstep(.966,1.,jump_phase)) if i==0 else smoothstep(0.,.045,jump_phase)*(1.-smoothstep(.08,.14,jump_phase))
			if lock>0.:
				var plant_ms := lerpf(span["a"],span["b"],.92 if i==0 else .08)
				var mark := route.curve.sample_baked(route.sample_distance(plant_ms)).x
				foot.x=lerpf(foot.x,mark-now_x+(25. if i==0 else -19.),lock)
				foot.y+=lock*(route.ground_at(plant_ms)-route.ground_at(ms))
			jump_feet[i]=run_feet[i].lerp(foot,InkRun.leap_weight(jump_phase))

func reset() -> void:
	state = ActionState.RUN
	is_fever = false
	jump_phase = -1.0
	saluting = false
	_guard_held = false
	_ready_dir = ""
	_cut_weight = 0.
	footwork_weight = 0.
	guard_weight = 0.
	push_weight = 0.
	_footwork_timer = 0.
	_free_swing = false
	_frenzy_step = 0
	_state_timer = 0.0
	_slash_alpha = 0.0
	_parry_flash = 0.0
	_hurt_flash = 0.0
	_defeat_progress = 0.0
	_defeat_emitted = false
	queue_redraw()


func prepare_cut(dir: String, lead_ms: float) -> void:
	_ready_dir = dir
	_ready_ms = lead_ms


func set_guard(held: bool) -> void:
	_guard_held = held
	if held and state == ActionState.RUN:
		state = ActionState.PARRY
	elif not held and state == ActionState.PARRY and (_parry_flash<=.01 or _state_timer<=0.):
		state = ActionState.RUN
	queue_redraw()


func play_slash(dir: String, free_swing: bool = false) -> void:
	if state == ActionState.DEFEAT or not CUT_POSES.has(dir):
		return
	_free_swing = free_swing or _ready_dir != dir or _cut_weight<.15
	state = ActionState.SLASH
	_slash_dir = dir
	_state_timer = 0.24
	_slash_alpha = 1.0
	_footwork_timer = .30
	queue_redraw()


func set_hold_push(active: bool, dir: String) -> void:
	if state == ActionState.DEFEAT:
		return
	if active:
		state = ActionState.HOLD_PUSH
		_state_timer = 0.10
		_slash_dir = dir
	elif state == ActionState.HOLD_PUSH:
		state = ActionState.RECOVER
		_state_timer = 0.14
	queue_redraw()


func play_parry() -> void:
	if state == ActionState.DEFEAT:
		return
	state = ActionState.PARRY
	_state_timer = 0.22
	_parry_flash = 1.0
	queue_redraw()


func play_frenzy() -> void:
	if state == ActionState.DEFEAT:
		return
	state = ActionState.FRENZY
	_free_swing = false
	_state_timer = 0.20
	_slash_alpha = 1.0
	_footwork_timer = .34
	_slash_dir = FRENZY_SEQUENCE[_frenzy_step]
	_frenzy_step = (_frenzy_step + 1) % FRENZY_SEQUENCE.size()
	queue_redraw()


func play_hurt() -> void:
	if state == ActionState.DEFEAT:
		return
	state = ActionState.HURT
	_state_timer = 0.26
	_hurt_flash = 1.0
	queue_redraw()


func play_defeat() -> void:
	state = ActionState.DEFEAT
	_defeat_progress = 0.0
	_defeat_emitted = false
	queue_redraw()


func _process(delta: float) -> void:
	if Conductor.is_paused:
		return
	delta *= Conductor.speed
	if state == ActionState.DEFEAT:
		_defeat_progress = minf(1.0, _defeat_progress + delta * 0.95)
		if _defeat_progress >= 1.0 and not _defeat_emitted:
			_defeat_emitted = true
			defeat_anim_finished.emit()
		queue_redraw()
		return

	_slash_alpha = maxf(0.0, _slash_alpha - delta * 4.5)
	_parry_flash = maxf(0.0, _parry_flash - delta * 4.5)
	_hurt_flash = maxf(0.0, _hurt_flash - delta * 4.0)

	if _state_timer > 0.0:
		_state_timer -= delta
		if _state_timer <= 0.0 and state != ActionState.HOLD_PUSH:
			state = ActionState.PARRY if _guard_held else ActionState.RUN
	_animate_cut(delta)
	guard_weight=lerpf(guard_weight,1. if state==ActionState.PARRY else 0.,1.-exp(-delta*(23. if state==ActionState.PARRY else 13.)))
	push_weight=lerpf(push_weight,1. if state==ActionState.HOLD_PUSH else 0.,1.-exp(-delta*(19. if state==ActionState.HOLD_PUSH else 12.)))
	_footwork_timer=maxf(0.,_footwork_timer-delta)
	var advance := 1. if _footwork_timer>0. or state in [ActionState.PARRY,ActionState.HOLD_PUSH] else 0.
	if state==ActionState.RUN and not _ready_dir.is_empty():
		advance=maxf(advance,1.-smoothstep(80.,200.,_ready_ms))
	if jump_phase>=0.: advance=0.
	footwork_weight=move_toward(footwork_weight,advance,delta*(8. if advance>footwork_weight else 4.))
	queue_redraw()


func _animate_cut(delta: float) -> void:
	var dir := _ready_dir
	var weight := 0.
	var swing := 0.
	if state in [ActionState.SLASH,ActionState.FRENZY]:
		dir = _slash_dir
		var age := 1.-_slash_alpha
		swing = 2.*smoothstep(0.,.38,age) if _free_swing else lerpf(1.68,2.,smoothstep(0.,.20,age))
		swing += smoothstep(.17,.78,age)
		weight = 1.-smoothstep(.55,1.,age)
	elif state == ActionState.PARRY:
		var guard := Vector4(55,143,-75,11)
		_cut_pose = _cut_pose.lerp(guard,1.-exp(-delta*28.))
		_cut_weight = lerpf(_cut_weight,1.,1.-exp(-delta*30.))
		return
	elif state == ActionState.RUN and not dir.is_empty():
		weight = 1.-smoothstep(75.,165.,_ready_ms)
		swing = 1.65*(1.-smoothstep(-12.,77.,_ready_ms))
	if weight>0. and not dir.is_empty():
		var target := InkRun.cut_angles(dir,swing)
		var follow := 1.-exp(-delta*63.)
		if _cut_weight<.012: _cut_pose = target
		else:
			_cut_pose.x = lerpf(_cut_pose.x,target.x,follow)
			_cut_pose.y = lerpf(_cut_pose.y,target.y,follow)
			_cut_pose.z += rad_to_deg(angle_difference(deg_to_rad(_cut_pose.z),deg_to_rad(target.z)))*follow
			_cut_pose.w = lerpf(_cut_pose.w,target.w,follow)
		_cut_turn = lerpf(_cut_turn,-1. if dir=="left" else 1.,follow)
	_cut_weight = lerpf(_cut_weight,weight,1.-exp(-delta*40.))


func current_pose() -> int:
	if state != ActionState.DEFEAT and jump_phase >= 0.0:
		match state:
			ActionState.SLASH, ActionState.FRENZY:
				if _state_timer > 0.09: return AIR_CUTS[_slash_dir]
			ActionState.PARRY: return Pose.AIR_GUARD
			ActionState.HOLD_PUSH: return Pose.AIR_PUSH
			ActionState.HURT: return Pose.AIR_RECOIL
		if jump_phase < 0.08: return Pose.BRANCH_COIL
		if jump_phase >= 0.92: return Pose.LAND
		if jump_phase < 0.34: return Pose.AIR_RISE
		if jump_phase < 0.66: return Pose.AIR_TUCK
		return Pose.AIR_REACH
	match state:
		ActionState.SLASH, ActionState.FRENZY:
			return CUT_POSES[_slash_dir] if _state_timer > 0.09 else Pose.SHEATHE
		ActionState.HOLD_PUSH:
			if _state_timer > 0: return Pose.PUSH_START
			return Pose.PUSH_LEFT if floori(Conductor.song_time_ms / 250.0) % 2 == 0 else Pose.PUSH_RIGHT
		ActionState.PARRY:
			return Pose.DEFLECT if _state_timer > 0.13 else Pose.GUARD
		ActionState.HURT:
			return Pose.RECOIL if _state_timer > 0.10 else Pose.COIL
		ActionState.DEFEAT:
			if _defeat_progress < 0.20: return Pose.RECOIL
			if _defeat_progress < 0.40: return Pose.COIL
			return Pose.KNEEL
		ActionState.RECOVER:
			return Pose.SHEATHE
	if saluting: return Pose.SHEATHE
	return floori(stride_phase) % 4


static func draw_pose(canvas: CanvasItem, pose: int, tint: Color) -> void:
	if pose >= Pose.BRANCH_COIL:
		var air_index := pose - Pose.BRANCH_COIL
		var region: Rect2 = AIR_FRAMES[air_index]
		canvas.draw_texture_rect_region(AIR,Rect2(-Vector2(AIR_PIVOTS[air_index])*0.48,region.size*0.48),region,tint)
		return
	var extended := pose >= Pose.COIL
	var texture := ACTIONS if extended else Ink.TRAVELER
	var index := pose - Pose.COIL if extended else pose
	var cell := texture.get_size() / Vector2(4, 3 if extended else 2)
	var source := Rect2(Vector2(index % 4, floori(index / 4.0)) * cell, cell)
	var scale_factor := 0.47 if extended else 182.0 / cell.y
	var baseline: float = ACTION_BASELINES[index] + 4.0 if extended else cell.y * 0.915
	canvas.draw_texture_rect_region(texture, Rect2(Vector2(-cell.x * 0.5, -baseline) * scale_factor, cell * scale_factor), source, tint)


func _draw_action_key(sheet: Texture2D, frame: int, tint: Color) -> void:
	var source := Rect2(Vector2(frame%4,floori(frame*.25))*KEY_CELL,KEY_CELL)
	draw_texture_rect_region(sheet,Rect2(-KEY_PIVOT*.58,KEY_CELL*.58),source,tint)


func _draw() -> void:
	var tint := Color.WHITE.lerp(Color("#b8533b"), _hurt_flash)
	draw_set_transform(Vector2(0, 1), 0, Vector2(1, 0.19))
	if jump_phase <= 0.08 or jump_phase >= 0.92:
		draw_circle(Vector2.ZERO, 25, Color("#27332d44"))
	draw_set_transform(Vector2.ZERO)
	if state == ActionState.DEFEAT:
		tint = Color("#e8e0cd")
		draw_circle(Vector2(0,-46), 88, Color("#b1b6a7"))
	var leaping := jump_phase >= 0 and state != ActionState.DEFEAT
	if saluting and state==ActionState.RUN:
		_draw_action_key(DAO_KEYS,7,tint)
	else:
		var kneel := smoothstep(.10,.78,_defeat_progress) if state==ActionState.DEFEAT else 0.
		var recoil := (1.-smoothstep(.02,.48,_defeat_progress)) if state==ActionState.DEFEAT else _hurt_flash
		InkRun.paint(self,stride_phase*.25,ground_angle if not leaping else 0.,tint,run_drive,jump_feet if leaping else run_feet,
			_cut_pose,_cut_weight,_cut_turn,jump_phase if leaping else -1.,footwork_weight,push_weight,recoil,kneel)
	draw_set_transform(Vector2.ZERO)
	# 挥击刀光
	if _slash_alpha > 0.02 and not stage_fx:
		var arc_center: Vector2 = Vector2(24.0, -56.0)
		var base_ang: float = _dir_to_angle(_slash_dir)
		var slash_col: Color = Color(0.95, 0.76, 0.22, _slash_alpha) if is_fever else Color(0.85, 0.22, 0.18, _slash_alpha)
		Brush.arc_stroke(self,arc_center,67,base_ang-1.02,1.95,15*_slash_alpha,slash_col)

	# 格挡黄月牙刀光
	if _parry_flash > 0.02 and not stage_fx:
		var p_col: Color = Color(0.98, 0.80, 0.28, _parry_flash)
		Brush.arc_stroke(self,Vector2(34,-56),61,-1.2,2.4,13*_parry_flash,p_col)

	# Hold 僵持火花
	if state == ActionState.HOLD_PUSH:
		var spark_col: Color = Color(0.98, 0.78, 0.25, 0.95)
		var spark_pos := Vector2(58,-57)
		draw_circle(spark_pos, 10.0 + sin(stride_phase * 4.0) * 3.0, spark_col)

	# 失败水墨散落效果
	if state == ActionState.DEFEAT:
		for i in range(6):
			var ang: float = float(i) * TAU / 6.0
			var dist: float = 20.0 + _defeat_progress * 45.0
			var drop_pos: Vector2 = Vector2(cos(ang) * dist, -40.0 + sin(ang) * dist * 0.5)
			draw_circle(drop_pos, 6.0 * (1.0 - _defeat_progress * 0.5), Color(0.1, 0.1, 0.12, 0.65 * (1.0 - _defeat_progress)))


func _dir_to_angle(dir: String) -> float:
	match dir:
		"right":
			return 0.0
		"down":
			return PI * 0.5
		"left":
			return PI
		"up":
			return -PI * 0.5
	return 0.0
