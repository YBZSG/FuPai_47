class_name InkRun
extends RefCounted

## Authored sole positions in logical pixels at the reference stride length.
## Player maps each mark to the actual distance travelled in a musical cycle.
const ACTIONS: AnimationLibrary = preload("res://assets/world/traveler_rig/OpenCharacterActions.tres")
const LANDING_MOTION: Animation = preload("res://assets/world/traveler_rig/CreekLanding.tres")
const CYCLE := 264.0
const STANCE := .22
const ADVANCE_CYCLE := 164.0
const ADVANCE_STANCE := .56
const HIP := Vector2(235,278)
const SHOULDER := Vector2(249,177)
const ELBOW := Vector2(167,237)
const WRIST := Vector2(153,266)
const KNEE := Vector2(296,331)
const ANKLE := Vector2(312,402)
const TOE := Vector2(353,419)
const NECK := Vector2(256,156)
const HAND_SIZE := Vector2(.235,.29)
const PAINT := preload("res://assets/art/traveler_stride.png")
const PATCHES := preload("res://assets/art/traveler_run_parts.json")
const OPEN_PALM_PAINT := preload("res://assets/art/traveler_costume.png")
const CLOTH_PATCHES := preload("res://assets/art/traveler_costume_parts.json")
enum Drill { NONE, CUT, LEAF }
const LEAF_CONTACT := Vector2(52.,-117.)
# The arm and coat tail cover these surfaces in the running key. Their
# uncovered paint sits in the atlas margins, using the same mesh vertices.
const UNDERPAINT_OFFSET := {"coat": Vector2(-172,65), "thigh": Vector2(119,0)}
# Sixteen evenly spaced poses. Columns are toe x/y, shoe pitch (radians),
# pelvis y, upper arm and forearm angle away from vertical (degrees).
const CYCLE_DATA := preload("res://assets/art/traveler_run_cycle.json")
# 落脚、承重、蹬离和腾空共用步态相位；另一侧相隔半周期。
# 各列为髋高、躯干前倾弧度。
const RUNNER_STEP_KEYS: Array[Vector2] = [
	Vector2(-76,.30), Vector2(-72,.31), Vector2(-71,.34),
	Vector2(-76,.39), Vector2(-80,.37), Vector2(-78,.32),
	Vector2(-74,.31), Vector2(-76,.32), Vector2(-80,.38),
]
const RUNNER_STEP_PHASES: Array[float] = [0.,.065,.13,STANCE,.34,.5,.63,.5+STANCE,.84]
static var pieces: Dictionary[String,ArrayMesh] = {}

static func _prepare() -> void:
	var patches: Dictionary = PATCHES.data.duplicate()
	patches["open_palm"] = CLOTH_PATCHES.data["open_palm"]
	for key: String in patches:
		var polygon := PackedVector2Array()
		var uv := PackedVector2Array()
		var source_offset: Vector2 = UNDERPAINT_OFFSET.get(key, Vector2.ZERO)
		for point: Array in patches[key]:
			var v := Vector2(point[0],point[1])
			polygon.append(v)
			if point.size() == 4:
				uv.append(Vector2(point[2],point[3])/OPEN_PALM_PAINT.get_size())
			else:
				uv.append((v+source_offset)/PAINT.get_size())
		var buffers := []
		buffers.resize(Mesh.ARRAY_MAX)
		buffers[Mesh.ARRAY_VERTEX] = polygon
		buffers[Mesh.ARRAY_TEX_UV] = uv
		buffers[Mesh.ARRAY_INDEX] = Geometry2D.triangulate_polygon(polygon)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,buffers,[],{},Mesh.ARRAY_FLAG_USE_2D_VERTICES)
		pieces[key] = mesh

static func _placed(anchor: Vector2, at: Vector2, angle: float, size: Vector2) -> Transform2D:
	var m := Transform2D(angle,size,0.,Vector2.ZERO)
	m.origin = at - m.basis_xform(anchor)
	return m

