class_name EndlessBoatLayer
extends Node3D

## One ferry runs downriver. The other hull belongs to the pursuer.
const SHORE := Vector3(0., .70, 1.76)
const GUARD := Vector3(-2.35, .70, 2.60)
const ARCH := Vector3(4., 0., -9.)
const BOARD := Vector3(-1.57, .40, .58)
const ROUTE_METRE := .004
const RESCUE_VIEW_MS := 3700.
const PAPER_FERRY := preload("res://assets/art/campaign/chase_ferry_side.png")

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
var _paper_view := Node2D.new()
var _shore_foot := Vector3.ZERO
var _foothold := Vector3.ZERO
var _guest_notes: Array[Dictionary] = []
var _paper_foot := Vector2.ZERO
var _paper_rect := Rect2()
var _paper_alpha := 1.
var _rival := false
var _closing_bridge := Node3D.new()
var _rope := MeshInstance3D.new()
var _rival_plank: MeshInstance3D
var _rope_active := false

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
	for color_index in wood.size():
		var tiles := MultiMesh.new()
		tiles.transform_format = MultiMesh.TRANSFORM_3D
		var panel := BoxMesh.new()
		panel.size = Vector3(.535,.19,2.84)
		panel.material = wood[color_index]
		tiles.mesh = panel
		tiles.instance_count = 42
		for i in tiles.instance_count:
			var at := Vector3(-45. + (i*4 + color_index)*.54, .605, 3.17)
			tiles.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		var boards := MultiMeshInstance3D.new()
		boards.multimesh = tiles
		add_child(boards)
	for z: float in [1.94, 4.34]:
		_box(self, Vector3(0.,.37,z), Vector3(90.5,.32,.20), timber)
		for i in 22:
			_box(self,Vector3(-43.+i*4.,-.18,z),Vector3(.20,1.66,.22),iron)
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
	_rival_plank = _box(self, Vector3.ZERO, Vector3(.69,.085,1.), timber)
	var cord := CylinderMesh.new()
	cord.top_radius = .022
	cord.bottom_radius = .022
	cord.height = 1.
	cord.radial_segments = 7
	_rope.mesh = cord
	_rope.material_override = paper
	add_child(_rope)
	add_child(_closing_bridge)
	for i in 8:
		_box(_closing_bridge, Vector3(i*.28,.0,0.), Vector3(.272,.13,2.65), wood[i%4])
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
	for x: float in [-36.5, -26.2, -15.8, -5.15, 7.1, 18., 29., 41.5]:
		_lantern(self, Vector3(x,2.45,1.93))
		_box(self,Vector3(x,1.28,1.93),Vector3(.10,1.85,.10),iron)
	_paper_view.z_index = 2
	passage.stage.add_child(_paper_view)
	_paper_view.draw.connect(_draw_paper)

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
	var stage := passage.stage
	var clock := ms * .001
	var foot := stage.terrain.position_at_time(ms)
	var along := guard_x + (foot.x - lane_x) * ROUTE_METRE
	_paper_foot = foot
	_paper_rect = passage.area
	_paper_alpha = 1. - passage.coverage
	_paper_view.visible = _paper_alpha > .001
	if _paper_view.visible: _paper_view.queue_redraw()
	_foothold = Vector3(along, GUARD.y, GUARD.z)
	var ahead := 1.10 + .20 * sin(clock*.8)
	_pose_ferry(0, Vector3(along + ahead, 0., -.03), clock)
	var decks := (ms >= 40700. and ms < 55000.) or (ms >= 82500. and ms < 99000.)
	_rival = decks
	hulls[1].visible = decks
	_rival_plank.hide()
	if decks:
		var entry := 40700. if ms < 60000. else 82500.
		var near := smoothstep(entry, entry + 6200., ms)
		_pose_ferry(1, Vector3(along + lerpf(-7.0, 1.2, near), 0., lerpf(-6.2, -2.5, near)), clock)
		if near > .65:
			var outer := hulls[1].position + hulls[1].basis * Vector3(.8,.41,.55)
			var inner := hulls[0].position + hulls[0].basis * Vector3(.68,.414,-.55)
			_lay_plank(_rival_plank, outer, inner)
	_guest_notes.clear()
	for note: Dictionary in stage.judge_engine.notes:
		var contact := float(note["time_ms"])
		if contact > ms + RESCUE_VIEW_MS: break
		if contact < ms - 1850. or str(note["rescue_role"]).is_empty(): continue
		_guest_notes.append(note)

	plank.hide()
	for i in 2:
		var roles := ["main", "optional"]
		for optional in 2:
			var guest := children[i] if optional else adults[i]
			guest.hide()
			if i != 0: continue
			for note: Dictionary in _guest_notes:
				if note["rescue_role"] != roles[optional]: continue
				_pose_guest(guest, note, ms, clock, stage)
				break
	if stage.chase_deck > .03 and not plank.visible:
		_lay_plank(plank, Vector3(along-.42, SHORE.y, SHORE.z), hulls[0].position + hulls[0].basis * BOARD)
	_rope_active = stage.judge_engine.rope_qte_active
	_rope.visible = _rope_active
	if _rope_active:
		var stern := hulls[0].position + hulls[0].basis * Vector3(-1.8,.62,.64)
		var offer := Vector3(along + stage.chase_offset * ROUTE_METRE, 1.14, 2.12)
		var across := offer - stern
		_rope.position = (stern + offer) * .5
		_rope.basis = Basis(Quaternion(Vector3.UP, across.normalized())).scaled_local(Vector3(1., across.length(), 1.))

	_closing_bridge.visible = ms >= 100000. and ms <= 112000.
	if _closing_bridge.visible:
		var opening := smoothstep(107000., 112000., ms)
		var fixed_x := guard_x + (stage._time_ms_to_horizontal(107000.) - lane_x) * ROUTE_METRE
		_closing_bridge.position = Vector3(fixed_x, .48, -.72 - opening * 4.)
		_closing_bridge.rotation.y = -.84 * opening
	embers.emitting = fire >= .52
	embers.amount_ratio = maxf(0., (fire-.38)*1.6)
	var fever := stage._fever_blend_smooth
	flame.set_shader_parameter("intensity",clampf((fire-.13)*1.17 + .18*fever,0.,1.))
	lamps[0].light_energy = 1.55 + 2.1 * fever
	passage.water_ink.set_shader_parameter("watch_fire", Vector3(hulls[0].global_position.x, hulls[0].global_position.z, fire))


