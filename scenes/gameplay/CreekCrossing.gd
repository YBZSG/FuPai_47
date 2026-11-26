class_name CreekCrossing
extends Node2D

const SET := preload("res://scenes/gameplay/CreekSet.tscn")
const BANK_ART := preload("res://assets/art/creek_side_painting.png")
const ROOF_PIN := Vector3(-8.20,5.449,-74.875)
const PAINTED_PIN := Vector2(.535,.407)
var painted_bank := Sprite2D.new()
var terrain: RouteTerrain
var landings := PackedVector2Array()
var stones := PackedVector3Array()
var first_ms := 0.0
var last_ms := 0.0
var bank_end_ms := 0.
var bank_wash := 0.
var bank_foreground := 1.
var costume := ShaderMaterial.new()
var turn := 0.0
var coverage := 0.0
var eye := Vector2.ZERO
var area := Rect2()
var view := SubViewport.new()
var paper := Sprite2D.new()
var print_material := ShaderMaterial.new()
var traveler_2d_alpha := 1.0
var foot_screen := Vector2.ZERO
var shale: Array[ShaderMaterial] = []
var reflected := SubViewport.new()
var mirror := Camera3D.new()
var camera: Camera3D
var figure: Node3D
var duel: CreekDuel
var joints: Dictionary[String,Node3D] = {}
var ink := ShaderMaterial.new()
var falls := ShaderMaterial.new()
var water: ShaderMaterial
var foot := Vector3.ZERO
var heading := 0.0
var blade := ImmediateMesh.new()
var sweep: Array[Dictionary] = []