static func _limb(canvas: CanvasItem, part: String, a: Vector2,b: Vector2, at: Vector2,end: Vector2,width: float,col: Color) -> void:
	var raw := b-a
	var axis := end-at
	var rotation := Transform2D(raw.angle(),a).affine_inverse()
	var placement := Transform2D(axis.angle(),Vector2(axis.length()/raw.length(),width),0.,at)
	canvas.draw_mesh(pieces[part],PAINT,placement*rotation,col)

static func _sample(phase: float, channel: int) -> float:
	var frames: Array = CYCLE_DATA.data
	var pos := fposmod(phase,1.)*frames.size()
	var i := floori(pos)
	var count := frames.size()
	return cubic_interpolate(frames[i][channel],frames[(i+1)%count][channel],
		frames[posmod(i-1,count)][channel],frames[(i+2)%count][channel],pos-i)

static func sole(phase: float, drive: float = 1.) -> Vector2:
	var sprint := smoothstep(.15,.72,drive)
	var support := lerpf(.53,STANCE,sprint)
	var run_lead := float(CYCLE_DATA.data[0][0])
	var lead := lerpf(82.,run_lead,sprint)
	if phase<=support: return Vector2(lead-CYCLE*phase,0.)
	var swing := (phase-support)/(1.-support)
	var settle := smoothstep(0.,1.,swing)
	var last := lead-CYCLE*support
	# The slow step rolls through double support. Its travelling sole barely
	# clears the path while the weight-bearing leg opens underneath the hip.
	var walk_x := lerpf(last,lead,settle)-CYCLE*(1.-support)*swing*(1.-swing)*(1.-2.*swing)
	var run_phase := lerpf(STANCE,1.,swing)
	var shift := lerpf(last-(run_lead-CYCLE*STANCE),lead-run_lead,settle)
	var run_lift := minf(0.,_sample(run_phase,1))*smoothstep(0.,.065,swing)*(1.-smoothstep(.94,1.,swing))
	return Vector2(lerpf(walk_x,_sample(run_phase,0)+shift,sprint),
		lerpf(-9.5*pow(sin(PI*swing),1.55),run_lift,sprint))

static func shoe_pitch(phase: float, drive: float) -> float:
	var sprint := smoothstep(.15,.72,drive)
	var roll := .64*smoothstep(.26,.53,phase)*(1.-smoothstep(.55,.94,phase))
	roll -= .23*((1.-smoothstep(.0,.12,phase))+smoothstep(.84,.98,phase))
	return lerpf(roll,_sample(phase,2),sprint)

static func advance_sole(phase: float) -> Vector2:
	var lead := ADVANCE_CYCLE*ADVANCE_STANCE*.5
	if phase<=ADVANCE_STANCE: return Vector2(lead-ADVANCE_CYCLE*phase,0.)
	var swing := (phase-ADVANCE_STANCE)/(1.-ADVANCE_STANCE)
	# Match the ground speed at lift-off and touchdown; keep the swing low.
	var travel := lerpf(-lead,lead,smoothstep(0.,1.,swing))
	travel-=ADVANCE_CYCLE*(1.-ADVANCE_STANCE)*swing*(1.-swing)*(1.-2.*swing)
	return Vector2(travel,-7.5*pow(sin(PI*swing),2.))

static func _leg(canvas: CanvasItem, hip: Vector2, contact: Vector2, pitch: float, col: Color, planted: bool) -> void:
	# Below neutral the boot rolls on the heel, then the forefoot takes its weight.
	var toe := contact+Vector2(22.,0.).rotated(minf(0.,pitch))-Vector2(22.,0.)
	var shoe_scale := Vector2(.40,.40)
	var ankle := toe-((TOE-ANKLE)*shoe_scale).rotated(pitch)
	var delta := ankle-hip
	var d := clampf(delta.length(),.1,78.9)
	var along := (40.4*40.4-38.5*38.5+d*d)/(2.*d)
	var bend := sqrt(maxf(0.,40.4*40.4-along*along))
	if planted:
		# 侧身站立时膝盖只稍向前送，出刀沉腰再屈膝。
		bend = minf(bend,lerpf(8.,3.5,smoothstep(53.,77.,d)))
	var knee := hip+delta.normalized()*along+Vector2(delta.y,-delta.x).normalized()*bend
	_limb(canvas,"thigh",HIP,KNEE,hip,knee,.37,col)
	_limb(canvas,"shin",KNEE,ANKLE,knee,ankle,.38,col)
	canvas.draw_mesh(pieces["shoe"],PAINT,_placed(ANKLE,ankle,pitch,shoe_scale),col)

