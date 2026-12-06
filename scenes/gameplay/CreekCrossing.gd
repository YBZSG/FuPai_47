class_name CreekCrossing
extends Node2D

const SET := preload("res://scenes/gameplay/CreekSet.tscn")
const StageTraveler := preload("res://assets/world/traveler_rig/CreekTraveler.gd")
const DETAILS := preload("res://assets/world/creek_details.glb")
const BAMBOO := preload("res://assets/world/creek_bamboo.glb")
const BANK_ART := preload("res://assets/art/creek_side_painting.png")
const DEPTH_RENDER := preload("res://scenes/gameplay/DepthRendering.gd")
const WATER_SURFACE := preload("res://scenes/gameplay/WaterSurface.gd")
const ROOF_PIN := Vector3(-8.20,5.449,-74.875)
const PAINTED_PIN := Vector2(.535,.407)
const ROOF_WATER_PIN := Vector3(ROOF_PIN.x,-.09,ROOF_PIN.z)
const PAINTED_WATER_V := .605
const WATERLINE_SAMPLES := 24
var painted_bank := Sprite2D.new()
var terrain: RouteTerrain
var landings := PackedVector2Array()
var stones := PackedVector3Array()
var first_ms := 0.0
var far_station_shift_z := 0.0
var last_ms := 0.0
var bank_end_ms := 0.
var bank_wash := 0.
var bank_foreground := 1.
var costume := ShaderMaterial.new()
var traveler_ink: ShaderMaterial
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
var figure: StageTraveler
var duel: CreekDuel
var cloth := CreekCloth.new()
var joints: Dictionary[String,Node3D] = {}
var cutting_edge := PackedVector3Array()
var blade_in_hand: Transform3D
var ink := ShaderMaterial.new()
var falls := ShaderMaterial.new()
var water: ShaderMaterial
var _water_surface: WATER_SURFACE
var foot := Vector3.ZERO
var heading := 0.0
var blade := ImmediateMesh.new()
var sweep: Array[Dictionary] = []
var daylight_sky := ShaderMaterial.new()
var direct_light_mix := .75
var sun_washes: Array[ShaderMaterial] = []
var mist_inks: Array[ShaderMaterial] = []

var clip_window := Vector2(-INF, INF)
var _overview_landscape: Node3D
var _overview: SceneOverview


# Share only the World3D, not the gameplay viewport's active camera or output.
class SceneOverview extends SubViewport:
	var _camera := Camera3D.new()
	var _extent: Vector3
	var _origin: Vector3

	func _init(shared_world: World3D, bounds: AABB, direction: Vector3, layers: int = 0xFFFFF) -> void:
		world_3d = shared_world
		gui_disable_input = true
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		var center := bounds.get_center()
		var basis := Basis.looking_at(direction)
		var inverse := basis.transposed()
		for i in 8:
			_extent = _extent.max((inverse * (bounds.get_endpoint(i) - center)).abs())
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_camera.keep_aspect = Camera3D.KEEP_HEIGHT
		_camera.cull_mask = layers
		var overview_environment := Environment.new()
		overview_environment.background_mode = Environment.BG_COLOR
		overview_environment.background_color = Color("adc8ca")
		overview_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		overview_environment.ambient_light_color = Color("d2e4e2")
		overview_environment.ambient_light_energy = 0.42
		_camera.environment = overview_environment
		_origin = center + basis.z * (_extent.z + 10.)
		_camera.transform = Transform3D(basis, _origin)
		_camera.far = 2. * _extent.z + bounds.size.length() + 10.
		_camera.current = true
		add_child(_camera)

	func frame(panel_size: Vector2, zoom: float, pan: Vector2) -> Texture2D:
		var resolution := panel_size * minf(1., 1600. / maxf(panel_size.x, panel_size.y))
		size = Vector2i(resolution.round()).max(Vector2i(2, 2))
		var aspect := float(size.x) / size.y
		var magnification := clampf(zoom, .25, 4.) if is_finite(zoom) else 1.
		_camera.size = maxf(1., 2. * maxf(_extent.y, _extent.x / aspect)) * 1.12 / magnification
		_camera.position = _origin + _camera.basis * Vector3(pan.x, -pan.y, 0.0) * _camera.size
		render_target_update_mode = SubViewport.UPDATE_ALWAYS
		return get_texture()

	func ray_at(pixel: Vector2, panel_size: Vector2) -> PackedVector3Array:
		var at := pixel * Vector2(size) / panel_size
		var origin := _camera.project_ray_origin(at)
		return PackedVector3Array([origin, origin + _camera.project_ray_normal(at) * _camera.far])

	func project_to_panel(at: Vector3, panel_size: Vector2) -> Vector2:
		if _camera.is_position_behind(at): return Vector2.INF
		return _camera.unproject_position(at) * panel_size / Vector2(size)

	static func scenery_bounds(root: Node3D, exclude: Array[StringName]) -> AABB:
		var bounds := AABB(root.global_position, Vector3.ZERO)
		for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if part.mesh == null or not part.visible:
				continue
			if exclude.has(part.name) or exclude.has(StringName(str(part.name).get_slice("__", 1))):
				continue
			bounds = bounds.merge(part.global_transform * part.get_aabb())
		return bounds


func editor_scene_overview(size: Vector2, camera_zoom: float, pan: Vector2) -> Texture2D:
	if not is_instance_valid(_overview_landscape) or not size.is_finite() or size.x <= 0.0 or size.y <= 0.0:
		return null
	if _overview == null:
		var bounds := SceneOverview.scenery_bounds(_overview_landscape, [&"InkMountain"])
		for stone: Vector3 in stones:
			bounds = bounds.expand(stone)
		_overview = SceneOverview.new(view.find_world_3d(), bounds, Vector3(-.65,-1.,.15))
		add_child(_overview)
	return _overview.frame(size, camera_zoom, pan)


