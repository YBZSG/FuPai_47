class_name EndlessStage
extends Node

const STAGE := preload("res://scenes/gameplay/GameStage.tscn")
const PIER_ENDS := [32000., 64000., 112000.]
const PLANS := ["leg_1", "leg_2", "leg_3"]
const PIERS := ["水门石街", "连桥河段", "浮桥关口", "灯港"]

var score := EndlessScore.new()
var stage: GameStage
var chart_data: Dictionary
var current_boat := -1
var boats_sent := 0
var _pier := 0
var _prev_variant := 0
var _circuit_misses := 0
var _random := RandomNumberGenerator.new()
var _oar := BeatGenerator.create_valley_percussion("rim")
var _wood := BeatGenerator.create_valley_percussion("skin")

func _ready() -> void:
	var loading := SceneLoader.begin_scene_setup()
	if loading: await get_tree().process_frame
	chart_data = Campaign.chart(GameManager.current_chart_path)
	_random.seed = GameManager.endless_route_seed
	score.prepare(load(chart_data["audio_path"]) as AudioStream)
	if loading:
		SceneLoader.update_setup_progress(.12)
		await get_tree().process_frame

	stage = STAGE.instantiate() as GameStage
	stage.chapter_index = 5
	stage.endless_range = Vector2(0., float(EndlessScore.LENGTH_MS))
	stage.initial_endless_notes.assign(chart_data["legs"][PLANS[0]])
	stage.endless_result_provider = _build_result_summary
	add_child(stage)

	if loading:
		SceneLoader.finish_scene_setup()
		await SceneLoader.scene_revealed
	if not stage.endless_ready: await stage.endless_setup_finished
	stage.hud.harbor_exit_requested.connect(_finish_at_harbor)
	stage.judge_engine.villager_rescued.connect(_on_villager_aboard)
	stage.judge_engine.boat_position_changed.connect(func(tier: int, maximum: int, ropes: int, rope_ms: float) -> void:
		stage.set_endless_boat_tier(tier)
		stage.hud.set_chasing_boat_state(tier, maximum, ropes, rope_ms))
	var judge := stage.judge_engine
	stage.set_endless_boat_tier(judge.boat_tier)
	stage.hud.set_chasing_boat_state(judge.boat_tier, JudgeEngine.MAX_BOAT_TIER, judge.rope_charges, 0.)
	process_priority = 1
	Conductor.section_changed.connect(_enter_river)
	Conductor.beat_changed.connect(_on_beat)
	if loading:
		SceneLoader.finish_scene_setup()
		await SceneLoader.visibility_changed
	Conductor.play_endless(score, GameManager.audio_offset_ms)


func _process(_delta: float) -> void:
	if current_boat < 0 or not Conductor.is_playing or Conductor.is_paused: return
	_settle_piers(Conductor.song_time_ms)


func _settle_piers(ms: float) -> void:
	while _pier < PIER_ENDS.size() and ms >= PIER_ENDS[_pier] and not stage.judge_engine.is_defeated:
		boats_sent += 1
		_pier += 1
		stage.hud.set_stage_title("追舟　·　" + PIERS[_pier])
		stage.judge_engine.endless_pier_changed()
		if _pier == PIER_ENDS.size():
			var hint := stage.judge_engine.on_harbor_reached(stage.judge_engine.miss_count - _circuit_misses)
			stage.hud.set_harbor_available(true)
			stage.hud.set_lesson_hint(hint if not hint.is_empty() else "前方河道已亮灯", 2.0)


func _enter_river(index: int, _chapter: int) -> void:
	var judge := stage.judge_engine
	if index > 0:
		judge._update_notes(float(EndlessScore.LENGTH_MS))
		if judge.is_defeated: return
		_settle_piers(float(EndlessScore.LENGTH_MS))
		var variant := _random.randi_range(1, PLANS.size() - 1)
		if variant == _prev_variant: variant = 3 - variant
		_prev_variant = variant
		var next: Array[Dictionary] = []
		next.assign(chart_data["legs"][PLANS[variant]])
		stage.load_endless_wave(next)
	current_boat = index
	_pier = 0
	_circuit_misses = judge.miss_count
	GameManager.endless_window_scale = maxf(.80, 1. - index * .035)
	GameManager.endless_score_mult = 1. + index * .18
	GameManager.endless_auto_fever_scoring = index < 2
	stage.hud.set_stage_title("追舟　·　" + PIERS[0])
	stage.hud.set_harbor_available(false)
	_on_villager_aboard(judge.rescued_count, "", false)
	stage._passage.berth.fire = minf(.80, .18 + index * .14)


func _on_beat(index: int, beat: int) -> void:
	stage.hud.on_beat(beat)
	if index in [0, 63, 127, 223, 232]: stage._play_sfx(_oar, -10.)
	if index in [28, 96, 160, 192]: stage._play_sfx(_wood, -12.)


func _on_villager_aboard(total: int, label: String, _optional: bool) -> void:
	stage.hud.set_endless_boats(total, GameManager.endless_score_mult * GameManager.get_endless_mod_multiplier())
	if not label.is_empty(): stage.hud.set_lesson_hint(label + " · 已上船", 1.5)


func _finish_at_harbor() -> void:
	if _pier == PIER_ENDS.size() and Conductor.is_playing:
		stage.show_endless_harbor_result()


func _build_result_summary() -> Dictionary:
	var judge := stage.judge_engine
	var key := GameManager.get_difficulty_key()
	var rank := rank_for_boats(boats_sent, not GameManager.active_endless_mod_names().is_empty())
	var is_new := SaveManager.record_endless_run(key, judge.score, judge.rescued_count, boats_sent,
		judge.max_combo, rank, GameManager.get_endless_mod_multiplier())
	var rec := SaveManager.get_endless_record(key)
	return {
		"score": judge.score, "best_score": rec["best_score"],
		"rescued": judge.rescued_count, "best_rescued": rec["best_boats"],
		"piers": boats_sent, "closest_miss": judge.last_missed_rescue_hint,
		"max_combo": judge.max_combo, "perfect": judge.perfect_count, "good": judge.good_count, "miss": judge.miss_count,
		"rank": rank, "mods": GameManager.active_endless_mod_names(), "is_new_record": is_new,
	}


static func rank_for_boats(piers: int, has_mod: bool) -> String:
	if piers >= 14 and has_mod: return "长明"
	if piers >= 10: return "镇海"
	if piers >= 6: return "定渡"
	if piers >= 4: return "秉灯"
	if piers >= 2: return "初守"
	return "问津"
