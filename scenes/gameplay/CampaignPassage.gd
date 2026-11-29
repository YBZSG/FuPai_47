class_name CampaignPassage
extends Node2D

const ACTORS := 2
const GROUND := 4
const METRE := .01
const DEPTH_RENDER := preload("res://scenes/gameplay/DepthRendering.gd")
const WATER_SURFACE := preload("res://scenes/gameplay/WaterSurface.gd")
const THROWN_STONE := preload("res://scenes/gameplay/ThrownStone.tres")
# Chart times. The last river crossing stays in depth through the boarding/child coda.
const DEPTH_PHRASES := [[],
	[Vector2(15500,35000),Vector2(65500,82500),Vector2(109500,124000)],
	[Vector2(30500,39500),Vector2(47500,57000),Vector2(77500,98500)],
	[Vector2(29500,41750),Vector2(61500,88250),Vector2(110000,124000)],
	[Vector2(47500,56500),Vector2(61000,71500),Vector2(109500,124000)],
	[Vector2(30500,41750),Vector2(76500,89250),Vector2(110000,124000)]]
const TURN_MS := 2500.
const HARBOUR := preload("res://assets/world/campaign/harbour.glb")
const SETS := [null,preload("res://assets/world/campaign/bridge_village.glb"),preload("res://assets/world/campaign/stockade_fort.glb"),preload("res://assets/world/campaign/night_feature.glb"),HARBOUR,HARBOUR]
var chapter: int
var entrance: float
var exit_ms: float
var amount := 0.
var coverage := 0.
var turning := false
var cast_visible := false
var cast_mix := 0.
var orbit_mix := 0.
var stage: GameStage
var area := Rect2()
var world := SubViewport.new()
var lens := Camera3D.new()
var printing := Sprite2D.new()
var hero := CampaignActor.new()
var opponents: Dictionary[int,CampaignActor] = {}
var cast: Array[CampaignActor] = []
var mounted: CampaignRider
var ferry_marks: Array[Node3D] = []
var upper_step: Node3D
var lower_step: Node3D
var ferry_deck: Node3D
var boat_hand: Node3D
var projectiles: Dictionary[String,MeshInstance3D] = {}
var projectile_origins: Dictionary[String,Vector3] = {}
var distance_3d := 23.
var running := true
var reflection := SubViewport.new()
var mirror := Camera3D.new()
var water_ink := ShaderMaterial.new()
var _water_surface: WATER_SURFACE
var route_samples: Array = []
var route_step := .10
var night_lamps: Array[Vector4] = []
var world_materials: Array[ShaderMaterial] = []
var lamp_focus := Vector3.INF
var interior_cut := Plane()
var porters: Array[BridgePorter] = []
var bridge_open_ms := INF
var mist_inks: Array[ShaderMaterial] = []
var daylight_sky: ShaderMaterial
var silk_ink := ShaderMaterial.new()
var duel_phrases: Array[Vector2] = []
## Start of reveal, full depth, last full-depth frame, return to paper.
var depth_shots: Array[Vector4] = []
var bind_glint := MeshInstance3D.new()

func _frame_route() -> void:
	for phrase: Vector2 in DEPTH_PHRASES[chapter]:
		depth_shots.append(Vector4(phrase.x,phrase.x+TURN_MS,phrase.y-TURN_MS,phrase.y))
	var spans := stage.terrain.spans
	var first_platform := true
	var i := 0
	while i < spans.size():
		var span := spans[i]
		var kind := str(span["kind"])
		i += 1
		if kind!="bridge" and not (chapter==2 and kind=="scaffold"): continue
		if kind=="scaffold" and first_platform:
			first_platform=false
			continue
		var start := float(span["a"])
		var end := float(span["b"])
		var reveal := start-TURN_MS
		# Pivot during the grounded landing between the first two jumps.
		if kind=="scaffold" and i>=2 and spans[i-2]["kind"]=="scaffold":
			var previous := spans[i-2]
			reveal=lerpf(float(previous["a"]),start,.92)
			start=lerpf(start,end,.08)
		while i<spans.size() and spans[i]["kind"]==kind:
			end=float(spans[i]["b"])
			i+=1
		depth_shots.append(Vector4(reveal,start,end,end+TURN_MS))
	depth_shots.sort_custom(func(a: Vector4,b: Vector4) -> bool: return a.x<b.x)
	# When two reveals overlap, keep the lens in depth until the last landing.
	# A brief reversal between adjacent bridges looks like a second camera cut.
	var joined: Array[Vector4] = []
	for shot: Vector4 in depth_shots:
		if joined.is_empty() or shot.x>joined[-1].w:
			joined.append(shot)
		else:
			var last := joined[-1]
			joined[-1]=Vector4(last.x,minf(last.y,shot.y),maxf(last.z,shot.z),maxf(last.w,shot.w))
	depth_shots=joined
	entrance=depth_shots[0].x
	exit_ms=depth_shots[0].w

