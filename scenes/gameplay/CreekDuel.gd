class_name CreekDuel
extends Node3D

signal fan_swept(point: Vector3, direction: Vector3, ms: float)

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
var fan_reach := 0.
var body: Node3D
var skin: FigureSkin
var robe_release := 0.
var robe_trail := Vector3.ZERO
var perch_surfaces: Array[MeshInstance3D] = []
var impact := Vector3.ZERO
var struck_at := Vector3.ZERO
const SIDE_STONE := Vector3(1.49,.05,-.67)
const GUARD_HEIGHT := [.02,-.26,.28]
const READY_ARM := [Vector3(1.08,-.62,-.72),Vector3(.36,.30,-.73),Vector3(1.96,-.23,-.54)]
const STRIKE_ARM := [Vector3(1.55,.43,-.39),Vector3(.98,-.65,-.98),Vector3(1.68,.77,-.33)]
const READY_TURN := [.42,-.57,.26]
const STRIKE_TURN := [-.59,.48,-.66]
const DEPART_MS := 460.
const RECOVERY_MS := 790.
const HIT_HOLD := [36.,44.,58.]

func visual_time(ms: float) -> float:
	var age := ms-hit_ms
	if age<0. or age>=220.: return ms
	var hold: float=HIT_HOLD[contacts.find(hit_beat)]
	return ms-minf(age,hold)*(1.-CreekCrossing.smootherstep(hold,hold+150.,age))

func exchange_at(ms: float) -> int:
	return clampi(contacts.bsearch(ms-RECOVERY_MS),0,contacts.size()-1)


func configure(world: Node3D, stones: PackedVector3Array, first: float, last: float, notes: Array, pigment: ShaderMaterial) -> void:
	body = $Master
	for node in body.find_children("*","Node3D",true,false):
		joints[str(node.name)] = node
		if node is MeshInstance3D:
			var mesh := node as MeshInstance3D
			mesh.material_override = pigment
	skin=FigureSkin.new(joints)
	var figure := joints["InkFigure"] as MeshInstance3D
	figure.set_instance_shader_parameter(&"hem_contact",true)
	figure.set_instance_shader_parameter(&"warm_robe",true)
	fan = joints["PaperFan"]
	fan_reach = -fan.mesh.get_aabb().position.z-.017
	fan.scale = Vector3.ONE*1.06
	fan.set_instance_shader_parameter("folding_fan",true)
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
		perch_surfaces.append(rest)
	var flash := MeshInstance3D.new()
	flash.mesh = flash_mesh
	var material := ShaderMaterial.new()
	material.shader=preload("res://scenes/gameplay/CampaignBladeInk.gdshader")
	material.set_shader_parameter("brush",preload("res://assets/art/campaign/combat_brush_v1.png"))
	flash.material_override = material
	add_child(flash)
	visible = not contacts.is_empty()

func register_hit(beat: float, ms: float) -> void:
	var form := contacts.find(beat)
	if form<0: return
	hit_beat = beat
	hit_ms = ms
	struck_at = impact
	if form==1:
		fan_swept.emit(struck_at,-fan.global_basis.z,ms)

