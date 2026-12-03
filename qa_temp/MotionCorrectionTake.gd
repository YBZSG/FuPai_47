extends GameStage

var is_child := false
var detail := false
var cue: NoteObject
var frame := 0
var first_ms := 0.
var last_ms := 0.
var last_time := -INF

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	is_child=args.has("child")
	detail=args.has("detail")
	GameManager.chapter=5 if is_child else 1
	GameManager.current_chart_path=Campaign.path_for(GameManager.chapter)
	GameManager.practice_phrase=-1
	GameManager.endless=false
	super()
	Conductor.stop_song()
	Conductor.set_process(false)
	judge_engine.set_process(false)
	player.set_process(false)
	set_process(false)
	hud.hide()
	notes_layer.hide()
	for note: NoteObject in _note_nodes.values():
		note.hide()
		note.set_process(false)
		if float(note.note_data["time_ms"])==(117500. if is_child else 20000.): cue=note
	first_ms=116900. if is_child else 18780.
	last_ms=120100. if is_child else 20950.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if DisplayServer.get_name()=="headless":
		probe.call_deferred()
	else:
		for i in range(18,0,-1): sample(first_ms-i*1000./60.)
		set_process(true)

func sample(ms: float) -> void:
	Conductor.song_time_ms=ms
	path_follow.progress=terrain.sample_distance(ms)
	var foot := path_follow.position
	player.set_running_motion(ms,Conductor.get_ms_per_beat(),1.,terrain)
	if is_child and ms>=117500.:
		cue.note_data["state"]="completed"
		cue._grade="perfect"
		cue.feedback_ms=117500.
		if last_time<117500.: player.play_slash(cue.note_data["dir"])
	player._process(1./60.)
	var size := get_viewport_rect().size
	var ground := lerpf(terrain.ground_at(ms),terrain.ground_at(ms+1450.),.4)
	var center := Vector2(foot.x+size.x*(.5-_get_camera_anchor_x(ms)),ground-size.y*.15+terrain.canopy_camera_offset(ms))
	camera.global_position=center if not is_finite(last_time) or ms<last_time else camera.global_position.lerp(center,.15)
	last_time=ms
	camera.force_update_scroll()
	_passage.set_time(ms,Rect2(camera.get_screen_center_position()-size*.5,size),foot)
	cue.position=cue.route_point
	_passage.update_note(cue,ms)
	_passage.hero.finish_hero_pose(ms,player)
	if not detail: return
	var actor := subject()
	var focus := actor.global_position+Vector3.UP*(.58 if is_child else .99)
	var dir := actor.global_basis.orthonormalized()*Vector3(.87,.20,-.46) if is_child else actor.global_basis*Vector3(-.75,.17,-.66)
	var lens := _passage.lens
	lens.global_position=focus+dir*(3.45 if is_child else 3.62)
	lens.look_at(focus)
	lens.fov=36.
	_passage.mirror.fov=lens.fov
	var sight := -lens.basis.z
	_passage.mirror.position=Vector3(lens.position.x,-21.2-lens.position.y,lens.position.z)
	_passage.mirror.look_at(_passage.mirror.position+Vector3(sight.x,-sight.y,sight.z))

func subject() -> Node3D:
	if is_child: return _passage.porters[1]
	return _passage.opponents[int(_passage._cast_anchor(cue).note_data["id"])]

func _process(_delta: float) -> void:
	var ms := first_ms+frame*1000./60.
	if ms>last_ms:
		get_tree().quit()
		return
	sample(ms)
	if frame==0: print("MOTION_REVIEW_FRAME=",Engine.get_process_frames())
	frame+=1

