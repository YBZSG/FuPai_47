extends GameStage

var faults := 0
const MOMENTS := [7500.,17000.,20500.,32000.,38500.,47500.,51500.,55500.,63500.,71500.,79500.,83500.,91500.,97500.,105500.,111500.,116500.]

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: faults+=1

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name")=="符拍 (Fupai)":
		get_tree().quit(2)
		return
	GameManager.chapter=2
	GameManager.current_chart_path=Campaign.path_for(2)
	super()
	set_process(false)
	Conductor.set_process(false)
	judge_engine.set_process(false)
	for part: MeshInstance3D in _passage.world.find_children("*","MeshInstance3D",true,false):
		var kind := str(part.name).get_slice("__",1)
		if kind in ["DarkWood","Wood","Roof","Wall","Stone"]:
			part.create_trimesh_collision()
			var body := part.get_child(part.get_child_count()-1) as StaticBody3D
			body.collision_layer=8
			body.collision_mask=0
	await get_tree().physics_frame
	await get_tree().physics_frame
	run.call_deferred()

func sample(ms: float) -> void:
	Conductor.song_time_ms=ms
	camera.position=Vector2(terrain.curve.sample_baked(terrain.sample_distance(ms)).x+get_viewport_rect().size.x*(.5-_get_camera_anchor_x(ms)),terrain.ground_at(ms)-get_viewport_rect().size.y*.15)
	camera.reset_smoothing()
	super._process(1./60.)

func run() -> void:
	var space := _passage.world.find_world_3d().direct_space_state
	var environment := (_passage.world.find_children("*","WorldEnvironment",true,false)[0] as WorldEnvironment).environment
	check(environment.volumetric_fog_enabled and environment.volumetric_fog_density==0.,"local volumetric fog is enabled without a global grey veil")
	check(_passage.world.find_children("*","FogVolume",false,false).size()==10,"six valley fog banks and four sunlit woodland volumes are present")
	check(environment.ssao_enabled and environment.glow_enabled,"contact occlusion and selective highlight glow are enabled")
	var sun := _passage.world.find_children("*","DirectionalLight3D",true,false)[0] as DirectionalLight3D
	check((_passage.daylight_sky.get_shader_parameter("sun_direction") as Vector3).normalized().dot(sun.basis.z)>.999,"sky sun and actual shadow light point in the same direction")
	var samples := 0
	var supported := 0
	for i in range(241):
		var ms := i*500.
		var phase := terrain.jump_phase_at(ms)
		if phase>.08 and phase<.92: continue
		var foot := terrain.curve.sample_baked(terrain.sample_distance(ms))
		var root := _passage.point(foot)
		var floor := space.intersect_ray(PhysicsRayQueryParameters3D.create(root+Vector3.UP*.12,root-Vector3.UP*.12,CampaignPassage.GROUND))
		samples+=1
		if not floor.is_empty(): supported+=1
		else: print("MISSING_SUPPORT ",ms," ",root)
	check(supported==samples,"mountain fort supports %d/%d planted route samples"%[supported,samples])
	var clear_frames := 0
	var visible_frames := 0
	for i in range(481):
		var ms := minf(119650.,i*250.)
		sample(ms)
		if not _passage.hero.visible: continue
		visible_frames+=1
		var head := _passage.hero.rig["Head"].global_position+Vector3.UP*.15
		var obstacle := space.intersect_ray(PhysicsRayQueryParameters3D.create(_passage.lens.global_position,head,8))
		if obstacle.is_empty(): clear_frames+=1
		else: print("HEAD_OBSCURED ",ms," ",obstacle["collider"].get_parent().name)
	check(visible_frames>0 and clear_frames==visible_frames,"head clear in every sampled 3D appearance: %d/%d"%[clear_frames,visible_frames])
	var framed := 0
	var encounters := 0
	var enemy_clear := 0
	for data: Dictionary in judge_engine.notes.duplicate(true):
		if data["type"]=="parry": continue
		var ms := float(data["time_ms"])-120.
		_reset_notes(ms-2000.)
		sample(ms)
		if not _passage.cast_visible: continue
		var actor: CampaignActor=_passage.opponents[int(data["id"])]
		var head := actor.rig["Head"].global_position+Vector3.UP*.15
		var pixel := _passage.lens.unproject_position(head)
		var inside := Rect2(.025,.10,.95,.855).has_point(pixel/Vector2(_passage.world.size)) and not _passage.lens.is_position_behind(head)
		encounters+=1
		if inside: framed+=1
		else: print("ENEMY_OUT_OF_FRAME ",data["id"]," ",ms," ",pixel)
		var blocked := space.intersect_ray(PhysicsRayQueryParameters3D.create(_passage.lens.global_position,head,8))
		if blocked.is_empty(): enemy_clear+=1
		else: print("ENEMY_OBSCURED ",data["id"]," ",ms," ",blocked["collider"].get_parent().name)
	check(encounters>0 and framed==encounters,"incoming 3D enemies remain inside the combat frame %d/%d"%[framed,encounters])
	check(enemy_clear==encounters,"incoming enemy heads clear of architecture %d/%d"%[enemy_clear,encounters])
	for ms: float in MOMENTS:
		_reset_notes(ms-2000.)
		sample(ms)
		var head := _passage.hero.rig["Head"].global_position+Vector3.UP*.15
		var obstruction := space.intersect_ray(PhysicsRayQueryParameters3D.create(_passage.lens.global_position,head,8))
		if _passage.hero.visible:
			check(obstruction.is_empty(),"hero head visible at %dms %s"%[ms,str(obstruction.get("position",""))])
		if ms in [7500.,17000.,71500.,116500.]:
			check(player.visible and terrain.visible and not _passage.printing.visible,"painted route and runner at %dms"%ms)
		elif ms in [38500.,47500.,79500.]:
			check(terrain.visible and _passage.printing.visible,"paper and depth share the route during the turn at %dms"%ms)
		else:
			check(_passage.cast_visible and _passage.printing.visible and not player.visible and not terrain.visible,"shared cast and landscape at %dms"%ms)
		if "--shots" in OS.get_cmdline_user_args():
			for frame in 3: await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OS.get_environment("STOCKADE_CAPTURE")+"/stockade_%06d.png"%int(ms))
	var jump := 0.
	for boundary: float in [16000.,32000.,47800.,55800.,64000.,80000.,96000.,112000.]:
		sample(boundary-1.)
		var before := _passage.project_actor(path_follow.position)
		var old_height := _passage.hero.position.y
		var old_foot := path_follow.position
		sample(boundary+1.)
		var step := before.distance_to(_passage.project_actor(path_follow.position))
		print("BOUNDARY ",boundary," pixels=",step," root_delta=",_passage.hero.position.y-old_height," foot=",old_foot," -> ",path_follow.position)
		jump=maxf(jump,step)
	check(jump<2.,"same camera preserves foot projection across eight boundaries: %.4fpx"%jump)
	print("STOCKADE_SPACE_DONE failures=",faults)
	get_tree().quit(1 if faults else 0)
