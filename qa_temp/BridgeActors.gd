extends Node3D

var actors: Array[CampaignActor] = []
var notes: Array[NoteObject] = []
var camera: Camera3D
var frame := 0
var faults := 0

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: faults+=1

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name")=="符拍 (Fupai)":
		get_tree().quit(2)
		return
	for form: String in ["thrower","pole"]:
		var actor := CampaignActor.new()
		add_child(actor)
		actor.build(form)
		actor.position.x=-.95 if form=="thrower" else .95
		actors.append(actor)
		notes.append(NoteObject.new())
	if "--check" in OS.get_cmdline_user_args():
		set_process(false)
		verify.call_deferred()
		return
	var env := WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("ded8c4")
	add_child(env)
	camera=Camera3D.new()
	add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=4.25
	camera.current=true
	var ground := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size=Vector2(30,30)
	ground.mesh=mesh
	var paper := StandardMaterial3D.new()
	paper.albedo_color=Color("ded8c4")
	paper.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ground.material_override=paper
	add_child(ground)
	for z in range(-3,4):
		var line := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size=Vector3(12,.002,.012)
		line.mesh=box
		line.position=Vector3(0,.001,z)
		var ink := paper.duplicate() as StandardMaterial3D
		ink.albedo_color=Color("b9b4a4")
		line.material_override=ink
		add_child(line)

func pose(ms: float,segment: int) -> void:
	for i in 2:
		var actor := actors[i]
		var note := notes[i]
		note.note_data={"id":0,"type":"parry" if i==0 else "note","time_ms":2400.,"dir":"right","state":"pending","volley":[{"time_ms":2875.},{"time_ms":3375.},{"time_ms":3875.}]}
		note.feedback_ms=-INF
		note._grade=""
		if segment==1:
			if i==0: note.note_data["time_ms"]=10000.;note.note_data["volley"]=[{"time_ms":10475.}]
			else: note.note_data["type"]="hold";note.note_data["state"]="active"
		if segment==2:
			note._grade="perfect"
			note.feedback_ms=2400.
		actor.enemy_pose(ms,note)

func _process(_delta: float) -> void:
	var segment := mini(frame/240,2)
	var ms := 1600.+(frame%240)*1000./60.
	pose(ms,segment)
	var angle := .10+.40*sin(float(frame)*.007)
	camera.position=Vector3(sin(angle)*7.,1.8,-cos(angle)*7.)
	camera.look_at(Vector3(0,.80,0))
	if frame in [32,40,48,54,66,78,150,310,530,550]:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("BRIDGE_CAPTURE")+"/frame_%03d.png"%frame)
	frame+=1
	if frame==720:
		for note: NoteObject in notes: note.free()
		print("BRIDGE_ACTORS_REVIEW 720 frames")
		get_tree().quit()

