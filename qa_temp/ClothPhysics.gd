extends Node3D

var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func check_panel_corners(rig: Dictionary, pattern: Dictionary) -> void:
	for patch: Dictionary in pattern["patches"]:
		var anchor: Node3D = rig[patch["anchor"]]
		var corners: Dictionary = {}
		var max_error := 0.
		for part_name: String in patch["parts"]:
			var part: MeshInstance3D = rig[part_name]
			var surface := part.mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = surface[Mesh.ARRAY_TEX_UV2]
			for i in uv.size():
				var corner := uv[i].round()
				if uv[i].distance_squared_to(corner)>.0000001: continue
				var index := int(corner.x)*(int(patch["cols"])-1)+int(corner.y)*int(patch["cols"])*(int(patch["rows"])-1)
				var sample: Array = patch["points"][index]
				var rest := anchor.to_global(Vector3(sample[0],sample[1],sample[2]))
				max_error=maxf(max_error,part.to_global(vertices[i]).distance_to(rest))
				corners[corner]=true
		check(corners.size()==4 and max_error<.002,"%s rendered corners meet cloth grid within 2 mm (%.4f m)"%[patch["name"],max_error])

func check_sleeve_skin(actor: CampaignActor) -> void:
	var skin := actor.leg_skin
	actor.rig["ShoulderR"].rotate_z(.86)
	actor.rig["ElbowL"].rotate_x(-.65)
	skin.follow_pose()
	var error := 0.
	for i in skin.skeleton.get_bone_count():
		var bone_world := skin.skeleton.global_transform*skin.skeleton.get_bone_global_pose(i)
		var marker_world := skin.markers[i].global_transform*skin.binds[i]
		error=maxf(error,bone_world.origin.distance_to(marker_world.origin))
		error=maxf(error,(bone_world.basis.y-marker_world.basis.y).length())
	var required := ["Torso","ShoulderR","ElbowL","ThighR","ShinL"]
	if actor.form=="traveler":
		required.append_array(["Head","WristR","WristL","AnkleR","AnkleL"])
	var coverage := true
	for key: String in required:
		coverage=coverage and skin.markers.has(actor.rig[key])
	check(coverage and error<.0001,"%s fitted bones follow final IK at both arms and legs (%.6f)"%[actor.form,error])

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name") == "符拍 (Fupai)":
		get_tree().quit(2)
		return
	for kind: String in ["traveler","knife"]:
		var actor:=CampaignActor.new()
		add_child(actor)
		actor.build(kind)
		check_sleeve_skin(actor)
		if kind=="knife":
			check_panel_corners(actor.rig,(preload("res://assets/world/campaign/night_cloth.json") as JSON).data)
		actor.free()
	var endpoints: Array[PackedVector3Array] = []
	for fps: int in [30,60,120]:
		var bodies: Array[Node3D] = []
		var rigs: Array = []
		for source: PackedScene in [preload("res://assets/world/campaign/road_traveler.glb"),preload("res://assets/world/campaign/creek_scholar.glb")]:
			var body := source.instantiate() as Node3D
			add_child(body)
			bodies.append(body)
			var rig := {}
			for node: Node3D in body.find_children("*","Node3D",true,false): rig[str(node.name)] = node
			rigs.append(rig)
		var pigment := ShaderMaterial.new()
		pigment.shader = preload("res://scenes/gameplay/CreekTravelerInk.gdshader")
		var cloth := CreekCloth.new()
		var hero_pattern: Dictionary = (preload("res://assets/world/campaign/road_cloth.json") as JSON).data
		if fps==30: check_panel_corners(rigs[0],hero_pattern)
		cloth.configure(rigs,[hero_pattern,
			(preload("res://assets/world/campaign/creek_scholar_cloth.json") as JSON).data],pigment)
		var cloth_floor := MeshInstance3D.new()
		var floor_mesh := PlaneMesh.new()
		floor_mesh.size = Vector2(8.,8.)
		cloth_floor.mesh = floor_mesh
		add_child(cloth_floor)
		cloth.set_ground_surfaces([cloth_floor])
		await get_tree().physics_frame
		await get_tree().physics_frame
		var pin_error := 0.
		var finite := true
		var stop_shape := PackedVector3Array()
		var after_stop := PackedVector3Array()
		var penetration := 0.
		for frame in range(4*fps+1):
			var t := float(frame)/fps
			for body in bodies: body.position.x = 1.2*smoothstep(.5,1.5,t)
			for rig: Dictionary in rigs:
				(rig["ShoulderL"] as Node3D).rotation.x = 1.8*smoothstep(.5,1.5,t)
				(rig["ElbowL"] as Node3D).rotation.x = .8*smoothstep(.5,1.5,t)
			cloth.advance(t*1000.)
			if frame==roundi(1.5*fps): stop_shape=cloth.patches[2]["positions"].duplicate()
			if frame==2*fps: after_stop=cloth.patches[2]["positions"].duplicate()
			for patch: Dictionary in cloth.patches:
				var anchor: Node3D = patch["anchor"]
				var positions: PackedVector3Array = patch["positions"]
				var weights: PackedFloat32Array = patch["weights"]
				for pin: Dictionary in patch["pins"]:
					pin_error=maxf(pin_error,positions[pin["index"]].distance_to((pin["node"] as Node3D).to_global(pin["local"])))
				for i in positions.size():
					finite = finite and positions[i].is_finite() and positions[i].distance_to(anchor.global_position)<4.
					if weights[i]!=0. and frame==4*fps:
						for cap: Dictionary in patch["colliders"]:
							var a: Node3D = cap["a_joint"]
							var b: Node3D = cap["b_joint"]
							var closest := Geometry3D.get_closest_point_to_segment(positions[i],a.to_global(cap["a"]),b.to_global(cap["b"]))
							penetration=maxf(penetration,float(cap["radius"])-positions[i].distance_to(closest))
		check(finite and pin_error<.00001,"%d Hz finite cloth and fixed seams; pin error %.6f m"%[fps,pin_error])
		var settling := stop_shape[-1].distance_to(after_stop[-1])
		check(settling>.02,"%d Hz fabric continues settling after the body stops: %.3f m"%[fps,settling])
		check(penetration<.012,"%d Hz cloth clears body capsules; residual penetration %.4f m"%[fps,penetration])
		var snapshot: PackedVector3Array = cloth.patches[2]["positions"].duplicate()
		cloth.advance(4000.)
		check(snapshot==cloth.patches[2]["positions"],"%d Hz paused musical clock does not advance cloth"%fps)
		endpoints.append(snapshot)
		cloth.advance(100.)
		var reset_error := 0.
		var reset_penetration := 0.
		for patch: Dictionary in cloth.patches:
			var positions: PackedVector3Array = patch["positions"]
			var previous: PackedVector3Array = patch["previous"]
			for i: int in patch["free"]:
				reset_error=maxf(reset_error,positions[i].distance_to(previous[i]))
				for capsule: Dictionary in patch["colliders"]:
					var nearest := Geometry3D.get_closest_point_to_segment(positions[i],capsule["last_a"],capsule["last_b"])
					reset_penetration=maxf(reset_penetration,float(capsule["radius"])-positions[i].distance_to(nearest))
			for pin: Dictionary in patch["pins"]:
				reset_error=maxf(reset_error,positions[pin["index"]].distance_to((pin["node"] as Node3D).to_global(pin["local"])))
		check(reset_error<.00001,"%d Hz seeking reinitializes cloth without retaining old momentum"%fps)
		check(reset_penetration<.001,"%d Hz seeking with a raised arm clears the body on the first frame: %.4f m"%[fps,reset_penetration])
		for body in bodies: body.free()
		cloth_floor.free()
	var rate_error := 0.
	for p in endpoints[0].size(): rate_error=maxf(rate_error,endpoints[0][p].distance_to(endpoints[2][p]))
	check(rate_error<.035,"30 and 120 Hz playback converge within %.4f m"%rate_error)
	var platform := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.,2.)
	platform.mesh = plane
	add_child(platform)
	var hanging := Node3D.new()
	hanging.position = Vector3(.10,.50,0.)
	add_child(hanging)
	var strip := CreekCloth.new()
	var pigment := ShaderMaterial.new()
	pigment.shader = preload("res://scenes/gameplay/CreekTravelerInk.gdshader")
	var hem_patch := {
			"name":"Hem","anchor":"Hem","cols":2,"rows":3,
			"points":[[-.08,0.,0.],[.08,0.,0.],[-.08,-.35,0.],[.08,-.35,0.],[-.08,-.70,0.],[.08,-.70,0.]],
			"inv_mass":[0.,0.,1.,1.,1.,1.],"pin_targets":{},"parts":[],"colliders":[],"ground_contact":true
		}
	var companion := Node3D.new()
	companion.position = hanging.position+Vector3(.16,0,0)
	add_child(companion)
	var second_patch := hem_patch.duplicate(true)
	second_patch["name"] = "Hem2"
	second_patch["anchor"] = "Hem2"
	second_patch["points"][5][2] = .16
	strip.configure([{ "Hem":hanging,"Hem2":companion }],[{
		"colliders":[],"patches":[hem_patch,second_patch],
		"seams":[{"a_patch":"Hem","b_patch":"Hem2","pairs":[[1,0],[3,2],[5,4]]}]
	}],pigment)
	strip.set_ground_surfaces([platform])
	await get_tree().physics_frame
	await get_tree().physics_frame
	for frame in 121: strip.advance(frame*1000./120.)
	var inside: PackedVector3Array = strip.patches[0]["positions"]
	var clearance := INF
	var supported := 0
	for i in range(2,inside.size()):
		if absf(inside[i].x)<.99 and absf(inside[i].z)<.99:
			clearance=minf(clearance,inside[i].y)
			supported+=1
	check(supported>0 and clearance>=.011 and clearance<.02,"dragging cloth rests on the actual platform surface, lowest supported point %.4f m"%clearance)
	var seam_gap := 0.
	for pair: Array in [[1,0],[3,2],[5,4]]:
		seam_gap=maxf(seam_gap,strip.patches[0]["positions"][pair[0]].distance_to(strip.patches[1]["positions"][pair[1]]))
	check(seam_gap<.001,"independent cloth panels keep the sewn edge closed, gap %.6f m"%seam_gap)
	hanging.position.x=2.
	companion.position.x=2.16
	strip.advance(0.)
	for frame in range(1,121): strip.advance(frame*1000./120.)
	var outside: PackedVector3Array = strip.patches[0]["positions"]
	check(minf(outside[-1].y,outside[-2].y)<-.10,"cloth falls beyond the stone edge instead of resting on an infinite plane")
	if DisplayServer.get_name()!="headless":
		# Render between control points, above the slope, and over its free edge.
		platform.rotation.z=atan(.25)
		var viewport := SubViewport.new()
		viewport.size=Vector2i(4,2)
		viewport.disable_3d=true
		add_child(viewport)
		var probe := ShaderMaterial.new()
		var shader := Shader.new()
		shader.code="""shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://scenes/gameplay/CreekGroundContact.gdshaderinc"
const vec4 samples[4] = {vec4(-.5,-.18,0.,.060),vec4(.5,.045,0.,.085),vec4(.5,.20,0.,0.),vec4(1.01,-.5,0.,0.)};
void fragment(){
	vec4 p=samples[int(FRAGCOORD.x)];
	float correct=float(abs(creek_hem_lift(p.xyz)-p.w)<.001);
	COLOR=vec4(1.-correct,correct,0.,1.);
}"""
		probe.shader=shader
		preload("res://scenes/gameplay/CreekGroundContact.gd").bind([platform],platform.global_transform*platform.get_aabb(),probe)
		var patch_view := ColorRect.new()
		patch_view.size=Vector2(viewport.size)
		patch_view.material=probe
		viewport.add_child(patch_view)
		viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var result := viewport.get_texture().get_image()
		for i in 4: check(result.get_pixel(i,0).g>.95,"rendered hem on the finite sloped rock, sample %d"%i)
	print("CLOTH_PHYSICS failures=",failures)
	get_tree().quit(failures)
