extends Node3D

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name") == "符拍 (Fupai)":
		get_tree().quit(2)
		return
	var environment := WorldEnvironment.new()
	var paint := Environment.new()
	paint.background_mode = Environment.BG_COLOR
	paint.background_color = Color("#e4e1d5")
	paint.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	paint.ambient_light_color = Color("#a7b7b0")
	paint.ambient_light_energy = .30
	environment.environment = paint
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36.,-135.,0.)
	sun.light_color = Color("#fff0db")
	sun.light_energy = 1.85
	add_child(sun)
	var material := ShaderMaterial.new()
	material.shader = preload("res://scenes/gameplay/CreekTravelerInk.gdshader")
	material.set_shader_parameter("wash",preload("res://assets/art/costume_brush_wash.png"))
	material.set_shader_parameter("costume_paint",preload("res://assets/world/creek_cloth/costume-paint.png"))
	material.set_shader_parameter("light_blend",.75)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.75
	camera.position = Vector3(0,1.62,-7)
	add_child(camera)
	camera.look_at(Vector3(0,.97,0))
	var angles := [0.,.85,PI]
	var master := "--fan-master" in OS.get_cmdline_user_args()
	var model: PackedScene = preload("res://assets/world/creek_fan_master_astra.glb") if master else preload("res://assets/world/creek_traveler_astra.glb")
	for i in 3:
		var figure := model.instantiate() as Node3D
		add_child(figure)
		figure.position.x = (i-1)*1.45
		figure.rotation.y = angles[i]
		for node: MeshInstance3D in figure.find_children("*","MeshInstance3D",true,false):
			node.material_override = material
		if not master: (figure.find_child("Dao",true,false) as Node3D).hide()
		for side: String in ["L","R"]:
			var signum := -1. if side=="L" else 1.
			(figure.find_child("Shoulder"+side,true,false) as Node3D).rotation.z = signum*.13
			(figure.find_child("Elbow"+side,true,false) as Node3D).rotation.x = .12
	for i in 8: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("FUPAI_REVIEW")+("/隐士三面.png" if master else "/主角三面.png"))
	print("SILHOUETTE_CAPTURED")
	get_tree().quit()
