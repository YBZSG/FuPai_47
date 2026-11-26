class_name ValleyPuppet
extends RefCounted

## 一张原画的墨线随关节连续变形。骨骼权重沿相连的颜料分配，鞋底可单独钉住。
const ART := preload("res://assets/art/valley_enemy_parts.png")
const RIGS := preload("res://assets/art/valley_enemy_rigs.json")
const ARROW_LENGTH := 165.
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
var bow_draw := 0.
var arrow_ready := false
var bow_pitch := 0.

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
	canvas.draw_set_transform_matrix(frame)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),triangles,vertices,PackedColorArray([tint]),uv,
		PackedInt32Array(),PackedFloat32Array(),atlas.get_rid())
	if form_name==&"sage": _draw_fan(canvas,frame,tint)
	elif form_name==&"archer": _draw_bow(canvas,frame,tint)
	canvas.draw_set_transform(Vector2.ZERO)

func _draw_fan(canvas: CanvasItem, frame: Transform2D, tint: Color) -> void:
	var hinge := Vector2(102,125)
	var hand := bones[GRIP]*anchor[GRIP]
	canvas.draw_set_transform_matrix(frame*Transform2D(fan_turn,hand))
	# Warp the actual painted ribs around their metal pin, even mid-recoil.
	for i in 12:
		var a := -3.36+i*.211
		var b := a+.211
		var corners := PackedVector2Array([Vector2.ZERO,Vector2.from_angle(a)*115.,Vector2.from_angle(b)*115.])
		var coords := PackedVector2Array()
		for p in corners: coords.append((hinge+p+Vector2(724,0))/ART.get_size())
		corners[1] = Vector2.from_angle(-1.98+(a+1.98)*fan_open)*115.
		corners[2] = Vector2.from_angle(-1.98+(b+1.98)*fan_open)*115.
		canvas.draw_primitive(corners,PackedColorArray([tint]),coords,ART)

func _draw_bow(canvas: CanvasItem, frame: Transform2D, tint: Color) -> void:
	var bow := bones[GRIP]*anchor[GRIP]
	canvas.draw_set_transform_matrix(frame*Transform2D(bow_pitch,bow))
	var ink := Color("#3c3029",tint.a)
	var pull := bow_draw
	var hand := (bones[HAND]*anchor[HAND]-bow).rotated(-bow_pitch)
	var nock := Vector2(17.,-3.).lerp(hand,pull)
	for side: float in [-1.,1.]:
		var end := Vector2(18.+18.*pull,(94.-12.*pull)*side)
		var points := PackedVector2Array()
		for j in 12:
			var t := j/11.
			points.append(Vector2.ZERO.bezier_interpolate(Vector2(-16,37*side),Vector2(-10,69*side),end,t))
		canvas.draw_polyline(points,ink,4.2,true)
		canvas.draw_line(end,nock,Color("#50413a",tint.a*.91),1.6,true)
	if arrow_ready:
		var tip := nock-Vector2(ARROW_LENGTH,0)
		canvas.draw_line(nock,tip,ink,2.8,true)
		canvas.draw_colored_polygon(PackedVector2Array([tip-Vector2(5,0),tip+Vector2(8,-3.6),tip+Vector2(8,3.6)]),ink)

