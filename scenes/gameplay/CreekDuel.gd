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
var painted_frame := Transform2D.IDENTITY # Painted joints to pixels in the creek camera.
const SIDE_STONE := Vector3(1.49,.05,-.67)
const GUARD_HEIGHT := [.02,-.26,.28]
const READY_HAND := [Vector3(.285,.265,-.219),Vector3(.068,.095,-.238),Vector3(.290,.363,-.204)]
const READY_TURN := [.42,-.57,.26]
const STRIKE_TURN := [-.59,.48,-.66]
const FAN_AT_CHEST := Basis(Vector3(.7433,0.,-.6689),Vector3(.6401,.2901,.7113),Vector3(.1940,-.9570,.2157))
const FAN_AT_STRIKE := Basis(Vector3.FORWARD,Vector3(.822,.570,0.),Vector3(.570,-.822,0.))
const FAN_OPEN_HALF_ANGLE := 59.
const FAN_CLOSED_HALF_ANGLE := 4.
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
	FigureSkin.use_cast_atlas(pigment,joints["InkPartTunic"])
	FigureOutline.set_parameter(pigment,&"scholar_linen",true)
	FigureOutline.set_parameter(pigment,&"scholar_neck_mask",preload("res://assets/art/story/face_masks/hermit_neck.png"))
	(joints["InkPartTunic"] as MeshInstance3D).set_instance_shader_parameter(&"scholar_collar_piece",true)
	pigment.set_shader_parameter("cast_relief",.42)
	skin=FigureSkin.new(joints)
	for key: String in joints:
		if key == "InkPartHead":
			(joints[key] as MeshInstance3D).set_instance_shader_parameter(&"scholar_headwear",true)
		if key in ["InkPartHead","InkPartFreeHandL","InkPartWristR","ClosedGripR"]:
			(joints[key] as MeshInstance3D).set_instance_shader_parameter(&"traveler_silhouette",true)
		if key.begins_with("InkPart"):
			var piece := joints[key] as MeshInstance3D
			if key in ["InkPartRobeSkirt","InkPartRobeLining"]: piece.set_instance_shader_parameter(&"hem_contact",true)
			if key.begins_with("InkPartSleeve") or key.begins_with("InkPartCuff"):
				piece.set_instance_shader_parameter(&"sleeve_linen",true)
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

