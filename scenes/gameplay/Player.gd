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
const SALUTE_STOP_MS := 118200.
const SALUTE_STEP_MS := 380.
const SALUTE_PAINT_MS := 400./3.
const SALUTE_PAINT := preload("res://assets/art/traveler_salute_step.webp")
const SALUTE_PAINT_CELL := Vector2(186,246)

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
var salute_step := 0.
var saluting: bool:
	get: return salute_step>=1.
var stage_fx := false

@export var runner_pose_revision := true

var _state_timer: float = 0.0
var _slash_dir: String = "right"
var _slash_alpha: float = 0.0
const FREE_SWING_CONTACT := .23
const PREPARED_SWING_CONTACT := .105
const SLASH_FADE_SPEED := 4.5
var _guard_held := false
var _ready_dir := ""
var _ready_ms := INF
var _cut_pose := Vector4.ZERO
var _cut_weight := 0.
var _cut_turn := 1.
var _free_swing := false
var stroke_id := 0
var _judged_slash := false
var _parry_flash: float = 0.0
var _hurt_flash: float = 0.0
var _defeat_progress: float = 0.0
var _defeat_emitted: bool = false
var stride_phase := 0.0
var run_drive := .72
var _runner_motion := false
var _paint_cycles := 0.
var _paint_feet := PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
var run_feet := PackedVector2Array([InkRun.sole(0.),InkRun.sole(.5)])
var jump_feet := PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
var ground_angle := 0.0
var _frenzy_step: int = 0
var footwork_weight := 0.
var footwork_phase := 0.
var _footwork_timer := 0.
var guard_weight := 0.
var push_weight := 0.
var _bamboo_drill := InkRun.Drill.NONE


func set_watch_stance(ms: float) -> void:
	_runner_motion = false
	stride_phase = .28 + .045*sin(ms*.0024)
	run_drive = 0.
	jump_phase = -1.
	ground_angle = 0.
	footwork_phase = .26
	run_feet[0] = Vector2(19.,0.)
	run_feet[1] = Vector2(-17.,0.)

func set_bamboo_stance(ms: float, receiving: bool) -> void:
	set_watch_stance(ms)
	_bamboo_drill = InkRun.Drill.LEAF if receiving else InkRun.Drill.CUT
	# 足尖位于鞋底前缘。两只鞋并向前方，承重点分居腰线两侧。
	run_feet[0] = Vector2(33.,-1.5)
	run_feet[1] = Vector2(-13.,0.)


static func salute_phase_at(ms: float) -> float:
	return clampf(1. + (ms-SALUTE_STOP_MS)/SALUTE_STEP_MS, 0., 1.)

static func salute_motion_time(ms: float) -> float:
	var phase := salute_phase_at(ms)
	if phase <= 0.: return ms
	var remaining := 1. - phase
	return SALUTE_STOP_MS - SALUTE_STEP_MS * remaining * remaining * (1. + phase)

func _drive_at(ms: float, tempo: float, rate: float, route: RouteTerrain) -> float:
	var start := maxf(0.,ms-100.)
	var stop := maxf(0.,ms)+100.
	var route_speed := (route.sample_distance(stop)-route.sample_distance(start))*1000./(stop-start)
	return .75*smoothstep(140.,455.,route_speed*rate)+.25*smoothstep(55.,155.,tempo)