func pose(ms: float, hero: Vector3, bank_target: Vector3, bank_blend: float, camera: Camera3D) -> void:
	if contacts.is_empty(): return
	var idx := exchange_at(ms)
	var beat := contacts[idx]
	var guard_height: float = GUARD_HEIGHT[idx % GUARD_HEIGHT.size()]
	if idx>0:
		var change := contacts[idx-1]+RECOVERY_MS
		guard_height = lerpf(GUARD_HEIGHT[(idx-1)%GUARD_HEIGHT.size()],guard_height,smoothstep(change,change+310.,ms))
	var motion_ms := visual_time(ms)
	var age := motion_ms-beat
	var stone := slots[idx]
	var here := perches[stone]
	var travel := 0.
	var travel_facing := Vector3.ZERO
	var pivot := 0.
	var crouch := 0.
	var perch_pin := 0.
	var hop_phase := -1.
	var pin_stone := stone
	var launch := 0.
	var lead := 1.
	robe_release=0.
	robe_trail=Vector3.ZERO
	# The feet can leave while the hands and the camera finish the previous exchange.
	var moving_from := contacts.bsearch(ms-DEPART_MS)-1
	if moving_from >= 0:
		var a := slots[moving_from]
		var b := slots[moving_from+1] if moving_from+1<slots.size() else perches.size()-1
		var count := ceili((b-a)*.5)
		var hops := clampf((ms-contacts[moving_from]-DEPART_MS)/870.,0.,count)
		var k := mini(floori(hops),count-1)
		var s := a+2*k
		var next := mini(s+2,b)
		var t := hops-k
		hop_phase=t
		# Gather weight on the stone, travel only in flight, and absorb the landing.
		var u := clampf((t-.18)/.66,0.,1.)
		lead = 1. if (s-slots[0])%4==0 else -1.
		pin_stone = s if t<.50 else next
		perch_pin = (1.-smoothstep(.14,.23,t))+smoothstep(.77,.88,t)
		travel = 4.*u*(1.-u)
		launch = sin(TAU*u)
		crouch = .39*smoothstep(0.,.105,t)*(1.-smoothstep(.105,.215,t))+.42*smoothstep(.77,.895,t)*(1.-smoothstep(.895,1.,t))
		var crossing := lerpf(smoothstep(0.,1.,u),u,.32)
		here = perches[s].lerp(perches[next],crossing)+Vector3(.12,.65,0.)*travel
		travel_facing = perches[next]-perches[s]
		pivot = smoothstep(.01,.31,t)*(1.-smoothstep(.65,.99,t))
		# The train lifts off after the waist, then hangs through the descent.
		robe_release = smoothstep(.17,.54,t)*(1.-smoothstep(.76,1.,t))
		robe_trail = -(travel_facing*Vector3(1,0,1)).normalized()*.23*travel
	body.position = here.lerp(bank_target,bank_blend)
	var planted_yaw := atan2(SIDE_STONE.x,SIDE_STONE.z)
	var front := Vector3.FORWARD.rotated(Vector3.UP,planted_yaw)
	var sightline := (hero-body.position)*Vector3(1,0,1)
	# Keep the hips across the stream as the traveler passes underneath a jump.
	var tracking := front.cross(sightline).y / sqrt(sightline.length_squared()+.36)
	var retreat := travel_facing.normalized().rotated(Vector3.UP,-planted_yaw).x
	body.rotation.y = planted_yaw+lerpf(.72,.24,pivot)*tracking-.30*retreat*pivot
	var form := idx % GUARD_HEIGHT.size()
	var wait := sin(ms*.0035)
	var windup := smoothstep(-780.,-195.,age)*(1.-smoothstep(-165.,-12.,age))
	var cast := smoothstep(-175.,-8.,age)*(1.-smoothstep(70.,365.,age))
	var hand_cast := smoothstep(-128.,0.,age)*(1.-smoothstep(90.,390.,age))
	var hurt_age := motion_ms-hit_ms
	var recoil := 0.
	if hit_beat==beat:
		recoil = smoothstep(12.,116.,hurt_age)*(1.-smoothstep(140.,452.,hurt_age))
	var follow := smoothstep(25.,145.,age)*(1.-smoothstep(145.,420.,age))
	var knee := .23+crouch+.025*wait+.21*windup+.34*travel+.19*recoil+(.18*cast if form==1 else .0)
	var load := .07+.18*windup-.25*cast+.23*recoil
	var pelvis := joints["Pelvis"]
	var leg_length := joints["ShinL"].position.length()+joints["AnkleL"].position.length()
	pelvis.position = Vector3(.012*wait+.11*load,.055+leg_length*cos(knee)*cos(load),.22*load)
	var torso := joints["Torso"]
	torso.rotation = Vector3(-.08-.11*windup-.19*cast+.19*recoil-.10*travel-.12*crouch,
		float(READY_TURN[form])*windup+float(STRIKE_TURN[form])*cast+.31*recoil+.10*follow*float(STRIKE_TURN[form])-.16*lead*travel,
		.10*retreat*travel+.055*lead*launch+.014*wait-.14*cast*(1. if form==1 else -.5))
	joints["Head"].rotation = Vector3(.09+.16*travel-.24*recoil,-.45*torso.rotation.y,-torso.rotation.z*.65)
	for side: float in [-1.,1.]:
		var tail := "L" if side<0. else "R"
		var gather := travel*(.76+.24*launch)
		var thigh := knee+load+side*.18+side*lead*(.40*gather+.12*launch)
		var shin := -2.*knee-side*lead*.47*gather-.16*maxf(0.,launch)
		joints["Thigh"+tail].rotation = Vector3(thigh,0.,side*.095*travel+.12*retreat*travel)
		joints["Shin"+tail].rotation = Vector3(shin,0.,0.)
		joints["Ankle"+tail].rotation = Vector3(-thigh-shin-.10*launch,0.,0.)
		joints["Shoulder"+tail].rotation = Vector3(.22+.43*travel*side+.20*windup-.33*cast,-.15*windup,side*(.33+.22*travel+.24*cast))
		joints["Elbow"+tail].rotation = Vector3(.64-.19*travel+.21*windup,.06*side,0)
		joints["Coat"+tail].rotation = Vector3.ZERO
		joints["Ribbon"+tail].rotation = Vector3.ZERO
		joints["RibbonEnd"+tail].rotation = Vector3.ZERO
	var guard_pin := smoothstep(-800.,-520.,age) if age<=DEPART_MS else 0.
	if guard_pin>perch_pin: pin_stone=stone
	var plant := maxf(guard_pin,perch_pin)*(1.-bank_blend)
	if plant>0. or hop_phase>=0.:
		for side: float in [-1.,1.]:
			var tail := "L" if side<0. else "R"
			var foot_pin := plant
			if hop_phase>=0. and guard_pin<perch_pin:
				# Push on one stone, receive the next on the opposite foot.
				# The trailing shoe follows only after the weight has transferred.
				var leading := side*lead>0.
				var release := 1.-smoothstep(.06 if leading else .16,.14 if leading else .23,hop_phase)
				var receive := smoothstep(.75 if leading else .85,.85 if leading else .96,hop_phase)
				foot_pin=maxf(release,receive)*(1.-bank_blend)
			var sole := Vector3(side*.135,.055,side*.125).rotated(Vector3.UP,planted_yaw)
			if foot_pin>0.:
				var ankle := joints["Ankle"+tail].global_position.lerp(perches[pin_stone]+sole,foot_pin)
				CreekCrossing.place_boot(joints,tail,body.to_local(ankle),-.12*launch*(1.-foot_pin))
	var guard := Vector3(.56+.05*wait+.42*travel+.13*launch,-.36-.14*retreat*travel,-.53-.13*travel)
	joints["ShoulderR"].rotation = guard.lerp(READY_ARM[form],windup).lerp(STRIKE_ARM[form],cast).lerp(Vector3(1.27,-.48,-.77),recoil)*Vector3(1,-1,-1)
	joints["ElbowR"].rotation = Vector3(.92+.33*windup-.72*hand_cast+.28*recoil,0.,-.14+.22*hand_cast)
	var exchange_motion := smoothstep(-820.,-245.,age)*(1.-smoothstep(400.,610.,age))
	var repose := (1.-exchange_motion)*(1.-travel)
	_repose_arm("R",Vector3(.036,.238,-.20),Vector3(.27,.10,-.065),repose)
	_repose_arm("L",Vector3(-.047,.091,.178),Vector3(-.26,.15,.12),lerpf(.32,1.,repose))
	joints["WristL"].quaternion=Quaternion.IDENTITY.slerp((joints["ElbowL"].global_basis.inverse()*torso.global_basis*Basis(Vector3.BACK,-1.05)).get_rotation_quaternion(),repose)
	var fan_target := hero+Vector3.UP*(.96+guard_height)
	# Extend the fan-side shoulder toward the partner on contact. Switching the
	# fan to the right hand changes the distance across the two river stones.
	var shoulder := joints["ShoulderR"].global_position
	var cast_wrist := shoulder+shoulder.direction_to(fan_target)*.47
	_repose_arm("R",torso.to_local(cast_wrist),Vector3(.29,.17,-.08),hand_cast)
	var forward := (fan_target-fan.global_position).normalized()
	forward = forward.rotated(Vector3.UP,float(READY_TURN[form])*windup+.19*(1.-hand_cast)+.48*recoil)
	forward.y += .14*(1.-hand_cast)+(.21+guard_height*1.9)*windup+.26*recoil
	var held_fan := Basis(Vector3(0,0,-1),Vector3(.822,.570,0),Vector3(.570,-.822,0)).orthonormalized()
	var carried := torso.global_basis*held_fan.rotated(Vector3.RIGHT,.15*travel-.08*launch)
	# Transport the fan's painted face from the carrying pose. Looking at the
	# opponent with a fixed world roll used to flip the whole fan during a leap.
	var sight := (-carried.z).slerp(forward.normalized(),exchange_motion).normalized()
	var aim := Basis(Quaternion(-carried.z,sight))*carried
	joints["WristR"].global_basis = aim.rotated(sight,(guard_height*1.35+.16*windup-.20*recoil+.09*follow)*exchange_motion)*fan.basis.orthonormalized().inverse()
	fan.set_blend_shape_value(0,lerpf(clampf(.70+.26*travel-.70*windup-.69*cast+.33*recoil,.015,.99),0.,repose))
	impact = fan.to_global(Vector3(0,0,-fan_reach))
	skin.follow_pose()
	_flash(ms-hit_ms,camera)