func configure(route: RouteTerrain, notes: Array) -> void:
	terrain = route
	for i in route.spans.size():
		if route.spans[i]["kind"] == "stone":
			if landings.is_empty(): first_ms = float(route.spans[i]["a"])
			last_ms = float(route.spans[i]["b"])
			landings.append(route.footprints[i])
			if i+1 == route.spans.size() or route.spans[i+1]["kind"] != "stone":
				landings.append(route.footprints[i+1])
	bank_end_ms = last_ms
	for span: Dictionary in route.spans:
		if float(span["a"])<last_ms: continue
		if span["kind"]!="pine": break
		bank_end_ms = float(span["b"])
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	var world := SET.instantiate() as Node3D
	view.add_child(world)
	camera = world.get_node("Follow")
	figure = world.get_node("Swordsman")
	for node in figure.find_children("*","Node3D",true,false):
		joints[str(node.name)] = node as Node3D
	for i in landings.size():
		var rock := world.find_child("Stone%02d"%i,true,false) as Node3D
		stones.append(rock.global_position)
	ink.shader = preload("res://scenes/gameplay/CreekInk.gdshader")
	ink.set_shader_parameter("side_paint",BANK_ART)
	ink.set_shader_parameter("pigment",preload("res://assets/art/valley_rock_wash.png"))
	for mesh: MeshInstance3D in world.get_node("Landscape").find_children("*","MeshInstance3D",true,false):
		mesh.material_override = ink
	var bark := ink.duplicate() as ShaderMaterial
	bark.set_shader_parameter("old_wood",true)
	bark.set_shader_parameter("pigment",preload("res://assets/art/creek_cliff_ink.png"))
	for timber: String in ["PineGroves","AncientPineWood"]:
		(world.find_child(timber,true,false) as MeshInstance3D).material_override = bark
	var bough := ShaderMaterial.new()
	bough.shader = preload("res://scenes/gameplay/CreekPine.gdshader")
	bough.set_shader_parameter("branches",preload("res://assets/art/creek_pine_bough.png"))
	(world.find_child("NeedleBoughs",true,false) as MeshInstance3D).material_override = bough
	(world.find_child("AncientPineBrush",true,false) as MeshInstance3D).material_override = bough
	var cliff := ShaderMaterial.new()
	cliff.shader = preload("res://scenes/gameplay/CreekCrag.gdshader")
	cliff.set_shader_parameter("side_paint",BANK_ART)
	cliff.set_shader_parameter("fissures",preload("res://assets/art/creek_cliff_ink.png"))
	for name3: String in ["PineLanding","LowerLedge","FallsFace","FallsShelf","ListeningRock","PavilionIsle","EntrySpur","FarSpur"]:
		var ledge := world.find_child(name3,true,false) as MeshInstance3D
		var wash := cliff.duplicate() as ShaderMaterial
		var box := ledge.get_aabb()
		wash.set_shader_parameter("center",ledge.to_global(box.get_center()))
		wash.set_shader_parameter("extent",box.size)
		ledge.material_override = wash
	var ridge := cliff.duplicate() as ShaderMaterial
	ridge.set_shader_parameter("distant_ridge",true)
	ridge.set_shader_parameter("grove_floor",preload("res://assets/art/creek_root_wash.png"))
	(world.find_child("InkMountain",true,false) as MeshInstance3D).material_override = ridge
	falls.shader = preload("res://scenes/gameplay/CreekFall.gdshader")
	(world.find_child("SpringCascade",true,false) as MeshInstance3D).material_override = falls
	for profile: Array in preload("res://assets/art/creek_rocks.json").data["wash_bounds"]:
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://scenes/gameplay/CreekShale.gdshader")
		paint.set_shader_parameter("painted",preload("res://assets/art/valley_stones.png"))
		var stripes := PackedVector3Array()
		for v: Array in profile: stripes.append(Vector3(v[0],v[1],v[2]))
		paint.set_shader_parameter("bounds",stripes)
		shale.append(paint)
	for i in stones.size():
		(world.find_child("Stone%02d"%i,true,false) as MeshInstance3D).material_override = shale[i%shale.size()]
	var bank := shale[0].duplicate() as ShaderMaterial
	bank.set_shader_parameter("bank",true)
	(world.find_child("ShaleBanks",true,false) as MeshInstance3D).material_override = bank
	var trace := MeshInstance3D.new()
	trace.mesh = blade
	var liquid := StandardMaterial3D.new()
	liquid.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	liquid.vertex_color_use_as_albedo = true
	liquid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	liquid.cull_mode = BaseMaterial3D.CULL_DISABLED
	trace.material_override = liquid
	world.add_child(trace)
	costume.shader = preload("res://scenes/gameplay/CreekTravelerInk.gdshader")
	costume.set_shader_parameter("wash",preload("res://assets/art/costume_brush_wash.png"))
	for mesh: MeshInstance3D in figure.find_children("*","MeshInstance3D",true,false):
		mesh.material_override = costume
	# Match the triangular brim, short jacket and streaming scarf of the side-view drawing.
	for brim: String in ["DryBrim","StrawHat"]:
		joints[brim].scale *= Vector3(.90,.87,1.03)
	joints["ScarfFoldL"].scale.z *= 1.13
	joints["ScarfFoldR"].scale.z *= 1.09
	duel = world.get_node("Duel")
	duel.configure(world,stones,first_ms,last_ms,notes,costume)
	reflected.world_3d = view.find_world_3d()
	reflected.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(reflected)
	reflected.add_child(mirror)
	mirror.cull_mask = 1
	mirror.far = camera.far
	mirror.fov = camera.fov
	water = (world.get_node("Stream") as MeshInstance3D).material_override as ShaderMaterial
	water.set_shader_parameter("pigment",preload("res://assets/art/creek_water_pigment.png"))
	water.set_shader_parameter("stones",stones)
	water.set_shader_parameter("reflection",reflected.get_texture())
	water.set_shader_parameter("side_paint",BANK_ART)
	print_material.shader = preload("res://scenes/gameplay/CreekPrint.gdshader")
	paper.material = print_material
	paper.texture = view.get_texture()
	paper.centered = false
	paper.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	paper.show_behind_parent = true
	paper.hide()
	add_child(paper)
	painted_bank.texture = BANK_ART
	painted_bank.centered = false
	painted_bank.z_index = -2
	painted_bank.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var paper_ink := ShaderMaterial.new()
	paper_ink.shader = preload("res://scenes/gameplay/CreekPainting.gdshader")
	painted_bank.material = paper_ink
	painted_bank.hide()
	add_child(painted_bank)

func _slot(x: float) -> float:
	return clampf((x-landings[0].x)/(landings[1].x-landings[0].x),0,stones.size()-1)

func to_world(p: Vector2) -> Vector3:
	var slot := _slot(p.x)
	var i := floori(slot)
	var j := mini(i+1,stones.size()-1)
	var u := slot-i
	var at := stones[i].lerp(stones[j],u)
	at.x = lerpf(stones[i].x,stones[j].x,smoothstep(0,1,u))
	at.z = -(p.x-landings[0].x)*.01
	at.y += (lerpf(landings[i].y,landings[j].y,u)-p.y)*.016
	return at

