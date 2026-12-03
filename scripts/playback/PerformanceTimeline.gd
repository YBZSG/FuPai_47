class_name PerformanceTimeline
extends RefCounted

var windows: Array[Dictionary] = []

func _init(performance: Dictionary = {}) -> void:
	var entering: Dictionary = {}
	for event: Dictionary in performance.get("events", []):
		if event["type"] == "enter_3d":
			entering = event
		elif not entering.is_empty():
			windows.append({"start_ms": float(entering["time_ms"]), "end_ms": float(event["time_ms"]), "clip_id": entering["clip_id"], "clip": performance["clips"][entering["clip_id"]]})
			entering = {}

func at(time_ms: float) -> Dictionary:
	# Recompute from absolute song time so practice, rewind and replay need no event cursor.
	for window: Dictionary in windows:
		if time_ms >= float(window["start_ms"]) and time_ms < float(window["end_ms"]): return window
	return {}
