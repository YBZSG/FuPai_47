extends Node3D

# Use the shipped meshes and materials. Camera, pose, albedo and exposure stay fixed.
func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var env := WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("#eae5d7")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
	add_child(env)
	var lens := Camera3D.new()
	add_child(lens)
	lens.set_orthogonal(3.10,.1,20.)
	lens.position=Vector3(.35,1.13,-6.)
	lens.look_at(Vector3(0,.85,0))
	var ink := ShaderMaterial.new()
	ink.shader=preload("res://scenes/gameplay/CreekTravelerInk.gdshader")
	ink.set_shader_parameter("figure_colors",preload("res://assets/world/hunyuan/figures.png"))
	ink.set_shader_parameter("wash",preload("res://assets/art/costume_brush_wash.png"))
	ink.set_shader_parameter("costume_paint",preload("res://assets/world/creek_cloth/costume-paint.png"))
	ink.set_shader_parameter("light_blend",.75)
	var traveler:=preload("res://assets/world/traveler_rig/CreekTraveler.tscn").instantiate() as CampaignActor.StageTraveler
	add_child(traveler)
	traveler.position.x=.99
	traveler.rotation.y=.26
	var fabric:=traveler.dress(ink)
	traveler.joints["Dao"].hide()
	var hermit:=preload("res://assets/world/hunyuan/hermit.glb").instantiate() as Node3D
	add_child(hermit)
	hermit.rotation.y=.26
	var joints: Dictionary[String,Node3D]={}
	for joint: Node3D in hermit.find_children("*","Node3D",true,false):
		joints[str(joint.name)]=joint
		if joint is MeshInstance3D: joint.material_override=ink
	var skin:=FigureSkin.new(joints)
	(joints["PaperFan"] as MeshInstance3D).set_instance_shader_parameter("folding_fan",true)
	joints["ShoulderR"].rotation=Vector3(.63,-.24,-.28)
	joints["ElbowR"].rotation.x=1.05
	skin.follow_pose()
	var cloth:=CreekCloth.new()
	cloth.configure([joints],[(preload("res://assets/world/hunyuan/hermit_cloth.json") as JSON).data],ink)
	var general:=CampaignActor.new()
	add_child(general)
	general.build("general")
	general.position.x=-.99
	general.rotation.y=.26
	for frame in 31:
		traveler.follow_pose(frame*1000./60.)
		cloth.advance(frame*1000./60.)
		general.finish_dressed_pose(frame*1000./60.)
	var sun:=DirectionalLight3D.new()
	sun.light_energy=1.2
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=12.
	add_child(sun)
	var blocker:=MeshInstance3D.new()
	var box:=BoxMesh.new()
	box.size=Vector3(4.,.28,.14)
	blocker.mesh=box
	blocker.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(blocker)
	for take: String in ["left","right","cast"]:
		var direction:=Vector3(1.2,.68,-.85).normalized()
		if take=="right": direction.x=-direction.x
		sun.look_at(-direction)
		fabric.set_shader_parameter("sun_direction",direction)
		ink.set_shader_parameter("sun_direction",direction)
		blocker.position=Vector3.UP*.88+direction*.74
		blocker.visible=take=="cast"
		for i in 4: await RenderingServer.frame_post_draw
		var shot:=get_viewport().get_texture().get_image()
		assert(shot.save_png(out+"/light-"+take+".png")==OK)
	get_tree().quit()
