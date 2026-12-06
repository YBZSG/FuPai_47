class_name CampaignPassage
extends Node2D

const ACTORS := 2
const GROUND := 4
const STONE_BRIDGE_FLOOR := 8
const METRE := .01
const DEPTH_RENDER := preload("res://scenes/gameplay/DepthRendering.gd")
const WATER_SURFACE := preload("res://scenes/gameplay/WaterSurface.gd")
const THROWN_STONE := preload("res://scenes/gameplay/ThrownStone.tres")
# Chart times. The last river crossing stays in depth through the boarding/child coda.
const DEPTH_PHRASES := [[],
	[Vector2(15500,35000),Vector2(65500,82500),Vector2(109500,124000)],
	[Vector2(30500,39500),Vector2(47500,57000),Vector2(77500,98500)],
	[Vector2(29500,41750),Vector2(61500,88250),Vector2(110000,124000)],
	[Vector2(47500,56500),Vector2(61000,71500),Vector2(79000,98500),Vector2(109500,124000)],
	[Vector2(30500,41750),Vector2(76500,89250),Vector2(110000,124000)]]
const TURN_MS := 2500.
const FERRY_TAKEOFF_MS := 118600.
const FERRY_PIER_CONTACT_MS := 119330.
const FERRY_DECK_CONTACT_MS := 119730.
const SURFACE_RELIEF := {
	"Wood": [preload("res://assets/art/campaign/normals/wood_fibre.png"), .38],
	"DarkWood": [preload("res://assets/art/campaign/normals/wood_fibre.png"), .38],
	"Wall": [preload("res://assets/art/campaign/normals/plaster.png"), .32],
	"Roof": [preload("res://assets/art/campaign/normals/fired_tile.png"), .46],
	"Stone": [preload("res://assets/art/campaign/normals/dressed_stone.png"), .10],
}
const HARBOUR := preload("res://assets/world/campaign/harbour.glb")
const HARBOUR_DAY_R1 := "res://assets/world/campaign/r1/harbour_day_r1/harbour_day_r1.tscn"
const HARBOUR_DAY_PATH_R1 := "res://assets/world/campaign/harbour_day_path_r1.json"
const BEACONS_HARBOUR := "res://assets/world/campaign/r1/beacons_harbour/beacons_harbour.tscn"
const BEACONS_ROUTE := "res://assets/world/campaign/beacons_harbour_path.json"
const SETS := [null,preload("res://assets/world/campaign/r1/bridge_village/bridge_village.tscn"),preload("res://assets/world/campaign/r1/stockade_fort/stockade_fort.tscn"),preload("res://assets/world/campaign/r1/night_feature/night_feature.tscn"),HARBOUR,HARBOUR]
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
var rider_cue: NoteObject
var berth: EndlessBoatLayer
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
var sun_direction: Vector3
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
var _overview_scenery: Node3D
var _overview: CreekCrossing.SceneOverview
var _bridge_view: CreekCrossing.SceneOverview
var _bridge_faces := PackedVector3Array()
var _bridge_bounds := AABB()
var _bridge_range := Vector2.ZERO
var _bridge_steps: Array[Vector3] = []


func bridge_edit_range() -> Vector2:
	return _bridge_range


func _bridge_span_has(ms: float) -> bool:
	return _bridge_range.x < _bridge_range.y and ms >= _bridge_range.x and ms <= _bridge_range.y


func _bridge_ray(from: Vector3, to: Vector3) -> Vector3:
	var nearest := Vector3.INF
	var distance := INF
	for i in range(0, _bridge_faces.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(from, to, _bridge_faces[i], _bridge_faces[i+1], _bridge_faces[i+2])
		if hit is Vector3:
			var depth := from.distance_squared_to(hit)
			if depth < distance:
				nearest = hit
				distance = depth
	return nearest


func _bridge_surface(at: Vector3) -> Vector3:
	var bounds := _bridge_bounds.grow(.002)
	if at.x < bounds.position.x or at.x > bounds.end.x or at.z < bounds.position.z or at.z > bounds.end.z:
		return Vector3.INF
	return _bridge_ray(Vector3(at.x, bounds.end.y + 1., at.z), Vector3(at.x, bounds.position.y - 1., at.z))


func bridge_position(ms: float, offset: Array) -> Vector3:
	if not _bridge_span_has(ms) or offset.size() != 2: return Vector3.INF
	for coord: Variant in offset:
		if not (coord is float or coord is int) or not is_finite(float(coord)): return Vector3.INF
	var foot := stage.terrain.position_at_time(ms)
	var basis := Basis(Vector3.UP, route_angle(foot.x))
	return _bridge_surface(point(foot) + basis * Vector3(float(offset[0]), 0., float(offset[1])))


func bridge_offset_at(ms: float, at: Vector3) -> Array:
	if not _bridge_span_has(ms) or not at.is_finite(): return []
	var surface := _bridge_surface(at)
	if not surface.is_finite() or absf(surface.y - at.y) > .025: return []
	var foot := stage.terrain.position_at_time(ms)
	var local := (at - point(foot)).rotated(Vector3.UP, -route_angle(foot.x))
	return [local.x, local.z]


func _load_bridge_steps() -> void:
	for step: Dictionary in stage._chart_data.get("bridge_steps", []):
		var ms := float(step["time_ms"])
		var offset: Array = step["bridge_offset"]
		if bridge_position(ms, offset).is_finite():
			_bridge_steps.append(Vector3(ms, float(offset[0]), float(offset[1])))
	_bridge_steps.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)


func _bridge_runner_position(ms: float, foot: Vector2) -> Vector3:
	if _bridge_steps.is_empty() or not _bridge_span_has(ms): return Vector3.INF
	var before := Vector3(-INF, 0., 0.)
	var after := Vector3(INF, 0., 0.)
	for step: Vector3 in _bridge_steps:
		if step.x <= ms: before = step
		else:
			after = step
			break
	const BLEND_MS := 900.
	var offset := Vector2.ZERO
	var weight := 0.
	if after.x - before.x <= 2. * BLEND_MS:
		weight = 1.
		offset = Vector2(before.y, before.z).lerp(Vector2(after.y, after.z), smoothstep(before.x, after.x, ms))
	elif ms - before.x < BLEND_MS:
		weight = 1. - smoothstep(before.x, before.x + BLEND_MS, ms)
		offset = Vector2(before.y, before.z)
	elif after.x - ms < BLEND_MS:
		weight = smoothstep(after.x - BLEND_MS, after.x, ms)
		offset = Vector2(after.y, after.z)
	if weight <= 0.: return Vector3.INF
	# Leave the original route untouched at the cut boundaries. Blend height from
	# that route as well, so even a zero-offset key does not add a visible step.
	var fade_in := _bridge_range.x + clampf(_bridge_steps[0].x - _bridge_range.x, 1., 180.)
	var fade_out := _bridge_range.y - clampf(_bridge_range.y - _bridge_steps[-1].x, 1., 180.)
	weight *= smoothstep(_bridge_range.x, fade_in, ms) * (1. - smoothstep(fade_out, _bridge_range.y, ms))
	if weight <= 0.: return Vector3.INF
	var base := point(foot)
	var center := stage.terrain.position_at_time(ms)
	var target := point(center) + Basis(Vector3.UP, route_angle(center.x)) * Vector3(offset.x, 0., offset.y)
	var surface := _bridge_surface(base.lerp(target, weight))
	if surface.is_finite(): surface.y = lerpf(base.y, surface.y, weight)
	return surface


func _bridge_note_position(data: Dictionary) -> Vector3:
	if not data.has("bridge_offset"): return Vector3.INF
	return bridge_position(float(data["time_ms"]), data["bridge_offset"])


func editor_bridge_frame(size: Vector2, zoom: float, pan: Vector2) -> Texture2D:
	if _bridge_faces.is_empty() or not size.is_finite() or size.x <= 0. or size.y <= 0.: return null
	if _overview != null:
		_overview.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _bridge_view == null:
		var middle := stage.terrain.position_at_time((_bridge_range.x + _bridge_range.y) * .5)
		var direction := Vector3(0., -1., -.28).rotated(Vector3.UP, route_angle(middle.x))
		_bridge_view = CreekCrossing.SceneOverview.new(world.find_world_3d(), _bridge_bounds, direction, 3)
		add_child(_bridge_view)
	return _bridge_view.frame(size, zoom, pan)


func editor_bridge_pick(pixel: Vector2, panel_size: Vector2) -> Vector3:
	if _bridge_view == null or not pixel.is_finite() or not panel_size.is_finite() or not Rect2(Vector2.ZERO, panel_size).has_point(pixel): return Vector3.INF
	var ray := _bridge_view.ray_at(pixel, panel_size)
	return _bridge_ray(ray[0], ray[1])


func editor_bridge_project(at: Vector3, panel_size: Vector2) -> Vector2:
	if _bridge_view == null or not at.is_finite() or not panel_size.is_finite() or panel_size.x <= 0. or panel_size.y <= 0.: return Vector2.INF
	return _bridge_view.project_to_panel(at, panel_size)


func editor_scene_overview(size: Vector2, camera_zoom: float, pan: Vector2) -> Texture2D:
	if not is_instance_valid(_overview_scenery) or not size.is_finite() or size.x <= 0.0 or size.y <= 0.0:
		return null
	if _bridge_view != null:
		_bridge_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _overview == null:
		var bounds := CreekCrossing.SceneOverview.scenery_bounds(_overview_scenery, [&"Water", &"Distant"])
		var height := bounds.get_center().y
		for sample: Array in route_samples:
			bounds = bounds.expand(Vector3(sample[0],height,-sample[1]))
		# Ignore the gameplay camera's screen-space ink contour (layer 3).
		_overview = CreekCrossing.SceneOverview.new(world.find_world_3d(), bounds, Vector3(-.25,-1.,-.5), 3)
		add_child(_overview)
	return _overview.frame(size, camera_zoom, pan)