func editor_leave_scene_overview() -> void:
	if _overview != null:
		_overview.render_target_update_mode = SubViewport.UPDATE_DISABLED


func configure(route: RouteTerrain, notes: Array, timeline: PerformanceTimeline = null) -> void:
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
		if span["kind"] not in ["rock","ascent","pine"]: break
		bank_end_ms = float(span["b"])
	if timeline:
		for window: Dictionary in timeline.windows:
			var clip: Dictionary = window["clip"]
			if clip.get("adapter") == "creek":
				first_ms = float(clip.get("source_start_ms", first_ms))
				last_ms = float(clip.get("source_end_ms", last_ms))
				bank_end_ms = float(clip.get("bank_end_ms", bank_end_ms))
				clip_window = Vector2(window["start_ms"], window["end_ms"])
				break
	DEPTH_RENDER.configure_view(view, Viewport.MSAA_4X)
	add_child(view)
	var world := SET.instantiate() as Node3D
	view.add_child(world)
	var details := DETAILS.instantiate() as Node3D
	for i in landings.size():
		var stone_name := "Stone%02d"%i
		(world.find_child(stone_name,true,false) as MeshInstance3D).mesh = (details.find_child(stone_name,true,false) as MeshInstance3D).mesh
	(world.find_child("PineGroves",true,false) as MeshInstance3D).mesh = (details.get_node("PineGroves") as MeshInstance3D).mesh
	for part_name: String in ["BankShingle","BankSedges","PineSurfaceRoots","PavilionRafters","RootCollars"]:
		var part := details.get_node(part_name) as MeshInstance3D
		part.owner = null
		details.remove_child(part)
		world.add_child(part)
		if part_name=="RootCollars": continue
		var detail_ink := ShaderMaterial.new()
		detail_ink.shader = preload("res://scenes/gameplay/CreekDetailInk.gdshader")
		detail_ink.set_shader_parameter("wash",preload("res://assets/art/creek_cliff_ink.png"))
		detail_ink.set_shader_parameter("mineral",part_name=="BankShingle")
		part.material_override = detail_ink
		sun_washes.append(detail_ink)
	details.free()
	var bamboo := BAMBOO.instantiate() as Node3D
	var sedge_ink := (world.get_node("BankSedges") as MeshInstance3D).material_override
	for stand: MeshInstance3D in bamboo.get_children():
		stand.material_override = sedge_ink
	world.add_child(bamboo)
	var atmosphere := (world.get_node("Daylight") as WorldEnvironment).environment.duplicate() as Environment
	(world.get_node("Daylight") as WorldEnvironment).environment=atmosphere
	daylight_sky.shader=preload("res://scenes/gameplay/QingMoSky.gdshader")
	daylight_sky.set_shader_parameter("cloud_pigment",preload("res://assets/art/campaign/qingmo_clouds_v1.png"))
	daylight_sky.set_shader_parameter("horizon",Color("#eee1c5"))
	daylight_sky.set_shader_parameter("zenith",Color("#92afad"))
	var sky := Sky.new()
	sky.sky_material=daylight_sky
	atmosphere.sky=sky
	atmosphere.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	atmosphere.ambient_light_color=Color("#a4b8bd")
	atmosphere.ambient_light_energy=.12
	atmosphere.glow_enabled=not OS.has_feature("mobile")
	if OS.has_feature("mobile"):
		atmosphere.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	atmosphere.glow_intensity=.10
	atmosphere.glow_hdr_threshold=1.15
	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees=Vector3(-14.,145.,0.)
	sunlight.light_color=Color("#f7ebd1")
	sunlight.light_energy=1.72
	sunlight.shadow_enabled=true
	sunlight.shadow_bias=.10
	sunlight.shadow_normal_bias=2.
	sunlight.directional_shadow_max_distance=60.
	if OS.has_feature("mobile"):
		sunlight.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sunlight.directional_shadow_max_distance = 24.
	daylight_sky.set_shader_parameter("sun_direction",sunlight.basis.z)
	world.add_child(sunlight)
	var renderer := RenderingServer.get_current_rendering_method()
	# Preserve the painted fill in the OpenGL rendering path.
	direct_light_mix = .50 if renderer=="gl_compatibility" else .75
	if renderer=="forward_plus":
		atmosphere.ssao_enabled=true
		atmosphere.ssao_radius=.55
		atmosphere.ssao_intensity=1.0
		atmosphere.ssao_light_affect=.5
		atmosphere.volumetric_fog_enabled=true
		atmosphere.volumetric_fog_density=0.
		atmosphere.volumetric_fog_length=80.
		atmosphere.volumetric_fog_temporal_reprojection_amount=.78
		for z: float in [-24.,-61.,-98.]:
			var mist := FogVolume.new()
			mist.position=Vector3(-13.,.9,z)
			mist.size=Vector3(32.,3.,28.)
			var mist_ink := ShaderMaterial.new()
			mist_ink.shader=preload("res://scenes/gameplay/ValleyMist.gdshader")
			mist_ink.set_shader_parameter("density",.007)
			mist.material=mist_ink
			mist_inks.append(mist_ink)
			world.add_child(mist)
	# Lightweight volumetric sunbeams filtering through the valley pines (works on PC & Android).
	var ray_shader := preload("res://scenes/gameplay/InkGodRay.gdshader")
	var ray_quad := QuadMesh.new()
	ray_quad.size = Vector2(9.5, 18.0)
	for shaft_z: float in [-18.0, -45.0, -72.0]:
		var shaft := MeshInstance3D.new()
		shaft.mesh = ray_quad
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft.position = Vector3(-5.2, 6.8, shaft_z)
		shaft.rotation_degrees = Vector3(8.0, 26.0, -24.0)
		var ray_mat := ShaderMaterial.new()
		ray_mat.shader = ray_shader
		ray_mat.set_shader_parameter("ray_color", Color("#fff0cf"))
		ray_mat.set_shader_parameter("intensity", 0.13)
		shaft.material_override = ray_mat
		mist_inks.append(ray_mat)
		world.add_child(shaft)
	camera = world.get_node("Follow")
	figure = world.get_node("Swordsman")
	joints = figure.joints
	var sword_mesh := joints["Dao"] as MeshInstance3D
	blade_in_hand = joints["WristR"].global_transform.affine_inverse()*sword_mesh.global_transform
	cutting_edge = figure.cutting_edge
	# Use the same walked distance as the 2D route. Keep each stone rigid.
	var first_rock := world.find_child("Stone00",true,false) as Node3D
	var final_rock := world.find_child("Stone%02d"%(landings.size()-1),true,false) as Node3D
	var z0 := first_rock.global_position.z
	var target_end := z0-(landings[-1].x-landings[0].x)*.01
	far_station_shift_z = target_end-final_rock.global_position.z
	for i in landings.size():
		var rock := world.find_child("Stone%02d"%i,true,false) as Node3D
		var planted := rock.global_position
		planted.z = z0-(landings[i].x-landings[0].x)*.01
		rock.global_position = planted
		stones.append(planted)
	for key: String in ["FarSpur","PavilionIsle","FordPavilion","PavilionRafters","PavilionBank"]:
		var prop := world.find_child(key,true,false) as Node3D
		if prop:
			prop.global_position += Vector3(0.,0.,far_station_shift_z)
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
		sun_washes.append(wash)
		ledge.material_override = wash
	var ridge := cliff.duplicate() as ShaderMaterial
	ridge.set_shader_parameter("distant_ridge",true)
	ridge.set_shader_parameter("grove_floor",preload("res://assets/art/creek_root_wash.png"))
	(world.find_child("InkMountain",true,false) as MeshInstance3D).material_override = ridge
	(world.get_node("RootCollars") as MeshInstance3D).material_override = ridge
	falls.shader = preload("res://scenes/gameplay/CreekFall.gdshader")
	(world.find_child("SpringCascade",true,false) as MeshInstance3D).material_override = falls
	var stream := world.get_node("Stream") as MeshInstance3D
	var water_level := stream.global_position.y
	for profile: Array in preload("res://assets/art/creek_rocks.json").data["wash_bounds"]:
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://scenes/gameplay/CreekShale.gdshader")
		paint.set_shader_parameter("shale_relief",preload("res://assets/art/campaign/normals/creek_shale.png"))
		paint.set_shader_parameter("painted",preload("res://assets/art/valley_stones.png"))
		var stripes := PackedVector3Array()
		for v: Array in profile: stripes.append(Vector3(v[0],v[1],v[2]))
		paint.set_shader_parameter("bounds",stripes)
		paint.set_shader_parameter("water_level",water_level)
		shale.append(paint)
		sun_washes.append(paint)
	var waterline_radii := PackedFloat32Array()
	for i in stones.size():
		var stone := world.find_child("Stone%02d"%i,true,false) as MeshInstance3D
		stone.material_override = shale[i%shale.size()]
		waterline_radii.append_array(_waterline_radii(stone,water_level))
	var bank := shale[0].duplicate() as ShaderMaterial
	bank.set_shader_parameter("bank",true)
	(world.find_child("ShaleBanks",true,false) as MeshInstance3D).material_override = bank
	var slopes := preload("res://assets/world/creek_slopes.glb").instantiate() as Node3D
	for pair: Array in [["SeatedShaleBanks","ShaleBanks"],["SeatedBambooBanks","BambooBanks"],["ContinuousMountain","InkMountain"]]:
		var source := slopes.get_node(pair[0]) as MeshInstance3D
		(world.find_child(pair[1],true,false) as MeshInstance3D).mesh = source.mesh
		source.free()
	var scrub_ink := bough.duplicate() as ShaderMaterial
	scrub_ink.set_shader_parameter("mist",Color("#aab1a2"))
	var stone_ink := (world.get_node("BankShingle") as MeshInstance3D).material_override
	for part: MeshInstance3D in slopes.get_children():
		if part.name in [&"DistantSpurs",&"PineLedges"]:
			part.material_override = ridge
		elif part.name==&"BankScrub":
			part.material_override = scrub_ink
		else:
			part.material_override = stone_ink
	world.add_child(slopes)
	(slopes.get_node("PavilionFootings") as Node3D).global_position += Vector3(0.,0.,far_station_shift_z)
	var trace := MeshInstance3D.new()
	trace.mesh = blade
	var liquid := ShaderMaterial.new()
	liquid.shader=preload("res://scenes/gameplay/CampaignBladeInk.gdshader")
	liquid.set_shader_parameter("brush",preload("res://assets/art/campaign/combat_brush_v1.png"))
	trace.material_override = liquid
	world.add_child(trace)
	costume.shader = preload("res://scenes/gameplay/CreekTravelerInk.gdshader")
	costume.set_shader_parameter("sun_direction",sunlight.basis.z)
	costume.set_shader_parameter("wash",preload("res://assets/art/costume_brush_wash.png"))
	costume.set_shader_parameter("costume_paint",preload("res://assets/world/creek_cloth/costume-paint.png"))
	costume.set_shader_parameter("figure_colors",preload("res://assets/world/hunyuan/figures.png"))
	traveler_ink = figure.dress(costume)
	# Identity comes from the hat, red scarf and grey coat; 3D keeps its own adult proportions.
	duel = world.get_node("Duel")
	duel.configure(world,stones,first_ms,last_ms,notes,costume)
	cloth.configure([duel.joints],[(preload("res://assets/world/hunyuan/hermit_cloth.json") as JSON).data],costume)
	var cloth_ground := duel.perch_surfaces.duplicate()
	for i in stones.size(): cloth_ground.append(world.find_child("Stone%02d"%i,true,false) as MeshInstance3D)
	for name3: String in ["ShaleBanks","EntrySpur","FarSpur"]:
		cloth_ground.append(world.find_child(name3,true,false) as MeshInstance3D)
	cloth.set_ground_surfaces(cloth_ground)
	# The cloth grid contacts the stone at its nodes. Lift the rendered fabric
	# between those nodes too, including the hem of the inner gown.
	for part_name: String in ["InkPartRobeSkirt","InkPartRobeLining"]:
		(duel.joints[part_name] as MeshInstance3D).set_instance_shader_parameter("hem_contact",true)
	reflected.render_target_update_mode = SubViewport.UPDATE_DISABLED
	reflected.world_3d = view.find_world_3d()
	add_child(reflected)
	reflected.add_child(mirror)
	mirror.cull_mask = 1
	mirror.far = camera.far
	mirror.fov = camera.fov
	water = stream.material_override as ShaderMaterial
	duel.fan_swept.connect(func(point: Vector3, direction: Vector3, ms: float) -> void:
		water.set_shader_parameter(&"fan_sweep",Vector4(point.x,point.z,ms*.001,atan2(direction.z,direction.x))))
	water.set_shader_parameter("sun_direction",sunlight.basis.z)
	water.set_shader_parameter("pigment",preload("res://assets/art/creek_water_pigment.png"))
	water.set_shader_parameter("stones",stones)
	water.set_shader_parameter("waterline_radii",waterline_radii)
	water.set_shader_parameter("painted_reflection",OS.has_feature("mobile"))
	if OS.has_feature("mobile"):
		water.set_shader_parameter("reflected_banks",preload("res://assets/art/creek_reflected_banks.png"))
		water.set_shader_parameter("reflection_interval",Vector2(first_ms-1450.,last_ms+1420.)*.001)
	else:
		water.set_shader_parameter("reflection",reflected.get_texture())
	water.set_shader_parameter("side_paint",BANK_ART)
	_water_surface = WATER_SURFACE.new(stream, Rect2(-7.,-82.,14.,103.), .46)
	GameManager.water_quality_changed.connect(_update_water_quality)
	_update_water_quality()
	sun_washes.append_array([ink,bark,ridge,bank,costume,traveler_ink])
	print_material.shader = preload("res://scenes/gameplay/CreekPrint.gdshader")
	print_material.set_shader_parameter("pigment_grade",true)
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
	_overview_landscape = world.get_node("Landscape")

