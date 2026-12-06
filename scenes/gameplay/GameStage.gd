class_name GameStage
extends Node2D

## 主游玩场景：管理 Path2D 路线、水墨背景绘制、摄像机锚点、音符生成、音效与战败遮罩演出

const NOTE_SCENE: PackedScene = preload("res://scenes/gameplay/NoteObject.tscn")
const STORY_SCENE := preload("res://scenes/story/StoryCutscene.tscn")

@onready var path_2d: Path2D = $RoutePath
@onready var path_follow: PathFollow2D = $RoutePath/PlayerFollow
@onready var player: Player = $RoutePath/PlayerFollow/Player
@onready var camera: Camera2D = $GameCamera
@onready var notes_layer: Node2D = $NotesLayer
@onready var touch_input: TouchInputManager = $TouchInputManager
@onready var judge_engine: JudgeEngine = $JudgeEngine
@onready var hud: GameHUD = $HUD

## An embedded stage uses the same rendering path with a seekable authoring clock.
var editor_chart: Dictionary = {}
var editor_view_ready := false
var _chart_data: Dictionary = {}
var path_camera: PathCameraRig
var _rhythm_lane: RhythmLane
var _runner_back: RunnerScenery
var _runner_front: RunnerScenery
@export_range(0.,1.,.05) var short_jump_camera_follow := .20
@export_range(0.,1.,.05) var hit_camera_strength := .65
@export_range(400.,2000.,50.) var note_approach_ms := 1200.
var _timing_caption := ""
var _timing_note_id := -1
var _performance: PerformancePlayer
var _rhythm_lesson: Dictionary = {}
var chapter_index := 0
var endless_range := Vector2.ZERO
var endless_result_provider: Callable = Callable()
signal endless_setup_finished()
var endless_ready := false
var initial_endless_notes: Array[Dictionary] = []
var _endless_anchor_bias: float = 0.0
var _endless_anchor_target: float = 0.0
var chase_offset := 0.
var chase_lift := 0.
var chase_deck := 0.
var chase_turn := 0.
var chase_bank := 0.
var _chase_hop_ms := -INF
var _chase_choice_ms := -INF
var _chase_deck_ms := -INF
var _chase_tier := 3
var _chase_step := BeatGenerator.create_valley_percussion("rim")
var _speed_segments: Array[Dictionary] = []
var _phrases: Array[Dictionary] = []
var _note_nodes: Dictionary = {} ## note_id (int) -> NoteObject

var _sfx_player: AudioStreamPlayer = null
var _sfx_playback: AudioStreamPlaybackPolyphonic = null
var _sfx_hit_seq: int = 0
static var _sfx_perfect := BeatGenerator.create_sfx_hit(true)
static var _sfx_good := BeatGenerator.create_sfx_hit(false)
static var _sfx_parry := BeatGenerator.create_sfx_parry()
static var _sfx_miss := BeatGenerator.create_sfx_miss()
static var _sfx_fever := BeatGenerator.create_sfx_fever()
static var _sfx_duel := BeatGenerator.create_sfx_duel()

var _strike_axis := Vector2.ZERO
var _strike_ms := -1000.0
var _shake_intensity: float = 0.0
var terrain: RouteTerrain
var creek: CreekCrossing
var _stage_cleared: bool = false
var story: StoryCutscene
var _outro_id := ""
var _story_camera: Tween
var _story_zoom := Vector2.ONE
var _story_offset := Vector2.ZERO


var _stream: AudioStream
var _backdrop: AtlasTexture
var _active_phrase: int = -1
var _valley := false
var _chapter_paper: Sprite2D
var _passage: CampaignPassage
var _combat_ink: CombatInk
var _accompaniment: ValleyPercussion
var _sage: ValleyDuel
var _underbrush: ValleyUnderbrush
var _previous_backdrop: AtlasTexture
var _wash_started := -10000.0
var _seek_target: int = -1
var _phrase_score: int = 0
var _phrase_perfects: int = 0
var _phrase_goods: int = 0
var _laps: int = 0
var _ink_material := ShaderMaterial.new()
var _paper_ink := ShaderMaterial.new()
var _combo_energy_smooth: float = 0.0
var _fever_blend_smooth: float = 0.0
var _bursts: CPUParticles2D