func configure(owner_stage: GameStage) -> void:
	stage=owner_stage
	chapter=stage.chapter_index
	_frame_route()
	var charts := [null,preload("res://assets/world/campaign/bridge_path.json"),preload("res://assets/world/campaign/stockade_path.json"),preload("res://assets/world/campaign/night_path.json")]
	var route: Dictionary=(charts[chapter] as JSON).data if chapter<4 else (preload("res://assets/world/campaign/harbour_path.json") as JSON).data
	route_samples=route["samples"]
	route_step=float(route["step"])
	DEPTH_RENDER.configure_view(world, Viewport.MSAA_4X if chapter in [1,2,3] else Viewport.MSAA_2X)
	if chapter>=4 and not OS.has_feature("mobile"): world.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	add_child(world)
	world.add_child(lens)
	world.add_child(bind_glint)
	bind_glint.hide()
	if chapter in [2,3]:
		# Follow these individual musical exchanges; the approach between them stays wide.
		var featured: Array = [45,71] if chapter==2 else [29,54,67,70]
		for note: Dictionary in stage._chart_data["notes"]:
			if int(note["id"]) not in featured: continue
			var start := float(note["time_ms"])
			var length_ms := float(note["duration_ms"])
			if note["type"]=="slash": length_ms=float(note["sub_hits"][-1]["offset_ms"])
			duel_phrases.append(Vector2(start,start+length_ms))
		var sparkle := QuadMesh.new()
		sparkle.size=Vector2(.52,.52)
		bind_glint.mesh=sparkle
		var glint_ink := ShaderMaterial.new()
		glint_ink.shader=preload("res://scenes/gameplay/BladeGlint.gdshader")
		sparkle.material=glint_ink
		bind_glint.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.current=true
	lens.far=180.
	if chapter==2: lens.far=240.
	# The final ink print already outlines the mobile image. Avoid copying the scene color and depth tiles.
	if not OS.has_feature("mobile"):
		var contour := MeshInstance3D.new()
		var page := QuadMesh.new()
		page.size=Vector2(2.,2.)
		contour.mesh=page
		contour.layers=4
		contour.extra_cull_margin=16384.
		contour.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var contour_ink := ShaderMaterial.new()
		contour_ink.shader=preload("res://scenes/gameplay/CampaignContour.gdshader")
		# Draw after opaque geometry, before water and sword ribbons. Reflection excludes layer 4.
		contour_ink.render_priority=-120
		contour.material_override=contour_ink
		lens.add_child(contour)
	var environment := WorldEnvironment.new()
	var atmosphere := Environment.new()
	atmosphere.background_mode=Environment.BG_SKY
	var night := chapter in [3,5]
	var paper: Color=[Color.WHITE,Color("#e3d4b5"),Color("#e6d0b8"),Color("#73839d"),Color("#ded1b4"),Color("#70809a")][chapter]
	atmosphere.background_color=paper
	var sky := Sky.new()
	var sky_ink := ShaderMaterial.new()
	sky_ink.shader=preload("res://scenes/gameplay/QingMoSky.gdshader")
	sky_ink.set_shader_parameter("cloud_pigment",preload("res://assets/art/campaign/qingmo_clouds_v1.png"))
	sky_ink.set_shader_parameter("night",1. if night else 0.)
	sky_ink.set_shader_parameter("far_ridges",preload("res://assets/art/campaign/pass_ridges.png"))
	sky_ink.set_shader_parameter("chapter_paint",stage._chapter_paper.texture)
	# Only sample the open mountain/sky part of each original painting. Towers,
	# bridges and houses occupy the physical scene and must stay below the skyline.
	sky_ink.set_shader_parameter("paint_strip",[Vector2.ZERO,Vector2(.015,.57),Vector2(.015,.47),Vector2(.34,.86),Vector2(.015,.55),Vector2(.015,.55)][chapter])
	sky_ink.set_shader_parameter("paper_horizon",[0.,.42,.42,.32,.42,.44][chapter])
	sky_ink.set_shader_parameter("ridge_height",[0.,.56,.68,.44,.51,.51][chapter])
	sky_ink.set_shader_parameter("ridge_bearing",[0.,.26,.71,.38,.45,.45][chapter])
	sky_ink.set_shader_parameter("horizon",Color("#6e8794" if night else "#f0deba"))
	sky_ink.set_shader_parameter("zenith",Color("#182e47" if night else "#91b6b8"))
	daylight_sky=sky_ink
	sky.sky_material=sky_ink
	atmosphere.sky=sky
	atmosphere.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	atmosphere.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	atmosphere.ambient_light_energy=.19 if night else .13
	atmosphere.ambient_light_color=Color("#8fa9c7" if night else "#8bafa5")
	atmosphere.glow_enabled=not OS.has_feature("mobile")
	if OS.has_feature("mobile"):
		atmosphere.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	atmosphere.glow_intensity=.10 if night else .12
	atmosphere.glow_hdr_threshold=1.10
	atmosphere.glow_bloom=0.
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		atmosphere.ssao_enabled=true
		atmosphere.ssao_radius=.65
		atmosphere.ssao_intensity=1.25
		atmosphere.ssao_light_affect=.55
		atmosphere.volumetric_fog_enabled=true
		atmosphere.volumetric_fog_density=0.
		atmosphere.volumetric_fog_length=70.
		atmosphere.volumetric_fog_detail_spread=2.5
		atmosphere.volumetric_fog_anisotropy=.36
		atmosphere.volumetric_fog_ambient_inject=.25
		atmosphere.volumetric_fog_temporal_reprojection_amount=.78
		for moment: float in [18000.,27000.,51000.,60000.,98000.,108000.]:
			var mist := FogVolume.new()
			var foot := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(moment))
			var tangent := Basis(Vector3.UP,route_angle(foot.x))
			mist.size=Vector3(30.,5.,17.)
			mist.position=point(Vector2(foot.x,stage.terrain.ground_at(moment)))+tangent*Vector3(0.,-2.3,-5.5)
			mist.basis=tangent
			var mist_ink := ShaderMaterial.new()
			mist_ink.shader=preload("res://scenes/gameplay/ValleyMist.gdshader")
			mist_ink.set_shader_parameter("pigment",Color("#738fa9" if night else "#ccdccc"))
			mist.material=mist_ink
			mist_inks.append(mist_ink)
			world.add_child(mist)
		for moment: float in ([7000.,37000.,74000.,114000.] if chapter==2 else []):
			var mist := FogVolume.new()
			var foot := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(moment))
			var tangent := Basis(Vector3.UP,route_angle(foot.x))
			mist.size=Vector3(25.,14.,18.)
			mist.position=point(Vector2(foot.x,stage.terrain.ground_at(moment)))+tangent*Vector3(0.,3.,-12.)
			mist.basis=tangent
			var mist_ink := ShaderMaterial.new()
			mist_ink.shader=preload("res://scenes/gameplay/ValleyMist.gdshader")
			mist_ink.set_shader_parameter("density",.011)
			mist_ink.set_shader_parameter("pigment",Color("#738fa9" if night else "#ccdccc"))
			mist.material=mist_ink
			mist_inks.append(mist_ink)
			world.add_child(mist)
	# Lightweight sun/moon volumetric shafts along key scenic landmarks (PC & Android friendly).
	var ray_shader := preload("res://scenes/gameplay/InkGodRay.gdshader")
	var ray_quad := QuadMesh.new()
	ray_quad.size = Vector2(11.0, 20.0)
	for moment: float in [24000., 62000., 102000.]:
		var foot := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(moment))
		var tangent := Basis(Vector3.UP, route_angle(foot.x))
		var shaft := MeshInstance3D.new()
		shaft.mesh = ray_quad
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft.position = point(Vector2(foot.x, stage.terrain.ground_at(moment))) + tangent * Vector3(0.0, 7.2, -9.0)
		shaft.basis = tangent * Basis.from_euler(Vector3(deg_to_rad(10.0), deg_to_rad(18.0), deg_to_rad(-22.0 if not night else 18.0)))
		var ray_mat := ShaderMaterial.new()
		ray_mat.shader = ray_shader
		ray_mat.set_shader_parameter("ray_color", Color("#9ec0e6") if night else Color("#ffefd0"))
		ray_mat.set_shader_parameter("intensity", 0.11 if night else 0.12)
		shaft.material_override = ray_mat
		mist_inks.append(ray_mat)
		world.add_child(shaft)
	environment.environment=atmosphere
	world.add_child(environment)
	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees=Vector3(-29.,109.,0.) if chapter==1 else Vector3(-12.,135.,0.)
	sunlight.light_color=Color("#b9c4d6" if night else "#fff0d9")
	sunlight.light_energy=1.02 if night else 1.48
	if chapter>=4:
		sunlight.rotation_degrees=Vector3(-32.,-42.,0.)
		if night:
			var final_x := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(116000.)).x
			sunlight.rotation_degrees=Vector3(-7.5,rad_to_deg(route_angle(final_x))+149.,0.)
		sunlight.light_color=Color("#c0c7da" if night else "#fff1da")
		sunlight.light_energy=1.02 if night else 1.42
	sunlight.shadow_enabled=true
	sunlight.directional_shadow_max_distance=65.
	if OS.has_feature("mobile"):
		sunlight.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sunlight.directional_shadow_max_distance = 24.
	if chapter==2:
		sunlight.rotation_degrees=Vector3(-28.,103.,0.)
		sunlight.light_color=Color("#ffebd7")
		sunlight.light_energy=1.35
		sunlight.light_volumetric_fog_energy=.70
		sunlight.shadow_bias=.10
		sunlight.shadow_normal_bias=2.0
	daylight_sky.set_shader_parameter("sun_direction",sunlight.basis.z)
	world.add_child(sunlight)
	reflection.render_target_update_mode=SubViewport.UPDATE_DISABLED
	reflection.world_3d=world.find_world_3d()
	add_child(reflection)
	reflection.add_child(mirror)
	mirror.cull_mask=1
	mirror.far=lens.far
	water_ink.shader=preload("res://scenes/gameplay/CampaignWater.gdshader")
	water_ink.set_shader_parameter("painted_reflection",OS.has_feature("mobile"))
	if OS.has_feature("mobile"):
		water_ink.set_shader_parameter("bank_paint",stage._chapter_paper.texture)
	else:
		water_ink.set_shader_parameter("reflection",reflection.get_texture())
	water_ink.set_shader_parameter("wash",preload("res://assets/art/creek_water_pigment.png"))
	water_ink.set_shader_parameter("moonlit",chapter==5)
	var scenery := (SETS[chapter] as PackedScene).instantiate() as Node3D
	if chapter==1:
		scenery.add_child((preload("res://assets/world/campaign/bridge_banks.glb") as PackedScene).instantiate())
	world.add_child(scenery)
	silk_ink.shader=preload("res://scenes/gameplay/PassageSilk.gdshader")
	silk_ink.set_shader_parameter("night",night)
	var materials: Dictionary[String,ShaderMaterial] = {}
	if chapter==3:
		for lamp: Array in (preload("res://assets/world/campaign/night_lamps.json") as JSON).data:
			night_lamps.append(Vector4(lamp[0],lamp[1],lamp[2],lamp[3]))
	for part: MeshInstance3D in scenery.find_children("*","MeshInstance3D",true,false):
		var kind := str(part.name).get_slice("__",1)
		if kind=="Fire":
			part.visible=chapter==5
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if not materials.has(kind):
				var embers := ShaderMaterial.new()
				embers.shader=preload("res://scenes/gameplay/HarbourEmbers.gdshader")
				embers.set_shader_parameter("embers",preload("res://assets/art/campaign/harbour_embers.png"))
				materials[kind]=embers
			part.material_override=materials[kind]
			continue
		if not materials.has(kind):
			var ink := ShaderMaterial.new()
			ink.shader=preload("res://scenes/gameplay/CampaignWorldInk.gdshader")
			ink.set_shader_parameter("wash",preload("res://assets/art/campaign/ink_strata.png"))
			ink.set_shader_parameter("masonry",preload("res://assets/art/campaign/bank_faces.png"))
			ink.set_shader_parameter("architecture",preload("res://assets/art/campaign/architecture_wash_v2.png") if not night else preload("res://assets/art/campaign/architecture_ink.png"))
			ink.set_shader_parameter("mist",paper)
			ink.set_shader_parameter("cliff_paint",preload("res://assets/art/creek_cliff_ink.png"))
			ink.set_shader_parameter("road_paint",RouteTerrain.ROAD_SURFACES)
			ink.set_shader_parameter("road_row",mini(chapter-1,3)*.25)
			ink.set_shader_parameter("stockade",chapter==2)
			ink.set_shader_parameter("night",1. if night else 0.)
			ink.set_shader_parameter("warm_wash",not night)
			ink.set_shader_parameter("stone_paving",chapter!=2)
			ink.set_shader_parameter("directional_wash",true)
			ink.set_shader_parameter("follow_fog",true)
			if chapter==3:
				ink.set_shader_parameter("mural",preload("res://assets/art/campaign/hall_pine_screen.png"))
			ink.set_shader_parameter("distant",kind=="Distant")
			ink.set_shader_parameter("kind",1. if kind=="Water" else 2. if kind=="Lantern" else 3. if kind in ["Cliff","Distant","Earth"] else 4. if kind in ["Wood","DarkWood"] else 5. if kind=="Roof" else 6. if kind=="Wall" else 7. if kind=="Stone" else 8. if kind=="Floor" else 9. if kind=="Mural" else 10. if kind=="Riverbank" else 0.)
			if kind=="Foliage":
				ink.shader=preload("res://scenes/gameplay/CreekPine.gdshader")
				ink.set_shader_parameter("branches",preload("res://assets/art/campaign/pine_wash_clusters.png") if chapter!=3 else preload("res://assets/art/creek_pine_bough.png"))
				ink.set_shader_parameter("mist",paper)
				if chapter!=3: ink.set_shader_parameter("painted_clusters",true)
				if night: ink.set_shader_parameter("leaf_tint",Vector3(.48,.64,.82))
				if chapter==3: ink.set_shader_parameter("interior_camera",true)
			elif kind in ["WillowSpray","BroadSpray","PineSpray"]:
				ink.shader=preload("res://scenes/gameplay/RiverLeaves.gdshader")
				ink.set_shader_parameter("branches",preload("res://assets/art/campaign/pine_wash_clusters.png") if kind=="PineSpray" else preload("res://assets/art/campaign/river_leaf_sprays.png"))
				ink.set_shader_parameter("atlas_range",Vector2(0.,1.) if kind=="PineSpray" else Vector2(.5 if kind=="BroadSpray" else 0.,.5))
				ink.set_shader_parameter("night",night)
				ink.set_shader_parameter("mist",paper)
			materials[kind]=ink
			world_materials.append(ink)
		part.material_override=materials[kind]
		if kind=="Rope" and (str(part.name).begins_with("RiverBoat_") or str(part.name).begins_with("BoatBuilders_")):
			_attach_silk(part,preload("res://assets/world/campaign/river_sail.glb"),true)
		elif kind=="DarkWood" and str(part.name).begins_with("Watchpost_"):
			_attach_silk(part,preload("res://assets/world/campaign/watch_pennant.glb"),false)
		elif kind=="Lantern" and str(part.name).begins_with("GalleryBay_"):
			_attach_silk(part,preload("res://assets/world/campaign/lantern_fringe.glb"),false)
		if kind=="Floor" or (str(part.name).begins_with("LandingHouse_") and kind=="Roof"):
			part.create_trimesh_collision()
			var support := part.get_child(0) as StaticBody3D
			support.collision_layer=GROUND
			support.collision_mask=0
		if kind=="Water" and (chapter==1 or chapter>=4):
			part.material_override=water_ink
			part.layers=2
			_water_surface = WATER_SURFACE.new(part, Rect2(-28.,-168.,575.,216.), 1.8)
	if _water_surface:
		GameManager.water_quality_changed.connect(_update_water_quality)
		_update_water_quality()
	world.add_child(hero)
	hero.build("traveler")
	hero.rotation.y=-PI*.5
	if chapter==1:
		for i in 3:
			var porter := BridgePorter.new()
			world.add_child(porter)
			porters.append(porter)
	if chapter>=4:
		mounted=CampaignRider.new()
		world.add_child(mounted)
		mounted.configure(self)
		for dock in 3:
			for label: String in ["Bank","Pier","Bow"]:
				ferry_marks.append(scenery.find_child(label+str(dock),true,false) as Node3D)
		upper_step=scenery.find_child("UpperStep",true,false) as Node3D
		lower_step=scenery.find_child("LowerStep",true,false) as Node3D
		ferry_deck=scenery.find_child("FerryDeck",true,false) as Node3D
		boat_hand=scenery.find_child("BoatHand",true,false) as Node3D
		for i in 2:
			var villager := BridgePorter.new(BridgePorter.Duty.CHILD if chapter==5 and i==1 else BridgePorter.Duty.BOATMAN)
			world.add_child(villager)
			porters.append(villager)
	printing.texture=world.get_texture()
	printing.hide()
	printing.centered=false
	printing.z_index=3
	var ink_print := ShaderMaterial.new()
	ink_print.shader=preload("res://scenes/gameplay/CreekPrint.gdshader")
	ink_print.set_shader_parameter("pigment_grade",true)
	ink_print.set_shader_parameter("night_grade",night)
	printing.material=ink_print
	add_child(printing)
	stage._bursts.hide()