static func smootherstep(a: float,b: float,value: float) -> float:
	var t := clampf((value-a)/(b-a),0,1)
	return t*t*t*(t*(t*6.-15.)+10.)

func bank_pan(ms: float) -> float:
	return smoothstep(first_ms-2050,first_ms-1050,ms)*(1.-smoothstep(first_ms-700,first_ms+750,ms)) + smoothstep(last_ms-1100,last_ms-250,ms)*(1.-smoothstep(last_ms+250,last_ms+1000,ms))

func set_view(ms: float, p: Vector2, rect: Rect2, actor: Player, sage_position: Vector2) -> void:
	coverage = smootherstep(first_ms-1450,first_ms+100,ms)*(1.-smootherstep(last_ms-580,last_ms+760,ms))
	turn = smootherstep(first_ms-1350,first_ms+1860,ms)*(1.-smootherstep(last_ms-1980,last_ms+700,ms))
	area = rect
	eye = p
	queue_redraw()
	var ashore := ms>=last_ms-1400.
	bank_wash = (1.-smootherstep(bank_end_ms-1500.,bank_end_ms+1800.,ms)) if ashore else 0.
	bank_foreground = smootherstep(last_ms-300.,last_ms+1320.,ms) if ashore else 1.
	var scenery := maxf(coverage,bank_wash)
	var painted := smootherstep(last_ms+210.,last_ms+1420.,ms) if ashore else 0.
	var live := scenery > .001 and painted<1.
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	reflected.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	paper.visible = live
	paper.z_index = -2 if ashore else 0
	painted_bank.visible = painted*bank_wash>.001
	if scenery<=.001:
		traveler_2d_alpha = 1.0
		sweep.clear()
		return
	var actors_visible := coverage>.001
	figure.visible = actors_visible
	duel.visible = actors_visible and not duel.contacts.is_empty()
	costume.set_shader_parameter("leaving",coverage if ashore else 1.)
	var actual := get_viewport().get_texture().get_size()
	var pixels := Vector2i((actual*minf(1.0,1440.0/actual.x)).round())
	if view.size != pixels:
		view.size = pixels
		reflected.size = Vector2i(maxi(128,pixels.x/3),maxi(80,pixels.y/3))
	paper.position = area.position
	paper.scale = area.size/Vector2(pixels)
	print_material.set_shader_parameter("reveal",scenery)
	foot = to_world(p)
	var bar := (ms-first_ms)/2000.0
	var angle := deg_to_rad(49.+6.*smoothstep(.8,4.1,bar)-5.*smoothstep(4.4,6.8,bar))
	var radius := 9.65
	var focus := Vector3(foot.x*.28,1.51,foot.z-4.10)
	var chase_eye := Vector3(foot.x*.37+radius*cos(angle),3.34,foot.z+radius*sin(angle))
	var chase := Basis.looking_at(focus-chase_eye)
	var side_view := Basis.looking_at(Vector3(-1,-.045,0))
	var orbit := side_view.slerp(chase,turn)
	var chase_local := chase.inverse()*(foot-chase_eye)
	var aspect := area.size.x/area.size.y
	var chase_plane := Vector2(aspect,-1.)*tan(deg_to_rad(41.*.5))
	var flat_depth := 8.8
	var flat_half_height := area.size.y*1.82/(2.*137.)
	var half_angle := lerpf(atan(flat_half_height/flat_depth),deg_to_rad(41.*.5),turn)
	camera.fov = rad_to_deg(2.*half_angle)
	var plane_scale := Vector2(aspect,-1.)*tan(half_angle)
	var flat_uv := (p-area.position)/area.size
	var chase_uv := Vector2(.5,.5)+Vector2(chase_local.x,chase_local.y)/(-2.*chase_local.z*chase_plane)
	foot_screen = flat_uv.lerp(chase_uv,turn)
	# Match the 2D painted figure's height in logical pixels before the lens comes closer.

	var depth := lerpf(flat_depth,-chase_local.z,turn)
	var film := (foot_screen-Vector2(.5,.5))*2.*plane_scale*depth
	camera.transform = Transform3D(orbit,foot-orbit*Vector3(film.x,film.y,-depth))
	var exchange := 0.
	var attack_age := 0.
	var form := 0
	var target := foot
	if not duel.contacts.is_empty():
		form = duel.exchange_at(ms)
		attack_age = ms-duel.contacts[form]
		exchange = smootherstep(-940.,-350.,attack_age)*(1.-smootherstep(190.,790.,attack_age))
		target = duel.perches[duel.slots[form]]
		if exchange>0.:
			var center := foot.lerp(target,.47)+Vector3.UP*1.08
			var distance: float = [6.7,6.0,5.85][form]
			var height: float = [1.20,.78,1.02][form]
			var close := 0.
			if form==2 and duel.hit_beat==duel.contacts[form]:
				var since_hit := ms-duel.hit_ms
				close = smootherstep(0.,165.,since_hit)*(1.-smootherstep(245.,675.,since_hit))
			distance = lerpf(distance,4.02,close)
			center.y += .20*close
			var seat := center+Vector3(1.12-.78*close,height-.45*close,distance)
			camera.position = camera.position.lerp(seat,exchange)
			var shot := Basis.looking_at(center-seat)
			camera.basis = orbit.slerp(shot,exchange)
			camera.fov = lerpf(camera.fov,lerpf(37.,32.,close),exchange)
	if ashore:
		var bank_mix := smootherstep(last_ms-430.,last_ms+450.,ms)
		var across := maxf(0.,(p.x-landings[-1].x)*.01)
		var advance := 10.5*(1.-exp(-across/10.5))
		var seat := stones[-1]+Vector3(9.5,4.40+.054*advance,-4.85-advance)
		var local_sight := camera.basis.inverse()*(foot-camera.position).normalized()
		camera.position = camera.position.lerp(seat,bank_mix)
		# Aim at the same point on the film with yaw and pitch only. A free
		# rotation between sight rays banks the entire horizon during the landing.
		var sight := (foot-camera.position).normalized()
		var yz := Vector2(local_sight.y,local_sight.z).length()
		var pitch := asin(clampf(sight.y/yz,-1.,1.))-atan2(local_sight.y,-local_sight.z)
		var tilted := Basis(Vector3.RIGHT,pitch)*local_sight
		var pan := atan2(-sight.x,-sight.z)-atan2(-tilted.x,-tilted.z)
		var settle := smootherstep(last_ms+720.,last_ms+1950.,ms)
		camera.basis = Basis(Vector3.UP,lerp_angle(pan,PI*.5,settle))*Basis(Vector3.RIGHT,lerpf(pitch,-atan(.10),settle))
		camera.fov = lerpf(camera.fov,67.,settle)
	mirror.fov = camera.fov
	if painted_bank.visible:
		# The stone pavilion is the registration point in the side-view underdrawing.
		var roof := camera.unproject_position(ROOF_PIN)/Vector2(view.size)*area.size
		var scale_y := area.size.y*30.7/(-camera.to_local(ROOF_PIN).z*2.*tan(deg_to_rad(camera.fov*.5)))
		var size := Vector2(BANK_ART.get_size())*scale_y/BANK_ART.get_height()
		size *= maxf(1.,maxf(area.size.x/size.x,area.size.y/size.y))
		painted_bank.scale = size/BANK_ART.get_size()
		var corner := (roof-size*PAINTED_PIN).clamp(area.size-size,Vector2.ZERO)
		painted_bank.position = area.position+corner
		painted_bank.self_modulate.a = painted*bank_wash
		(painted_bank.material as ShaderMaterial).set_shader_parameter("clock",ms*.001)
	foot_screen = camera.unproject_position(foot)/Vector2(view.size)
	traveler_2d_alpha = paper_visibility(foot_screen-Vector2(0,68./area.size.y))
	var sight := -camera.basis.z
	mirror.position = Vector3(camera.position.x,-.18-camera.position.y,camera.position.z)
	mirror.look_at(mirror.position+Vector3(sight.x,-sight.y,sight.z))
	falls.set_shader_parameter("clock",ms*.001)
	water.set_shader_parameter("clock",ms*.001)
	ink.set_shader_parameter("foot",foot)
	for paint in shale: paint.set_shader_parameter("foot",foot)
	if not actors_visible:
		traveler_2d_alpha = 1.
		sweep.clear()
		blade.clear_surfaces()
		return
	figure.position = foot
	_pose(ms,actor,target,exchange,attack_age,form)
	duel.pose(ms,foot,to_world(sage_position),smoothstep(last_ms-1100.,last_ms-500.,ms),camera)
	var after_contact := ms-duel.hit_ms
	if after_contact>=0. and after_contact<145. and actor.state==Player.ActionState.SLASH:
		var dao := joints["Dao"]
		var toward := duel.impact-dao.global_position
		var guided := Basis.looking_at(toward.normalized(),Vector3.UP)*Basis(Vector3.RIGHT,-.18)
		dao.global_basis = dao.global_basis.orthonormalized().slerp(guided,1.-smoothstep(34.,145.,after_contact))
	_blade_trail(ms,actor)