func _ready() -> void:
	var editing := not editor_chart.is_empty()
	var loading: bool = not editing and SceneLoader.begin_scene_setup()
	if loading:
		set_process(false)
		notes_layer.process_mode = Node.PROCESS_MODE_DISABLED
	terrain=RouteTerrain.new()
	_bursts=CPUParticles2D.new()
	_init_sfx()
	_connect_signals()
	if editing: chapter_index = Campaign.IDS.find(editor_chart["song_id"])
	elif endless_range==Vector2.ZERO: chapter_index=GameManager.chapter
	hud.seal_chapter = chapter_index
	_paper_ink.shader = preload("res://scenes/gameplay/PaperFigure.gdshader")
	_paper_ink.set_shader_parameter("night", chapter_index in [3,5])
	player.material = _paper_ink
	if chapter_index == 3:
		var traveler_ink := _paper_ink.duplicate() as ShaderMaterial
		traveler_ink.set_shader_parameter(&"moonlit_cloth", true)
		player.material = traveler_ink
	if editing:
		_chart_data = editor_chart
	else:
		_chart_data = GameManager.editor_session["chart"] if GameManager.editor_preview else Campaign.chart("res://data/charts/endless_chasing_boat.json" if endless_range!=Vector2.ZERO else GameManager.current_chart_path)
	_chart_data = ChartDocument.gameplay_data(_chart_data)
	judge_engine.training_mode = editing or GameManager.editor_preview
	if endless_range != Vector2.ZERO:
		_chart_data["notes"] = initial_endless_notes
	var performance: Dictionary = _chart_data.get("performance", {})
	if not performance.get("events", []).is_empty():
		_performance = PerformancePlayer.new()
		_performance.z_index = 19
		add_child(_performance)
		_performance.configure(performance)
	var has_lane: bool = _chart_data.has("hit_point_offset") or (not GameManager.endless and _chart_data["song_id"] in Campaign.IDS) or _chart_data.has("runner_motion")
	if has_lane and (editing or GameManager.assist_mode):
		_rhythm_lane = RhythmLane.new()
		_rhythm_lane.z_index = 23
		add_child(_rhythm_lane)
	_rhythm_lesson = _chart_data.get("rhythm_lesson", {})
	if not _rhythm_lesson.is_empty():
		hud.set_rhythm_score(_chart_data)
	_valley = _chart_data.get("stage_profile", _chart_data["song_id"]) == "valley"
	_backdrop = Ink.landscape(Campaign.PLATES[chapter_index])
	if loading:
		await get_tree().process_frame
	if Campaign.IDS.find(_chart_data["song_id"])>0 or endless_range!=Vector2.ZERO:
		_chapter_paper = Sprite2D.new()
		var number := chapter_index
		_chapter_paper.texture = load(Campaign.landscape_path(number))
		_chapter_paper.z_index = -2
		var wash := ShaderMaterial.new()
		wash.shader = preload("res://scenes/gameplay/CampaignPaper.gdshader")
		wash.set_shader_parameter("chapter",number)
		_chapter_paper.material = wash
		add_child(_chapter_paper)
	if endless_range==Vector2.ZERO and not editing:
		var audio_path: String = _chart_data["audio_path"]
		if audio_path.begins_with("procedural:"):
			_stream = await BeatGenerator.create_demo_track_during_load(get_tree(), 120, 17) if loading else BeatGenerator.create_demo_track(120, 17)
		else:
			_stream = ChartReader.load_recording(audio_path)
	_speed_segments.assign(_chart_data["speed_segments"])
	_phrases.assign(_chart_data["phrases"])
	_ink_material.shader = preload("res://scenes/gameplay/InkStroke.gdshader")
	_bursts.one_shot = true
	_bursts.emitting = false
	_bursts.amount = 8
	_bursts.explosiveness = 1.0
	_bursts.lifetime = 0.24
	_bursts.direction = Vector2.UP
	_bursts.spread = 65
	_bursts.initial_velocity_min = 85
	_bursts.initial_velocity_max = 180
	_bursts.gravity = Vector2(0,320)
	_bursts.scale_amount_min = 2
	_bursts.scale_amount_max = 4
	_bursts.color = Ink.BLACK
	_bursts.z_index = 12
	add_child(_bursts)
	_build_route_curve()
	if loading:
		SceneLoader.update_setup_progress(.25)
		await get_tree().process_frame
	if _chapter_paper:
		player.stage_fx=true
		_passage=CampaignPassage.new()
		add_child(_passage)
		await _passage.configure(self, loading)
		_combat_ink=CombatInk.new()
		_combat_ink.z_index=21
		add_child(_combat_ink)
	if _valley:
		player.stage_fx = true
		creek = CreekCrossing.new()
		creek.z_index = 2
		add_child(creek)
		creek.configure(terrain,_chart_data["notes"], _performance.timeline if _performance else null)
		var bank_ink := ShaderMaterial.new()
		bank_ink.shader = preload("res://scenes/gameplay/CreekPrint.gdshader")
		terrain.material = bank_ink
		_accompaniment = ValleyPercussion.new()
		_accompaniment.grid = _chart_data["performance_grid"]
		add_child(_accompaniment)
		_combat_ink = CombatInk.new()
		_combat_ink.z_index = 21
		add_child(_combat_ink)
		_sage = ValleyDuel.new()
		_sage.material = _paper_ink
		_sage.z_index = 17
		add_child(_sage)
		_sage.configure(terrain, _chart_data["notes"])
		_underbrush = ValleyUnderbrush.new()
		_underbrush.z_index = 24
		add_child(_underbrush)
	if loading:
		SceneLoader.update_setup_progress(.55)
		await get_tree().process_frame
	var start: float = GameManager.editor_session["start_ms"] if GameManager.editor_preview else endless_range.x
	if GameManager.practice_phrase >= 0 and not editing:
		_seek_target = GameManager.practice_phrase
		start = maxf(0, float(_phrases[_seek_target]["start_ms"]) - 1400)
	var from_ms: float = float(_phrases[_seek_target]["start_ms"]) if _seek_target >= 0 else start
	_reset_notes(from_ms)
	var rate: float = GameManager.practice_rate if GameManager.practice_phrase >= 0 else 1.0
	path_follow.progress = terrain.sample_distance(start)
	camera.position = path_camera.seek(start, get_viewport_rect().size, _get_camera_anchor_x(start), terrain.canopy_camera_offset(start))
	camera.reset_smoothing()
	hud.set_stage_title("追舟" if GameManager.endless else Campaign.TITLES[chapter_index])
	if str(_chart_data["song_id"]) == "demo_slice":
		hud.set_stage_title("初版四拍鼓谱")
	hud.set_practice_available(not GameManager.endless and not GameManager.editor_preview)
	if editing:
		touch_input.input_enabled = false
		judge_engine.set_process(false)
		hud.set_process_input(false)
		editor_view_ready = true
		return
	if GameManager.editor_preview:
		var title := str(_chart_data["song_id"])
		if title in Campaign.IDS: title = Campaign.TITLES[chapter_index]
		hud.set_stage_title("编排试玩 · " + title)
	if GameManager.practice_phrase >= 0:
		hud.set_stage_title("乐句练习　×%.2f" % rate)
	if (creek or _passage) and DisplayServer.get_name() != "headless":
		await _prepare_depth_view(start, loading)
	if loading:
		SceneLoader.update_setup_progress(.98)
		SceneLoader.finish_scene_setup()
		await SceneLoader.scene_revealed
		notes_layer.process_mode = Node.PROCESS_MODE_INHERIT
		set_process(true)
	if endless_range==Vector2.ZERO:
		var campaign_stage: bool = not GameManager.editor_preview and _chart_data["song_id"] == Campaign.IDS[chapter_index]
		var intro: bool = campaign_stage and GameManager.should_play_intro(chapter_index)
		if campaign_stage and GameManager.should_play_outro(chapter_index, chapter_index == SaveManager.cleared):
			_outro_id = StoryScript.get_outro_id(chapter_index)
		if not GameManager.editor_preview:
			GameManager.is_retrying = false
			GameManager.replay_story_once = false
		if intro:
			Conductor.stop_song()
			Conductor.song_time_ms = start
			camera.force_update_scroll()
			if _chapter_paper: _position_chapter_paper(start, start, get_viewport_rect().size)
			_play_story(StoryScript.get_intro_id(chapter_index), _start_song.bind(start, rate))
		else:
			_start_song(start, rate)
	else:
		endless_ready = true
		endless_setup_finished.emit()

func _start_song(start: float, rate: float) -> void:
	Conductor.play_stream(_stream, float(_chart_data["bpm"]), float(_chart_data.get("audio_offset_ms",0)) + GameManager.audio_offset_ms, start, rate, false, PackedFloat64Array(_chart_data.get("bar_starts_ms", [])))

func _play_story(id: String, finished: Callable) -> void:
	_story_zoom = camera.zoom
	_story_offset = camera.offset
	var restore: Array[Callable] = []
	for actor in [player, _sage, _passage.hero if _passage else null]:
		if actor != null and actor.visible:
			actor.hide()
			restore.append(Callable(actor,"show"))
	if id == "ch1_bridge_outro" and _passage and _passage.printing.visible:
		restore.append(_passage.frame_bridge_porters())
	hud.hide()
	hud.set_process_input(false)
	touch_input.input_enabled = false
	notes_layer.hide()
	story = STORY_SCENE.instantiate()
	add_child(story)
	story.camera_cue_requested.connect(_cue_story_camera)
	story.cutscene_finished.connect(func(done: String, _skipped: bool) -> void:
		_story_camera.kill()
		camera.zoom = _story_zoom
		camera.offset = _story_offset
		camera.force_update_scroll()
		for reset in restore: reset.call()
		story = null
		SaveManager.mark_cutscene_seen(done)
		hud.show()
		hud.set_process_input(true)
		touch_input.input_enabled = not _stage_cleared
		notes_layer.visible = not _stage_cleared
		finished.call(), CONNECT_ONE_SHOT)
	story.play(id)

func _cue_story_camera(cue: String) -> void:
	if _story_camera: _story_camera.kill()
	_story_camera = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var reset := cue == "reset"
	var pull := cue in ["trail","porters","drivers","boat","two_lights"]
	var dx := 0.0 if reset else get_viewport_rect().size.x * (-.025 if pull else .026)
	var zoom := 1.0 if reset else (1.08 if pull else 1.10)
	var duration := .25 if reset else 2.3
	_story_camera.tween_property(camera,"zoom",_story_zoom*zoom,duration)
	_story_camera.tween_property(camera,"offset",_story_offset+Vector2(dx,0),duration)

func _play_outro() -> void:
	_play_story(_outro_id, hud.resume_result.bind(chapter_index))


func _prepare_depth_view(start_ms: float, loading: bool) -> void:
	var size := get_viewport_rect().size
	var spans: Array = [Vector4(creek.first_ms-1450.,creek.first_ms,creek.last_ms,creek.last_ms+1420.)] if creek else _passage.depth_shots
	var end_ms := float(_phrases[_seek_target]["end_ms"]) if _seek_target >= 0 else (endless_range.y if endless_range!=Vector2.ZERO else INF)
	for span: Vector4 in spans:
		if start_ms >= span.w or end_ms <= span.x: continue
		# The side view and the turn expose different materials. Draw both at
		# playing resolution without swapping a frame or advancing the music.
		var side := maxf(start_ms, lerpf(span.x,span.y,.20))
		var turn := span.y
		var shots := PackedFloat64Array([side])
		if turn > side: shots.append(turn)
		for i in shots.size():
			if loading:
				SceneLoader.update_setup_progress(lerpf(.72, .91, float(i) / shots.size()))
				await get_tree().process_frame
			var ms := shots[i]
			var foot := terrain.curve.sample_baked(terrain.sample_distance(ms))
			var corner := Vector2(foot.x - size.x * _get_camera_anchor_x(ms), terrain.ground_at(ms) + terrain.canopy_camera_offset(ms) - size.y * .65)
			_place_depth_camera(ms, foot, Rect2(corner, size))
			if OS.has_feature("mobile") and _passage and ms == shots[0]:
				# Setup runs before the scene tree sends its first transform updates.
				# Prime the visible bank and lights from the actual entrance camera.
				var view := _passage.world
				view.get_camera_3d().force_update_transform()
				for part: VisualInstance3D in view.find_children("*","VisualInstance3D",true,false):
					if part.is_visible_in_tree(): part.force_update_transform()
			if OS.has_feature("mobile") and ms == shots[-1]:
				if creek:
					CreekCrossing.DEPTH_RENDER.warm_first_strike(creek.camera, creek.figure, creek.joints["Dao"],
						creek.joints["SheathedGrip"], creek.blade, Transform3D.IDENTITY, [])
				else:
					_passage.warm_combat()
			else: RenderingServer.force_draw(false)
		_place_depth_camera(start_ms, path_follow.position, Rect2(camera.position - size * .5, size))
		return


