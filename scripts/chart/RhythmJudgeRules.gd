class_name RhythmJudgeRules
extends RefCounted

## Pure channel/time matching, shared by live input and deterministic replays.
static func select(notes: Array[Dictionary], direction: String, now_ms: float, window_ms: float, tail_only := false) -> Dictionary:
	var chosen: Dictionary = {}
	for note: Dictionary in notes:
		if note["state"] in ["completed", "missed"]: continue
		var kind := str(note["type"])
		if kind == "hold" and note["state"] == "active" and note["end_note_state"] == "pending" and note["end_note_dir"] == direction:
			chosen = _earlier(chosen, note, {}, "tail", float(note["time_ms"])+float(note["duration_ms"]), now_ms, window_ms)
		if tail_only: continue
		if kind in ["note", "hold"] and note["state"] == "pending" and note["dir"] == direction:
			if note.get("chase_action", "") == "choice": continue
			chosen = _earlier(chosen, note, {}, kind, float(note["time_ms"]), now_ms, window_ms)
		elif kind == "slash":
			for sub: Dictionary in note["sub_hits"]:
				if sub["state"] == "pending" and sub["dir"] == direction:
					chosen = _earlier(chosen, note, sub, "slash", float(sub["time_ms"]), now_ms, window_ms)
	return chosen


static func _earlier(current: Dictionary, note: Dictionary, sub: Dictionary, kind: String, at_ms: float, now_ms: float, window_ms: float) -> Dictionary:
	if absf(now_ms-at_ms) > window_ms: return current
	if not current.is_empty():
		if at_ms > float(current["event_ms"]): return current
		if at_ms == float(current["event_ms"]) and int(note["id"]) >= int(current["note"]["id"]): return current
	return {"kind":kind,"note":note,"sub":sub,"event_ms":at_ms,"error_ms":now_ms-at_ms}