func _pose_ferry(slot: int, at: Vector3, clock: float) -> void:
	var hull := hulls[slot]
	hull.show()
	at.y += .035*sin(clock*2.2+slot) + .016*cos(clock*1.3)
	hull.position = at
	hull.rotation = Vector3(.008*sin(clock*1.9+slot), -.07 + .024*sin(clock), .009*cos(clock*2.))
	var boatman := crews[slot]
	boatman.pose(0.,0.,.4,clock)
	var stroke := .5+.5*sin(clock*PI+slot)
	boatman.rig["Torso"].rotation.x -= .10+.17*stroke
	boatman.rig["ShoulderR"].rotation.x += .58+.51*stroke
	boatman.rig["ElbowR"].rotation.x += .31+.30*stroke
	boatman.follow_pose(clock*1000.)
	var grip := hull.to_local(boatman.rig["WristR"].to_global(BridgePorter.PALM))
	var shaft := Vector3(-.46+.76*stroke,1.,-.24).normalized()
	poles[slot].position = grip-.40*shaft
	poles[slot].quaternion = Quaternion(Vector3.UP,shaft)


func _pose_guest(guest: BridgePorter, note: Dictionary, ms: float, clock: float, stage: GameStage) -> void:
	var t := float(note["time_ms"])
	var optional: bool = note["rescue_role"] == "optional"
	var shore_x := guard_x + (stage._time_ms_to_horizontal(t) - lane_x) * ROUTE_METRE
	_shore_foot = Vector3(shore_x - .52, SHORE.y, SHORE.z)
	var entry := _shore_foot + Vector3(-3.2 if optional else 2.5, 0., 1.95)
	var to_shore := smoothstep(t - RESCUE_VIEW_MS, t - 170., ms)
	var landing: bool = note["state"] == "completed"
	var to_boat := smoothstep(t, t + Conductor.get_ms_per_beat(), ms) if landing else 0.
	var deck := hulls[0].position + hulls[0].basis * BOARD
	var heading := (_shore_foot - entry).lerp(deck - _shore_foot, to_boat)
	guest.show()
	guest.position = entry.lerp(_shore_foot, to_shore).lerp(deck, to_boat)
	if to_boat >= 1.:
		var sit := smoothstep(t + 500., t + 1350., ms)
		guest.position = hulls[0].position + hulls[0].basis * BOARD.lerp(Vector3(-.25, .40, -.15 if optional else .10), sit)
		heading = hulls[0].basis.x
	if absf(t - ms) < 1200.: _lay_plank(plank, _shore_foot, deck)
	var walk := smoothstep(t - RESCUE_VIEW_MS, t - 3100., ms) * (1. - smoothstep(t - 500., t, ms))
	walk = maxf(walk, sin(PI * to_boat))
	guest.rotation.y = atan2(-heading.x, -heading.z)
	guest.pose(entry.distance_to(_shore_foot)*to_shore + deck.distance_to(_shore_foot)*to_boat,
		walk, .23 if optional else .67,clock)
	var give_hand := smoothstep(t - 560., t - 100., ms) * (1. - smoothstep(t + 130., t + 520., ms))
	guest.rig["ShoulderR"].rotation.x -= .76 * give_hand
	guest.rig["ElbowR"].rotation.x -= .21 * give_hand
	guest.follow_pose(clock*1000.)


