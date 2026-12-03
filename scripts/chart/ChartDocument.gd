class_name ChartDocument
extends RefCounted

var data: Dictionary

func _init(source: Dictionary) -> void:
	data = source.duplicate(true)

func to_dict() -> Dictionary:
	return data.duplicate(true)

## Only expand the original editor's v2 presentation bindings for playback.
## Chapter files keep all their authored fields, including inline cast and camera cues.
static func gameplay_data(source: Dictionary) -> Dictionary:
	var result := source.duplicate()
	var notes: Array = source["notes"].duplicate(source.has("performance"))
	notes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["time_ms"] == b["time_ms"]: return int(a["id"]) < int(b["id"])
		return float(a["time_ms"]) < float(b["time_ms"]))
	result["notes"] = notes
	if not source.has("performance"): return result
	var performance: Dictionary = source["performance"]
	var by_phrase: Dictionary = performance.get("phrase_bindings", {})
	var by_note: Dictionary = performance.get("note_bindings", {})
	for note: Dictionary in result["notes"]:
		for phrase: Dictionary in result["phrases"]:
			if float(phrase["start_ms"]) <= float(note["time_ms"]) and float(note["time_ms"]) < float(phrase["end_ms"]):
				note.merge(by_phrase.get(str(phrase.get("id", "")), {}))
				break
		note.merge(by_note.get(str(int(note["id"])), {}), true)
	return result
