extends GameStage

var faults := 0

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: faults+=1

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name")=="符拍 (Fupai)":
		get_tree().quit(2)
		return
	GameManager.chapter=5
	GameManager.current_chart_path=Campaign.path_for(5)
	super()
	Conductor.stop_song()
	set_process(false)
	Conductor.set_process(false)
	judge_engine.set_process(false)
	await get_tree().physics_frame
	inspect.call_deferred()

func inspect() -> void:
	var cast := _passage.mounted
	var horse := cast.horse
	var rider := cast.rider
	var skin := horse.rig["Legs"] as MeshInstance3D
	var vertices: PackedVector3Array=skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var skeleton := horse.leg_skin.skeleton
	for leg: String in CampaignRider.LEGS:
		var gaps := PackedFloat32Array()
		for joint: String in [leg,leg+"Shin",leg+"Hoof"]:
			var bone := skeleton.find_bone("Cloth"+joint)
			var joint_center := skin.to_local(skeleton.to_global(skeleton.get_bone_global_rest(bone).origin))
			var gap := INF
			for vertex in vertices:
				gap=minf(gap,vertex.distance_to(joint_center))
			gaps.append(gap)
		check(gaps[0]<.18 and gaps[1]<.095 and gaps[2]<.075,"%s leg mesh fits shoulder/hip, knee and hoof: %.3f / %.3f / %.3f m"%[leg,gaps[0],gaps[1],gaps[2]])
	var drift := 0.
	var max_gap := 0.
	var swing_peak := 0.
	var planted := 0
	var knee_forward := INF
	var eye_forward := 1.
	var iron_gap := 0.
	var last_tip := Vector3.ZERO
	var max_tip := 0.
	var tip_ms := 0.
	var period := Conductor.get_ms_per_beat()
	var present := true
	var flat := 0
	var deep := 0
	var boot_clearance := INF
	var size := get_viewport_rect().size
	for tick in range(60000,117501,250):
		var foot := terrain.curve.sample_baked(terrain.sample_distance(tick))
		var rect := Rect2(foot-Vector2(size.x*_get_camera_anchor_x(tick),size.y*.65),size)
		_passage.set_time(tick,rect,foot)
		present=present and cast.visible and (cast.paper.visible or (rider.visible and horse.visible))
		if _passage.coverage==0.: flat+=1
		if _passage.coverage==1.: deep+=1
		for leg: String in ["L","R"]:
			boot_clearance=minf(boot_clearance,absf(rider.to_local(rider.rig["Ankle"+leg].global_position).x))
	check(present and flat>0 and deep>0,"boss remains in the fight through every rest and camera change: %d side, %d full depth samples"%[flat,deep])
	check(boot_clearance>.41,"both boots stay outside the saddle: %.3f m from center"%boot_clearance)
	for frame in 385:
		var ms := 115500.+frame*1000./120.
		cast.pose(ms)
		if not cast.visible:
			faults+=1
			break
		var actual := rider.rig["Pelvis"].global_position-horse.global_basis.y*CampaignRider.SEATED_HIP_HEIGHT
		var seat := horse.rig["HorseBody"].to_global(Vector3(0,.395,.06))
		max_gap=maxf(max_gap,actual.distance_to(seat))
		eye_forward=minf(eye_forward,rider.rig["Head"].global_basis.z.dot(horse.global_basis.z))
		for s: String in ["L","R"]:
			var ankle:=rider.rig["Ankle"+s]
			var knee:=rider.rig["Shin"+s]
			knee_forward=minf(knee_forward,rider.to_local(ankle.global_position).z-rider.to_local(knee.global_position).z)
			iron_gap=maxf(iron_gap,rider.rig["Stirrup"+s].global_position.distance_to(ankle.global_position))
		for i in 4:
			var p := fposmod(ms/period-CampaignRider.OFFSETS[i],1.)
			var leg: String=CampaignRider.LEGS[i]
			var hoof := horse.rig[leg+"Hoof"].global_position
			var mid := ms+(CampaignRider.STANCE*.5-p)*period
			var mark := cast.hoof_mark(mid,horse.rig[leg].position)
			if p<=CampaignRider.STANCE:
				planted+=1
				drift=maxf(drift,hoof.distance_to(mark))
			else:
				var swing := (p-CampaignRider.STANCE)/(1.-CampaignRider.STANCE)
				var ground := mark.lerp(cast.hoof_mark(mid+period,horse.rig[leg].position),smoothstep(0.,1.,swing))
				swing_peak=maxf(swing_peak,hoof.y-ground.y)
		var tip := rider.rig["SwordGrip"].to_global(Vector3(0,0,-.92))
		if frame and tip.distance_to(last_tip)>max_tip:
			max_tip=tip.distance_to(last_tip)
			tip_ms=ms
		last_tip=tip
	check(planted>550 and drift<.012,"trot stance samples %d, worst hoof displacement %.5f m"%[planted,drift])
	check(swing_peak>.085 and swing_peak<.155,"swing clearance %.4f m"%swing_peak)
	check(max_gap<.018,"maximum seat contact drift %.5f m through four accents"%max_gap)
	check(knee_forward>.14 and iron_gap<.002,"rider knees lead heels by %.3f m or more; stirrup slip %.5f m"%[knee_forward,iron_gap])
	check(eye_forward>.70,"helmet and eyes follow the ride through every strike, forward dot %.3f"%eye_forward)
	check(max_tip<.30,"peak blade tip travel per 1/120 s %.4f m at %.1f ms"%[max_tip,tip_ms])
	var last := cast.marks[-1]
	last._grade="perfect"
	last.feedback_ms=float(last.note_data["time_ms"])
	last.note_data["state"]="completed"
	cast.pose(last.feedback_ms+CampaignRider.FALL_REST_MS+70.)
	var resting := rider.rig["Pelvis"].global_position
	var escaping := horse.global_position
	cast.pose(last.feedback_ms+CampaignRider.FALL_REST_MS+460.)
	check(rider.rig["Pelvis"].global_position.distance_to(resting)<.005 and horse.global_position.distance_to(escaping)>.90,
		"unseated officer stays on the bridge while the horse leaves")
	check(rider.visible and float(rider.pigment.get_shader_parameter("dissolve"))<.01,"grounded officer stays visible")
	print("HARBOUR_MOTION_DONE failures=",faults)
	get_tree().quit(faults)
