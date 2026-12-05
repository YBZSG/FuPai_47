extends Node

## Run in an isolated project as in PathEditor.tscn. -- <chapter index> plays the entire MP3.
var failed := 0

func check(ok: bool, title: String) -> void:
	if not ok:
		failed += 1
		push_error(title)

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	if ProjectSettings.get_setting("application/config/name") == "符拍 (Fupai)":
		get_tree().quit(2)
		return
	reparent(get_tree().root)
	var args := OS.get_cmdline_user_args()
	if args.size():
		var i := int(args[0])
		var chart := Campaign.chart(Campaign.path_for(i))
		var parsed := ChartReader.read(Campaign.path_for(i))
		check(parsed.errors.is_empty(), str(parsed.errors))
		GameManager.preview_chart({"chart": chart, "start_ms": 0.0})
		await SceneLoader.scene_revealed
		await get_tree().process_frame
		var stage := get_tree().current_scene as GameStage
		# The full-length run exercises the transport and scene, independently of player misses.
		stage.judge_engine.set_process(false)
		check(stage._stream is AudioStreamMP3 and not stage._stream.loop, "stage needs a non-looping MP3")
		check(not SceneLoader.standby_music.playing, "standby overlaps chapter")
		var observed := {}
		var previous := 0.
		while Conductor.is_playing:
			check(Conductor.song_time_ms >= previous, "clock moved backwards")
			previous = Conductor.song_time_ms
			observed[stage._active_phrase] = true
			await get_tree().process_frame
		check(stage._stage_cleared and stage.hud._modal_panel.visible, "missing natural result")
		for phrase in chart.phrases.size(): check(observed.has(phrase), "unreached phrase %d" % phrase)
		check(absf(previous - chart.phrases[-1].end_ms) < 160., "stream length mismatch %.1f" % previous)
		print("NATURAL ", chart.song_id, " duration=",stage._stream.get_length()," clock=", previous," sections=",observed.size()," clear=",stage._stage_cleared," failures=",failed)
	else:
		SceneLoader.open(SceneLoader.MAIN_MENU)
		await SceneLoader.scene_revealed
		await get_tree().create_timer(.30).timeout
		var menu = get_tree().current_scene
		var music := SceneLoader.standby_music
		check(music.stream is AudioStreamMP3 and music.stream.loop and music.playing, "home loop")
		var pos := music.get_playback_position()
		menu._process(46.)
		check(menu.standby and not menu.mount.visible and music.playing, "idle cover and music")
		await get_tree().create_timer(.20).timeout
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.pressed = true
		get_viewport().push_input(key,true)
		check(not menu.standby and menu.mount.visible and music.get_playback_position()>pos, "wake restarted music or launched a game")
		menu._settings()
		check(music.playing and music.get_playback_position()>pos, "settings restarted music")
		pos = music.get_playback_position()
		menu._calibrate(menu._settings)
		await get_tree().create_timer(.24).timeout
		check(music.stream_paused and Conductor.is_playing, "menu audible over calibration")
		menu._settings()
		await get_tree().create_timer(.16).timeout
		check(music.playing and not music.stream_paused and not Conductor.is_playing and music.get_playback_position()>=pos, "menu failed to resume")
		music.seek(music.stream.get_length()-.28)
		await get_tree().create_timer(.58).timeout
		check(music.playing and music.get_playback_position()<1., "standby MP3 did not wrap")
		SceneLoader.open(GameManager.EDITOR_SCENE)
		check(music.playing, "loading practice dropped music on transition")
		await SceneLoader.scene_revealed
		check(not music.playing and not Conductor.is_playing,"editor did not get silence")
		var editor = get_tree().current_scene
		editor._load(Campaign.path_for(4))
		editor._toggle_audio()
		await get_tree().create_timer(.24).timeout
		check(not music.playing and Conductor._audio_player.stream.resource_path.ends_with("watergate.mp3"), "editor did not take over")
		editor._home()
		await SceneLoader.scene_revealed
		check(music.playing and not Conductor.is_playing, "return did not restore menu music")
		print("MENU_AUDIO failures=",failed)
	get_tree().quit(1 if failed else 0)