static func arm_angles(phase: float, drive: float) -> Vector2:
	var swing := .5+.5*cos(TAU*(phase-.38))
	var walk := Vector2(lerpf(-27.,23.,swing),lerpf(-8.,54.,swing))
	var run := Vector2(_sample(phase,4),_sample(phase,5))
	var angles := walk.lerp(run,smoothstep(.15,.72,drive))
	return Vector2(deg_to_rad(angles.x),deg_to_rad(angles.y))

static func _arm(canvas: CanvasItem, shoulder: Vector2, angles: Vector2, color: Color, palm_up := -1., hand_size := HAND_SIZE) -> Vector2:
	var elbow := shoulder+Vector2.DOWN.rotated(-angles.x)*28.
	var hand := elbow+Vector2.DOWN.rotated(-angles.y)*24.
	_limb(canvas,"sleeve",SHOULDER,ELBOW,shoulder,elbow,.39,color)
	var wrist := elbow.lerp(hand,.68)
	_limb(canvas,"forearm",ELBOW,WRIST,elbow,wrist,.40,color)
	var gesture := lerp_angle((hand-elbow).angle(),.32,smoothstep(.85,1.85,angles.y)*.75)
	if palm_up >= 0.:
		var palm := _placed(Vector2(7,55),wrist,lerpf(2.52,0.,palm_up),Vector2(.34,.34))
		canvas.draw_mesh(pieces["open_palm"],OPEN_PALM_PAINT,palm,color)
	else:
		canvas.draw_mesh(pieces["hand"],PAINT,_placed(Vector2(313,232),wrist,gesture,hand_size),color)
	return wrist+Vector2(5.,-.7).rotated(gesture)

static func _arm_to(shoulder: Vector2,hand: Vector2) -> Vector2:
	var delta := hand-shoulder
	var axis := delta.normalized()
	var reach := clampf(delta.length(),6.,51.95)
	var along := (28.*28.+reach*reach-24.*24.)/(2.*reach)
	var upper := axis*along+axis.orthogonal()*sqrt(maxf(0.,28.*28.-along*along))
	return Vector2(upper.angle_to(Vector2.DOWN),(axis*reach-upper).angle_to(Vector2.DOWN))


# Shoulder, forearm, blade and torso angles measured from the four drawn attacks.
# Timing is shared; turning back, sweeping, lifting and dropping have different arcs.
const CUT_KEYS := {
	"right":[Vector4(-46,62,-147,16),Vector4(39,112,-63,30),Vector4(86,96,-5,38),Vector4(65,64,28,40)],
	"left":[Vector4(69,113,-24,25),Vector4(41,112,-80,16),Vector4(-49,-22,-163,3),Vector4(-55,-13,-189,0)],
	"up":[Vector4(-24,47,27,48),Vector4(31,75,13,35),Vector4(86,117,-39,23),Vector4(105,131,-52,18)],
	"down":[Vector4(160,205,-152,3),Vector4(143,152,-79,9),Vector4(59,39,53,47),Vector4(30,25,71,52)],
}
const BLADE_SHEET := preload("res://assets/art/traveler_horizontal_keys.png")
const BLADE_REGION := Rect2(1409,163,100,31)

static func cut_angles(dir: String, swing: float) -> Vector4:
	var keys: Array = CUT_KEYS[dir]
	var index := mini(2,floori(swing))
	return Vector4(keys[index]).lerp(keys[index+1],smoothstep(0.,1.,swing-index))