func _update_water_quality() -> void:
	_water_surface.set_geometric(GameManager.uses_geometric_water())


func _waterline_radii(stone: MeshInstance3D, water_level: float) -> PackedFloat32Array:
	# Slice the visible mesh at the water plane. Each radial sample stores its outermost crossing.
	var vertices := stone.mesh.get_faces()
	var transform := stone.global_transform
	var center := stone.global_position
	var segments := PackedVector2Array()
	var extent := 0.0
	for i in range(0,vertices.size(),3):
		for edge in 3:
			var a := transform * vertices[i+edge]
			var b := transform * vertices[i+(edge+1)%3]
			if (a.y<water_level)==(b.y<water_level): continue
			var point := a.lerp(b,(water_level-a.y)/(b.y-a.y))-center
			var crossing := Vector2(point.x,point.z)
			extent = maxf(extent,crossing.length())
			segments.append(crossing)
	var radii := PackedFloat32Array()
	for sample in WATERLINE_SAMPLES:
		var ray := Vector2.from_angle(TAU*sample/WATERLINE_SAMPLES)*(extent+.01)
		var radius := 0.0
		for i in range(0,segments.size(),2):
			var crossing: Variant = Geometry2D.segment_intersects_segment(Vector2.ZERO,ray,segments[i],segments[i+1])
			if crossing is Vector2:
				radius = maxf(radius,(crossing as Vector2).length())
		radii.append(radius)
	return radii