func _place_depth_camera(ms: float, foot: Vector2, rect: Rect2) -> void:
	if creek:
		creek.set_view(ms, foot, rect, player, _sage)
	else:
		_passage.set_time(ms, rect, foot)
		for note: NoteObject in _note_nodes.values():
			note.position = note.route_point
			_passage.update_note(note, ms)


func _init_sfx() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "SfxPlayer"
	_sfx_player.volume_db = -8.5
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 12
	_sfx_player.stream = poly
	add_child(_sfx_player)
	_sfx_player.play()
	_sfx_playback = _sfx_player.get_stream_playback() as AudioStreamPlaybackPolyphonic


func _connect_signals() -> void:
	if endless_range==Vector2.ZERO:
		Conductor.beat_changed.connect(_on_beat_changed)
		if editor_chart.is_empty(): Conductor.song_finished.connect(_on_song_finished)

	judge_engine.judgement_made.connect(_on_judgement_made)
	judge_engine.timing_judged.connect(func(id: int, offset: float, _result: String) -> void:
		_timing_note_id=id
		_timing_caption="%s %d ms" % ["Early" if offset < 0 else "Late",roundi(absf(offset))]
	)
	judge_engine.seal_assisted.connect(hud.show_seal_assist)
	judge_engine.hp_changed.connect(_on_hp_changed)
	judge_engine.score_changed.connect(_on_score_changed)
	judge_engine.fever_changed.connect(_on_fever_changed)
	judge_engine.fever_activated.connect(_on_fever_activated)
	judge_engine.fever_ended.connect(_on_fever_ended)
	judge_engine.player_defeated.connect(_on_player_defeated)
	judge_engine.hold_state_changed.connect(_on_hold_state_changed)
	judge_engine.parry_deflected.connect(_on_parry_deflected)
	if endless_range != Vector2.ZERO or GameManager.endless:
		judge_engine.chase_moved.connect(_on_chase_move)

	touch_input.guard_changed.connect(player.set_guard)
	touch_input.swipe_detected.connect(func(_id: int,dir: String,_tail: bool,_ms: float) -> void:
		if GameManager.endless: return
		if player.state in [Player.ActionState.RUN,Player.ActionState.SLASH,Player.ActionState.RECOVER,Player.ActionState.PARRY]:
			player.play_slash(dir,true)
	)
	touch_input.stroke_visual.connect(_on_stroke_visual)

	player.defeat_anim_finished.connect(_on_player_defeat_anim_finished)

	hud.pause_toggled.connect(_on_pause_toggled)
	hud.fever_orb_clicked.connect(_on_fever_orb_clicked)
	hud.retry_requested.connect(_on_retry_requested)
	hud.practice_requested.connect(_practice_menu)
	hud.practice_selected.connect(_practice_start)
	hud.next_requested.connect(_next_chapter)
	hud.difficulty_cycled.connect(_on_difficulty_cycled)
	hud.auto_fever_toggled.connect(_on_auto_fever_toggled)


func _reset_notes(from_ms: float) -> void:
	_strike_ms = -1000
	_shake_intensity = 0.
	if _valley:
		_sage.impacts.clear()
		creek.reset_impacts()
	camera.offset = Vector2.ZERO
	var picked: Array[Dictionary] = []
	for raw: Dictionary in _chart_data["notes"]:
		if float(raw["time_ms"]) < from_ms:
			continue
		if endless_range!=Vector2.ZERO and (float(raw["time_ms"])<endless_range.x or float(raw["time_ms"])>=endless_range.y):
			continue
		if editor_chart.is_empty() and GameManager.practice_phrase >= 0 and float(raw["time_ms"]) >= float(_phrases[GameManager.practice_phrase]["end_ms"]):
			continue
		picked.append(raw)
	touch_input.reset()
	player.reset()
	judge_engine.setup(touch_input, picked)
	_spawn_notes()

func _build_route_curve() -> void:
	terrain.build_chart(_chart_data, chapter_index, endless_range != Vector2.ZERO)
	path_camera = PathCameraRig.new()
	path_camera.stable_anchor = true
	path_camera.configure(_camera_route_at)
	add_child(path_camera)
	if terrain.runner_track:
		_runner_back=RunnerScenery.new()
		_runner_back.track=terrain.runner_track
		add_child(_runner_back)
		_runner_front=RunnerScenery.new()
		_runner_front.track=terrain.runner_track
		_runner_front.foreground=true
		_runner_front.z_index=24
		add_child(_runner_front)
		terrain.hide()
	add_child(terrain)
	terrain.z_index = 1
	path_2d.curve = terrain.curve
	notes_layer.z_index = 22

func _camera_route_at(ms: float) -> Vector2:
	var point := terrain.position_at_time(ms)
	point.y = lerpf(terrain.ground_at(ms),point.y,short_jump_camera_follow)
	return point



func _spawn_notes() -> void:
	if _rhythm_lane: _rhythm_lane.configure(judge_engine.notes, _projected_route_at, _chart_data.get("hit_point_offset",JudgementLayout.default_value()))
	if _passage: _passage.reset_cast()
	for child: Node in notes_layer.get_children():
		child.queue_free()
	_note_nodes.clear()
	terrain.bamboo.clear()

	var curve: Curve2D = path_2d.curve
	var max_len: float = curve.get_baked_length()

	var bridge_offsets := {}
	if _passage and _passage.bridge_edit_range() != Vector2.ZERO:
		for source: Dictionary in _chart_data["notes"]:
			if source.has("bridge_offset"):
				bridge_offsets[int(source["id"])] = source["bridge_offset"]
	var volley: NoteObject
	for note: Dictionary in judge_engine.notes:
		var nid: int = int(note["id"])
		if bridge_offsets.has(nid): note["bridge_offset"] = bridge_offsets[nid]
		var t_ms: float = float(note["time_ms"])
		var dist: float = clampf(_time_ms_to_distance(t_ms), 0.0, max_len)
		var world_pos: Vector2 = curve.sample_baked(dist)
		var placed := note.has("route_offset")
		if placed:
			world_pos = ChartNote.route_position(terrain.position_at_time, t_ms, note["route_offset"])

		var local_trail: PackedVector2Array = PackedVector2Array()
		if str(note["type"]) == "hold":
			var dur_ms: float = float(note["duration_ms"])
			var steps: int = 12
			var pushes_straw: bool = _valley and note["enemy_type"] == "straw"
			var start_ground := terrain.soil_height(world_pos.x+NoteObject.STRAW_FOOT.x) if pushes_straw else 0.
			for i in range(steps + 1):
				var sample_t: float = t_ms + dur_ms * (float(i) / float(steps))
				var sample_d: float = clampf(_time_ms_to_distance(sample_t), 0.0, max_len)
				var sample_p: Vector2 = curve.sample_baked(sample_d)
				if placed: sample_p = ChartNote.route_position(terrain.position_at_time, sample_t, note["route_offset"])
				if pushes_straw:
					sample_p.y = world_pos.y + terrain.soil_height(sample_p.x+NoteObject.STRAW_FOOT.x) - start_ground
				local_trail.append(sample_p - world_pos)

		var node: NoteObject = NOTE_SCENE.instantiate() as NoteObject
		node.valley = _valley
		node.custom_lane = _rhythm_lane != null
		if _valley:
			var kind := str(note["enemy_type"])
			if kind == "bamboo":
				terrain.plant_bamboo(nid,world_pos,str(note["dir"]))
				node.planted_at = terrain.bamboo[nid]["cut"]
		notes_layer.add_child(node)
		if _chapter_paper:
			node.visibility_layer=CampaignPassage.ACTORS
			var departure := terrain.landing_near(t_ms)-world_pos if terrain.flight_at(t_ms)>.1 else Vector2.ZERO
			var story_finale := not GameManager.endless and nid == int(_chart_data["notes"].back()["id"])
			node.fighter = ChapterFighter.new(chapter_index,note,departure,story_finale, terrain.song_at_cue(CampaignRider.ENCOUNTER_MS))
			if node.fighter.horse:
				_passage.mounted.marks.append(node)
				_passage.mounted.starts.append(t_ms)
			if note["type"]=="parry":
				node.arrow_origins.resize(note["volley"].size())
				node.arrow_origins.fill(Vector2.INF)
		node.setup(note, world_pos, local_trail)
		if terrain.runner_track: node.trail_local_points.clear()
		_note_nodes[nid] = node
		if _valley and note["enemy_type"]=="leaf_fan":
			node.fan_source = _sage
			node.arrow_origins.resize(note["volley"].size())
			node.arrow_origins.fill(Vector2.INF)
		if _valley and note["enemy_type"]=="archer_volley":
			volley = node
			volley.prepare_archer(note["volley"],terrain)
		elif _valley and note["enemy_type"]=="archer_body":
			if volley and not placed and not volley.note_data.has("route_offset"):
				# The same archer shoots the volley and stays on his branch for the counter.
				node.prepare_archer(volley.note_data["volley"],terrain)
				volley.archer = null
				volley.arrow_origins = node.arrow_origins
			else: node.prepare_archer([],terrain)
			volley = null
		if node.fighter or node.archer:
			node.material=_paper_ink
	if _passage: _passage.prepare_cast(_note_nodes)