static func blend_cut(from: Vector4, to: Vector4, weight: float) -> Vector4:
	var pose := from.lerp(to,weight)
	pose.z = from.z + wrapf(to.z-from.z,-180.,180.)*weight
	return pose


static func torso_lean(phase: float,slope: float,drive: float) -> float:
	var extension := .5+.5*cos((phase-.345)*TAU*2.)
	return lerpf(-.035,.43+.065*extension,smoothstep(.04,.87,drive))+.015*cos(phase*TAU*2.)-slope*.78

# The route lifts off at .08 and lands at .92. Positions are measured from
# the path contact in drawing pixels. The near foot catches the landing.
const LEAP_PHASE := [0., .045, .08, .21, .46, .70, .86, .92, .952, 1.]
const LEAP_FEET: Array[Vector4] = [
	Vector4(12,-3,-8,0), Vector4(14,-12,-12,0), Vector4(25,-29,-19,0),
	Vector4(38,-47,-46,-16), Vector4(28,-50,-27,-45), Vector4(41,-30,-31,-34),
	Vector4(33,-11,-39,-24), Vector4(25,0,-36,-19), Vector4(22,0,-24,-12), Vector4(7,0,0,-3)]
# Hip height, trunk pitch, near and far boot pitch.
const LEAP_BODY: Array[Vector4] = [
	Vector4(-70,.32,0,.08), Vector4(-54,.50,-.07,.14), Vector4(-76,.31,-.15,.55),
	Vector4(-77,.20,-.20,.68), Vector4(-70,.27,-.06,.50), Vector4(-74,.12,-.22,.38),
	Vector4(-73,.08,-.22,.31), Vector4(-71,.16,-.12,.27), Vector4(-49,.53,0,.16), Vector4(-69,.30,0,.07)]
const LEAP_ARMS: Array[Vector4] = [
	Vector4(-.24,.54,.46,1.0), Vector4(-.62,.04,-.20,.46), Vector4(.66,1.48,-.67,.10),
	Vector4(.93,1.68,-.70,.05), Vector4(.48,1.20,-.36,.48), Vector4(.22,.70,.62,1.21),
	Vector4(.59,.85,.33,.67), Vector4(.66,1.02,.14,.39), Vector4(.25,1.22,-.55,.18), Vector4(-.19,.58,.38,.92)]

static func leap_weight(p: float) -> float:
	return smoothstep(0.,.044,p)*(1.-smoothstep(.965,1.,p))

# The source curves carry hip rise in metres and torso pitch and yaw in radians.
static func action_pose(action: StringName, phase: float) -> Vector3:
	return ACTIONS.get_animation(action).value_track_interpolate(0,clampf(phase,0.,1.))

static func landing_pose(phase: float) -> Vector2:
	return LANDING_MOTION.value_track_interpolate(0,clampf(phase,0.,LANDING_MOTION.length))

static func sword_breath(stride: float) -> float:
	return ACTIONS.get_animation(&"sword_idle").value_track_interpolate(1,fposmod(stride,1.))

static func travel_pose(stride: float, air: float, drive: float) -> Vector3:
	var phase := fposmod(stride,1.)
	var walk := action_pose(&"walk",phase)
	var run := action_pose(&"sprint",phase)
	var pose := walk.lerp(run,smoothstep(.34,.90,drive))*(1.-leap_weight(air))
	if air < 0.: return pose
	pose += action_pose(&"takeoff",air/.23)
	pose += action_pose(&"airborne",inverse_lerp(.17,.86,air))
	var land := landing_pose(inverse_lerp(.915,1.,air)*LANDING_MOTION.length)*smoothstep(.88,.94,air)
	return pose+Vector3(-.54*land.x,.66*land.y,0.)

