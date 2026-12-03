extends Node

const BACKGROUND := Color("#ecebe3")
var view: SubViewport
var world: Node3D
var lens: Camera3D
var out: String

func _ready() -> void:
	run.call_deferred()

func snap(file: String) -> void:
	for i in 3: await RenderingServer.frame_post_draw
	assert(view.get_texture().get_image().save_png(out.path_join(file + ".png")) == OK)

func run() -> void:
	out = OS.get_cmdline_user_args()[0]
	view = SubViewport.new()
	view.size = Vector2i(1536, 768)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.mesh_lod_threshold = 0.
	add_child(view)
	world = Node3D.new()
	view.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = BACKGROUND
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.50
	sun.rotation_degrees = Vector3(-48., -139., 0.)
	world.add_child(sun)
	lens = Camera3D.new()
	world.add_child(lens)
	lens.make_current()
	var args := OS.get_cmdline_user_args()
	var cast := ["boatman", "child", "captain", "stockade_guard", "knife", "general", "carrier", "thrower", "pole", "traveler"]
	var names := [args[1]] if args.size()>1 else cast
	for key: String in names:
		var actor: Node3D
		if key in ["boatman", "child", "carrier"]:
			var duty := BridgePorter.Duty.CHILD if key == "child" else (BridgePorter.Duty.BOATMAN if key == "boatman" else BridgePorter.Duty.CARRIER)
			actor = BridgePorter.new(duty)
			world.add_child(actor)
			actor.rotation.y = 0.
			actor.pose(1.36,.64,.29,.79)
			actor.follow_pose(0.)
		else:
			actor = CampaignActor.new()
			world.add_child(actor)
			actor.build(key)
		var debug := args[2] if args.size()>2 else ""
		if debug!="":
			var pigment := (actor as CampaignActor).pigment
			var mask := pigment.get_shader_parameter("face_mask") as Texture2D
			var pixels := mask.get_image()
			print("MASK ", pixels.get_format(), " ", pixels.get_size(), " new bytes ", pixels.get_data().count(255))
			if debug=="nooutline":
				pigment.next_pass=null
			elif debug=="old":
				var old := Image.load_from_file(out.get_base_dir().path_join("originals/face_masks/captain.png"))
				old.generate_mipmaps()
				FigureOutline.set_parameter(pigment,&"face_mask",ImageTexture.create_from_image(old))
			elif debug=="white":
				var white := Image.create(32,32,false,Image.FORMAT_RGB8)
				white.fill(Color.WHITE)
				FigureOutline.set_parameter(pigment,&"face_mask",ImageTexture.create_from_image(white))

		var rig: Dictionary = actor.rig
		var head := rig["Head"] as Node3D
		var focus := head.global_position + Vector3(0., .055, 0.)
		var height := .49 if key=="child" else .65
		view.size = Vector2i(420,384)
		lens.set_orthogonal(height,.05,50.)
		for i in 4:
			var angle: float = [-.35, 1.48, 2.89, -1.38][i]
			lens.position = focus + Vector3(sin(angle), .05, -cos(angle))*3.
			lens.look_at(focus)
			await snap(key + "-head-%d"%i)
		view.size = Vector2i(460,768)
		lens.set_orthogonal(2.14,.05,50.)
		for i in 2:
			focus = Vector3(0., .83, 0.)
			var angle: float = [-.36, 1.45][i]
			lens.position = focus + Vector3(sin(angle), .11, -cos(angle))*3.
			lens.look_at(focus)
			await snap(key + "-body-%d"%i)
		actor.queue_free()
		await get_tree().process_frame
	print("CAST CAPTURE ", names.size())
	get_tree().quit()