func _slot(x: float) -> float:
	for i in range(1, landings.size()):
		if x <= landings[i].x:
			return i-1 + clampf(inverse_lerp(landings[i-1].x, landings[i].x, x), 0., 1.)
	return landings.size()-1

func to_world(p: Vector2) -> Vector3:
	var slot := _slot(p.x)
	var i := floori(slot)
	var j := mini(i+1,stones.size()-1)
	var u := slot-i
	var at := stones[i].lerp(stones[j],u)
	at.x = lerpf(stones[i].x,stones[j].x,smoothstep(0,1,u))
	at.z = stones[0].z-(p.x-landings[0].x)*.01
	at.y += (lerpf(landings[i].y,landings[j].y,u)-p.y)*.016
	return at

static func smootherstep(a: float,b: float,value: float) -> float:
	var t := clampf((value-a)/(b-a),0,1)
	return t*t*t*(t*(t*6.-15.)+10.)

func bank_pan(ms: float) -> float:
	return smoothstep(first_ms-2050,first_ms-1050,ms)*(1.-smoothstep(first_ms-700,first_ms+750,ms)) + smoothstep(last_ms-1100,last_ms-250,ms)*(1.-smoothstep(last_ms+250,last_ms+1000,ms))

func set_view(ms: float, p: Vector2, rect: Rect2, actor: Player, sage: ValleyDuel) -> void:
	coverage = smootherstep(first_ms-1450,first_ms+100,ms)*(1.-smootherstep(last_ms-580,last_ms+760,ms))
	turn = smootherstep(first_ms-1350,first_ms+1860,ms)*(1.-smootherstep(last_ms-1980,last_ms+700,ms))
	area = rect
	eye = p
	queue_redraw()
	var ashore := ms>=last_ms-1400.
	bank_wash = (1.-smootherstep(bank_end_ms-1500.,bank_end_ms+1800.,ms)) if ashore else 0.
	bank_foreground = smootherstep(last_ms-300.,last_ms+220.,ms) if ashore else 1.
	if ms < clip_window.x or ms >= clip_window.y:
		coverage = 0.
		turn = 0.
		bank_wash = 0.
		bank_foreground = 1.
	var scenery := maxf(coverage,bank_wash)
	var painted := smootherstep(last_ms+210.,last_ms+1420.,ms) if ashore else 0.
	var live := scenery > .001 and painted<1.
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	if not OS.has_feature("mobile"):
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
	FigureOutline.set_parameter(costume,&"leaving",coverage if ashore else 1.)
	FigureOutline.set_parameter(traveler_ink,&"leaving",coverage if ashore else 1.)
	var pixels := DEPTH_RENDER.viewport_size(get_window().size, get_window().size.x)
	if view.size != pixels:
		view.size = pixels
		if not OS.has_feature("mobile"): reflected.size = Vector2i(maxi(128,pixels.x/2),maxi(80,pixels.y/2))
	paper.position = area.position
	paper.scale = area.size/Vector2(pixels)
	print_material.set_shader_parameter("reveal",scenery)
	daylight_sky.set_shader_parameter("clock",ms*.001)
	for wash: ShaderMaterial in sun_washes: wash.set_shader_parameter("light_blend",turn*direct_light_mix)
	for mist_ink: ShaderMaterial in mist_inks: mist_ink.set_shader_parameter("clock",ms*.001)
	foot = to_world(p)
	var bar := (terrain.cue_at_song(ms)-terrain.cue_at_song(first_ms))/2000.0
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
			var center := foot.lerp(target,.47)+Vector3.UP*1.18
			var distance: float = [6.7,6.0,5.85][form]
			var height: float = [1.20,.78,1.02][form]
			var close := 0.
			var counter := 0.
			if duel.hit_beat==duel.contacts[form]:
				var since_hit := ms-duel.hit_ms
				counter=smootherstep(0.,75.,since_hit)*(1.-smootherstep(110.,370.,since_hit))
			if form==2 and duel.hit_beat==duel.contacts[form]:
				var since_hit := ms-duel.hit_ms
				close = smootherstep(0.,165.,since_hit)*(1.-smootherstep(245.,675.,since_hit))
			distance = lerpf(distance,4.18,close)
			if form<2: distance-=.48*counter
			center.y += .20*close
			var orbit_slide := .22*smoothstep(-700.,200.,attack_age)
			var seat := center+Vector3(1.12-.78*close+orbit_slide,height-.45*close-.08*counter,distance)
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
	var hit_age := ms-duel.hit_ms
	if hit_age>=0. and hit_age<220.:
		var seconds := hit_age*.001
		var strength := 1.25 if duel.hit_beat==duel.contacts[-1] else 1.
		var impulse := (1.-exp(-seconds*170.))*exp(-seconds*24.)*(1.-smoothstep(150.,220.,hit_age))*strength
		camera.position+=camera.basis*(Vector3(.035*sin(seconds*70.),.026*sin(seconds*91.),.075)*impulse)
		camera.fov-=.95*impulse
	if painted_bank.visible:
		# Register the ridge and estimate magnification from its height above the water.
		var roof := camera.unproject_position(ROOF_PIN+Vector3(0.,0.,far_station_shift_z))/Vector2(view.size)*area.size
		var shore := camera.unproject_position(ROOF_WATER_PIN+Vector3(0.,0.,far_station_shift_z))/Vector2(view.size)*area.size
		var plate_size := Vector2(BANK_ART.get_size())
		var near_edges := roof/(plate_size*PAINTED_PIN)
		var far_edges := (area.size-roof)/(plate_size*(Vector2.ONE-PAINTED_PIN))
		var magnification := (shore.y-roof.y)/(plate_size.y*(PAINTED_WATER_V-PAINTED_PIN.y))
		# Overscan around the ridge so the artwork fills the window at every aspect.
		magnification = maxf(magnification,maxf(near_edges.x,near_edges.y))
		magnification = maxf(magnification,maxf(far_edges.x,far_edges.y))
		painted_bank.scale = Vector2.ONE*magnification
		painted_bank.position = area.position+roof-plate_size*magnification*PAINTED_PIN
		painted_bank.self_modulate.a = bank_wash
		var wash := painted_bank.material as ShaderMaterial
		wash.set_shader_parameter("clock",ms*.001)
		wash.set_shader_parameter("takeover",painted)
		wash.set_shader_parameter("roof_and_shore",Vector3(roof.x/area.size.x,roof.y/area.size.y,shore.y/area.size.y))
	foot_screen = camera.unproject_position(foot)/Vector2(view.size)
	traveler_2d_alpha = paper_visibility(foot_screen-Vector2(0,68./area.size.y))
	if not OS.has_feature("mobile"):
		var sight := -camera.basis.z
		mirror.fov = camera.fov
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
	var bank_blend := smoothstep(last_ms-1100.,last_ms-500.,ms)
	var bank_target := to_world(sage.position)
	var bank_shoes := PackedVector4Array()
	if bank_blend>0.:
		for joint: int in [ValleyPuppet.FOOT_L,ValleyPuppet.FOOT_R]:
			var delta := to_world(sage.position+sage.painted_joint(joint))-bank_target
			bank_shoes.append(Vector4(delta.x,delta.y,delta.z,sage.puppet.bones[joint].get_rotation()))
	duel.pose(ms,foot,bank_target,bank_blend,bank_shoes,camera,sage)
	var after_contact := ms-duel.hit_ms
	if exchange>0. and not duel.contacts.is_empty():
		var parrying := smootherstep(-205.,-12.,attack_age)*(1.-smootherstep(30.,175.,attack_age))
		var landed := duel.hit_beat==duel.contacts[form] and after_contact>=0. and after_contact<320.
		var meet := ((1.-smootherstep(65.,320.,after_contact)) if landed else parrying)*(1.-actor.two_hand_guard())
		if meet>0.:
			var swing: Vector3 = [Vector3(.43,.10,-.12),Vector3(-.23,.43,-.10),Vector3(.19,-.48,-.13)][form]
			var contact := duel.impact
			if landed:
				var depart := smootherstep(32.,222.,duel.visual_time(ms)-duel.hit_ms)
				contact=contact.lerp(duel.struck_at,depart)+figure.global_basis*swing*depart
			else:
				var gap := lerpf(.16,.043,smootherstep(-145.,-12.,attack_age))
				contact-=figure.global_basis*swing.normalized()*gap
			_meet_fan(contact,meet)
	figure.pose_guard(actor.two_hand_guard(),actor._parry_flash,actor.stride_phase*.125)
	figure.follow_pose(ms)
	cloth.advance(ms,duel.robe_release,duel.robe_trail)
	_blade_trail(ms,actor)