static func leap_key(p: float, keys: Array[Vector4]) -> Vector4:
	var i := clampi(LEAP_PHASE.bsearch(p)-1,0,LEAP_PHASE.size()-2)
	var prev := maxi(i-1,0)
	var ahead := mini(i+2,keys.size()-1)
	var width: float = LEAP_PHASE[i+1]-LEAP_PHASE[i]
	var u := clampf((p-float(LEAP_PHASE[i]))/width,0.,1.)
	var m0 := (keys[i+1]-keys[prev])*(width/float(LEAP_PHASE[i+1]-LEAP_PHASE[prev]))
	var m1 := (keys[ahead]-keys[i])*(width/float(LEAP_PHASE[ahead]-LEAP_PHASE[i]))
	return keys[i].lerp(keys[i+1],u*u*(3.-2.*u))+m0*(u*(1.-u)*(1.-u))-m1*(u*u*(1.-u))

# 横斩四元组：上臂、前臂、刀身、躯干角度。先定接触剪影，再安排前后帧。
const RUNNER_SWEEP_COIL := Vector4(-35,65,-150,14)
const RUNNER_SWEEP_CONTACT := Vector4(71,95,-8,26)
const RUNNER_SWEEP_FOLLOW := Vector4(54,72,28,30)

static func runner_sweep(age: float, contact: float) -> Vector4:
	if age <= contact:
		return RUNNER_SWEEP_COIL.lerp(RUNNER_SWEEP_CONTACT,smoothstep(0.,contact,age))
	return RUNNER_SWEEP_CONTACT.lerp(RUNNER_SWEEP_FOLLOW,smoothstep(contact,.51,age))


static func runner_step(phase: float) -> Vector2:
	phase = fposmod(phase,1.)
	var index := clampi(RUNNER_STEP_PHASES.bsearch(phase)-1,0,RUNNER_STEP_KEYS.size()-1)
	var next := (index+1)%RUNNER_STEP_KEYS.size()
	var t := smoothstep(RUNNER_STEP_PHASES[index],1. if next==0 else RUNNER_STEP_PHASES[next],phase)
	return RUNNER_STEP_KEYS[index].lerp(RUNNER_STEP_KEYS[next],t)


static func _running_arm(opposite_foot_lead: float) -> Vector2:
	# 对侧脚前伸时送肘，同侧脚前伸时让手落回腰后。
	var swing := clampf(.5+opposite_foot_lead/232.,0.,1.)
	return Vector2(lerpf(-.90,.31,swing),lerpf(-.15,1.42,pow(swing,1.30)))


