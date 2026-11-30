class_name NoteRuntime
extends RefCounted

## A fresh mutable state for each playback. Never serialized.
static func create(raw: Dictionary, good_window_ms: float = 130.0) -> Dictionary:
	var note_type: String = str(raw.get("type", "note"))
	var time_ms: float = float(raw.get("time_ms", 0.0))
	var duration_ms: float = float(raw.get("duration_ms", 0.0))
	var item: Dictionary = {
		"id": int(raw.get("id", 0)),
		"type": note_type,
		"orig_type": note_type,
		"keep_silver": raw.get("keep_silver", false),
		"time_ms": time_ms,
		"duration_ms": duration_ms,
		"dir": str(raw.get("dir", "right")),
		"end_note_dir": str(raw.get("end_note_dir", "")),
		"fever_max_taps": int(raw.get("fever_max_taps", 10)),
		"state": "pending",
		"hold_touch_id": -1,
		"hold_body_done": false,
		"hold_last_tick_ms": time_ms,
		"end_note_state": "pending" if str(raw.get("end_note_dir", "")) != "" else "none",
		"parry_touch_id": -1,
		"parry_had_miss": false,
		"frenzy_taps": 0,
		"roll_offsets_ms": raw.get("roll_offsets_ms", []),
		"roll_played": {},
		"roll_slot": -1,
		"frenzy_end_ms": time_ms + maxf(duration_ms, 1400.0),
	}

	# Parry 弹列：将 duration_ms 均分为 4 发来弹
	if note_type == "parry":
		var volley: Array[Dictionary] = []
		var offsets: Array = raw.get("volley_offsets_ms",[0.0,duration_ms/3.0,duration_ms*2.0/3.0,duration_ms])
		for offset: Variant in offsets:
			volley.append({
				"time_ms": time_ms+float(offset),
				"state": "pending",
			})
		item["volley"] = volley

	# Slash 子拍列表
	if note_type == "slash":
		var sub_list: Array[Dictionary] = []
		var raw_subs: Array = raw.get("sub_hits", []) as Array
		var max_offset: float = 0.0
		for sub_var: Variant in raw_subs:
			var sub_dict: Dictionary = sub_var as Dictionary
			var off_ms: float = float(sub_dict.get("offset_ms", 0.0))
			max_offset = maxf(max_offset, off_ms)
			sub_list.append({
				"offset_ms": off_ms,
				"time_ms": time_ms + off_ms,
				"dir": str(sub_dict.get("dir", "up")),
				"state": "pending",
			})
		item["sub_hits"] = sub_list
		item["frenzy_end_ms"] = time_ms + maxf(max_offset + 500.0, 1400.0)
		if not item["roll_offsets_ms"].is_empty():
			item["frenzy_end_ms"] = time_ms + maxf(duration_ms,float(item["roll_offsets_ms"][-1])+good_window_ms)

	return item