func editor_seek(ms: float, snap_camera: bool) -> void:
	if not editor_view_ready: return
	camera.make_current()
	if not Conductor.is_playing:
		Conductor.beat_grid = ChartBeatGrid.new(float(_chart_data["bpm"]), PackedFloat64Array(_chart_data.get("bar_starts_ms", [])))
		Conductor.song_time_ms = ms
		hud.on_beat(posmod(floori(Conductor.beat_grid.beat_at(ms)), 4))
	for node: NoteObject in _note_nodes.values():
		var end := float(node.note_data["time_ms"]) + float(node.note_data["duration_ms"])
		node.note_data["state"] = "missed" if ms > end + 180. else "pending"
	_render_song_frame(ms, 1.0 / 60.0, snap_camera)

var editor_overview := false
var editor_view_center := Vector2.ZERO
var editor_view_zoom := 1.0
var editor_follow := false

func editor_scene_texture(size: Vector2, zoom: float, pan: Vector2) -> Texture2D:
	if creek: return creek.editor_scene_overview(size, zoom, pan)
	if _passage: return _passage.editor_scene_overview(size, zoom, pan)
	return null

func editor_leave_scene_overview() -> void:
	if creek: creek.editor_leave_scene_overview()
	if _passage: _passage.editor_leave_scene_overview()

func editor_bounds() -> Rect2:
	var bounds := Rect2(terrain.samples[0], Vector2.ZERO)
	for sample in terrain.samples: bounds = bounds.expand(sample)
	for foot in terrain.footprints: bounds = bounds.expand(foot)
	for surface in terrain.soil: bounds = bounds.expand(surface)
	if terrain.quay_end.is_finite(): bounds = bounds.expand(terrain.quay_end + Vector2(RouteTerrain.QUAY_LENGTH, 0.0))
	for node: NoteObject in _note_nodes.values(): bounds = bounds.expand(node.route_point)
	return bounds.grow_individual(220.0, 360.0, 220.0, 180.0)

func editor_project(point: Vector2) -> Vector2:
	if not editor_overview:
		if creek: point = creek.project(point)
		elif _passage: point = _passage.area.position + _passage.project_actor(point)
	return get_canvas_transform() * point

func _process(delta: float) -> void:
	if not editor_chart.is_empty(): return
	# 屏幕震动衰减
	if _shake_intensity > 0.0:
		_shake_intensity = maxf(0.0, _shake_intensity - delta * 42.0)

	if not Conductor.is_playing or Conductor.is_paused:
		return

	var now_ms: float = maxf(0.0, Conductor.song_time_ms)
	if GameManager.editor_preview and now_ms >= float(GameManager.editor_session.get("end_ms", INF)):
		Conductor.stop_song()
		GameManager.return_home()
		return
	if GameManager.practice_phrase >= 0 and now_ms >= float(_phrases[GameManager.practice_phrase]["end_ms"]):
		_rewind(GameManager.practice_phrase, false)
		return
	_render_song_frame(now_ms, delta)