func editor_leave_scene_overview() -> void:
	if _overview != null:
		_overview.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _bridge_view != null:
		_bridge_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _frame_route() -> void:
	if chapter==1:
		# For both bridges, full depth starts as the shoe meets the first sill.
		var crossings: Array[Vector3] = [
			Vector3(stage.terrain.song_at_cue(16000.), stage.terrain.song_at_cue(32000.), 420.),
			Vector3(stage.terrain.song_at_cue(64000.), stage.terrain.song_at_cue(80000.), 680.)]
		for crossing in crossings:
			depth_shots.append(Vector4(crossing.x-1.,crossing.x,crossing.y,crossing.y+crossing.z))
		var coda := stage.terrain.song_at_cue(112000.)
		var final_ms := stage.terrain.song_at_cue(120000.)
		depth_shots.append(Vector4(coda,coda+620.,final_ms,final_ms+1.))
		entrance=depth_shots[0].x
		exit_ms=depth_shots[0].w
		return
	for phrase: Vector2 in DEPTH_PHRASES[chapter]:
		depth_shots.append(Vector4(stage.terrain.song_at_cue(phrase.x),stage.terrain.song_at_cue(phrase.x+TURN_MS),stage.terrain.song_at_cue(phrase.y-TURN_MS),stage.terrain.song_at_cue(phrase.y)))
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

func configure(owner_stage: GameStage, loading: bool) -> void:
	stage=owner_stage
	chapter=stage.chapter_index
	if stage.endless_range != Vector2.ZERO:
		for shot: Array in stage._chart_data["chase_depth"]:
			depth_shots.append(Vector4(shot[0], shot[1], shot[2], shot[3]))
	else:
		_frame_route()
	var charts := [null,preload("res://assets/world/campaign/bridge_path.json"),preload("res://assets/world/campaign/stockade_path.json"),preload("res://assets/world/campaign/night_path.json")]
	var route: Dictionary=(charts[chapter] as JSON).data if chapter<4 else (preload("res://assets/world/campaign/harbour_path.json") as JSON).data
	if stage.endless_range==Vector2.ZERO:
		if chapter==4: route=(load(HARBOUR_DAY_PATH_R1) as JSON).data
		if chapter==5: route=(load(BEACONS_ROUTE) as JSON).data
	route_samples=route["samples"]
	route_step=float(route["step"])
	DEPTH_RENDER.configure_view(world, Viewport.MSAA_4X if chapter in [1,2,3] else Viewport.MSAA_2X)
	if chapter>=4 and not OS.has_feature("mobile") and RenderingServer.get_current_rendering_method()!="gl_compatibility":
		world.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	add_child(world)
	world.add_child(lens)
	world.add_child(bind_glint)
	bind_glint.hide()
	if chapter in [2,3]:
		# Follow these individual musical exchanges; the approach between them stays wide.
		for note: Dictionary in stage._chart_data["notes"]:
			if not note.get("duel_camera", false): continue
			var start := float(note["time_ms"])
			var length_ms := float(note["sub_hits"][-1]["offset_ms"]) if note["type"]=="slash" else float(note["duration_ms"])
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
	var night := chapter in [3,5]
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
		contour_ink.set_shader_parameter("architecture_ink",Color("#313541" if night else "#50382b"))
		# Draw after opaque geometry, before water and sword ribbons. Reflection excludes layer 4.
		contour_ink.render_priority=-120
		contour.material_override=contour_ink
		lens.add_child(contour)
	var environment := WorldEnvironment.new()
	var atmosphere := Environment.new()
	atmosphere.background_mode=Environment.BG_SKY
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
	# HDR glow with 4x MSAA creates white halos at the night swordsmen's wrists.
	atmosphere.glow_enabled=chapter!=3 and not OS.has_feature("mobile")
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
			var foot := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(stage.terrain.song_at_cue(moment)))
			var tangent := Basis(Vector3.UP,route_angle(foot.x))
			mist.size=Vector3(30.,5.,17.)
			mist.position=point(Vector2(foot.x,stage.terrain.ground_at(stage.terrain.song_at_cue(moment))))+tangent*Vector3(0.,-2.3,-5.5)
			mist.basis=tangent
			var mist_ink := ShaderMaterial.new()
			mist_ink.shader=preload("res://scenes/gameplay/ValleyMist.gdshader")
			mist_ink.set_shader_parameter("pigment",Color("#738fa9" if night else "#ccdccc"))
			mist.material=mist_ink
			mist_inks.append(mist_ink)
			world.add_child(mist)
		for moment: float in ([7000.,37000.,74000.,114000.] if chapter==2 else []):
			var mist := FogVolume.new()
			var foot := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(stage.terrain.song_at_cue(moment)))
			var tangent := Basis(Vector3.UP,route_angle(foot.x))
			mist.size=Vector3(25.,14.,18.)
			mist.position=point(Vector2(foot.x,stage.terrain.ground_at(stage.terrain.song_at_cue(moment))))+tangent*Vector3(0.,3.,-12.)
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
		var foot := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(stage.terrain.song_at_cue(moment)))
		var tangent := Basis(Vector3.UP, route_angle(foot.x))
		var shaft := MeshInstance3D.new()
		shaft.mesh = ray_quad
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft.position = point(Vector2(foot.x, stage.terrain.ground_at(stage.terrain.song_at_cue(moment)))) + tangent * Vector3(0.0, 7.2, -9.0)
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
			var final_x := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(stage.terrain.song_at_cue(116000.))).x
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
	sun_direction=sunlight.basis.z
	daylight_sky.set_shader_parameter("sun_direction",sun_direction)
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
	var set_scene := SETS[chapter] as PackedScene
	if stage.endless_range==Vector2.ZERO:
		if chapter==4: set_scene=load(HARBOUR_DAY_R1) as PackedScene
		if chapter==5: set_scene=load(BEACONS_HARBOUR) as PackedScene
	var scenery := set_scene.instantiate() as Node3D
	var riverbanks: Node3D
	if chapter==1:
		riverbanks=(preload("res://assets/world/campaign/bridge_banks.glb") as PackedScene).instantiate()
		scenery.add_child(riverbanks)
		var sills := (preload("res://assets/world/campaign/bridge_thresholds.glb") as PackedScene).instantiate()
		scenery.add_child(sills)
	world.add_child(scenery)
	silk_ink.shader=preload("res://scenes/gameplay/PassageSilk.gdshader")
	silk_ink.set_shader_parameter("night",night)
	var materials: Dictionary[String,ShaderMaterial] = {}
	if chapter==3:
		for lamp: Array in (preload("res://assets/world/campaign/night_lamps.json") as JSON).data:
			night_lamps.append(Vector4(lamp[0],lamp[1],lamp[2],lamp[3]))
	var meshes := scenery.find_children("*","MeshInstance3D",true,false)
	var slice_started := Time.get_ticks_usec()
	for i in meshes.size():
		if loading and Time.get_ticks_usec() - slice_started >= 12000:
			SceneLoader.update_setup_progress(lerpf(.26, .43, float(i) / meshes.size()))
			await get_tree().process_frame
			slice_started = Time.get_ticks_usec()
		var part := meshes[i] as MeshInstance3D
		var kind := str(part.name).get_slice("__",1)
		var group_name := str(part.name).get_slice("__",0)
		var campaign_quay := chapter>=4 and stage.endless_range==Vector2.ZERO
		if campaign_quay and (group_name.begins_with("BeaconRoof_") or (kind=="Fire" and not group_name.begins_with("NightFire_shore_"))):
			# The warning comes from the outer bank. Keep each hut and its fire together beyond the gate.
			var crossing := int(group_name.get_slice("_",1))
			var route_ms: float = [24000.,52000.,114000.][crossing]
			var angle := route_angle(stage.terrain.sample_distance(stage.terrain.song_at_cue(route_ms)))
			part.position += Basis(Vector3.UP,angle)*Vector3(-23.,0.,-34.)
		if kind=="Fire":
			part.visible=chapter==5 and not (campaign_quay and group_name.begins_with("NightFire_shore_"))
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if not materials.has(kind):
				var embers := ShaderMaterial.new()
				embers.shader=preload("res://scenes/gameplay/HarbourEmbers.gdshader")
				embers.set_shader_parameter("embers",preload("res://assets/art/campaign/harbour_embers.png"))
				materials[kind]=embers
			part.material_override=materials[kind]
			continue
		var material_key := kind
		if chapter==1 and kind=="Floor" and group_name.begins_with("Bridge0_"):
			material_key = "BridgeTimber"
		elif (chapter==1 and group_name.begins_with("Bridge1_")) or (chapter>=4 and group_name.begins_with("Quay_")):
			if kind=="Floor": material_key = "BridgePaving"
			if kind=="Stone": material_key = "BridgeStone"
		elif chapter==1 and kind=="Stone" and group_name.begins_with("StoneArch_"):
			material_key = "BridgeStone"
		if material_key in ["BridgePaving","BridgeMasonry","BridgeStone","BridgeTimber"] and not materials.has(material_key):
			var deck := ShaderMaterial.new()
			deck.shader = preload("res://scenes/gameplay/BridgeDeck.gdshader")
			deck.set_shader_parameter("paving",material_key=="BridgePaving")
			deck.set_shader_parameter("masonry",material_key=="BridgeMasonry")
			deck.set_shader_parameter("timber",material_key=="BridgeTimber")
			deck.set_shader_parameter("moonlit",night)
			deck.set_shader_parameter("limestone",preload("res://assets/art/campaign/limestone_detail.png"))
			materials[material_key] = deck
			world_materials.append(deck)
		if not materials.has(material_key):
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
			if SURFACE_RELIEF.has(kind):
				var relief: Array = SURFACE_RELIEF[kind]
				ink.set_shader_parameter("surface_relief",relief[0])
				ink.set_shader_parameter("relief_strength",relief[1])
			if chapter==3:
				ink.set_shader_parameter("mural",preload("res://assets/art/campaign/hall_pine_screen.png"))
			ink.set_shader_parameter("distant",kind=="Distant")
			ink.set_shader_parameter("kind",1. if kind=="Water" else 2. if kind=="Lantern" else 3. if kind in ["Cliff","Distant","Earth"] else 4. if kind in ["Wood","DarkWood"] else 5. if kind=="Roof" else 6. if kind=="Wall" else 7. if kind=="Stone" else 8. if kind=="Floor" else 9. if kind=="Mural" else 10. if kind=="Riverbank" else 0.)
			if chapter==2 and kind in ["Sack","Outcrop"]:
				ink.shader=preload("res://scenes/gameplay/StockadeProps.gdshader")
				ink.set_shader_parameter("sackcloth",kind=="Sack")
				ink.set_shader_parameter("strata",preload("res://assets/art/creek_cliff_ink.png"))
				ink.set_shader_parameter("mottle",preload("res://assets/art/campaign/ink_strata.png"))
			elif kind=="ShoreRock":
				ink.shader=preload("res://scenes/gameplay/BridgeShoreRock.gdshader")
				ink.set_shader_parameter("cliff_paint",preload("res://assets/art/creek_cliff_ink.png"))
				ink.set_shader_parameter("wash",preload("res://assets/art/campaign/ink_strata.png"))
				ink.set_shader_parameter("limestone",preload("res://assets/art/campaign/limestone_detail.png"))
			elif kind=="Foliage":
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
		part.material_override=materials[material_key]
		if kind=="Rope" and (str(part.name).begins_with("RiverBoat_") or str(part.name).begins_with("BoatBuilders_")):
			_attach_silk(part,preload("res://assets/world/campaign/river_sail.glb"),true)
		elif kind=="DarkWood" and str(part.name).begins_with("Watchpost_"):
			_attach_silk(part,preload("res://assets/world/campaign/watch_pennant.glb"),false)
		elif kind=="Lantern" and str(part.name).begins_with("GalleryBay_"):
			_attach_silk(part,preload("res://assets/world/campaign/lantern_fringe.glb"),false)
		# Far-bank paths use the floor pigment but are outside the playable route.
		var route_support := kind=="Floor" and (riverbanks==null or not riverbanks.is_ancestor_of(part))
		if route_support or (str(part.name).begins_with("LandingHouse_") and kind=="Roof"):
			part.create_trimesh_collision()
			var support := part.get_child(0) as StaticBody3D
			support.collision_layer=GROUND
			support.collision_mask=0
			if chapter == 1 and stage.endless_range == Vector2.ZERO and kind == "Floor" and group_name.begins_with("Bridge1_"):
				support.collision_layer |= STONE_BRIDGE_FLOOR
			if chapter == 1 and stage.endless_range == Vector2.ZERO and kind == "Floor" and group_name.begins_with("Bridge0_"):
				var bounds := part.global_transform * part.get_aabb()
				_bridge_bounds = bounds if _bridge_faces.is_empty() else _bridge_bounds.merge(bounds)
				# Use the same triangles as the ground collision, without querying the physics server from editor input/draw.
				_bridge_faces.append_array(part.global_transform * part.mesh.get_faces())
		if kind=="Water" and (chapter==1 or chapter>=4):
			part.material_override=water_ink
			part.layers=2
			_water_surface = WATER_SURFACE.new(part, Rect2(-28.,-168.,575.,216.), 1.8)
	if _water_surface:
		GameManager.water_quality_changed.connect(_update_water_quality)
		_update_water_quality()
	world.add_child(hero)
	hero.build("traveler",sun_direction,night)
	hero.rotation.y=-PI*.5
	if chapter==1:
		for i in 3:
			var porter := BridgePorter.new(BridgePorter.Duty.CARRIER,sun_direction)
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
			var duty := BridgePorter.Duty.CHILD if chapter==5 and i==1 else BridgePorter.Duty.BOATMAN
			var villager := BridgePorter.new(duty,sun_direction)
			world.add_child(villager)
			porters.append(villager)
		if stage.endless_range != Vector2.ZERO:
			berth = EndlessBoatLayer.new()
			world.add_child(berth)
			berth.configure(self, scenery)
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
	_overview_scenery = scenery
	if not _bridge_faces.is_empty():
		_bridge_range = Vector2(depth_shots[0].y, depth_shots[0].z)
		_load_bridge_steps()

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
	rider_cue=null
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
	if not data.has("route_offset") and not _bridge_note_position(data).is_finite() and data["enemy_type"] == "archer_volley" and next and not next.note_data.has("route_offset") and not _bridge_note_position(next.note_data).is_finite() and not next.fighter.horse and next.note_data["enemy_type"] == "archer_body" and float(next.note_data["time_ms"]) - float(data["time_ms"]) < 2100.:
		return next
	return note

