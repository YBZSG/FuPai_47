class_name InkRun
extends RefCounted

## Authored sole positions in logical pixels at the reference stride length.
## Player maps each mark to the actual distance travelled in a musical cycle.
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
const PAINT := preload("res://assets/art/traveler_stride.png")
const PATCHES := preload("res://assets/art/traveler_run_parts.json")
# Sixteen evenly spaced poses. Columns are toe x/y, shoe pitch (radians),
# pelvis y, upper arm and forearm angle away from vertical (degrees).
const CYCLE_DATA := preload("res://assets/art/traveler_run_cycle.json")
static var pieces: Dictionary[String,ArrayMesh] = {}

static func _prepare() -> void:
	for key: String in PATCHES.data:
		var polygon := PackedVector2Array()
		var uv := PackedVector2Array()
		for point: Array in PATCHES.data[key]:
			var v := Vector2(point[0],point[1])
			polygon.append(v)
			uv.append(v/PAINT.get_size())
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

static func _leg(canvas: CanvasItem, hip: Vector2, contact: Vector2, pitch: float, col: Color) -> void:
	# Below neutral the boot rolls on the heel, then the forefoot takes its weight.
	var toe := contact+Vector2(22.,0.).rotated(minf(0.,pitch))-Vector2(22.,0.)
	var shoe_scale := Vector2(.40,.40)
	var ankle := toe-((TOE-ANKLE)*shoe_scale).rotated(pitch)
	var delta := ankle-hip
	var d := clampf(delta.length(),.1,78.9)
	var along := (40.4*40.4-38.5*38.5+d*d)/(2.*d)
	var knee := hip+delta.normalized()*along+Vector2(delta.y,-delta.x).normalized()*sqrt(maxf(0.,40.4*40.4-along*along))
	_limb(canvas,"thigh",HIP,KNEE,hip,knee,.37,col)
	_limb(canvas,"shin",KNEE,ANKLE,knee,ankle,.38,col)
	canvas.draw_mesh(pieces["shoe"],PAINT,_placed(ANKLE,ankle,pitch,shoe_scale),col)

static func arm_angles(phase: float, drive: float) -> Vector2:
	var swing := .5+.5*cos(TAU*(phase-.38))
	var walk := Vector2(lerpf(-27.,23.,swing),lerpf(-8.,54.,swing))
	var run := Vector2(_sample(phase,4),_sample(phase,5))
	var angles := walk.lerp(run,smoothstep(.15,.72,drive))
	return Vector2(deg_to_rad(angles.x),deg_to_rad(angles.y))

static func _arm(canvas: CanvasItem, shoulder: Vector2, angles: Vector2, color: Color) -> Vector2:
	var elbow := shoulder+Vector2.DOWN.rotated(-angles.x)*28.
	var hand := elbow+Vector2.DOWN.rotated(-angles.y)*24.
	_limb(canvas,"sleeve",SHOULDER,ELBOW,shoulder,elbow,.39,color)
	var wrist := elbow.lerp(hand,.68)
	_limb(canvas,"forearm",ELBOW,WRIST,elbow,wrist,.40,color)
	var gesture := lerp_angle((hand-elbow).angle(),.32,smoothstep(.85,1.85,angles.y)*.75)
	canvas.draw_mesh(pieces["hand"],PAINT,_placed(Vector2(313,232),wrist,gesture,Vector2(.235,.29)),color)
	return hand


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


static func torso_lean(phase: float,slope: float,drive: float) -> float:
	var extension := .5+.5*cos((phase-.345)*TAU*2.)
	return lerpf(-.035,.43+.065*extension,smoothstep(.04,.87,drive))+.015*cos(phase*TAU*2.)-slope*.78