func _lay_plank(wood: MeshInstance3D, bank: Vector3, deck: Vector3) -> void:
	var diff := deck - bank
	wood.show()
	wood.position = (bank + deck) * .5 - Vector3.UP * .043
	wood.basis = Basis.looking_at(diff.normalized(), Vector3.UP).scaled_local(Vector3(1., 1., diff.length()))


func hide_paper() -> void:
	_paper_view.hide()


func _draw_paper() -> void:
	var boat := _paper_foot + Vector2(230., -61.)
	var line := Color("#292f36")
	var lantern := Color("#f0b15f")
	_paper_view.modulate.a = _paper_alpha
	if _rival:
		_paper_view.draw_texture_rect(PAPER_FERRY, Rect2(boat + Vector2(-49., -115.), Vector2(259., 76.)),
			false, Color(1.,1.,1.,.74))
		_paper_view.draw_circle(boat + Vector2(100.,-110.), 5., Color("#cf8165"))
	var ground := _paper_foot.y + 8.
	var left := _paper_rect.position.x - 180.
	var right := _paper_rect.end.x + 180.
	var water_bottom := _paper_rect.end.y + 24.
	_paper_view.draw_primitive(PackedVector2Array([Vector2(left,ground+60.),Vector2(right,ground+60.),
		Vector2(right,water_bottom),Vector2(left,water_bottom)]),
		PackedColorArray([Color("#324655"),Color("#324655"),Color("#202e3b"),Color("#202e3b")]), PackedVector2Array())
	_paper_view.draw_rect(Rect2(left, ground-31., right-left, 95.), Color("#4a4541"))
	_paper_view.draw_line(Vector2(left, ground-30.), Vector2(right,ground-30.), Color("#756859"), 3., true)
	_paper_view.draw_line(Vector2(left, ground+61.), Vector2(right,ground+61.), Color("#191d20"), 5., true)
	for i in range(floori(left/86.), ceili(right/86.)):
		var x := float(i) * 86.
		_paper_view.draw_line(Vector2(x+9.,ground-30.), Vector2(x-13.,ground+61.), Color("#242628"), 2., true)
		var grain := 8. * sin(float(i)*3.81)
		_paper_view.draw_line(Vector2(x+18.,ground+20.+grain), Vector2(x+42.,ground+12.+grain), Color("#665a4c"), 1.5, true)
		if i % 7 == 1:
			var post := Vector2(x,ground-23.)
			_paper_view.draw_line(post,post+Vector2(0.,-112.),line,6.,true)
			_paper_view.draw_circle(post+Vector2(0.,-108.), 25., Color(.95,.62,.28,.095))
			_paper_view.draw_rect(Rect2(post+Vector2(-7.,-116.),Vector2(14.,17.)),lantern)
		if i % 3 == 0:
			_paper_view.draw_line(Vector2(x-13.,ground+61.), Vector2(x-20.,ground+151.), line, 13., true)
			_paper_view.draw_line(Vector2(x-35.,ground+151.), Vector2(x+9.,ground+151.), Color("#455a67"), 2., true)
	_paper_view.draw_texture_rect(PAPER_FERRY, Rect2(boat + Vector2(-171., -95.), Vector2(342., 101.)), false)
	var lamp := boat + Vector2(-121.,-76.)
	_paper_view.draw_line(lamp + Vector2(-11.,0.), lamp + Vector2(-11.,48.), line, 4., true)
	_paper_view.draw_circle(lamp, 23., Color(.95,.62,.28,.12))
	_paper_view.draw_rect(Rect2(lamp - Vector2(9.,10.), Vector2(18.,20.)), lantern)
	if plank.visible:
		_paper_view.draw_line(boat + Vector2(-132.,-10.), _paper_foot + Vector2(85.,-20.), Color("#857867"), 11., true)
	for step in 4:
		var offset := float(step) * 32.
		_paper_view.draw_line(boat + Vector2(-135.-offset, 10.+step*6), boat + Vector2(-62.-offset,10.+step*6),
			Color(.61,.70,.70,.25-.04*step), 2., true)
	if _rope_active:
		_paper_view.draw_polyline(PackedVector2Array([boat + Vector2(-169.,2.), boat + Vector2(-235.,21.),
			_paper_foot + Vector2(-145.,-23.)]), lantern, 4., true)
	for note: Dictionary in _guest_notes:
		if note["state"] in ["completed", "missed"]: continue
		var delta_ms := float(note["time_ms"]) - Conductor.song_time_ms
		var x := clampf(delta_ms*.18, -65., 365.)
		if note["rescue_role"] == "optional": x = -x
		var at := _paper_foot + Vector2(x, 12.)
		_paper_view.draw_line(at + Vector2(0.,-54.), at, line, 15., true)
		_paper_view.draw_circle(at + Vector2(0.,-68.), 12., line)
		_paper_view.draw_circle(at + Vector2(18.,-32.), 6., lantern)

