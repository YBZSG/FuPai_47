class_name CreekCrossing
extends Node2D

const SET := preload("res://scenes/gameplay/CreekSet.tscn")
var terrain: RouteTerrain
var landings := PackedVector2Array()
var stones := PackedVector3Array()
var first_ms := 0.0
var last_ms := 0.0
var turn := 0.0
var coverage := 0.0
var eye := Vector2.ZERO
var area := Rect2()
var view := SubViewport.new()
var paper := Sprite2D.new()
var shale: Array[ShaderMaterial] = []
var reflected := SubViewport.new()
var mirror := Camera3D.new()
var camera: Camera3D
var figure: Node3D
var joints: Dictionary[String,Node3D] = {}
var ink := ShaderMaterial.new()
var falls := ShaderMaterial.new()
var water: ShaderMaterial
var foot := Vector3.ZERO
var heading := 0.0
var blade := ImmediateMesh.new()
var sweep: Array[Dictionary] = []

func configure(route: RouteTerrain) -> void:
	terrain = route
	for i in route.spans.size():
		if route.spans[i]["kind"] == "stone":
			if landings.is_empty(): first_ms = float(route.spans[i]["a"])
			last_ms = float(route.spans[i]["b"])
			landings.append(route.footprints[i])
			if i+1 == route.spans.size() or route.spans[i+1]["kind"] != "stone":
				landings.append(route.footprints[i+1])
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
	joints["StrawHat"].scale = Vector3(1.22,1.,1.22)
	for i in landings.size():
		var rock := world.find_child("Stone%02d"%i,true,false) as Node3D
		stones.append(rock.global_position)
	ink.shader = preload("res://scenes/gameplay/CreekInk.gdshader")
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
	var costume := ink.duplicate() as ShaderMaterial
	costume.set_shader_parameter("figure",true)
	for mesh: MeshInstance3D in figure.find_children("*","MeshInstance3D",true,false):
		mesh.material_override = costume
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
	var print_material := ShaderMaterial.new()
	print_material.shader = preload("res://scenes/gameplay/CreekPrint.gdshader")
	paper.material = print_material
	paper.texture = view.get_texture()
	paper.centered = false
	paper.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	paper.show_behind_parent = true
	paper.hide()
	add_child(paper)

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

func set_view(ms: float, p: Vector2, rect: Rect2, actor: Player) -> void:
	coverage = smoothstep(first_ms-1150, first_ms-200, ms)*(1.0-smoothstep(last_ms-280,last_ms+670,ms))
	turn = smoothstep(first_ms-280, first_ms+2120, ms)*(1.0-smoothstep(last_ms-2480,last_ms-160,ms))
	area = rect
	eye = p
	queue_redraw()
	var live := coverage > .001
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	reflected.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	paper.visible = live
	if not live: return
	var actual := get_viewport().get_texture().get_size()
	var pixels := Vector2i((actual*minf(1.0,1440.0/actual.x)).round())
	if view.size != pixels:
		view.size = pixels
		reflected.size = Vector2i(maxi(128,pixels.x/3),maxi(80,pixels.y/3))
	paper.position = area.position
	paper.scale = area.size/Vector2(pixels)
	paper.modulate.a = coverage
	foot = to_world(p)
	var bar := (ms-first_ms)/2000.0
	var angle := turn*deg_to_rad(49.0+6.0*smoothstep(.8,4.1,bar)-5.0*smoothstep(4.4,6.8,bar))
	var approach := smoothstep(0.,1.4,bar)*(1.0-smoothstep(5.8,7.9,bar))
	var radius := 10.3-.65*approach
	var aim_z := foot.z-lerpf(3.25,4.10,turn)
	var focus := Vector3(foot.x*.28,lerpf(1.59,1.51,turn),aim_z)
	var eye3 := Vector3(foot.x*.37+radius*cos(angle),lerpf(2.55,3.34,turn),foot.z+radius*sin(angle))
	camera.position = eye3
	camera.look_at(focus)
	var plane := -.09
	var mirror_eye := Vector3(eye3.x,2.*plane-eye3.y,eye3.z)
	mirror.position = mirror_eye
	mirror.look_at(Vector3(focus.x,2.*plane-focus.y,focus.z))
	falls.set_shader_parameter("clock",ms*.001)
	water.set_shader_parameter("clock",ms*.001)
	ink.set_shader_parameter("foot",foot)
	for paint in shale: paint.set_shader_parameter("foot",foot)
	figure.position = foot
	_pose(ms,actor)
	_blade_trail(ms,actor)

func project(p: Vector2) -> Vector2:
	if coverage <= .001: return p
	var wp := to_world(p)
	var pixel := camera.unproject_position(wp)/Vector2(view.size)
	return p.lerp(area.position+pixel*area.size,coverage)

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

