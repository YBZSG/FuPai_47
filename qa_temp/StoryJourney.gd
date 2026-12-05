extends Node

const THEATER := preload("res://scenes/story/StoryCutscene.tscn")
const KEYS := {"up":KEY_UP,"down":KEY_DOWN,"left":KEY_LEFT,"right":KEY_RIGHT}
var failures := 0
var read_ids: Array[String] = []
var capture_dir := ""
var full_songs := false

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name") == "符拍 (Fupai)":
		get_tree().quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="): capture_dir = arg.trim_prefix("--capture=")
	full_songs = "--full-songs" in OS.get_cmdline_user_args()
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ",label)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	get_viewport().push_input(event,true)

func tap(code: Key) -> void:
	key(code,true)
	key(code,false)

func pointer(pos: Vector2, down: bool, mouse: bool = false) -> void:
	if mouse:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		get_viewport().push_input(event,true)
	else:
		var event := InputEventScreenTouch.new()
		event.index = 3
		event.position = pos
		event.pressed = down
		get_viewport().push_input(event,true)

func capture(id: String) -> void:
	if capture_dir.is_empty(): return
	await RenderingServer.frame_post_draw
	var pixels := get_viewport().get_texture().get_image()
	var path := capture_dir.path_join(id + ".png")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := pixels.save_png(path)
	check(err == OK, "%s %s capture" % [id,pixels.get_size()])

func read_scene(play: StoryCutscene, id: String) -> void:
	check(play.cutscene_id == id, "enters "+id)
	read_ids.append(id)
	await get_tree().create_timer(.44).timeout
	var previous_cg := ""
	var sounds := true
	var safe := true
	for idx in play.scene["lines"].size():
		var line: Dictionary = play.scene["lines"][idx]
		sounds = sounds and play.voice.stream.resource_path.ends_with("%s_%02d.ogg" % [id,idx+1])
		sounds = sounds and play.voice.stream.get_length() > .25
		check(play.line_index == idx and play.words.text == line["text"], "%s line %d" % [id,idx+1])
		if play.words.visible_characters >= 0: tap(KEY_SPACE)
		safe = safe and play.words.get_line_count()*play.words.get_line_height() <= play.words.size.y+2
		safe = safe and play.frame.get_rect().encloses(play.skip.get_global_rect())
		safe = safe and not play.words.get_global_rect().intersects(play.speaker.get_global_rect())
		if idx == 0:
			await capture(id)
		if id == "ch1_bridge_outro":
			check(play.left.visible and play.right.visible and play.still.visible and not play.film.visible
				and play.still.texture.resource_path.ends_with("bridge_film/bridge_stage.png"), "bridge line %d uses the two live portraits" % [idx + 1])
			check(play.floor_grain.visible == (idx >= 2), "bridge sack remains on the planks after the traveler frees his hands")
			if idx == 0:
				check(play.insert.stream.resource_path.ends_with("bridge_film/grain_insert.ogv"), "the opening detail shows the granary mark")
				if play.insert.is_playing():
					check(play.left.frame == 0 and not play.left.is_playing(), "first drawing held for the cut")
					await play.insert.finished
					check(play.left.frame == 0 and play.left.is_playing(), "lifting starts on the first uncovered frame")
				await capture("bridge_grain_figures")
			check(not play.insert.visible and play.left.visible and play.right.visible, "bridge line %d reads on the portrait stage" % [idx + 1])
		var cg: String = line["cg"]
		if not cg.is_empty() and cg != previous_cg:
			previous_cg = cg
			check(play.film.is_playing() and play.film.stream.resource_path.ends_with(cg+".ogv"), "RAEA cue on line %d: %s" % [idx+1,cg])
			if not capture_dir.is_empty():
				await get_tree().create_timer(.65).timeout
				await capture(cg+"_motion")
				if play.film.is_playing(): await play.film.finished
				await capture(cg+"_hold")
				check(not play.film.visible and play.still.visible and play.still.texture.resource_path.ends_with(cg+".png"), "finished shot holds its matching painting: "+cg)
		if idx % 2 == 0: tap(KEY_ENTER)
		else:
			pointer(play.frame.size*.50,true)
			pointer(play.frame.size*.50,false)
		if line.has("after_pose"):
			check(play.voice.playing and not play.showing_caption, id+" continue waits for voiced farewell")
			await play.departure_finished
			await get_tree().process_frame
			check(not play.left.visible and play.showing_caption, id+" farewell exits before queued transition")
	if play.showing_caption:
		if id == "ch5_beacons_outro":
			await get_tree().create_timer(1.0).timeout
			check(play.unlock.is_visible_in_tree() and play.unlock.modulate.a > .99 and play.caption.text == "守 · 望" and play.caption.modulate.a > .99, "closing title and endless unlock finish fading in")
			await capture("closing-seal")
		tap(KEY_SPACE)
	await play.cutscene_finished
	check(safe and sounds, id+" wraps every line, plays its corresponding voiced file and keeps skip inside the frame")

