extends GameStage

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name")=="符拍 (Fupai)":
		get_tree().quit(2)
		return
	GameManager.chapter=1
	GameManager.current_chart_path=Campaign.path_for(1)
	super()
	set_process(false)
	Conductor.set_process(false)
	judge_engine.set_process(false)
	run.call_deferred()

func run() -> void:
	for ms: float in [7500.,32000.,55500.,87500.,118900.]:
		_reset_notes(ms-2000.)
		Conductor.song_time_ms=ms
		camera.position=Vector2(terrain.curve.sample_baked(terrain.sample_distance(ms)).x+get_viewport_rect().size.x*(.5-_get_camera_anchor_x(ms)),terrain.ground_at(ms)-get_viewport_rect().size.y*.15)
		camera.reset_smoothing()
		super._process(1./60.)
		for i in 3: await RenderingServer.frame_post_draw
		var path := OS.get_environment("BRIDGE_CAPTURE")+"/material_%06d"%int(ms)
		get_viewport().get_texture().get_image().save_png(path+".png")
		_passage.reflection.get_texture().get_image().save_png(path+"_reflection.png")
	print("BRIDGE_MATERIAL_CAPTURED 5 settled views")
	get_tree().quit()
