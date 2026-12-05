extends Node

var passed := 0
var failures := 0
var capture := ""
var editor
var menu_entry := "路径编排器"

func check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else:
		failures += 1
		print("FAIL ", label)

func frames(count := 3) -> void:
	for i in count: await get_tree().process_frame

func button(parent: Node, caption: String) -> Button:
	for item: Button in parent.find_children("*","Button",true,false):
		if item.text == caption and item.is_visible_in_tree(): return item
	return null

func click(item: Control) -> void:
	var at := item.get_global_transform_with_canvas() * (item.size*.5)
	mouse(at, true)
	mouse(at, false)

func mouse(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	get_viewport().push_input(event, true)

func shot(file: String) -> void:
	if capture.is_empty(): return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(capture.path_join(file+".png"))

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name") == "符拍 (Fupai)":
		push_error("请在独立测试工程运行，测试需要写入样例存档。")
		get_tree().quit(2)
		return
	run.call_deferred()

func run() -> void:
	reparent(get_tree().root)
	capture = OS.get_environment("FUPAI_EDITOR_SHOTS")
	SaveManager.start_story()
	SaveManager.village_learned = true
	SaveManager.save_data()
	var save_before := FileAccess.get_file_as_bytes(SaveManager.SAVE_PATH)
	get_tree().change_scene_to_file("res://scenes/menu/MainMenu.tscn")
	await frames(10)
	var entry := button(get_tree().current_scene, menu_entry)
	check(entry != null, "menu entry")
	await shot("menu")
	click(entry)
	await SceneLoader.scene_revealed
	await frames(6)
	editor = get_tree().current_scene
	check(editor.route_editor.visible, "menu opens route workspace")
	for i in Campaign.IDS.size():
		var id: String = Campaign.IDS[i]
		var raw := Campaign.chart(Campaign.path_for(i))
		editor._load(Campaign.path_for(i))
		await frames()
		check(editor.chapter_choice.selected == i and editor.route_editor.chapter_choice.selected == i, id+" chapter selection")
		check(editor.document.data == raw, id+" lossless open")
		var temp := "user://qa-roundtrip.json"
		editor._save_to(temp)
		editor._load(temp)
		check(editor.document.data == raw, id+" save/reopen")
		var t: RouteTerrain = editor.route_editor.base_terrain
		var model: ChartMotionPath = editor.route_editor.canvas.model
		var max_error := 0.
		for j in t.samples.size():
			var expected := t.samples[j]
			if t.ink_valley and t.cue_at_song(t.sample_times[j]) >= Player.SALUTE_STOP_MS-Player.SALUTE_STEP_MS:
				expected = t.position_at_time(t.song_at_cue(Player.salute_motion_time(t.cue_at_song(t.sample_times[j]))))
			max_error = maxf(max_error, model.position_at(t.sample_times[j]).distance_to(expected))
		check(max_error <= 1.03, id+" terrain sample error %s"%max_error)
		var cn: Font = editor.route_editor.canvas.get_theme_default_font()
		var words: String = raw["rhythm_lesson"]["name"]+Campaign.TITLES[i]+"沿街寻粮路径编排器镜头取景判定点"
		for p: Dictionary in raw["phrases"]: words+=str(p["name"])
		var missing := ""
		for c in words:
			if not cn.has_char(c.unicode_at(0)): missing += c
		check(missing.is_empty(), id+" glyphs "+missing)
		if i == 1: await shot("route-bridge")
		var canvas: RouteCanvas = editor.route_editor.canvas
		if i == 2:
			click(button(editor,"生成路径控制点"))
			await frames()
			check(editor.document.data.has("motion_path"), "enable by click")
			var before: Array = editor.document.data["motion_path"].duplicate(true)
			var index := 3
			var pos: Vector2 = ChartMotionPath.vector(before[index]["position"])
			var press := canvas.get_global_transform_with_canvas() * canvas.screen(pos)
			var drag := Vector2(2.,-18.)
			mouse(press, true)
			var move := InputEventMouseMotion.new()
			move.position = press+drag
			move.relative = drag
			move.button_mask = MOUSE_BUTTON_MASK_LEFT
			get_viewport().push_input(move,true)
			mouse(press+drag,false)
			check(editor.document.data["motion_path"] != before, "drag real control point")
			click(button(editor, "撤销"))
			check(editor.document.data["motion_path"] == before, "undo drag")
			click(button(editor, "重做"))
			check(editor.document.data["motion_path"] != before, "redo drag")
			editor.route_editor._select(index)
			click(button(editor,"曲线手柄"))
			check(editor.document.data["motion_path"][index].has("out"), "editable Bezier")
			editor.route_editor._set_hit_offset(Vector2(167,-143))
			editor._save_to(temp)
			editor._load(temp)
			check(editor.document.data["hit_point_offset"] == [167.,-143.] and editor.document.data["notes"] == raw["notes"],"reopen edited route keeps combat")
			editor.route_editor._select(index)
			await frames()
			await shot("authored")
		if i==5:
			click(button(editor, "音符时间轴"))
			await frames()
			await shot("timeline")
			check(editor.status.text.contains("跨小节抢拍"),"timeline lesson")
			editor._route_seek(4000.)
			editor._toggle_audio()
			await get_tree().create_timer(.30).timeout
			check(Conductor.is_playing and Conductor._audio_player.stream.resource_path == raw["audio_path"] and editor.timeline.cursor_ms > 4000. and absf(editor.timeline.cursor_ms-Conductor.song_time_ms) < 40., "timeline follows actual campaign audio clock")
			editor._toggle_audio()
			var paused: float = editor.timeline.cursor_ms
			await frames()
			check(not Conductor.is_playing and editor.timeline.cursor_ms == paused, "pause keeps the audition on its beat")
			var n: Dictionary = raw["notes"][0]
			var at_x: float = 110.+n["time_ms"]*editor.timeline.pixels_per_second/1000.
			check(is_equal_approx(editor.timeline.snap_time(at_x),float(n["time_ms"])), "pickup snap")
			editor._open_route()
		var cursor: float = [57500., 8000., 18500., 32500., 70000., 118000.][i]
		editor._route_seek(cursor)
		var dirty: bool = editor._is_dirty()
		var hist: int = editor.history_index
		var view: Vector2 = canvas.origin
		var draft: Dictionary = editor.document.to_dict()
		var distance_ref: Vector2 = canvas.model.position_at(cursor)
		var path: String = editor.path_field.text
		click(button(editor,"从光标试玩"))
		await SceneLoader.scene_revealed
		await frames(3)
		var stage := get_tree().current_scene as GameStage
		check(stage.chapter_index == i and stage._chart_data["rhythm_lesson"] == raw["rhythm_lesson"], id+" real chapter")
		check(stage.story == null and stage._outro_id.is_empty() and stage.judge_engine.notes.size()>0,id+" preview bypasses cutscenes")
		check(is_equal_approx(GameManager.editor_session["start_ms"], Conductor.beat_grid.time_at(Conductor.beat_grid.beat_at(cursor)-4.)),id+" bar preroll")
		stage.set_process(false)
		stage.judge_engine.set_process(false)
		Conductor.set_process(false)
		Conductor.song_time_ms = cursor
		stage._process(1./60.)
		check(stage.path_follow.position.distance_to(distance_ref) < 2.1,id+" editor/play path %s"%stage.path_follow.position.distance_to(distance_ref))
		if i==0: check(stage.creek.duel.contacts.size()==3 and stage._accompaniment.grid == raw["performance_grid"],"three creek exchanges and recorded accents")
		if i in [2,3]:
			var count := 0
			for note: Dictionary in raw["notes"]:
				if note.get("duel_camera",false): count += 1
			check(count>0 and count==stage._passage.duel_phrases.size(),id+" directed camera windows")
		if i==2:
			check(stage.path_camera != null and stage._rhythm_lane.layout.offset==Vector2(167,-143),"authored rig and hit offset")
			check(stage._rhythm_lane.target_position().distance_to(stage._rhythm_lane.position_for_time(cursor)) < .01,"projected cue reaches target on beat")
		await frames()
		if stage._passage and stage._passage.printing.visible:
			var screen := stage._passage.printing.get_global_transform_with_canvas().origin
			check(screen.length()<3., id+" projected image covers window, origin "+str(screen))
		if i in [0,1,2,5]: await shot(id+"-play")
		stage._on_song_finished()
		check(stage.hud._modal_panel.visible and not stage.hud._casket.visible,id+" preview results")
		click(button(stage.hud,"返回编排器"))
		await SceneLoader.scene_revealed
		await frames(4)
		Conductor.set_process(true)
		editor = get_tree().current_scene
		check(editor.document.data == draft and editor.path_field.text == path and editor.history_index == hist,id+" restore editable history")
		check(editor.route_editor.message.text.contains("未保存") == dirty, id+" restored save indicator")
		check(editor.route_editor.visible and editor.timeline.cursor_ms==cursor and editor.route_editor.canvas.origin.is_equal_approx(view),id+" restore cursor and view")
		check(FileAccess.get_file_as_bytes(SaveManager.SAVE_PATH) == save_before and SaveManager.cleared==0 and SaveManager.reached.is_empty() and SaveManager.seen_cutscenes.is_empty(), id+" untouched story save")
		print("CHAPTER ",id," notes=",raw["notes"].size()," route_error=",max_error)
	var legacy := OS.get_environment("FUPAI_V2_CHART")
	if not legacy.is_empty():
		var result := ChartReader.read(legacy)
		check(result["errors"].is_empty(),"original GitHub v2 file opens")
		if result.has("document"):
			var doc: ChartDocument = result.document
			var invalid := doc.to_dict()
			invalid["performance"]["note_bindings"]["1"]["time_ms"] = 333.
			check(not ChartReader.validate(invalid).is_empty(), "cast edits cannot retime notes")
			var copy := ChartDocument.gameplay_data(doc.data)
			check(copy["notes"][0]["enemy_type"] == doc.data["performance"]["note_bindings"]["1"]["enemy_type"],"v2 binding reaches game")
			check(not doc.data["notes"][0].has("enemy_type") and doc.data["performance"]["events"].size()==2,"v2 stays authored")
			editor._load(legacy)
			editor._route_seek(57000.)
			editor._preview()
			await SceneLoader.scene_revealed
			await frames()
			var old_stage := get_tree().current_scene as GameStage
			check(old_stage.creek.duel.contacts.size() == 3 and old_stage._performance.timeline.at(57000.).get("clip_id") == "creek_duel", "original GitHub v2 plays with creek adapter")
			GameManager.return_home()
			await SceneLoader.scene_revealed
			editor = get_tree().current_scene
	await frames()
	editor._load(Campaign.path_for(1))
	editor.route_editor._set_hit_offset(Vector2(155,-145))
	click(button(editor, "保存"))
	check(editor.path_field.text == "user://charts/bridge.json" and not editor._is_dirty(), "Save writes an editable chapter copy")
	editor.route_editor._set_hit_offset(Vector2(222,-145))
	editor.route_editor.chapter_choice.item_selected.emit(2)
	check(editor.confirm.visible and editor.chapter_choice.selected==1, "dirty chapter switch requires a decision")
	editor.confirm.hide()
	check(editor.document.data["hit_point_offset"][0] == 222, "cancel retains the dirty document")
	editor.route_editor.chapter_choice.item_selected.emit(2)
	editor.confirm.confirmed.emit()
	editor.confirm.hide()
	check(editor.chapter_choice.selected == 2, "confirmed switch opens the chosen chapter")
	editor.route_editor.chapter_choice.item_selected.emit(1)
	check(editor.document.data["hit_point_offset"][0] == 155 and Campaign.chart(Campaign.path_for(1)).has("hit_point_offset")==false, "chapter selector reloads the saved copy and built-in remains original")
	editor._load("res://data/charts/demo_slice.json")
	var loop := [{"time_ms":0.,"position":[0.,750.]},{"time_ms":4000.,"position":[1450.,650.],"out":[0.,-320.]},{"time_ms":8000.,"position":[380.,400.],"in":[120.,-260.]},{"time_ms":float(editor.document.data["phrases"][-1]["end_ms"]),"position":[380.,1000.]}]
	var edited: Dictionary = editor.document.to_dict()
	edited["motion_path"] = loop
	editor._commit(edited)
	editor._preview()
	await SceneLoader.scene_revealed
	await frames()
	var loop_stage := get_tree().current_scene as GameStage
	loop_stage.set_process(false)
	loop_stage.judge_engine.set_process(false)
	var path_model := ChartMotionPath.new(loop)
	for ms: float in [3000.,6000.,6400.,18000.,2000.]:
		Conductor.song_time_ms = ms
		loop_stage._process(1./60.)
		check(loop_stage.path_follow.position.distance_to(path_model.position_at(ms)) < 1.1, "authored Bezier and rewind at "+str(ms))
	check(loop_stage.path_camera.target_at(6000.,Vector2(1920,1080),.3).x < path_model.position_at(6000.).x, "camera anticipates reversing route")
	GameManager.return_home()
	await SceneLoader.scene_revealed
	check(FileAccess.get_file_as_bytes(SaveManager.SAVE_PATH) == save_before, "preview exit also preserves save")
	print("PATH_EDITOR_QA passed=",passed," failed=",failures)
	get_tree().quit(1 if failures else 0)
