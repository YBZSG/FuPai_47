extends Node

const BRIDGE := "ch1_bridge_outro"
const THEATER := preload("res://scenes/story/StoryCutscene.tscn")
var playback: StoryCutscene
var previous_state := ""
var failures := 0

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name") == "符拍 (Fupai)":
		get_tree().quit(2)
		return
	if "--quick" in OS.get_cmdline_user_args():
		quick_turn.call_deferred()
	else:
		record.call_deferred()

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok: failures += 1

func tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	get_viewport().push_input(event, true)
	event.pressed = false
	get_viewport().push_input(event, true)

func next_line() -> void:
	if playback.words.visible_characters >= 0: tap(KEY_SPACE)
	tap(KEY_ENTER)

func quick_turn() -> void:
	playback = THEATER.instantiate()
	add_child(playback)
	playback.play(BRIDGE)
	check(playback.insert.visible and playback.left.frame == 0 and not playback.left.is_playing(), "insert reserves the first drawing")
	next_line()
	await get_tree().create_timer(.8).timeout
	check(playback.line_index == 1 and not playback.insert.visible and playback.left.frame == 0 and not playback.left.is_playing(), "rapid page turn cannot start the previous speaker")
	tap(KEY_ESCAPE)
	await playback.cutscene_finished
	playback = THEATER.instantiate()
	add_child(playback)
	playback.play(BRIDGE)
	tap(KEY_ESCAPE)
	check(playback.closing and not playback.left.is_playing(), "skip does not run a concealed action")
	var result: Array = await playback.cutscene_finished
	check(result == [BRIDGE, true], "skip removes the overlay")
	get_tree().quit(int(failures != 0))

func record() -> void:
	GameManager.chapter = 1
	GameManager.current_chart_path = Campaign.path_for(1)
	GameManager.is_retrying = true
	var stage: GameStage = (load("res://scenes/gameplay/GameStage.tscn") as PackedScene).instantiate()
	add_child(stage)
	stage.judge_engine.set_process(false)
	Conductor.stop_song()
	Conductor.set_process(false)
	Conductor.song_time_ms = 119900.0
	stage._reset_notes(119900.0)
	stage._process(1.0 / 60.0)
	stage.set_process(false)
	stage._stage_cleared = true
	stage._play_story(BRIDGE, func() -> void: pass)
	playback = stage.story
	check(playback.voice.playing and playback.insert.visible and not playback.left.is_playing(), "voice and opening cut start together")
	await playback.insert.finished
	check(not playback.insert.visible and playback.left.is_playing() and playback.left.frame == 0, "the cut reveals the first lift drawing")
	for index in playback.scene["lines"].size():
		check(playback.line_index == index and playback.left.visible and playback.right.visible and not playback.film.visible and not playback.insert.visible, "live portraits in line %d" % (index + 1))
		check(playback.floor_grain.visible == (index >= 2), "the sack is in the boy's hands or on the same plank, line %d" % (index + 1))
		var farewell: bool = playback.scene["lines"][index].has("after_pose")
		if farewell:
			check(not playback.left.flip_h and playback.left.get_meta(&"pose") != "depart", "the last line is spoken to the porter")
		await playback.voice.finished
		if farewell:
			check(playback.left.flip_h and playback.left.get_meta(&"pose") == "depart", "the turn follows the last spoken word")
			await playback.departure_finished
			check(not playback.left.visible, "the whole traveler clears the recording before the transition")
		await get_tree().create_timer(.13).timeout
		next_line()
	await playback.cutscene_finished
	print("BRIDGE END failures=", failures)
	get_tree().quit(int(failures != 0))

func _process(_delta: float) -> void:
	if not is_instance_valid(playback): return
	var state := "%d insert=%s left=%s/%d flip=%s right=%s/%d" % [playback.line_index + 1,
		playback.insert.visible, playback.left.get_meta(&"pose"), playback.left.frame, playback.left.flip_h,
		playback.right.get_meta(&"pose"), playback.right.frame]
	if state != previous_state:
		print("BRIDGE FRAME ", Engine.get_process_frames(), " ", state)
		previous_state = state