func _render_song_frame(now_ms: float, delta: float, snap_camera := false) -> void:
	if _performance: _performance.set_time(now_ms)
	var impact_age := clampf((now_ms-_strike_ms)/135.0,0,1)
	var shake := _shake_intensity*Vector2(.63*sin(now_ms*.064),.37*sin(now_ms*.079+1.2))
	camera.offset = _strike_axis*cos(impact_age*PI*1.38)*pow(1.-impact_age,2.)+shake
	camera.offset *= hit_camera_strength
	var motion_ms := now_ms
	if _valley:
		var cue_ms := terrain.cue_at_song(now_ms)
		player.salute_step = Player.salute_phase_at(cue_ms)
		if not terrain.motion_path: motion_ms = terrain.song_at_cue(Player.salute_motion_time(cue_ms))
	var dist: float = _time_ms_to_distance(motion_ms)
	path_follow.progress = dist
	player.set_running_motion(motion_ms,Conductor.get_ms_per_beat(),Conductor.speed,terrain,Conductor.beat_grid.beat_at(motion_ms))
	player.ground_angle = clampf((terrain.curve.sample_baked(dist+5.)-terrain.curve.sample_baked(maxf(0.,dist-5.))).angle(),-.55,.55)
	if endless_range != Vector2.ZERO: _update_chase_motion(now_ms, delta)

	# 根据 speed_segments 的 camera_anchor_x 定位摄像机（主角位于屏幕偏左 25%~30%）
	if GameManager.endless:
		_endless_anchor_bias = lerpf(_endless_anchor_bias, _endless_anchor_target, clampf(delta * 4.5, 0.0, 1.0))
	var anchor_x: float = _get_camera_anchor_x(now_ms)
	var vp_size: Vector2 = get_viewport_rect().size
	terrain.clock_ms = now_ms
	terrain.queue_redraw()
	if _valley:
		_sage.set_time(now_ms)
		_underbrush.travel = path_follow.position.x
		_underbrush.clock_ms = now_ms
		_underbrush.clearance = terrain.soil_height(path_follow.position.x) - terrain.ground_at(motion_ms)
		if _active_phrase >= 0:
			var waterside := bool(_phrases[_active_phrase].get("water",false))
			_underbrush.creek = move_toward(_underbrush.creek, 1.0 if waterside else 0.0, delta * 0.75)
		_underbrush.queue_redraw()
	var bank_pan := creek.bank_pan(now_ms) if _valley else 0.0
	var pan := Vector2(64., -26.) * bank_pan
	terrain.editor_overview = editor_overview
	if editor_view_ready:
		camera.zoom = Vector2.ONE * editor_view_zoom if editor_overview else Vector2.ONE
	if editor_overview:
		if editor_follow: editor_view_center = path_follow.global_position
		camera.offset = Vector2.ZERO
		camera.global_position = editor_view_center
	else:
		if snap_camera:
			camera.global_position = path_camera.seek(motion_ms, vp_size, anchor_x, terrain.canopy_camera_offset(motion_ms) + pan.y) + Vector2(pan.x, 0.)
		else:
			camera.global_position = path_camera.follow(motion_ms, vp_size, anchor_x, delta, terrain.canopy_camera_offset(motion_ms), pan)
	if snap_camera or editor_overview: camera.force_update_scroll()
	if _chapter_paper:
		camera.force_update_scroll()
		_position_chapter_paper(motion_ms, now_ms, vp_size / camera.zoom)
		_passage.visible = not editor_overview
		if editor_overview:
			_chapter_paper.show()
			_passage.world.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_passage.reflection.render_target_update_mode = SubViewport.UPDATE_DISABLED
		else:
			_passage.set_time(Conductor.song_time_ms if endless_range!=Vector2.ZERO else now_ms,Rect2(camera.get_screen_center_position()-vp_size*.5,vp_size),path_follow.position)
		if GameManager.endless: terrain.hide()

	if editor_overview:
		if creek:
			creek.hide()
			creek.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
			creek.reflected.render_target_update_mode = SubViewport.UPDATE_DISABLED
		player.position = Vector2.ZERO
		player.show()
		player.modulate.a = 1.0
		terrain.show()
		terrain.modulate.a = 1.0
		if _underbrush: _underbrush.modulate.a = 1.0
	elif _valley:
		creek.show()
		creek.set_view(now_ms,path_follow.position,Rect2(camera.position-vp_size*.5,vp_size),player,_sage)
		player.position = creek.project(path_follow.position)-path_follow.position
		player.modulate.a = creek.traveler_2d_alpha
		if _sage.visible:
			creek.place_painted_sage(_sage)
		terrain.visible = creek.coverage < .999
		terrain.modulate.a = creek.bank_foreground
		_underbrush.modulate.a = (1.0-creek.coverage)*creek.bank_foreground

	if _rhythm_lane and terrain.runner_track:
		_rhythm_lane.set_time(now_ms, player.global_position, note_approach_ms * GameManager.get_approach_multiplier())
	if _runner_back:
		_runner_back.set_frame(now_ms,camera.global_position,vp_size)
		_runner_front.set_frame(now_ms,camera.global_position,vp_size)

	# 更新当前乐句名称
	_update_active_phrase(now_ms)

	# 同步 Fever 状态给所有 NoteObject
	var cue_at := Vector2.ZERO
	var cue_radius := 0.0
	var cue_time := INF
	var next_cut := INF
	var late_cut_ms := GameManager.get_good_window_ms() if _valley else 65.0
	var next_dir := ""
	var sage_cue_claimed := false
	for key: Variant in _note_nodes.keys():
		var n_obj: NoteObject = _note_nodes[key] as NoteObject
		n_obj.editor_static = editor_overview
		if editor_overview:
			n_obj.position = n_obj.route_point
			n_obj.scale = Vector2.ONE
			n_obj.set_process(false)
			n_obj.show()
			n_obj.queue_redraw()
			continue
		if editor_view_ready: n_obj.set_process(true)
		if _valley and not _rhythm_lane and n_obj.note_data["enemy_type"] in ["hermit","leaf_fan"]:
			# Chart order is time order. The same sage changes cue after the current exchange resolves.
			n_obj.shared_cue_visible = not sage_cue_claimed and n_obj.note_data["state"] not in ["completed","missed"]
			if not n_obj.shared_cue_visible:
				n_obj.hide()
				continue
			sage_cue_claimed = true
		if _passage:
			n_obj.position=n_obj.route_point
			n_obj.projected_cue=Vector2.INF
		n_obj.is_fever_active = judge_engine.is_fever_active
		if _valley and n_obj.note_data["enemy_type"] in ["bamboo","straw"]:
			n_obj.cue_top_limit = camera.get_screen_center_position().y-vp_size.y*.37-n_obj.position.y
		if _valley and n_obj.note_data["enemy_type"] == "stone":
			n_obj.projected_cue = Vector2.INF
			n_obj.stone_turn = creek.coverage
			n_obj.position = creek.project(n_obj.route_point)
			n_obj.scale = Vector2.ONE*clampf(creek.depth_scale(n_obj.route_point.x),.76,1.2)
			if creek.coverage>.001 and absf(now_ms-float(n_obj.note_data["time_ms"]))<1200.:
				# Keep the landing marker on its own stone and above the arriving traveler.
				var hat := creek.joints["CrownTop"].global_position+Vector3.UP*.10
				var center := n_obj.to_global(n_obj.cue_center())
				var head := creek.camera.unproject_position(hat)/Vector2(creek.view.size)*creek.area.size+creek.area.position
				var clearance := 1.-smoothstep(54.,148.,absf(center.x-head.x))
				if creek.duel.contacts.has(float(n_obj.note_data["time_ms"])):
					var crown := creek.duel.joints["CrownTop"].global_position+Vector3.UP*.10
					head.y = minf(head.y,creek.camera.unproject_position(crown).y/creek.view.size.y*creek.area.size.y+creek.area.position.y)
					center.x = creek.camera.unproject_position(creek.duel.impact).x/creek.view.size.x*creek.area.size.x+creek.area.position.x
					clearance = 1.
				var cap := maxf(creek.area.position.y+creek.area.size.y*.165,head.y-73.)
				center.y = lerpf(center.y,minf(center.y,cap),clearance*creek.coverage)
				n_obj.projected_cue = n_obj.to_local(center)
		if n_obj.visible and not n_obj.note_data.has("route_offset") and str(n_obj.note_data["type"]) in ["parry","slash","frenzy"]:
			var until := float(n_obj.note_data["time_ms"]) + maxf(float(n_obj.note_data["duration_ms"]), 1400)
			if now_ms >= float(n_obj.note_data["time_ms"]) and now_ms <= until:
				n_obj.position = (terrain.curve.sample_baked(dist) if endless_range!=Vector2.ZERO else path_follow.position) + Vector2(92 if _valley else 36,0)
		if _valley and n_obj.note_data["enemy_type"] in ["archer_volley","leaf_fan"]:
			n_obj.guard_position = player.global_position+Vector2(43,-81)
			n_obj.projected_cue = n_obj.to_local(n_obj.guard_position+Vector2(0,-134))
		if _valley and n_obj.note_data["enemy_type"] == "hermit" and _sage.visible:
			var head := _sage.to_global(_sage.painted_joint(ValleyPuppet.HEAD))
			n_obj.projected_cue = n_obj.to_local(head+Vector2(0,-72))
		if _passage: _passage.update_note(n_obj,now_ms)
		if _rhythm_lane and terrain.runner_track and not n_obj.note_data.has("route_offset"):
			var event_ms := float(n_obj.note_data["time_ms"])
			if n_obj.note_data["type"] in ["hold","parry","slash","frenzy"] and now_ms > event_ms:
				event_ms=minf(now_ms,event_ms+maxf(float(n_obj.note_data["duration_ms"]),1400.))
			var forward := JudgementLayout.direction_at(_projected_route_at,event_ms)
			n_obj.position=_rhythm_lane.position_for_time(event_ms)-JudgementLayout.normal_at(forward)*_rhythm_lane.layout.offset.y
		if GameManager.endless and n_obj.note_data["rescue_role"] == "optional":
			n_obj.rescue_cue_enabled = judge_engine.chase_returning
		var eta := float(n_obj.note_data["time_ms"])-now_ms
		if n_obj.note_data["state"] not in ["completed","missed"]:
			var lead := eta
			var direction := str(n_obj.note_data["dir"])
			if n_obj.note_data["type"] == "slash":
				for sub: Dictionary in n_obj.note_data["sub_hits"]:
					if sub["state"] == "pending":
						lead = float(sub["time_ms"])-now_ms
						direction = sub["dir"]
						break
			if n_obj.note_data["enemy_type"] not in ["farewell", "chase_mark"] and n_obj.note_data["type"] in ["note","slash"] and lead >= -late_cut_ms and lead < minf(next_cut,170.):
				next_cut = lead
				next_dir = direction
		if not _rhythm_lane and n_obj.visible and n_obj.note_data["state"] not in ["completed","missed"] and eta<cue_time and eta<850:
			var badge := n_obj.cue_center()
			cue_at = n_obj.get_global_transform_with_canvas()*badge
			cue_radius = n_obj.scale.x*n_obj.cue_scale*57
			cue_time = eta
	if not editor_overview and _passage and _passage.cast_visible:
		_passage.hero.finish_hero_pose(now_ms,player)
		if GameManager.endless: _passage.reach_chase_passenger(now_ms)
	player.prepare_cut(next_dir,next_cut)
	if _rhythm_lane:
		if not terrain.runner_track:
			var origin := player.global_position
			var ring := _rhythm_lane.layout.target(origin, JudgementLayout.direction_at(_projected_route_at, now_ms))
			if _valley and not editor_overview and creek.coverage > 0.:
				for beat: float in creek.duel.contacts:
					var weight := creek.coverage * (1. - smoothstep(180., 620., absf(beat - now_ms)))
					if weight <= 0.: continue
					var uv := creek.camera.unproject_position(creek.duel.impact) / Vector2(creek.view.size)
					origin += (creek.area.position + uv * creek.area.size - ring) * weight
					break
			elif _passage and not editor_overview and not GameManager.endless:
				origin += _passage.rhythm_target(now_ms, ring) - ring
			_rhythm_lane.set_time(now_ms, origin, note_approach_ms * GameManager.get_approach_multiplier())
		cue_at = get_canvas_transform() * _rhythm_lane.target_position()
		cue_radius = 40.
	hud.protect_cue(cue_at,cue_radius)

	# Drive global audio-reactive shader uniforms smoothly (combo momentum & Fever gold-leaf aura).
	var target_combo: float = clampf(float(judge_engine.combo) / 36.0, 0.0, 1.0)
	var target_fever: float = 1.0 if judge_engine.is_fever_active else 0.0
	var rate_c: float = 1.0 - exp(-delta * 6.5)
	var rate_f: float = 1.0 - exp(-delta * (7.5 if target_fever > _fever_blend_smooth else 3.2))
	_combo_energy_smooth = lerpf(_combo_energy_smooth, target_combo, rate_c)
	_fever_blend_smooth = lerpf(_fever_blend_smooth, target_fever, rate_f)
	RenderingServer.global_shader_parameter_set(&"combo_energy", _combo_energy_smooth)
	RenderingServer.global_shader_parameter_set(&"fever_blend", _fever_blend_smooth)

	queue_redraw()