func set_running_motion(ms: float, beat_ms: float, rate: float, route: RouteTerrain, beat_position := NAN) -> void:
	# Slow phrases step on eighth notes. The run uses three contacts in two beats.
	# Both subdivisions are sampled from song time so pause and seek keep the feet.
	var tempo := 60000.*rate/beat_ms
	var cycle_beats := 1. if tempo<75. else 4./3.
	var cycle_ms := beat_ms * cycle_beats
	stride_phase = ms*4./cycle_ms if is_nan(beat_position) else beat_position*4./cycle_beats
	var dist := route.sample_distance(ms)
	footwork_phase=fposmod(dist/InkRun.ADVANCE_CYCLE,1.)
	run_drive = _drive_at(ms, tempo, rate, route)
	_runner_motion = runner_pose_revision and salute_step == 0. and _bamboo_drill == InkRun.Drill.NONE and run_drive >= .45 and tempo >= 75. and not GameManager.endless
	if salute_step>0.:
		var approach := smoothstep(0.,.55,salute_step)
		var last_cycle := beat_ms*4./3.
		stride_phase+=4.*wrapf(ms/last_cycle-stride_phase*.25,-.5,.5)*approach
		cycle_ms=lerpf(cycle_ms,last_cycle,approach)
		run_drive=lerpf(run_drive,_drive_at(ms, 60000./beat_ms, 1., route),approach)
	for i in 2:
		var phase := fposmod(stride_phase*.25+.5*i,1.)
		var outline := InkRun.sole(phase,run_drive)
		var advance_foot := InkRun.advance_sole(fposmod(footwork_phase+.5*i,1.))
		# In stance the time of the planted sole stays constant as the body passes.
		var mark_ms := ms+outline.x*cycle_ms/InkRun.CYCLE
		if is_zero_approx(outline.y) and salute_step == 0.:
			var landing := ms-phase*cycle_ms
			var landing_cycle := cycle_ms
			if not is_nan(beat_position):
				var landing_beat := beat_position-phase*cycle_beats
				landing = Conductor.beat_grid.time_at(landing_beat)
				landing_cycle = Conductor.beat_grid.time_at(landing_beat+cycle_beats)-landing
			var drive := _drive_at(landing,60000.*rate*cycle_beats/landing_cycle,rate,route)
			mark_ms = landing+InkRun.sole(0.,drive).x*landing_cycle/InkRun.CYCLE
		run_feet[i] = Vector2(route.sample_distance(mark_ms)-dist,outline.y).lerp(advance_foot,footwork_weight)
	if salute_step>0.:
		# The trailing foot lands first. Its ground mark stays fixed as the hip advances.
		var to_stop := route.sample_distance(route.song_at_cue(SALUTE_STOP_MS))-dist
		run_feet[0]=run_feet[0].lerp(Vector2(-32.+to_stop,0.),smoothstep(.10,.54,salute_step))
		run_feet[1]=run_feet[1].lerp(Vector2(58.+minf(to_stop,14.),0.),smoothstep(.25,.91,salute_step))

	jump_phase=route.jump_phase_at(ms)
	if _runner_motion:
		_paint_cycles = dist/InkRun.CYCLE
		var origin := route.curve.sample_baked(dist)
		var slope := clampf((route.curve.sample_baked(dist+5.)-route.curve.sample_baked(maxf(0.,dist-5.))).angle(),-.55,.55) if jump_phase < 0. else 0.
		for i in 2:
			var sole := InkRun.sole(fposmod(_paint_cycles+.5*i,1.))
			_paint_feet[i] = (route.curve.sample_baked(dist+sole.x)-origin).rotated(-slope)+Vector2.DOWN*sole.y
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
			if _runner_motion:
				var airborne := smoothstep(.08,.24,jump_phase)*(1.-smoothstep(.75,.92,jump_phase))
				var cycling := InkRun.sole(fposmod(_paint_cycles+.5*i,1.))
				foot += Vector2(cycling.x*.34,cycling.y*.32)*airborne
				_paint_feet[i] = _paint_feet[i].lerp(foot,InkRun.leap_weight(jump_phase))

func reset() -> void:
	_runner_motion = false
	state = ActionState.RUN
	is_fever = false
	jump_phase = -1.0
	salute_step = 0.
	_guard_held = false
	_ready_dir = ""
	_cut_weight = 0.
	footwork_weight = 0.
	guard_weight = 0.
	push_weight = 0.
	_bamboo_drill = InkRun.Drill.NONE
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
	# 判定回调先于空挥回调时，保留同一次输入已经触发的命中姿势。
	if free_swing and state==ActionState.SLASH and _slash_dir==dir and _slash_alpha==1. and _judged_slash:
		return
	if free_swing and state==ActionState.PARRY and _parry_flash==1.:
		return
	stroke_id += 1
	_judged_slash = not free_swing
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
	stroke_id += 1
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
	advance_motion(delta * Conductor.speed)


func advance_motion(delta: float) -> void:
	if state == ActionState.DEFEAT:
		_defeat_progress = minf(1.0, _defeat_progress + delta * 0.95)
		if _defeat_progress >= 1.0 and not _defeat_emitted:
			_defeat_emitted = true
			defeat_anim_finished.emit()
		queue_redraw()
		return

	_slash_alpha = maxf(0.0, _slash_alpha - delta * SLASH_FADE_SPEED)
	_parry_flash = maxf(0.0, _parry_flash - delta * 4.5)
	_hurt_flash = maxf(0.0, _hurt_flash - delta * 4.0)

	if _state_timer > 0.0:
		_state_timer -= delta
		if _state_timer <= 0.0 and state != ActionState.HOLD_PUSH:
			state = ActionState.PARRY if _guard_held else ActionState.RUN
	_animate_cut(delta)
	var guard_rate := 14. if _bamboo_drill == InkRun.Drill.LEAF else (27. if state==ActionState.PARRY else 16.)
	guard_weight=lerpf(guard_weight,1. if state==ActionState.PARRY else 0.,1.-exp(-delta*guard_rate))
	push_weight=lerpf(push_weight,1. if state==ActionState.HOLD_PUSH else 0.,1.-exp(-delta*(24. if state==ActionState.HOLD_PUSH else 16.)))
	_footwork_timer=maxf(0.,_footwork_timer-delta)
	var advance := 1. if _footwork_timer>0. or state in [ActionState.PARRY,ActionState.HOLD_PUSH] else 0.
	if state==ActionState.RUN and not _ready_dir.is_empty():
		advance=maxf(advance,1.-smoothstep(80.,200.,_ready_ms))
	if jump_phase>=0.: advance=0.
	footwork_weight=move_toward(footwork_weight,advance,delta*(8. if advance>footwork_weight else 4.))
	queue_redraw()


