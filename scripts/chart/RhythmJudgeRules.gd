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


## Original enemy cues resolve the nearest action first, then judge its direction.
## An active hold's release takes priority over a new attack.
static func select_classic(notes: Array[Dictionary], now_ms: float, window_ms: float, tail_only := false) -> Dictionary:
	var best := {}
	var distance := INF
	for note: Dictionary in notes:
		var kind := str(note.type)
		if kind == "hold" and note.state == "active" and note.end_note_state == "pending":
			var end_ms := float(note.time_ms) + float(note.duration_ms)
			if absf(now_ms - end_ms) <= window_ms:
				return {"kind":"tail", "note":note, "sub":{}, "error_ms":now_ms-end_ms}
		if tail_only or note.state in ["completed","missed"]: continue
		if kind in ["note","hold"] and note.state == "pending":
			var error := now_ms - float(note.time_ms)
			if absf(error) <= window_ms and absf(error) < distance:
				distance = absf(error)
				best = {"kind":kind, "note":note, "sub":{}, "error_ms":error}
		elif kind == "slash":
			for sub: Dictionary in note.sub_hits:
				var error := now_ms - float(sub.time_ms)
				if sub.state == "pending" and absf(error) <= window_ms and absf(error) < distance:
					distance = absf(error)
					best = {"kind":kind, "note":note, "sub":sub, "error_ms":error}
	return best
