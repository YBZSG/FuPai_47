extends Node
var failures := 0
func check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		push_error(label)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	var doc: ChartDocument = ChartReader.read("res://data/charts/valley.json")["document"]
	var points := RoutePreview.legacy_points(doc.data)
	check(ChartMotionPath.validate(points,120000).is_empty(),"legacy conversion validates")
	var terrain := RouteTerrain.new()
	terrain.ink_valley = true
	terrain.build(doc.data["route"],120000,func(ms: float) -> float: return RoutePreview.horizontal_at(doc.data["speed_segments"],ms))
	var converted := ChartMotionPath.new(points)
	for i in terrain.samples.size():
		check(converted.position_at(i*50.0).distance_to(terrain.samples[i]) <= 1.01,"legacy conversion within one pixel")
	terrain.free()
	var path: Array = [{"time_ms":0,"position":[0,750],"out":[1200,-240]},{"time_ms":16000,"position":[6000,500],"in":[-1200,120]},{"time_ms":120000,"position":[44000,800]}]
	var model := ChartMotionPath.new(path)
	check(model.position_at(0) == Vector2(0,750),"exact first point")
	check(model.position_at(16000) == Vector2(6000,500),"exact intermediate point")
	check(model.position_at(120000) == Vector2(44000,800),"exact last point")
	check(model.position_at(8000).y < 625,"Bezier handles affect curve")
	var fast := ChartMotionPath.new([{"time_ms":0,"position":[0,750],"out":[0,-300]},{"time_ms":1,"position":[10,750],"in":[0,-300]},{"time_ms":120000,"position":[44000,800]}])
	var baked := fast.bake_times(120000)
	check(baked.has(1.0) and baked.has(0.5),"sub-frame control points and curve subdivision")
	var data := doc.to_dict()
	data["motion_path"] = path
	check(ChartReader.parse(JSON.stringify(data))["errors"].is_empty(),"authored path reader")
	check(ChartWriter.save(ChartDocument.new(data),"user://motion-path-test.json")["errors"].is_empty(),"path save")
	var reloaded := ChartMotionPath.new(ChartReader.read("user://motion-path-test.json")["document"].data["motion_path"])
	for ms: float in [0.0,8000.0,16000.0,64000.0,120000.0]: check(reloaded.position_at(ms).distance_to(model.position_at(ms)) < 0.001,"path round trip")
	var invalid := path.duplicate(true)
	invalid[1]["time_ms"] = 0
	check(not ChartMotionPath.validate(invalid,120000).is_empty(),"duplicate path time rejected")
	invalid = path.duplicate(true)
	invalid[1]["position"][0] = -1
	check(ChartMotionPath.validate(invalid,120000).is_empty(),"backward trajectory accepted")
	invalid = path.duplicate(true)
	invalid[0]["out"] = [9000,0]
	check(ChartMotionPath.validate(invalid,120000).is_empty(),"turning Bezier handles accepted")
	var loop_path: Array = [{"time_ms":0,"position":[0,750]},{"time_ms":5000,"position":[1600,750]},{"time_ms":10000,"position":[1600,-100]},{"time_ms":15000,"position":[-400,-100]},{"time_ms":20000,"position":[-400,1000]},{"time_ms":120000,"position":[44000,800]}]
	check(ChartMotionPath.validate(loop_path,120000).is_empty(),"multidirectional path validates")
	var loop_model := ChartMotionPath.new(loop_path)
	var rig := PathCameraRig.new()
	rig.headroom_ratio = 0
	rig.configure(loop_model.position_at)
	var viewport_size := Vector2(1920,1080)
	check(rig.target_at(1000,viewport_size,0.3).x > loop_model.position_at(1000).x,"camera anticipates right")
	check(rig.target_at(6000,viewport_size,0.3).y < loop_model.position_at(6000).y,"camera anticipates up")
	check(rig.target_at(11000,viewport_size,0.3).x < loop_model.position_at(11000).x,"camera anticipates left")
	check(rig.target_at(16000,viewport_size,0.3).y > loop_model.position_at(16000).y,"camera anticipates down")
	rig.seek(18000,viewport_size,0.3)
	check(rig.follow(1000,viewport_size,0.3,0.016).distance_to(rig.target_at(1000,viewport_size,0.3)) < 0.01,"rewind resets camera")
	rig.free()
	var editor = load("res://scenes/editor/ChartEditor.tscn").instantiate()
	add_child(editor)
	await get_tree().process_frame
	editor._open_route()
	editor.route_editor._enable()
	check(editor.document.data.has("motion_path"),"editor enables authored route")
	var original: Array = editor.document.data["motion_path"].duplicate(true)
	editor.route_editor._move(1,"position",ChartMotionPath.vector(original[1]["position"])+Vector2(0,30))
	check(editor.document.data["motion_path"][1]["position"][1] == roundf(float(original[1]["position"][1])+30),"editor route move")
	editor._undo()
	check(ChartMotionPath.vector(editor.document.data["motion_path"][1]["position"]).distance_to(ChartMotionPath.vector(original[1]["position"])) < 0.001,"route undo")
	editor._redo()
	check(ChartMotionPath.vector(editor.document.data["motion_path"][1]["position"]).distance_to(ChartMotionPath.vector(original[1]["position"])) > 29,"route redo")
	editor._commit(data)
	editor.route_editor._select(1)
	editor.route_editor._handles()
	check(editor.document.data["motion_path"][1].has("out"),"editor curve handles")
	editor.route_editor._insert(8000,model.position_at(8000))
	check(editor.document.data["motion_path"].size() == 4,"editor inserts control point")
	editor.route_editor._select(1)
	editor.route_editor._delete()
	check(editor.document.data["motion_path"].size() == 3,"editor deletes control point")
	editor.queue_free()
	await get_tree().process_frame
	GameManager.editor_preview = true
	GameManager.current_chart_path = "user://motion-path-test.json"
	var stage = load("res://scenes/gameplay/GameStage.tscn").instantiate()
	add_child(stage)
	await get_tree().process_frame
	stage.set_process(false)
	stage.judge_engine.set_process(false)
	for ms: float in [1000.0,8000.0,16000.0,32000.0,118500.0,120000.0]:
		Conductor.song_time_ms = ms
		stage._process(0.016)
		check(stage.path_follow.position.distance_to(model.position_at(ms)) < 2.0,"player follows authored curve at %s" % ms)
	check(stage._note_nodes.size() == doc.notes.size(),"path editing preserves note count")
	var first: Dictionary = stage.judge_engine.notes[0]
	check(stage._note_nodes[int(first["id"])].route_point.distance_to(model.position_at(float(first["time_ms"]))) < 2.0,"notes project onto same route")
	Conductor.stop_song()
	stage.queue_free()
	await get_tree().process_frame
	data["motion_path"] = loop_path
	data["stage_profile"] = "generic"
	data["performance"]["events"] = []
	data["performance"]["clips"] = {}
	check(ChartWriter.save(ChartDocument.new(data),"user://motion-path-test.json")["errors"].is_empty(),"save reversing route")
	stage = load("res://scenes/gameplay/GameStage.tscn").instantiate()
	add_child(stage)
	await get_tree().process_frame
	stage.set_process(false)
	stage.judge_engine.set_process(false)
	for ms: float in [1000.0,6000.0,11000.0,16000.0,1000.0]:
		Conductor.song_time_ms = ms
		stage._process(0.016)
		check(stage.path_follow.position.distance_to(loop_model.position_at(ms)) < 2.0,"real player follows reversing and vertical route")
		var target: Vector2 = stage.camera_rig.target_at(ms,viewport_size,0.3)
		var current := loop_model.position_at(ms)
		if ms == 11000: check(target.x < current.x,"real camera targets forward on left segment")
		check(stage.camera.global_position.is_equal_approx(stage.camera_rig.center),"camera uses rig state")
	Conductor.stop_song()
	stage.queue_free()
	await get_tree().create_timer(0.4).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://motion-path-test.json"))
	print("MOTION_PATH_TEST_FAILURES=",failures)
	get_tree().quit(failures)
