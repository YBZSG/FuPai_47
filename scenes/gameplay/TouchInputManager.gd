class_name TouchInputManager
extends Node

## 全屏触控与鼠标模拟手势识别器
## 依赖 project.godot 开启 emulate_touch_from_mouse=true，统一处理 ScreenTouch / ScreenDrag。

signal swipe_detected(touch_id: int, dir: String, is_continue_swipe: bool, time_ms: float)
signal touch_pressed(touch_id: int, pos: Vector2, time_ms: float)
signal touch_released(touch_id: int, time_ms: float)
signal frenzy_tap(touch_id: int, time_ms: float)
signal stroke_visual(start_pos: Vector2, end_pos: Vector2, dir: String)

const PARRY_PREHOLD_MAX_MS: float = 1500.0
const FRENZY_DEBOUNCE_MS: float = 30.0
const SWIPE_SHORT_EDGE_RATIO: float = 0.04

var input_enabled: bool = true

## key: touch_id (int) -> Dictionary
var _pointers: Dictionary = {}
## key: touch_id (int) -> float (last frenzy tap time in ms)
var _last_tap_ms: Dictionary = {}


func reset() -> void:
	_pointers.clear()
	_last_tap_ms.clear()


func _process(_delta: float) -> void:
	if not input_enabled or not Conductor.is_playing or Conductor.is_paused:
		return
	var now_ms: float = Conductor.song_time_ms
	for key: Variant in _pointers.keys():
		var ptr: Dictionary = _pointers[key] as Dictionary
		if not bool(ptr["parry_engaged"]) and not bool(ptr["parry_expired"]):
			var held_ms: float = now_ms - float(ptr["press_time_ms"])
			if held_ms > PARRY_PREHOLD_MAX_MS:
				ptr["parry_expired"] = true


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not Conductor.is_playing or Conductor.is_paused:
		return

	if event is InputEventScreenTouch:
		var touch_ev: InputEventScreenTouch = event as InputEventScreenTouch
		_handle_touch(touch_ev)
	elif event is InputEventScreenDrag:
		var drag_ev: InputEventScreenDrag = event as InputEventScreenDrag
		_handle_drag(drag_ev)


func _handle_touch(ev: InputEventScreenTouch) -> void:
	var tid: int = ev.index
	var now_ms: float = Conductor.song_time_ms

	if ev.pressed:
		_pointers[tid] = {
			"start_pos": ev.position,
			"last_anchor_pos": ev.position,
			"current_pos": ev.position,
			"press_time_ms": now_ms,
			"swipe_locked": false,
			"parry_engaged": false,
			"parry_expired": false,
			"hold_owner_id": -1,
			"hold_continue_ready": false,
		}
		touch_pressed.emit(tid, ev.position, now_ms)

		# 狂斩连点（单指 30ms 防抖冷却，支持双指交替）
		var prev_tap: float = float(_last_tap_ms.get(tid, -9999.0))
		if now_ms - prev_tap >= FRENZY_DEBOUNCE_MS:
			_last_tap_ms[tid] = now_ms
			frenzy_tap.emit(tid, now_ms)
	else:
		if _pointers.has(tid):
			_pointers.erase(tid)
		touch_released.emit(tid, now_ms)


func _handle_drag(ev: InputEventScreenDrag) -> void:
	var tid: int = ev.index
	if not _pointers.has(tid):
		return
	var ptr: Dictionary = _pointers[tid] as Dictionary
	ptr["current_pos"] = ev.position

	var threshold: float = _get_swipe_threshold_px()
	var now_ms: float = Conductor.song_time_ms

	if not bool(ptr["swipe_locked"]):
		var delta_vec: Vector2 = ev.position - (ptr["start_pos"] as Vector2)
		if delta_vec.length() >= threshold:
			var dir: String = _vector_to_dir(delta_vec)
			ptr["swipe_locked"] = true
			ptr["last_anchor_pos"] = ev.position
			stroke_visual.emit(ptr["start_pos"] as Vector2, ev.position, dir)
			swipe_detected.emit(tid, dir, false, now_ms)
	elif bool(ptr["hold_continue_ready"]):
		# Hold 尾判续滑支持：按住结束后直接向 end_note_dir 续滑，无需抬手
		var cont_delta: Vector2 = ev.position - (ptr["last_anchor_pos"] as Vector2)
		if cont_delta.length() >= threshold:
			var cont_dir: String = _vector_to_dir(cont_delta)
			ptr["hold_continue_ready"] = false
			stroke_visual.emit(ptr["last_anchor_pos"] as Vector2, ev.position, cont_dir)
			swipe_detected.emit(tid, cont_dir, true, now_ms)


func _get_swipe_threshold_px() -> float:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var short_edge: float = minf(vp_size.x, vp_size.y)
	return maxf(short_edge * SWIPE_SHORT_EDGE_RATIO, 24.0)


func _vector_to_dir(vec: Vector2) -> String:
	# 四向 ±45° 划分（凡骨与侠士/斗士均按主轴投影，清晰直观）
	if absf(vec.x) >= absf(vec.y):
		return "right" if vec.x >= 0.0 else "left"
	return "down" if vec.y >= 0.0 else "up"


func is_pointer_down(touch_id: int) -> bool:
	return _pointers.has(touch_id)


func has_valid_parry_hold(now_ms: float) -> int:
	for key: Variant in _pointers.keys():
		var tid: int = int(key)
		var ptr: Dictionary = _pointers[tid] as Dictionary
		if int(ptr["hold_owner_id"]) != -1:
			continue
		if bool(ptr["parry_engaged"]):
			return tid
		if not bool(ptr["parry_expired"]):
			var held_ms: float = now_ms - float(ptr["press_time_ms"])
			if held_ms <= PARRY_PREHOLD_MAX_MS:
				return tid
	return -1


func get_pointer_press_time_ms(touch_id: int) -> float:
	if not _pointers.has(touch_id):
		return -1.0
	var ptr: Dictionary = _pointers[touch_id] as Dictionary
	return float(ptr["press_time_ms"])


func is_any_parry_expired() -> bool:
	for key: Variant in _pointers.keys():
		var ptr: Dictionary = _pointers[key] as Dictionary
		if bool(ptr["parry_expired"]):
			return true
	return false


func mark_parry_engaged(touch_id: int) -> void:
	if _pointers.has(touch_id):
		var ptr: Dictionary = _pointers[touch_id] as Dictionary
		ptr["parry_engaged"] = true


func mark_hold_owner(touch_id: int, note_id: int) -> void:
	if _pointers.has(touch_id):
		var ptr: Dictionary = _pointers[touch_id] as Dictionary
		ptr["hold_owner_id"] = note_id
		ptr["last_anchor_pos"] = ptr["current_pos"]


func enable_hold_continue_swipe(touch_id: int) -> void:
	if _pointers.has(touch_id):
		var ptr: Dictionary = _pointers[touch_id] as Dictionary
		if not bool(ptr["hold_continue_ready"]):
			ptr["hold_continue_ready"] = true
			ptr["last_anchor_pos"] = ptr["current_pos"]


func release_hold_owner(note_id: int) -> void:
	for key: Variant in _pointers.keys():
		var ptr: Dictionary = _pointers[key] as Dictionary
		if int(ptr["hold_owner_id"]) == note_id:
			ptr["hold_owner_id"] = -1
			ptr["hold_continue_ready"] = false
