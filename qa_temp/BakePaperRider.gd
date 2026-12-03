extends GameStage

# Reference plates of the live 3D encounter. The playable 2D painting is built by tools/bake_rider_paper.py.
func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name")=="符拍 (Fupai)":
		get_tree().quit(2)
		return
	GameManager.chapter=4
	GameManager.current_chart_path=Campaign.path_for(4)
	super()
	Conductor.stop_song()
	_sfx_player.stop()
	set_process(false)
	Conductor.set_process(false)
	judge_engine.set_process(false)
	_passage.world.render_target_update_mode=SubViewport.UPDATE_DISABLED
	_passage.reflection.render_target_update_mode=SubViewport.UPDATE_DISABLED
	var cell := Vector2i(256,224)
	var plate := Image.create(cell.x*16,cell.y*17,false,Image.FORMAT_RGBA8)
	var capture := SubViewport.new()
	capture.own_world_3d=true
	capture.transparent_bg=true
	capture.size=cell*2
	capture.msaa_3d=Viewport.MSAA_4X
	add_child(capture)
	var lens := Camera3D.new()
	capture.add_child(lens)
	var daylight := DirectionalLight3D.new()
	daylight.rotation_degrees=Vector3(-35.,-38.,0.)
	daylight.shadow_enabled=true
	capture.add_child(daylight)
	lens.set_orthogonal(3.2,.1,20.)
	var mounted := _passage.mounted
	_passage.cast_mix=1.
	_passage.cast_visible=true
	mounted.reparent(capture,false)
	var mark := mounted.marks[0]
	mounted.marks.assign([mark])
	mounted.starts.resize(1)
	var index := 0
	for strip in 7:
		for sample in (30 if strip==0 else 40):
			var beat := 64000.+(250. if strip>3 else 0.)
			var time := beat+sample*1000./60.-(350. if strip>0 else 0.)
			var contact := time+650. if strip==0 else beat
			mark.note_data["type"]="note"
			mark.note_data["time_ms"]=contact
			mark.note_data["dir"]=["right","up","down"][maxi(0,strip-1)%3]
			mounted.starts[0]=contact
			mounted.pose(time)
			var side := mounted.horse.basis*Basis(Vector3.UP,PI*.5)
			lens.transform=Transform3D(side,mounted.horse.position+side*Vector3(0,1.4,7.))
			capture.render_target_update_mode=SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			var frame := capture.get_texture().get_image()
			frame.convert(Image.FORMAT_RGBA8)
			frame.resize(cell.x,cell.y,Image.INTERPOLATE_LANCZOS)
			frame.fix_alpha_edges()
			plate.blit_rect(frame,Rect2i(Vector2i.ZERO,cell),cell*Vector2i(index%16,index/16))
			index+=1
	var path := OS.get_cmdline_user_args()[-1]
	var error := plate.save_png(path)
	print("MOUNTED_PAINT ",index," ",error_string(error))
	get_tree().quit(error)
