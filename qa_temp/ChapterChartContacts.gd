extends SceneTree

## godot --headless --path . --script res://qa_temp/ChapterChartContacts.gd
var failures := 0

func _initialize() -> void:
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting("application/config/custom_user_dir_name", "FuPai-ChartReview")
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	root.size = Vector2i(1280,720)
	var game := root.get_node("GameManager")
	var clock := root.get_node("Conductor")
	for assisted: bool in [false,true]:
		game.assist_mode = assisted
		check_input(assisted, clock)
		for chapter in Campaign.IDS.size():
			var path := Campaign.path_for(chapter)
			var parsed := ChartReader.read(path)
			check(parsed.errors.is_empty(), "%s %s" % [path, parsed.errors])
			if not parsed.errors.is_empty(): continue
			var chart: Dictionary = parsed.document.data
			game.chapter = chapter
			game.current_chart_path = path
			game.editor_preview = true
			game.editor_session = {"chart":chart, "start_ms":0., "end_ms":chart.phrases[-1].end_ms}
			change_scene_to_file("res://scenes/gameplay/GameStage.tscn")
			await scene_changed
			await physics_frame
			var stage: Node = current_scene
			clock.set_process(false)
			stage.judge_engine.set_process(false)
			stage.set_process(false)
			check((stage._rhythm_lane != null) == assisted, "%s mode %s" % [path, assisted])
			var count := 0
			var previous_ms := -INF
			for note: Dictionary in stage.judge_engine.notes:
				var object: Node = stage._note_nodes[note.id]
				check(object.custom_lane == assisted, "%s note %d cue style" % [path,note.id])
				for t: float in action_times(note):
					count += 1
					clock.song_time_ms = t
					stage._render_song_frame(t, 1./60., true)
					var label := "%s #%d @ %.1f ms" % [chart.song_id, note.id, t]
					if chart.song_id == "bridge" and not note.has("route_offset") and stage._passage.orbit_mix == 0. and object.fighter.painted and object.fighter.air < .001:
						# Both painted soles, sampled on the same mesh that draws the fighter.
						for x: float in [-64., 64.]:
							var shoe: Vector2 = object.fighter.paper_pose(Vector2(x, 0.), Vector2.ZERO, 0.)
							var foot: Vector2 = object.to_global(object.fighter.paper_root + shoe * object.fighter.paper_scale)
							check(absf(foot.y - stage.terrain.paper_floor_at(foot.x)) < 2.5, label + " shoe misses paper surface")
					if assisted:
						var lane: Node = stage._rhythm_lane
						var ring: Vector2 = lane.target_position()
						check(ring.distance_to(lane.position_for_time(t)) < 1., label + " arrow misses ring")
						check(stage.get_viewport_rect().grow(-18.).has_point(stage.get_canvas_transform()*ring), label + " ring offscreen")
						if t - previous_ms <= lane.approach_ms:
							check(ring.distance_to(lane.position_for_time(previous_ms)) >= 36., label + " adjacent arrow overlaps")
					previous_ms = t
					if note.has("bridge_offset"):
						check(stage._passage.bridge_position(note.time_ms, note.bridge_offset).is_finite(), label + " unsupported bridge target")
					clock.song_time_ms = t + 179.
					if note.enemy_type == "straw" and t > float(note.time_ms):
						object.straw_push_ms = note.time_ms
					stage._render_song_frame(clock.song_time_ms, 1./60., true)
					if note.type == "parry": continue
					if stage._passage:
						var passage: Node = stage._passage
						var pos: Vector3
						if object.fighter.horse:
							pos = passage.mounted.track(clock.song_time_ms).origin
						else:
							var anchor: Node = passage._cast_anchor(object)
							pos = passage.opponents[int(anchor.note_data.id)].position
							if note.has("route_offset") or note.has("bridge_offset"):
								var ray := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.4, pos-Vector3.UP*.4, passage.GROUND)
								var support: Dictionary = passage.world.find_world_3d().direct_space_state.intersect_ray(ray)
								check(not support.is_empty() and support.normal.y > .57, label + " unsupported or steep foot placement")
						check((pos-passage.hero.position).dot(passage.forward_at(stage.path_follow.position.x)) > 0., label + " target passed before late cut")
					elif note.enemy_type in ["bamboo","straw","archer_body"]:
						var x: float = object.route_point.x + object.STRAW_FOOT.x
						if note.enemy_type == "straw" and t > float(note.time_ms): x += object.trail_local_points[-1].x
						if note.enemy_type == "bamboo": x = stage.terrain.bamboo[note.id].cut.x
						if note.enemy_type == "archer_body": x = object.planted_at.x
						check(x > stage.player.global_position.x, label + " target passed before late cut")
					if chart.song_id == "bridge" and note.type == "note":
						for house: Dictionary in stage.terrain.village_roofs:
							if t < house.times.y or t >= house.times.z: continue
							clock.song_time_ms = t
							stage.judge_engine._on_swipe_detected(-KEY_DOWN, note.dir, false, t)
							check(note.state == "completed", label + " rooftop hit")
							clock.song_time_ms = t + 260.
							stage._render_song_frame(clock.song_time_ms, 1./60., true)
							var root_2d: Vector2 = object.to_global(object.fighter.paper_root)
							var toe := 85. * float(object.fighter.paper_scale)
							check(root_2d.x - toe >= house.left.x and root_2d.x + toe <= house.right.x and root_2d.y < house.left.y + 24., label + " hit pushes fighter off roof")
			print("%s  assist=%s  actions=%d" % [chart.song_id, assisted, count])
	print("Chapter chart review failures=", failures)
	quit(1 if failures else 0)

