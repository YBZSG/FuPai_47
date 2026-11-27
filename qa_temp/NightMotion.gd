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
	_reset_notes(31000.)
	sample(34300.)
	var note: NoteObject=_note_nodes[31]
	var enemy := _passage.opponents[31]
	var departure := enemy.position
	var space := _passage.world.find_world_3d().direct_space_state
	var support := space.intersect_ray(PhysicsRayQueryParameters3D.create(departure+Vector3.UP*.20,departure-Vector3.UP*.20,CampaignPassage.GROUND))
	check(not support.is_empty(),"preparation is on the actual roof collision mesh")
	sample(34349.)
	check(enemy.position.distance_to(departure)<.001,"enemy remains planted before takeoff")
	var previous := enemy.position
	var biggest := 0.
	var highest := departure.y
	for i in range(40):
		sample(34350.+i*650./39.)
		biggest=maxf(biggest,previous.distance_to(enemy.position))
		highest=maxf(highest,enemy.position.y)
		previous=enemy.position
	check(biggest<.20,"takeoff has no frame jump greater than 20 cm: %.4f"%biggest)
	check(highest>departure.y+.20,"enemy leaves the roof instead of holding an airborne stand pose")
	check(enemy.position.distance_to(_passage.point(note.route_point+Vector2(112,0)))<.001,"the leap reaches the written musical contact")
	var worst := 0.
	for i in range(61):
		sample(32000.+i*1000./60.)
		worst=maxf(worst,absf(_passage.opponents[29].position.x-_passage.hero.position.x-1.12))
	check(worst<.002,"three-hit encounter travels with the hero, instead of suspending at the first beat")
	sample(35000.)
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
	check(landings>0 and penetration<.005,"struck enemy's shoe soles meet roof geometry without penetration: %.5f"%penetration)
	note.note_data["state"]="missed"
	note._grade="miss"
	sample(35550.)
	support=space.intersect_ray(PhysicsRayQueryParameters3D.create(enemy.position+Vector3.UP*.2,enemy.position-Vector3.UP*.2,CampaignPassage.GROUND))
	check(not support.is_empty(),"missed enemy recovers to a supported next roof")
	note.note_data["state"]="pending"
	note._grade=""
	note.feedback_ms=-INF
	sample(34300.)
	check(enemy.position.distance_to(departure)<.001,"practice rewind reconstructs the same departure")
	Conductor.is_paused=true
	var paused := enemy.transform
	sample(34500.)
	check(enemy.transform==paused,"paused music freezes the enemy trajectory")
	Conductor.is_paused=false
	sample(39400.)
	check(_passage.cast_visible and not _passage.turning and not player.visible,"side camera keeps the same 3D actor after its orbit")
	check(_passage.project_actor(path_follow.position).distance_to(path_follow.position-_passage.area.position)<.01,"side camera preserves the route's screen-space foot position")
	print("NIGHT_MOTION_DONE failures=",faults)
	get_tree().quit(1 if faults else 0)
