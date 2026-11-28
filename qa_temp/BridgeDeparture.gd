extends GameStage

var faults := 0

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
	await get_tree().physics_frame
	await get_tree().physics_frame
	run.call_deferred()

func sample(ms: float) -> void:
	Conductor.song_time_ms=ms
	camera.position=Vector2(terrain.curve.sample_baked(terrain.sample_distance(ms)).x+get_viewport_rect().size.x*(.5-_get_camera_anchor_x(ms)),terrain.ground_at(ms)-get_viewport_rect().size.y*.15)
	camera.reset_smoothing()
	super._process(1./60.)

func run() -> void:
	var encounters := 0
	for id: int in _note_nodes.keys():
		var note: NoteObject=_note_nodes[id]
		var data := note.note_data
		var contact := float(data["time_ms"])
		if data["type"]!="note" or data["enemy_type"]!="archer_body" or contact<_passage.entrance or contact>_passage.exit_ms-650.: continue
		_reset_notes(contact-2000.)
		note=_note_nodes[id]
		note.note_data["state"]="completed"
		note.feedback_ms=contact
		note._grade="perfect"
		var minimum := INF
		var fade := 0.
		var continuous := true
		for age in range(0,621,20):
			sample(contact+age)
			var actor := _passage.opponents[id]
			var next := float(actor.pigment.get_shader_parameter("dissolve"))
			continuous=continuous and next>=fade
			fade=next
			if fade<.99: minimum=minf(minimum,actor.position.distance_to(_passage.hero.position))
		var ok := minimum>.70 and fade==1. and continuous
		print("PASS " if ok else "FAIL ","thrower %dms clears runner by %.4fm; monotonic ink exit=%s; final dissolve=%.3f"%[contact,minimum,str(continuous),fade])
		if not ok: faults+=1
		encounters+=1
	print("BRIDGE_DEPARTURE encounters=",encounters," failures=",faults)
	Conductor.stop_song()
	await get_tree().create_timer(.12).timeout
	get_tree().quit(1 if faults or encounters==0 else 0)
