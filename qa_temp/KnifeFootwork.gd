extends GameStage

var faults := 0

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: faults+=1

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

func run() -> void:
	var actor := CampaignActor.new()
	_passage.world.add_child(actor)
	actor.build("knife")
	actor.cloth.pigments.clear()
	actor.cloth.hems.clear()
	var count := 0
	var sliding := 0.
	var penetration := 0.
	var discontinuity := 0.
	var support_frames := 0
	var reach_error := 0.
	var reach_at := ""
	var hip_jump := 0.
	for note: NoteObject in _note_nodes.values():
		var data := note.note_data
		if data["type"] not in ["hold","slash","frenzy"] or float(terrain._span_at(float(data["time_ms"]))["lift"])!=0.: continue
		var contact := float(data["time_ms"])
		var ending := float(data["sub_hits"][-1]["time_ms"]) if data["type"]=="slash" else contact+float(data["duration_ms"])
		var previous: Array[Vector3]=[]
		var previous_toes: Array[Vector3]=[]
		var old_phase := Vector2(-1,-1)
		var previous_hip := Vector3.ZERO
		for tick in range(int(contact-500.),int(ending+650.),4):
			var ms := float(tick)
			actor.transform=_passage.knife_track(ms,note,ms)
			actor.retreat_steps(ms,contact-200.,500.,func(t: float) -> Transform3D: return _passage.knife_track(t,note,ms))
			actor.enemy_pose(ms,note)
			if not previous.is_empty(): hip_jump=maxf(hip_jump,actor.rig["Pelvis"].global_position.distance_to(previous_hip))
			previous_hip=actor.rig["Pelvis"].global_position
			var now: Array[Vector3]=[]
			var toes: Array[Vector3]=[]
			for i in 2:
				var side := "L" if i==0 else "R"
				var foot := actor.rig["Ankle"+side].global_position
				var toe := actor.rig["Shoe"+side].to_global(actor.boots[side][0])
				toes.append(toe)
				var phase := fposmod((ms-contact+200.)/500.-(.42 if i==0 else 0.),1.)
				var target := actor.to_global(actor.retreat_feet[i])
				if foot.distance_to(target)>reach_error:
					reach_error=foot.distance_to(target)
					reach_at="note %d time %.1f side %s target %s"%[int(data["id"]),ms,side,actor.retreat_feet[i]]
				now.append(foot)
				if not previous.is_empty():
					discontinuity=maxf(discontinuity,foot.distance_to(previous[i]))
					if phase<.32 and old_phase[i]<.32 and phase>old_phase[i]:
						sliding=maxf(sliding,maxf(foot.distance_to(previous[i]),toe.distance_to(previous_toes[i])))
						support_frames+=1
				old_phase[i]=phase
				penetration=maxf(penetration,actor.position.y-actor.lowest_sole(side).y)
			previous=now
			previous_toes=toes
		# Rebuilding at an earlier time must be identical, including cloth controls.
		var capture_ms := contact+325.
		var poses: Array[Transform3D]=[]
		for ms: float in [capture_ms,ending+600.,capture_ms]:
			actor.transform=_passage.knife_track(ms,note,ms)
			actor.retreat_steps(ms,contact-200.,500.,func(t: float) -> Transform3D: return _passage.knife_track(t,note,ms))
			actor.enemy_pose(ms,note)
			poses.append(actor.rig["AnkleL"].global_transform)
		check(poses[0].is_equal_approx(poses[2]),"seek rebuilds identical retreat pose for note %d"%int(data["id"]))
		if data["type"]=="slash":
			var second := float(data["sub_hits"][1]["time_ms"])
			actor.enemy_pose(second,note)
			var sword := actor.rig["SwordGrip"].global_transform
			data["type"]="frenzy"
			actor.enemy_pose(second,note)
			check(sword.is_equal_approx(actor.rig["SwordGrip"].global_transform),"Fever preserves the second cut of note %d"%int(data["id"]))
			var last_pulse := float(data["frenzy_end_ms"])
			var near_end := _passage.knife_track(last_pulse-100.,note,last_pulse-100.)
			var at_end := _passage.knife_track(last_pulse,note,last_pulse)
			check(at_end.origin.distance_to(near_end.origin)>.10,"Fever retreat reaches its final playable pulse for note %d"%int(data["id"]))
			data["type"]="slash"
		count+=1
	check(count>0,"sampled %d ground combinations at 250 Hz"%count)
	check(support_frames>100 and sliding<.001,"%d planted samples; worst world slip %.6fm per 4ms"%[support_frames,sliding])
	check(reach_error<.003,"ankle targets are reachable; worst error %.6fm %s"%[reach_error,reach_at])
	check(penetration<.015,"retreat soles stay above route plane; penetration %.6fm"%penetration)
	check(discontinuity<.06,"starting, retreating and stopping remain continuous; %.6fm per 4ms"%discontinuity)
	check(hip_jump<.04,"weight transfer has no pelvis snap; %.6fm per 4ms"%hip_jump)
	# Successful final cuts clear the running lane while the defeated body is visible.
	var clearance := INF
	var defeated := 0
	for note: NoteObject in _note_nodes.values():
		var data := note.note_data
		if data["type"] not in ["note","hold","slash","frenzy"] or float(terrain._span_at(float(data["time_ms"]))["lift"])!=0.: continue
		var state: String=data["state"]
		data["state"]="completed"
		note._grade="perfect"
		note.feedback_ms=float(data["time_ms"])+float(data["duration_ms"])
		if data["type"]=="slash": note.feedback_ms=float(data["sub_hits"][-1]["time_ms"])
		if data["type"]=="frenzy": note.feedback_ms=float(data["frenzy_end_ms"])
		for age in range(0,461,10):
			var ms := note.feedback_ms+age
			var enemy := _passage.knife_track(ms,note,ms).origin
			var runner := _passage.point(terrain.curve.sample_baked(terrain.sample_distance(ms)))
			clearance=minf(clearance,enemy.distance_to(runner))
		data["state"]=state
		defeated+=1
	check(defeated>10 and clearance>.65,"%d defeated ground enemies clear the running lane for 460ms; minimum %.3fm"%[defeated,clearance])
	print("KNIFE_FOOTWORK_DONE failures=",faults)
	get_tree().quit(1 if faults else 0)
