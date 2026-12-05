extends Node

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var shots := {2:[18800.,84000.],3:[20000.,86000.],4:[84000.,119790.],5:[119790.]}
	for chapter: int in shots:
		GameManager.chapter = chapter
		GameManager.current_chart_path = Campaign.path_for(chapter)
		GameManager.is_retrying = true
		var stage: GameStage = preload("res://scenes/gameplay/GameStage.tscn").instantiate()
		add_child(stage)
		Conductor.set_process(false)
		stage.set_process(false)
		stage.judge_engine.set_process(false)
		await get_tree().physics_frame
		await get_tree().physics_frame
		for center: float in shots[chapter]:
			var start := center-1050.
			stage._reset_notes(start-1450.)
			stage._active_phrase = -1
			Conductor.seek_to(start)
			Conductor._audio_player.stream_paused = true
			var extent := stage.get_viewport_rect().size
			var terrain := stage.terrain
			stage.camera.position = Vector2(terrain.curve.sample_baked(terrain.sample_distance(start)).x+extent.x*(.5-stage._get_camera_anchor_x(start)),terrain.ground_at(start)-extent.y*.15)
			stage.camera.reset_smoothing()
			for frame_index in 64:
				Conductor.song_time_ms = start + 1000.*frame_index/60.
				stage._process(1./60.)
				stage.camera.force_update_scroll()
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var shot := get_viewport().get_texture().get_image()
			assert(shot.save_png(out+"/chapter-"+str(chapter+1)+"-"+str(roundi(center))+".png") == OK)
			var roles: Array = []
			for actor in stage._passage.cast:
				if actor.visible: roles.append("guard" if actor.stockade_guard else actor.form)
			print("game frame ",chapter+1," ",roundi(center)," actors=",roles," ferry_roles=",stage._passage.porters.size())
		Conductor.stop_song()
		stage.free()
		await get_tree().process_frame
	get_tree().quit()