func paper_visibility(uv: Vector2) -> float:
	var front := lerpf(-.21,1.21,coverage)
	return smoothstep(front-.21,front+.21,(1.-uv.x)*.69+uv.y*.31)

func project(p: Vector2) -> Vector2:
	if coverage <= .001: return p
	var wp := to_world(p)
	var pixel := camera.unproject_position(wp)/Vector2(view.size)
	return p.lerp(area.position+pixel*area.size,coverage) + (area.position+foot_screen*area.size-eye)*(1.-coverage)

func depth_scale(x: float) -> float:
	if coverage <= .001: return 1.0
	var at := to_world(Vector2(x,eye.y))
	var depth := -camera.to_local(at).z
	return lerpf(1.0,10.3/maxf(3.5,depth),coverage)

func splash(p: Vector2, strength: float) -> void:
	var at := to_world(p)
	water.set_shader_parameter("hit",Vector4(at.x,at.z,Conductor.song_time_ms*.001,strength))

func sink(amount: float) -> void:
	figure.position = foot-Vector3.UP*amount
	figure.rotation.z = amount*.32

func _pose(ms: float, actor: Player, opponent: Vector3, exchange: float, attack_age: float, form: int) -> void:
	var hop := (ms-first_ms)*(stones.size()-1)/(last_ms-first_ms)
	var i := clampi(floori(hop),0,stones.size()-2)
	var u := clampf(hop-i,0,1)
	var hop_weight := smoothstep(first_ms-270,first_ms-25,ms)
	if ms > last_ms:
		i = stones.size()-1
		u = maxf(0,actor.jump_phase)
		hop_weight = 1.0 if actor.jump_phase>=0 else 1.0-smoothstep(last_ms,last_ms+270,ms)
	var left_supports := i%2==0
	var side := -1.0 if left_supports else 1.0
	var previous := maxi(0,i-1)
	var next := mini(i+1,stones.size()-1)
	var prior_yaw := -atan2(stones[i].x-stones[previous].x,3.90)
	var next_yaw := -atan2(stones[next].x-stones[i].x,3.90)
	heading = lerp_angle(prior_yaw,next_yaw,smootherstep(.01,.37,u))*hop_weight
	var path_heading := heading
	var facing := opponent-foot
	heading = lerp_angle(heading,atan2(-facing.x,-facing.z),exchange*.94)
	figure.rotation = Vector3(0,heading,0)

	var stride := actor.stride_phase*PI*.5
	var flight := sin(PI*smoothstep(.10,.91,u))
	var drive := smoothstep(.07,.23,u)*(1.-smoothstep(.23,.56,u))
	# Begin absorbing the next landing before touchdown; release that same load on push-off.
	var compress := .085*(1.-smoothstep(.035,.22,u))+.054*sin(PI*clampf(u/.21,0.,1.))+.085*smootherstep(.77,.98,u)
	var sprint := smoothstep(.15,.72,actor.run_drive)
	var ground_hip := lerpf(.765+.045*pow(sin(stride),2.),.72-.030*cos(2.*stride),sprint)
	var hip_y := lerpf(ground_hip,.755-compress+.105*drive+.042*flight,hop_weight)
	var weight_shift := lerpf(.024*sin(stride),side*.059*cos(PI*u),hop_weight)
	joints["Pelvis"].position = Vector3(weight_shift,hip_y,0)

	var attacking := actor.state in [Player.ActionState.SLASH,Player.ActionState.FRENZY]
	joints["Dao"].rotation = Vector3.ZERO
	var ready := smoothstep(-860.,-360.,attack_age)*(1.-smoothstep(-100.,150.,attack_age))*exchange
	var release := 0.
	if exchange>0. and duel.hit_beat==duel.contacts[form]:
		release = (1.-smoothstep(65.,385.,ms-duel.hit_ms))*exchange
	joints["Dao"].visible = attacking or actor.state==Player.ActionState.PARRY or ready>.08 or release>.02
	joints["SheathedGrip"].visible = not joints["Dao"].visible
	var age := 1.-actor._slash_alpha
	var contact := (1.-smoothstep(.47,1.,age)) if attacking else 0.
	var follow := smoothstep(0,.28,age)*contact
	var cut_side := -1. if actor._slash_dir=="left" else 1.
	var recoil := actor._hurt_flash
	var twist := lerpf(.19*sin(stride),side*(.20*cos(PI*u)+.19*drive),hop_weight)
	var lean := lerpf(-maxf(.025,InkRun.torso_lean(stride/TAU,0.,actor.run_drive)),-.19-.32*drive-.25*flight+.13*smoothstep(.66,.91,u),hop_weight)
	twist += ready*(.78 if form!=1 else -.52)-release*.70
	lean += .19*ready-.20*release
	joints["Torso"].rotation = Vector3(lean+.33*recoil,twist+cut_side*(.96*follow-.32*contact),weight_shift*1.45)
	joints["Head"].rotation = Vector3(-.86*lean-.045*drive,-.67*twist-.27*cut_side*follow,-weight_shift)
	for signum: float in [-1.,1.]:
		var suffix := "L" if signum<0 else "R"
		var supporting := (signum<0)==left_supports
		var airborne_z := .035+.22*smoothstep(.08,.87,u)+.23*flight if supporting else .255*(1.-smoothstep(.04,.69,u))-.51*flight+.035*smoothstep(.74,.98,u)
		var lift := .145*smoothstep(.10,.81,u)+.35*sin(PI*smoothstep(.12,.86,u)) if supporting else .145*(1.-smoothstep(.03,.47,u))+.46*flight
		var run_phase := fposmod(actor.stride_phase*.25+(.5 if signum>0. else 0.),1.)
		var run_sole := actor.run_feet[0 if signum<0. else 1]
		var roll := InkRun.shoe_pitch(run_phase,actor.run_drive)
		var pivot := .20 if roll>=0. else -.057
		var ankle_height := .055*cos(roll)+pivot*sin(roll)
		var ankle := Vector3(signum*(.108+.099*flight*hop_weight),
				lerpf(lerpf(ankle_height,.055,sprint)-run_sole.y*.0105,.055+lift,hop_weight),
				lerpf(-run_sole.x*.01+lerpf(.20-pivot*(1.-cos(roll)),.05,sprint),airborne_z,hop_weight))
		ankle = ankle.rotated(Vector3.UP,path_heading-heading)
		var lock := 0.
		if hop>=0 and hop<=stones.size()-1:
			lock = 1.-smoothstep(.045,.15,u) if supporting else smoothstep(.86,.955,u)
			var mark := stones[i if supporting else next]
			var contact_yaw := prior_yaw if supporting else next_yaw
			var offset := Vector3(signum*.108,.055,.035).rotated(Vector3.UP,contact_yaw)
			ankle = ankle.lerp(figure.to_local(mark+offset),lock)
		place_boot(joints,suffix,ankle,lerpf(-roll*(1.-sprint),(.35*lift-.22*drive)*(1.-lock),hop_weight))

		var running_arm := InkRun.arm_angles(run_phase,actor.run_drive)
		var sweep_arm := lerpf(running_arm.x,signum*side*(.84*cos(PI*u)-.95*sin(TAU*u)),hop_weight)
		var arm := Vector3(.19+sweep_arm,0.,signum*(.22+.21*flight*hop_weight))
		arm.x -= (.76 if signum<0. else .14)*flight*hop_weight
		var elbow := Vector3(.78+.40*maxf(0.,sweep_arm)-.28*flight*hop_weight,signum*.13,0.)
		elbow.x = lerpf(running_arm.y-running_arm.x,elbow.x,hop_weight)
		var wrist := Vector3(-.22,.08*signum,0.)
		if signum<0.:
			arm += Vector3(-.35,.25,-.52)*(ready+release)
		else:
			var chamber := Vector3(2.22,-.57,.87) if form!=1 else Vector3(.54,.72,1.09)
			arm = arm.lerp(chamber,ready)
			elbow = elbow.lerp(Vector3(1.12,-.31,.18),ready)
			wrist = wrist.lerp(Vector3(-.61,.78,.39),ready)
			if attacking:
				var rising := actor._slash_dir=="up"
				var overhead := actor._slash_dir=="down"
				var start_pitch := 2.52 if overhead else (.20 if rising else 1.05)
				var end_pitch := 2.24 if rising else (.16 if overhead else 1.02)
				arm = arm.lerp(Vector3(lerpf(start_pitch,end_pitch,smoothstep(0.,.34,age)),cut_side*(.67-1.5*follow),cut_side*(.26+1.17*follow)),contact)
				elbow = elbow.lerp(Vector3(.95-.87*follow,-.51+cut_side*1.26*follow,.12),contact)
				wrist += Vector3(-.72+.96*follow,cut_side*.64*follow,cut_side*.36)*contact
			elif actor.state == Player.ActionState.PARRY:
				arm = Vector3(1.02,-.53,.32)
				elbow = Vector3(1.33,-.56,.35)
		if signum>0. and exchange>0.:
			var approach := smootherstep(-115.,-5.,attack_age)*(1.-smootherstep(0.,185.,attack_age))*exchange
			var reach := maxf(release,approach*.86)
			arm = arm.lerp(Vector3(1.46,-.28,.22),reach)
			elbow = elbow.lerp(Vector3(.37,-.22,.09),reach)
		joints["Shoulder"+suffix].rotation = arm
		joints["Elbow"+suffix].rotation = elbow
		joints["Wrist"+suffix].rotation = wrist
		var wind := sin(ms*.013+signum*.57)
		joints["Coat"+suffix].rotation = Vector3(-.38-.62*drive-.44*flight+.15*sweep_arm,signum*.10,signum*(.10+.16*flight))
		# Wind carries both tails behind the shoulders as the body dives under the hat.
		joints["Ribbon"+suffix].rotation = Vector3(-lean+.10+.10*wind,-.62+signum*.14-.36*twist,.11*wind)
		var trailing := sin(ms*.013-.93+signum*.57)
		joints["RibbonEnd"+suffix].rotation = Vector3(.15+.19*trailing+.17*flight,-.18+.13*trailing+.16*cut_side*follow,.13*sin(ms*.012-.72))