func _update_water_quality() -> void:
	_water_surface.set_geometric(GameManager.uses_geometric_water())

func _attach_silk(support: MeshInstance3D, model: PackedScene, boat: bool) -> void:
	var bounds := support.global_transform*support.get_aabb()
	var base := bounds.get_center()
	var nearest := 0
	var distance := INF
	for i in range(0,route_samples.size(),12):
		var sample: Array=route_samples[i]
		var gap := Vector2(base.x-float(sample[0]),base.z+float(sample[1])).length_squared()
		if gap<distance:
			distance=gap
			nearest=i
	var yaw := float(route_samples[nearest][2])
	if boat:
		# The ribs of the awning span the boat's centreline. Step the mast just
		# forward of the canopy, through the forward timber deck.
		base+=Vector3.RIGHT.rotated(Vector3.UP,yaw)*1.29
		base.y=bounds.position.y-.15
	else:
		var top := str(support.name).begins_with("Watchpost_")
		var vertices: PackedVector3Array=support.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		base=support.to_global(vertices[0])
		for vertex in vertices:
			var at := support.to_global(vertex)
			if (top and at.y>base.y) or (not top and at.y<base.y): base=at
		if top: base.y-=.06
		else:
			var center := Vector3.ZERO
			var count := 0
			for vertex in vertices:
				var at := support.to_global(vertex)
				if at.y<base.y+.015 and at.distance_squared_to(base)<.20:
					center+=at
					count+=1
			base=center/count
	var prop := model.instantiate() as Node3D
	world.add_child(prop)
	prop.transform=Transform3D(Basis(Vector3.UP,yaw),base)
	for mesh: MeshInstance3D in prop.find_children("*","MeshInstance3D",true,false): mesh.material_override=silk_ink

func reset_cast() -> void:
	bridge_open_ms=INF
	bind_glint.hide()
	for actor in cast:
		actor.hide()
		actor.note_id = -1
	opponents.clear()
	if mounted: mounted.reset()
	hero.strokes.clear()
	for pebble: MeshInstance3D in projectiles.values(): pebble.queue_free()
	projectiles.clear()
	projectile_origins.clear()
	if stage._combat_ink: stage._combat_ink.strokes.clear()

func _cast_anchor(note: NoteObject) -> NoteObject:
	var data := note.note_data
	var next: NoteObject = stage._note_nodes.get(int(data["id"]) + 1)
	if data["enemy_type"] == "archer_volley" and next and not next.fighter.horse and next.note_data["enemy_type"] == "archer_body" and float(next.note_data["time_ms"]) - float(data["time_ms"]) < 2100.:
		return next
	return note

func _end_ms(data: Dictionary) -> float:
	match data["type"]:
		"slash": return float(data["sub_hits"][-1]["time_ms"])
		"frenzy": return float(data["frenzy_end_ms"])
		"parry": return float(data["volley"][-1]["time_ms"])
	return float(data["time_ms"]) + maxf(float(data["duration_ms"]), 0.)

func prepare_cast(notes: Dictionary) -> void:
	# Reserve only as many bodies of each kind as can share a shot. The archer
	# shooting a volley and the archer struck afterwards occupy the same slot.
	var free_after := PackedFloat64Array()
	free_after.resize(cast.size())
	free_after.fill(-INF)
	for note: NoteObject in notes.values():
		if note.fighter.horse: continue
		var anchor := _cast_anchor(note)
		var id := int(anchor.note_data["id"])
		if opponents.has(id): continue
		var start := float(note.note_data["time_ms"]) - 1750.
		var slot := 0
		while slot < cast.size() and (cast[slot].form != note.fighter.form or free_after[slot] > start):
			slot += 1
		if slot == cast.size():
			var actor := CampaignActor.new()
			actor.hide()
			world.add_child(actor)
			actor.build(note.fighter.form)
			cast.append(actor)
			free_after.append(0.)
		var end := maxf(_end_ms(note.note_data), _end_ms(anchor.note_data))
		if note.note_data["type"] == "slash" and not note.note_data["keep_silver"]:
			end = maxf(end, float(note.note_data["frenzy_end_ms"]))
		free_after[slot] = end + (1000. if chapter == 3 else 650.)
		opponents[id] = cast[slot]