func _position_chapter_paper(motion_ms: float, now_ms: float, vp_size: Vector2) -> void:
	var paper_size := _chapter_paper.texture.get_size()
	_chapter_paper.scale = Vector2.ONE*maxf(vp_size.x/paper_size.x,vp_size.y/paper_size.y)*1.12
	var margin := (paper_size*_chapter_paper.scale-vp_size)*.5
	var progress := path_follow.progress_ratio
	_chapter_paper.position = camera.get_screen_center_position()+Vector2(margin.x*(.9-1.8*progress),clampf((terrain.ground_at(motion_ms)-590.)*.06,-margin.y,margin.y))
	(_chapter_paper.material as ShaderMaterial).set_shader_parameter("clock",now_ms*.001)

func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"combo_energy", 0.0)
	RenderingServer.global_shader_parameter_set(&"fever_blend", 0.0)


func _draw() -> void:
	if _runner_back: return
	var cam_pos: Vector2 = camera.global_position
	var vp: Vector2 = get_viewport_rect().size / camera.zoom

	var area := Rect2(cam_pos - vp * 0.5, vp)
	if not _chapter_paper and (not creek or not creek.visible or creek.coverage < 1.):
		var drift := Vector2(sin(path_follow.progress * 0.00007) * 18, 0)
		var tone := Color.WHITE
		var paper_rect := Rect2(area.position-Vector2(28,12)+drift,vp+Vector2(56,24))
		_draw_landscape(_backdrop,paper_rect,tone)
		if _valley and _previous_backdrop != null:
			var previous_alpha := 1.0 - clampf((Conductor.song_time_ms - _wash_started)/850.0,0,1)
			if previous_alpha > 0:
				_draw_landscape(_previous_backdrop,paper_rect,Color(1,1,1,previous_alpha))
		if _valley:
			draw_rect(area,Color("#f7e8ce32"))

func _draw_landscape(plate: AtlasTexture, rect: Rect2, tint: Color) -> void:
	if plate.atlas == ValleyArt.DAWN:
		var lift := rect.size.y*0.37
		var sky := Rect2(rect.position-Vector2(0,lift),rect.size)
		draw_texture_rect(plate,sky,false,tint)
		var mist := Color("#ebd2b0") * tint
		var fade_y := sky.end.y-sky.size.y*0.095
		var wash := PackedVector2Array([Vector2(sky.position.x,fade_y),Vector2(sky.end.x,fade_y),sky.end,Vector2(sky.position.x,sky.end.y)])
		draw_primitive(wash,PackedColorArray([Color(mist,0),Color(mist,0),mist,mist]),PackedVector2Array())
		draw_rect(Rect2(sky.position.x,sky.end.y,sky.size.x,lift),mist)
		return
	draw_texture_rect(plate,rect,false,tint)

func _time_ms_to_distance(target_ms: float) -> float:
	return terrain.sample_distance(target_ms)

func _time_ms_to_horizontal(target_ms: float) -> float:
	return RouteTerrain.horizontal_at(target_ms, _speed_segments)

func _get_camera_anchor_x(now_ms: float) -> float:
	return PathCameraRig.anchor_at(now_ms, _speed_segments, chapter_index, _endless_anchor_bias if GameManager.endless else 0.)

func _projected_route_at(ms: float) -> Vector2:
	var p := terrain.position_at_time(ms)
	if editor_overview: return p
	if creek: return creek.project(p)
	if _passage: return _passage.area.position + _passage.project_actor(p)
	return p

func _update_active_phrase(now_ms: float) -> void:
	if _seek_target >= 0 and now_ms < float(_phrases[_seek_target]["start_ms"]):
		hud.update_phrase("准备　·　" + str(_phrases[_seek_target]["name"]))
		return
	_seek_target = -1
	for i in range(_phrases.size()):
		var p := _phrases[i]
		if now_ms < float(p["start_ms"]) or now_ms >= float(p["end_ms"]):
			continue
		var opening := i == 0 and not _rhythm_lesson.is_empty()
		var demonstration_ms := Conductor.beat_grid.time_at(8.)
		var answer_end := Conductor.beat_grid.time_at(16.)
		var caption := str(p["name"])
		if opening and now_ms < answer_end:
			var cue := "先听" if now_ms < demonstration_ms else "跟拍"
			caption = "%s　·　%s" % [cue, _rhythm_lesson["name"]]
		hud.update_phrase(caption)
		if i != _active_phrase:
			_active_phrase = i
			_phrase_score = judge_engine.score
			_phrase_perfects = judge_engine.perfect_count
			_phrase_goods = judge_engine.good_count
			if _valley:
				var plate := 4 if i <= 1 else (1 if i == 3 or i == 4 else (2 if i >= 5 else 0))
				var next := ValleyArt.landscape(plate)
				if next.region != _backdrop.region or next.atlas != _backdrop.atlas:
					_previous_backdrop = _backdrop
					_wash_started = float(p["start_ms"])
					_backdrop = next
			if opening:
				var hint := str(_rhythm_lesson["count"])
				if _valley:
					hint += "　·　方向键出刀，空格格挡" if OS.has_feature("pc") else "　·　顺箭滑动，黄月牙按住"
				hud.set_lesson_hint(hint, now_ms / 1000., answer_end / 1000.)
			elif _valley:
				var hint := str(p["hint"])
				if not GameManager.endless: hud.set_lesson_hint(hint,(now_ms-float(p["start_ms"]))/1000.0)
			if editor_chart.is_empty() and not GameManager.editor_preview and not GameManager.endless and GameManager.practice_phrase == -1:
				GameManager.furthest_phrase = maxi(GameManager.furthest_phrase,i)
				if _chart_data["song_id"] != "demo_slice":
					SaveManager.mark_phrase(str(_chart_data["song_id"]), i)
			if not GameManager.endless and p.get("fill_fever", false):
				if _valley:
					judge_engine.fever_lesson_until_ms = float(p["end_ms"])
					if judge_engine.is_fever_active:
						judge_engine._activate_fever(now_ms)
				judge_engine._add_fever(JudgeEngine.MAX_FEVER, now_ms)
		return

func _play_sfx(stream: AudioStreamWAV, gain_db: float = 0.0, pitch: float = 1.0) -> void:
	if _sfx_player == null or stream == null:
		return
	if _sfx_playback == null:
		if not _sfx_player.playing:
			_sfx_player.play()
		_sfx_playback = _sfx_player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	if _sfx_playback != null:
		_sfx_playback.play_stream(stream, 0.0, gain_db, pitch)