func check_input(assisted: bool, clock: Node) -> void:
	var touch: Node = load("res://scenes/gameplay/TouchInputManager.gd").new()
	var judge: Node = load("res://scenes/gameplay/JudgeEngine.gd").new()
	root.add_child(touch)
	root.add_child(judge)
	clock.set_process(false)
	clock.is_playing = true
	clock.song_time_ms = 10010.
	var pair: Array[Dictionary] = [
		{"id":1,"type":"note","dir":"right","time_ms":10000.},
		{"id":2,"type":"note","dir":"up","time_ms":10100.}]
	judge.setup(touch, pair)
	var key := InputEventKey.new()
	key.keycode = KEY_UP
	key.pressed = true
	touch._input(key)
	check(judge.notes[0].state == ("pending" if assisted else "missed"), "nearest enemy and wrong direction")
	check(judge.notes[1].state == ("completed" if assisted else "pending"), "direction-matched assist")
	check((touch.has_valid_parry_hold(clock.song_time_ms) != -1) == assisted, "direction key versus dedicated guard")
	key.pressed = false
	touch._input(key)
	var hold: Array[Dictionary] = [{"id":1,"type":"hold","dir":"up","time_ms":10000.,"duration_ms":600.,"end_note_dir":"left"}]
	judge.setup(touch, hold)
	key.pressed = true
	touch._input(key)
	clock.song_time_ms = 10600.
	judge._on_swipe_detected(-KEY_UP, "right", true, clock.song_time_ms)
	check(judge.notes[0].end_note_state == ("pending" if assisted else "missed"), "hold tail direction")
	clock.stop_song()
	touch.free()
	judge.free()

func action_times(note: Dictionary) -> PackedFloat64Array:
	var times := PackedFloat64Array()
	match str(note.type):
		"slash","parry":
			var actions: Array = note.sub_hits if note.type == "slash" else note.volley
			for hit: Dictionary in actions: times.append(float(hit.time_ms))
		"frenzy":
			for offset: float in note.roll_offsets_ms: times.append(float(note.time_ms) + offset)
		_:
			times.append(float(note.time_ms))
			if note.type == "hold" and note.end_note_dir != "":
				times.append(float(note.time_ms) + float(note.duration_ms))
	return times
