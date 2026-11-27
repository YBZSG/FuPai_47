extends GameStage

var faults := 0
const MOMENTS := [8000.,16500.,21500.,27750.,32000.,38000.,38500.,50000.,64500.,70000.,70500.,79500.,85000.,100000.,113000.,118000.]

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name")=="符拍 (Fupai)":
		get_tree().quit(2)
		return
	GameManager.chapter=3
	GameManager.current_chart_path=Campaign.path_for(3)
	super()
	set_process(false)
	Conductor.set_process(false)
	judge_engine.set_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: faults+=1

func sample(ms: float) -> void:
	Conductor.song_time_ms=ms
	camera.position=Vector2(terrain.curve.sample_baked(terrain.sample_distance(ms)).x+get_viewport_rect().size.x*(.5-_get_camera_anchor_x(ms)),terrain.ground_at(ms)-get_viewport_rect().size.y*.15)
	camera.reset_smoothing()
	super._process(1./60.)

func run() -> void:
	var space := _passage.world.find_world_3d().direct_space_state
	for part: MeshInstance3D in _passage.world.find_children("*","MeshInstance3D",true,false):
		var material_name := str(part.name).get_slice("__",1)
		if material_name in ["Wall","Wood","DarkWood","Roof","Stone","Distant","Mural","Lantern","Rope"]:
			part.create_trimesh_collision()
			var obstacle := part.get_child(part.get_child_count()-1) as StaticBody3D
			obstacle.collision_layer=8
			obstacle.collision_mask=0
	await get_tree().physics_frame
	await get_tree().physics_frame
	var supported := 0
	var ground_samples := 0
	var support_error := 0.
	var travel_error := 0.
	var max_turn := 0.
	var previous := Vector3.ZERO
	var old_angle := 0.
	for i in range(241):
		var ms := i*500.
		var foot := terrain.curve.sample_baked(terrain.sample_distance(ms))
		var at := _passage.point(Vector2(foot.x,terrain.ground_at(ms)))
		if terrain.jump_phase_at(ms)<0. or absf(terrain.jump_phase_at(ms))<.001:
			ground_samples+=1
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.15,at-Vector3.UP*.15,CampaignPassage.GROUND))
			if not hit.is_empty():
				supported+=1
				support_error=maxf(support_error,absf(hit["position"].y-at.y))
				if absf(hit["position"].y-at.y)>.035: print("SUPPORT_MISMATCH ",ms," ",hit["position"].y-at.y)
			else: print("SUPPORT_MISSING ",ms)
		var angle := _passage.route_angle(foot.x)
		if i>0:
			var old_foot := terrain.curve.sample_baked(terrain.sample_distance(ms-500.))
			var expected := (foot.x-old_foot.x)*.01
			travel_error=maxf(travel_error,absf(Vector2(at.x,at.z).distance_to(Vector2(previous.x,previous.z))-expected))
			max_turn=maxf(max_turn,absf(angle-old_angle))
		previous=at
		old_angle=angle
	check(ground_samples>225 and supported==ground_samples and support_error<.035,"all %d grounded route samples have physical support; max height error %.5fm"%[ground_samples,support_error])
	check(travel_error<.025,"curved route preserves chart travel distance within %.5fm per half second"%travel_error)
	check(max_turn<.25,"heading changes continuously; maximum %.4f rad per half second"%max_turn)
	var blocked := 0
	var enemy_blocked := 0
	var enemy_samples := 0
	var min_height := 1.
	var max_height := 0.
	var penetration := 0.
	for i in range(1,240):
		var ms := i*500.
		sample(ms)
		if terrain.jump_phase_at(ms)<0.:
			for side: String in ["L","R"]:
				var sole := _passage.hero.lowest_sole(side)
				var support := space.intersect_ray(PhysicsRayQueryParameters3D.create(sole+Vector3.UP*.6,sole-Vector3.UP*.6,CampaignPassage.GROUND))
				if not support.is_empty(): penetration=maxf(penetration,support["position"].y-sole.y)
		for height: float in [.20,1.10,1.60]:
			var target := _passage.hero.position+Vector3.UP*height
			var obstacle := visible_obstacle(target,space)
			if not obstacle.is_empty():
				blocked+=1
				print("OCCLUDED ",ms," height=",height," ",(obstacle["collider"] as Node).get_parent().name)
		for actor: CampaignActor in _passage.opponents.values():
			var chest := actor.position+Vector3.UP*1.10
			var pixel := _passage.lens.unproject_position(chest)/Vector2(_passage.world.size)
			if actor.visible and Rect2(.04,.08,.92,.84).has_point(pixel):
				enemy_samples+=1
				var obstacle := visible_obstacle(chest,space)
				if not obstacle.is_empty():
					enemy_blocked+=1
					print("ENEMY_OCCLUDED ",ms," ",(obstacle["collider"] as Node).get_parent().name)
		var projected_height := absf(_passage.lens.unproject_position(_passage.hero.position+Vector3.UP*1.7).y-_passage.lens.unproject_position(_passage.hero.position).y)/_passage.world.size.x*16./9.
		min_height=minf(min_height,projected_height)
		max_height=maxf(max_height,projected_height)
	check(blocked==0,"717 screen rays keep the hero's feet, chest and head clear of visible solid scenery")
	check(enemy_samples>200 and enemy_blocked==0,"%d visible enemy chest rays remain clear"%enemy_samples)
	check(min_height>.20 and max_height<.36,"standing character scale in 16:9 stays readable: %.3f to %.3f frame height"%[min_height,max_height])
	check(penetration<.015,"actual animated shoe vertices stay above the floor; worst penetration %.5fm"%penetration)
	for ms: float in MOMENTS:
		_reset_notes(ms-1000.)
		sample(ms)
		await get_tree().process_frame
		sample(ms)
		var screen := _passage.project_actor(path_follow.position)
		check(Rect2(.12,.30,.38,.57).has_point(screen/get_viewport_rect().size),"hero remains framed at %dms: %s"%[int(ms),screen])
		check(_passage.hero.visible and not player.visible and not terrain.visible,"same 3D cast and scenery persist at %dms"%int(ms))
		if "--shots" in OS.get_cmdline_user_args():
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OS.get_environment("NIGHT_CAPTURE")+"/night_%06d.png"%int(ms))
	# Projection continuity at original 2D/3D boundaries, using the same moving route.
	var jump := 0.
	for boundary: float in [24000.,30000.,34000.,40000.,64000.,72000.,96000.,102000.,106000.,112000.]:
		sample(boundary-1.)
		var before := _passage.project_actor(path_follow.position)
		sample(boundary+1.)
		jump=maxf(jump,before.distance_to(_passage.project_actor(path_follow.position)))
	check(jump<2.,"no camera or foot projection discontinuity at ten turn boundaries: %.4fpx"%jump)
	print("NIGHT_SPACE_DONE failures=",faults)
	get_tree().quit(1 if faults else 0)

func visible_obstacle(target: Vector3,space: PhysicsDirectSpaceState3D) -> Dictionary:
	var pixel := _passage.lens.unproject_position(target)
	var direction := _passage.lens.project_ray_normal(pixel)
	var origin: Vector3 = _passage.interior_cut.intersects_ray(_passage.lens.project_ray_origin(pixel),direction)
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(origin+direction*.01,target,8))