func _pose(ms: float, actor: Player) -> void:
	var phase := clampf(actor.jump_phase,0,1)
	var air_phase := clampf((phase-.08)/.84,0,1)
	var flight := sin(PI*air_phase)
	var slot := _slot(eye.x)
	var i := mini(floori(slot),stones.size()-2)
	var side := 1.0 if i%2==0 else -1.0
	var previous := maxi(0,i-1)
	var next_yaw := -atan2(stones[i+1].x-stones[i].x,3.90)
	var prior_yaw := -atan2(stones[i].x-stones[previous].x,3.90)
	heading = lerp_angle(prior_yaw,next_yaw,smoothstep(0,.32,phase))
	figure.rotation = Vector3(0,heading,0)
	var push := sin(air_phase*TAU)
	var crouch := .065*(1.-smoothstep(.01,.18,phase))+.11*smoothstep(.78,.98,phase)
	var hip_y := .77-crouch-.13*flight
	joints["Pelvis"].position.y = hip_y
	var strike := actor._slash_alpha if actor.state in [Player.ActionState.SLASH,Player.ActionState.FRENZY] else 0.0
	var direction := -1.0 if actor._slash_dir=="left" else 1.0
	var cut := (1.0-smoothstep(.22,.89,1.-strike))*smoothstep(0,.19,1.-strike) if strike > 0 else 0.0
	joints["Torso"].rotation = Vector3(-.23-.24*flight+.15*actor._hurt_flash, direction*(.19*push+.87*cut),side*.075*push)
	for signum: float in [-1.,1.]:
		var suffix := "L" if signum<0 else "R"
		var leading := signum*side
		var forward := leading*(.053-.34*push)+.085*flight
		var raised := flight*(.22+.21*(.5+.5*leading*push))
		var down := hip_y-.055-raised
		var reach := clampf(sqrt(down*down+forward*forward),.10,.827)
		var hip_angle := atan2(forward,down)+acos(clampf((.43*.43+reach*reach-.40*.40)/(.86*reach),-1,1))
		var knee := -acos(clampf((reach*reach-.43*.43-.4*.4)/(.344),-1,1))
		joints["Thigh"+suffix].rotation.x = hip_angle
		joints["Thigh"+suffix].rotation.z = signum*flight*(.30+.18*(1.+leading*push))
		joints["Shin"+suffix].rotation.x = knee
		joints["Ankle"+suffix].rotation.x = -hip_angle-knee-.20*raised
		var arm := joints["Shoulder"+suffix]
		arm.rotation = Vector3(.32-leading*.94*push+.26*flight,0,signum*(.33+.36*flight))
		joints["Elbow"+suffix].rotation.x = .48+.53*flight
		joints["Elbow"+suffix].rotation.y = -.84+direction*cut*1.75 if signum>0 else .14
		if signum>0 and strike>0:
			var lift := 1.8 if actor._slash_dir=="up" else (.63 if actor._slash_dir=="down" else 1.16)
			arm.rotation.x += lift*strike
			arm.rotation.z += direction*cut*1.68
			joints["Elbow"+suffix].rotation.x -= cut*.68
		joints["Coat"+suffix].scale.y = .74
		joints["Coat"+suffix].rotation.x = -.34-.78*flight-.13*leading*push
		joints["Coat"+suffix].rotation.z = signum*(.13+.28*flight)
		joints["Ribbon"+suffix].rotation = Vector3(-.10+.20*flight+.13*sin(ms*.012+signum),.80+signum*.25+.20*push,.18*sin(ms*.011))
	if actor.jump_phase < 0:
		joints["Torso"].rotation.x = -.12

func _blade_trail(ms: float, actor: Player) -> void:
	while not sweep.is_empty() and (ms < float(sweep[0]["t"]) or ms-float(sweep[0]["t"]) > 128):
		sweep.pop_front()
	if actor.state == Player.ActionState.SLASH and (sweep.is_empty() or ms > float(sweep[-1]["t"])):
		var sword := joints["Dao"]
		sweep.append({"t":ms,"edge":sword.to_global(Vector3(.055,-.10,-1.054)), "spine":sword.to_global(Vector3(.018,-.19,-.46))})
	blade.clear_surfaces()
	if sweep.size()<2: return
	blade.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for sample in sweep:
		var age := clampf((ms-float(sample["t"]))/128,0,1)
		blade.surface_set_color(Color("#d7e9de",(1.-age)*.83))
		blade.surface_add_vertex(sample["edge"])
		blade.surface_set_color(Color("#658a85",(1.-age)*.20))
		blade.surface_add_vertex(sample["spine"])
	blade.surface_end()

func _draw() -> void:
	if terrain == null: return
	terrain.draw_guide(self,self)