func _end_ms(data: Dictionary) -> float:
	match data["type"]:
		"slash": return float(data["sub_hits"][-1]["time_ms"])
		"frenzy": return float(data["frenzy_end_ms"])
		"parry": return float(data["volley"][-1]["time_ms"])
	return float(data["time_ms"]) + maxf(float(data["duration_ms"]), 0.)

func _next_rider_cue(ms: float) -> NoteObject:
	var show_until := ms + 900. * GameManager.get_approach_multiplier()
	var late := GameManager.get_good_window_ms()
	for mark: NoteObject in mounted.marks:
		var data := mark.note_data
		if float(data.time_ms) > show_until: break
		if data.state in ["pending", "active"] and ms <= _end_ms(data) + late:
			return mark
	return null

func _follow_chase_route(actor: CampaignActor, data: Dictionary, ms: float, contact: float, ending: float, lead: float) -> void:
	var approach := clampf(inverse_lerp(contact - lead, contact, ms), 0., 1.)
	var p := berth._foothold + Vector3(stage.chase_offset * EndlessBoatLayer.ROUTE_METRE, 0., 0.)
	var hero_point := berth.to_local(hero.position)
	var stop := Vector3(.88, hero_point.y - p.y, hero_point.z - p.z)
	var source: String = data["chase_source"]
	var launch := Vector3(5.2, 0., .26)
	if source == "rear":
		stop.x = -.91
		launch = Vector3(-5.5, .13, .48)
	elif source == "bridge":
		launch = Vector3(7.15, 0., 1.35)
	elif source == "boat":
		var rival := berth.hulls[1]
		launch = rival.position + rival.basis * Vector3(.8, .41, .55) - p
		if not rival.visible: launch = Vector3(5.1, .14, -5.6)
	if data["type"] == "parry":
		stop.x = 3.4
		stop.z = -1.15
	var step := launch.lerp(stop, approach)
	if source == "boat" and berth.hulls[1].visible:
		var across := berth.hulls[0].position + berth.hulls[0].basis * Vector3(.68,.414,-.55) - p
		step = launch.lerp(across, smoothstep(.18,.75,approach)).lerp(stop, smoothstep(.75,1.,approach))
	var age := maxf(0., ms - ending)
	if data["state"] in ["completed", "missed"]:
		step.x += (1. if source != "rear" else -1.) * (age * .001) * 3.
		step.z += .32 * smoothstep(0.,650.,age)
	actor.position = berth.to_global(p + step)
	var toward := stop - launch
	var arrival := Vector3(-signf(stop.x),0.,0.)
	var heading := toward.normalized().lerp(arrival, smoothstep(.78,1.,approach))
	actor.rotation.y = berth.rotation.y + atan2(-heading.x, -heading.z)


func prepare_cast(notes: Dictionary) -> void:
	# Reserve only as many bodies of each kind as can share a shot. The archer
	# shooting a volley and the archer struck afterwards occupy the same slot.
	var free_after := PackedFloat64Array()
	free_after.resize(cast.size())
	free_after.fill(-INF)
	for note: NoteObject in notes.values():
		if note.fighter.horse or note.note_data["enemy_type"] in ["farewell", "chase_mark"]: continue
		var anchor := _cast_anchor(note)
		var id := int(anchor.note_data["id"])
		if opponents.has(id): continue
		var start := float(note.note_data["time_ms"]) - float(note.note_data["chase_lead_ms"])
		var guard: bool = chapter==2 and note.fighter.form=="captain" and anchor.note_data["enemy_type"]!="elite"
		var slot := 0
		while slot < cast.size() and (cast[slot].form != note.fighter.form or cast[slot].stockade_guard != guard or free_after[slot] > start):
			slot += 1
		if slot == cast.size():
			var actor := CampaignActor.new()
			actor.hide()
			world.add_child(actor)
			actor.build("stockade_guard" if guard else note.fighter.form,sun_direction)
			cast.append(actor)
			free_after.append(0.)
		var end := maxf(_end_ms(note.note_data), _end_ms(anchor.note_data))
		if note.note_data["type"] == "slash" and not note.note_data["keep_silver"]:
			end = maxf(end, float(note.note_data["frenzy_end_ms"]))
		free_after[slot] = end + (1000. if chapter == 3 else 650.)
		opponents[id] = cast[slot]