func pose(ms: float, hero: Vector3, bank_target: Vector3, bank_blend: float, bank_shoes: PackedVector4Array, camera: Camera3D, sage: ValleyDuel) -> void:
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
	var push_off := 0.
	var receive_weight := 0.
	var look_ahead := 0.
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
		push_off = smoothstep(.015,.115,t)*(1.-smoothstep(.13,.37,t))
		receive_weight = smoothstep(.58,.83,t)*(1.-smoothstep(.90,1.,t))
		look_ahead = smoothstep(0.,.145,t)*(1.-smoothstep(.80,1.,t))
		pin_stone = s if t<.50 else next
		perch_pin = (1.-smoothstep(.14,.23,t))+smoothstep(.77,.88,t)
		travel = 4.*u*(1.-u)
		launch = sin(TAU*u)
		crouch = .39*smoothstep(0.,.105,t)*(1.-smoothstep(.105,.215,t))+.42*smoothstep(.77,.895,t)*(1.-smoothstep(.895,1.,t))
		var crossing := lerpf(smoothstep(0.,1.,u),u,.70)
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
	var landing_turn := angle_difference(planted_yaw,atan2(-travel_facing.x,-travel_facing.z))
	var river_yaw := planted_yaw+lerpf(.72,.24,pivot)*tracking+clampf(landing_turn,-1.,1.)*.46*pivot
	body.rotation.y = lerp_angle(river_yaw,PI,bank_blend)
	var form := idx % GUARD_HEIGHT.size()
	var wait := sin(ms*.0035)
	var windup := smoothstep(-780.,-195.,age)*(1.-smoothstep(-165.,-12.,age))
	var cast := smoothstep(-175.,-8.,age)*(1.-smoothstep(70.,365.,age))
	var hand_cast := smoothstep(-216.,-5.,age)*(1.-smoothstep(90.,402.,age))
	var hurt_age := motion_ms-hit_ms
	var recoil := 0.
	if hit_beat==beat:
		recoil = smoothstep(12.,140.,hurt_age)*(1.-smoothstep(155.,458.,hurt_age))
	var follow := smoothstep(25.,145.,age)*(1.-smoothstep(145.,420.,age))
	var knee := .19+.88*crouch+.022*wait+.19*windup+.24*travel+.17*recoil+(.15*cast if form==1 else .0)
	var load := .07+.18*windup-.25*cast+.23*recoil
	var transfer := InkRun.travel_pose(0.,hop_phase,0.)*(1.-bank_blend) if hop_phase>=0. else Vector3.ZERO
	var reaction := InkRun.action_pose(&"hit",hurt_age/452.) if hit_beat==beat else Vector3.ZERO
	var pelvis := joints["Pelvis"]
	var leg_length := joints["ShinL"].position.length()+joints["AnkleL"].position.length()
	var weight_shift := lead*(receive_weight-push_off)*(1.-bank_blend)
	pelvis.position = Vector3(.012*wait+.11*load+.056*weight_shift,.055+leg_length*cos(knee)*cos(load)+.56*transfer.x+.40*reaction.x,.22*load)
	var bank_ankles := PackedVector3Array()
	if bank_blend>0.:
		# Both depictions retreat on the same feet as the painted riverbank appears.
		var hip_height := pelvis.position.y
		for i in 2:
			var shoe := bank_shoes[i]
			var hip_offset := joints["ThighL" if i==0 else "ThighR"].position
			var ankle := body.global_basis.inverse()*Vector3(shoe.x,shoe.y,shoe.z)+hip_offset
			bank_ankles.append(ankle)
			var stride := Vector2(ankle.x-hip_offset.x-pelvis.position.x,ankle.z-pelvis.position.z)
			hip_height=minf(hip_height,ankle.y+sqrt(maxf(0.,pow(leg_length-.018,2)-stride.length_squared())))
		pelvis.position.y=lerpf(pelvis.position.y,hip_height,bank_blend)
		weight_shift+=bank_blend*clampf((bank_ankles[0].y-bank_ankles[1].y)*2.5,-.7,.7)
		pelvis.position.x+=.048*weight_shift*bank_blend
		robe_release=maxf(robe_release,bank_blend*smoothstep(.08,.32,minf(bank_ankles[0].y,bank_ankles[1].y)))
	var torso := joints["Torso"]
	torso.rotation = Vector3(-.08-.11*windup-.19*cast+.19*recoil-.21*travel-.15*crouch+.56*transfer.y+.35*reaction.y,
		float(READY_TURN[form])*windup+float(STRIKE_TURN[form])*cast+.31*recoil+.10*follow*float(STRIKE_TURN[form])-.16*lead*travel,
		.10*retreat*travel+.055*lead*launch+.014*wait-.14*cast*(1. if form==1 else -.5)-.075*weight_shift)
	var glance := clampf(landing_turn,-1.,1.)*look_ahead*(1.-bank_blend)
	joints["Head"].rotation = Vector3(.09+.12*travel-.24*recoil-.14*push_off-.22*receive_weight,
		-.45*torso.rotation.y+.42*glance,-torso.rotation.z*.65)
	for side: float in [-1.,1.]:
		var tail := "L" if side<0. else "R"
		var gather := travel*(.76+.24*launch)
		var thigh := knee+load+side*.13+side*lead*(.37*gather+.10*launch)
		var trailing := .5*(1.-side*lead)
		var shin := -2.*knee-side*lead*.34*gather-.13*maxf(0.,launch)-.34*trailing*travel
		joints["Thigh"+tail].rotation = Vector3(thigh,0.,side*.095*travel+.12*retreat*travel)
		joints["Shin"+tail].rotation = Vector3(shin,0.,0.)
		joints["Ankle"+tail].rotation = Vector3(-thigh-shin-.10*launch,0.,0.)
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
			var leading := side*lead>0.
			var shoe_pitch := -.46*smoothstep(.07,.24,hop_phase)*(1.-smoothstep(.37,.77,hop_phase)) if leading else \
					-.69*smoothstep(.13,.31,hop_phase)*(1.-smoothstep(.62,.95,hop_phase))
			joints["Ankle"+tail].rotation.x = shoe_pitch-joints["Thigh"+tail].rotation.x-joints["Shin"+tail].rotation.x
			if hop_phase>=0. and guard_pin<perch_pin:
				# Push on one stone, receive the next on the opposite foot.
				# The trailing shoe follows only after the weight has transferred.
				var release := 1.-smoothstep(.06 if leading else .16,.14 if leading else .23,hop_phase)
				var receive := smoothstep(.75 if leading else .85,.85 if leading else .96,hop_phase)
				foot_pin=maxf(release,receive)*(1.-bank_blend)
			var sole := Vector3(side*.135,.055,side*.125).rotated(Vector3.UP,planted_yaw)
			if foot_pin>0.:
				var forefoot := Vector3(0.,-.050,-.14)
				var heel_roll := forefoot-forefoot.rotated(Vector3.RIGHT,shoe_pitch)
				var ankle := joints["Ankle"+tail].global_position.lerp(perches[pin_stone]+sole+body.global_basis*heel_roll,foot_pin)
				CreekCrossing.place_boot(joints,tail,body.to_local(ankle),shoe_pitch)
	for i in bank_ankles.size():
		var tail := "L" if i==0 else "R"
		var shoe := joints["Ankle"+tail]
		var toe := body.global_basis.inverse()*(-shoe.global_basis.z)
		var pitch := lerp_angle(asin(clampf(toe.y,-1.,1.)),bank_shoes[i].w,bank_blend)
		CreekCrossing.place_boot(joints,tail,body.to_local(shoe.global_position).lerp(bank_ankles[i],bank_blend),pitch)
	if sage.visible:
		var ink_feet := (sage.painted_joint(ValleyPuppet.FOOT_L)+sage.painted_joint(ValleyPuppet.FOOT_R))*.5
		var ink_axis := sage.painted_joint(ValleyPuppet.HEAD)-ink_feet
		var film_feet := (camera.unproject_position(joints["AnkleL"].global_position)
			+camera.unproject_position(joints["AnkleR"].global_position))*.5
		var film_axis := camera.unproject_position(joints["Head"].to_global(Vector3(0,.135,0)))-film_feet
		painted_frame = Transform2D(ink_axis.angle_to(film_axis),Vector2.ONE*(film_axis.length()/ink_axis.length()),0.,Vector2.ZERO)
		painted_frame.origin = film_feet-painted_frame.basis_xform(ink_feet)
	var exchange_motion := smoothstep(-820.,-245.,age)*(1.-smoothstep(400.,610.,age))
	var left_rest := Vector3(-.106,-.027,.185)
	var balance := Vector3(-.100,.085,.048)*travel+Vector3(-.049,.034,.016)*receive_weight
	var fingers := Vector3(.61,-.76,-.18).normalized()
	var inner_palm := Vector3.FORWARD.slide(fingers).normalized()
	var back_hand := Basis(inner_palm,-fingers,inner_palm.cross(-fingers))
	var left_target := left_rest+balance
	if bank_blend>0.:
		var depth := -camera.to_local(torso.to_global(left_target)).z
		var hand := camera.project_position(painted_frame*sage.painted_joint(ValleyPuppet.HAND),depth)
		left_target = left_target.lerp(torso.to_local(hand)-back_hand*Vector3(0,-.060,0),bank_blend)
	_place_arm("L",left_target,Vector3(-.305,.060,.135))
	FigureSkin.turn_palm(joints["ElbowL"],joints["WristL"],torso.global_basis*back_hand,.48)
	var fan_target := hero+Vector3.UP*(.96+guard_height)
	# Extend the fan-side shoulder toward the partner on contact. Switching the
	# fan to the right hand changes the distance across the two river stones.
	var shoulder := joints["ShoulderR"].global_position
	var cast_wrist := torso.to_local(shoulder+shoulder.direction_to(fan_target)*.47)
	var carry_hand := Vector3(.060+.036*travel,.195+.055*travel+.009*wait,-.228-.042*travel)
	var target := carry_hand.lerp(READY_HAND[form],windup).lerp(cast_wrist,hand_cast)
	target += Vector3(-.048,.017,-.014)*follow
	target = target.lerp(Vector3(.155,.243,-.172),.43*recoil)
	var pole := Vector3(.376,.036,.040)
	var bank_palm := Basis.IDENTITY
	if bank_blend>0.:
		# Carry the painted fan's next musical gesture through the camera change.
		# Subtract the grip offset to place the fan pin on its painted counterpart.
		var painted_axis := Vector2.UP.rotated(sage.puppet.fan_turn+ValleyPuppet.FAN_REST_ANGLE)
		var on_film := painted_frame.basis_xform(painted_axis).normalized()
		var fan_axis := camera.global_basis*Vector3(on_film.x,-on_film.y,0.)
		var face := -camera.global_basis.z
		bank_palm = Basis(face,(-fan_axis).cross(face),-fan_axis)*fan.basis.orthonormalized().inverse()
		var depth := -camera.to_local(torso.to_global(carry_hand)).z
		var grip := camera.project_position(painted_frame*sage.painted_joint(ValleyPuppet.GRIP),depth)
		var wrist := grip-bank_palm*fan.position
		target = target.lerp(torso.to_local(wrist),bank_blend)
		# The forearm can roll around the handle while the elbow stays by the ribs.
		pole = pole.lerp(torso.to_local(wrist-bank_palm*joints["WristR"].position),.22*bank_blend)
	_place_arm("R",target,pole)
	var forward := joints["WristR"].global_position.direction_to(fan_target)
	forward = forward.rotated(Vector3.UP,float(READY_TURN[form])*windup+.19*(1.-hand_cast)+.48*recoil)
	forward.y += .14*(1.-hand_cast)+(.21+guard_height*1.9)*windup+.26*recoil
	# The open fan lies obliquely across the chest. The forearm rolls it into
	# the exchange plane as the wrist extends toward the traveler.
	var held_fan := FAN_AT_CHEST.orthonormalized().slerp(FAN_AT_STRIKE.orthonormalized(),exchange_motion)
	var carried := torso.global_basis*held_fan.rotated(Vector3.RIGHT,.15*travel-.08*launch)
	var sight := (-carried.z).slerp(forward.normalized(),exchange_motion).normalized()
	var aim := Basis(Quaternion(-carried.z,sight))*carried
	var palm := aim.rotated(sight,(guard_height*1.35+.16*windup-.20*recoil+.09*follow)*exchange_motion)*fan.basis.orthonormalized().inverse()
	if bank_blend>0.: palm=palm.slerp(bank_palm,bank_blend)
	FigureSkin.turn_palm(joints["ElbowR"],joints["WristR"],palm,.56)
	var closed := .29*windup*(1.-hand_cast)+.43*recoil+.26*travel
	var bank_closed := inverse_lerp(FAN_OPEN_HALF_ANGLE,FAN_CLOSED_HALF_ANGLE,90.*sage.puppet.fan_open)
	fan.set_blend_shape_value(0,lerpf(closed,clampf(bank_closed,0.,1.),bank_blend))
	impact = fan.to_global(Vector3(0,0,-fan_reach))
	for side: String in ["L","R"]:
		# The cloth follows the bent arm. Turning the fan rolls the hand inside
		# the cuff without twisting the entire loose sleeve around the elbow.
		var upper := joints["SleeveUpper"+side]
		var lower := joints["SleeveFore"+side]
		var elbow_pos := joints["Elbow"+side].global_position
		var wrist_pos := joints["Wrist"+side].global_position
		upper.quaternion = Quaternion(lower.position.normalized(),(torso.to_local(elbow_pos)-upper.position).normalized())
		var fore_dir := (upper.to_local(wrist_pos)-lower.position).normalized()
		lower.quaternion = Quaternion(joints["Wrist"+side].position.normalized(),fore_dir)
		# Keep the top seam above the ulna. The opening hangs below it even
		# when the bent forearm crosses the chest or travels behind the back.
		var handedness := 1. if side=="R" else -1.
		var fore_axis := elbow_pos.direction_to(wrist_pos)
		var top_seam := (lower.global_basis.x*handedness).slide(fore_axis).normalized()
		var cuff_roll := top_seam.signed_angle_to(Vector3.UP.slide(fore_axis).normalized(),fore_axis)
		lower.global_basis = Basis(fore_axis,cuff_roll)*lower.global_basis
		joints["ElbowFold"+side].quaternion = Quaternion.IDENTITY.slerp(lower.quaternion,.5)
		joints["ShoulderFold"+side].quaternion = Quaternion.IDENTITY.slerp(upper.quaternion,.5)
		var upper_dir := body.global_basis.inverse()*upper.global_position.direction_to(elbow_pos)
		var upper_yaw := .82*atan2(-handedness*upper_dir.z,.60+maxf(0.,handedness*upper_dir.x))
		var yaw := body.global_rotation.y
		var cuff_yaw := atan2(lower.global_basis.z.x,lower.global_basis.z.z)
		joints["DrapeShoulder"+side].global_transform = Transform3D(Basis(Vector3.UP,yaw+upper_yaw),upper.global_position)
		joints["DrapeElbow"+side].global_transform = Transform3D(Basis(Vector3.UP,lerp_angle(yaw+upper_yaw,cuff_yaw,.5)),elbow_pos)
		joints["DrapeWrist"+side].global_transform = Transform3D(Basis(Vector3.UP,cuff_yaw),wrist_pos)
	skin.follow_pose()
	_flash(ms-hit_ms,camera)

func _place_arm(suffix: String, target: Vector3, pole: Vector3) -> void:
	var shoulder := joints["Shoulder"+suffix]
	var elbow := joints["Elbow"+suffix]
	var wrist := joints["Wrist"+suffix]
	var upper := elbow.position.length()
	var lower := wrist.position.length()
	var delta := target-shoulder.position
	var forward := delta.normalized()
	var folded_reach := sqrt(upper*upper+lower*lower+2.*upper*lower*cos(FigureSkin.MAX_ELBOW_FLEX))
	var reach := clampf(delta.length(),folded_reach,upper+lower-.004)
	var spread := (pole-shoulder.position).slide(forward).normalized()
	var along := (upper*upper+reach*reach-lower*lower)/(2.*reach)
	var bend := shoulder.position+forward*along+spread*sqrt(maxf(0.,upper*upper-along*along))
	var fore := (shoulder.position+forward*reach-bend).normalized()
	shoulder.basis = FigureSkin.upper_arm_frame(elbow.position,bend-shoulder.position,fore)
	elbow.quaternion = Quaternion(wrist.position.normalized(),shoulder.basis.inverse()*fore)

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