func stop() -> void:
	running=false
	printing.hide()
	if mounted: mounted.paper.hide()
	world.render_target_update_mode=SubViewport.UPDATE_DISABLED
	reflection.render_target_update_mode=SubViewport.UPDATE_DISABLED
	stage.player.show()
	stage.player.modulate.a=1.
	stage.player.scale=Vector2.ONE

func warm_combat() -> void:
	var effects: Array[Mesh] = [THROWN_STONE]
	if bind_glint.mesh: effects.append(bind_glint.mesh)
	DEPTH_RENDER.warm_first_strike(lens, hero, hero.rig["SwordGrip"], hero.rig["SheathedGrip"],
		hero.blade, hero.global_transform.affine_inverse(), effects)

func set_time(ms: float, rect: Rect2, foot: Vector2) -> void:
	if not running: return
	bind_glint.hide()
	area=rect
	coverage=0.
	for shot: Vector4 in depth_shots:
		if ms < shot.x: break
		if ms < shot.w:
			coverage=maxf(coverage,CreekCrossing.smootherstep(shot.x,shot.y,ms)*(1.-CreekCrossing.smootherstep(shot.z,shot.w,ms)))
	# The far bank appears first. At the runner the paper is already filled
	# before the camera pivots away from the feet that mark the cut.
	orbit_mix=smoothstep(.54,1.,coverage)
	cast_mix=smoothstep(.70,.93,coverage)
	cast_visible=cast_mix>0.
	turning=orbit_mix>0.
	printing.visible=coverage>0.
	(printing.material as ShaderMaterial).set_shader_parameter("reveal",coverage)
	var ending := chapter>=4 and ms>=117830.
	world.render_target_update_mode=SubViewport.UPDATE_ALWAYS if printing.visible else SubViewport.UPDATE_DISABLED
	if not OS.has_feature("mobile"):
		reflection.render_target_update_mode=SubViewport.UPDATE_ALWAYS if printing.visible and (chapter==1 or chapter>=4) else SubViewport.UPDATE_DISABLED
	stage._chapter_paper.visible=coverage<1.
	stage.terrain.visible=coverage<1.
	stage.player.visible=cast_mix<1.
	stage.player.modulate.a=1.-cast_mix
	hero.visible=cast_visible
	var pixels := DEPTH_RENDER.viewport_size(stage.get_window().size,1600)
	if world.size != pixels:
		world.size=pixels
		if not OS.has_feature("mobile"): reflection.size=Vector2i(maxi(128,pixels.x/2),maxi(80,pixels.y/2))
	printing.position=rect.position
	printing.scale=rect.size/Vector2(world.size)
	hero.position=point(foot)
	hero.rotation.y=route_angle(foot.x)-PI*.5
	if cast_visible: hero.hero_body(ms,stage.player)
	hero.set_page_opacity(cast_mix)
	if hero.visible and stage.player.jump_phase<0.:
		hero.settle_on_roof(world.find_world_3d().direct_space_state)
	for mist_ink: ShaderMaterial in mist_inks: mist_ink.set_shader_parameter("clock",ms*.001)
	daylight_sky.set_shader_parameter("clock",ms*.001)
	silk_ink.set_shader_parameter("clock",ms*.001)
	amount=1.
	var yaw: float=[0.,-.78,.32,-.52,.41,-.36][chapter]*amount
	var pitch: float=[0.,.12,.26,.17,.20,.17][chapter]*amount
	var center := point(rect.get_center())
	var pivot := hero.position+Vector3(1.9,1.1,0.)
	var orbit := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
	lens.global_transform=Transform3D(orbit,pivot+orbit*(center.lerp(pivot,amount*.22)+Vector3.BACK*(distance_3d-amount*(9.5 if chapter==1 else 5.5))-pivot))
	var bridge_zoom := 1.8
	var beat := Conductor.get_ms_per_beat()
	var close := 0.
	var release := 0.
	for phrase: Vector2 in duel_phrases:
		if ms<phrase.x-2.6*beat or ms>phrase.y+2.2*beat: continue
		close=CreekCrossing.smootherstep(phrase.x-2.6*beat,phrase.x+.12*beat,ms)*(1.-CreekCrossing.smootherstep(phrase.y+.22*beat,phrase.y+2.2*beat,ms))
		release=smoothstep(phrase.x,phrase.y+.4*beat,ms)
		break
	var night_zoom := 1.9
	var night_depth := 12.
	if chapter==1: pose_bridge_carriers(ms)
	if chapter in [1,2]:
		var shot := bridge_camera(ms) if chapter==1 else stockade_camera(ms)
		shot=shot.lerp(Vector3(-.55+.28*release,-.105,2.55),close)
		bridge_zoom=shot.z
		amount=absf(sin(shot.x))
		var framing := Vector3((rect.get_center().x-foot.x)*METRE,(foot.y-rect.get_center().y)*METRE,0.)
		framing=framing.lerp(Vector3(rect.size.x*METRE*.12,rect.size.y*METRE*.255,0.),close)
		var view := Basis(Vector3.UP,shot.x)*Basis(Vector3.RIGHT,shot.y)
		var tangent := Basis(Vector3.UP,route_angle(foot.x))
		lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		lens.near=.05
		var camera_foot := point(foot) if chapter==2 else hero.position
		lens.global_transform=Transform3D(tangent*view,camera_foot+tangent*view*(framing/bridge_zoom+Vector3.BACK*10.))
		if chapter==1 and ms>=bridge_open_ms:
			var reveal := CreekCrossing.smootherstep(bridge_open_ms+100.,bridge_open_ms+1450.,ms)
			var middle := porters[1]
			var across := Basis(Vector3.UP,middle.rotation.y+PI*.5-.46)*Basis(Vector3.RIGHT,-.22)
			var eye := middle.position+Vector3.UP*.90+across.z*9.5
			lens.global_transform=lens.global_transform.interpolate_with(Transform3D(across,eye),reveal)
			bridge_zoom=lerpf(bridge_zoom,1.82,reveal)
	if chapter==3:
		# The chart keeps its musical distance; the whole scene follows its real bend.
		# Camera offsets are expressed in the route's local frame, preserving screen controls.
		amount=0.
		for orbit_span: Vector2 in [Vector2(24000,42000),Vector2(62000,82000),Vector2(94000,114000)]:
			amount=maxf(amount,CreekCrossing.smootherstep(orbit_span.x,orbit_span.x+2200.,ms)*(1.-CreekCrossing.smootherstep(orbit_span.y-2200.,orbit_span.y,ms)))
		var tangent := Basis(Vector3.UP,route_angle(foot.x))
		var local_orbit := Basis(Vector3.UP,lerpf(-.20-.34*amount,-.53+.32*release,close))*Basis(Vector3.RIGHT,lerpf(-.14-.06*amount,-.075,close))
		var framing := Vector3((rect.get_center().x-foot.x)*METRE*.75,(foot.y-rect.get_center().y)*METRE*1.15,0.)
		framing=framing.lerp(Vector3(rect.size.x*METRE*.115,rect.size.y*METRE*.27,0.),close)
		night_zoom=lerpf(1.90+.12*amount,2.76,close)
		night_depth=lerpf(12.,8.6,close)
		# A modest perspective separates the garden from the actors. The front wall
		# is sectioned at the same local plane as the old inside-gallery camera.
		lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		lens.near=.05
		var position_local := local_orbit*(framing/night_zoom+Vector3.BACK*night_depth)
		lens.global_transform=Transform3D(tangent*local_orbit,hero.position+tangent*position_local)
		var cut_normal := Vector3(lens.basis.z.x,0.,lens.basis.z.z).normalized()
		var cut_point := hero.position+tangent*(local_orbit*(framing/night_zoom+Vector3.BACK*2.2))
		var cut := Vector4(cut_normal.x,cut_normal.y,cut_normal.z,cut_normal.dot(cut_point)-.05)
		interior_cut=Plane(cut_normal,cut.w)
		silk_ink.set_shader_parameter("interior_plane",cut)
		var focus := hero.position+tangent*Vector3(2.4,1.5,0.)
		for ink: ShaderMaterial in world_materials:
			ink.set_shader_parameter("interior_plane",cut)
			ink.set_shader_parameter("focus",focus)
			ink.set_shader_parameter("hero_foot",hero.position)
		if hero.position.distance_squared_to(lamp_focus)>4.:
			lamp_focus=hero.position
			night_lamps.sort_custom(func(a: Vector4,b: Vector4) -> bool:
				return Vector3(a.x,a.y,a.z).distance_squared_to(lamp_focus)<Vector3(b.x,b.y,b.z).distance_squared_to(lamp_focus))
			var nearby := PackedVector4Array(night_lamps.slice(0,16))
			for ink: ShaderMaterial in world_materials:
				ink.set_shader_parameter("lamp_count",nearby.size())
				ink.set_shader_parameter("lamps",nearby)
		if cast_visible: hero.light_from_lantern(night_lamps[0],night_lamps[1])
	lens.fov=rad_to_deg(2.*atan(rect.size.y*.5*METRE/distance_3d))
	if chapter in [1,2]: lens.fov=rad_to_deg(2.*atan(rect.size.y*.5*METRE/(bridge_zoom*10.)))
	if chapter==3: lens.fov=rad_to_deg(2.*atan(rect.size.y*.5*METRE/(night_zoom*night_depth)))
	if chapter>=4:
		# The two visits share a crossing. Reframe the return only after the final input.
		var coda := CreekCrossing.smootherstep(117830.,118720.,ms)
		var board := chapter==4 and ending
		amount=lerpf(1.,.82 if chapter==4 else .63,coda)
		update_ferry(ms)
		if ending: finish_harbour(ms,board)
		var tangent := Basis(Vector3.UP,route_angle(foot.x))
		var arrival_view := CreekCrossing.smootherstep(118590.,119740.,ms) if board else 0.
		var oblique := lerpf(-.87,-.36,coda) if chapter==4 else lerpf(-.98,-.47,coda)
		var pursuit := smoothstep(CampaignRider.ENCOUNTER_MS-2200.,CampaignRider.ENCOUNTER_MS,ms)*(1.-coda)
		oblique=lerpf(oblique,-.52+.045*sin(ms*.00054),pursuit)
		var framing := Vector3((rect.get_center().x-foot.x)*METRE,(foot.y-rect.get_center().y)*METRE,0.)
		var zoom := lerpf(1.,1.58,amount)
		var depth := lerpf(distance_3d,11.,amount)
		var view := tangent*Basis(Vector3.UP,(oblique-.82*arrival_view)*amount)*Basis(Vector3.RIGHT,-.13*amount-.28*arrival_view)
		lens.near=.10
		lens.global_transform=Transform3D(view,hero.position+view*(framing/zoom+Vector3.BACK*depth))
		lens.fov=rad_to_deg(2.*atan(rect.size.y*.5*METRE/(zoom*depth)))
	if orbit_mix<1.:
		var side_basis := Basis(Vector3.UP,route_angle(foot.x))
		var offset := Vector2((rect.get_center().x-foot.x)*METRE,(foot.y-rect.get_center().y)*METRE)
		var target_local := lens.to_local(hero.position)
		var target_half := tan(deg_to_rad(lens.fov)*.5)
		var flat_half := rect.size.y*.5*METRE/distance_3d
		var depth := lerpf(distance_3d,-target_local.z,orbit_mix)
		var half := lerpf(flat_half,target_half,orbit_mix)
		var plane := (-offset/(distance_3d*flat_half)).lerp(Vector2(target_local.x,target_local.y)/(-target_local.z*target_half),orbit_mix)
		var blended := side_basis.slerp(lens.basis,orbit_mix)
		lens.global_transform=Transform3D(blended,hero.position-blended*Vector3(plane.x*depth*half,plane.y*depth*half,-depth))
		lens.fov=rad_to_deg(2.*atan(half))
	amount*=orbit_mix
	stage.player.position=project_point(hero.position)-foot if stage.player.visible else Vector2.ZERO
	stage.player.scale=Vector2.ONE*lerpf(1.,project_point(hero.position).distance_to(project_point(hero.position+Vector3.UP))*METRE,orbit_mix)
	if mounted: mounted.pose(ms)
	if not OS.has_feature("mobile"):
		mirror.fov=lens.fov
		var sight := -lens.basis.z
		mirror.position=Vector3(lens.position.x,(-21. if chapter>=4 else -21.2)-lens.position.y,lens.position.z)
		mirror.look_at(mirror.position+Vector3(sight.x,-sight.y,sight.z))
	water_ink.set_shader_parameter("clock",ms*.001)
	if chapter!=3:
		var contacts := PackedVector4Array([Vector4(hero.position.x,hero.position.y,hero.position.z,1.-stage.terrain.flight_at(ms))])
		for actor in cast:
			if actor.visible and contacts.size()<12:
				var fade := float(actor.pigment.get_shader_parameter("dissolve"))
				contacts.append(Vector4(actor.position.x,actor.position.y,actor.position.z,1.-fade))
		for ink: ShaderMaterial in world_materials:
			ink.set_shader_parameter("contact_count",contacts.size())
			ink.set_shader_parameter("contacts",contacts)
	for stroke: Dictionary in stage._combat_ink.strokes:
		stroke["origin"]=project_point(stroke["world_origin"])
		stroke["contact"]=project_point(stroke["world_contact"])