func _meet_fan(target: Vector3, weight: float) -> void:
	var shoulder := joints["ShoulderR"]
	var elbow := joints["ElbowR"]
	var wrist := joints["WristR"]
	var toward := joints["Torso"].to_local(target)-shoulder.position
	var hand := Quaternion.from_euler(Vector3(-.16,.06,.03))
	var depth := clampf(toward.length()-.18,.19,-cutting_edge[-1].z)
	var lower := wrist.position+hand*(blade_in_hand*figure.edge_at(depth))
	FigureSkin.hinge_contact(shoulder,elbow,lower,toward,Vector3(1.,.29,.05).normalized(),weight)
	wrist.quaternion = wrist.quaternion.slerp(hand,weight)

func paper_visibility(uv: Vector2) -> float:
	var front := lerpf(-.21,1.21,coverage)
	return smoothstep(front-.21,front+.21,(1.-uv.x)*.69+uv.y*.31)

func place_painted_sage(sage: ValleyDuel) -> void:
	var flat := Transform2D(0.,project(sage.position))
	var match_weight := smootherstep(.15,.50,coverage)
	if match_weight>0.:
		var fitted := Transform2D(0.,area.size/Vector2(view.size),0.,area.position)*duel.painted_frame
		flat=flat.interpolate_with(fitted,match_weight)
		# Transfer the physical pose back to the paper while the two silhouettes overlap.
		var to_ink := duel.painted_frame.affine_inverse()
		var pin := to_ink*camera.unproject_position(duel.fan.global_position)
		var tip := to_ink*camera.unproject_position(duel.impact)
		var rear := to_ink*camera.unproject_position(duel.joints["WristL"].to_global(Vector3(0,-.060,0)))
		var spread := lerpf(CreekDuel.FAN_OPEN_HALF_ANGLE,CreekDuel.FAN_CLOSED_HALF_ANGLE,duel.fan.get_blend_shape_value(0))/90.
		sage.match_bank_hands(pin,tip,rear,spread,match_weight)
	sage.transform=flat
	sage.modulate.a=paper_visibility((sage.position-Vector2(0,70)-area.position)/area.size)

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

