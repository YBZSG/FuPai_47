class_name CreekDuel
extends Node3D

## One fan master crosses the river ahead of the player. His three exchanges
## come from the chart, with a landing and a return to guard between them.
var joints: Dictionary[String,Node3D] = {}
var contacts := PackedFloat64Array()
var perches := PackedVector3Array()
var slots := PackedInt32Array()
var hit_ms := -10000.
var hit_beat := -10000.
var flash_mesh := ImmediateMesh.new()
var fan: MeshInstance3D
var body: Node3D
var impact := Vector3.ZERO
var struck_at := Vector3.ZERO
const SIDE_STONE := Vector3(1.49,.05,-.67)
const GUARD_HEIGHT := [.02,-.26,.28]
const READY_ARM := [Vector3(1.15,-.85,-.94),Vector3(.08,.44,-1.0),Vector3(2.65,-.30,-.62)]
const STRIKE_ARM := [Vector3(1.55,.43,-.39),Vector3(.98,-.65,-.98),Vector3(1.68,.77,-.33)]
const READY_TURN := [.63,-.90,.32]
const STRIKE_TURN := [-.76,.64,-.87]
const DEPART_MS := 460.

func exchange_at(ms: float) -> int:
	return clampi(contacts.bsearch(ms-DEPART_MS),0,contacts.size()-1)


func configure(world: Node3D, stones: PackedVector3Array, first: float, last: float, notes: Array, pigment: ShaderMaterial) -> void:
	body = $Master
	for node in body.find_children("*","Node3D",true,false):
		joints[str(node.name)] = node
		if node is MeshInstance3D: (node as MeshInstance3D).material_override = pigment
	fan = joints["PaperFan"]
	fan.set_instance_shader_parameter("folding_fan",true)
	joints["HighKnot"].scale *= Vector3(1.07,1.12,1.07)
	for side: String in ["L","R"]:
		joints["LooseSleeve"+side].scale *= Vector3(1.05,1.,1.12)
	perches = stones.duplicate()
	for note: Dictionary in notes:
		if note.get("opponent","") != "fan_master": continue
		var beat := float(note["time_ms"])
		var i := roundi((beat-first)*(stones.size()-1)/(last-first))
		contacts.append(beat)
		slots.append(i)
	if slots.is_empty():
		hide()
		return
	for i in range(slots[0],perches.size()-1,2):
		var rock := world.find_child("Stone%02d"%i,true,false) as MeshInstance3D
		var rest := MeshInstance3D.new()
		rest.mesh = rock.mesh
		rest.material_override = rock.material_override
		world.add_child(rest)
		rest.global_transform = rock.global_transform.scaled_local(Vector3(.59,.93,.79))
		perches[i] += SIDE_STONE if slots.has(i) else Vector3(2.52,.16,-1.0)
		rest.global_position = perches[i]
	var flash := MeshInstance3D.new()
	flash.mesh = flash_mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	flash.material_override = material
	add_child(flash)
	visible = not contacts.is_empty()

func register_hit(beat: float, ms: float) -> void:
	if contacts.has(beat):
		hit_beat = beat
		hit_ms = ms
		struck_at = impact

