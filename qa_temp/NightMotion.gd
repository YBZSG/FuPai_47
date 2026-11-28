extends GameStage

var faults := 0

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
	super._process(1./60.)

func run() -> void:
	_reset_notes(17000.)
	sample(18300.)
	var note: NoteObject=_note_nodes[17]
	var enemy := _passage.opponents[17]
	var departure := enemy.position
	var space := _passage.world.find_world_3d().direct_space_state
	var support := space.intersect_ray(PhysicsRayQueryParameters3D.create(departure+Vector3.UP*.20,departure-Vector3.UP*.20,CampaignPassage.GROUND))
	check(not support.is_empty(),"preparation is on the actual roof collision mesh")
	sample(18349.)
	check(enemy.position.distance_to(departure)<.001,"enemy remains planted before takeoff")
	var previous := enemy.position
	var biggest := 0.
	var highest := departure.y
	for i in range(40):
		sample(18350.+i*650./39.)
		biggest=maxf(biggest,previous.distance_to(enemy.position))
		highest=maxf(highest,enemy.position.y)
		previous=enemy.position
	check(biggest<.20,"takeoff has no frame jump greater than 20 cm: %.4f"%biggest)
	check(highest>departure.y+.20,"enemy leaves the roof instead of holding an airborne stand pose")
	check(enemy.position.distance_to(_passage.point(note.route_point+Vector2(112,0)))<.001,"the leap reaches the written musical contact")
	var closest := INF
	var farthest := 0.
	sample(32000.)
	var start_position := _passage.opponents[29].position
	for i in range(61):
		sample(32000.+i*1000./60.)
		var separation := _passage.opponents[29].position - _passage.hero.position
		var lead := separation.dot(_passage.forward_at(path_follow.position.x))
		closest = minf(closest, lead)
		farthest = maxf(farthest, lead)
	check(closest > .88 and farthest < 1.36 and _passage.opponents[29].position.distance_to(start_position) > 2., "three-hit opponent travels within striking distance around the bend")
	sample(35000.)
	note = _note_nodes[31]
	enemy = _passage.opponents[31]
	note.note_data["state"]="completed"
	note._grade="perfect"
	note.feedback_ms=35000.
	var landings := 0
	var penetration := 0.
	for i in range(59):
		sample(35016.+i*16.667)
		for side: String in ["L","R"]:
			var at := enemy.lowest_sole(side)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*2.,at-Vector3.UP*2.,CampaignPassage.GROUND))
			if not hit.is_empty():
				penetration=maxf(penetration,float(hit["position"].y)-at.y)
				if absf(float(hit["position"].y)-at.y)<.03: landings+=1
	check(landings>0 and penetration<.005,"struck enemy's shoe soles meet the gallery floor without penetration: %.5f"%penetration)
	note.note_data["state"]="missed"
	note._grade="miss"
	sample(35550.)
	support=space.intersect_ray(PhysicsRayQueryParameters3D.create(enemy.position+Vector3.UP*.2,enemy.position-Vector3.UP*.2,CampaignPassage.GROUND))
	check(not support.is_empty(),"missed enemy remains on the gallery floor")
	note.note_data["state"]="pending"
	note._grade=""
	note.feedback_ms=-INF
	sample(18300.)
	enemy = _passage.opponents[17]
	check(enemy.position.distance_to(departure)<.001,"practice rewind reconstructs the same departure")
	Conductor.is_paused=true
	var paused := enemy.transform
	sample(18500.)
	check(enemy.transform==paused,"paused music freezes the enemy trajectory")
	Conductor.is_paused=false
	sample(41000.)
	check(_passage.coverage > 0. and _passage.coverage < 1. and not _passage.turning and player.visible, "painted runner takes over in side view before the last ink clears")
	check(_passage.project_actor(path_follow.position).distance_to(path_follow.position-_passage.area.position)<.01,"side camera preserves the route's screen-space foot position")
	sample(42100.)
	check(not _passage.printing.visible and _passage.world.render_target_update_mode==SubViewport.UPDATE_DISABLED, "3D rendering stops after the wash returns to the painted road")
	print("NIGHT_MOTION_DONE failures=",faults)
	Conductor.stop_song()
	await get_tree().create_timer(.12).timeout
	get_tree().quit(1 if faults else 0)