func pose_bridge_carriers(ms: float) -> void:
	var center_x := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(118500.)).x*METRE
	var opening := maxf(0.,(ms-bridge_open_ms)*.001)
	for i in porters.size():
		var arrive := clampf((ms-112900.-i*395.)/3300.,0.,1.)
		var leave := maxf(0.,opening-i*.19)
		var speed := 1.-exp(-leave/.35)
		var walked := 2.20*smoothstep(0.,1.,arrive)+1.24*(leave-.35*speed)
		var x := center_x-3.4-2.2+walked-i*2.2
		var arch := clampf((x-center_x+9.)/18.4,0.,1.)
		var h := -stage.terrain.ground_at(118500.)*METRE+.29+.7*sin(PI*arch)
		porters[i].position=point(Vector2(x/METRE,-h/METRE))+Basis(Vector3.UP,route_angle(x/METRE))*Vector3(0,0,-12.)
		porters[i].rotation.y=route_angle(x/METRE)-PI*.5
		porters[i].pose(walked,maxf(4.*arrive*(1.-arrive),speed),i*.61,ms*.001)
		if printing.visible: porters[i].clothing.follow_pose()

func update_ferry(ms: float) -> void:
	var dock := 0 if ms<38000. else 1 if ms<84000. else 2
	var bank := ferry_marks[dock*3].global_position
	var pier := ferry_marks[dock*3+1].global_position
	var bow := ferry_marks[dock*3+2].global_position
	var start: float=[22300.,50200.,112300.][dock]
	for i in porters.size():
		if dock==2 and i==1: continue
		var villager := porters[i]
		var time := ms-start-850.*i
		var u := smoothstep(0.,4400.,time) if chapter==5 else 0.
		if dock==2 and chapter==4: u=.86 if i==0 else .38
		var foot := bank.lerp(pier,minf(u/.72,1.)).lerp(bow,smoothstep(.72,1.,u))
		var along := (pier-bank).normalized()
		villager.position=foot+Vector3(along.z,0.,-along.x)*(.26 if i==0 else -.30)
		villager.rotation.y=atan2(-along.x,-along.z)
		var walk := sin(PI*u) if chapter==5 else 0.
		var distance := bank.distance_to(foot) if u<=.72 else bank.distance_to(pier)+pier.distance_to(foot)
		villager.pose(distance,walk,.5*i,ms*.001)
		var greet := (.5+.5*sin(ms*.003+float(i)))*.18 if chapter==4 else 0.
		villager.rig["ShoulderL"].rotation.x+=.40*greet
		villager.rig["ElbowL"].rotation.x+=.35*greet
	if chapter==4 and dock==2:
		var receiver := porters[1]
		receiver.position=boat_hand.global_position
		var to_guest := ferry_deck.global_position-receiver.position
		receiver.rotation.y=atan2(-to_guest.x,-to_guest.z)
		receiver.pose(0.,0.,.51,ms*.001)
		var reach := smoothstep(117600.,119000.,ms)
		receiver.rig["Torso"].rotation.x-=.09+.20*reach
		receiver.rig["Pelvis"].position.y-=.034*reach
		receiver.rig["ShoulderL"].rotation=Vector3(.44+.82*reach,-.13,-.12)
		receiver.rig["ElbowL"].rotation.x=.30+.14*reach
	elif chapter==5 and dock==2:
		var child := porters[1]
		var distance := stage.terrain.sample_distance(ms)-475.
		var stride := 1.
		if ms>=117900.:
			var child_start := stage.terrain.sample_distance(117900.)-475.
			var destination := stage.terrain.sample_distance(118430.)-75.
			var speed := (stage.terrain.sample_distance(117950.)-stage.terrain.sample_distance(117850.))/100.
			var u := clampf((ms-117900.)/2050.,0.,1.)
			distance=lerpf(child_start,destination,smoothstep(0.,1.,u))+speed*2050.*u*(1.-u)*(1.-u)
			stride=1.-smoothstep(.63,1.,u)
		var foot := stage.terrain.curve.sample_baked(maxf(distance,0.))
		child.position=point(foot)+Basis(Vector3.UP,route_angle(foot.x))*Vector3(0,0,.16)
		child.rotation.y=route_angle(foot.x)-PI*.5
		child.pose(distance*METRE,stride,.17,ms*.001)
		var waiting_for_hand := smoothstep(118820.,119810.,ms)
		child.rig["Torso"].rotation.x-=.08*waiting_for_hand
		child.rig["Head"].rotation.x-=.17*waiting_for_hand
		child.rig["ShoulderR"].rotation.x+=.92*waiting_for_hand
		child.rig["ElbowR"].rotation.x+=.48*waiting_for_hand
	if printing.visible:
		for villager in porters: villager.clothing.follow_pose()

