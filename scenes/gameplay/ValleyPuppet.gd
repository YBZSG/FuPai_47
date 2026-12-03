class_name ValleyPuppet
extends RefCounted

## 一张原画的墨线随关节连续变形。骨骼权重沿相连的颜料分配，鞋底可单独钉住。
const ART := preload("res://assets/art/valley_enemy_parts.png")
const RIGS := preload("res://assets/art/valley_enemy_rigs.json")
const ARROW_LENGTH := 165.
const SAGE_STRIDE := 360. # One complete retreat cycle in the painting's pixels.
const FAN_REST_ANGLE := -.66
const FAN_RADIUS := 92. # Painted pixels from the hinge to the rim.
const NAMES := ["hip","chest","head","ribbon","sleeve","grip","elbow","hand","hem","knee_l","foot_l","knee_r","foot_r"]
enum { HIP,CHEST,HEAD,RIBBON,SLEEVE,GRIP,ELBOW,HAND,HEM,KNEE_L,FOOT_L,KNEE_R,FOOT_R }

var anchor := PackedVector2Array()
var bones: Array[Transform2D] = []
var rest := PackedVector2Array()
var vertices := PackedVector2Array()
var uv := PackedVector2Array()
var triangles: PackedInt32Array
var influences: Array[Vector3i] = []
var weights: Array[Vector3] = []
var form_name: StringName
var atlas: Texture2D
var fan_open := .7
var fan_turn := 0.
var fan_radius := FAN_RADIUS
var bow_draw := 0.
var arrow_ready := false
var bow_pitch := 0.
var string_nock := Vector2.ZERO
var arrow_tail := Vector2.ZERO
var arrow_tip := Vector2.ZERO
var sole_heights := Vector2.ZERO

func _init(form: StringName, painted: Texture2D = ART, rigs: JSON = RIGS, cell_origin: Vector2 = Vector2.ZERO) -> void:
	form_name = form
	atlas = painted
	if painted==ART:
		cell_origin.x = 362.*float({"archer":0,"sage":1,"salute":3}[form])
	var rig: Dictionary = rigs.data[form]
	for key: String in NAMES:
		var p: Array = rig["joints"][key]
		anchor.append(Vector2(p[0],p[1]))
		bones.append(Transform2D.IDENTITY)
	for v: Array in rig["vertices"]:
		var p := Vector2(v[0],v[1])
		rest.append(p)
		uv.append((p+cell_origin)/atlas.get_size())
		influences.append(Vector3i(int(v[2]),int(v[3]),int(v[4])))
		weights.append(Vector3(float(v[5]),float(v[6]),1.-float(v[5])-float(v[6])))
	vertices.resize(rest.size())
	triangles = PackedInt32Array(rig["triangles"])

func joint(i: int, shift: Vector2, angle: float = 0.) -> void:
	var t := Transform2D(angle,Vector2.ZERO)
	t.origin = anchor[i]+shift-t.basis_xform(anchor[i])
	bones[i] = t

func draw(canvas: CanvasItem, frame: Transform2D, tint: Color) -> void:
	for i in rest.size():
		var ids := influences[i]
		var w := weights[i]
		var p := rest[i]
		vertices[i] = (bones[ids.x]*p)*w.x+(bones[ids.y]*p)*w.y+(bones[ids.z]*p)*w.z
	if form_name==&"sage": _draw_fan(canvas,frame,tint)
	elif form_name==&"archer": _draw_bow(canvas,frame,tint)
	canvas.draw_set_transform_matrix(frame)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),triangles,vertices,PackedColorArray([tint]),uv,
		PackedInt32Array(),PackedFloat32Array(),atlas.get_rid())
	canvas.draw_set_transform(Vector2.ZERO)

func _draw_fan(canvas: CanvasItem, frame: Transform2D, tint: Color) -> void:
	var hand := bones[GRIP]*anchor[GRIP]
	canvas.draw_set_transform_matrix(frame*Transform2D(fan_turn+FAN_REST_ANGLE,hand))
	# The painting opens straight up. Only the on-screen ribs fold and turn.
	var pin := Vector2(724+181,200)
	var points := PackedVector2Array([Vector2.ZERO])
	var texcoords := PackedVector2Array([pin/ART.get_size()])
	var indices := PackedInt32Array()
	for i in 19:
		var angle := lerpf(-PI,0.,float(i)/18.)
		var folded := -PI*.5+(angle+PI*.5)*fan_open
		points.append(Vector2.from_angle(folded)*fan_radius)
		texcoords.append((pin+Vector2.from_angle(angle)*115.)/ART.get_size())
		if i>0: indices.append_array(PackedInt32Array([0,i,i+1]))
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),indices,points,
		PackedColorArray([tint]),texcoords,PackedInt32Array(),PackedFloat32Array(),ART.get_rid())

