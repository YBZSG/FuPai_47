class_name EndlessStage
extends Node

## 水门夜守无尽舞台：单水门场景 + 32 秒一船循环 + 敌群/战火/数值递进 + 送船息气回血

const STAGE := preload("res://scenes/gameplay/GameStage.tscn")

var score := EndlessScore.new()
var stage: GameStage
var _total_mult := 1.0
var _oar := BeatGenerator.create_valley_percussion("rim")
var _drum := BeatGenerator.create_valley_percussion("skin")
var _next_oar := -1
var chart_data: Dictionary = {}
var current_boat: int = -1
var boats_sent: int = 0
var _boat_start_misses: int = 0
var _boat_start_goods: int = 0
var _recent_misses: Array[int] = []


func _ready() -> void:
	var loading: bool = SceneLoader.begin_scene_setup()
	if loading:
		await get_tree().process_frame
	GameManager.chapter = 5
	GameManager.endless = true
	GameManager.reset_endless_runtime()
	chart_data = Campaign.chart("res://data/charts/endless_watergate.json")
	score.prepare()
	if loading:
		SceneLoader.update_setup_progress(.12)
		await get_tree().process_frame

	stage = STAGE.instantiate() as GameStage
	stage.chapter_index = 5
	stage.endless_range = Vector2(0.0, float(EndlessScore.LENGTH_MS))
	add_child(stage)

	process_priority = 1 # Settle the last input after the judge has processed it.
	stage.endless_result_provider = _build_result_summary

	Conductor.section_changed.connect(_enter_boat)
	Conductor.beat_changed.connect(_on_beat)
	if loading:
		SceneLoader.finish_scene_setup()
		await SceneLoader.visibility_changed
	Conductor.play_endless(score, GameManager.audio_offset_ms)


func _process(_delta: float) -> void:
	if current_boat < 0 or not Conductor.is_playing or Conductor.is_paused:
		return
	if current_boat >= 1 and _next_oar != current_boat and Conductor.song_time_ms >= 31750.:
		stage._play_sfx(_oar, -12., .87)
		_next_oar = current_boat
	var judge := stage.judge_engine
	if boats_sent <= current_boat and Conductor.song_time_ms >= EndlessScore.DEPART_MS and judge.notes[-1]["state"] in ["completed", "missed"] and not judge.is_defeated:
		_depart(Conductor.song_time_ms)


func _depart(local_ms: float) -> void:
	var judge := stage.judge_engine
	boats_sent = current_boat + 1
	# The adult and child board this ferry before its final beat.
	judge.rescued_count += 2
	stage._laps = boats_sent
	var misses := judge.miss_count - _boat_start_misses
	var goods := judge.good_count - _boat_start_goods
	_recent_misses.append(misses)
	if _recent_misses.size() > 3: _recent_misses.pop_front()
	var sum_misses := 0
	for count in _recent_misses: sum_misses += count
	var words := judge.on_boat_departed(misses, goods, boats_sent, sum_misses, local_ms)
	stage.hud.set_endless_boats(boats_sent, _total_mult)
	if not words.is_empty(): stage.hud.set_lesson_hint(words, 1.8)
	if misses == 0 and goods == 0: stage._passage.berth.golden_boat = current_boat


func _enter_boat(boat_index: int, _chapter: int) -> void:
	if current_boat >= 0 and boats_sent <= current_boat:
		# A slow frame can span both the last input window and the section boundary.
		stage.judge_engine._update_notes(EndlessScore.LENGTH_MS)
		if stage.judge_engine.is_defeated: return
		_depart(EndlessScore.LENGTH_MS)
	current_boat = boat_index
	_boat_start_misses = stage.judge_engine.miss_count
	_boat_start_goods = stage.judge_engine.good_count

	var profile := EndlessScore.boat_profile(boat_index)
	GameManager.endless_window_scale = float(profile["window_scale"])
	GameManager.endless_approach_scale = float(profile["approach_scale"])
	GameManager.endless_damage_scale = float(profile["damage_scale"])
	GameManager.endless_score_mult = float(profile["score_mult"])
	GameManager.endless_auto_fever_scoring = bool(profile["auto_fever_scoring"])

	var waves: Dictionary = chart_data["waves"]
	var chart_key: String = str(profile["chart_key"])
	var wave_notes: Array[Dictionary] = []
	for raw: Variant in waves[chart_key]:
		wave_notes.append(raw as Dictionary)

	stage.load_endless_wave(wave_notes, boat_index, profile)
	stage._passage.berth.boat_index = boat_index
	stage._passage.berth.fire = float(profile["fire_intensity"])
	_total_mult = GameManager.endless_score_mult * GameManager.get_endless_mod_multiplier()
	stage.hud.set_endless_boats(boats_sent, _total_mult)


func _on_beat(index: int, beat: int) -> void:
	stage.hud.on_beat(beat)
	match index:
		0, 1: stage._play_sfx(_oar, -6.5, .88 if beat==0 else .97)
		4, 5: stage._play_sfx(_drum, -7., .97)
		60, 61, 63: stage._play_sfx(_oar if index==63 else _drum, -7., .89 if index==63 else .97)


func _build_result_summary() -> Dictionary:
	var rank := EndlessStage.rank_for_boats(boats_sent, not GameManager.active_endless_mod_names().is_empty())
	var rescued := stage.judge_engine.rescued_count
	var is_new := SaveManager.record_endless_run(
		GameManager.get_difficulty_key(),
		stage.judge_engine.score,
		rescued,
		boats_sent,
		stage.judge_engine.max_combo,
		rank,
		GameManager.get_endless_mod_multiplier()
	)
	var rec := SaveManager.get_endless_record(GameManager.get_difficulty_key())
	return {
		"score": stage.judge_engine.score,
		"best_score": int(rec.get("best_score", stage.judge_engine.score)),
		"boats": boats_sent,
		"rescued": rescued,
		"best_rescued": int(rec["best_boats"]),
		"piers": boats_sent,
		"closest_miss": stage.judge_engine.last_missed_rescue_hint,
		"max_combo": stage.judge_engine.max_combo,
		"perfect": stage.judge_engine.perfect_count,
		"good": stage.judge_engine.good_count,
		"miss": stage.judge_engine.miss_count,
		"rank": rank,
		"mods": GameManager.active_endless_mod_names(),
		"is_new_record": is_new,
	}


static func rank_for_boats(boats: int, has_mod: bool) -> String:
	if boats >= 14 and has_mod:
		return "长明"
	if boats >= 10:
		return "镇海"
	if boats >= 6:
		return "定渡"
	if boats >= 4:
		return "秉灯"
	if boats >= 2:
		return "初守"
	return "问津"
