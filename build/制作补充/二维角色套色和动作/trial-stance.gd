extends SceneTree

const CELL := Vector2i(272,224)
const SOLES := Vector2(136,214)
const SCALE := 3
const CONTACT := 2000.
const POSE_MS := [-950.,-680.,-470.,-330.,-78.,4.,103.,430.]

func _initialize() -> void:
	bake.call_deferred()

func bake() -> void:
	var args := OS.get_cmdline_user_args()
	var capture := SubViewport.new()
	capture.own_world_3d = true
	capture.transparent_bg = true
	capture.size = CELL * SCALE
	capture.msaa_3d = Viewport.MSAA_4X
	capture.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(capture)
	var lens := Camera3D.new()
	capture.add_child(lens)
	var actor = load("res://scenes/gameplay/CampaignActor.gd").new()
	capture.add_child(actor)
	actor.build("stockade_guard", Vector3(-.48,.82,-.48).normalized())
	var note = load("res://scenes/gameplay/NoteObject.gd").new()
	note.note_data = {"id":0,"type":"note","time_ms":CONTACT,"dir":args[1],"state":"pending"}
	var direction := Vector3(-1.,.042,float(args[2])).normalized()
	var height := float(args[3])
	lens.set_orthogonal(height,.05,18.)
	lens.position = direction * 6.
	lens.look_at(Vector3.ZERO)
	lens.position += lens.basis.y * (SOLES.y/CELL.y-.5) * height
	var plate := Image.create_empty(CELL.x*8,CELL.y*8,false,Image.FORMAT_RGBA8)
	var hands := []
	for key in 57:
		actor.retreat_feet = PackedVector3Array([Vector3(-.15,.04,-.34),Vector3(.16,.04,.36)])
		actor.retreat_ankles = [Basis.IDENTITY, Basis.IDENTITY] as Array[Basis]
		var segment := mini(key / 8,6)
		var age := lerpf(POSE_MS[segment], POSE_MS[segment+1], (key - segment*8)/8.)
		actor.enemy_pose(CONTACT+age,note)
		actor.finish_dressed_pose(CONTACT+age)
		actor.blade.clear_surfaces()
		capture.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var frame := capture.get_texture().get_image()
		frame.convert(Image.FORMAT_RGBA8)
		frame.resize(CELL.x,CELL.y,Image.INTERPOLATE_LANCZOS)
		frame.fix_alpha_edges()
		plate.blit_rect(frame,Rect2i(Vector2i.ZERO,CELL),CELL*Vector2i(key%8,key/8))
		var hand: Vector2 = lens.unproject_position(actor.rig["SwordGrip"].global_position) / SCALE - SOLES
		hands.append([snappedf(hand.x,.01),snappedf(hand.y,.01)])
	var stem := args[0]
	var err := plate.save_png(stem+".png")
	var file := FileAccess.open(stem+".json",FileAccess.WRITE)
	file.store_line(JSON.stringify(hands))
	file.close()
	print("BAKED ",hands.size()," ",error_string(err))
	note.free()
	quit(err)