static func paint(canvas: CanvasItem, cycles: float, slope: float, tint: Color, drive: float, feet: PackedVector2Array,
		cut: Vector4 = Vector4.ZERO, weight: float = 0., turn: float = 0., air: float = -1., advance: float = 0., push: float = 0.,
		recoil: float = 0., kneel: float = 0., action: Vector4 = Vector4.ZERO, guard: float = 0., drill: Drill = Drill.NONE, impact := 0., runner := false, running_sweep := 0.) -> void:
	if pieces.is_empty(): _prepare()
	var phase := fposmod(cycles,1.)
	var other := fposmod(phase+.5,1.)
	var walk_hip := -72.5-5.5*pow(sin(TAU*phase),2.)
	var hip := Vector2(lerpf(-3.,3.5,drive),lerpf(walk_hip,_sample(phase,3)+2.4*drive,smoothstep(.15,.72,drive)))
	hip.y=lerpf(hip.y,-66.5,advance)
	var near_foot := feet[0]
	var far_foot := feet[1]
	var lean := torso_lean(phase,slope,drive)
	var near_pitch := shoe_pitch(phase,drive)*(1.-advance)
	var far_pitch := shoe_pitch(other,drive)*(1.-advance)
	var arm := arm_angles(phase,drive)
	var off_arm := arm_angles(other,drive)
	if runner:
		var step := runner_step(phase)
		var blend := smoothstep(.20,.72,drive)*(1.-advance)
		hip.y = lerpf(hip.y,step.x,blend)
		lean = lerp_angle(lean,step.y-slope*.78,blend)
		var far_foot_lead := far_foot.x-near_foot.x
		arm = arm.lerp(_running_arm(far_foot_lead),blend)
		off_arm = off_arm.lerp(_running_arm(-far_foot_lead),blend)
	var in_flight := 0.
	if air>=0.:
		in_flight = leap_weight(air)
		var body_key := leap_key(air,LEAP_BODY)
		near_pitch=lerpf(near_pitch,body_key.z,in_flight)
		far_pitch=lerpf(far_pitch,body_key.w,in_flight)
		hip.y=lerpf(hip.y,body_key.x,in_flight)
		lean=lerp_angle(lean,body_key.y,in_flight)
		if not runner:
			var arms := leap_key(air,LEAP_ARMS)
			arm=arm.lerp(Vector2(arms.x,arms.y),in_flight)
			off_arm=off_arm.lerp(Vector2(arms.z,arms.w),in_flight)
	var running_brace := 0.
	if running_sweep>0.:
		var near_support := (1.-smoothstep(STANCE*.62,STANCE,phase))*smoothstep(0.,.045,phase)
		var far_support := (1.-smoothstep(STANCE*.62,STANCE,other))*smoothstep(0.,.045,other)
		var support_weight := (1.-in_flight)*running_sweep
		running_brace = (near_support-far_support)*support_weight
		hip.x += clampf(near_foot.x,-22.,22.)*near_support*support_weight*.22
		hip.x += clampf(far_foot.x,-22.,22.)*far_support*support_weight*.22
		hip.y += 3.*(near_support+far_support)*support_weight
	var planted := drill != Drill.NONE
	if planted:
		near_pitch = 0.
		far_pitch = 0.
		hip = Vector2(-3.,-77.+.7*sin(TAU*phase))
		lean = .055
		arm = Vector2(-.35,.60)
		off_arm = Vector2(.26,.46)
	var cut_lean := deg_to_rad(cut.w)*(.62 if planted else 1.)
	lean = lerp_angle(lean,cut_lean,weight*(.45 if runner else 1.))
	var pressure := sin(TAU*(phase*2.-.12))
	lean=lerp_angle(lean,.39+.035*pressure,push)
	# Recoil travels through the planted pelvis and rib cage. Both shoes keep
	# their current contacts in the air and on slopes until the defeat kneel.
	hip += Vector2(-10.,7.)*recoil
	lean = lerpf(lean,-.20,recoil)-action.y
	hip.y -= action.x*108.
	hip.x += action.z*9.+104.*action.w*(1.-.43*in_flight)
	hip = hip.lerp(Vector2(-9.,-37.),kneel)
	near_foot = near_foot.lerp(Vector2(24.,0.),kneel)
	far_foot = far_foot.lerp(Vector2(-48.,-2.),kneel)
	near_pitch = lerpf(near_pitch,0.,kneel)
	far_pitch = lerpf(far_pitch,.55,kneel)
	lean = lerpf(lean,.49,kneel)
	hip += Vector2(turn*4.5,clampf((cut.w-20.)*.13,-3.5,5.))*weight
	var sprint := smoothstep(.15,.72,drive)
	var body := _placed(HIP,hip,lean,Vector2(.37,lerpf(.35,.415,sprint)))
	var shoulder := body*SHOULDER
	var shoulder_swing := Vector2(lerpf(1.6,7.,sprint),-1.8*sprint)*cos(TAU*(phase-.34))*(1.-in_flight)
	var neck := body*NECK
	var far := tint*Color(.68,.70,.68)
	canvas.draw_set_transform(Vector2.ZERO,slope)
	off_arm=off_arm.lerp(Vector2(-turn*.83,-turn*.37),maxf(0.,weight-running_sweep))+Vector2(-.44,-.20)*action.z
	off_arm=off_arm.lerp(Vector2(-.40+.22*running_brace,.48-.18*running_brace),running_sweep*.65)
	off_arm=off_arm.lerp(Vector2(.67+.05*pressure,1.53),push)
	off_arm=off_arm.lerp(Vector2(-.43,.60),recoil).lerp(Vector2(.27,.42),kneel)
	arm = Vector2(lerp_angle(arm.x,deg_to_rad(cut.x),weight),lerp_angle(arm.y,deg_to_rad(cut.y),weight))
	arm=arm.lerp(Vector2(.85+.05*pressure,1.42-.08*pressure),push)
	arm=arm.lerp(Vector2(.36,1.32),recoil).lerp(Vector2(.47,.72),kneel)
	var lead := shoulder+shoulder_swing*(1.-weight)
	var support := shoulder+Vector2(2.,1.)-shoulder_swing
	var blade_angle := lerp_angle(deg_to_rad(cut.z),-.76,guard)
	if drill == Drill.CUT:
		blade_angle = lerpf(.46,wrapf(deg_to_rad(cut.z),-PI,PI),weight)
	var blade_axis := Vector2.RIGHT.rotated(blade_angle)
	if drill == Drill.LEAF:
		# The near elbow folds back to the sash; the far palm meets the leaf.
		lead += Vector2(-6.,2.)
		support += Vector2(4.,0.)
		arm = Vector2(-.42,.42).lerp(Vector2(-.60,1.32),guard)
		off_arm = Vector2(.32,.44).lerp(Vector2(1.07+.19*impact,1.95+.09*impact),guard)
	elif guard>.002:
		arm=arm.lerp(Vector2(.87,1.76+.07*pressure),guard)
		var palm := lead+Vector2.DOWN.rotated(-arm.x)*28.+Vector2.DOWN.rotated(-arm.y)*24.
		off_arm=off_arm.lerp(_arm_to(support,palm-blade_axis*11.),guard)
	_arm(canvas,support,off_arm,far,guard if drill == Drill.LEAF else -1.)
	_leg(canvas,hip+Vector2(1.,0.),far_foot,far_pitch,far,planted)
	_leg(canvas,hip,near_foot,near_pitch,tint,planted)
	var belt := Vector2(230,250)
	var hem_angle := lean*lerpf(1.,.32,sprint)+.06+.08*sin(phase*TAU*2.-.7)*(1.-in_flight)
	if air>=0.: hem_angle-=.23*sin(TAU*clampf(air-.10,0.,1.))*in_flight
	var hem := _placed(belt,body*belt,hem_angle,Vector2(.39,.35))
	canvas.draw_mesh(pieces["hem"],PAINT,hem,tint)
	canvas.draw_mesh(pieces["coat"],PAINT,body,tint)
	var hand_size := Vector2(.29,.39) if drill == Drill.LEAF else HAND_SIZE
	var hand := _arm(canvas,lead,arm,tint,-1.,hand_size)
	var blade_size := 1. if drill == Drill.CUT else weight
	if blade_size>.005 and drill != Drill.LEAF:
		# A blade sampled from the keyed horizontal cut follows the actual leading hand.
		if guard>.002: canvas.draw_line(hand-blade_axis*14.*guard,hand,Color("#4b3b32")*tint,3.5,true)
		if drill == Drill.CUT:
			var clearance := clampf((-5.-hand.y)/69.,0.,1.)
			if sin(blade_angle) > clearance:
				blade_angle = asin(clearance) if cos(blade_angle) >= 0. else PI-asin(clearance)
		canvas.draw_set_transform(hand.rotated(slope),slope+blade_angle)
		var blade_height := 16. if drill == Drill.CUT else 21.
		canvas.draw_texture_rect_region(BLADE_SHEET,Rect2(0,-blade_height*.57*blade_size,69*blade_size,blade_height*blade_size),BLADE_REGION,tint)
		canvas.draw_set_transform(Vector2.ZERO,slope)
	canvas.draw_mesh(pieces["scarf"],PAINT,_placed(NECK,neck,.03+.11*drive+.055*sin(TAU*(phase*2.-.18))*(1.-in_flight),Vector2(.41,.37)),tint*Color(.75,.81,.76))
	var look_back := maxf(0.,-turn)*weight
	var head := _placed(NECK,neck,.06+.12*drive+.018*cos(phase*TAU*2.)-slope*.8-.17*look_back,Vector2(.286-.03*look_back,.34))
	canvas.draw_mesh(pieces["head"],PAINT,head,tint)
	canvas.draw_set_transform(Vector2.ZERO)
