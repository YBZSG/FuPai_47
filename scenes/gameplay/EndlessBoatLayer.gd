class_name EndlessBoatLayer
extends Node3D

## Both ferries share the last harbour crossing and its water level. An outgoing
## hull stays in the shot while the next boat enters through the bridge arch.
const BERTH := Vector3(1.45, 0., -.35)
const SHORE := Vector3(-.12, .70, 1.76)
const GUARD := Vector3(-2.35, .70, 2.60)
const ARCH := Vector3(4., 0., -9.)
const BOARD := Vector3(-1.57, .40, .58)

var boat_index := -1
var golden_boat := -1
var fire := .12
var hulls: Array[Node3D] = []
var crews: Array[BridgePorter] = []
var adults: Array[BridgePorter] = []
var children: Array[BridgePorter] = []
var poles: Array[MeshInstance3D] = []
var lamps: Array[OmniLight3D] = []
var plank: MeshInstance3D
var timber := StandardMaterial3D.new()
var iron := StandardMaterial3D.new()
var paper := StandardMaterial3D.new()
var embers := GPUParticles3D.new()
var flame: ShaderMaterial
var lane_x := 0.0
var guard_x := GUARD.x

func configure(passage: CampaignPassage, scenery: Node3D) -> void:
	var arch := scenery.find_child("HarbourBridge_FerryApproach_02__BridgeMasonry", true, false) as MeshInstance3D
	rotation.y = float(passage.route_samples[-1][2])
	var opening := arch.to_global(arch.get_aabb().get_center())
	opening.y = passage.ferry_deck.global_position.y - .206
	global_position = opening - basis * ARCH
	for mesh in scenery.find_children("ReturningFerry__*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).hide()
	timber.albedo_color = Color("#82725f")
	timber.albedo_texture = preload("res://assets/art/campaign/architecture_ink.png")
	timber.uv1_scale = Vector3(.48,.48,1.)
	timber.uv1_offset = Vector3(.505,.008,0.)
	timber.emission_enabled = true
	timber.emission = Color("#4f4337")
	timber.emission_energy_multiplier = .36
	timber.roughness = .92
	timber.normal_enabled = true
	timber.normal_texture = preload("res://assets/art/campaign/normals/wood_fibre.png")
	timber.normal_scale = .38
	iron.albedo_color = Color("#493b32")
	paper.albedo_color = Color("#f3c17d")
	paper.emission_enabled = true
	paper.emission = Color("#ffb454")
	paper.emission_energy_multiplier = 1.0
	# The jetty is fastened to the abutment on the right. Its river edge is also
	# the hinge of the gangplank, so walking height and plank height agree.
	var wood: Array[Material] = []
	for color in ["#95836d", "#8b7964", "#877764", "#92806e"]:
		var weathered := timber.duplicate() as StandardMaterial3D
		weathered.albedo_color = Color(color)
		wood.append(weathered)
	for i in 46:
		_box(self, Vector3(-8.2 + i * .44, .605, 3.17), Vector3(.434,.19,2.84), wood[(i*7+i/3)%4])
	for z: float in [1.94, 4.34]:
		_box(self, Vector3(1.65,.37,z), Vector3(20.6,.32,.20), timber)
		for i in 7:
			_box(self,Vector3(-8.+i*3.25,-.18,z),Vector3(.20,1.66,.22),iron)
	for i in 2:
		var hull := preload("res://assets/world/campaign/watch_ferry.glb").instantiate() as Node3D
		add_child(hull)
		hulls.append(hull)
		for part: MeshInstance3D in hull.find_children("*","MeshInstance3D",true,false):
			var source := scenery.find_child("ReturningFerry__"+str(part.name),true,false) as MeshInstance3D
			part.material_override = source.material_override
		var boatman := passage.porters[0] if i==0 else BridgePorter.new(BridgePorter.Duty.BOATMAN,passage.sun_direction)
		var child := passage.porters[1] if i==0 else BridgePorter.new(BridgePorter.Duty.CHILD,passage.sun_direction)
		if i==0:
			boatman.reparent(hull, false)
			child.reparent(self, false)
		else:
			hull.add_child(boatman)
			add_child(child)
		boatman.position = Vector3(1.62,.206,-.20)
		boatman.rotation.y = 1.22
		crews.append(boatman)
		children.append(child)
		var adult := BridgePorter.new(BridgePorter.Duty.BOATMAN,passage.sun_direction)
		add_child(adult)
		adults.append(adult)
		poles.append(_box(hull,Vector3.ZERO,Vector3(.045,3.15,.045),timber))
		_box(hull,Vector3(-1.11,.98,-.48),Vector3(.047,1.48,.047),iron)
		_box(hull,Vector3(-1.02,1.72,-.48),Vector3(.24,.045,.06),iron)
		lamps.append(_lantern(hull,Vector3(-.92,1.49,-.48)))
	plank = _box(self, Vector3.ZERO, Vector3(.74,.085,1.), timber)
	var fire_sheet := scenery.find_child("NightFire_shore_0__Fire",true,false) as MeshInstance3D
	flame = fire_sheet.material_override as ShaderMaterial
	var ash := ParticleProcessMaterial.new()
	ash.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	ash.emission_box_extents = Vector3(5.,.75,2.7)
	ash.direction = Vector3(-.56,1.,.18)
	ash.spread = 26.
	ash.initial_velocity_min = .45
	ash.initial_velocity_max = .92
	ash.gravity = Vector3(-.08,.24,0.)
	ash.scale_min = .45
	ash.scale_max = 1.
	var fleck := SphereMesh.new()
	fleck.radial_segments = 5
	fleck.rings = 2
	fleck.radius = .020
	fleck.height = .062
	fleck.material = paper
	embers.amount = 38
	embers.lifetime = 3.5
	embers.process_material = ash
	embers.draw_pass_1 = fleck
	add_child(embers)
	embers.position = Vector3(3.5,1.8,-3.)
	embers.emitting = false
	_lantern(self,Vector3(-5.15,2.45,1.93))
	_box(self,Vector3(-5.15,1.28,1.93),Vector3(.10,1.85,.10),iron)

func _box(parent: Node3D, at: Vector3, size: Vector3, pigment: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = pigment
	parent.add_child(part)
	part.position = at
	return part

func _lantern(parent: Node3D, at: Vector3) -> OmniLight3D:
	var body := MeshInstance3D.new()
	var shade := SphereMesh.new()
	shade.radius = .142
	shade.height = .35
	shade.radial_segments = 12
	shade.rings = 7
	body.mesh = shade
	body.material_override = paper
	parent.add_child(body)
	body.position = at
	for y: float in [-.164,.164]:
		_box(parent, at+Vector3.UP*y, Vector3(.19,.043,.18), iron)
	var light := OmniLight3D.new()
	light.light_color = Color("#ffc47c")
	light.light_energy = 1.6
	light.omni_range = 4.
	parent.add_child(light)
	light.position = at
	return light

func pose(ms: float, passage: CampaignPassage) -> void:
	var index := maxi(0,boat_index)
	var clock := (index * float(EndlessScore.LENGTH_MS) + ms) * .001
	var phase := ms * .001
	var next := (index+1)%2
	_pose_ferry(index%2, phase, clock)
	var other_age := phase+32. if phase<12. and index>0 else phase-32.
	_pose_ferry(next, other_age, clock)
	var age := phase+32. if index>0 and phase<1. else phase
	var stowed := 1.-smoothstep(4.,6.,age) + smoothstep(31.43,32.34,age)
	var docked := hulls[(index-1)%2 if age>32. and index>0 else index%2]
	var end := docked.position+docked.basis*BOARD
	var resting_end := BERTH+BOARD
	var reach := SHORE.distance_to(resting_end)
	var flat := Vector3(resting_end.x-SHORE.x,0.,resting_end.z-SHORE.z).normalized()
	var pitch := lerpf(asin(clampf((end.y-SHORE.y)/reach,-1.,1.)), PI-.065, stowed)
	var tip := SHORE+(flat*cos(pitch)+Vector3.UP*sin(pitch))*reach
	plank.position = (SHORE+tip)*.5 - Vector3.UP*.041
	plank.basis = Basis.looking_at((tip-SHORE).normalized(),Vector3.UP).scaled_local(Vector3(1.,1.,reach))
	embers.emitting = fire >= .60
	embers.amount_ratio = maxf(0.,(fire-.42)*1.7)
	var fever := passage.stage._fever_blend_smooth
	flame.set_shader_parameter("intensity",clampf((fire-.13)*1.17 + .18*fever,0.,1.))
	for lamp in lamps: lamp.light_energy = 1.55+2.1*fever
	var ripple_age := (index-golden_boat)*32. + phase - 31.5
	var ring_center := to_global(BERTH+Vector3(-1.52,0.,.47))
	passage.water_ink.set_shader_parameter("departure_ring",Vector3(ring_center.x,ring_center.z,ripple_age if golden_boat>=0 else -1.))
	var glow := to_global(BERTH)
	passage.water_ink.set_shader_parameter("watch_fire",Vector3(glow.x,glow.z,fire))

func _pose_ferry(slot: int, age: float, clock: float) -> void:
	var visible_now := age >= -8. and age < 43.
	var hull := hulls[slot]
	hull.visible = visible_now
	adults[slot].visible = visible_now and age >= 4.
	children[slot].visible = visible_now and age >= 20.
	if not visible_now: return
	var incoming := smoothstep(-1.4, 5.1, age)
	var outgoing := smoothstep(0., 1., clampf((age-31.5)/10.,0.,1.))
	var at := (ARCH+Vector3(1.8,0.,-8.2)).bezier_interpolate(ARCH+Vector3(0.,0.,1.7), BERTH+Vector3(3.5,0.,0.), BERTH, incoming)
	at += Vector3(-17.*outgoing,0.,-3.2*outgoing*outgoing)
	at.y += .035*sin(clock*2.2+slot) + .016*cos(clock*1.3)
	hull.position = at
	hull.rotation = Vector3(.008*sin(clock*1.9+slot), 1.48*(1.-incoming)-.32*outgoing, .009*cos(clock*2.))
	var boatman := crews[slot]
	boatman.pose(0.,0.,.4,clock)
	var push := smoothstep(30.95,31.52,age)*(1.-smoothstep(31.65,32.65,age))
	var stroke := .5+.5*sin(clock*2.4)
	boatman.rig["Torso"].rotation.x -= .12+.20*push
	boatman.rig["ShoulderR"].rotation.x += .66+.31*stroke+.50*push
	boatman.rig["ElbowR"].rotation.x += .32+.34*push
	boatman.follow_pose(clock*1000.)
	var grip := hull.to_local(boatman.rig["WristR"].to_global(BridgePorter.PALM))
	var shaft := Vector3(-.26+.37*stroke+.52*push,1.,-.19).normalized()
	poles[slot].position = grip-.40*shaft
	poles[slot].quaternion = Quaternion(Vector3.UP,shaft)
	if adults[slot].visible: _board(adults[slot], hull, age, clock, false)
	if children[slot].visible: _board(children[slot], hull, age, clock, true)

func _board(guest: BridgePorter, hull: Node3D, age: float, clock: float, child: bool) -> void:
	var start := 24. if child else 6.
	var cross := 30.42 if child else 12.4
	var aboard := 31.34 if child else 14.35
	var entry := Vector3(8.6,.70,2.02)
	var t := smoothstep(start,cross,age)
	var at := entry.lerp(SHORE,t)
	var step := smoothstep(cross,aboard,age)
	var deck := hull.position+hull.basis*BOARD
	var stride := entry.distance_to(SHORE)*t
	var heading := SHORE-entry
	if age>=cross:
		at = SHORE.lerp(deck,step)
		stride += SHORE.distance_to(deck)*step
		heading = deck-SHORE
	if age>=aboard:
		var seat := Vector3(-1.54 if child else -1.64,.078,.26 if child else -.25)
		var settle := smoothstep(aboard,aboard+.56,age)
		at = hull.position + hull.basis * BOARD.lerp(seat,settle)
		stride += BOARD.distance_to(seat)*settle
		heading = hull.basis*(seat-BOARD)
	guest.position = at
	guest.rotation.y = atan2(-heading.x,-heading.z)
	var walking := smoothstep(start,start+.42,age)*(1.-smoothstep(aboard+.12,aboard+.62,age))
	guest.pose(stride,walking,.23 if child else .67,clock)
	guest.follow_pose(clock*1000.)