func stop() -> void:
	if berth: berth.hide_paper()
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
	DEPTH_RENDER.warm_first_strike(lens, hero, hero.rig["Dao"], hero.rig["SheathedGrip"],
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
	var cue_ms := stage.terrain.cue_at_song(ms)
	var ending := chapter>=4 and not berth and cue_ms>=117830.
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
	if berth:
		var nearest_shot := depth_shots[0]
		for shot: Vector4 in depth_shots:
			if ms >= shot.x - 1800.: nearest_shot = shot
		berth.lane_x = stage._time_ms_to_horizontal(lerpf(nearest_shot.y, nearest_shot.z, .52))
		berth.pose(ms, self)
		var shore := berth._foothold + Vector3(stage.chase_offset * EndlessBoatLayer.ROUTE_METRE, 0., 0.)
		shore.z += stage.chase_bank * .78
		var ferry := berth.hulls[0]
		var deck := ferry.position + ferry.basis * Vector3(clampf(shore.x - ferry.position.x, -1.65, 1.55), .414, .63)
		var steps := shore.lerp(deck, stage.chase_deck)
		steps.y -= stage.chase_lift * EndlessBoatLayer.ROUTE_METRE
		hero.position = berth.to_global(steps)
		hero.rotation.y = berth.rotation.y - PI * .5 + PI * stage.chase_turn
	else:
		hero.position=point(foot)
		hero.rotation.y=route_angle(foot.x)-PI*.5
	hero.traveler.support_grip=Vector2.ZERO
	if cast_visible: hero.hero_body(ms,stage.player)
	hero.set_page_opacity(cast_mix)
	if not berth and hero.visible and stage.player.jump_phase<0.:
		_settle_feet(hero)
	# Choreography moves the actor, never the authored gameplay lens.
	var camera_hero := hero.position
	if not _bridge_steps.is_empty():
		var planned := _bridge_runner_position(ms, foot)
		if planned.is_finite():
			hero.position = planned
			if hero.visible and stage.player.jump_phase < 0.:
				hero.settle_on_roof(world.find_world_3d().direct_space_state)
	for mist_ink: ShaderMaterial in mist_inks: mist_ink.set_shader_parameter("clock",ms*.001)
	daylight_sky.set_shader_parameter("clock",ms*.001)
	silk_ink.set_shader_parameter("clock",ms*.001)
	amount=1.
	var yaw: float=[0.,-.78,.32,-.52,.41,-.36][chapter]*amount
	var pitch: float=[0.,.12,.26,.17,.20,.17][chapter]*amount
	var center := point(rect.get_center())
	var pivot := camera_hero+Vector3(1.9,1.1,0.)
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
	if chapter==1: pose_bridge_carriers(cue_ms)
	if chapter in [1,2]:
		var shot := bridge_camera(cue_ms) if chapter==1 else stockade_camera(cue_ms)
		shot=shot.lerp(Vector3(-.55+.28*release,-.105,2.55),close)
		bridge_zoom=shot.z
		amount=absf(sin(shot.x))
		var framing := Vector3((rect.get_center().x-foot.x)*METRE,(foot.y-rect.get_center().y)*METRE,0.)
		framing=framing.lerp(Vector3(rect.size.x*METRE*.12,rect.size.y*METRE*.255,0.),close)
		var view := Basis(Vector3.UP,shot.x)*Basis(Vector3.RIGHT,shot.y)
		var tangent := Basis(Vector3.UP,route_angle(foot.x))
		lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		lens.near=.05
		var camera_foot := point(foot) if chapter==2 else camera_hero
		lens.global_transform=Transform3D(tangent*view,camera_foot+tangent*view*(framing/bridge_zoom+Vector3.BACK*10.))
		if chapter==1 and cue_ms>117500.:
			# Rise over the awnings but keep the far bank in the upper third.
			lens.rotate_object_local(Vector3.RIGHT,.115*CreekCrossing.smootherstep(117500.,119500.,cue_ms))
	if chapter==3:
		# The chart keeps its musical distance; the whole scene follows its real bend.
		# Camera offsets are expressed in the route's local frame, preserving screen controls.
		amount=0.
		for orbit_span: Vector2 in [Vector2(24000,42000),Vector2(62000,82000),Vector2(94000,114000)]:
			amount=maxf(amount,CreekCrossing.smootherstep(orbit_span.x,orbit_span.x+2200.,cue_ms)*(1.-CreekCrossing.smootherstep(orbit_span.y-2200.,orbit_span.y,cue_ms)))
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
	if berth:
		var local := berth.to_local(hero.position)
		var quiet := ms < 2500. or ms >= 112000.
		hero.rig["Dao"].visible = not quiet
		hero.rig["SheathedGrip"].visible = quiet
		var toward_boat := clampf((berth.hulls[0].position.x - local.x) * .34 + 1.25, 1., 2.4)
		var focus := berth.to_global(Vector3(local.x + toward_boat, 1.54, 0.9))
		var approach := smoothstep(43500., 47500., ms) * (1. - smoothstep(51000., 54000., ms))
		var late := smoothstep(96750., 103000., ms)
		lens.position = berth.to_global(Vector3(local.x - 1.95 + 4.0 * late,
			3.75 + 1.20 * approach + .9 * late, 10.8 + 2.75 * approach + 1.1 * late))
		lens.look_at(focus,Vector3.UP)
		lens.fov = 39. + 4. * approach
		lens.near = .1
	elif chapter>=4:
		# The two visits share a crossing. Reframe the return only after the final input.
		var coda := CreekCrossing.smootherstep(117830.,118720.,cue_ms)
		var board := chapter==4 and ending
		amount=lerpf(1.,.82 if chapter==4 else .63,coda)
		update_ferry(cue_ms)
		if ending: finish_harbour(cue_ms,board)
		var tangent := Basis(Vector3.UP,route_angle(foot.x))
		var arrival_view := CreekCrossing.smootherstep(118420.,119740.,cue_ms) if board else 0.
		var oblique := lerpf(-.87,-.36,coda) if chapter==4 else lerpf(-.98,-.47,coda)
		var pursuit := smoothstep(CampaignRider.ENCOUNTER_MS-2200.,CampaignRider.ENCOUNTER_MS,cue_ms)*(1.-coda)
		oblique=lerpf(oblique,-.52+.045*sin(ms*.00054),pursuit)
		var framing := Vector3((rect.get_center().x-foot.x)*METRE,(foot.y-rect.get_center().y)*METRE,0.)
		var zoom := lerpf(1.,1.58,amount)
		var depth := lerpf(distance_3d,11.,amount)
		var view := tangent*Basis(Vector3.UP,(oblique-.82*arrival_view)*amount)*Basis(Vector3.RIGHT,-.13*amount-.28*arrival_view)
		lens.near=.10
		var focus := hero.position
		if board:
			var show_drop := smoothstep(118325.,FERRY_TAKEOFF_MS,cue_ms)*(1.-smoothstep(119040.,119670.,cue_ms))
			focus=focus.lerp(upper_step.global_position.lerp(lower_step.global_position,.48),show_drop)
		elif chapter==5 and ending and porters.size()>1 and stage.endless_range==Vector2.ZERO:
			# Last strike remains in the same camera; only then show the child.
			var handover := CreekCrossing.smootherstep(118120.,119420.,cue_ms)
			focus=focus.lerp(hero.position.lerp(porters[1].position,.46),handover)
			framing.x*=1.-.62*handover
		lens.global_transform=Transform3D(view,focus+view*(framing/zoom+Vector3.BACK*depth))
		lens.fov=rad_to_deg(2.*atan(rect.size.y*.5*METRE/(zoom*depth)))
	if orbit_mix<1.:
		var side_basis := Basis(Vector3.UP,route_angle(foot.x))
		var offset := Vector2((rect.get_center().x-foot.x)*METRE,(foot.y-rect.get_center().y)*METRE)
		var pivot_foot := camera_hero if chapter == 1 else hero.position
		var target_local := lens.to_local(pivot_foot)
		var target_half := tan(deg_to_rad(lens.fov)*.5)
		var flat_half := rect.size.y*.5*METRE/distance_3d
		var depth := lerpf(distance_3d,-target_local.z,orbit_mix)
		var half := lerpf(flat_half,target_half,orbit_mix)
		var plane := (-offset/(distance_3d*flat_half)).lerp(Vector2(target_local.x,target_local.y)/(-target_local.z*target_half),orbit_mix)
		var blended := side_basis.slerp(lens.basis,orbit_mix)
		lens.global_transform=Transform3D(blended,pivot_foot-blended*Vector3(plane.x*depth*half,plane.y*depth*half,-depth))
		lens.fov=rad_to_deg(2.*atan(half))
	var hit_age := ms-stage._strike_ms
	var finishing_kick := smoothstep(9.,14.,stage._strike_axis.length())
	var lens_kick := (1.-smoothstep(18.,132.,hit_age))*finishing_kick*cast_mix
	if hit_age>=0. and lens_kick>.001:
		lens.fov=rad_to_deg(2.*atan(tan(deg_to_rad(lens.fov)*.5)*(1.-.046*lens_kick)))
	amount*=orbit_mix
	stage.player.position = Vector2.ZERO
	if stage.player.visible:
		if berth:
			var shore := Vector2(stage.chase_offset, stage.chase_lift + stage.chase_bank*32.)
			stage.player.position = shore.lerp(project_point(hero.position)-foot, orbit_mix)
		elif turning:
			# The lens has already blended the two views. Both figures stand on that projection.
			stage.player.position = project_point(hero.position)-foot
	stage.player.scale=Vector2.ONE*lerpf(1.,project_point(hero.position).distance_to(project_point(hero.position+Vector3.UP))*METRE,orbit_mix)
	if berth and stage.chase_turn > .55: stage.player.scale.x *= -1.
	if mounted:
		mounted.pose(ms)
		if not GameManager.endless and mounted.visible and stage._rhythm_lane == null:
			rider_cue = _next_rider_cue(ms)
		else:
			rider_cue = null
	if not OS.has_feature("mobile"):
		mirror.fov=lens.fov
		var sight := -lens.basis.z
		mirror.position=Vector3(lens.position.x,(-21. if chapter>=4 else -21.2)-lens.position.y,lens.position.z)
		mirror.look_at(mirror.position+Vector3(sight.x,-sight.y,sight.z))
	water_ink.set_shader_parameter("clock", ms*.001)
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

func frame_bridge_porters() -> Callable:
	var previous := lens.global_transform
	var prior_fov := lens.fov
	var along := porters[2].global_position.direction_to(porters[0].global_position)
	var focus := (porters[2].global_position+porters[0].global_position)*.5 + Vector3.UP*.95
	lens.global_position = focus - along.cross(Vector3.UP).normalized()*8.8 + along*.8 + Vector3.UP*1.65
	lens.look_at(focus)
	lens.fov = 36.
	return func() -> void:
		lens.global_transform = previous
		lens.fov = prior_fov

func pose_bridge_carriers(ms: float) -> void:
	var bridge_ms := stage.terrain.song_at_cue(118500.)
	var center_x := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(bridge_ms)).x*METRE
	var opening := maxf(0.,(ms-bridge_open_ms)*.001)
	for i in porters.size():
		var arrive := clampf((ms-112900.-i*395.)/3300.,0.,1.)
		var leave := maxf(0.,opening-i*.19)
		var speed := 1.-exp(-leave/.35)
		var walked := 2.20*smoothstep(0.,1.,arrive)+1.24*(leave-.35*speed)
		var x := center_x-3.4-2.2+walked-i*2.2
		var arch := clampf((x-center_x+9.)/18.4,0.,1.)
		var h := -stage.terrain.ground_at(bridge_ms)*METRE+.29+.7*sin(PI*arch)
		porters[i].position=point(Vector2(x/METRE,-h/METRE))+Basis(Vector3.UP,route_angle(x/METRE))*Vector3(0,0,-12.)
		porters[i].rotation.y=route_angle(x/METRE)-PI*.5
		porters[i].pose(walked,maxf(4.*arrive*(1.-arrive),speed),i*.61,ms*.001)
		if printing.visible: porters[i].follow_pose(ms)