func reset_impacts() -> void:
	duel.hit_ms = -10000.
	duel.hit_beat = -10000.
	var expired := Vector4(0.,0.,-5.,0.)
	water.set_shader_parameter(&"hit",expired)
	water.set_shader_parameter(&"fan_sweep",expired)

func splash(p: Vector2, strength: float) -> void:
	var at := to_world(p)
	water.set_shader_parameter("hit",Vector4(at.x,at.z,Conductor.song_time_ms*.001,strength))

func sink(amount: float) -> void:
	figure.position = foot-Vector3.UP*amount
	figure.rotation.z = amount*.32

func _pose(ms: float, actor: Player, opponent: Vector3, exchange: float, attack_age: float, form: int) -> void:
	var motion_ms := duel.visual_time(ms)
	attack_age-=ms-motion_ms
	var hop := (terrain.cue_at_song(ms)-terrain.cue_at_song(first_ms))*(stones.size()-1)/(terrain.cue_at_song(last_ms)-terrain.cue_at_song(first_ms))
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
	var prior_yaw := -atan2(stones[i].x-stones[previous].x,maxf(.01,absf(stones[i].z-stones[previous].z)))
	var next_yaw := -atan2(stones[next].x-stones[i].x,maxf(.01,absf(stones[next].z-stones[i].z)))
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
	var step_weight := 1.-exchange
	var bind := smootherstep(-255.,-96.,attack_age)*(1.-smootherstep(138.,345.,attack_age))*exchange
	var combat := actor.combat_body_pose()*(1.-.88*bind)
	var body_motion := Vector3(combat.x,combat.y,combat.z)
	body_motion += InkRun.travel_pose(stride/TAU,-1.,actor.run_drive)*(1.-hop_weight)
	if ms<=last_ms:
		# The rock holds the boot while the hips absorb the drop and then push off.
		if u<=InkRun.LANDING_MOTION.length:
			var landing := InkRun.landing_pose(u)
			compress = lerpf(compress,landing.x,step_weight)
			body_motion.y += landing.y*hop_weight*step_weight
		body_motion += (InkRun.action_pose(&"takeoff",inverse_lerp(.095,.34,u))
			+ InkRun.action_pose(&"airborne",inverse_lerp(.21,.84,u)))*hop_weight*step_weight
	var sprint := smoothstep(.15,.72,actor.run_drive)
	var ground_hip := lerpf(.765+.045*pow(sin(stride),2.),.72-.030*cos(2.*stride),sprint)
	ground_hip=lerpf(ground_hip,.665,actor.footwork_weight)
	var hip_y := lerpf(ground_hip,.755-compress+.105*drive+.042*flight,hop_weight)+.115+body_motion.x
	# Extend the supporting thigh as the blade reaches the fan, then absorb the return.
	var thrust := smootherstep(-200.,-18.,attack_age)*(1.-smootherstep(68.,270.,attack_age))*exchange
	hip_y+=.028*thrust
	var weight_shift := lerpf(.024*sin(stride),side*.059*cos(PI*u),hop_weight)
	var brace := smootherstep(-245.,-54.,attack_age)*(1.-smootherstep(93.,262.,attack_age))*exchange
	joints["Pelvis"].position = Vector3(lerpf(weight_shift,.034,brace),hip_y,-.135*thrust-combat.w*(1.-.40*flight))

	var attacking := actor.state in [Player.ActionState.SLASH,Player.ActionState.FRENZY]
	joints["Dao"].rotation = Vector3.ZERO
	var ready := smoothstep(-860.,-360.,attack_age)*(1.-smoothstep(-100.,150.,attack_age))*exchange
	var release := 0.
	if exchange>0. and duel.hit_beat==duel.contacts[form]:
		var hit_age := motion_ms-duel.hit_ms
		release = smoothstep(0.,85.,hit_age)*(1.-smoothstep(100.,385.,hit_age))*exchange
	joints["Dao"].visible = attacking or actor.state==Player.ActionState.PARRY or ready>.08 or release>.02
	joints["SheathedGrip"].visible = not joints["Dao"].visible
	var age := 1.-actor._slash_alpha
	if ms>=duel.hit_ms and ms-duel.hit_ms<380.: age=clampf((motion_ms-duel.hit_ms)/222.,0.,1.)
	var contact := (1.-smoothstep(.47,1.,age)) if attacking else 0.
	if exchange>0.: contact*=lerpf(1.,smoothstep(0.,.22,age),exchange)
	var follow := smoothstep(0,.28,age)*contact
	var cut_side := -1. if actor._slash_dir=="left" else 1.
	var recoil := actor._hurt_flash
	var twist := lerpf(.14*sin(stride),side*(.105*cos(PI*u)+.10*drive),hop_weight)
	var lean := lerpf(-maxf(.025,InkRun.torso_lean(stride/TAU,0.,actor.run_drive)),-.16-.22*drive-.15*flight+.09*smoothstep(.66,.91,u),hop_weight)
	twist += ready*(.51 if form!=1 else -.39)+thrust*.30-release*.43
	lean += body_motion.y+.085*ready-.25*thrust-.10*release
	twist += body_motion.z
	joints["Torso"].rotation = Vector3(lean+.23*recoil,twist+cut_side*(.64*follow-.22*contact),weight_shift*1.15)
	joints["Head"].rotation = Vector3(-.86*lean-.045*drive,-.67*twist-.27*cut_side*follow,-weight_shift)
	for signum: float in [-1.,1.]:
		var suffix := "L" if signum<0 else "R"
		var supporting := (signum<0)==left_supports
		var airborne_z := .035+.19*smoothstep(.08,.87,u)+.18*flight if supporting else .225*(1.-smoothstep(.04,.69,u))-.34*flight+.035*smoothstep(.74,.98,u)
		var lift := .11*smoothstep(.10,.81,u)+.25*sin(PI*smoothstep(.15,.90,u)) if supporting else .11*(1.-smoothstep(.03,.47,u))+.31*flight
		var run_phase := fposmod(actor.stride_phase*.25+(.5 if signum>0. else 0.),1.)
		var run_sole := actor.run_feet[0 if signum<0. else 1]
		var roll := InkRun.shoe_pitch(run_phase,actor.run_drive)*(1.-actor.footwork_weight)
		var pivot := .20 if roll>=0. else -.057
		var heel := figure.ankle_height
		var ankle_height := heel*cos(roll)+pivot*sin(roll)
		var ankle := Vector3(signum*(.108+.048*flight*hop_weight+.034*exchange),
				lerpf(lerpf(ankle_height,heel,sprint)-run_sole.y*.0105,heel+lift,hop_weight),
				lerpf(-run_sole.x*.01+lerpf(.20-pivot*(1.-cos(roll)),.05,sprint),airborne_z,hop_weight))
		# Turn the feet with the hips in flight. A full path-facing stride crosses
		# the legs through each other when the body pivots sideways to meet the fan.
		ankle = ankle.rotated(Vector3.UP,lerp_angle(0.,path_heading-heading,1.-exchange))
		if not supporting:
			ankle.z+=.11*thrust
		var lock := 0.
		if hop>=0 and hop<=stones.size()-1:
			lock = 1.-smoothstep(.095,.19,u) if supporting else smoothstep(.86,.955,u)
			var landing := i if supporting else next
			var mark := stones[landing]
			var contact_yaw := lerp_angle(prior_yaw if supporting else next_yaw,heading,exchange)
			# Land on the outside edge before changing direction. The hips can
			# pass the loaded foot without pulling that knee across the other leg.
			var exit_step := (stones[mini(landing+1,stones.size()-1)]-mark).rotated(Vector3.UP,-contact_yaw)
			var width := .108+clampf(signum*exit_step.x*.051,0.,.17)*(1.-exchange)
			var offset := Vector3(signum*width,heel,.035).rotated(Vector3.UP,contact_yaw)
			ankle = ankle.lerp(figure.to_local(mark+offset),lock)
		# Both feet receive this strike on the same rock. The front foot reaches
		# the rock first and carries the forward shift; the rear heel releases first.
		var plant := brace if signum>0. else smootherstep(-180.,-30.,attack_age)*(1.-smootherstep(62.,208.,attack_age))*exchange
		if plant>0.:
			var seat := stones[duel.slots[form]]
			var direction := (opponent-seat)*Vector3(1,0,1)
			var facing_yaw := atan2(-direction.x,-direction.z)
			var stance := Vector3(signum*.12,heel,-.255 if signum>0. else .295).rotated(Vector3.UP,facing_yaw)
			ankle=ankle.lerp(figure.to_local(seat+stance),plant)
		# The departing foot rolls over its ball, then points in flight. The other
		# foot swings through and levels out as it accepts weight on the next rock.
		var heel_rise := .86*smootherstep(.028,.20,u)-.43*smootherstep(.48,.99,u) if supporting else \
				.43*(1.-smootherstep(.09,.68,u))+.19*smootherstep(.64,.86,u)*(1.-smootherstep(.92,1.,u))
		var push_off := .58*smootherstep(.035,.19,u)*(1.-smootherstep(.24,.51,u))
		var shoe_pitch := lerpf(-roll*(1.-sprint),-lerpf(heel_rise,push_off,plant),hop_weight)
		var toe := joints["Toe"+suffix]
		var planted := maxf(lock,plant)*hop_weight
		ankle += (toe.position-toe.position.rotated(Vector3.RIGHT,shoe_pitch))*planted
		toe.rotation.x = maxf(0.,-shoe_pitch)*planted
		place_boot(joints,suffix,ankle,shoe_pitch)

		var running_arm := InkRun.arm_angles(run_phase,actor.run_drive)
		var sweep_arm := lerpf(running_arm.x,signum*side*(.50*cos(PI*u)-.38*sin(TAU*u)),hop_weight)
		var arm := Vector3(.19+sweep_arm,0.,signum*(.20+.12*flight*hop_weight))
		arm.x -= (.37 if signum<0. else .11)*flight*hop_weight
		var flex := .76+.23*maxf(0.,signum*side*cos(PI*(u-.08)))-.15*flight
		flex = lerpf(running_arm.y-running_arm.x,flex,hop_weight)
		var forearm_roll := signum*.10
		var wrist := Vector3(-.16,.04*signum,0.)
		if signum<0.:
			arm += Vector3(-.24,.18,-.32)*maxf(ready,release)
		else:
			var chamber := Vector3(1.78,-.47,.67) if form!=1 else Vector3(.63,.55,.82)
			arm = arm.lerp(chamber,ready)
			flex = lerpf(flex,1.12,ready)
			forearm_roll = lerpf(forearm_roll,.33,ready)
			wrist = wrist.lerp(Vector3(-.27,.12,.10),ready)
			if attacking:
				var rising := actor._slash_dir=="up"
				var overhead := actor._slash_dir=="down"
				var start_pitch := 2.52 if overhead else (.20 if rising else 1.05)
				var end_pitch := 2.24 if rising else (.16 if overhead else 1.02)
				arm = arm.lerp(Vector3(lerpf(start_pitch,end_pitch,smoothstep(0.,.34,age)),cut_side*(.67-1.5*follow),cut_side*(.26+1.17*follow)),contact)
				flex = lerpf(flex,1.02-.73*follow,contact)
				forearm_roll = lerpf(forearm_roll,-.20+cut_side*.61*follow,contact)
				wrist = wrist.lerp(Vector3(-.31+.45*follow,cut_side*.10,cut_side*.12),contact)
		if signum>0. and exchange>0.:
			var approach := smootherstep(-185.,-8.,attack_age)*(1.-smootherstep(42.,205.,attack_age))*exchange
			var reach := maxf(release,approach)
			arm = arm.lerp(Vector3(1.46,-.28,.22),reach)
			flex = lerpf(flex,.42,reach)
			forearm_roll = lerpf(forearm_roll,-.12,reach)
		joints["Shoulder"+suffix].rotation = arm
		var roll_axis := -joints["Wrist"+suffix].position.normalized()
		joints["Elbow"+suffix].quaternion = Quaternion(Vector3.RIGHT,flex)*Quaternion(roll_axis,forearm_roll)
		joints["Wrist"+suffix].rotation = wrist

