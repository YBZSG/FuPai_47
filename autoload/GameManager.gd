extends Node

## 全局游戏状态管理器：难度配置、Fever 开关、关卡流程

enum Difficulty {
	STORY,    ## 凡骨（剧情）
	STANDARD, ## 侠士（标准）
	HARDCORE, ## 斗士（硬核）
}
enum WaterQuality { AUTO, LIGHT, HIGH }

signal difficulty_changed(new_difficulty: Difficulty)
signal auto_fever_changed(enabled: bool)
signal water_quality_changed

var difficulty: Difficulty = Difficulty.STANDARD
var auto_fever: bool = true
var water_quality: WaterQuality = WaterQuality.AUTO
var audio_offset_ms: float = 0.0
var next_intro: int = -1
var chapter: int = 0
var endless: bool = false
var practice_phrase: int = -1
var practice_rate: float = 0.75
var furthest_phrase: int = 0
var current_chart_path: String = "res://data/charts/valley.json"


func _ready() -> void:
	var shortcuts := {&"ui_up": KEY_W, &"ui_left": KEY_A, &"ui_down": KEY_S, &"ui_right": KEY_D, &"ui_cancel": KEY_BACKSPACE}
	for action: StringName in shortcuts:
		var key := InputEventKey.new()
		key.keycode = shortcuts[action]
		InputMap.action_add_event(action,key)


func has_art(chapter_reward: int) -> bool:
	return SaveManager.cleared >= chapter_reward


func get_perfect_window_ms() -> float:
	return get_base_perfect_window_ms() + (10.0 if has_art(3) else 0.0)


func get_base_perfect_window_ms() -> float:
	match difficulty:
		Difficulty.STORY:
			return 90.0
		Difficulty.STANDARD:
			return 60.0
		Difficulty.HARDCORE:
			return 40.0
	return 60.0


func get_good_window_ms() -> float:
	match difficulty:
		Difficulty.STORY:
			return 180.0
		Difficulty.STANDARD:
			return 130.0
		Difficulty.HARDCORE:
			return 90.0
	return 130.0


func get_approach_multiplier() -> float:
	match difficulty:
		Difficulty.STORY:
			return 1.2
		Difficulty.STANDARD:
			return 1.0
		Difficulty.HARDCORE:
			return 0.85
	return 1.0


func get_damage_multiplier() -> float:
	match difficulty:
		Difficulty.STORY:
			return 0.5
		Difficulty.STANDARD:
			return 1.0
		Difficulty.HARDCORE:
			return 1.5
	return 1.0


func get_difficulty_name() -> String:
	match difficulty:
		Difficulty.STORY:
			return "凡骨"
		Difficulty.STANDARD:
			return "侠士"
		Difficulty.HARDCORE:
			return "斗士"
	return "侠士"


func set_difficulty(new_diff: Difficulty) -> void:
	difficulty = new_diff
	difficulty_changed.emit(difficulty)
	SaveManager.save_data()


func cycle_difficulty() -> void:
	var next_val: int = (int(difficulty) + 1) % 3
	set_difficulty(next_val as Difficulty)


func set_auto_fever(enabled: bool) -> void:
	auto_fever = enabled
	auto_fever_changed.emit(auto_fever)
	SaveManager.save_data()


func uses_geometric_water() -> bool:
	return water_quality == WaterQuality.HIGH or (water_quality == WaterQuality.AUTO and not OS.has_feature("mobile"))


func water_quality_caption() -> String:
	var level := "高" if uses_geometric_water() else "轻量"
	return "水面画质　自动（%s）" % level if water_quality == WaterQuality.AUTO else "水面画质　%s" % level


func cycle_water_quality() -> void:
	water_quality = ((int(water_quality) + 1) % WaterQuality.size()) as WaterQuality
	SaveManager.save_data()
	water_quality_changed.emit()


func restart_stage() -> void:
	Conductor.stop_song()
	get_tree().reload_current_scene()

func play_chapter(index: int, infinite: bool = false) -> void:
	if index == 0 and not infinite and not SaveManager.village_learned:
		get_tree().change_scene_to_file("res://scenes/menu/VillagePrelude.tscn")
		return
	chapter = index
	endless = infinite
	practice_phrase = -1
	furthest_phrase = 0
	current_chart_path = Campaign.path_for(chapter)
	get_tree().change_scene_to_file("res://scenes/gameplay/EndlessStage.tscn" if infinite else "res://scenes/gameplay/GameStage.tscn")

func return_home() -> void:
	Conductor.stop_song()
	practice_phrase = -1
	endless = false
	get_tree().change_scene_to_file("res://scenes/menu/MainMenu.tscn")

func play_original() -> void:
	chapter = 0
	endless = false
	practice_phrase = -1
	furthest_phrase = 0
	current_chart_path = "res://data/charts/demo_slice.json"
	get_tree().change_scene_to_file("res://scenes/gameplay/GameStage.tscn")
