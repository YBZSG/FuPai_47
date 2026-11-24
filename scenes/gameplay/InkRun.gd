class_name InkRun
extends RefCounted

## Distances are logical pixels along the ground. During stance the sole travels
## back exactly as far as the runner moves forward.
const CYCLE := 204.0
const STANCE := 24./88.
const HIP := Vector2(235,278)
const SHOULDER := Vector2(249,177)
const ELBOW := Vector2(167,237)
const HAND := Vector2(140,284)
const KNEE := Vector2(296,331)
const ANKLE := Vector2(312,402)
const TOE := Vector2(352,417)
const NECK := Vector2(256,156)
const PAINT := preload("res://assets/art/traveler_stride.png")
const PATCHES := preload("res://assets/art/traveler_run_parts.json")
# CMU 09_01, one right-foot cycle. Columns are toe x/y, pitch, pelvis y,
# shoulder-to-elbow x/y and elbow-to-wrist x/y in side-view pixels.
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
	return lerpf(frames[i][channel],frames[(i+1)%frames.size()][channel],pos-i)

static func sole(phase: float) -> Vector2:
	var plant := _sample(0.,0)-CYCLE*phase
	if phase <= STANCE: return Vector2(plant,0)
	var toe := Vector2(_sample(phase,0),_sample(phase,1))
	var release := smoothstep(STANCE,STANCE+.09,phase)
	return Vector2(lerpf(plant,toe.x,release),toe.y*release)

static func _leg(canvas: CanvasItem, hip: Vector2, phase: float, col: Color) -> void:
	var toe := sole(phase)
	var pitch := _sample(phase,2)
	var shoe_scale := Vector2(.40,.40)
	var ankle := toe-((TOE-ANKLE)*shoe_scale).rotated(pitch)
	var delta := ankle-hip
	var d := clampf(delta.length(),.1,75.)
	var along := (39.*39.-36.*36.+d*d)/(2.*d)
	var knee := hip+delta.normalized()*along+Vector2(delta.y,-delta.x).normalized()*sqrt(maxf(0.,39.*39.-along*along))
	_limb(canvas,"thigh",HIP,KNEE,hip,knee,.37,col)
	_limb(canvas,"shin",KNEE,ANKLE,knee,ankle,.38,col)
	canvas.draw_mesh(pieces["shoe"],PAINT,_placed(ANKLE,ankle,pitch,shoe_scale),col)

static func _arm(canvas: CanvasItem, shoulder: Vector2, phase: float, color: Color) -> void:
	var elbow := shoulder+Vector2(_sample(phase,4),_sample(phase,5))
	var hand := elbow+Vector2(_sample(phase,6),_sample(phase,7))
	_limb(canvas,"sleeve",SHOULDER,ELBOW,shoulder,elbow,.40,color)
	_limb(canvas,"arm",ELBOW,HAND,elbow,hand,.48,color)

static func paint(canvas: CanvasItem, cycles: float, slope: float, tint: Color) -> void:
	if pieces.is_empty(): _prepare()
	var phase := fposmod(cycles,1.)
	var other := fposmod(phase+.5,1.)
	var hip := Vector2(-4.,(_sample(phase,3)+_sample(other,3))*.5)
	var lean := .018+.025*cos(phase*TAU*2.)-slope*.72
	var body := _placed(HIP,hip,lean,Vector2(.37,.35))
	var shoulder := body*SHOULDER
	var neck := body*NECK
	var far := tint*Color(.68,.70,.68)
	canvas.draw_set_transform(Vector2.ZERO,slope)
	_arm(canvas,shoulder+Vector2(2.,1.),other,far)
	_leg(canvas,hip+Vector2(1.,0.),other,far)
	_leg(canvas,hip,phase,tint)
	canvas.draw_mesh(pieces["coat"],PAINT,body,tint)
	_arm(canvas,shoulder,phase,tint)
	canvas.draw_mesh(pieces["scarf"],PAINT,_placed(NECK,neck,.02+.055*sin(TAU*(phase*2.-.18)),Vector2(.41,.37)),tint)
	canvas.draw_mesh(pieces["head"],PAINT,_placed(NECK,neck,.018*cos(phase*TAU*2.)-slope*.8,Vector2(.40,.38)),tint)
	canvas.draw_set_transform(Vector2.ZERO)