func update_ferry(ms: float) -> void:
	if chapter == 5 and stage.endless_range == Vector2.ZERO:
		var last_strike: Dictionary = stage._chart_data["notes"][-1]
		var fight_end := float(last_strike["time_ms"]) + float(last_strike.get("duration_ms", 0.)) + GameManager.get_good_window_ms()
		porters[1].visible = ms >= 117900. and stage.terrain.song_at_cue(ms) >= fight_end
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
		receiver.brace_for_guest(reach,smoothstep(119680.,119890.,ms))
	elif chapter==5 and dock==2:
		var child := porters[1]
		var distance := stage.terrain.sample_distance(stage.terrain.song_at_cue(ms))-475.
		var speed := (stage.terrain.sample_distance(stage.terrain.song_at_cue(ms+50.))-stage.terrain.sample_distance(stage.terrain.song_at_cue(ms-50.)))/100.
		var destination := stage.terrain.sample_distance(stage.terrain.song_at_cue(118430.))-75.
		if ms>=117900.:
			var child_start := stage.terrain.sample_distance(stage.terrain.song_at_cue(117900.))-475.
			var entry_speed := (stage.terrain.sample_distance(stage.terrain.song_at_cue(117950.))-stage.terrain.sample_distance(stage.terrain.song_at_cue(117850.)))/100.
			var u := clampf((ms-117900.)/2050.,0.,1.)
			distance=lerpf(child_start,destination,smoothstep(0.,1.,u))+entry_speed*2050.*u*(1.-u)*(1.-u)
			speed=(1.-u)*(6.*(destination-child_start)*u/2050.+entry_speed*(1.-3.*u))
		child.run_to_hand(distance*METRE,destination*METRE,speed*1000.*METRE,ms*.001,child_track)
		var waiting_for_hand := CreekCrossing.smootherstep(119580.,119840.,ms)
		child.rig["Torso"].rotation.x-=.22*waiting_for_hand
		child.rig["Head"].rotation.x+=.44*waiting_for_hand
		child.rig["ShoulderR"].rotation.x+=.79*waiting_for_hand
		child.rig["ElbowR"].rotation.x+=.77*waiting_for_hand
		child.offer_hand("R",waiting_for_hand*(1.-.83*smoothstep(119680.,119890.,ms)))
	if printing.visible:
		for villager in porters: villager.follow_pose(ms)

func child_track(distance: float,side: float) -> Transform3D:
	var foot := stage.terrain.curve.sample_baked(maxf(distance/METRE,0.))
	var heading := route_angle(foot.x)
	var frame := Basis(Vector3.UP,heading-PI*.5)
	var ground := point(foot)+frame.x*(side-.16)
	if side!=0.:
		var ray := PhysicsRayQueryParameters3D.create(ground+Vector3.UP*.4,ground-Vector3.UP*.4,GROUND)
		var floor := world.find_world_3d().direct_space_state.intersect_ray(ray)
		if not floor.is_empty():
			ground.y=floor["position"].y
			var normal: Vector3=floor["normal"]
			frame=Basis.looking_at(-frame.z.slide(normal).normalized(),normal)
	return Transform3D(frame,ground)

func finish_harbour(ms: float,board: bool) -> void:
	# Decelerate into the step, preserving the speed at the start of the last phrase.
	var u := clampf((ms-117830.)/1200.,0.,1.)
	var clock := 117830.+1200.*(u-.5*u*u)
	var at := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(stage.terrain.song_at_cue(clock)))
	hero.position=point(at)
	hero.rig["Dao"].visible=false
	hero.rig["SheathedGrip"].visible=true
	if board:
		board_ferry(ms)
		return
	var partner := porters[1]
	var hand := partner.offered_palm("R")
	var toward_child := partner.position-hero.position
	hero.rotation.y=lerp_angle(hero.rotation.y,atan2(-toward_child.x,-toward_child.z),smoothstep(118150.,119330.,ms)*.91)
	var settle := smoothstep(117950.,119020.,ms)
	var reach_child := smoothstep(118750.,119780.,ms)
	hero.rig["Pelvis"].position.y=lerpf(hero.rig["Pelvis"].position.y,.815-.145*reach_child,settle)
	hero.rig["Pelvis"].position.z=lerpf(hero.rig["Pelvis"].position.z,-.046*reach_child,settle)
	hero.rig["Torso"].rotation=hero.rig["Torso"].rotation.lerp(Vector3(-.19-.13*reach_child,.18,0.),settle)
	hero.rig["Head"].rotation=hero.rig["Head"].rotation.lerp(Vector3(-.14,.14,0.),settle)
	for i in 2:
		var suffix := "L" if i==0 else "R"
		var ankle := hero.to_local(hero.rig["Ankle"+suffix].global_position)
		var plant := smoothstep(118260.+i*180.,119200.+i*180.,ms)
		var pitch := (hero.global_basis.inverse()*hero.rig["Ankle"+suffix].global_basis).get_euler().x*(1.-plant)
		var heel := hero.pose_sole(suffix,pitch,hero.rig["Toe"+suffix].rotation.x*(1.-plant))
		var planted := Vector3(-.12 if i==0 else .12,heel,.17 if i==0 else -.18)
		CreekCrossing.place_boot(hero.rig,suffix,ankle.lerp(planted,plant),pitch)
		var wrist := hero.rig["Wrist"+suffix]
		var rest := hero.to_global(Vector3(-.24 if i==0 else .24,.84,.045))
		var palm := hero.traveler.palm_offsets[suffix]
		wrist.quaternion=wrist.quaternion.slerp(Quaternion(Vector3.RIGHT,-.10),settle)
		FigureSkin.meet_contact(hero.rig["Shoulder"+suffix],hero.rig["Elbow"+suffix],
			wrist.to_global(palm),hand if i==0 else rest,
			hero.global_basis*Vector3(-.55 if i==0 else .55,-.62,.28),settle)
		if i==0: clasp_hand(partner,"R","L",hand,smoothstep(119480.,119810.,ms))

func board_ferry(ms: float) -> void:
	var rim := upper_step.global_position
	var pier := lower_step.global_position
	var deck := ferry_deck.global_position
	var outward := (pier-rim).slide(Vector3.UP).normalized()
	var across := outward.cross(Vector3.UP)
	var to_deck := (deck-pier).slide(Vector3.UP).normalized()
	var to_host := (boat_hand.global_position-deck).normalized()
	var deck_side := to_host.cross(Vector3.UP)
	var pier_yaw := atan2(-outward.x,-outward.z)
	var deck_yaw := atan2(-to_host.x,-to_host.z)
	var launch := rim+outward*.13
	var touchdown := pier-outward*.055
	var runout := smoothstep(117830.,118540.,ms)
	var push := clampf(inverse_lerp(118405.,FERRY_TAKEOFF_MS,ms),0.,1.)
	var flight := clampf(inverse_lerp(FERRY_TAKEOFF_MS,FERRY_PIER_CONTACT_MS,ms),0.,1.)
	var tuck := sin(PI*flight)
	var step := smoothstep(119490.,119815.,ms)
	hero.rotation.y=lerp_angle(hero.rotation.y,pier_yaw,runout)
	if ms<FERRY_TAKEOFF_MS:
		hero.position=hero.position.lerp(rim-outward*.085,runout)+outward*.215*push*push*(2.-push)
	elif ms<FERRY_PIER_CONTACT_MS:
		hero.position=launch.lerp(touchdown,flight)
		hero.position.y=lerpf(launch.y,touchdown.y,flight*flight)+.18*flight*(1.-flight)
	else:
		var carry := clampf(inverse_lerp(FERRY_PIER_CONTACT_MS,119525.,ms),0.,1.)
		hero.position=(touchdown+to_deck*.11*carry*(2.-carry)).lerp(deck,step)
		hero.position.y=lerpf(pier.y,deck.y,smoothstep(119530.,FERRY_DECK_CONTACT_MS,ms))
		hero.rotation.y=lerp_angle(pier_yaw,deck_yaw,smoothstep(119525.,119835.,ms))

	var pose := smoothstep(118360.,118530.,ms)
	if pose==0.: return
	var load := smoothstep(118420.,118535.,ms)*(1.-smoothstep(118542.,FERRY_TAKEOFF_MS,ms))
	var impact := clampf(inverse_lerp(FERRY_PIER_CONTACT_MS,119434.,ms),0.,1.)
	var absorb := (1.-pow(1.-impact,2.6))*(1.-smoothstep(119434.,119620.,ms))
	var catch_deck := smoothstep(FERRY_DECK_CONTACT_MS,119808.,ms)*(1.-smoothstep(119808.,119960.,ms))
	var reach := smoothstep(119560.,119830.,ms)
	var hip := Vector3(-.035*absorb,.806-.145*load-.091*tuck-.215*absorb-.071*catch_deck-.06*reach,-.049*absorb)
	hero.rig["Pelvis"].position=hero.rig["Pelvis"].position.lerp(hip,pose)
	var lean := -.19-.22*load+.21*tuck-.31*absorb-.10*reach
	hero.rig["Torso"].rotation=hero.rig["Torso"].rotation.lerp(Vector3(lean,.22*reach-.16*tuck,-.10*absorb),pose)
	var head := Basis(Vector3.UP, .04*reach)*Basis(Vector3.RIGHT,-.30+.26*reach)
	hero.rig["Head"].global_basis=hero.rig["Head"].global_basis.slerp(hero.global_basis*head,pose)

	# Each boot keeps its world mark until the weight transfers to the other leg.
	var knee_drive := smoothstep(118476.,FERRY_TAKEOFF_MS,ms)
	var launch_left := launch+outward*.14-across*.13+Vector3.UP*.16
	var launch_right := rim-outward*.06+across*.13
	var pier_left := pier+outward*.13-across*.13
	var pier_right := pier-outward*.16+across*.13
	var deck_left := deck-to_host*.10-deck_side*.125
	var deck_right := deck+to_host*.23+deck_side*.142
	var left_sole := (rim-outward*.34-across*.13).lerp(launch_left,knee_drive)
	var right_sole := launch_right
	var left_pitch := .13*knee_drive
	var right_pitch := -.37*smoothstep(118555.,FERRY_TAKEOFF_MS,ms)
	var left_yaw := pier_yaw
	var right_yaw := pier_yaw
	if ms>=FERRY_TAKEOFF_MS and ms<FERRY_PIER_CONTACT_MS:
		var fall := hero.position.y-lerpf(launch.y,touchdown.y,flight)
		left_sole=launch_left.lerp(pier_left,flight)+Vector3.UP*(fall+.22*tuck)
		right_sole=launch_right.lerp(pier_right,flight)+Vector3.UP*(fall+.38*tuck+.15*flight)
		left_pitch=lerpf(.13,.18,flight)-.40*tuck
		right_pitch=-.37+.08*flight-.15*tuck
	elif ms>=FERRY_PIER_CONTACT_MS:
		var right_step := clampf(inverse_lerp(119455.,FERRY_DECK_CONTACT_MS,ms),0.,1.)
		var left_step := clampf(inverse_lerp(FERRY_DECK_CONTACT_MS,119935.,ms),0.,1.)
		var plant := smoothstep(0.,1.,impact)
		left_sole=ferry_step(pier_left,deck_left,left_step)
		right_sole=ferry_step(pier_right,deck_right,right_step)+Vector3.UP*.15*(1.-plant)
		left_pitch=.18*(1.-plant)-.21*sin(PI*left_step)
		var heel_strike := smoothstep(.66,1.,right_step)*(1.-smoothstep(FERRY_DECK_CONTACT_MS,119792.,ms))
		right_pitch=-.29*(1.-plant)-.18*sin(PI*right_step)+.12*heel_strike
		left_yaw=lerp_angle(pier_yaw,deck_yaw,smoothstep(0.,1.,left_step))
		right_yaw=lerp_angle(pier_yaw,deck_yaw,smoothstep(0.,1.,right_step))
	for side: float in [-1.,1.]:
		var left := side<0.
		var suffix := "L" if left else "R"
		var ankle := hero.rig["Ankle"+suffix]
		var pitch := lerpf((hero.global_basis.inverse()*ankle.global_basis).get_euler().x,left_pitch if left else right_pitch,pose)
		var toe_flex := hero.rig["Toe"+suffix].rotation.x*(1.-pose)
		if not left:
			toe_flex+=.6*maxf(0.,-right_pitch)*push*(1.-smoothstep(0.,.24,flight))
		var heel := hero.pose_sole(suffix,pitch,toe_flex)
		var planted := hero.to_local(left_sole if left else right_sole)+Vector3.UP*heel
		var target := hero.to_local(ankle.global_position).lerp(planted,pose)
		if ms<FERRY_TAKEOFF_MS:
			target.y=maxf(target.y,rim.y-hero.position.y+heel)
		CreekCrossing.place_boot(hero.rig,suffix,target,pitch)
		ankle.global_basis=Basis(Vector3.UP,lerp_angle(hero.rotation.y,left_yaw if left else right_yaw,pose))*Basis(Vector3.RIGHT,pitch)
		var shoulder := hero.rig["Shoulder"+suffix]
		var elbow := hero.rig["Elbow"+suffix]
		var wrist := hero.rig["Wrist"+suffix]
		var swing := .23-.56*load+.58*tuck+.43*absorb+side*(.33*knee_drive-.40*tuck)
		shoulder.rotation=shoulder.rotation.lerp(Vector3(swing,side*.11,side*(.18+.47*tuck+.29*absorb)),pose)
		elbow.rotation=elbow.rotation.lerp(Vector3(.66+.29*load-.32*tuck+.24*absorb,0.,0.),pose)
		wrist.rotation=wrist.rotation.lerp(Vector3(-.12,0.,0.),pose)
		if not left:
			var hand := porters[1].offered_palm("L")
			FigureSkin.meet_contact(shoulder,elbow,wrist.to_global(hero.traveler.palm_offsets[suffix]),hand,
				hero.global_basis*Vector3(.55,-.62,.28),reach)
			clasp_hand(porters[1],"L","R",hand,reach)