func finish_harbour(ms: float,board: bool) -> void:
	# Decelerate into the step, preserving the speed at the start of the last phrase.
	var u := clampf((ms-117830.)/1200.,0.,1.)
	var clock := 117830.+1200.*(u-.5*u*u)
	var at := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(clock))
	hero.position=point(at)
	var partner := porters[1]
	var partner_wrist := partner.rig["WristL" if board else "WristR"]
	var hand := partner_wrist.to_global(Vector3(0,-.072,-.010))
	var hop := 0.
	var landing := 0.
	if board:
		var rim := upper_step.global_position
		var pier := lower_step.global_position
		var toward := (pier-rim).normalized()
		var runout := smoothstep(117830.,118690.,ms)
		hero.position=hero.position.lerp(rim,runout)
		hero.rotation.y=lerp_angle(hero.rotation.y,atan2(-toward.x,-toward.z),runout)
		if ms>=118690.:
			var flight := clampf((ms-118690.)/760.,0.,1.)
			hero.position=rim.lerp(pier,smoothstep(0.,1.,flight))
			hero.position.y=lerpf(rim.y,pier.y,flight*flight)+.14*sin(PI*flight)
			hop=sin(PI*flight)
			landing=smoothstep(119420.,119510.,ms)*(1.-smoothstep(119510.,119680.,ms))
		if ms>=119450.:
			var crossing := smoothstep(119450.,119850.,ms)
			hero.position=hero.position.lerp(ferry_deck.global_position,crossing)+Vector3.UP*.13*sin(PI*crossing)
			hop=.45*sin(PI*crossing)
		var to_host := boat_hand.global_position-ferry_deck.global_position
		hero.rotation.y=lerp_angle(hero.rotation.y,atan2(-to_host.x,-to_host.z),smoothstep(119240.,119790.,ms))
	else:
		var toward_child := partner.position-hero.position
		hero.rotation.y=lerp_angle(hero.rotation.y,atan2(-toward_child.x,-toward_child.z),smoothstep(118150.,119330.,ms)*.91)
	var settle := smoothstep(119360.,119840.,ms) if board else smoothstep(117950.,119020.,ms)
	var resting_height := .69 if board else .815-.115*smoothstep(118750.,119780.,ms)
	hero.rig["Pelvis"].position.y=lerpf(hero.rig["Pelvis"].position.y,resting_height,settle)
	hero.rig["Pelvis"].position.y-=landing*.11
	hero.rig["Torso"].rotation=hero.rig["Torso"].rotation.lerp(Vector3(-.21 if board else -.19,.24 if board else .18,0.),settle)
	hero.rig["Head"].rotation=hero.rig["Head"].rotation.lerp(Vector3(.07 if board else -.14,.35 if board else .14,0.),settle)
	for i in 2:
		var suffix := "L" if i==0 else "R"
		var ankle := hero.to_local(hero.rig["Ankle"+suffix].global_position)
		var planted := Vector3(-.12 if i==0 else .12,.04,.17 if i==0 else -.18)
		var plant := smoothstep(119340.+i*55.,119760.+i*55.,ms) if board else smoothstep(118260.+i*180.,119200.+i*180.,ms)
		var lifted := Vector3(planted.x,.15 if i==0 else .24,-.20 if i==0 else .20)
		CreekCrossing.place_boot(hero.rig,suffix,ankle.lerp(lifted,hop).lerp(planted,plant),0.)
		var wrist := hero.rig["Wrist"+suffix]
		var reaching := suffix==("R" if board else "L")
		var rest := hero.to_global(Vector3(-.24 if i==0 else .24,.84,.045))
		var palm := Vector3(-.024,-.080,.040) if suffix=="R" else Vector3(.010,-.072,-.010)
		wrist.quaternion=wrist.quaternion.slerp(Quaternion(Vector3.RIGHT,-.10),settle)
		FigureSkin.meet_contact(hero.rig["Shoulder"+suffix],hero.rig["Elbow"+suffix],
			wrist.to_global(palm),hand if reaching else rest,
			hero.global_basis*Vector3(-.55 if i==0 else .55,-.62,.28),settle)
	if printing.visible: hero.leg_skin.follow_pose()
	hero.rig["SwordGrip"].visible=false
	hero.rig["SheathedGrip"].visible=true

func stockade_camera(ms: float) -> Vector3:
	var shots: Array[Vector4]=[
		Vector4(0.,-1.04,-.08,1.75),Vector4(14000.,-1.17,-.12,1.75),
		Vector4(30000.,-1.12,-.14,1.72),Vector4(46000.,-.98,-.09,1.85),
		Vector4(62000.,-1.16,-.14,1.75),Vector4(78000.,-1.10,-.10,1.80),
		Vector4(95000.,-.92,-.08,1.90),Vector4(111000.,-1.16,-.14,1.72),
		Vector4(120000.,-1.03,-.10,1.65)]
	for i in range(shots.size()-1):
		if ms<=shots[i+1].x:
			var a := shots[i]
			var b := shots[i+1]
			var blend := CreekCrossing.smootherstep(a.x,b.x,ms)
			return Vector3(a.y,a.z,a.w).lerp(Vector3(b.y,b.z,b.w),blend)
	return Vector3(shots[-1].y,shots[-1].z,shots[-1].w)

func bridge_camera(ms: float) -> Vector3:
	var shots: Array[Vector4]=[
		Vector4(0.,-1.24,-.16,1.8),Vector4(16000.,-1.30,-.18,1.8),
		Vector4(30000.,-1.06,-.16,1.85),Vector4(40000.,-1.18,-.20,1.85),
		Vector4(48000.,-1.20,-.34,1.70),Vector4(64000.,-1.15,-.26,1.8),
		Vector4(78000.,-1.14,-.20,1.85),Vector4(85000.,1.02,-.16,1.85),
		Vector4(90000.,1.00,-.16,1.85),Vector4(96000.,-1.22,-.30,1.75),
		Vector4(112000.,-1.18,-.20,1.85),Vector4(117500.,-1.00,-.24,1.65),
		Vector4(119500.,-.78,-.28,1.35)]
	for i in range(shots.size()-1):
		if ms<=shots[i+1].x:
			var t := CreekCrossing.smootherstep(shots[i].x,shots[i+1].x,ms)
			return Vector3(shots[i].y,shots[i].z,shots[i].w).lerp(Vector3(shots[i+1].y,shots[i+1].z,shots[i+1].w),t)
	return Vector3(shots[-1].y,shots[-1].z,shots[-1].w)

func point(p: Vector2) -> Vector3:
	var slot := clampf(p.x*METRE/route_step,0.,route_samples.size()-1.001)
	var i := int(slot)
	var a: Array=route_samples[i]
	var b: Array=route_samples[i+1]
	return Vector3(lerpf(a[0],b[0],slot-i)+minf(p.x*METRE,0.),-p.y*METRE,-lerpf(a[1],b[1],slot-i))

func route_angle(x: float) -> float:
	var slot := clampf(x*METRE/route_step,0.,route_samples.size()-1.001)
	var i := int(slot)
	return lerpf(route_samples[i][2],route_samples[i+1][2],slot-i)

func forward_at(x: float) -> Vector3:
	return Basis(Vector3.UP,route_angle(x))*Vector3.RIGHT

func project_actor(p: Vector2) -> Vector2:
	if not turning: return p-area.position
	return (p-area.position).lerp(lens.unproject_position(point(p))*printing.scale,orbit_mix)

func project_point(p: Vector3) -> Vector2:
	return lens.unproject_position(p)*printing.scale+area.position

