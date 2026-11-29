extends Node

## 本地 JSON 存档读写管理器（M1 基础设置与最高分持久化）

const SAVE_PATH: String = "user://fupai_save.json"

var best_scores: Dictionary = {}


var has_story: bool = false
var village_learned := false
var cleared: int = 0
var reached: Dictionary = {}

func _ready() -> void:
	load_data()

func start_story() -> void:
	has_story = true
	village_learned = false
	cleared = 0
	reached.clear()
	for id: String in Campaign.IDS:
		best_scores.erase(id)
	best_scores.erase("endless")
	save_data()

func finish_chapter(index: int, points: int) -> bool:
	var first: bool = index == cleared
	if first:
		cleared = mini(index + 1, Campaign.IDS.size())
	var id: String = Campaign.IDS[index]
	best_scores[id] = maxi(points, int(best_scores.get(id, 0)))
	save_data()
	return first

func mark_phrase(id: String, phrase: int) -> void:
	if phrase > int(reached.get(id, 0)):
		reached[id] = phrase
		save_data()

func load_data() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed as Dictionary
	has_story = bool(data.get("has_story", false))
	village_learned = bool(data.get("village_learned", has_story))
	cleared = clampi(int(data.get("cleared", 0)), 0, Campaign.IDS.size())
	if data.get("reached") is Dictionary:
		reached = data["reached"]
	if data.has("difficulty"):
		var diff_int: int = clampi(int(data["difficulty"]), 0, 2)
		GameManager.difficulty = diff_int as GameManager.Difficulty
	if data.has("auto_fever"):
		GameManager.auto_fever = bool(data["auto_fever"])
	var saved_water_quality: Variant = data.get("water_quality", GameManager.WaterQuality.AUTO)
	GameManager.water_quality = GameManager.WaterQuality.AUTO
	if saved_water_quality in [GameManager.WaterQuality.AUTO, GameManager.WaterQuality.LIGHT, GameManager.WaterQuality.HIGH]:
		GameManager.water_quality = int(saved_water_quality) as GameManager.WaterQuality
	if data.has("audio_offset_ms"):
		GameManager.audio_offset_ms = clampf(float(data["audio_offset_ms"]), -200.0, 200.0)
	if data.has("best_scores") and typeof(data["best_scores"]) == TYPE_DICTIONARY:
		best_scores = data["best_scores"] as Dictionary


func save_data() -> void:
	var payload: Dictionary = {
		"has_story": has_story,
		"village_learned": village_learned,
		"cleared": cleared,
		"reached": reached,
		"difficulty": int(GameManager.difficulty),
		"auto_fever": GameManager.auto_fever,
		"water_quality": int(GameManager.water_quality),
		"audio_offset_ms": GameManager.audio_offset_ms,
		"best_scores": best_scores,
	}
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()


func record_score(song_id: String, score: int) -> void:
	var prev: int = int(best_scores.get(song_id, 0))
	if score > prev:
		best_scores[song_id] = score
		save_data()