func clasp_hand(partner: BridgePorter, offered: String, side: String, contact: Vector3, weight: float) -> void:
	if weight<=0.: return
	var shoulder := hero.rig["Shoulder"+side]
	var elbow := hero.rig["Elbow"+side]
	var wrist := hero.rig["Wrist"+side]
	# Turn palm to palm while the thumb and fingers curl around opposite sides.
	var partner_basis := partner.rig["Wrist"+offered].global_basis.orthonormalized()
	var facing := partner_basis*Basis(Vector3.RIGHT,PI)
	var oriented := wrist.global_basis.orthonormalized().slerp(facing,weight)
	FigureSkin.turn_palm(elbow,wrist,oriented,.58)
	# A child cups the first two fingers; the adult takes the base of the fingers.
	var touch := hero.traveler.palm_offsets[side]+Vector3(0.,-.064 if side=="L" else -.039,-.014)
	# Position the pads against the receiving skin; both wrists use their own local scale.
	var spacing := Vector3(.0030,-.0207,-.0277)
	if side=="R":
		# Slide along the offered finger pads as the boatman closes his hand.
		var openness := (partner.rig["InkPartTunic"] as MeshInstance3D).get_blend_shape_value(0)
		var opening := clampf(inverse_lerp(.32,.59,openness),0.,1.)
		spacing=Vector3(-.0193,-.0274,-.0166).lerp(Vector3(-.0330,-.0358,-.0287),opening)
	var support := contact+partner.rig["Wrist"+offered].global_basis*spacing
	FigureSkin.meet_contact(shoulder,elbow,wrist.to_global(touch),support,
		hero.global_basis*Vector3(-.55 if side=="L" else .55,-.62,.28),weight)
	if side=="L": hero.traveler.support_grip.x=.54*weight
	else: hero.traveler.support_grip.y=.62*weight

func ferry_step(from: Vector3,to: Vector3,phase: float) -> Vector3:
	var sole := from.lerp(to,smoothstep(0.,1.,phase))
	sole.y=lerpf(from.y,to.y,smoothstep(.54,1.,phase))+.19*sin(PI*phase)
	return sole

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
		Vector4(119500.,.15,-.46,1.36)]
	for i in range(shots.size()-1):
		if ms<=shots[i+1].x:
			var t := CreekCrossing.smootherstep(shots[i].x,shots[i+1].x,ms)
			return Vector3(shots[i].y,shots[i].z,shots[i].w).lerp(Vector3(shots[i+1].y,shots[i+1].z,shots[i+1].w),t)
	return Vector3(shots[-1].y,shots[-1].z,shots[-1].w)

func point(p: Vector2) -> Vector3:
	if berth:
		return berth.to_global(Vector3(berth.guard_x+(p.x-berth.lane_x)*EndlessBoatLayer.ROUTE_METRE,
			EndlessBoatLayer.GUARD.y+(stage.path_follow.position.y-p.y)*METRE, EndlessBoatLayer.GUARD.z))
	var slot := clampf(p.x*METRE/route_step,0.,route_samples.size()-1.001)
	var i := int(slot)
	var a: Array=route_samples[i]
	var b: Array=route_samples[i+1]
	return Vector3(lerpf(a[0],b[0],slot-i)+minf(p.x*METRE,0.),-p.y*METRE,-lerpf(a[1],b[1],slot-i))

func route_angle(x: float) -> float:
	if berth: return berth.rotation.y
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


func rhythm_target(ms: float, paper_target: Vector2) -> Vector2:
	var layout := stage._rhythm_lane.layout
	var tangent := JudgementLayout.direction_at(stage.terrain.position_at_time, ms)
	var map_target := layout.target(stage.path_follow.position, tangent)
	var target := project_point(point(map_target)) if not berth else paper_target
	if not mounted or not mounted.visible or mounted.marks.is_empty(): return target
	# The rider and the foot soldiers can alternate. Move the cue between their
	# contact planes in the gap between actions, including hold and combo tails.
	var notes := stage.judge_engine.notes
	var next := notes.bsearch_custom({"time_ms": ms}, func(a: Dictionary, b: Dictionary) -> bool: return a.time_ms < b.time_ms)
	var before: NoteObject = stage._note_nodes[notes[next-1].id] if next > 0 else null
	var after: NoteObject = stage._note_nodes[notes[next].id] if next < notes.size() else null
	var from_rider := before != null and before.fighter.horse
	var to_rider := after != null and after.fighter.horse
	if not from_rider and not to_rider: return target
	var a := _end_ms(before.note_data) if before else -INF
	var b := float(after.note_data.time_ms) if after else INF
	if not from_rider: a = maxf(a, b - 450.)
	if not to_rider: b = minf(b, a + 450.)
	var blend := smoothstep(a, b, ms) if b > a else float(ms >= b)
	var first := mounted.cue_position(before.note_data, ms) if from_rider else target
	var second := mounted.cue_position(after.note_data, ms) if to_rider else target
	return first.lerp(second, blend)


func reach_chase_passenger(ms: float) -> void:
	for note: Dictionary in berth._guest_notes:
		var t := float(note["time_ms"])
		var optional: bool = note["rescue_role"] == "optional"
		if optional and not stage.judge_engine.chase_returning: continue
		var weight := smoothstep(t - 500., t - 45., ms) * (1. - smoothstep(t + 150., t + 420., ms))
		if weight <= .001: continue
		var guest := berth.children[0] if optional else berth.adults[0]
		if not guest.visible: continue
		var hand := guest.offered_palm("R")
		var shoulder := hero.rig["ShoulderL"]
		var wrist := hero.rig["WristL"]
		var palm := wrist.to_global(hero.traveler.palm_offsets["L"])
		FigureSkin.meet_contact(shoulder, hero.rig["ElbowL"], palm, hand, hero.basis * Vector3(-.55,-.62,.28), weight * .9)
		return

func knife_track(ms: float,note: NoteObject,reaction_ms: float) -> Transform3D:
	var data := note.note_data
	var contact := float(data["time_ms"])
	var bridge_foot := _bridge_note_position(data)
	if bridge_foot.is_finite():
		var foot := stage.terrain.position_at_time(contact)
		var heading := route_angle(foot.x)
		if data["state"] == "completed" and note._grade != "miss":
			var skid := clampf((reaction_ms - note.feedback_ms) / 560., 0., 1.)
			var displaced := _bridge_surface(bridge_foot + forward_at(foot.x) * (1.65 * (1. - pow(1. - skid, 3.))))
			if displaced.is_finite(): bridge_foot = displaced
		return Transform3D(Basis(Vector3.UP, heading + PI * .5), bridge_foot)
	var placed := data.has("route_offset")
	var at := note.route_point if placed else note.route_point+Vector2(float(data["actor_lead_units"]),0)
	if not placed and data["type"] in ["hold","slash","frenzy"]:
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