static func place_boot(rig: Dictionary[String,Node3D],suffix: String,target: Vector3, toe_pitch: float) -> void:
	# Place the ankle in 3D first; solve the knee in the resulting leg plane.
	var thigh := rig["Thigh"+suffix]
	var delta := target-(rig["Pelvis"].position+thigh.position)
	var down := Vector2(delta.x,delta.y).length()
	var forward := -delta.z
	var reach := clampf(Vector2(down,forward).length(),.09,.829)
	var hip := atan2(forward,down)+acos(clampf((.43*.43+reach*reach-.40*.40)/(.86*reach),-1,1))
	var knee := -acos(clampf((reach*reach-.43*.43-.40*.40)/(.344),-1,1))
	thigh.quaternion = Quaternion(Vector3.BACK,atan2(delta.x,-delta.y))*Quaternion(Vector3.RIGHT,hip)
	var shin := rig["Shin"+suffix]
	shin.rotation = Vector3(knee,0,0)
	rig["Ankle"+suffix].quaternion = (thigh.quaternion*shin.quaternion).inverse()*Quaternion(Vector3.RIGHT,toe_pitch)

func _blade_trail(ms: float, actor: Player) -> void:
	var age_from_fan := ms-duel.hit_ms
	var span := 72. if age_from_fan>=0. and age_from_fan<250. else 128.
	while not sweep.is_empty() and (ms < float(sweep[0]["t"]) or ms-float(sweep[0]["t"]) > span):
		sweep.pop_front()
	if actor.state in [Player.ActionState.SLASH,Player.ActionState.FRENZY] and (sweep.is_empty() or ms > float(sweep[-1]["t"])):
		var sword := joints["Dao"]
		var inner := .84 if span<100. else .46
		sweep.append({"t":ms,"edge":sword.to_global(Vector3(.036,.184,-1.015)), "spine":sword.to_global(Vector3(.018,.09,-inner))})
	blade.clear_surfaces()
	if sweep.size()<2: return
	blade.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for sample in sweep:
		var age := clampf((ms-float(sample["t"]))/span,0,1)
		blade.surface_set_color(Color("#d7e9de",(1.-age)*(.66 if span<100. else .83)))
		blade.surface_add_vertex(sample["edge"])
		blade.surface_set_color(Color("#658a85",(1.-age)*.20))
		blade.surface_add_vertex(sample["spine"])
	blade.surface_end()

func _draw() -> void:
	if terrain == null: return
	terrain.draw_guide(self,self)