func chapters_screen_button(menu: Control, title: String) -> void:
	for button: Node in menu.get("sheet").get_children():
		if button is Button and button.text == title:
			button.pressed.emit()
			return
	check(false,"missing menu button "+title)

func frames(n: int = 3) -> void:
	for i in n: await get_tree().process_frame

func play_inputs(g: GameStage) -> void:
	# Schedule real keyboard events against the running audio transport, including hold tails and parry releases.
	var events: Array = []
	for note: Dictionary in g._chart_data["notes"]:
		var t := float(note["time_ms"])
		var id := int(note["id"])-1
		var dir: Key = KEYS.get(note.get("dir",""),KEY_SPACE)
		match note["type"]:
			"note": events.append([t,dir,2,id,""])
			"hold":
				events.append([t,dir,1,id,""])
				var end := t+float(note["duration_ms"])
				var tail: Key = KEYS.get(note.get("end_note_dir",""),0)
				if tail == dir: events.append([end-1,dir,0,id,""])
				if tail: events.append([end,tail,2,id,""])
				events.append([end+8,dir,0,id,""])
			"parry":
				events.append([t-110,KEY_SPACE,1,id,""])
				events.append([t+float(note["duration_ms"])+80,KEY_SPACE,0,id,""])
			"slash":
				for hit: Dictionary in note["sub_hits"]:
					events.append([t+float(hit["offset_ms"]),KEYS[hit["dir"]],2,id,"slash"])
				var duration := maxf(note["duration_ms"],1400.)
				for i in 10: events.append([t+i*duration/11.,KEY_RIGHT,2,id,"frenzy"])
	events.sort_custom(func(a: Array,b: Array) -> bool: return a[0]<b[0])
	var index := 0
	while not g._stage_cleared and not g.judge_engine.is_defeated:
		var now := Conductor.song_time_ms
		while index < events.size() and events[index][0] <= now:
			var e: Array = events[index]
			if e[4] == "" or e[4] == g.judge_engine.notes[int(e[3])]["type"]:
				if e[2] == 2: tap(e[1])
				else: key(e[1],bool(e[2]))
			index += 1
		await get_tree().process_frame
	check(g._stage_cleared and g.judge_engine.score > 0, "natural soundtrack finish %s, score %d, misses %d" % [Campaign.IDS[g.chapter_index],g.judge_engine.score,g.judge_engine.miss_count])