func _stockade_near_support(origin: Vector3, along: Vector3) -> Vector3:
	var space := world.find_world_3d().direct_space_state
	for step: float in [0., .18, .33, .49, .66, -.16, -.32]:
		var p := origin + along * step
		var query := PhysicsRayQueryParameters3D.create(p + Vector3.UP*.42,p - Vector3.UP*.52,GROUND)
		var support := space.intersect_ray(query)
		if not support.is_empty() and support["normal"].y>.57:
			return support["position"]
	return origin

func _settle_feet(actor: CampaignActor, fit_stance := false) -> void:
	var space := world.find_world_3d().direct_space_state
	if chapter == 1 and stage.endless_range == Vector2.ZERO:
		# Preserve the stride and its lifted foot relative to the actual stone paving.
		var at := actor.global_position
		var deck := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN, STONE_BRIDGE_FLOOR))
		if not deck.is_empty():
			actor.global_position.y = deck["position"].y
	actor.settle_on_roof(space, fit_stance)

func update_note(note: NoteObject,ms: float) -> void:
	note.spatial_world=turning
	if stage.endless_range==Vector2.ZERO:
		note.projected_cue=Vector2.INF
	note.cue_scale=1.
	note.cue_opacity=1.
	# A missed fighter passes behind the runner. Its fading ink cannot paint
	# a second silhouette over the hero's recoil on the paper view.
	note.z_index=-3 if note.note_data["state"]=="missed" else 0
	note.projected_trail.clear()
	note.trail_scales.clear()
	note.trail_opacities.clear()
	note.fighter.painted=false
	note.fighter.pebbles.clear()
	var data := note.note_data
	var id := int(data["id"])
	if data["enemy_type"] == "chase_mark":
		var at := stage.path_follow.position + Vector2(stage.chase_offset + 94., 0.)
		note.position = area.position + project_actor(at)
		note.projected_cue = Vector2(0., -52.)
		note.cue_scale = .85
		return
	if data["enemy_type"] == "farewell":
		var farewell := hero.position + Vector3.UP * 2.22 + berth.basis.x*.52
		note.position = project_point(hero.position)
		note.projected_cue = project_point(farewell)-note.position
		note.cue_scale = cue_size(farewell)
		return
	var bridge_foot := _bridge_note_position(data)
	var bridge_placed := bridge_foot.is_finite()
	var placed := bridge_placed or data.has("route_offset")
	var physical_note := note
	var anchor := _cast_anchor(note)
	var cast_id := int(anchor.note_data["id"])
	if not bridge_placed and data["enemy_type"]=="archer_body" and stage._note_nodes.has(id-1):
		var previous: NoteObject=stage._note_nodes[id-1]
		if previous.note_data["type"]=="parry" and not _bridge_note_position(previous.note_data).is_finite() and float(data["time_ms"])-float(previous.note_data["time_ms"])<2100.:
			if ms<float(previous.note_data["volley"][-1]["time_ms"])+200.: physical_note=previous
	var contact := float(data["time_ms"])
	var ending := _end_ms(data)
	var lead := float(data["chase_lead_ms"])
	var active := ms > contact - lead and ms < ending + (1000. if chapter==3 or berth else 650.)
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
			if actor.bridge_figure: actor.bridge_figure.cloth.reset_motion()
		actor.visible=cast_visible
		actor.set_page_opacity(cast_mix)
		actor.retreat_feet.clear()
		actor.retreat_weight=0.
		var at := anchor.route_point if placed else anchor.route_point+Vector2(float(anchor.note_data["actor_lead_units"]),0)
		if not placed:
			if data["type"] in ["hold","slash","frenzy"] and ms>contact:
				at=stage.terrain.curve.sample_baked(stage.terrain.sample_distance(minf(ms,ending)))+Vector2(120,0)
			elif data["type"]=="parry" and anchor==note:
				at=stage.terrain.curve.sample_baked(stage.terrain.sample_distance(ending+600.))+Vector2(112,0)
			elif note.fighter.launch_from.length_squared()>100.:
				at+=note.fighter.launch_from*(1.-smoothstep(contact-610.,contact-15.,ms))
		if not placed and chapter in [1,2] and data["type"]=="parry":
			var landing_span := stage.terrain._span_at(float(anchor.note_data["time_ms"]))
			if float(landing_span["lift"])>0.:
				var step_forward := 0. if chapter==2 else 80.
				at=stage.terrain.curve.sample_baked(stage.terrain.sample_distance(float(landing_span["b"])))+Vector2(step_forward,0)
		if berth and data["type"] == "parry":
			at.x = berth.lane_x + 420. + 55.*sin(float(id))
		actor.position = bridge_foot if bridge_placed else point(at)
		actor.rotation.y=route_angle(stage.terrain.position_at_time(contact).x if bridge_placed else at.x)+PI*.5
		if berth: _follow_chase_route(actor, data, ms, contact, ending, lead)
		if not placed and chapter in [4,5] and not berth and cast_visible and data["type"]=="note":
			# Run only once we actually see the landed actor. Never alter hero position or flight.
			var ray := PhysicsRayQueryParameters3D.create(actor.position+Vector3.UP*.45,actor.position-Vector3.UP*.45,GROUND)
			var pad := world.find_world_3d().direct_space_state.intersect_ray(ray)
			if not pad.is_empty(): actor.position.y=pad["position"].y
		var air := 0.
		var compression := 0.
		var ascent := 0.
		var landed := false
		var hit_age := ms-note.feedback_ms
		var bridge_exit: bool=chapter in [1,2] and data["type"]!="parry" and data["state"]=="completed" and note._grade!="miss" and float(stage.terrain._span_at(contact)["lift"])==0.
		actor.rotation.z=0.
		FigureOutline.set_parameter(actor.pigment,&"dissolve",0.)
		if chapter==1 and actor.form=="pole":
			actor.transform=knife_track(ms,note,ms)
			if data["type"] in ["hold","slash","frenzy"]:
				actor.retreat_steps(ms,contact-200.,Conductor.get_ms_per_beat(),func(t: float) -> Transform3D: return knife_track(t,note,ms))
		if bridge_exit:
			if actor.form!="pole": actor.transform=knife_track(ms,note,ms)
			FigureOutline.set_parameter(actor.pigment,&"dissolve",smoothstep(180.,460.,hit_age))
		if chapter in [1,2,3] and data["type"]!="parry":
			var span := stage.terrain._span_at(contact)
			var following: bool=data["type"] in ["hold","slash","frenzy"] and ms>=contact
			if chapter==3 and float(span["lift"])==0. and data["state"]=="completed" and note._grade!="miss":
				var retreat := 1.-pow(1.-clampf(hit_age/560.,0.,1.),3.)
				actor.position+=forward_at(at.x)*retreat*1.65
				actor.rotation.z=-.19*sin(PI*retreat)
				FigureOutline.set_parameter(actor.pigment,&"dissolve",smoothstep(180.,460.,hit_age))
			if actor.form in ["knife","captain"] and float(span["lift"])==0.:
				actor.transform=knife_track(ms,note,ms)
				if data["type"] in ["hold","slash","frenzy"]:
					actor.retreat_steps(ms,contact-200.,Conductor.get_ms_per_beat(),func(t: float) -> Transform3D: return knife_track(t,note,ms))
			if not placed and float(span["lift"])>0.:
				var arrival := point(anchor.route_point+Vector2(float(anchor.note_data["actor_lead_units"]),0))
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
						FigureOutline.set_parameter(actor.pigment,&"dissolve",smoothstep(420.,920.,hit_age))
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
		if not placed and chapter==1 and actor.form=="thrower":
			var lane := sin(float(cast_id)*2.27)
			actor.position+=actor.basis.x*(.43*lane)
			actor.rotate_object_local(Vector3.UP,.24*lane)
		if not placed and chapter==2 and air<.001 and data["state"] not in ["completed","missed"]:
			actor.position=_stockade_near_support(actor.position,forward_at(at.x))
		actor.enemy_pose(ms,physical_note,air,compression,ascent)
		if berth and ms < contact - 300.:
			actor.chase_run(ms, 1. - smoothstep(contact - 730., contact - 300., ms))
		if (not placed and (landed or (chapter in [1,2,3] and air<.001))) or (bridge_placed and air < .001):
			_settle_feet(actor,actor.stockade_guard and air<.001)
		if cast_visible and chapter==3: actor.light_from_lantern(night_lamps[0],night_lamps[1])
		if cast_visible and actor.form in ["knife","captain"] and data["type"]=="hold" and data["state"]=="active":
			# A moving bind has one point on both blades, including while retreating uphill.
			var weight := stage.player.push_weight
			var pressure := sin(ms/Conductor.get_ms_per_beat()*TAU)
			var bind := hero.position.lerp(actor.position,.52)+Vector3.UP*(1.34+.045*pressure)
			hero.meet_blade(bind,weight)
			actor.meet_blade(bind,weight)
			if weight>.83 and bind_glint.mesh:
				bind_glint.global_transform=Transform3D(lens.global_basis,bind+lens.global_basis.z*.025)
				bind_glint.scale=Vector3.ONE*(.42+.45*pow(.5+.5*pressure,3.))
				bind_glint.show()
		if actor.form in ["knife","captain"]: actor.finish_dressed_pose(ms)
		if chapter not in [1,2,3] and data["state"] in ["completed","missed"] and data["type"]!="parry":
			actor.position+=forward_at(at.x)*.42*smoothstep(0.,400.,hit_age)
			actor.rotation.z=-.26*sin(PI*clampf(hit_age/650.,0.,1.)) if note._grade!="miss" else 0.
			FigureOutline.set_parameter(actor.pigment,&"dissolve",smoothstep(180.,510.,hit_age))
		if cast_mix<1.:
			note.fighter.paper_role="stockade_guard" if actor.stockade_guard else actor.form
			var on_paper := project_point(actor.position)
			var projected_height := on_paper.distance_to(project_point(actor.position+Vector3.UP))
			var paper_scale := projected_height * METRE
			if berth:
				var foot := stage.path_follow.position
				var relative := berth.to_local(actor.position) - berth._foothold
				var paper := foot + Vector2(relative.x / EndlessBoatLayer.ROUTE_METRE, (relative.z - relative.y) * 65.)
				on_paper = paper.lerp(on_paper, orbit_mix)
				paper_scale = lerpf(.94, paper_scale, orbit_mix)
			elif stage.terrain.chapter_style == 1 and not data.has("route_offset") and stage.terrain.runner_track == null:
				# Recover the movement along the drawn route, including the skid after a hit.
				# The hidden 3D actor can stand on an entirely different building.
				var route_x := at.x + (actor.position - point(at)).dot(forward_at(at.x)) / METRE
				if bridge_exit:
					for house: Dictionary in stage.terrain.village_roofs:
						if at.x >= house.left.x and at.x <= house.right.x:
							# Leave room for the outside toe at the end of a rooftop skid.
							route_x = minf(route_x, maxf(at.x, house.right.x - 86. * ChapterFighter.PAPER_SCALE))
							break
				var floor_y := stage.terrain.paper_floor_at(route_x)
				var paper_y := lerpf(floor_y, minf(floor_y, -actor.position.y / METRE), air)
				on_paper = Vector2(route_x, paper_y).lerp(on_paper, orbit_mix)
				paper_scale = lerpf(1., paper_scale, orbit_mix)
				var stance := ChapterFighter.SHOE_X * ChapterFighter.PAPER_SCALE
				var feet := Vector2(stage.terrain.paper_floor_at(route_x-stance), stage.terrain.paper_floor_at(route_x+stance))
				note.fighter.paper_sole_offsets = (feet - Vector2.ONE * floor_y) * (1. - air) * (1. - orbit_mix) / ChapterFighter.PAPER_SCALE
			note.fighter.paper_root=on_paper-note.position
			note.fighter.air=air
			note.fighter.ascent=ascent
			note.fighter.load_weight=compression
			note.fighter.paper_scale = ChapterFighter.PAPER_SCALE * paper_scale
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
						projectile_origins[key]=actor.bridge_figure.stone_release_position() if actor.form=="thrower" else actor.rig["WristR"].global_position
					var shot_ms := float(shot["time_ms"])
					var landing := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(shot_ms))
					var authored_landing := _bridge_runner_position(shot_ms, landing)
					var aim := (authored_landing if authored_landing.is_finite() else point(landing))+forward_at(landing.x)*.28+Vector3.UP*1.14
					var guard := stage.player.two_hand_guard()*smoothstep(.58,1.,t)*cast_mix
					if guard>.002:
						var edge := hero.traveler.edge_at(.35)
						aim=aim.lerp(hero.rig["SwordGrip"].to_global(edge),guard)
					projectiles[key].position=projectile_origins[key].lerp(aim,t)+Vector3.UP*.35*sin(PI*t)
					projectiles[key].visible=cast_mix>=.5
					if cast_mix<.5:
						if not note.arrow_origins[i].is_finite():
							var frame := roundi(note.fighter.stroke_frame(float(shot["time_ms"])-NoteObject.ARROW_FLIGHT_MS))
							var release := note.position + note.fighter.paper_root if stage.terrain.chapter_style == 1 else project_point(actor.position)
							note.arrow_origins[i]=release+note.fighter.palm_at(frame)*note.fighter.paper_scale
						var ink := note.arrow_origins[i].lerp(landing+Vector2(28,-114),t)-Vector2(0,35.*sin(PI*t))
						note.fighter.pebbles.append(ink.lerp(project_point(projectiles[key].position),smoothstep(0.,.5,cast_mix)))
				elif projectiles.has(key): projectiles[key].hide()
	# The mounted duel has one rider, even when the next two attacks are already in view.
	if note.fighter.horse and not note.custom_lane and not GameManager.endless:
		note.shared_cue_visible = note == rider_cue
		note.visible = note.shared_cue_visible
		if not note.shared_cue_visible: return
		var crown := mounted.rider.rig["Head"].global_position + Vector3.UP * .45
		var above_head := project_point(crown)
		if mounted.paper.visible:
			above_head = mounted.paper.head.global_position + Vector2.UP * 56. * mounted.paper.scale.y
		note.projected_cue = above_head - note.position
		note.cue_scale = cue_size(crown)
		note.cue_opacity = cue_fade(note.cue_scale)
		return
	# Only visible cues need screen projection. Keep the longer encounter window
	# above for actors who are already preparing a strike.
	var cue_in_view := ms >= contact-maxf(1750.,900.*GameManager.get_approach_multiplier()) and ms <= ending+1000.
	var moving_hold: bool = data["type"] == "hold" and not placed and not note.fighter.horse and not note.custom_lane and stage.endless_range == Vector2.ZERO and not note.trail_local_points.is_empty()
	if not turning or not cue_in_view:
		note.spatial_world=false
		if not turning and stage.endless_range==Vector2.ZERO and note.fighter.painted and not note.fighter.horse and data["type"]!="parry":
			var paper_crown := note.fighter.paper_root+Vector2(0.,-166.*note.fighter.paper_scale)
			note.projected_cue=Vector2(paper_crown.x,maxf(paper_crown.y,note.cue_top_limit))
			if moving_hold and cue_in_view:
				_moving_hold_trail(note, ms, contact, ending, opponents[cast_id].position + Vector3.UP * 1.66)
		return
	var original := note.position
	note.position=area.position+project_actor(original)
	if note.fighter.painted: note.fighter.paper_root+=original-note.position
	note.projected_cue=Vector2.INF
	var badge := note.cue_center()
	var stamp := bridge_foot + Vector3.UP * 2. if bridge_placed else point(original+badge)
	var stamp_screen := project_point(stamp) if bridge_placed else area.position+project_actor(original+badge)
	if not note.custom_lane and stage.endless_range==Vector2.ZERO and note.fighter.painted and not note.fighter.horse and data["type"]!="parry":
		var paper_crown := note.fighter.paper_root + Vector2.UP * 166. * note.fighter.paper_scale
		stamp_screen = note.position + Vector2(paper_crown.x, maxf(paper_crown.y, note.cue_top_limit))
		stamp = opponents[cast_id].position + Vector3.UP * 1.48
	if stage.endless_range==Vector2.ZERO and not berth and cast_visible and data["type"]!="parry":
		var head: Node3D
		if note.fighter.horse and mounted and mounted.visible and not mounted.paper.visible:
			head=mounted.rider.rig.get("Head") as Node3D
		elif not note.fighter.horse:
			var foe := opponents.get(cast_id) as CampaignActor
			if is_instance_valid(foe) and foe.visible and foe.note_id==cast_id:
				head=foe.rig.get("Head") as Node3D
		if is_instance_valid(head):
			var crown := head.global_position+Vector3.UP*.34
			if not lens.is_position_behind(crown):
				var projected := project_point(crown)
				if area.grow(-18.).has_point(projected):
					var reveal := smoothstep(.54,.91,cast_mix)
					stamp=stamp.lerp(crown,reveal)
					stamp_screen=stamp_screen.lerp(projected,reveal)
	note.projected_cue=stamp_screen-note.position
	note.cue_scale=cue_size(stamp)
	note.cue_opacity=cue_fade(note.cue_scale)
	var cue_depth := -lens.to_local(stamp).z
	if cue_depth>lens.near: note.z_index=clampi(roundi(32./cue_depth),0,8)
	if moving_hold:
		_moving_hold_trail(note, ms, contact, ending, stamp)
	elif data["type"]=="hold":
		for p: Vector2 in note.trail_local_points:
			note.projected_trail.append(area.position+project_actor(note.route_point+p+badge)-note.position-note.projected_cue)
			var size := cue_size(point(note.route_point+p+badge))
			note.trail_scales.append(size)
			note.trail_opacities.append(cue_fade(size))