func _draw_bow(canvas: CanvasItem, frame: Transform2D, tint: Color) -> void:
	var bow := bones[GRIP]*anchor[GRIP]
	canvas.draw_set_transform_matrix(frame*Transform2D(bow_pitch,bow))
	var ink := Color("#3c3029",tint.a)
	var pull := bow_draw
	for side: float in [-1.,1.]:
		var end := Vector2(18.+18.*pull,(94.-12.*pull)*side)
		var points := PackedVector2Array()
		for j in 12:
			var t := j/11.
			points.append(Vector2.ZERO.bezier_interpolate(Vector2(-16,37*side),Vector2(-10,69*side),end,t))
		canvas.draw_polyline(points,ink,4.2,true)
		canvas.draw_line(end,string_nock,Color("#50413a",tint.a*.91),1.6,true)
	if arrow_ready:
		canvas.draw_set_transform_matrix(frame)
		var axis := arrow_tail.direction_to(arrow_tip)
		var shoulder := arrow_tip-axis*11.
		canvas.draw_line(arrow_tail,shoulder,ink,2.8,true)
		canvas.draw_colored_polygon(PackedVector2Array([arrow_tip,shoulder+axis.orthogonal()*3.5,
			shoulder-axis.orthogonal()*3.5]),ink)

func archer_pose(ms: float, pull: float, release: float, receive: float, hurt: float, side: float, fall_phase := 0.) -> void:
	var breath := sin(ms*.006)
	var hip := Vector2(-10.*pull+22.*hurt*side+2.8*breath*(1.-pull),4.*pull+12.*receive+7.*hurt)
	var airborne := sin(PI*fall_phase)
	var reaching := smoothstep(.44,.87,fall_phase)
	var load := smoothstep(.83,1.,fall_phase)*hurt
	hip+=Vector2(side*(5.*airborne+8.*load),17.*load)
	var chest := hip+Vector2(-7.*pull+18.*hurt*side-8.*receive,2.3*breath+3.*receive)
	var head := chest+Vector2(8.*hurt*side,-4.*pull)
	var grip_shift := chest+Vector2(24.-28.*pull,27.-30.*pull+9.*receive+16.*hurt)
	var hand_shift := chest+Vector2(-18.*(1.-pull)+21.*release,12.*(1.-pull)+4.*release+11.*hurt)
	joint(HIP,hip)
	joint(CHEST,chest,.05*pull+.15*side*hurt)
	joint(HEAD,head,.045*pull+.20*side*hurt)
	joint(RIBBON,head+Vector2(4.*breath,8.*sin(ms*.01)+16.*hurt),.12*release)
	joint(SLEEVE,chest.lerp(grip_shift,.55),-.13+.20*pull)
	joint(GRIP,grip_shift,.20*pull)
	joint(ELBOW,chest+Vector2(-13.+7.*pull+18.*release,9.-16.*pull),-.12*pull)
	joint(HAND,hand_shift,-.35*pull+.33*release)
	joint(HEM,hip+Vector2(5.*breath-(15.*hurt+8.*airborne)*side,3.*sin(ms*.009)-12.*airborne),.05*breath)
	var lead := Vector2(side*lerpf(4.,27.,reaching),lerpf(-30.,-3.,reaching))*airborne
	var rear := Vector2(-side*17.,-39.)*airborne
	joint(KNEE_L,hip*.48+Vector2(-11.,-2.)*receive+Vector2(-6.,1.)*pull+Vector2.DOWN*sole_heights.x*.57+lead*.65)
	joint(KNEE_R,hip*.43+Vector2(12.,4.)*hurt+Vector2(5.,-3.)*release+Vector2.DOWN*sole_heights.y*.57+rear*.69)
	joint(FOOT_L,Vector2.DOWN*sole_heights.x+lead,-lerpf(.37,.06,reaching)*airborne)
	joint(FOOT_R,Vector2.DOWN*sole_heights.y+Vector2(7.,-6.)*hurt+rear,.55*airborne)
	bow_draw = pull
	bow_pitch = -.16+.13*pull-.30*hurt
	var bow_frame := Transform2D(bow_pitch,anchor[GRIP]+grip_shift)
	var fingers := bow_frame.affine_inverse()*(anchor[HAND]+hand_shift)
	string_nock = Vector2(18.,-3.).lerp(fingers,smoothstep(.025,.25,pull))
	arrow_tail = bow_frame*string_nock
	arrow_tip = arrow_tail+arrow_tail.direction_to(bow_frame*Vector2(0,-5))*ARROW_LENGTH

# The scholar retreats facing his opponent. His left shoe pushes off and the
# right reaches back for the next branch before the skirt and sleeves settle.
const SAGE_SHOES: Array[Vector4] = [
	Vector4(8,0,-7,-3), Vector4(6,0,-15,-22), Vector4(4,0,-14,-58),
	Vector4(17,-53,-8,-83), Vector4(44,-87,-9,-61), Vector4(35,-75,23,-30),
	Vector4(23,-49,26,-10), Vector4(19,-39,21,0), Vector4(17,-15,5,0), Vector4(4,0,-8,0)]
const SAGE_BODY: Array[Vector4] = [
	Vector4(0,0,0,0), Vector4(-4,30,-.13,9), Vector4(4,-4,.10,-2),
	Vector4(10,-8,.12,-21), Vector4(11,-10,.08,-52), Vector4(5,-7,-.035,-56),
	Vector4(2,-5,-.09,-46), Vector4(4,0,-.08,-39), Vector4(14,39,-.16,-26), Vector4(2,4,0,0)]

