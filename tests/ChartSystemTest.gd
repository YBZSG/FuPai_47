extends Node

var failures := 0

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)

func _ready() -> void:
	call_deferred("run")

func run() -> void:
	for name: String in ["valley","bridge","stockade","lantern","watergate","beacons","demo_slice"]:
		var result := ChartReader.read("res://data/charts/%s.json" % name)
		check(result["errors"].is_empty(),"read "+name+str(result["errors"]))
		if not result.has("document"): continue
		var doc: ChartDocument = result["document"]
		var again := ChartReader.parse(ChartWriter.serialize(doc))
		check(again["errors"].is_empty(),"roundtrip "+name)
		check(ChartWriter.serialize(again["document"]) == ChartWriter.serialize(doc),"lossless "+name)
		var saved := ChartWriter.save(doc,"user://chart-test.json")
		check(saved["errors"].is_empty(),"save "+name+str(saved["errors"]))
		check(ChartReader.read("user://chart-test.json")["errors"].is_empty(),"reload "+name)
	var doc: ChartDocument = ChartReader.read("res://data/charts/valley.json")["document"]
	var a := NoteRuntime.create(doc.notes[0].to_dict())
	var b := NoteRuntime.create(doc.notes[0].to_dict())
	a["state"] = "completed"
	check(b["state"] == "pending" and not doc.notes[0].data.has("state"),"runtime isolation")
	check(not doc.notes[0].data.has("enemy_type"),"presentation separation")
	var legacy := doc.gameplay_data()
	legacy.erase("format_version")
	legacy.erase("performance")
	var upgraded := ChartReader.parse(JSON.stringify(legacy))
	check(upgraded["errors"].is_empty(),"legacy migration")
	check(upgraded["document"].presentation_for(doc.notes[0].data)["enemy_type"] == doc.presentation_for(doc.notes[0].data)["enemy_type"],"legacy enemy binding")
	var bad := doc.to_dict()
	bad["notes"].append(bad["notes"][0].duplicate(true))
	check(not ChartReader.parse(JSON.stringify(bad))["errors"].is_empty(),"duplicate IDs rejected")
	bad = doc.to_dict()
	bad["performance"]["events"].pop_back()
	check(not ChartReader.parse(JSON.stringify(bad))["errors"].is_empty(),"missing exit rejected")
	check(not ChartReader.parse("{")["errors"].is_empty(),"malformed JSON rejected")
	var timeline := PerformanceTimeline.new(doc.data["performance"])
	check(timeline.at(0).is_empty(),"2d before entry")
	check(timeline.at(50000)["clip_id"] == "creek_duel","3d active")
	check(timeline.at(81800).is_empty(),"exact 3d exit")
	check(timeline.at(50000)["clip_id"] == "creek_duel","3d rewind")
	var generic := doc.to_dict()
	generic["performance"] = {"note_bindings":{},"phrase_bindings":{},"clips":{"test":{"scene_path":"res://tests/fixtures/PerformanceClip.tscn","adapter":"animation","animation":"move","animation_player":"AnimationPlayer","segment":"测试移动"}},"events":[{"time_ms":0,"type":"enter_3d","clip_id":"test"},{"time_ms":2000,"type":"exit_3d","clip_id":"test"}]}
	var player := PerformancePlayer.new()
	add_child(player)
	player.configure(ChartDocument.new(generic))
	player.set_time(1000)
	check(player.active_id == "test" and player.animation != null,"generic 3d opens")
	check(is_equal_approx(player.animation.current_animation_position,1.0),"generic animation seek")
	player.set_time(2000)
	check(player.active_id == "" and player.animation == null,"generic 3d closes")
	player.set_time(500)
	check(is_equal_approx(player.animation.current_animation_position,0.5),"generic 3d rewind")
	player.queue_free()
	for value: Variant in [null,[],"bad",{"notes":[]}]:
		check(not ChartReader.parse(JSON.stringify(value))["errors"].is_empty(),"malformed root rejected")
	var corrupt := doc.to_dict()
	corrupt["performance"]["note_bindings"] = []
	check(not ChartReader.parse(JSON.stringify(corrupt))["errors"].is_empty(),"invalid binding container rejected")
	var editor = load("res://scenes/editor/ChartEditor.tscn").instantiate()
	add_child(editor)
	await get_tree().process_frame
	var original: int = editor.document.notes.size()
	editor._place(1250,"note")
	check(editor.document.notes.size() == original+1,"editor place")
	editor._move(editor.selected,false,1375)
	check(editor.document.notes[-1].data["time_ms"] == 1375,"editor move")
	editor._delete()
	check(editor.document.notes.size() == original,"editor delete")
	editor._undo()
	check(editor.document.notes.size() == original+1,"editor undo")
	editor._redo()
	check(editor.document.notes.size() == original,"editor redo")
	editor.phrase_choice.select(0)
	editor.enemy_field.text = "hermit"
	editor.portrait_field.text = "res://assets/art/traveler.png"
	editor._bind_phrase()
	check(editor.document.presentation_for(editor.document.notes[0].data)["enemy_type"] == "hermit","phrase enemy binding")
	check(editor.document.presentation_for(editor.document.notes[0].data).has("portrait_path"),"phrase portrait binding")
	editor._new_chart()
	editor._place(500,"hold")
	check(ChartReader.validate(editor.document.to_dict()).is_empty(),"new chart valid")
	editor.queue_free()
	await get_tree().process_frame
	var edited := doc.to_dict()
	edited["notes"].append({"id":9999,"type":"note","time_ms":1500,"dir":"left"})
	check(ChartWriter.save(ChartDocument.new(edited),"user://chart-render-test.json")["errors"].is_empty(),"save independently added note")
	GameManager.current_chart_path = "user://chart-render-test.json"
	GameManager.editor_preview = true
	var stage = load("res://scenes/gameplay/GameStage.tscn").instantiate()
	add_child(stage)
	await get_tree().process_frame
	stage.set_process(false)
	stage.judge_engine.set_process(false)
	check(stage._note_nodes.size() == stage.judge_engine.notes.size(),"one visual per note")
	check(stage._note_nodes.size() == doc.notes.size()+1,"normal stage reads chart")
	check(not stage.judge_engine.notes[0].has("enemy_type"),"judge isolated from presentation binding")
	Conductor.song_time_ms = 1500
	stage.judge_engine._on_swipe_detected(-1,"left",false,1500)
	var added: Dictionary = stage.judge_engine.notes[-1]
	check(added["state"] == "completed","added note receives player input")
	stage._note_nodes[9999].sync_runtime()
	check(stage._note_nodes[9999].note_data["state"] == "completed","view receives judgement state")
	for ms: float in [0.0,50000.0,65000.0,82000.0]:
		Conductor.song_time_ms = ms
		stage._process(0.016)
	stage._reset_notes(0)
	check(stage.judge_engine.notes[0]["state"] == "pending","retry resets state")
	Conductor.stop_song()
	stage._sfx_player.stop()
	stage.queue_free()
	await get_tree().process_frame
	await get_tree().create_timer(0.4).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://chart-test.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://chart-render-test.json"))
	print("CHART_TEST_FAILURES=",failures)
	await get_tree().process_frame
	get_tree().quit(failures)
