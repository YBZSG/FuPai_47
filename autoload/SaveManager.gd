extends Node

## 本地 JSON 存档读写管理器（M1 基础设置与最高分持久化）

const SAVE_PATH: String = "user://fupai_save.json"

var best_scores: Dictionary = {}
var endless_records: Dictionary = {}
var chase_records: Dictionary = {}
var legacy_endless_score := 0


var has_story: bool = false
var village_learned := false
var seen_cutscenes: Dictionary = {}
var cleared: int = 0
var reached: Dictionary = {}

func _ready() -> void:
	load_data()

func start_story() -> void:
	has_story = true
	village_learned = false
	seen_cutscenes.clear()
	cleared = 0
	reached.clear()
	for id: String in Campaign.IDS:
		best_scores.erase(id)
	best_scores.erase("endless")
	endless_records.clear()
	chase_records.clear()
	legacy_endless_score = 0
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

func has_seen_cutscene(id: String) -> bool:
	return seen_cutscenes.has(id)

func mark_cutscene_seen(id: String) -> void:
	if not has_seen_cutscene(id):
		seen_cutscenes[id] = true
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
	GameManager.assist_mode = bool(data.get("assist_mode", false))
	GameManager.miss_in_corner = bool(data.get("miss_in_corner", false))
	village_learned = bool(data.get("village_learned", has_story))
	var seen: Variant = data.get("seen_cutscenes", {})
	seen_cutscenes = seen if seen is Dictionary else {}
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
	endless_records = data.get("endless_records", {}) if data.get("endless_records", {}) is Dictionary else {}
	chase_records = data.get("chase_records", {}) if data.get("chase_records", {}) is Dictionary else {}
	legacy_endless_score = int(data.get("legacy_endless_score", best_scores.get("endless", 0) if endless_records.is_empty() else 0))
	for record: Variant in endless_records.values():
		if record is Dictionary:
			legacy_endless_score = maxi(legacy_endless_score, int(record.get("best_score", 0)))


func save_data() -> void:
	var payload: Dictionary = {
		"has_story": has_story,
		"village_learned": village_learned,
		"seen_cutscenes": seen_cutscenes,
		"cleared": cleared,
		"reached": reached,
		"difficulty": int(GameManager.difficulty),
		"auto_fever": GameManager.auto_fever,
		"miss_in_corner": GameManager.miss_in_corner,
		"assist_mode": GameManager.assist_mode,
		"water_quality": int(GameManager.water_quality),
		"audio_offset_ms": GameManager.audio_offset_ms,
		"best_scores": best_scores,
		"endless_records": endless_records,
		"chase_records": chase_records,
		"legacy_endless_score": legacy_endless_score,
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


func get_endless_record(diff_key: String) -> Dictionary:
	var rec: Variant = chase_records.get(diff_key, {})
	if rec is Dictionary:
		return rec as Dictionary
	return {}


func record_endless_run(diff_key: String, score: int, rescued: int, piers: int, max_combo: int, rank: String, mod_mult: float) -> bool:
	var rec: Dictionary = get_endless_record(diff_key).duplicate()
	var prev_rescued: int = int(rec.get("best_boats", 0))
	var prev_piers: int = int(rec.get("best_piers", 0))
	var prev_score: int = int(rec.get("best_score", 0))
	var is_new: bool = (rescued > prev_rescued) or (rescued == prev_rescued and piers > prev_piers) or (rescued == prev_rescued and piers == prev_piers and score > prev_score)
	if is_new or rec.is_empty():
		rec["best_boats"] = rescued
		rec["best_piers"] = piers
		rec["best_score"] = score
	rec["best_combo"] = maxi(max_combo, int(rec.get("best_combo", 0)))
	rec["best_mod_mult"] = maxf(mod_mult, float(rec.get("best_mod_mult", 1.0)))
	var rank_order := ["问津", "初守", "秉灯", "定渡", "镇海", "长明"]
	var old_rank := str(rec.get("best_rank", "问津"))
	if rank_order.find(rank) >= rank_order.find(old_rank):
		rec["best_rank"] = rank
	chase_records[diff_key] = rec
	save_data()
	return is_new