func verify() -> void:
	var grip_error := 0.
	var grip_at := ""
	var penetration := 0.
	var hand_jump := 0.
	var deepest_fold := 0.
	var throw_wrist_bend := 0.
	var free_elbow_drop := INF
	var foot_slip := 0.
	var old_hand := Vector3.INF
	var old_feet: Array[Vector3]=[]
	for tick in range(1500,4800,4):
		pose(float(tick),0)
		var hand := actors[0].rig["WristR"].global_position
		if old_hand.is_finite(): hand_jump=maxf(hand_jump,hand.distance_to(old_hand))
		old_hand=hand
		var feet: Array[Vector3]=[]
		for actor: CampaignActor in actors:
			for suffix: String in ["L","R"]:
				var elbow := actor.rig["Elbow"+suffix].global_position
				var upper := elbow-actor.rig["Shoulder"+suffix].global_position
				var lower := actor.rig["Wrist"+suffix].global_position-elbow
				deepest_fold=maxf(deepest_fold,rad_to_deg(upper.angle_to(lower)))
				if actor.form=="thrower":
					if suffix=="R": throw_wrist_bend=maxf(throw_wrist_bend,rad_to_deg(lower.angle_to(-actor.rig["WristR"].global_basis.y)))
					else: free_elbow_drop=minf(free_elbow_drop,-upper.y)
				penetration=maxf(penetration,actor.global_position.y-actor.lowest_sole(suffix).y)
				feet.append(actor.rig["Shoe"+suffix].to_global(actor.boots[suffix][0]))
				if actor.form=="pole":
					var staff := actor.rig["Pole"]
					var grip := staff.to_global(Vector3(0,0,.28 if suffix=="R" else -.28))
					var palm := actor.rig["Wrist"+suffix].to_global(Vector3(0,-.098,-.018))
					if grip.distance_to(palm)>grip_error:
						grip_error=grip.distance_to(palm)
						grip_at="%dms %s shoulder %s palm %s target %s"%[tick,suffix,actor.to_local(actor.rig["Shoulder"+suffix].global_position),actor.to_local(palm),actor.to_local(grip)]
		if not old_feet.is_empty():
			for i in feet.size(): foot_slip=maxf(foot_slip,feet[i].distance_to(old_feet[i]))
		old_feet=feet
	check(grip_error<.002,"both palms stay on pole: %.6fm %s"%[grip_error,grip_at])
	check(deepest_fold<150.,"loaded arms retain space between the wrist and shoulder during a volley or staff strike: %.1f degrees"%deepest_fold)
	check(throw_wrist_bend<32. and free_elbow_drop>.13,
		"throwing wrist stays aligned and the free elbow stays low: %.1f degrees, %.3f m"%[throw_wrist_bend,free_elbow_drop])
	var release_gap := 0.
	var thrower := actors[0]
	for beat: Dictionary in notes[0].note_data["volley"]:
		pose(float(beat["time_ms"])-NoteObject.ARROW_FLIGHT_MS,0)
		release_gap=maxf(release_gap,thrower.rig["StoneHeld"].global_position.distance_to(thrower.bridge_figure.stone_release_position()))
	check(release_gap<.008,"pebbles launch from the throwing hand: %.5f m"%release_gap)
	var rod := actors[1]
	var peak_bend := 0.
	var rear_elbow_clearance := INF
	for direction: String in ["left","right","up","down"]:
		for tick in range(1500,3100,5):
			rod.bridge_body(tick,tick-2400.,0.,0.,INF,0.,0.,0.,false,direction)
			var elbow := rod.rig["Torso"].to_local(rod.rig["ElbowR"].global_position)
			rear_elbow_clearance=minf(rear_elbow_clearance,elbow.x)
			for suffix: String in ["L","R"]:
				var wrist := rod.rig["Wrist"+suffix]
				var fore := wrist.global_position-rod.rig["Elbow"+suffix].global_position
				peak_bend=maxf(peak_bend,rad_to_deg(fore.angle_to(-wrist.global_basis.y)))
	check(peak_bend<55.,"neither wrist reverses during a directional pole strike: %.2f degrees"%peak_bend)
	check(rear_elbow_clearance>.10,"rear elbow stays outside the spine during a staff strike: %.3fm"%rear_elbow_clearance)
	check(penetration<.003,"soles remain above ground: %.6fm"%penetration)
	check(foot_slip<.001,"planted feet: %.6fm per 4ms"%foot_slip)
	check(hand_jump<.035,"three consecutive throws recover continuously: %.6fm per 4ms"%hand_jump)
	var pole := actors[1]
	var reach_error := 0.
	var support_slip := 0.
	var support_count := 0
	old_feet.clear()
	var previous_phase := Vector2(-1,-1)
	for tick in range(0,2500,4):
		var ms := float(tick)
		pole.transform=track(ms)
		pole.retreat_steps(ms,0.,500.,track)
		pole.bridge_body(ms,INF,1.,0.)
		var feet: Array[Vector3]=[]
		for i in 2:
			var suffix := "L" if i==0 else "R"
			var foot := pole.rig["Shoe"+suffix].to_global(pole.boots[suffix][0])
			feet.append(foot)
			var phase := fposmod(ms/500.-(.42 if i==0 else 0.),1.)
			if not old_feet.is_empty() and phase<.32 and previous_phase[i]<phase:
				support_count+=1
				support_slip=maxf(support_slip,foot.distance_to(old_feet[i]))
			previous_phase[i]=phase
			reach_error=maxf(reach_error,pole.rig["Ankle"+suffix].global_position.distance_to(pole.to_global(pole.retreat_feet[i])))
		old_feet=feet
	check(support_count>100 and support_slip<.001,"moving pole push %d support samples; slip %.6fm"%[support_count,support_slip])
	check(reach_error<.003,"moving pole push ankle reach %.6fm"%reach_error)
	print("BRIDGE_ACTORS_DONE failures=",faults)
	for note: NoteObject in notes: note.free()
	get_tree().quit(1 if faults else 0)

func track(ms: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY,Vector3(0,0,ms*.004))