func probe() -> void:
	var last_bones: Array[Quaternion] = []
	var max_step := Vector4.ZERO
	var jump_at := Vector4.ZERO
	var max_flex := Vector2.ZERO
	var max_wrist := Vector2.ZERO
	var min_elbow_drop := INF
	var max_knee := 0.
	var max_floor_penetration := 0.
	var world_penetration := 0.
	var ground_contact_frames := 0
	var step_drift := 0.
	var floor_seen := 0
	var previous_ankles := PackedVector3Array([Vector3.INF,Vector3.INF])
	var previous_gap := Vector2(INF,INF)
	var final_ankles := PackedVector3Array()
	var rest_drift := 0.
	var highest_swing := 0.
	for t in range(int(first_ms),int(last_ms)+1,4):
		sample(t)
		if is_child:
			var child := subject() as BridgePorter
			var vals := []
			for i in 2:
				var s := "L" if i==0 else "R"
				var hip := child.rig["Thigh"+s].global_position
				var knee := child.rig["Shin"+s].global_position
				var ankle := child.rig["Ankle"+s].global_position
				max_knee=maxf(max_knee,rad_to_deg((knee-hip).angle_to(ankle-knee)))
				var shoe := child.rig["Shoe"+s] as MeshInstance3D
				var vertices: PackedVector3Array=shoe.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var low := INF
				var space := _passage.world.find_world_3d().direct_space_state
				var support := space.intersect_ray(PhysicsRayQueryParameters3D.create(ankle+Vector3.UP*.25,ankle-Vector3.UP*.45,CampaignPassage.GROUND))
				var gap := INF
				for v: Vector3 in vertices:
					var world_at := shoe.to_global(v)
					low=minf(low,world_at.y)
					if not support.is_empty():
						gap=minf(gap,(world_at-support["position"]).dot(support["normal"]))
				var height := low-child.position.y
				max_floor_penetration=maxf(max_floor_penetration,-height)
				if is_finite(gap):
					floor_seen+=1
					world_penetration=maxf(world_penetration,-gap)
					highest_swing=maxf(highest_swing,gap)
					if absf(gap)<.011 and absf(previous_gap[i])<.011:
						ground_contact_frames+=1
						var delta := (ankle-previous_ankles[i]).slide(Vector3.UP)
						step_drift=maxf(step_drift,delta.length())
				previous_ankles[i]=ankle
				previous_gap[i]=gap
				vals.append(Vector2(ankle.y-child.position.y,height))
			if t>=119970:
				if final_ankles.is_empty(): final_ankles=previous_ankles.duplicate()
				for i in 2: rest_drift=maxf(rest_drift,final_ankles[i].distance_to(previous_ankles[i]))
			if (t-int(first_ms))%100==0:
				print("CHILD ",t," root=",child.global_position," L/R=",vals)
		else:
			var thrower := subject() as CampaignActor
			var sk := thrower.bridge_figure.skeleton
			var sample_bones: Array[Quaternion]=[]
			for i in 2:
				var s := "L" if i==0 else "R"
				var shoulder := thrower.rig["Shoulder"+s]
				var elbow := thrower.rig["Elbow"+s]
				var wrist := thrower.rig["Wrist"+s]
				var fore := wrist.global_position-elbow.global_position
				max_flex[i]=maxf(max_flex[i],rad_to_deg((elbow.global_position-shoulder.global_position).angle_to(fore)))
				max_wrist[i]=maxf(max_wrist[i],rad_to_deg(fore.angle_to(-wrist.global_basis.y)))
				if i==0: min_elbow_drop=minf(min_elbow_drop,shoulder.global_position.y-elbow.global_position.y)
				for part: String in ["UpperArmTwist.","ForearmTwist."]:
					var bone := sk.find_bone(part+s)
					sample_bones.append(sk.get_bone_pose_rotation(bone))
			if not last_bones.is_empty():
				for j in 4:
					var jump := rad_to_deg(sample_bones[j].angle_to(last_bones[j]))
					if jump>max_step[j]:
						max_step[j]=jump
						jump_at[j]=t
			last_bones=sample_bones
	if is_child:
		print("CHILD_MAX knee=",max_knee," shoe below root support=",max_floor_penetration)
		var child := subject() as BridgePorter
		var palm := child.offered_palm("R")
		var skeleton := _passage.hero.traveler.skeleton
		var hand := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("Middle3.L")).origin)
		print("CHILD_CONTACT ground samples=",floor_seen," supporting samples=",ground_contact_frames," worst ground overlap=",world_penetration," swing=",highest_swing," planar travel/4ms near ground=",step_drift,
			" stop drift=",rest_drift," clasp gap=",palm.distance_to(hand)," spacing=",child.position.distance_to(_passage.hero.position))
	else:
		print("ARM_MAX flex=",max_flex," wrist=",max_wrist," twist step/4ms=",max_step," at=",jump_at," left elbow below shoulder min=",min_elbow_drop)
		var thrower := subject() as CampaignActor
		var gap := 0.
		for i in cue.note_data["volley"].size():
			var beat: Dictionary=cue.note_data["volley"][i]
			sample(float(beat["time_ms"])-NoteObject.ARROW_FLIGHT_MS)
			var key := "%d_%d"%[int(cue.note_data["id"]),i]
			gap=maxf(gap,thrower.rig["StoneHeld"].global_position.distance_to(_passage.projectile_origins[key]))
		print("STONE_CONTACT release gap=",gap)
	get_tree().quit()
