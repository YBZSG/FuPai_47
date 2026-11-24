class_name InkRun
extends RefCounted

## Authored sole positions in logical pixels at the reference stride length.
## Player maps each mark to the actual distance travelled in a musical cycle.
const CYCLE := 264.0
const STANCE := .22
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

static func _leg(canvas: CanvasItem, hip: Vector2, phase: float, contact: Vector2, drive: float, col: Color) -> void:
	var pitch := shoe_pitch(phase,drive)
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
	"left":[Vector4(82,138,-24,30),Vector4(49,178,-84,13),Vector4(-82,-95,-173,-9),Vector4(-73,-52,-211,-14)],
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
	return lerpf(-.075,.63+.13*extension,smoothstep(.04,.87,drive))+.023*cos(phase*TAU*2.)-slope*.78

static func paint(canvas: CanvasItem, cycles: float, slope: float, tint: Color, drive: float, feet: PackedVector2Array,
		cut: Vector4 = Vector4.ZERO, weight: float = 0., turn: float = 0., air: float = -1.) -> void:
	if pieces.is_empty(): _prepare()
	var phase := fposmod(cycles,1.)
	if air>=0.:
		var suspend := smoothstep(0.,.21,air)*(1.-smoothstep(.79,1.,air))
		var jump_pose := lerpf(.30,.74,air)
		phase = fposmod(phase+wrapf(jump_pose-phase,-.5,.5)*suspend,1.)
	var other := fposmod(phase+.5,1.)
	var walk_hip := -72.5-5.5*pow(sin(TAU*phase),2.)
	var hip := Vector2(lerpf(-3.,3.5,drive),lerpf(walk_hip,_sample(phase,3)+2.4*drive,smoothstep(.15,.72,drive)))
	var near_foot := feet[0]
	var far_foot := feet[1]
	var lean := torso_lean(phase,slope,drive)
	if air>=0.:
		# The legs fold after takeoff, then reach for the next branch only on descent.
		var rise := smoothstep(.02,.34,air)
		var descent := smoothstep(.52,.96,air)
		var lift := rise*(1.-descent)
		near_foot = near_foot.lerp(Vector2(lerpf(-4.,43.,descent),-37.+31.*descent),sin(PI*air))
		far_foot = far_foot.lerp(Vector2(-49.+30.*descent,-43.+33.*descent),sin(PI*air))
		hip.y -= 6.*lift
		lean -= .18*rise*(1.-descent)
	lean = lerp_angle(lean,deg_to_rad(cut.w),weight)
	hip += Vector2(turn*4.5,clampf((cut.w-20.)*.13,-3.5,5.))*weight
	var sprint := smoothstep(.15,.72,drive)
	var body := _placed(HIP,hip,lean,Vector2(.37,lerpf(.35,.415,sprint)))
	var shoulder := body*SHOULDER
	var shoulder_swing := Vector2(lerpf(1.6,7.,sprint),-1.8*sprint)*cos(TAU*(phase-.34))
	var neck := body*NECK
	var far := tint*Color(.68,.70,.68)
	canvas.draw_set_transform(Vector2.ZERO,slope)
	var off_arm := arm_angles(other,drive).lerp(Vector2(-turn*.83,-turn*.37),weight)
	_arm(canvas,shoulder+Vector2(2.,1.)-shoulder_swing,off_arm,far)
	_leg(canvas,hip+Vector2(1.,0.),other,far_foot,drive,far)
	_leg(canvas,hip,phase,near_foot,drive,tint)
	var belt := Vector2(230,250)
	var hem_angle := lean*lerpf(1.,.32,sprint)+.06+.08*sin(phase*TAU*2.-.7)
	var hem := _placed(belt,body*belt,hem_angle,Vector2(.39,.35))
	canvas.draw_mesh(pieces["hem"],PAINT,hem,tint)
	canvas.draw_mesh(pieces["coat"],PAINT,body,tint)
	var arm := arm_angles(phase,drive)
	arm = Vector2(lerp_angle(arm.x,deg_to_rad(cut.x),weight),lerp_angle(arm.y,deg_to_rad(cut.y),weight))
	var hand := _arm(canvas,shoulder+shoulder_swing*(1.-weight),arm,tint)
	if weight>.005:
		# A blade sampled from the keyed horizontal cut follows the actual leading hand.
		canvas.draw_set_transform(hand.rotated(slope),slope+deg_to_rad(cut.z))
		canvas.draw_texture_rect_region(BLADE_SHEET,Rect2(0,-12*weight,69*weight,21*weight),BLADE_REGION,tint)
		canvas.draw_set_transform(Vector2.ZERO,slope)
	canvas.draw_mesh(pieces["scarf"],PAINT,_placed(NECK,neck,.03+.11*drive+.055*sin(TAU*(phase*2.-.18)),Vector2(.41,.37)),tint)
	canvas.draw_mesh(pieces["head"],PAINT,_placed(NECK,neck,.06+.12*drive+.018*cos(phase*TAU*2.)-slope*.8,Vector2(.40*(-1. if turn*weight<-.55 else 1.),.38)),tint)
	canvas.draw_set_transform(Vector2.ZERO)
