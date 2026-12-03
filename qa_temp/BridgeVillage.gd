extends GameStage

var faults := 0
const MOMENTS := [7500.,15900.,18500.,23500.,32000.,39500.,42100.,47500.,55500.,63500.,71500.,79500.,87500.,95500.,103500.,111500.,116500.]

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: faults+=1

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name")=="符拍 (Fupai)":
		get_tree().quit(2)
		return
	GameManager.chapter=1
	GameManager.current_chart_path=Campaign.path_for(1)
	if DisplayServer.get_name()=="headless":
		get_window().size=Vector2i(1280,720)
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
	check(supported==samples,"full village supports %d/%d planted route samples"%[supported,samples])
	var clear_frames := 0
	for i in range(481):
		var ms := minf(119650.,i*250.)
		sample(ms)
		var head := _passage.hero.rig["Head"].global_position+Vector3.UP*.15
		var obstacle := space.intersect_ray(PhysicsRayQueryParameters3D.create(_passage.lens.global_position,head,8))
		if obstacle.is_empty(): clear_frames+=1
		else: print("HEAD_OBSCURED ",ms," ",obstacle["collider"].get_parent().name)
	check(clear_frames==481,"full chapter head visibility %d/481 samples"%clear_frames)
	var framed := 0
	var encounters := 0
	var enemy_clear := 0
	for data: Dictionary in judge_engine.notes.duplicate(true):
		if data["type"]=="parry": continue
		var ms := float(data["time_ms"])-120.
		_reset_notes(ms-2000.)
		sample(ms)
		var actor: CampaignActor=_passage.opponents[int(data["id"])]
		var head := actor.rig["Head"].global_position+Vector3.UP*.15
		var pixel := _passage.lens.unproject_position(head)
		var uv := pixel/Vector2(_passage.world.size)
		var inside := Rect2(.025,.10,.95,.855).has_point(uv) and not _passage.lens.is_position_behind(head)
		encounters+=1
		if inside: framed+=1
		else: print("ENEMY_OUT_OF_FRAME ",data["id"]," ",ms," ",pixel)
		var blocked := space.intersect_ray(PhysicsRayQueryParameters3D.create(_passage.lens.global_position,head,8))
		if blocked.is_empty(): enemy_clear+=1
		else: print("ENEMY_OBSCURED ",data["id"]," ",ms," ",blocked["collider"].get_parent().name)
	check(framed==encounters,"incoming enemies remain inside the combat frame %d/%d"%[framed,encounters])
	check(enemy_clear==encounters,"incoming enemy heads clear of architecture %d/%d"%[enemy_clear,encounters])
	for ms: float in MOMENTS:
		_reset_notes(ms-2000.)
		sample(ms)
		var head := _passage.hero.rig["Head"].global_position+Vector3.UP*.15
		var obstruction := space.intersect_ray(PhysicsRayQueryParameters3D.create(_passage.lens.global_position,head,8))
		check(obstruction.is_empty(),"hero head visible at %dms %s"%[ms,str(obstruction.get("position",""))])
		if ms in [18500.,23500.,32000.,71500.,79500.,116500.]:
			check(_passage.cast_visible and _passage.printing.visible and not player.visible and not terrain.visible,"full-depth bridge or village at %dms"%ms)
		elif ms in [15900.,63500.,111500.]:
			check(_passage.printing.visible and terrain.visible,"both landscapes visible during the reveal at %dms"%ms)
		else:
			check(player.visible and terrain.visible and not _passage.printing.visible,"painted route between crossings at %dms"%ms)
		if "--shots" in OS.get_cmdline_user_args():
			for frame in 3: await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OS.get_environment("BRIDGE_CAPTURE")+"/village_%06d.png"%int(ms))
	var jump := 0.
	for boundary: float in [16000.,39900.,42000.,62000.,84000.,94000.,115000.]:
		sample(boundary-1.)
		var before := _passage.project_actor(path_follow.position)
		sample(boundary+1.)
		jump=maxf(jump,before.distance_to(_passage.project_actor(path_follow.position)))
	check(jump<2.,"same camera preserves foot projection across seven boundaries: %.4fpx"%jump)
	_reset_notes(117000.)
	sample(117400.)
	var waiting := _passage.porters[0].position
	var glance := _passage.porters[0].rig["Head"].quaternion
	var basket := _passage.porters[0].rig["BasketR"].quaternion
	sample(118550.)
	check(_passage.porters[0].position.distance_to(waiting)<.001 and glance.angle_to(_passage.porters[0].rig["Head"].quaternion)>.045 and basket.angle_to(_passage.porters[0].rig["BasketR"].quaternion)>.007,"waiting carrier looks across the bridge and balances the load with both feet planted")
	_reset_notes(117000.)
	sample(117400.)
	check(_passage.bridge_open_ms==INF,"grain carriers wait for the final successful strike")
	judge_engine._on_swipe_detected(1,str(_note_nodes[96].note_data["dir"]),false,117500.)
	sample(118900.)
	check(_passage.bridge_open_ms<INF and _passage.porters[0].position.x>waiting.x+.5,"final musical strike releases the grain carriers")
	var readable := true
	for ms: float in [119050.,119400.,119750.]:
		sample(ms)
		var size_px := Vector2(_passage.world.size)
		var hero_head := _passage.lens.unproject_position(_passage.hero.rig["CrownTop"].global_position)/size_px
		var hero_foot := _passage.lens.unproject_position(_passage.hero.position)/size_px
		var hero_height := hero_foot.y-hero_head.y
		if not Rect2(.08,.08,.84,.83).has_point(hero_head) or hero_height<=.15:
			print("TRAVELER_FRAME ",ms," crown ",hero_head," height ",hero_height)
			readable=false
		for carrier in _passage.porters:
			var head := carrier.rig["Head"].global_position
			var eye := _passage.lens.global_position
			var top := _passage.lens.unproject_position(head)/Vector2(_passage.world.size)
			var toe := _passage.lens.unproject_position(carrier.position)/Vector2(_passage.world.size)
			var frame := Rect2(.04,.08,.92,.84)
			var block := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,head,8))
			var height := toe.y-top.y
			if not (frame.has_point(top) and frame.has_point(toe) and height>.04 and height<hero_height*.62 and block.is_empty()):
				print("CARRIER_FRAME ",ms," head ",top," foot ",toe," obstacle ",block["collider"].get_parent().name if not block.is_empty() else "-")
				readable=false
	check(readable,"the traveler leads the bridge wide shot with smaller moving carriers behind")
	if "--shots" in OS.get_cmdline_user_args():
		sample(119400.)
		for frame in 3: await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("BRIDGE_CAPTURE")+"/village_119400.png")
	_reset_notes(117000.)
	sample(117400.)
	check(_passage.bridge_open_ms==INF and _passage.porters[0].position.distance_to(waiting)<.01,"rewinding restores the waiting village procession")
	print("BRIDGE_VILLAGE_DONE failures=",faults)
	var tree:=get_tree()
	Conductor.stop_song()
	for player_node: AudioStreamPlayer in find_children("*","AudioStreamPlayer",true,false):
		player_node.stop()
	tree.create_timer(.55).timeout.connect(tree.quit.bind(1 if faults else 0))
	tree.change_scene_to_node(Node.new())