func knife_track(ms: float,note: NoteObject,reaction_ms: float) -> Transform3D:
	var data := note.note_data
	var contact := float(data["time_ms"])
	var at := note.route_point+Vector2(112,0)
	if data["type"] in ["hold","slash","frenzy"]:
		var ending := float(data["sub_hits"][-1]["time_ms"]) if data["type"]=="slash" else contact+float(data["duration_ms"])
		if data["type"]=="frenzy": ending=float(data["frenzy_end_ms"])
		var travel := ms
		if ms<contact+200.:
			var u := clampf((ms-contact+200.)/400.,0.,1.)
			travel=contact+400.*(u*u*u-.5*u*u*u*u)
		elif ms>ending-200.:
			var u := clampf((ms-ending+200.)/400.,0.,1.)
			travel=ending-200.+400.*(u-u*u*u+.5*u*u*u*u)
		at=stage.terrain.curve.sample_baked(stage.terrain.sample_distance(travel))+Vector2(112,0)
	if data["state"]=="completed" and note._grade!="miss":
		# Impact adds a brief skid; foot planning must not anticipate an unplayed hit.
		var skid := clampf((reaction_ms-note.feedback_ms)/560.,0.,1.)
		at.x+=165.*(1.-pow(1.-skid,3.))
	return Transform3D(Basis(Vector3.UP,route_angle(at.x)+PI*.5),point(at))

func update_note(note: NoteObject,ms: float) -> void:
	note.spatial_world=turning
	note.cue_scale=1.
	note.cue_opacity=1.
	# A missed fighter passes behind the runner. Its fading ink cannot paint
	# a second silhouette over the hero's recoil on the paper view.
	note.z_index=-3 if note.note_data["state"]=="missed" else 0
	note.trail_scales.clear()
	note.trail_opacities.clear()
	note.fighter.painted=false
	note.fighter.pebbles.clear()
	var data := note.note_data
	var id := int(data["id"])
	var physical_note := note
	var anchor := _cast_anchor(note)
	var cast_id := int(anchor.note_data["id"])
	if data["enemy_type"]=="archer_body" and stage._note_nodes.has(id-1):
		var previous: NoteObject=stage._note_nodes[id-1]
		if previous.note_data["type"]=="parry" and float(data["time_ms"])-float(previous.note_data["time_ms"])<2100.:
			if ms<float(previous.note_data["volley"][-1]["time_ms"])+200.: physical_note=previous
	var contact := float(data["time_ms"])
	var ending := _end_ms(data)
	var active := ms>contact-1750. and ms<ending+(1000. if chapter==3 else 650.)
	if anchor!=note: active=ms>contact-1750. and ms<float(anchor.note_data["time_ms"])+650.
	if note.fighter.horse:
		# One rider owns the whole musical encounter. Each note still draws its cue.
		pass
	elif not active:
		if anchor==note and opponents[cast_id].note_id==id and (physical_note==note or ms<float(physical_note.note_data["time_ms"])-1750.):
			opponents[cast_id].hide()
	else:
		var actor := opponents[cast_id]
		if actor.note_id != cast_id:
			actor.note_id = cast_id
			actor.strokes.clear()
			actor.blade.clear_surfaces()
			if actor.tailored_cloth: actor.tailored_cloth.previous_ms = -INF
		actor.visible=cast_visible
		actor.set_page_opacity(cast_mix)
		actor.retreat_feet.clear()
		actor.retreat_weight=0.
		var at := anchor.route_point+Vector2(112,0)
		if data["type"] in ["hold","slash","frenzy"] and ms>contact:
			at=stage.terrain.curve.sample_baked(stage.terrain.sample_distance(minf(ms,ending)))+Vector2(120,0)
		elif data["type"]=="parry" and anchor==note:
			at=stage.terrain.curve.sample_baked(stage.terrain.sample_distance(ending+600.))+Vector2(112,0)
		elif note.fighter.launch_from.length_squared()>100.:
			at+=note.fighter.launch_from*(1.-smoothstep(contact-610.,contact-15.,ms))
		if chapter in [1,2] and data["type"]=="parry":
			var landing_span := stage.terrain._span_at(float(anchor.note_data["time_ms"]))
			if float(landing_span["lift"])>0.:
				at=stage.terrain.curve.sample_baked(stage.terrain.sample_distance(float(landing_span["b"])))+Vector2(80,0)
		actor.position=point(at)
		actor.rotation.y=route_angle(at.x)+PI*.5
		var air := 0.
		var compression := 0.
		var ascent := 0.
		var landed := false
		var hit_age := ms-note.feedback_ms
		var bridge_exit: bool=chapter in [1,2] and data["type"]!="parry" and data["state"]=="completed" and note._grade!="miss" and float(stage.terrain._span_at(contact)["lift"])==0.
		actor.rotation.z=0.
		actor.pigment.set_shader_parameter("dissolve",0.)
		if chapter==1 and actor.form=="pole":
			actor.transform=knife_track(ms,note,ms)
			if data["type"] in ["hold","slash","frenzy"]:
				actor.retreat_steps(ms,contact-200.,Conductor.get_ms_per_beat(),func(t: float) -> Transform3D: return knife_track(t,note,ms))
		if bridge_exit:
			if actor.form!="pole": actor.transform=knife_track(ms,note,ms)
			actor.pigment.set_shader_parameter("dissolve",smoothstep(180.,460.,hit_age))
		if chapter in [1,2,3] and data["type"]!="parry":
			var span := stage.terrain._span_at(contact)
			var following: bool=data["type"] in ["hold","slash","frenzy"] and ms>=contact
			if chapter==3 and float(span["lift"])==0. and data["state"]=="completed" and note._grade!="miss":
				var retreat := 1.-pow(1.-clampf(hit_age/560.,0.,1.),3.)
				actor.position+=forward_at(at.x)*retreat*1.65
				actor.rotation.z=-.19*sin(PI*retreat)
				actor.pigment.set_shader_parameter("dissolve",smoothstep(180.,460.,hit_age))
			if actor.form in ["knife","captain"] and float(span["lift"])==0.:
				actor.transform=knife_track(ms,note,ms)
				if data["type"] in ["hold","slash","frenzy"]:
					actor.retreat_steps(ms,contact-200.,Conductor.get_ms_per_beat(),func(t: float) -> Transform3D: return knife_track(t,note,ms))
			if float(span["lift"])>0.:
				var arrival := point(anchor.route_point+Vector2(112,0))
				var surface := -stage.terrain.ground_at(contact)*METRE
				var lifted := arrival.y-surface>.08
				var takeoff := contact-650.
				if lifted and ms<contact:
					var start_ms := float(span["b"])
					var start := point(stage.terrain.curve.sample_baked(stage.terrain.sample_distance(start_ms))+Vector2(80,0))
					var u := clampf((ms-takeoff)/650.,0.,1.)
					actor.position=start.lerp(arrival,u)+Vector3.UP*.48*sin(PI*u)
					air=smoothstep(0.,.16,u)
					compression=smoothstep(takeoff-220.,takeoff-75.,ms)*(1.-smoothstep(takeoff-50.,takeoff+70.,ms))
					ascent=cos(PI*u)
				elif following:
					var travel_ms := minf(ms,ending)
					actor.position=point(stage.terrain.curve.sample_baked(stage.terrain.sample_distance(travel_ms))+Vector2(112,0))
					var phase := stage.terrain.jump_phase_at(travel_ms)
					air=smoothstep(.0,.24,stage.terrain.flight_at(travel_ms))
					compression=smoothstep(.0,.045,phase)*(1.-smoothstep(.045,.105,phase))*.70+smoothstep(.90,.953,phase)*(1.-smoothstep(.953,1.,phase))*.90
					ascent=1.-phase*2.
				elif lifted:
					actor.position=arrival
					air=1.
				if data["state"] in ["completed","missed"]:
					if note._grade!="miss":
						var seconds := clampf(hit_age*.001,0.,1.)
						actor.position+=Basis(Vector3.UP,route_angle(at.x) if chapter in [1,2,3] else 0.)*Vector3(seconds*6.8,seconds*1.5-5.0*seconds*seconds,-seconds*1.4)
						actor.pigment.set_shader_parameter("dissolve",smoothstep(420.,920.,hit_age))
						actor.rotation.z=-.85*smoothstep(0.,600.,hit_age)
						air=maxf(air,smoothstep(0.,110.,hit_age))
						if seconds>.15:
							var query := PhysicsRayQueryParameters3D.create(actor.position+Vector3.UP*3.,actor.position-Vector3.UP*3.,GROUND)
							var support := world.find_world_3d().direct_space_state.intersect_ray(query)
							if not support.is_empty() and actor.position.y<float(support["position"].y):
								var settle := smoothstep(0.,.20,float(support["position"].y)-actor.position.y)
								actor.position.y=support["position"].y
								air*=1.-settle
								compression=.8*settle
								actor.rotation.z=lerpf(actor.rotation.z,-.28,settle)
								landed=true
					else:
						var land_ms := maxf(float(span["b"]),ending+450.)
						var land := point(stage.terrain.landing_near(land_ms)+Vector2(80,0))
						var u := smoothstep(0.,550.,hit_age)
						actor.position=actor.position.lerp(land,u)
						air*=1.-u
		if chapter==1 and actor.form=="thrower":
			var lane := sin(float(cast_id)*2.27)
			actor.position+=actor.basis.x*(.43*lane)
			actor.rotate_object_local(Vector3.UP,.24*lane)
		actor.enemy_pose(ms,physical_note,air,compression,ascent)
		if landed or (chapter in [1,2,3] and air<.001): actor.settle_on_roof(world.find_world_3d().direct_space_state)
		if cast_visible and chapter==3: actor.light_from_lantern(night_lamps[0],night_lamps[1])
		if cast_visible and actor.form in ["knife","captain"] and data["type"]=="hold" and data["state"]=="active":
			# A moving bind has one point on both blades, including while retreating uphill.
			var weight := stage.player.push_weight
			var pressure := sin(ms/Conductor.get_ms_per_beat()*TAU)
			var bind := hero.position.lerp(actor.position,.52)+Vector3.UP*(1.34+.045*pressure)
			hero.meet_blade(bind,weight)
			actor.meet_blade(bind,weight)
			if weight>.83:
				bind_glint.global_transform=Transform3D(lens.global_basis,bind+lens.global_basis.z*.025)
				bind_glint.scale=Vector3.ONE*(.42+.45*pow(.5+.5*pressure,3.))
				bind_glint.show()
		if actor.form=="knife": actor.finish_dressed_pose(ms)
		if chapter not in [1,2,3] and data["state"] in ["completed","missed"] and data["type"]!="parry":
			actor.position+=forward_at(at.x)*.42*smoothstep(0.,400.,hit_age)
			actor.rotation.z=-.26*sin(PI*clampf(hit_age/650.,0.,1.)) if note._grade!="miss" else 0.
			actor.pigment.set_shader_parameter("dissolve",smoothstep(180.,510.,hit_age))
		if cast_mix<1.:
			var on_paper := project_point(actor.position)
			note.fighter.paper_root=on_paper-note.position
			note.fighter.air=air
			note.fighter.ascent=ascent
			note.fighter.load_weight=compression
			note.fighter.paper_scale=.89*on_paper.distance_to(project_point(actor.position+Vector3.UP))*METRE
			note.fighter.paper_opacity=1.-cast_mix
			note.fighter.painted=physical_note==note and (anchor==note or ms<float(data["volley"][-1]["time_ms"])+200.)
		if data["type"]=="parry":
			note.fighter.hand=project_point(actor.rig["WristR"].global_position)-(area.position+project_actor(note.position))
			for i in data["volley"].size():
				var shot: Dictionary=data["volley"][i]
				var key := "%d_%d"%[id,i]
				var t := 1.-(float(shot["time_ms"])-ms)/NoteObject.ARROW_FLIGHT_MS
				var flying: bool=shot["state"]=="pending" and t>=0. and t<=1.
				if flying:
					if not projectiles.has(key):
						var pebble := MeshInstance3D.new()
						pebble.mesh=THROWN_STONE
						world.add_child(pebble)
						projectiles[key]=pebble
						projectile_origins[key]=actor.rig["StoneHeld" if actor.form=="thrower" else "WristR"].global_position
					var landing := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(float(shot["time_ms"])))
					var aim := point(landing)+forward_at(landing.x)*.28+Vector3.UP*1.14
					projectiles[key].position=projectile_origins[key].lerp(aim,t)+Vector3.UP*.35*sin(PI*t)
					projectiles[key].visible=cast_mix>=.5
					if cast_mix<.5:
						if not note.arrow_origins[i].is_finite():
							var frame := roundi(note.fighter.stroke_frame(float(shot["time_ms"])-NoteObject.ARROW_FLIGHT_MS))
							var palm: Array=ChapterFighter.HANDS.data[note.fighter.form][frame]
							note.arrow_origins[i]=project_point(actor.position)+Vector2(palm[0],palm[1])*note.fighter.paper_scale
						var ink := note.arrow_origins[i].lerp(landing+Vector2(28,-114),t)-Vector2(0,35.*sin(PI*t))
						note.fighter.pebbles.append(ink.lerp(project_point(projectiles[key].position),smoothstep(0.,.5,cast_mix)))
				elif projectiles.has(key): projectiles[key].hide()
	# Only visible cues need screen projection. Keep the longer encounter window
	# above for actors who are already preparing a strike.
	if not turning or ms<contact-maxf(1750.,900.*GameManager.get_approach_multiplier()) or ms>ending+1000.:
		note.spatial_world=false
		return
	var original := note.position
	note.position=area.position+project_actor(original)
	if note.fighter.painted: note.fighter.paper_root+=original-note.position
	note.projected_cue=Vector2.INF
	var badge := note.cue_center()
	note.projected_cue=area.position+project_actor(original+badge)-note.position
	note.cue_scale=cue_size(point(original+badge))
	note.cue_opacity=cue_fade(note.cue_scale)
	var cue_depth := -lens.to_local(point(original+badge)).z
	if cue_depth>lens.near: note.z_index=clampi(roundi(32./cue_depth),0,8)
	if data["type"]=="hold":
		note.projected_trail.clear()
		for p: Vector2 in note.trail_local_points:
			note.projected_trail.append(area.position+project_actor(note.route_point+p+badge)-note.position-note.projected_cue)
			var size := cue_size(point(note.route_point+p+badge))
			note.trail_scales.append(size)
			note.trail_opacities.append(cue_fade(size))

