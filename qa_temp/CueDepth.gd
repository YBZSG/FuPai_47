extends GameStage

var faults := 0

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: faults+=1

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name")=="符拍 (Fupai)":
		get_tree().quit(2)
		return
	GameManager.chapter=int(OS.get_cmdline_user_args()[0])
	GameManager.current_chart_path=Campaign.path_for(GameManager.chapter)
	super()
	set_process(false)
	Conductor.set_process(false)
	judge_engine.set_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	run.call_deferred()

func sample(ms: float) -> void:
	Conductor.song_time_ms=ms
	for data: Dictionary in judge_engine.notes:
		var ending := float(data["time_ms"])+float(data["duration_ms"])
		if data["type"]=="slash": ending=float(data["sub_hits"][-1]["time_ms"])
		if data["type"]=="parry": ending=float(data["volley"][-1]["time_ms"])
		if ending<ms-180.: data["state"]="missed"
	camera.position=Vector2(terrain.curve.sample_baked(terrain.sample_distance(ms)).x+get_viewport_rect().size.x*(.5-_get_camera_anchor_x(ms)),terrain.ground_at(ms)-get_viewport_rect().size.y*.15)
	camera.reset_smoothing()
	super._process(1./60.)
	for note: NoteObject in _note_nodes.values(): note._process(0.)

func capture(ms: float, label: String) -> void:
	_reset_notes(ms-1800.)
	sample(ms)
	for frame in 8: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("DEPTH_CAPTURE")+"/chapter_%d_%s.png"%[GameManager.chapter+1,label])

func run() -> void:
	if GameManager.chapter==0:
		await capture(51500.,"溪中交锋")
		check(creek.mist_inks.size()==3,"creek uses three local mist volumes")
		check(creek.sun_washes.size()>6,"creek terrain and figures receive the shared sunlight")
		await capture(63500.,"溪岸转场")
	else:
		var chapter := GameManager.chapter
		var moments: Array[float] = [0.,33000.,51000.,35000.,51000.,116000.]
		sample(moments[chapter])
		var lens := _passage.lens
		var transform := lens.transform
		var near_point := lens.position-lens.basis.z*8.
		var far_point := lens.position-lens.basis.z*16.
		var near_size := _passage.cue_size(near_point)
		var far_size := _passage.cue_size(far_point)
		check(near_size>far_size*1.2,"equal world size projects smaller at greater depth %.3f > %.3f"%[near_size,far_size])
		check(_passage.cue_fade(near_size)>_passage.cue_fade(far_size),"distant cue ink is lighter")
		var near_before := lens.unproject_position(near_point)
		var far_before := lens.unproject_position(far_point)
		lens.position+=lens.basis.x*.05
		check(lens.unproject_position(near_point).distance_to(near_before)>lens.unproject_position(far_point).distance_to(far_before)*1.9,"camera translation produces stronger foreground parallax")
		lens.transform=transform
		var environment := (_passage.world.find_children("*","WorldEnvironment",true,false)[0] as WorldEnvironment).environment
		check(environment.volumetric_fog_enabled and environment.volumetric_fog_density==0.,"mist remains local without washing over the whole frame")
		var sun := _passage.world.find_children("*","DirectionalLight3D",true,false)[0] as DirectionalLight3D
		check((_passage.daylight_sky.get_shader_parameter("sun_direction") as Vector3).normalized().dot(sun.basis.z)>.999,"visible sun or moon matches actual light direction")
		var greatest_ratio := 0.
		var hold_moment := moments[chapter]
		var count := 0
		var valid := true
		for data: Dictionary in judge_engine.notes.duplicate(true):
			if data["type"]!="hold": continue
			var ms := float(data["time_ms"])-300.
			_reset_notes(ms-1800.)
			sample(ms)
			if not _passage.turning: continue
			var note: NoteObject=_note_nodes[int(data["id"])]
			valid=valid and note.projected_trail.size()==note.trail_scales.size() and note.trail_scales.size()==note.trail_opacities.size()
			valid=valid and absf(note.trail_scales[0]-note.cue_scale)<.001
			var ratio := maxf(note.trail_scales[0],note.trail_scales[-1])/minf(note.trail_scales[0],note.trail_scales[-1])
			if ratio>greatest_ratio:
				greatest_ratio=ratio
				hold_moment=ms
			count+=1
		if count>0: check(valid,"Hold endpoints and every brush sample use camera depth: %d holds"%count)
		else: print("INFO no Hold begins inside this chapter's current 3D passage")
		print("HOLD_FRAME chapter=",chapter+1," ms=",hold_moment," endpoint_size_ratio=",greatest_ratio)
		await capture(hold_moment,"判定纵深")
		await capture(moments[chapter],"空间光照")
		if chapter in [4,5]:
			var foundations: Dictionary[Vector3,bool] = {}
			for mesh: MeshInstance3D in _passage.world.find_children("*","MeshInstance3D",true,false):
				var label := str(mesh.name)
				if label.begins_with("OppositeBank_") or label.begins_with("FortApproach__"):
					mesh.create_trimesh_collision()
					(mesh.get_child(-1) as StaticBody3D).collision_layer=8
				if label.ends_with("__Stone") and (label.begins_with("WaterVillage_") or label.begins_with("BeaconRoof_") or label.begins_with("FortShore_")):
					var bounds := mesh.global_transform * mesh.get_aabb()
					for vertex: Vector3 in mesh.mesh.get_faces():
						var corner := mesh.to_global(vertex)
						if corner.y < bounds.position.y+.01:
							foundations[corner]=true
			await get_tree().physics_frame
			var supported := 0
			var space := _passage.world.find_world_3d().direct_space_state
			for base: Vector3 in foundations:
				# House plinths are 0.36 m deep and bed into the embankment.
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(base+Vector3.UP*.40,base-Vector3.UP*.04,8))
				if not hit.is_empty(): supported+=1
				else: print("UNSUPPORTED_BUILDING ",base)
			check(not foundations.is_empty() and supported==foundations.size(),"riverfront and distant houses are supported at their actual foundations: %d/%d"%[supported,foundations.size()])
			var continuous := true
			for ms: float in [_passage.entrance+1.,_passage.exit_ms-1.]:
				sample(ms)
				var at := _passage.hero.position+Vector3.UP*1.4
				continuous=continuous and absf(_passage.cue_size(at)-1.)<.001
			check(continuous,"2D and 3D cue sizes meet continuously at both transition edges")
			sample(_passage.exit_ms+650.)
			var restored := true
			for note: NoteObject in _note_nodes.values(): restored=restored and note.cue_scale==1. and note.cue_opacity==1. and not note.spatial_world
			check(restored,"return to 2D resets cue size and opacity")
		sample(0.)
		var target: NoteObject=_note_nodes.values()[0]
		_passage.update_note(target,0.)
		check(target.cue_scale==1. and target.cue_opacity==1.,"inactive 3D projection restores the flat cue contract")
	print("CUE_DEPTH_DONE chapter=",GameManager.chapter+1," failures=",faults)
	get_tree().quit(1 if faults else 0)
