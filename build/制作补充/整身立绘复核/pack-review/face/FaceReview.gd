extends Node3D

func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("e8e5dc")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	add_child(env)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	var direction := Vector3(.40,.82,-.39).normalized()
	sun.look_at(-direction)
	sun.light_energy = 1.2
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	add_child(camera)
	camera.current = true
	var names := ["porter","child","captain","stockade_guard","night_swordsman","rider"]
	var centers := [1.35,1.38,1.36,1.34,1.51,1.58]
	for j: int in names.size():
		var role: String = names[j]
		var actor: Node3D
		if j < 2:
			actor = BridgePorter.new(BridgePorter.Duty.BOATMAN if j == 0 else BridgePorter.Duty.CHILD,direction)
			add_child(actor)
			actor.rotation.y = 0.
			actor.scale = Vector3.ONE
			actor.clothing.follow_pose()
		else:
			actor = CampaignActor.new()
			add_child(actor)
			actor.build({"night_swordsman":"knife","rider":"general"}.get(role,role),direction)
			actor.finish_dressed_pose(0)
		if "--raw" in OS.get_cmdline_user_args():
			var ink: ShaderMaterial = (actor.rig["InkPartTunic"] as MeshInstance3D).material_override
			ink.set_shader_parameter("face_mask",null)
		for deg: int in [0,32,82,156,-72]:
			var center := Vector3(0,centers[j],-.01)
			camera.set_orthogonal(.38 if j != 5 else .47,.03,15)
			camera.position = center + Vector3(sin(deg_to_rad(deg)),.07,-cos(deg_to_rad(deg)))*2.
			camera.look_at(center)
			for f in 3: await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			assert(image.save_png(out+"/"+role+"_"+str(deg)+".png") == OK)
		actor.free()
	print("Captured six production rigs at five camera angles.")
	get_tree().quit()