static func place_boot(rig: Dictionary[String,Node3D],suffix: String,target: Vector3, toe_pitch: float) -> void:
	# Place the ankle in 3D first; solve the knee in the resulting leg plane.
	var thigh := rig["Thigh"+suffix]
	var shin := rig["Shin"+suffix]
	var ankle := rig["Ankle"+suffix]
	var upper := shin.position.length()
	var lower := ankle.position.length()
	var delta := target-(rig["Pelvis"].position+thigh.position)
	var down := Vector2(delta.x,delta.y).length()
	var forward := -delta.z
	var reach := clampf(Vector2(down,forward).length(),absf(upper-lower)+.001,upper+lower-.001)
	var hip := atan2(forward,down)+acos(clampf((upper*upper+reach*reach-lower*lower)/(2.*upper*reach),-1,1))
	var knee := -acos(clampf((reach*reach-upper*upper-lower*lower)/(2.*upper*lower),-1,1))
	thigh.quaternion = Quaternion(Vector3.BACK,atan2(delta.x,-delta.y))*Quaternion(Vector3.RIGHT,hip)
	shin.rotation = Vector3(knee,0,0)
	ankle.quaternion = (thigh.quaternion*shin.quaternion).inverse()*Quaternion(Vector3.RIGHT,toe_pitch)