func cue_size(at: Vector3) -> float:
	# A camera-facing half-metre ink seal, with a readable lower bound for distant arrows.
	var half_width := lens.basis.x*.25
	var diameter := ((lens.unproject_position(at+half_width)-lens.unproject_position(at-half_width))*printing.scale).length()
	var size := clampf(diameter/(NoteObject.RADIUS*2.),.48,1.40)
	return lerpf(1.,size,orbit_mix)

func cue_fade(size: float) -> float:
	return lerpf(.66,1.,smoothstep(.48,1.05,size))

func strike(note: NoteObject,kind: String,dir: String,detail: String) -> bool:
	if detail=="完破弹列" or (kind=="hold" and detail!="收刀斩"): return false
	var id := int(note.note_data["id"])
	var index := 1
	var final_hit := kind=="note" or detail=="收刀斩"
	if kind=="slash":
		for hit: Dictionary in note.note_data["sub_hits"]:
			if hit["state"]!="pending": index+=1
		final_hit=note.note_data["sub_hits"][-1]["state"]=="hit"
	elif kind=="frenzy":
		index=int(note.note_data["frenzy_taps"])
		final_hit=index==int(note.note_data["fever_max_taps"])
	var source := hero.rig["WristR"].global_position
	var target := hero.position+forward_at(stage.path_follow.position.x)*.85+Vector3.UP*1.10
	var enemy: CampaignActor = opponents.get(id)
	if enemy and enemy.note_id != id: enemy = null
	if enemy and kind!="parry": target=enemy.position+Vector3(0,1.10,0.)
	if not cast_visible:
		source=point(stage.player.global_position+Vector2(22,-83))
		target=point(note.position+Vector2(40,-90))
	if mounted and note.fighter.horse:
		target=mounted.rider.rig["Torso"].to_global(Vector3(.13,.18,.04))
	var steel := cast_visible and enemy != null and enemy.form in ["knife","captain"] and kind in ["hold","slash"]
	if steel:
		var enemy_sword := enemy.rig["SwordGrip"]
		var our_sword := hero.rig["SwordGrip"]
		var nearest := Geometry3D.get_closest_points_between_segments(our_sword.to_global(Vector3.FORWARD*.13),our_sword.to_global(Vector3.FORWARD*.94),
			enemy_sword.to_global(Vector3.FORWARD*.13),enemy_sword.to_global(Vector3.FORWARD*(.64 if enemy.form=="knife" else .98)))
		if kind=="hold" and bind_glint.visible: target=bind_glint.position
		elif nearest[0].distance_to(nearest[1])<.25: target=(nearest[0]+nearest[1])*.5
	stage._combat_ink.strike(project_point(source),project_point(target),kind,dir,index,final_hit,.72)
	stage._combat_ink.strokes[-1]["world_origin"]=source
	stage._combat_ink.strokes[-1]["world_contact"]=target
	if final_hit:
		if chapter==1 and note.note_data["id"]==96: bridge_open_ms=Conductor.song_time_ms
		stage._strike_ms=Conductor.song_time_ms
		stage._strike_axis=Vector2.from_angle(stage.player._dir_to_angle(dir))*9.
	return steel and final_hit