func archer_pose(ms: float, pull: float, release: float, receive: float, hurt: float, side: float) -> void:
	var breath := sin(ms*.006)
	var hip := Vector2(-7.*pull+19.*hurt*side,3.*pull+7.*receive+4.*hurt)
	var chest := hip+Vector2(-7.*pull+18.*hurt*side-8.*receive,2.3*breath+3.*receive)
	var head := chest+Vector2(8.*hurt*side,-4.*pull)
	var grip_shift := chest+Vector2(34.-47.*pull,34.-47.*pull+9.*receive+16.*hurt)
	var hand_shift := chest+Vector2(-34.-46.*pull+42.*release,-6.-25.*pull+30.*release+24.*hurt)
	joint(HIP,hip)
	joint(CHEST,chest,.05*pull+.15*side*hurt)
	joint(HEAD,head,.045*pull+.20*side*hurt)
	joint(RIBBON,head+Vector2(4.*breath,8.*sin(ms*.01)+16.*hurt),.12*release)
	joint(SLEEVE,chest.lerp(grip_shift,.55),-.13+.20*pull)
	joint(GRIP,grip_shift,.20*pull)
	joint(ELBOW,chest+Vector2(-13.+7.*pull+18.*release,9.-16.*pull),-.12*pull)
	joint(HAND,hand_shift,-.35*pull+.33*release)
	joint(HEM,hip+Vector2(5.*breath-15.*hurt*side,3.*sin(ms*.009)),.05*breath)
	joint(KNEE_L,hip*.48+Vector2(-3.,2.)*receive)
	joint(KNEE_R,hip*.43+Vector2(8.,2.)*hurt)
	joint(FOOT_L,Vector2.ZERO)
	joint(FOOT_R,Vector2(7.,-6.)*hurt)
	bow_draw = pull
	bow_pitch = -.16+.18*pull-.30*hurt

func sage_pose(ms: float, step: float, flight: float, prep: float, cast: float, recoil: float, bow: float, low_sweep: float) -> void:
	var wind := sin(ms*.008)
	var float_up := sin(PI*flight)
	var stride := 118./.53
	var feet := PackedVector2Array()
	for i in 2:
		var phase := fposmod(step+i*.5,1.)
		var swing := clampf((phase-.5)*2.,0.,1.)
		var x := (.25-phase)*stride if phase<.5 else (smoothstep(0.,1.,swing)-.5)*stride*.5
		var foot := Vector2(x,-30.*sin(PI*swing)).lerp(Vector2(41 if i==0 else 68,-59 if i==0 else -34),float_up)
		feet.append(foot)
	var hip := Vector2(-10.*prep+17.*cast+14.*recoil,3.*cos(TAU*step*2.)+10.*prep-7.*float_up+10.*bow)
	var chest := hip+Vector2(10.*prep-28.*cast+31.*recoil-18.*bow-13.*float_up,3.*wind+10.*recoil+17.*bow)
	var head := chest+Vector2(-7.*cast+10.*recoil-18.*bow,4.*prep+14.*bow)
	var palm := chest+Vector2(20.+27.*prep-48.*cast+16.*recoil+9.*bow,20.+14.*prep+lerpf(-18.,38.,low_sweep)*cast+18.*recoil+45.*bow)
	var back := chest+Vector2(-10.-13.*prep+16.*cast-23.*bow,9.*wind+11.*prep-17.*cast-20.*float_up)
	joint(HIP,hip)
	joint(CHEST,chest,-.10*prep-.14*cast+.25*recoil-.22*bow)
	joint(HEAD,head,-.05*cast+.19*recoil-.62*bow)
	joint(RIBBON,head+Vector2(3.*wind,9.*sin(ms*.009-.8)+13.*float_up),.09*wind+.16*recoil)
	joint(SLEEVE,chest.lerp(palm,.60)+Vector2(-7.*cast,9.*prep),-.18*prep-.16*cast)
	joint(GRIP,palm,.17*prep-.25*cast)
	joint(ELBOW,chest.lerp(back,.60),-.16*float_up)
	joint(HAND,back,-.13*cast+.16*recoil)
	joint(HEM,hip+Vector2(9.*wind+-22.*float_up+13.*cast,8.*sin(ms*.008-.7)-10.*float_up),.06*wind)
	joint(KNEE_L,hip*.4+feet[0]*.57+Vector2(-6.,-5.)*float_up)
	joint(KNEE_R,hip*.4+feet[1]*.56+Vector2(8.,-7.)*float_up)
	joint(FOOT_L,feet[0],-.09*float_up)
	joint(FOOT_R,feet[1],.16*float_up)
	fan_open = clampf(.54+.42*prep+.37*cast-.31*recoil-.46*bow,.09,1.)
	fan_turn = -.15+.50*prep+lerpf(-.98,-1.83,low_sweep)*cast+.60*recoil+.58*bow