func combat_body_pose(painted_run := false) -> Vector4:
	var pose := InkRun.action_pose(&"guard",.38)*(.40*guard_weight)
	var shift := 0.
	if state==ActionState.DEFEAT:
		pose=InkRun.action_pose(&"hit",_defeat_progress/.27)*.68
	elif _hurt_flash>0.:
		var reaction := InkRun.action_pose(&"air_hit" if jump_phase>=0. else &"hit",1.-_hurt_flash)
		pose+=reaction*1.16
		shift-=.42*reaction.y
	if _parry_flash>0.:
		var brace := InkRun.action_pose(&"guard",1.-_parry_flash)
		pose+=brace*.82
		shift+=.52*brace.y
	var attacking := state in [ActionState.SLASH,ActionState.FRENZY]
	var age := 1.-_slash_alpha
	var coil := 0.
	var coil_dir := _ready_dir
	if (state==ActionState.RUN or attacking) and not _ready_dir.is_empty():
		coil=(1.-smoothstep(35.,158.,_ready_ms))*(smoothstep(.62,.98,age) if attacking else 1.)
	if attacking:
		var contact := FREE_SWING_CONTACT if _free_swing else PREPARED_SWING_CONTACT
		var drive := smoothstep(0.,contact,age)*(1.-smoothstep(.28,.79,age))
		var launch := (1.-smoothstep(0.,contact,age))*(.32 if state==ActionState.FRENZY or _free_swing else 1.)
		if painted_run:
			coil = 0.
			pose.z += .16*drive*_cut_turn
			shift += (.038 if jump_phase>=0. else .068)*drive
		else:
			if launch>coil:
				coil=launch
				coil_dir=_slash_dir
			var slash := InkRun.action_pose(&"slash",age)
			pose+=Vector3(1.03*slash.x-.045*drive,1.10*slash.y-.16*drive,
				(1.12*slash.z+.20*drive)*_cut_turn)
			shift+=(.145 if state==ActionState.FRENZY else .19)*drive
	if coil>0.:
		var turn := -1. if coil_dir=="left" else 1.
		pose+=Vector3(-.050*coil,.08*coil,-.22*turn*coil)
		shift-=.10*coil
	pose+=InkRun.action_pose(&"sword_idle",fposmod(stride_phase*.125,1.))*maxf(coil,guard_weight)
	return Vector4(pose.x,pose.y,pose.z,shift)

func two_hand_guard() -> float:
	if state==ActionState.DEFEAT: return 0.
	return guard_weight*(1.-maxf(_slash_alpha,push_weight))

