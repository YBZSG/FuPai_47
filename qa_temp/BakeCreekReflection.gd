extends GameStage

# Run on the isolated art project. Each cell holds the static bank as seen
# in the mirror, projected onto the water plane so it stays fixed to the rocks.
func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name") == "符拍 (Fupai)":
		get_tree().quit(2)
		return
	GameManager.chapter = 0
	GameManager.current_chart_path = Campaign.path_for(0)
	super()
	process_mode = Node.PROCESS_MODE_DISABLED
	Conductor.stop_song()
	bake.call_deferred()

func bake() -> void:
	var tile := Vector2i(256,512)
	var atlas := Image.create_empty(2048,2048,false,Image.FORMAT_RGBA8)
	var size := get_viewport_rect().size
	for i in 32:
		var ms := lerpf(creek.first_ms-1450.,creek.last_ms+1420.,i/31.)
		var foot := terrain.curve.sample_baked(terrain.sample_distance(ms))
		var origin := Vector2(foot.x-size.x*_get_camera_anchor_x(ms),terrain.ground_at(ms)-size.y*.65)
		creek.set_view(ms,foot,Rect2(origin,size),player,_sage.position)
		creek.figure.hide()
		creek.duel.hide()
		creek.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		creek.reflected.size = Vector2i(896,384)
		creek.mirror.fov = rad_to_deg(2.*atan(1.45*tan(deg_to_rad(creek.camera.fov)*.5)))
		creek.mirror.force_update_transform()
		creek.reflected.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var image := creek.reflected.get_texture().get_image()
		var camera_clip := creek.mirror.get_camera_projection()*Projection(creek.mirror.global_transform.affine_inverse())
		var corner := Vector2i(i%8,floori(i/8.))*tile
		for y in tile.y:
			for x in tile.x:
				var point := Vector4(-40.+(x+.5)*.25,-.09,18.-(y+.5)*.25,1.)
				var clip := camera_clip*point
				if clip.w <= 0.: continue
				var uv := Vector2(.5+.5*clip.x/clip.w,.5-.5*clip.y/clip.w)
				var border := minf(minf(uv.x,1.-uv.x),minf(uv.y,1.-uv.y))
				if border <= 0.: continue
				var color := image.get_pixelv(Vector2i(uv*Vector2(image.get_size())))
				color.a = smoothstep(0.,.04,border)
				atlas.set_pixelv(corner+Vector2i(x,y),color)
	var err := atlas.save_png(OS.get_cmdline_user_args()[-1])
	print("CREEK_REFLECTION ",atlas.get_size()," ",error_string(err))
	get_tree().quit.call_deferred(err)
