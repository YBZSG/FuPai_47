extends GameStage

var faults := 0

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: faults+=1

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name")=="符拍 (Fupai)":
		get_tree().quit(2)
		return
	GameManager.chapter=1
	GameManager.current_chart_path=Campaign.path_for(1)
	super()
	set_process(false)
	Conductor.set_process(false)
	judge_engine.set_process(false)
	for part: MeshInstance3D in _passage.world.find_children("*","MeshInstance3D",true,false):
		var kind := str(part.name).get_slice("__",1)
		if kind in ["Wood","DarkWood","Roof","Wall","Stone"]:
			part.create_trimesh_collision()
			var obstacle := part.get_child(part.get_child_count()-1) as StaticBody3D
			obstacle.collision_layer=8
			obstacle.collision_mask=0
	await get_tree().physics_frame
	await get_tree().physics_frame
	run.call_deferred()

func run() -> void:
	var space := _passage.world.find_world_3d().direct_space_state
	for ms: float in [16500.,17500.,19150.,20500.,23000.,27500.,31000.,32000.,32500.,33000.,35000.,38500.]:
		Conductor.song_time_ms=ms
		camera.position=Vector2(terrain.curve.sample_baked(terrain.sample_distance(ms)).x+get_viewport_rect().size.x*(.5-_get_camera_anchor_x(ms)),terrain.ground_at(ms)-get_viewport_rect().size.y*.15)
		camera.reset_smoothing()
		super._process(1./60.)
		var root := _passage.hero.position
		var floor := space.intersect_ray(PhysicsRayQueryParameters3D.create(root+Vector3.UP*.25,root-Vector3.UP*.30,CampaignPassage.GROUND))
		check(not floor.is_empty(),"bridge or yard supports hero at %dms"%int(ms))
		var head := _passage.hero.rig["Head"].global_position+Vector3.UP*.15
		var obstacle := space.intersect_ray(PhysicsRayQueryParameters3D.create(_passage.lens.global_position,head,8))
		check(obstacle.is_empty(),"near scenery leaves hero silhouette visible at %dms %s"%[int(ms),str(obstacle.get("position",""))])
	print("BRIDGE_SPACE_DONE failures=",faults)
	get_tree().quit(1 if faults else 0)
