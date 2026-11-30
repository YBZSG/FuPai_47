extends Node
var failures := 0
func check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		push_error(label)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	var model := ChartMotionPath.new([{"time_ms":0,"position":[0,750]},{"time_ms":5000,"position":[1500,300]},{"time_ms":10000,"position":[-400,300]},{"time_ms":120000,"position":[44000,800]}])
	var layout := JudgementLayout.new([175,-120])
	for ms: float in [0.0,2500.0,5000.0,7500.0,10000.0]:
		var performer := model.position_at(ms)+Vector2(20,30)
		check(layout.note_position(ms,ms,model.position_at,performer).distance_to(layout.target(performer)) < 0.001,"exact-time visual contact in arbitrary direction")
	check(layout.note_position(2000,1500,model.position_at,model.position_at(1500)).distance_to(layout.target(model.position_at(1500))) > 1,"approaching note precedes contact")
	for bad: Variant in [[],[0],"bad",["x",0],[0,INF]]: check(not JudgementLayout.validate(bad).is_empty(),"invalid target offset rejected")
	var roll := NoteRuntime.create({"id":10000,"type":"frenzy","time_ms":2000,"duration_ms":1200,"roll_offsets_ms":[0,200,400],"fever_max_taps":3})
	var lane := RhythmLane.new()
	add_child(lane)
	var roll_notes: Array[Dictionary] = [roll]
	lane.configure(roll_notes,model.position_at,[175,-120])
	lane.set_time(2200,model.position_at(2200))
	check(lane.position_for_time(2200).distance_to(lane.target_position()) < 0.01,"frenzy roll beat contact")
	await get_tree().process_frame
	lane.queue_free()
	var editor = load("res://scenes/editor/ChartEditor.tscn").instantiate()
	add_child(editor)
	await get_tree().process_frame
	editor._open_route()
	await get_tree().process_frame
	var canvas: RouteCanvas = editor.route_editor.canvas
	var hit := canvas.screen(canvas.model.position_at(canvas.cursor_ms)+canvas.hit_offset)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = hit
	canvas._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = hit+Vector2(120,-40)*canvas.scale_factor
	canvas._gui_input(motion)
	press.pressed = false
	press.position = motion.position
	canvas._gui_input(press)
	check(JudgementLayout.new(editor.document.data.get("hit_point_offset",[])).offset == Vector2(250,-170),"viewport drag updates document")
	editor._undo()
	check(JudgementLayout.new(editor.document.data.get("hit_point_offset",JudgementLayout.default_value())).offset == JudgementLayout.DEFAULT_OFFSET,"target drag undo")
	editor._redo()
	check(JudgementLayout.new(editor.document.data["hit_point_offset"]).offset == Vector2(250,-170),"target drag redo")
	check(ChartWriter.save(editor.document,"user://judgement-point-test.json")["errors"].is_empty(),"target save")
	check(JudgementLayout.new(ChartReader.read("user://judgement-point-test.json")["document"].data["hit_point_offset"]).offset == Vector2(250,-170),"target save reload")
	editor.queue_free()
	await get_tree().process_frame
	GameManager.editor_preview = true
	GameManager.current_chart_path = "user://judgement-point-test.json"
	var stage = load("res://scenes/gameplay/GameStage.tscn").instantiate()
	add_child(stage)
	await get_tree().process_frame
	stage.set_process(false)
	stage.judge_engine.set_process(false)
	for ms: float in [2000.0,32000.0,53000.0,65000.0,100000.0]:
		Conductor.song_time_ms = ms
		stage._process(0.016)
		check(stage._rhythm_lane.position_for_time(ms).distance_to(stage._rhythm_lane.target_position()) < 0.01,"real stage contact, including 3d compositor")
		check(stage._rhythm_lane.target_position().distance_to(stage.player.global_position+Vector2(250,-170)) < 0.01,"target follows performer")
	var first: Dictionary = stage.judge_engine.notes[0]
	var time := float(first["time_ms"])
	Conductor.song_time_ms = time-GameManager.get_good_window_ms()-1
	stage._process(0.016)
	stage.judge_engine._on_swipe_detected(-1,str(first["dir"]),false,Conductor.song_time_ms)
	check(first["state"] == "pending","early input outside timing window ignored")
	Conductor.song_time_ms = time
	stage._process(0.016)
	stage.judge_engine._on_swipe_detected(-1,str(first["dir"]),false,time)
	check(first["state"] == "completed" and stage.judge_engine.perfect_count == 1,"contact-time input gets Perfect")
	check(stage._rhythm_lane.last_result == "perfect","target feedback receives judgement")
	check(stage._note_nodes[int(first["id"])].suppress_rhythm_cues,"enemy visual is separate from rhythm lane")
	for note: Dictionary in stage.judge_engine.notes:
		var times: Array = [float(note["time_ms"])]
		if note["type"] == "slash":
			for sub: Dictionary in note["sub_hits"]: times.append(float(sub["time_ms"]))
		if note["type"] == "parry":
			for shot: Dictionary in note["volley"]: times.append(float(shot["time_ms"]))
		if note["type"] == "hold": times.append(float(note["time_ms"])+float(note["duration_ms"]))
		for ms: float in times:
			stage._rhythm_lane.set_time(ms,model.position_at(ms))
			check(stage._rhythm_lane.position_for_time(ms).distance_to(stage._rhythm_lane.target_position()) < 0.01,"sub-hit and hold-tail alignment")
	Conductor.stop_song()
	stage._sfx_player.stop()
	stage.queue_free()
	await get_tree().create_timer(0.4).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://judgement-point-test.json"))
	print("JUDGEMENT_POINT_TEST_FAILURES=",failures)
	get_tree().quit(failures)
