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
var assist_mode := false
var miss_in_corner := false
var audio_offset_ms: float = 0.0
var next_intro: int = -1
var replay_story_once := false
var is_retrying := false
var chapter: int = 0
var endless: bool = false
var endless_route_seed: int
var endless_window_scale: float = 1.0
var endless_approach_scale: float = 1.0
var endless_damage_scale: float = 1.0
var endless_score_mult: float = 1.0
var endless_auto_fever_scoring: bool = true
var endless_mods: Dictionary = {
	"no_rope": false,
	"fade_arrows": false,
	"lone_blade": false,
	"strict_combo": false,
}
const ENDLESS_MOD_DEFS := [
	{"id": "no_rope", "name": "断绳", "bonus": 0.20, "desc": "不携备用绳，落至零档即收卷"},
	{"id": "fade_arrows", "name": "微光", "bonus": 0.15, "desc": "常规刀符临近淡隐"},
	{"id": "lone_blade", "name": "孤刀", "bonus": 0.20, "desc": "手动斩意，开局无护心符"},
	{"id": "strict_combo", "name": "一念", "bonus": 0.30, "desc": "良判亦断连"},
]
var practice_phrase: int = -1
var practice_rate: float = 0.75
var furthest_phrase: int = 0
const EDITOR_SCENE := "res://scenes/editor/ChartEditor.tscn"
var editor_session: Dictionary = {}
var editor_preview := false
var current_chart_path: String = "res://data/charts/valley.json"


func _ready() -> void:
	if OS.has_feature("web"):
		# Static meshes have no joint buffer. WebGL requires an unsigned default for the joint attribute.
		var canvas: JavaScriptObject = JavaScriptBridge.get_interface("document").getElementById("canvas")
		var gl: JavaScriptObject = canvas.getContext("webgl2")
		gl.vertexAttribI4ui(10, 0, 0, 0, 0)
	ThemeDB.get_project_theme().default_font = load("res://assets/fonts/LXGWWenKaiLite-Regular.ttf")
	var shortcuts := {&"ui_up": KEY_W, &"ui_left": KEY_A, &"ui_down": KEY_S, &"ui_right": KEY_D, &"ui_cancel": KEY_BACKSPACE}
	for action: StringName in shortcuts:
		var key := InputEventKey.new()
		key.keycode = shortcuts[action]
		InputMap.action_add_event(action,key)


func has_art(chapter_reward: int) -> bool:
	return SaveManager.cleared >= chapter_reward


func get_perfect_window_ms() -> float:
	var base := get_base_perfect_window_ms() + (10.0 if has_art(3) else 0.0)
	return base * endless_window_scale if endless else base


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
	var base := 130.0
	match difficulty:
		Difficulty.STORY:
			base = 180.0
		Difficulty.STANDARD:
			base = 130.0
		Difficulty.HARDCORE:
			base = 90.0
	return base * endless_window_scale if endless else base


func get_approach_multiplier() -> float:
	var base := 1.0
	match difficulty:
		Difficulty.STORY:
			base = 1.2
		Difficulty.STANDARD:
			base = 1.0
		Difficulty.HARDCORE:
			base = 0.85
	return base * endless_approach_scale if endless else base


func get_damage_multiplier() -> float:
	var base := 1.0
	match difficulty:
		Difficulty.STORY:
			base = 0.5
		Difficulty.STANDARD:
			base = 1.0
		Difficulty.HARDCORE:
			base = 1.5
	return base * endless_damage_scale if endless else base


func has_endless_mod(mod_id: String) -> bool:
	return endless and bool(endless_mods.get(mod_id, false))


func toggle_endless_mod(mod_id: String) -> void:
	if not endless_mods[mod_id] and active_endless_mod_names().size() >= 3:
		return
	endless_mods[mod_id] = not bool(endless_mods.get(mod_id, false))


func get_endless_mod_multiplier() -> float:
	var mult := 1.0
	for item: Dictionary in ENDLESS_MOD_DEFS:
		if bool(endless_mods.get(str(item["id"]), false)):
			mult += float(item["bonus"])
	return mult