func pose(ms: float, hero: Vector3, bank_target: Vector3, bank_blend: float, camera: Camera3D) -> void:
	if contacts.is_empty(): return
	var idx := exchange_at(ms)
	var beat := contacts[idx]
	var guard_height: float = GUARD_HEIGHT[idx % GUARD_HEIGHT.size()]
	if idx>0:
		var change := contacts[idx-1]+DEPART_MS
		guard_height = lerpf(GUARD_HEIGHT[(idx-1)%GUARD_HEIGHT.size()],guard_height,smoothstep(change,change+310.,ms))
	var age := ms-beat
	var stone := slots[idx]
	var here := perches[stone]
	var travel := 0.
	var travel_facing := Vector3.ZERO
	var pivot := 0.
	var crouch := 0.
	var perch_pin := 0.
	var pin_stone := stone
	var launch := 0.
	var moving_from := idx-1
	if ms > contacts[-1]+DEPART_MS: moving_from = contacts.size()-1
	if moving_from >= 0:
		var a := slots[moving_from]
		var b := slots[moving_from+1] if moving_from+1<slots.size() else perches.size()-1
		var count := ceili((b-a)*.5)
		var hops := clampf((ms-contacts[moving_from]-DEPART_MS)/870.,0.,count)
		var k := mini(floori(hops),count-1)
		var s := a+2*k
		var next := mini(s+2,b)
		var t := hops-k
		# Gather weight on the stone, travel only in flight, and absorb the landing.
		var u := clampf((t-.12)/.75,0.,1.)
		pin_stone = s if t<.50 else next
		perch_pin = (1.-smoothstep(.09,.19,t))+smoothstep(.80,.93,t)
		travel = 4.*u*(1.-u)
		launch = sin(TAU*u)
		crouch = .32*sin(PI*clampf(t/.12,0.,1.))+.38*sin(PI*clampf((t-.87)/.13,0.,1.))
		here = perches[s].lerp(perches[next],smoothstep(0.,1.,u))+Vector3(.82,1.43,0.)*travel
		travel_facing = perches[next]-perches[s]
		pivot = smoothstep(.01,.31,t)*(1.-smoothstep(.65,.99,t))
	body.position = here.lerp(bank_target,bank_blend)
	var delta := hero-body.position
	if delta.length_squared()>.001:
		var yaw := atan2(-delta.x,-delta.z)
		if pivot>0.: yaw=lerp_angle(yaw,atan2(-travel_facing.x,-travel_facing.z),pivot)
		body.rotation.y = yaw
	var form := idx % GUARD_HEIGHT.size()
	var wait := sin(ms*.0035)
	var windup := smoothstep(-820.,-245.,age)*(1.-smoothstep(-170.,-10.,age))
	var cast := smoothstep(-205.,-5.,age)*(1.-smoothstep(85.,400.,age))
	var hurt_age := ms-hit_ms
	var recoil := 0.
	if hit_beat==beat:
		recoil = smoothstep(0.,105.,hurt_age)*(1.-smoothstep(140.,450.,hurt_age))
	var follow := smoothstep(25.,145.,age)*(1.-smoothstep(145.,420.,age))
	var cloth_lag := smoothstep(64.,205.,age)*(1.-smoothstep(210.,465.,age))
	var knee := .26+crouch+.05*wait+.29*windup+.66*travel+.26*recoil+(.26*cast if form==1 else .0)
	var load := .08+.24*windup-.33*cast+.36*recoil
	var pelvis := joints["Pelvis"]
	pelvis.position = Vector3(.067*load,.055+.82*cos(knee)*cos(load),.20*load)
	var torso := joints["Torso"]
	torso.rotation = Vector3(-.10-.19*windup-.31*cast+.49*recoil-.25*travel-.16*crouch,
		float(READY_TURN[form])*windup+float(STRIKE_TURN[form])*cast+.56*recoil+.13*follow*float(STRIKE_TURN[form]),
		.12*launch+.08*wait-.25*cast*(1. if form==1 else -.5))
	joints["Head"].rotation = Vector3(.09+.16*travel-.24*recoil,-.45*torso.rotation.y,-torso.rotation.z*.65)
	for side: float in [-1.,1.]:
		var tail := "L" if side<0. else "R"
		var thigh := knee+load+side*(.21+.47*travel)
		var shin := -2.*knee+side*.23*travel
		joints["Thigh"+tail].rotation.x = thigh
		joints["Shin"+tail].rotation.x = shin
		joints["Ankle"+tail].rotation.x = -thigh-shin
		joints["Shoulder"+tail].rotation = Vector3(.22+.93*travel*side+.31*windup-.55*cast,-.23*windup,side*(.39+.51*travel+.44*cast))
		joints["Elbow"+tail].rotation = Vector3(.63-.36*travel+.32*windup,.06*side,0)
		joints["Coat"+tail].rotation = Vector3(-.18-.61*travel-.24*recoil,torso.rotation.y*.28+float(STRIKE_TURN[form])*.24*cloth_lag,side*(.14+.19*travel+.13*cast+.18*cloth_lag))
		joints["Ribbon"+tail].rotation = Vector3(.19+.10*sin(ms*.012+side)-.40*recoil-.18*follow,side*.18,.13*launch-.24*cast)
		joints["RibbonEnd"+tail].rotation.x = .27*sin(ms*.012+side-.73)+.38*recoil
	var guard_pin := smoothstep(-800.,-520.,age) if age<=DEPART_MS else 0.
	if guard_pin>perch_pin: pin_stone=stone
	var plant := maxf(guard_pin,perch_pin)*(1.-bank_blend)
	if plant>0.:
		var planted_yaw := atan2(SIDE_STONE.x,SIDE_STONE.z)
		for side: float in [-1.,1.]:
			var tail := "L" if side<0. else "R"
			var sole := Vector3(side*.135,.055,side*.125).rotated(Vector3.UP,planted_yaw)
			var ankle := joints["Ankle"+tail].global_position.lerp(perches[pin_stone]+sole,plant)
			CreekCrossing.place_boot(joints,tail,body.to_local(ankle),0.)
	var guard := Vector3(.53+.10*wait+.60*travel,-.40,-.63)
	joints["ShoulderL"].rotation = guard.lerp(READY_ARM[form],windup).lerp(STRIKE_ARM[form],cast).lerp(Vector3(1.85,-.82,-1.17),recoil)
	joints["ElbowL"].rotation = Vector3(.92+.48*windup-.72*cast+.46*recoil,0.,.14-.22*cast)
	var fan_target := hero+Vector3.UP*(.96+guard_height)
	var forward := (fan_target-fan.global_position).normalized()
	forward = forward.rotated(Vector3.UP,float(READY_TURN[form])*windup+.24*(1.-cast)+.85*recoil)
	forward.y += .18*(1.-cast)+(.30+guard_height*2.6)*windup+.52*recoil
	var z := -forward.normalized()
	var normal := Vector3(.34,.28,1.).slide(z).normalized()
	fan.global_basis = Basis(normal,z.cross(normal),z).rotated(-z,guard_height*1.8+.23*windup-.31*recoil+.13*follow).scaled_local(Vector3.ONE*1.06)
	fan.set_blend_shape_value(0,clampf(.70+.26*travel-.70*windup-.69*cast+.33*recoil,.015,.99))
	impact = fan.to_global(Vector3(0,0,-.49))
	_flash(hurt_age,camera)

func _flash(age: float, camera: Camera3D) -> void:
	flash_mesh.clear_surfaces()
	if age<0. or age>=195.: return
	var t := age/195.
	var x := camera.global_basis.x
	var y := camera.global_basis.y
	var angle: float = [-.36,.22,.57][contacts.find(hit_beat)]
	for stroke in 3:
		var a: float = angle+[0.,PI,.24][stroke]
		var along := x*cos(a)+y*sin(a)
		var normal := y*cos(a)-x*sin(a)
		var length: float = (.46+.70*sin(PI*t*.62))*[1.,.64,.78][stroke]
		var width := .046 if stroke==0 else .022
		var color := Color("#242d2a") if stroke!=2 else Color("#e9c899")
		flash_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in 10:
			var u := i/9.
			var center := struck_at+along*(.025+.21*t+u*length)+normal*(.065*u*u+.062*stroke*t)
			var half_width := width*(1.-t)*sin(PI*pow(u,.68))
			flash_mesh.surface_set_color(Color(color,(1.-t)*(1.-.30*u)))
			flash_mesh.surface_add_vertex(center-normal*half_width)
			flash_mesh.surface_add_vertex(center+normal*half_width)
		flash_mesh.surface_end()
