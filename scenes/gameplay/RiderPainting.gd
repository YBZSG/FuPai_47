extends Sprite2D

const SHEET := preload("res://assets/art/campaign/rider_strokes.png")
const CELL := Vector2(288,272)
const IDLE := Vector3(100.,198.,-143.)
const UPPER_ARM := 47.
const FOREARM := 46.
const PAINTED_BLADE := 144.
# Upper arm, forearm and steel angles in the original, left-facing drawing.
# The horse turns away from the runner. The saber cuts back across the saddle.
const CUTS := {
	"right": [Vector3(189.,281.,-149.),Vector3(315.,368.,7.),Vector3(336.,383.,28.)],
	"left": [Vector3(-20.,65.,20.),Vector3(-63.,-10.,-11.),Vector3(-31.,6.,8.)],
	"up": [Vector3(70.,143.,-218.),Vector3(-39.,12.,-392.),Vector3(-57.,-6.,-413.)],
	"down": [Vector3(199.,284.,-113.),Vector3(326.,383.,37.),Vector3(350.,400.,62.)],
}

var shoulder := Node2D.new()
var head := Sprite2D.new()
var sleeve := Sprite2D.new()
var bracer := Sprite2D.new()
var saber := Sprite2D.new()
var breast := Vector2.ZERO

func prepare() -> void:
	texture=SHEET
	centered=false
	region_enabled=true
	offset=Vector2(-146.,-258.5)
	z_index=9
	head.texture=SHEET
	head.centered=false
	head.region_enabled=true
	head.scale=Vector2(-.5,.5)
	head.offset=Vector2(-47.,-84.)
	head.use_parent_material=true
	add_child(head)
	add_child(shoulder)
	shoulder.use_parent_material=true
	shoulder.scale=Vector2(-.5,.5)
	var cuts := [Rect2(0,1088,60,48),Rect2(64,1088,56,48),Rect2(128,1088,171,51)]
	var pivots := [Vector2(7,23),Vector2(5,23),Vector2(19,25)]
	var pieces: Array[Sprite2D]=[sleeve,bracer,saber]
	for i in pieces.size():
		var part := pieces[i]
		part.texture=SHEET
		part.centered=false
		part.region_enabled=true
		part.region_rect=cuts[i]
		part.offset=-pivots[i]
		part.use_parent_material=true
		shoulder.add_child(part)

func _cut(age: float, direction: String) -> Vector3:
	var keys: Array=CUTS[direction]
	if age< -114.: return IDLE.lerp(keys[0],smoothstep(-350.,-114.,age))
	if age< -4.: return (keys[0] as Vector3).lerp(keys[1],smoothstep(-104.,-4.,age))
	if age<66.: return (keys[1] as Vector3).lerp(keys[2],smoothstep(0.,66.,age))
	# A rising cut returns above the withers; retracing the low chamber would
	# put the blade on top of the bridle. Keep the winding of the upward arc.
	if direction=="up":
		var guard := Vector3(94.,180.,-484.)
		if age<172.: return (keys[2] as Vector3).lerp(guard,smoothstep(76.,172.,age))
		return guard.lerp(IDLE-Vector3(0.,0.,360.),smoothstep(172.,300.,age))
	if age<172.: return (keys[2] as Vector3).lerp(keys[0],smoothstep(76.,172.,age))
	return (keys[0] as Vector3).lerp(IDLE,smoothstep(172.,300.,age))

func paint(ms: float, phase: float, previous: float, prev_dir: String, upcoming: float, next_dir: String, recoil: float) -> void:
	var frame := roundi(fposmod(phase,1.)*32.)%32
	region_rect=Rect2(Vector2(frame%8,frame/8)*CELL,CELL)
	var bob := -3.6*cos(TAU*2.*(float(frame)/32.-.075))
	shoulder.position=Vector2(-12.,(122.-469.+bob)*.5)
	breast=Vector2(-8.,(146.-469.+bob)*.5)
	var glance := maxf(1.-smoothstep(76.,300.,ms-previous),smoothstep(-350.,-112.,ms-upcoming))
	head.region_rect=Rect2(320+144*roundi(12.*glance),1088,144,94)
	head.position=Vector2(-12.5,(84.-469.+bob)*.5)
	head.rotation=(.022*sin(TAU*(phase*2.-.29))-.035*glance)
	var pose := IDLE
	var recovering := ms-previous<=300.
	var preparing := upcoming-ms<=350.
	if recovering: pose=_cut(ms-previous,prev_dir)
	if preparing:
		var ready := _cut(ms-upcoming,next_dir)
		if recovering:
			var start := maxf(previous,upcoming-350.)
			var end := minf(previous+300.,upcoming)
			var middle := (start+end)*.5
			var winding := (_cut(middle-previous,prev_dir)-_cut(middle-upcoming,next_dir))/360.
			var blend := smoothstep(start,end,ms)
			for axis in 3:
				pose[axis]=lerpf(pose[axis],ready[axis]+360.*roundf(winding[axis]),blend)
		else: pose=ready
	sleeve.rotation=deg_to_rad(pose.x-7.*recoil)
	bracer.position=Vector2.from_angle(sleeve.rotation)*UPPER_ARM
	bracer.rotation=deg_to_rad(pose.y-4.*recoil)
	saber.position=bracer.position+Vector2.from_angle(bracer.rotation)*FOREARM
	saber.rotation=deg_to_rad(pose.z-6.*recoil)
	saber.scale.x=1.

func match_camera(weight: float, chest: Vector2, grip: Vector2, tip: Vector2) -> void:
	# Reframe the intact horse about its hoof line. The small horizontal shear
	# reaches its full displacement at the breast and vanishes at ground level.
	var goal := chest-position
	var unit := lerpf(scale.x,goal.y/breast.y,weight)
	var lean := weight*(goal.x-unit*breast.x)/breast.y
	transform=Transform2D(Vector2(unit,0.),Vector2(lean,unit),position)
	var into_arm := (transform*shoulder.transform).affine_inverse()
	var hand := into_arm*grip
	var reach := clampf(hand.length(),absf(UPPER_ARM-FOREARM)+.01,UPPER_ARM+FOREARM-.01)
	var bend := acos(clampf((UPPER_ARM*UPPER_ARM+reach*reach-FOREARM*FOREARM)/(2.*UPPER_ARM*reach),-1.,1.))
	var upper := hand.angle()-bend
	var elbow := Vector2.from_angle(upper)*UPPER_ARM
	var lower := (hand.limit_length(reach)-elbow).angle()
	sleeve.rotation=lerp_angle(sleeve.rotation,upper,weight)
	bracer.position=Vector2.from_angle(sleeve.rotation)*UPPER_ARM
	bracer.rotation=lerp_angle(bracer.rotation,lower,weight)
	saber.position=bracer.position+Vector2.from_angle(bracer.rotation)*FOREARM
	var blade := into_arm*tip-saber.position
	saber.rotation=lerp_angle(saber.rotation,blade.angle(),weight)
	saber.scale.x=lerpf(1.,blade.length()/PAINTED_BLADE,weight)

func contact(steel: bool) -> Vector2:
	var pigment := shoulder.transform*(saber.transform*Vector2(60.,0.)) if steel else breast
	return transform*pigment