func active_endless_mod_names() -> Array[String]:
	var names: Array[String] = []
	for item: Dictionary in ENDLESS_MOD_DEFS:
		if bool(endless_mods.get(str(item["id"]), false)):
			names.append(str(item["name"]))
	return names


func get_difficulty_key() -> String:
	match difficulty:
		Difficulty.STORY:
			return "story"
		Difficulty.STANDARD:
			return "standard"
		Difficulty.HARDCORE:
			return "hardcore"
	return "standard"


func reset_endless_runtime() -> void:
	endless_window_scale = 1.0
	endless_approach_scale = 1.0
	endless_damage_scale = 1.0
	endless_score_mult = 1.0
	endless_auto_fever_scoring = true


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


func uses_touch_ui() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")


func uses_geometric_water() -> bool:
	return water_quality == WaterQuality.HIGH or (water_quality == WaterQuality.AUTO and not uses_touch_ui())


func water_quality_caption() -> String:
	var level := "高" if uses_geometric_water() else "轻量"
	return "水面画质　自动（%s）" % level if water_quality == WaterQuality.AUTO else "水面画质　%s" % level


func cycle_water_quality() -> void:
	water_quality = ((int(water_quality) + 1) % WaterQuality.size()) as WaterQuality
	SaveManager.save_data()
	water_quality_changed.emit()


func restart_stage() -> void:
	if not editor_preview:
		is_retrying = true
		replay_story_once = false
	SceneLoader.open(get_tree().current_scene.scene_file_path, Campaign.landscape_path(chapter))

func should_play_intro(index: int) -> bool:
	if not SaveManager.has_story or endless or practice_phrase >= 0 or is_retrying: return false
	return replay_story_once or (index == SaveManager.cleared and not SaveManager.has_seen_cutscene(StoryScript.get_intro_id(index)))

func should_play_outro(index: int, is_first_clear: bool) -> bool:
	if not SaveManager.has_story or endless or practice_phrase >= 0 or is_retrying: return false
	return replay_story_once or (is_first_clear and not SaveManager.has_seen_cutscene(StoryScript.get_outro_id(index)))

func play_chapter(index: int, infinite: bool = false, with_story: bool = false) -> void:
	is_retrying = false
	replay_story_once = with_story
	if index == 0 and not infinite and not SaveManager.village_learned:
		SceneLoader.open("res://scenes/menu/VillagePrelude.tscn", "res://assets/art/story/ningcun_market.png")
		return
	chapter = 5 if infinite else index
	endless = infinite
	if infinite: endless_route_seed = randi()
	reset_endless_runtime()
	practice_phrase = -1
	furthest_phrase = 0
	current_chart_path = "res://data/charts/endless_chasing_boat.json" if infinite else Campaign.playable_path_for(chapter)
	SceneLoader.open("res://scenes/gameplay/EndlessStage.tscn" if infinite else "res://scenes/gameplay/GameStage.tscn", Campaign.landscape_path(chapter))

func preview_chart(session: Dictionary) -> void:
	practice_phrase = -1
	endless = false
	editor_session = session
	editor_session["previous_chapter"] = chapter
	chapter = maxi(0, Campaign.IDS.find(session["chart"]["song_id"]))
	editor_preview = true
	SceneLoader.open("res://scenes/gameplay/GameStage.tscn", Campaign.landscape_path(chapter))

func return_home() -> void:
	if editor_preview:
		editor_preview = false
		chapter = editor_session["previous_chapter"]
		SceneLoader.open(EDITOR_SCENE)
		return
	replay_story_once = false
	is_retrying = false
	practice_phrase = -1
	endless = false
	reset_endless_runtime()
	SceneLoader.open(SceneLoader.MAIN_MENU)

func play_original() -> void:
	replay_story_once = false
	is_retrying = false
	chapter = 0
	endless = false
	practice_phrase = -1
	furthest_phrase = 0
	current_chart_path = "res://data/charts/demo_slice.json"
	SceneLoader.open("res://scenes/gameplay/GameStage.tscn", Campaign.landscape_path(chapter))
