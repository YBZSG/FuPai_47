class_name ChartNote
extends RefCounted

## Authored rhythm data. No scene, enemy, renderer or judgement state.
const TYPES := ["note", "hold", "parry", "slash", "frenzy"]
const DIRECTIONS := ["up", "down", "left", "right"]
const FIELDS := ["id", "type", "time_ms", "duration_ms", "dir", "end_note_dir", "sub_hits", "volley_offsets_ms", "roll_offsets_ms", "fever_max_taps", "keep_silver"]
var data: Dictionary

func _init(source: Dictionary = {}) -> void:
	data = {}
	for field: String in FIELDS:
		if source.has(field):
			data[field] = source[field].duplicate(true) if source[field] is Array or source[field] is Dictionary else source[field]

func to_dict() -> Dictionary:
	return data.duplicate(true)