func _moving_hold_trail(note: NoteObject, ms: float, contact: float, ending: float, stamp: Vector3) -> void:
	# The fighter carries the head of the bind. Only the route still to travel
	# separates it from the release, in both the paper view and the close-up.
	var from_ms := clampf(ms, contact, ending)
	var start := point(stage.terrain.position_at_time(from_ms))
	var origin := project_point(stamp)
	var count := note.trail_local_points.size() if from_ms < ending else 1
	for i in count:
		var t := lerpf(from_ms, ending, float(i) / maxi(1, count - 1))
		var at := stamp + (point(stage.terrain.position_at_time(t)) - start)
		note.projected_trail.append(project_point(at) - origin)
		var size := cue_size(at)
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
	if stage.terrain.chapter_style == 1 and note.fighter.painted and kind != "parry" and stage.terrain.runner_track == null:
		var torso := note.position + note.fighter.paper_root + Vector2.UP * 100. * note.fighter.paper_scale
		var contact := torso.lerp(project_point(target), cast_mix)
		target = lens.project_position((contact-area.position)/printing.scale, -lens.to_local(target).z)
	if mounted and note.fighter.horse:
		var blade_contact := kind in ["hold","parry"] or (kind=="slash" and not final_hit)
		target=mounted.contact(blade_contact)
	var steel := cast_visible and enemy != null and enemy.form in ["knife","captain"] and kind in ["hold","slash"]
	if steel:
		var enemy_sword := enemy.rig["SwordGrip"]
		var our_sword := hero.rig["SwordGrip"]
		var nearest := Geometry3D.get_closest_points_between_segments(our_sword.to_global(Vector3.FORWARD*.13),our_sword.to_global(Vector3.FORWARD*.94),
			enemy_sword.to_global(Vector3.FORWARD*.13),enemy_sword.to_global(Vector3.FORWARD*(.64 if enemy.form=="knife" else .98)))
		if kind=="hold" and bind_glint.visible: target=bind_glint.position
		elif nearest[0].distance_to(nearest[1])<.25: target=(nearest[0]+nearest[1])*.5
	var accent := .48 if note.is_light_impact() else (.91 if final_hit else .72)
	stage._combat_ink.strike(project_point(source),project_point(target),kind,dir,index,final_hit,accent)
	stage._combat_ink.strokes[-1]["world_origin"]=source
	stage._combat_ink.strokes[-1]["world_contact"]=target
	if final_hit:
		if chapter == 1 and id == int(stage._chart_data["notes"][-1]["id"]):
			bridge_open_ms = stage.terrain.cue_at_song(Conductor.song_time_ms)
		stage._strike_ms=Conductor.song_time_ms
		var weight := 14. if steel or kind in ["slash","frenzy","hold"] else 9.
		stage._strike_axis=Vector2.from_angle(stage.player._dir_to_angle(dir))*weight
	return steel and final_hit