func sage_pose(ms: float, step: float, route_phase: float, prep: float, cast: float, recoil: float, bow: float, low_sweep: float, planted := Vector4.ZERO) -> void:
	fan_radius = FAN_RADIUS
	var wind := sin(ms*.008)
	var flight := clampf((route_phase-.08)/.84,0.,1.)
	var leap := InkRun.leap_weight(route_phase)
	var shoes := InkRun.leap_key(route_phase,SAGE_SHOES) if leap>0. else Vector4.ZERO
	var body := InkRun.leap_key(route_phase,SAGE_BODY)*leap if leap>0. else Vector4.ZERO
	var opened := sin(PI*flight)
	var passing := sin(TAU*flight)*leap
	var counter := sin(TAU*step)*(1.-leap)
	var feet := PackedVector2Array()
	# A short planted step lets the second foot pass under the long robe.
	# Match the ground speed at both ends of the swing to keep the sole still.
	var stance := .24
	for i in 2:
		var phase := fposmod(step+i*.5,1.)
		var swing := clampf((phase-stance)/(1.-stance),0.,1.)
		var x := (stance*.5-phase)*SAGE_STRIDE
		if phase>stance:
			var lift_off := swing*(1.-smoothstep(0.,.11,swing))
			var set_down := (1.-swing)*smoothstep(.89,1.,swing)
			x=SAGE_STRIDE*(stance*(smoothstep(0.,1.,swing)-.5)+(1.-stance)*(set_down-lift_off))
		var retreat := Vector2(shoes.x,shoes.y) if i==0 else Vector2(shoes.z,shoes.w)
		var lock := smoothstep(0.,.043,route_phase)*(1.-smoothstep(.08,.14,route_phase)) if i==0 else smoothstep(.86,.92,route_phase)*(1.-smoothstep(.969,1.,route_phase))
		retreat.x=lerpf(retreat.x,planted.x+4. if i==0 else planted.y+21.,lock)
		retreat.y=minf(0.,retreat.y)+lock*(planted.z if i==0 else planted.w)
		var foot := Vector2(x,-23.*pow(sin(PI*swing),1.4)).lerp(retreat,leap)
		feet.append(foot)
	var hip := Vector2(-8.*prep+12.*cast+12.*recoil+3.*counter+body.x,4.*cos(TAU*step*2.)*(1.-leap)+8.*prep+body.y+10.*bow)
	var chest := hip+Vector2(8.*prep-20.*cast+23.*recoil-18.*bow+50.*body.z+4.*counter,1.5*wind+8.*recoil+17.*bow)
	var head := chest+Vector2(-7.*cast+10.*recoil-18.*bow-3.*passing-2.*counter,4.*prep+14.*bow)
	var carried := (1.-maxf(prep,cast))*(1.-bow)
	var palm := chest+Vector2(-5.+13.*prep-30.*cast+10.*recoil+9.*bow,7.+10.*prep+lerpf(-16.,27.,low_sweep)*cast+12.*recoil+40.*bow+5.*passing)
	palm+=Vector2(5.,20.)*carried+Vector2(-27.*opened,-23.*passing-19.*opened)
	var back := chest+Vector2(-10.-10.*prep+12.*cast-23.*bow+34.*opened,4.*wind+8.*prep-12.*cast-32.*opened+8.*passing)
	joint(HIP,hip)
	joint(CHEST,chest,-.08*prep-.11*cast+.17*recoil-.22*bow+body.z+.025*counter)
	joint(HEAD,head,-.05*cast+.19*recoil-.62*bow)
	joint(RIBBON,head+Vector2(3.*wind-12.*opened,5.*sin(ms*.009-.8)+.31*body.w),.06*wind+.12*recoil)
	joint(SLEEVE,chest.lerp(palm,.60)+Vector2(-7.*cast,9.*prep),-.18*prep-.16*cast+.06*passing)
	joint(GRIP,palm,.17*prep-.25*cast)
	joint(ELBOW,chest.lerp(back,.60),-.20*opened)
	joint(HAND,back,-.13*cast+.16*recoil)
	joint(HEM,hip+Vector2(3.*wind+.58*body.w+9.*cast,3.*sin(ms*.008-.7)+body.w-.36*body.y),.024*wind+.0040*body.w)
	joint(KNEE_L,hip*.40+feet[0]*.57+Vector2(-29.*opened-.54*maxf(0.,body.y),-23.*opened))
	joint(KNEE_R,hip*.40+feet[1]*.56+Vector2(-17.*opened-.43*maxf(0.,body.y),-28.*opened))
	joint(FOOT_L,feet[0],-.60*opened)
	joint(FOOT_R,feet[1],.32*opened*(1.-smoothstep(.52,.91,flight)))
	fan_open = clampf(.54+.42*prep+.37*cast-.31*recoil-.46*bow,.09,1.)
	fan_turn = -.15+.13*carried+.38*prep+lerpf(-.79,-1.33,low_sweep)*cast+.40*recoil+.58*bow+.10*passing+.025*counter