func _hit_pitch(base: float = 1.0, combo_lift: bool = true) -> float:
	# Deterministic alternating micro-detune + tasteful combo/fever momentum lift.
	_sfx_hit_seq += 1
	var asym: float = 0.988 if (_sfx_hit_seq % 2 == 0) else 1.012
	var lift: float = 1.0
	if combo_lift and judge_engine != null:
		lift += minf(float(judge_engine.combo), 40.0) * 0.00055
		if judge_engine.is_fever_active:
			lift += 0.015
	return base * asym * lift


func _on_beat_changed(_beat_index: int, beat_in_measure: int) -> void:
	hud.on_beat(beat_in_measure)


func _on_judgement_made(note_id: int, result: String, detail: String, note_type: String, dir: String) -> void:
	if _rhythm_lane: _rhythm_lane.feedback(result)
	var caption := detail
	if note_id == _timing_note_id and result in ["perfect","good"]:
		caption = (caption+" · " if not caption.is_empty() else "")+_timing_caption
		_timing_note_id=-1
	hud.show_judgement(result, caption)
	var steel := false
	var light_impact := false
	if _note_nodes.has(note_id):
		var n_obj: NoteObject = _note_nodes[note_id] as NoteObject
		if n_obj.note_data["enemy_type"] == "chase_mark":
			n_obj.trigger_hit_feedback(result, dir)
			if result == "miss": _play_sfx(_sfx_miss, -8.)
			return
		if n_obj.note_data["enemy_type"] == "farewell":
			if result == "miss":
				_play_sfx(_sfx_miss, -3.)
				player.play_hurt()
			else:
				hud.show_judgement(result, "收刀送渡")
			return
		n_obj.trigger_hit_feedback(result,dir)
		light_impact=n_obj.is_light_impact()
		if _valley and detail == "完破弹列": return
		if _valley and result != "miss":
			var mark := n_obj.note_data
			var accent := _accompaniment.accompany(mark,result,detail,note_type,Conductor.song_time_ms)
			var grip := player.global_position+Vector2(19,-73)
			var target := grip+Vector2(92,-7)
			var n := 1
			var final_hit := false
			if mark["enemy_type"] == "bamboo":
				target = terrain.bamboo[note_id]["cut"]
				grip = player.global_position+Vector2({"right":Vector2(66,-103),"left":Vector2(-45,-105),
					"up":Vector2(55,-107),"down":Vector2(65,-76)}[dir])
				terrain.bamboo[note_id]["severed"] = Conductor.song_time_ms
			elif mark["enemy_type"] == "hermit" and _sage.visible:
				target = _sage.position+Vector2(0,-72)
			elif mark["enemy_type"] == "leaf_fan":
				target = n_obj.guard_position
			elif mark["enemy_type"] == "archer_body":
				target = n_obj.planted_at+Vector2(0,-68)
			if note_type == "slash":
				var hits: Array = mark["sub_hits"]
				for k in range(hits.size()):
					if hits[k]["state"] != "pending": n = k+1
				final_hit = hits[-1]["state"] == "hit"
			elif note_type == "frenzy":
				n = int(mark["frenzy_taps"])
				final_hit = n == int(mark["fever_max_taps"])
			elif mark["enemy_type"] == "archer_body":
				final_hit = true
			if final_hit:
				_strike_ms = Conductor.song_time_ms
				_strike_axis = Vector2.from_angle(player._dir_to_angle(dir))*(7.+4.*accent)
			if mark["enemy_type"]=="hermit":
				_sage.take_hit(Conductor.song_time_ms,1.55 if final_hit else 1.)
			if mark["enemy_type"] == "stone":
				creek.splash(n_obj.route_point,accent)
				creek.duel.register_hit(float(mark["time_ms"]),Conductor.song_time_ms)
				if creek.duel.contacts.has(float(mark["time_ms"])): _play_sfx(_sfx_duel)
			elif note_type != "hold" or detail == "收刀斩":
				_combat_ink.strike(grip,target,"bamboo" if mark["enemy_type"]=="bamboo" else note_type,dir,n,final_hit,accent)
		elif _passage and result!="miss":
			steel=_passage.strike(n_obj,note_type,dir,detail)
		elif result != "miss":
			_bursts.position = path_follow.position + Vector2(24,-65)
			_bursts.restart()
			_bursts.emitting = true
		elif _valley and n_obj.note_data["enemy_type"] == "stone":
			creek.splash(n_obj.route_point, .45)

	match result:
		"perfect":
			if not _valley: _play_sfx(_sfx_duel if steel else _sfx_perfect, 0.65 if steel else (-1.7 if light_impact else 0.35), _hit_pitch(1.03 if detail == "收刀斩" else 1.0))
			if note_type != "hold" or detail == "收刀斩":
				player.play_slash(dir)
			_shake_intensity = maxf(_shake_intensity, 2.0)
		"good":
			if not _valley: _play_sfx(_sfx_duel if steel else _sfx_good, -2.1, _hit_pitch(0.98, false))
			if note_type != "hold" or detail == "收刀斩":
				player.play_slash(dir)
			_shake_intensity = maxf(_shake_intensity, 1.5)
		"parry":
			if not _valley: _play_sfx(_sfx_parry, 1.2, _hit_pitch(1.02))
			player.play_parry()
			_shake_intensity = maxf(_shake_intensity, 5.0)
		"frenzy":
			if not _valley: _play_sfx(_sfx_perfect, 0.8, _hit_pitch(1.05))
			player.play_frenzy()
			_shake_intensity = maxf(_shake_intensity, 7.0)
		"miss":
			_play_sfx(_sfx_miss, -0.5, 0.97 if (_sfx_hit_seq % 2 == 0) else 1.02)
			player.play_hurt()
			_shake_intensity = maxf(_shake_intensity, 5.0)


func _on_hp_changed(current_hp: float, max_hp: float) -> void:
	hud.update_hp(current_hp, max_hp)


func _on_score_changed(score: int, combo: int, _max_combo: int) -> void:
	hud.update_score(score, combo)


func _on_fever_changed(energy: float, max_energy: float, is_active: bool, time_left_ms: float) -> void:
	hud.update_fever(energy, max_energy, is_active, time_left_ms)


func _on_fever_activated() -> void:
	player.is_fever = true
	_play_sfx(_sfx_fever)
	hud.show_judgement("frenzy", "气势满盈 · 斩意爆发!")
	_shake_intensity = 4.0


func _on_fever_ended() -> void:
	player.is_fever = false


func _on_hold_state_changed(is_holding: bool, dir: String) -> void:
	player.set_hold_push(is_holding, dir)


func _on_parry_deflected(_note_id: int, _shot_index: int) -> void:
	player.play_parry()


func _on_stroke_visual(start_pos: Vector2, end_pos: Vector2, _dir: String) -> void:
	var trail := Line2D.new()
	trail.width = 14
	trail.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	trail.material = _ink_material
	trail.default_color = Color("#ba8648") if judge_engine.is_fever_active else Ink.BLACK
	trail.add_point(get_canvas_transform().affine_inverse() * start_pos)
	trail.add_point(get_canvas_transform().affine_inverse() * end_pos)
	trail.z_index = 15
	add_child(trail)
	var tween := create_tween()
	tween.tween_property(trail,"modulate:a",0.0,0.24)
	tween.tween_callback(trail.queue_free)

func _on_player_defeated() -> void:
	Conductor.stop_song()
	touch_input.input_enabled = false
	notes_layer.visible = false
	if _rhythm_lane: _rhythm_lane.hide()
	if _performance: _performance.hide()
	if _passage: _passage.stop()
	if _combat_ink: _combat_ink.hide()
	if _valley:
		_sage.hide()
		creek.hide()
		terrain.show()
		terrain.modulate.a = 1.0
		player.modulate.a = 1.0
	hud.hide_performance()
	_bursts.emitting = false
	player.z_index = 100
	if GameManager.endless:
		player.modulate.a = 1.
		player.show()
	player.play_defeat()
	queue_redraw()