func _blade_trail(ms: float, actor: Player) -> void:
	var age_from_fan := ms-duel.hit_ms
	var span := 100. if age_from_fan>=0. and age_from_fan<300. else 128.
	while not sweep.is_empty() and (ms < float(sweep[0]["t"]) or ms-float(sweep[0]["t"]) > span):
		sweep.pop_front()
	if actor.state in [Player.ActionState.SLASH,Player.ActionState.FRENZY] and (sweep.is_empty() or ms > float(sweep[-1]["t"])):
		var sword := joints["Dao"]
		var inner := .28 if age_from_fan>=0. and age_from_fan<300. else .46
		sweep.append({"t":ms,"edge":sword.to_global(cutting_edge[-1]), "spine":sword.to_global(figure.edge_at(inner))})
	blade.clear_surfaces()
	if sweep.size()<2: return
	blade.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in sweep.size():
		var sample: Dictionary=sweep[i]
		var age := clampf((ms-float(sample["t"]))/span,0,1)
		blade.surface_set_color(Color("#e5efe2",(1.-age)*.88))
		blade.surface_set_uv(Vector2(float(i)/(sweep.size()-1),0.))
		blade.surface_add_vertex(sample["edge"])
		blade.surface_set_color(Color("#294e4b",(1.-age)*.65))
		blade.surface_set_uv(Vector2(float(i)/(sweep.size()-1),1.))
		blade.surface_add_vertex(sample["spine"])
	blade.surface_end()

func _draw() -> void:
	if terrain == null: return
	terrain.draw_guide(self, coverage, depth_scale, project)