func run() -> void:
	reparent(get_tree().root)
	if not capture_dir.is_empty(): DirAccess.make_dir_recursive_absolute(capture_dir)
	if "--matrix" in OS.get_cmdline_user_args():
		await skip_matrix()
		print("MATRIX DONE failures=",failures)
		get_tree().quit(int(failures != 0))
		return
	# A pre-story-schema save keeps its original progress and starts with an empty seen set.
	var file := FileAccess.open(SaveManager.SAVE_PATH,FileAccess.WRITE)
	file.store_string('{"has_story":true,"cleared":2,"best_scores":{"bridge":100}}')
	file.close()
	SaveManager.seen_cutscenes["old"] = true
	SaveManager.load_data()
	check(SaveManager.seen_cutscenes.is_empty() and SaveManager.village_learned and SaveManager.cleared == 2 and SaveManager.best_scores["bridge"] == 100, "old save migration")
	GameManager.return_home()
	await SceneLoader.scene_revealed
	await frames()
	var menu: Control = get_tree().current_scene
	chapters_screen_button(menu,"新游戏")
	chapters_screen_button(menu,"确认重新建档")
	await SceneLoader.scene_revealed
	await frames()
	var village = get_tree().current_scene
	await read_scene(village.story,"prologue_village_intro")
	await frames()
	Conductor.set_process(false)
	# Real screen touches, including an intentional third-beat error.
	for round in 2:
		for beat in [4,5,6,7]:
			if round == 1 and beat == 6: continue
			Conductor.song_time_ms = beat*500.0
			pointer(Vector2(710,490),true)
			pointer(Vector2(710,490),false)
		Conductor.song_time_ms = 3900
		village._process(0)
		if round == 0: check(village.phase == village.Phase.P1_STEP and village.response.is_empty(),"third beat retries without loss")
	Conductor.set_process(true)
	for id in ["prologue_village_lamp","prologue_village_raid","prologue_bamboo_intro"]:
		await read_scene(village.story,id)
		await frames()
	village.set_process(false)
	await capture("bamboo-swipe")
	village._process(1.24)
	check(village.count == 0 and village.target_ms == 1500 and village.feedback.text.contains("再来"),"missed bamboo is offered on the next beat")
	for axis: Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		village._process((village.target_ms-village.view_ms)/1000.)
		var pos := Vector2(820,430)
		pointer(pos,true)
		var drag := InputEventScreenDrag.new()
		drag.index = 3
		drag.position = pos+axis*110
		get_viewport().push_input(drag,true)
		pointer(drag.position,false)
	check(village.phase == village.Phase.P2_SLASH and village.count == 4,"final slash is visible before guard lesson")
	village.set_process(true)
	while village.phase == village.Phase.P2_SLASH: await get_tree().process_frame
	village.set_process(false)
	check(village.phase == village.Phase.P2_BLOCK,"four touch directions open the guard lesson")
	for round in 2:
		pointer(Vector2(860,420),true)
		for i in (2 if round == 0 else 4):
			village._process((village.target_ms-village.view_ms)/1000.)
			if i == 1 and round == 1: await capture("bamboo-guard")
		pointer(Vector2(860,420),false)
		if round == 0: check(village.count == 0 and village.feedback.text.contains("莫急"),"releasing guard halfway retries the four leaves")
	check(not SaveManager.village_learned, "journal stays locked until bamboo outro")
	check(village.phase == village.Phase.P2_BLOCK and village.count == 4,"last caught leaf survives release and finishes on screen")
	village.set_process(true)
	while village.phase == village.Phase.P2_BLOCK: await get_tree().process_frame
	await read_scene(village.story,"prologue_bamboo_outro")
	if SceneLoader.visible:
		await SceneLoader.scene_revealed
	await frames()
	GameManager.difficulty = GameManager.Difficulty.STORY
	var first_note := 0.0
	for chapter in 6:
		var g := get_tree().current_scene as GameStage
		check(g.chapter_index == chapter and not Conductor.is_playing and Conductor.song_time_ms == 0,"silent pre-rendered intro starts at zero")
		Conductor.set_process(false)
		await read_scene(g.story,StoryScript.get_intro_id(chapter))
		check(Conductor.is_playing and Conductor.song_time_ms == 0 and g.camera.zoom == Vector2.ONE and g.camera.offset == Vector2.ZERO,"former transport offset and camera cleared on start")
		if chapter == 0: first_note = g._chart_data["notes"][0]["time_ms"]
		Conductor.set_process(true)
		if full_songs:
			await play_inputs(g)
			if not g._stage_cleared:
				get_tree().quit(3)
				return
		else:
			g.judge_engine.set_process(false)
			Conductor.seek_to(118850)
			if not capture_dir.is_empty() and chapter in [1,4,5]:
				while Conductor.song_time_ms < 119790. and not g._stage_cleared:
					await get_tree().process_frame
				await capture("stage_%d_bridge_action" % (chapter+1))
			if not g._stage_cleared: await Conductor.song_finished
		check(SaveManager.cleared == chapter+1 and g.hud._casket.visible and not g.hud._next.visible,"reward saved before opening")
		g.hud._casket.pressed.emit()
		await g.hud.reward_revealed
		await read_scene(g.story,StoryScript.get_outro_id(chapter))
		check(g.hud.visible and g.hud._next.has_focus() and not g.hud._casket.screening,"score navigation restored")
		tap(KEY_ENTER)
		await SceneLoader.scene_revealed
		await frames()
		if chapter < 5:
			chapters_screen_button(get_tree().current_scene,"入卷演奏")
			await SceneLoader.scene_revealed
			await frames()
	check(SaveManager.seen_cutscenes.size() == 17 and read_ids.size() == 17 and SaveManager.cleared == 6,"fresh campaign saves all seventeen scenes")
	SaveManager.load_data()
	check(SaveManager.seen_cutscenes.size() == 17,"seen flags are on disk")
	menu = get_tree().current_scene
	menu.call("_chapters")
	menu.call("_intro",0)
	Conductor.set_process(false)
	chapters_screen_button(menu,"入卷演奏")
	await SceneLoader.scene_revealed
	await frames()
	var repeat := get_tree().current_scene as GameStage
	check(repeat.story == null and Conductor.is_playing and Conductor.song_time_ms == 0 and repeat._chart_data["notes"][0]["time_ms"] == first_note,"with/without intro: clock and first target delta 0 ms")
	GameManager.return_home()
	await SceneLoader.scene_revealed
	await frames()
	menu = get_tree().current_scene
	menu.call("_intro",0)
	chapters_screen_button(menu,"重温剧情")
	await SceneLoader.scene_revealed
	await frames()
	repeat = get_tree().current_scene
	check(repeat.story != null and not Conductor.is_playing,"chapter replay opt-in")
	tap(KEY_ESCAPE)
	await repeat.story.cutscene_finished
	check(repeat._outro_id == "ch0_valley_outro","replay includes its outro")
	GameManager.restart_stage()
	await SceneLoader.scene_revealed
	await frames()
	repeat = get_tree().current_scene
	check(repeat.story == null and repeat._outro_id.is_empty() and Conductor.is_playing,"retry consumes replay")
	repeat._practice_start(0,.75)
	await SceneLoader.scene_revealed
	await frames()
	repeat = get_tree().current_scene
	check(repeat.story == null and repeat._outro_id.is_empty() and Conductor.speed == .75,"phrase practice has no story")
	GameManager.play_chapter(0,true)
	await SceneLoader.scene_revealed
	await frames()
	check(get_tree().current_scene is EndlessStage and get_tree().current_scene.find_children("*","StoryCutscene",true,false).is_empty(),"endless is isolated")
	Conductor.set_process(true)
	GameManager.return_home()
	await SceneLoader.scene_revealed
	await frames()
	print("JOURNEY DONE failures=",failures," scenes=",read_ids.size())
	get_tree().quit(int(failures != 0))

func skip_matrix() -> void:
	for id: String in StoryScript.SCENES:
		for mouse: bool in [false,true]:
			var clip: StoryCutscene = THEATER.instantiate()
			add_child(clip)
			clip.play(id)
			await frames()
			if mouse:
				var pos := clip.skip.get_global_rect().get_center()
				pointer(pos,true,true)
				pointer(pos,false,true)
			else: tap(KEY_ESCAPE)
			check(clip.closing and not clip.voice.playing and not clip.ambience.playing,"interrupt releases audio: "+id)
			var result: Array = await clip.cutscene_finished
			await frames()
			check(result == [id,true] and not is_instance_valid(clip),"skip button / Esc removes layer: "+id)