func _on_player_defeat_anim_finished() -> void:
	var summary: Dictionary = {}
	if GameManager.endless:
		if endless_result_provider.is_valid():
			summary = endless_result_provider.call()
		else:
			SaveManager.record_score("endless", judge_engine.score)
	hud.show_defeat_modal()
	if GameManager.endless:
		if not summary.is_empty():
			player.hide()
			hud.show_endless_watergate_result(summary)
		else:
			hud.show_endless_result(judge_engine.score, _laps, int(SaveManager.best_scores.get("endless", 0)))


func show_endless_harbor_result() -> void:
	Conductor.stop_song()
	touch_input.input_enabled = false
	hud.hide_performance()
	_on_player_defeat_anim_finished()


func _on_song_finished() -> void:
	if GameManager.editor_preview:
		GameManager.return_home()
		return
	if judge_engine.is_defeated or _stage_cleared:
		return
	if GameManager.practice_phrase >= 0:
		_rewind(GameManager.practice_phrase, false)
		return
	_stage_cleared = true
	touch_input.input_enabled = false
	hud.show_clear_modal(judge_engine.score, judge_engine.max_combo, judge_engine.perfect_count, judge_engine.good_count, judge_engine.miss_count)
	if _chart_data["song_id"] == "demo_slice":
		SaveManager.record_score("demo_slice", judge_engine.score)
		hud.show_demo_clear()
	else:
		var first := SaveManager.finish_chapter(GameManager.chapter, judge_engine.score)
		hud.show_reward(first, chapter_index, not _outro_id.is_empty())
		if not _outro_id.is_empty():
			if first:
				hud.reward_revealed.connect(_play_outro, CONNECT_ONE_SHOT)
			else:
				_play_outro()

func _on_pause_toggled(is_paused: bool) -> void:
	Conductor.set_paused(is_paused)
	touch_input.input_enabled = not is_paused
	if not is_paused: touch_input.flush_releases()


func _on_fever_orb_clicked() -> void:
	judge_engine.try_manual_activate_fever()


func _on_retry_requested() -> void:
	GameManager.practice_phrase = -1
	GameManager.restart_stage()

func _next_chapter() -> void:
	if GameManager.chapter < 5:
		GameManager.next_intro = GameManager.chapter + 1
	GameManager.return_home()

func _practice_menu() -> void:
	var last := maxi(GameManager.furthest_phrase, int(SaveManager.reached.get(_chart_data["song_id"], 0)))
	hud.show_practice(_phrases, mini(last, _phrases.size() - 1))

func _practice_start(index: int, rate: float) -> void:
	GameManager.practice_phrase = index
	GameManager.practice_rate = rate
	GameManager.restart_stage()

func _rewind(i: int, keep_damage: bool) -> void:
	var hp := judge_engine.hp
	var misses := judge_engine.miss_count
	var shield := judge_engine.shield_used
	var peak := judge_engine.max_combo
	var start := float(_phrases[i]["start_ms"])
	_reset_notes(start)
	if keep_damage:
		judge_engine.hp = hp
		judge_engine.shield_used = shield
		judge_engine.score = _phrase_score
		judge_engine.perfect_count = _phrase_perfects
		judge_engine.good_count = _phrase_goods
		judge_engine.miss_count = misses
		judge_engine.max_combo = peak
		hud.update_hp(hp, JudgeEngine.MAX_HP)
		hud.update_score(judge_engine.score, 0)
	_active_phrase = -1
	_seek_target = i
	touch_input.input_enabled = true
	Conductor.seek_to(maxf(0,start - 1400.0))

func set_endless_active(active: bool) -> void:
	process_mode=Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	visible=active
	hud.visible=active
	camera.enabled=active
	if active:
		camera.make_current()
		var ms := Conductor.song_time_ms
		path_follow.progress=terrain.sample_distance(ms)
		var size := get_viewport_rect().size
		camera.position=path_camera.seek(ms,size,_get_camera_anchor_x(ms),terrain.canopy_camera_offset(ms))
		camera.reset_smoothing()
		camera.force_update_scroll()
		_active_phrase=-1
		hud.refresh_settings()
	else:
		if creek:
			creek.view.render_target_update_mode=SubViewport.UPDATE_DISABLED
			creek.reflected.render_target_update_mode=SubViewport.UPDATE_DISABLED
		if _passage:
			_passage.world.render_target_update_mode=SubViewport.UPDATE_DISABLED
			_passage.reflection.render_target_update_mode=SubViewport.UPDATE_DISABLED


func load_endless_wave(wave_notes: Array[Dictionary]) -> void:
	_strike_ms = -1000
	_shake_intensity = 0.0
	camera.offset = Vector2.ZERO
	_active_phrase = -1
	_chase_hop_ms = -INF
	_chase_deck_ms = -INF
	_chase_choice_ms = -INF
	chase_deck = 0.
	chase_turn = 0.
	chase_bank = 0.
	judge_engine.reset_wave_notes(wave_notes, float(EndlessScore.LENGTH_MS), 0.0)
	player.is_fever = judge_engine.is_fever_active
	_spawn_notes()
	var ms := 0.0
	path_follow.progress = 0.
	var size := get_viewport_rect().size
	camera.position = path_camera.seek(ms,size,_get_camera_anchor_x(ms),terrain.canopy_camera_offset(ms))
	camera.reset_smoothing()
	camera.force_update_scroll()


func set_endless_boat_tier(tier: int) -> void:
	_chase_tier = tier
	_endless_anchor_target = float(3 - tier) * -.023


func _on_chase_move(action: String, direction: String, ms: float) -> void:
	match action:
		"choice":
			_chase_choice_ms = ms if direction == "left" else -INF
			hud.set_lesson_hint("回身接人" if direction == "left" else "沿前栈道赶船", 1.2)
		"vault", "board", "rope":
			_chase_hop_ms = ms
			if action != "vault": _chase_deck_ms = ms
			_play_sfx(_chase_step, -8.)
		"rescue":
			_play_sfx(_chase_step, -10., 1.2)


func _update_chase_motion(ms: float, delta: float) -> void:
	var age := ms - _chase_choice_ms
	chase_turn = smoothstep(0., 170., age) * (1. - smoothstep(700., 1160., age))
	var ahead := 54. * float(_chase_tier - 3)
	chase_offset = lerpf(chase_offset, ahead - 170. * chase_turn, 1. - exp(-delta * 5.))
	chase_bank = move_toward(chase_bank, 1. if judge_engine.chase_returning else 0., delta * 1.45)
	var jump := (ms - _chase_hop_ms) / 480.
	chase_lift = 0.
	if jump >= 0. and jump < 1.:
		chase_lift = -88. * sin(PI * jump)
		player.jump_phase = jump
		var soles := InkRun.leap_key(jump, InkRun.LEAP_FEET)
		player.jump_feet[0] = Vector2(soles.x, soles.y)
		player.jump_feet[1] = Vector2(soles.z, soles.w)
	var deck_age := ms - _chase_deck_ms
	chase_deck = smoothstep(0., 480., deck_age) * (1. - smoothstep(4200., 5200., deck_age))

	var prompt := ""
	for note: Dictionary in judge_engine.notes:
		var lead := float(note["time_ms"]) - ms
		if lead > 2100.: break
		if note["state"] != "pending" or lead < -GameManager.get_good_window_ms(): continue
		match note["chase_action"]:
			"choice":
				prompt = "← 回身接人　　→ 抢到船头" if _chase_tier >= 2 else "→ 赶上下游跳板"
			"vault": prompt = "→ 跨过缆绳"
			"board": prompt = "↑ 跃上甲板"
			_:
				if note["rescue_role"] == "main" or (note["rescue_role"] == "optional" and judge_engine.chase_returning):
					prompt = "接手　" + str(note["rescue_label"])
		if not prompt.is_empty(): break
	if judge_engine.rope_qte_active:
		prompt = "↑ 第四拍抓绳　%d" % maxi(1, ceili((judge_engine.rope_beat_ms - ms) / Conductor.get_ms_per_beat()))
	hud.set_chase_prompt(prompt)


func _on_difficulty_cycled() -> void:
	GameManager.cycle_difficulty()
	hud.refresh_settings()


func _on_auto_fever_toggled() -> void:
	GameManager.set_auto_fever(not GameManager.auto_fever)
	hud.refresh_settings()
