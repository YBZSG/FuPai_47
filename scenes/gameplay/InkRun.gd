class_name InkRun
extends RefCounted

## Distances are logical pixels along the ground. During stance the sole travels
## back exactly as far as the runner moves forward.
const CYCLE := 204.0
const STANCE := 0.37
const HIP := Vector2(217,302)
const SHOULDER := Vector2(224,210)
const ELBOW := Vector2(192,275)
const FIST := Vector2(265,259)
const KNEE := Vector2(259,339)
const ANKLE := Vector2(270,376)
const NECK := Vector2(232,195)
const PATCHES := preload("res://assets/art/traveler_run_parts.json")
static var pieces: Dictionary[String,ArrayMesh] = {}

static func _prepare() -> void:
	for key: String in PATCHES.data:
		var polygon := PackedVector2Array()
		var uv := PackedVector2Array()
		for point: Array in PATCHES.data[key]:
			var v := Vector2(point[0],point[1])
			polygon.append(v)
			uv.append(v/Ink.TRAVELER.get_size())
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
	canvas.draw_mesh(pieces[part],Ink.TRAVELER,placement*rotation,col)

static func sole(phase: float) -> Vector2:
	var front := CYCLE*STANCE*.48
	if phase <= STANCE: return Vector2(front-CYCLE*phase,0)
	var t := (phase-STANCE)/(1.-STANCE)
	# Cubic swing leaves and arrives with the ground's relative velocity.
	var start := front-CYCLE*STANCE
	var travel := CYCLE*(1.-STANCE)
	var x := lerpf(start,front,smoothstep(0.,1.,t))-travel*t*(1.-t)*(1.-2.*t)
	var lift := pow(sin(PI*t),1.35)*(27.+7.*sin(TAU*t))
	return Vector2(x,-lift)

static func _leg(canvas: CanvasItem, hip: Vector2, phase: float, col: Color) -> void:
	var toe := sole(phase)
	var swing := clampf((phase-STANCE)/(1.-STANCE),0.,1.)
	var heel := smoothstep(.20,STANCE,phase)*(1.-smoothstep(.30,.77,swing))
	var shoe_angle := .54+.95*heel-.20*sin(PI*swing)
	var size := Vector2(.43,.41)
	var back := ((Vector2(271,399)-ANKLE)*size).rotated(shoe_angle)
	var ball := ((Vector2(293,384)-ANKLE)*size).rotated(shoe_angle)
	var tip := ((Vector2(302,373)-ANKLE)*size).rotated(shoe_angle)
	var ankle := toe-Vector2(lerpf(ball.x,tip.x,heel),maxf(back.y,maxf(ball.y,tip.y)))
	var delta := ankle-hip
	var d := clampf(delta.length(),.1,62.)
	var along := (32.*32.-30.*30.+d*d)/(2.*d)
	var knee := hip + delta.normalized()*along + Vector2(delta.y,-delta.x).normalized()*sqrt(maxf(0.,32.*32.-along*along))
	_limb(canvas,"thigh",Vector2(230,306),KNEE,hip,knee,.41,col)
	_limb(canvas,"shin",KNEE,ANKLE,knee,ankle,.44,col)
	canvas.draw_mesh(pieces["shoe"],Ink.TRAVELER,_placed(ANKLE,ankle,shoe_angle,size),col)

static func _arm(canvas: CanvasItem, at: Vector2, phase: float, color: Color) -> void:
	var pump := cos(TAU*(phase-.04))
	var upper := Vector2(-9.-pump*20.,18.+pump*4.)
	var lower := Vector2(16.-pump*4.,-12.+pump*9.)
	var elbow := at+upper
	_limb(canvas,"sleeve",SHOULDER,ELBOW,at,elbow,.38,color)
	_limb(canvas,"arm",ELBOW,FIST,elbow,elbow+lower,.40,color)

static func paint(canvas: CanvasItem, cycles: float, slope: float, tint: Color) -> void:
	if pieces.is_empty(): _prepare()
	var phase := fposmod(cycles,1.)
	var step := fposmod(phase*2.,1.)
	var load := sin(PI*clampf(step/.71,0.,1.))
	var hip := Vector2(-6.,-50.+4.4*load-2.*sin(PI*clampf((step-.68)/.32,0.,1.)))
	var lean := .47+.055*load-slope*.75
	var body := _placed(HIP,hip,lean,Vector2(.42,.40))
	var shoulder := body*SHOULDER
	var neck := body*NECK
	var far := tint*Color(.73,.75,.71)
	canvas.draw_set_transform(Vector2.ZERO,slope)
	_arm(canvas,shoulder+Vector2(1.,1.),phase+.5,far)
	_leg(canvas,hip+Vector2(-1.,1.),fposmod(phase+.5,1.),far)
	_leg(canvas,hip,phase,tint)
	canvas.draw_mesh(pieces["sheath"],Ink.TRAVELER,_placed(Vector2(181,280),hip+Vector2(-4,-7),.26,Vector2(.50,.40)),tint)
	canvas.draw_mesh(pieces["coat"],Ink.TRAVELER,body,tint)
	_arm(canvas,shoulder,phase,tint)
	var flutter := .05*sin(TAU*(phase*2.-.18))
	canvas.draw_mesh(pieces["scarf"],Ink.TRAVELER,_placed(NECK,neck,.49+flutter,Vector2(.56,.39)),tint)
	canvas.draw_mesh(pieces["head"],Ink.TRAVELER,_placed(NECK,neck, .08+.018*load-slope*.64,Vector2(.405,.405)),tint)
	canvas.draw_set_transform(Vector2.ZERO)
