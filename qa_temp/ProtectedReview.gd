extends Node

var dst: String
var stage: GameStage

func _ready() -> void:
	run.call_deferred()

func snap(name2: String, viewport: Viewport) -> void:
	for i in 2: await RenderingServer.frame_post_draw
	assert(viewport.get_texture().get_image().save_png(dst+"/"+name2+".png")==OK)

func zoom(tag: String, lens: Camera3D, world: SubViewport, pos: Vector3, direction: Vector3, height: float) -> void:
	var framing := lens.global_transform
	var proj := lens.projection
	var sz := lens.size
	var fov := lens.fov
	var limits := Vector2(lens.near,lens.far)
	var mode := world.render_target_update_mode
	lens.set_orthogonal(height,.08,135.)
	lens.global_position=pos+direction.normalized()*3.24
	lens.look_at(pos)
	world.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	await snap(tag,world)
	lens.projection=proj
	lens.size=sz
	lens.fov=fov
	lens.near=limits.x
	lens.far=limits.y
	lens.global_transform=framing
	world.render_target_update_mode=mode

func setup(stamp: float) -> void:
	stage._reset_notes(maxf(0.,stamp-1700.))
	stage._active_phrase=-1
	Conductor.seek_to(stamp)
	Conductor._audio_player.stream_paused=true
	var viewport := stage.get_viewport_rect().size
	stage.camera.position=Vector2(stage.terrain.curve.sample_baked(stage.terrain.sample_distance(stamp)).x+viewport.x*(.5-stage._get_camera_anchor_x(stamp)),stage.terrain.ground_at(stamp)-viewport.y*.15)
	stage.camera.reset_smoothing()

func step(ms: float, dt: float) -> void:
	Conductor.song_time_ms=ms
	stage._process(dt)
	stage.camera.force_update_scroll()

func nearest_stockade_actor(ms: float, guard: bool) -> CampaignActor:
	var nearest: CampaignActor
	var distance := INF
	for id: int in stage._passage.opponents:
		var actor: CampaignActor = stage._passage.opponents[id]
		if not actor.visible or actor.note_id != id or actor.stockade_guard != guard: continue
		var delta := absf(float(stage._note_nodes[id].note_data.time_ms)-ms)
		if delta < distance:
			nearest = actor
			distance = delta
	return nearest

func run() -> void:
	var argv:=OS.get_cmdline_user_args()
	dst=argv[0]
	var ch:=int(argv[1])
	GameManager.chapter=ch
	GameManager.current_chart_path=Campaign.path_for(ch)
	stage=preload("res://scenes/gameplay/GameStage.tscn").instantiate()
	add_child(stage)
	stage.set_process(false)
	Conductor.set_process(false)
	stage.judge_engine.set_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if ch==2:
		var p:=stage._passage
		setup(15700.)
		for i in range(291):
			var ms:=15700.+i*1000./60.
			step(ms,1./60.)
			if i in [168,180,186,198,216,252,258]:
				await snap("guard-"+str(roundi(ms)),get_viewport())
				var a:=nearest_stockade_actor(ms,true)
				assert(a != null, "No active stockade guard at %.0f ms" % ms)
				await zoom("guard-detail-"+str(roundi(ms)),p.lens,p.world,a.global_position+Vector3.UP*.83,a.global_basis*Vector3(-.65,.24,-1.),1.86)
				if i==186:
					await zoom("guard-head-"+str(roundi(ms)),p.lens,p.world,a.rig["Head"].global_position+Vector3.UP*.08,a.global_basis*Vector3(-.43,.13,-1.),.54)
		setup(83200.)
		for i in 49: step(83200.+i*1000./60.,1./60.)
		var chief:=nearest_stockade_actor(84000.,false)
		assert(chief != null, "No active chief at 84000 ms")
		await snap("chief-game-84000",get_viewport())
		await zoom("chief-detail-84000",p.lens,p.world,chief.global_position+Vector3.UP*.85,chief.global_basis*Vector3(-.65,.24,-1.),1.86)
		var elite:=stage._note_nodes[chief.note_id] as NoteObject
		print("RANK ",elite.note_data["enemy_type"]," ",chief.stockade_guard," ",elite.note_data["time_ms"])
	elif ch==0:
		var creek:=stage.creek
		var metrics: Dictionary={}
		var samples:=0
		for contact: float in creek.duel.contacts:
			setup(contact-680.)
			for i in range(82):
				var ms:=contact-680.+i*1000./60.
				step(ms,1./60.)
				samples+=1
				for panel: Dictionary in creek.cloth.patches:
					var positions: PackedVector3Array=panel.positions
					if positions.is_empty():continue
					var label:=str(panel.name)
					var depth:=0.
					for k: int in panel.free:
						for shape: Array in panel.step_capsules:
							var start: Vector3=shape[0]
							var axis: Vector3=shape[1]
							var near:=start+axis*clampf((positions[k]-start).dot(axis)*float(shape[2]),0.,1.)
							depth=maxf(depth,float(shape[3])-positions[k].distance_to(near))
					metrics[label]=maxf(float(metrics.get(label,0.)),depth)
				if i in [16,28,41,50,64]:
					var tag:=str(roundi(ms))
					await snap("creek-game-"+tag,get_viewport())
					await zoom("hero-"+tag,creek.camera,creek.view,creek.figure.global_position+Vector3.UP*.90,creek.camera.global_basis.z,1.92)
					await zoom("hermit-"+tag,creek.camera,creek.view,creek.duel.body.global_position+Vector3.UP*.90,creek.camera.global_basis.z,2.02)
		print("CREEK ",samples," ",JSON.stringify(metrics))
	else:
		var p:=stage._passage
		var porter:=p.porters[0] as BridgePorter
		setup(117000.)
		for i in 170:
			var ms:=117000.+i*1000./60.
			if i==30:
				stage.judge_engine._on_swipe_detected(1,str(stage._note_nodes[96].note_data["dir"]),false,117500.)
			step(ms,1./60.)
			if i in [12,26,47,76,109,136,158,168]:
				await snap("carrier-game-"+str(roundi(ms)),get_viewport())
				await zoom("carrier-"+str(roundi(ms)),p.lens,p.world,porter.global_position+Vector3.UP*.89,p.lens.global_basis.z,2.15)
				print("CARRIER ",ms," ",porter.position," opened ",p.bridge_open_ms)
	print("AUDIT DONE ",ch)
	get_tree().quit()
