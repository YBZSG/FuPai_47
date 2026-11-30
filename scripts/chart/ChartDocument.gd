class_name ChartDocument
extends RefCounted

var data: Dictionary = {}
var notes: Array[ChartNote] = []

func _init(source: Dictionary = {}) -> void:
	data = source.duplicate(true)
	for raw: Dictionary in data.get("notes", []):
		notes.append(ChartNote.new(raw))

func to_dict() -> Dictionary:
	var result := data.duplicate(true)
	result["notes"] = []
	for note: ChartNote in notes:
		result["notes"].append(note.to_dict())
	return result

func gameplay_data() -> Dictionary:
	# The compatibility snapshot lets existing terrain and visual adapters consume bindings.
	var result := to_dict()
	for note: Dictionary in result["notes"]:
		var binding := presentation_for(note)
		note.merge(binding, true)
	return result

func presentation_for(note: Dictionary) -> Dictionary:
	var performance: Dictionary = data.get("performance", {})
	var binding: Dictionary = {"enemy_type": "grunt"}
	for phrase: Dictionary in data.get("phrases", []):
		if float(note["time_ms"]) >= float(phrase["start_ms"]) and float(note["time_ms"]) < float(phrase["end_ms"]):
			binding.merge(performance.get("phrase_bindings", {}).get(str(phrase.get("id", "")), {}), true)
	binding.merge(performance.get("note_bindings", {}).get(str(int(note["id"])), {}), true)
	return binding.duplicate(true)