static func paint(canvas: CanvasItem, cycles: float, slope: float, tint: Color, drive: float, feet: PackedVector2Array,
		cut: Vector4 = Vector4.ZERO, weight: float = 0., turn: float = 0., air: float = -1., advance: float = 0., push: float = 0.,
		recoil: float = 0., kneel: float = 0.) -> void:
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
	var in_flight := 0.
	if air>=0.:
		# Blend limb positions, not the wrapped running clock. The trailing heel
		# leaves later and the leading sole unfolds before weight returns to it.
		in_flight = smoothstep(.04,.21,air)*(1.-smoothstep(.85,1.,air))
		var tuck := sin(PI*smoothstep(.04,.91,air))
		var reach := smoothstep(.43,.88,air)
		var trail := sin(PI*smoothstep(.12,.99,air))
		var gather := smoothstep(0.,.045,air)*(1.-smoothstep(.045,.15,air))
		var absorb := smoothstep(.86,.95,air)*(1.-smoothstep(.95,1.,air))
		near_foot=near_foot.lerp(Vector2(10.+15.*tuck+24.*reach,-7.-24.*tuck+5.*reach),in_flight)
		far_foot=far_foot.lerp(Vector2(-31.+19.*reach+5.*trail,-7.-28.*trail),in_flight)
		near_pitch=lerpf(near_pitch,.17*tuck-.19*reach,in_flight)
		far_pitch=lerpf(far_pitch,.13+.26*trail-.12*reach,in_flight)
		hip.y=lerpf(hip.y,-71.-4.*tuck+3.*reach,in_flight)+8.*gather+11.*absorb
		lean=lerp_angle(lean,.22+.13*tuck-.10*reach,in_flight)+.06*gather+.09*absorb
		arm=arm.lerp(Vector2(-.30+.49*reach,.34+.29*reach),in_flight)
		off_arm=off_arm.lerp(Vector2(.41-.54*reach,.81-.39*reach),in_flight)
	lean = lerp_angle(lean,deg_to_rad(cut.w),weight)
	var pressure := sin(TAU*(phase*2.-.12))
	lean=lerp_angle(lean,.39+.035*pressure,push)
	# Recoil travels through the planted pelvis and rib cage. Both shoes keep
	# their current contacts in the air and on slopes until the defeat kneel.
	hip += Vector2(-10.,7.)*recoil
	lean = lerpf(lean,-.20,recoil)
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
	off_arm=off_arm.lerp(Vector2(-turn*.83,-turn*.37),weight)
	off_arm=off_arm.lerp(Vector2(.67+.05*pressure,1.53),push)
	off_arm=off_arm.lerp(Vector2(-.43,.60),recoil).lerp(Vector2(.27,.42),kneel)
	_arm(canvas,shoulder+Vector2(2.,1.)-shoulder_swing,off_arm,far)
	_leg(canvas,hip+Vector2(1.,0.),far_foot,far_pitch,far)
	_leg(canvas,hip,near_foot,near_pitch,tint)
	var belt := Vector2(230,250)
	var hem_angle := lean*lerpf(1.,.32,sprint)+.06+.08*sin(phase*TAU*2.-.7)*(1.-in_flight)
	var hem := _placed(belt,body*belt,hem_angle,Vector2(.39,.35))
	canvas.draw_mesh(pieces["hem"],PAINT,hem,tint)
	canvas.draw_mesh(pieces["coat"],PAINT,body,tint)
	arm = Vector2(lerp_angle(arm.x,deg_to_rad(cut.x),weight),lerp_angle(arm.y,deg_to_rad(cut.y),weight))
	arm=arm.lerp(Vector2(.85+.05*pressure,1.42-.08*pressure),push)
	arm=arm.lerp(Vector2(.36,1.32),recoil).lerp(Vector2(.47,.72),kneel)
	var hand := _arm(canvas,shoulder+shoulder_swing*(1.-weight),arm,tint)
	if weight>.005:
		# A blade sampled from the keyed horizontal cut follows the actual leading hand.
		canvas.draw_set_transform(hand.rotated(slope),slope+deg_to_rad(cut.z))
		canvas.draw_texture_rect_region(BLADE_SHEET,Rect2(0,-12*weight,69*weight,21*weight),BLADE_REGION,tint)
		canvas.draw_set_transform(Vector2.ZERO,slope)
	canvas.draw_mesh(pieces["scarf"],PAINT,_placed(NECK,neck,.03+.11*drive+.055*sin(TAU*(phase*2.-.18))*(1.-in_flight),Vector2(.41,.37)),tint)
	var look_back := maxf(0.,-turn)*weight
	canvas.draw_mesh(pieces["head"],PAINT,_placed(NECK,neck,.06+.12*drive+.018*cos(phase*TAU*2.)-slope*.8-.17*look_back,Vector2(.40-.045*look_back,.38)),tint)
	canvas.draw_set_transform(Vector2.ZERO)