func _animate_cut(delta: float) -> void:
	var dir := _ready_dir
	var weight := 0.
	var swing := 0.
	if state in [ActionState.SLASH,ActionState.FRENZY]:
		dir = _slash_dir
		var age := 1.-_slash_alpha
		var contact := FREE_SWING_CONTACT if _free_swing else PREPARED_SWING_CONTACT
		var drive := smoothstep(0.,contact,age)
		swing = 2.*drive if _free_swing else lerpf(1.60,2.,drive)
		swing += smoothstep(contact+.055,.51,age)
		weight = 1.-smoothstep(.45,.88,age)
	elif state == ActionState.PARRY:
		var guard := Vector4(55,143.+rad_to_deg(InkRun.sword_breath(stride_phase*.125)),-75,11)
		_cut_pose = InkRun.blend_cut(_cut_pose,guard,1.-exp(-delta*35.))
		_cut_weight = lerpf(_cut_weight,1.,1.-exp(-delta*37.))
		return
	elif state == ActionState.RUN and not dir.is_empty():
		weight = 1.-smoothstep(75.,165.,_ready_ms)
		swing = 1.60*(1.-smoothstep(6.,66.,_ready_ms))
	if weight>0. and not dir.is_empty():
		var target := InkRun.cut_angles(dir,swing)
		if state==ActionState.RUN:
			target.y+=rad_to_deg(InkRun.sword_breath(stride_phase*.125))*(1.-smoothstep(.70,1.60,swing))
		var follow := 1.-exp(-delta*63.)
		if _cut_weight<.012: _cut_pose = target
		else: _cut_pose = InkRun.blend_cut(_cut_pose,target,follow)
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
			return Pose.PUSH_LEFT if floori(Conductor.beat_grid.beat_at(Conductor.song_time_ms)*2.0 + .000001) % 2 == 0 else Pose.PUSH_RIGHT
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
	if _bamboo_drill != InkRun.Drill.NONE:
		for foot in run_feet:
			draw_set_transform(foot+Vector2(-10.,1.),0.,Vector2(1.,.16))
			draw_circle(Vector2.ZERO,12.,Color("#27332d44"))
	elif jump_phase <= 0.08 or jump_phase >= 0.92:
		draw_circle(Vector2.ZERO, 25, Color("#27332d44"))
	draw_set_transform(Vector2.ZERO)
	if state == ActionState.DEFEAT:
		tint = Color("#e8e0cd")
	var leaping := jump_phase >= 0 and state != ActionState.DEFEAT
	var finish := 1.-(1.-salute_step)*SALUTE_STEP_MS/SALUTE_PAINT_MS
	if saluting and state==ActionState.RUN:
		_draw_action_key(DAO_KEYS,7,tint)
	elif finish>=0. and state==ActionState.RUN:
		# The 16 drawings carry the same planted sole, wrist and blade into the final ink pose.
		var frame := mini(15,roundi(16.*finish))
		var region := Rect2(Vector2(frame%4,floori(frame*.25))*SALUTE_PAINT_CELL,SALUTE_PAINT_CELL)
		draw_texture_rect_region(SALUTE_PAINT,Rect2(-55,-161,124,164),region,tint)
	else:
		var kneel := smoothstep(.10,.78,_defeat_progress) if state==ActionState.DEFEAT else 0.
		var recoil := (1.-smoothstep(.02,.48,_defeat_progress)) if state==ActionState.DEFEAT else _hurt_flash
		var running := _runner_motion and state in [ActionState.RUN,ActionState.SLASH,ActionState.FRENZY]
		var cycles := _paint_cycles if running else stride_phase*.25
		var advance := 0. if running else footwork_weight
		var feet := _paint_feet if running else (jump_feet if leaping else run_feet)
		var travel := Vector3.ZERO
		if _bamboo_drill == InkRun.Drill.NONE:
			travel = InkRun.travel_pose(cycles,jump_phase if leaping else -1.,run_drive)*(1.-advance)
			if running and not leaping:
				travel *= 1.-smoothstep(.20,.72,run_drive)*.85
		var settle := smoothstep(.06,.96,salute_step) if state==ActionState.RUN else 0.
		var cut := _cut_pose
		var turn := _cut_turn
		if settle>0.:
			cut=cut.lerp(Vector4(-49,26,13,6),maxf(settle,1.-_cut_weight))
			turn=lerpf(lerpf(1.,_cut_turn,_cut_weight),-1.,settle)
		var body := combat_body_pose(running)
		var cut_weight := lerpf(_cut_weight,.92,settle)
		var impact := 0.
		if _bamboo_drill == InkRun.Drill.LEAF:
			var hit_age := 1.-_parry_flash
			impact = smoothstep(0.,.22,hit_age)*(1.-smoothstep(.22,1.,hit_age))
			body = Vector4(-.014*impact,-.035*impact,0.,.034*impact)
			cut_weight = 0.
		elif _bamboo_drill == InkRun.Drill.CUT:
			body.w *= .58
		var running_sweep := 0.
		if running and state in [ActionState.SLASH,ActionState.FRENZY]:
			running_sweep = cut_weight
			if _slash_dir == "right":
				cut = InkRun.runner_sweep(1.-_slash_alpha,FREE_SWING_CONTACT if _free_swing else PREPARED_SWING_CONTACT)
		elif running and state == ActionState.RUN and _ready_dir == "right":
			cut = InkRun.RUNNER_SWEEP_COIL
		InkRun.paint(self,cycles,ground_angle*(1.-settle) if not leaping else 0.,tint,run_drive,feet,
			cut,cut_weight,turn,jump_phase if leaping else -1.,
			lerpf(advance,1.,settle),push_weight,recoil,kneel,
			Vector4(travel.x,travel.y,travel.z,0.)*(1.-settle)+body,two_hand_guard(),_bamboo_drill,impact,running,running_sweep)
	draw_set_transform(Vector2.ZERO)
	# 挥击刀光
	if _slash_alpha > .24 and not stage_fx:
		var arc_center: Vector2 = Vector2(24.0, -56.0)
		var base_ang: float = _dir_to_angle(_slash_dir)
		var slash_col: Color = Color(0.95, 0.76, 0.22, _slash_alpha) if is_fever else Color(0.85, 0.22, 0.18, _slash_alpha)
		var arc := smoothstep(.18,1.,_slash_alpha)
		slash_col.a *= arc
		Brush.arc_stroke(self,arc_center,67,base_ang-1.02,1.95,13*arc,slash_col)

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