func _repose_arm(suffix: String, target: Vector3, pole: Vector3, weight: float) -> void:
	var shoulder := joints["Shoulder"+suffix]
	var elbow := joints["Elbow"+suffix]
	var wrist := joints["Wrist"+suffix]
	var upper := elbow.position.length()
	var lower := wrist.position.length()
	var delta := target-shoulder.position
	var forward := delta.normalized()
	var reach := clampf(delta.length(),absf(upper-lower)+.001,upper+lower-.001)
	var spread := (pole-shoulder.position).slide(forward).normalized()
	var along := (upper*upper+reach*reach-lower*lower)/(2.*reach)
	var bend := shoulder.position+forward*along+spread*sqrt(maxf(0.,upper*upper-along*along))
	var upper_rotation := Quaternion(elbow.position.normalized(),(bend-shoulder.position).normalized())
	var lower_rotation := Quaternion(wrist.position.normalized(),upper_rotation.inverse()*(shoulder.position+forward*reach-bend).normalized())
	shoulder.quaternion = shoulder.quaternion.slerp(upper_rotation,weight)
	elbow.quaternion = elbow.quaternion.slerp(lower_rotation,weight)

func _flash(age: float, camera: Camera3D) -> void:
	flash_mesh.clear_surfaces()
	if age<0. or age>=278.: return
	var form := contacts.find(hit_beat)
	var angle: float = [-.24,1.10,-1.02][form]
	var along := camera.global_basis.x*cos(angle)+camera.global_basis.y*sin(angle)
	var across := camera.global_basis.y*cos(angle)-camera.global_basis.x*sin(angle)
	var point := struck_at + camera.global_basis.z*.043
	match form:
		0:
			var flash := 1.-smoothstep(26.,105.,age)
			if flash>0.:
				_ink_stroke(point-along*.20,along,across,.65,.046*flash,.025,Color("#fff5d8",flash))
				_ink_stroke(point-across*.12,across,-along,.25,.027*flash,0.,Color("#fffdf0",flash))
		1:
			var flash := 1.-smoothstep(24.,73.,age)
			if flash>0.:
				_ink_stroke(point-along*.23,along,across,.57,.050*flash,-.025,Color("#fff5d8",flash))
			var breath := smoothstep(12.,45.,age)*(1.-smoothstep(115.,232.,age))
			if breath>0.:
				var reach := lerpf(.54,1.66,smoothstep(12.,153.,age))
				_ink_stroke(point+along*.17,-along,across,reach,.103*breath,-.35,Color("#294b4d",.78*breath))
				_ink_stroke(point+along*.17+across*.045,-along,across,reach*.94,.056*breath,-.33,Color("#eaf2d9",breath))
		2:
			var spark := 1.-smoothstep(38.,95.,age)
			if spark>0.:
				_ink_stroke(point-along*.32,along,across,.88,.080*spark,.055,Color("#fff1c2",spark))
				_ink_stroke(point-across*.24,across,-along,.59,.066*spark,.065,Color("#fffbdf",spark))
			var clash := smoothstep(11.,49.,age)*(1.-smoothstep(111.,221.,age))
			if clash>0.:
				var reach := lerpf(.73,1.60,smoothstep(17.,119.,age))
				_ink_stroke(point-along*.27,along,across,reach,.117*clash,.19,Color("#293b3c",clash))
				_ink_stroke(point-along*.25+across*.067,along,across,reach*.95,.066*clash,.18,Color("#fff0c9",clash))
				_ink_stroke(point+across*.05,across,-along,reach*.46,.041*clash,.09,Color("#e7daba",.88*clash))
			var stain := smoothstep(60.,126.,age)*(1.-smoothstep(162.,278.,age))
			if stain>0.:
				_ink_stroke(point+along*.18-across*.10,along,across,1.10,.075*stain,.22,Color("#466463",.58*stain))

func _ink_stroke(point: Vector3, along: Vector3, across: Vector3, reach: float, width: float, bend: float, color: Color) -> void:
	flash_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 10:
		var u := i/9.
		var center := point + along*(u*reach) + across*(bend*u*u)
		var half_width := width*sin(PI*pow(u,.67))
		flash_mesh.surface_set_color(Color(color,color.a*(1.-.26*u)))
		flash_mesh.surface_set_uv(Vector2(u,0.))
		flash_mesh.surface_add_vertex(center-across*half_width)
		flash_mesh.surface_set_uv(Vector2(u,1.))
		flash_mesh.surface_add_vertex(center+across*half_width)
	flash_mesh.surface_end()
