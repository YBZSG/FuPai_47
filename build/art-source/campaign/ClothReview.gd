extends Node3D

var hero := CampaignActor.new()
var player := Player.new()
var frame := 0
var camera := Camera3D.new()

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name") == "符拍 (Fupai)":
		get_tree().quit(2)
		return
	add_child(hero)
	hero.build("traveler")
	add_child(player)
	player.set_process(false)
	var environment := WorldEnvironment.new()
	var paper := Environment.new()
	paper.background_mode=Environment.BG_COLOR
	paper.background_color=Color("e6dfcc")
	paper.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	paper.ambient_light_color=Color("e6dfcc")
	paper.ambient_light_energy=.4
	environment.environment=paper
	add_child(environment)
	add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.6
	camera.position=Vector3(2.,1.6,-4.1)
	camera.look_at(Vector3(0,.82,0))
	camera.current=true
	var stage := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(200,200)
	stage.mesh=plane
	var ink := StandardMaterial3D.new()
	ink.albedo_color=Color("ddd5bf")
	stage.material_override=ink
	add_child(stage)
	var light := DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-55,-35,0)
	light.shadow_enabled=true
	light.light_color=Color("fff0d4")
	light.light_energy=.9
	add_child(light)

func _process(_delta: float) -> void:
	var ms := frame*1000./60.
	var phase := fposmod(float(frame)/40.,1.)
	player.run_drive=.25 if frame<120 else .8
	player.stride_phase=phase*4.
	if frame in [180,240,300,360]:
		player.prepare_cut(["right","left","up","down"][(frame-180)/60],200.)
	if frame>=180 and frame<374:
		var strike := (frame-180)%60
		if strike<12: player._ready_ms=(12-strike)*1000./60.
		if strike==12: player.play_slash(["right","left","up","down"][(frame-180)/60])
		if strike==13: player._ready_dir=""
	if frame==430: player.set_guard(true)
	if frame==490: player.set_guard(false)
	if frame>=540 and frame<660 and frame%12==0: player.play_frenzy()
	player._process(1./60.)
	player.footwork_phase=phase
	for side in 2:
		var p := fposmod(phase+side*.5,1.)
		player.run_feet[side]=(InkRun.sole(p,player.run_drive)*Vector2(.74,1.)).lerp(InkRun.advance_sole(p),player.footwork_weight)
	hero.hero_pose(ms,player)
	if frame in [124,134,144,154]:
		for suffix: String in ["L","R"]:
			var shoe := hero.rig["Shoe"+suffix] as MeshInstance3D
			var vertices: PackedVector3Array=shoe.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var lowest := INF
			for vertex: Vector3 in vertices: lowest=minf(lowest,shoe.to_global(vertex).y)
			print("SOLE ",frame," ",suffix," ",lowest)
	var angle := .5+smoothstep(60.,520.,float(frame))*2.2
	angle=lerpf(angle,1.05,smoothstep(500.,540.,float(frame)))
	camera.position=Vector3(sin(angle)*4.5,1.6,-cos(angle)*4.5)
	camera.look_at(Vector3(0,.82,0))
	frame+=1
	if frame==780:
		assert(player._ready_dir.is_empty() and player._cut_weight<.01 and player.footwork_weight==0.,"Review must finish in a recovered run, with no stale preparation")
		print("CLOTH_REVIEW 780 frames: walk, run, four cuts, guard, ten rapid cuts, recovery")
		get_tree().quit()
