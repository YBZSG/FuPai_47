class_name TouchInputManager
extends Node

## 全屏触控与鼠标模拟手势识别器
## 依赖 project.godot 开启 emulate_touch_from_mouse=true，统一处理 ScreenTouch / ScreenDrag。

signal swipe_detected(touch_id: int, dir: String, is_continue_swipe: bool, time_ms: float)
signal touch_pressed(touch_id: int, pos: Vector2, time_ms: float)
signal touch_released(touch_id: int, time_ms: float)
signal frenzy_tap(touch_id: int, time_ms: float)
signal stroke_visual(start_pos: Vector2, end_pos: Vector2, dir: String)

const KEY_DIRECTIONS := {KEY_UP:"up", KEY_DOWN:"down", KEY_LEFT:"left", KEY_RIGHT:"right", KEY_W:"up", KEY_S:"down", KEY_A:"left", KEY_D:"right"}
signal guard_changed(held: bool)

const PARRY_PREHOLD_MAX_MS: float = 1500.0
const FRENZY_DEBOUNCE_MS: float = 30.0
const SWIPE_SHORT_EDGE_RATIO: float = 0.04

var input_enabled: bool = true

## key: touch_id (int) -> Dictionary
var _pointers: Dictionary = {}
## key: touch_id (int) -> float (last frenzy tap time in ms)
var _last_tap_ms: Dictionary = {}
var _paused_releases: Array[int] = []
var _guard_intervals: Array[Dictionary] = []
var _guard_down := false


func reset() -> void:
	_pointers.clear()
	_last_tap_ms.clear()
	_paused_releases.clear()
	_guard_intervals.clear()
	_guard_down = false
	guard_changed.emit(false)


func _process(_delta: float) -> void:
	if not input_enabled or not Conductor.is_playing or Conductor.is_paused:
		return
	flush_releases()
	if not GameManager.assist_mode and _guard_down: _sync_guard()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not Conductor.is_playing or Conductor.is_paused:
		return

	if event is InputEventScreenTouch:
		var touch_ev: InputEventScreenTouch = event as InputEventScreenTouch
		_handle_touch(touch_ev)
	elif event is InputEventScreenDrag:
		var drag_ev: InputEventScreenDrag = event as InputEventScreenDrag
		_handle_drag(drag_ev)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and Conductor.is_paused and not event.pressed and _pointers.has(event.index):
		_release(event.index)
	if not event is InputEventKey: return
	var key := event as InputEventKey
	var code := key.keycode if key.keycode != 0 else key.physical_keycode
	var direction: String = KEY_DIRECTIONS.get(code, "")
	for dir: String in KEY_DIRECTIONS.values():
		if key.is_action("ui_"+dir):
			direction = dir
			break
	if code != KEY_SPACE and direction.is_empty(): return
	var id := -int(code)
	if not input_enabled or not Conductor.is_playing or Conductor.is_paused:
		if not key.pressed and _pointers.has(id): _release(id)
		return
	get_viewport().set_input_as_handled()
	if key.echo: return
	if key.pressed and not _pointers.has(id):
		var event_ms := Conductor.input_time_ms()
		_press(id, Vector2.ZERO, GameManager.assist_mode or code == KEY_SPACE, code != KEY_SPACE, event_ms)
		if code != KEY_SPACE: swipe_detected.emit(id,direction,false,event_ms)
		_sync_guard()
	elif not key.pressed and _pointers.has(id):
		_release(id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		for id: int in _pointers.keys(): _release(id)


func flush_releases() -> void:
	for id in _paused_releases:
		touch_released.emit(id,Conductor.song_time_ms)
	_paused_releases.clear()


func _handle_touch(ev: InputEventScreenTouch) -> void:
	if ev.pressed:
		_press(ev.index,ev.position,true,true)
		_sync_guard()
	elif _pointers.has(ev.index):
		_release(ev.index)


func _press(id: int,pos: Vector2,can_parry: bool,can_tap: bool,event_ms := NAN) -> void:
	var now := Conductor.input_time_ms() if is_nan(event_ms) else event_ms
	_pointers[id] = {
		"start_pos":pos, "last_anchor_pos":pos, "current_pos":pos, "press_time_ms":now,
		"swipe_locked":false, "can_parry":can_parry, "parry_engaged":false,
		"parry_expired":false, "hold_owner_id":-1, "hold_continue_ready":false,
	}
	touch_pressed.emit(id,pos,now)
	if can_tap and now-float(_last_tap_ms.get(id,-9999.)) >= FRENZY_DEBOUNCE_MS:
		_last_tap_ms[id] = now
		frenzy_tap.emit(id,now)


func _release(id: int) -> void:
	var now := Conductor.input_time_ms()
	if _pointers.has(id) and bool(_pointers[id]["can_parry"]):
		_guard_intervals.append({"id":id,"start_ms":_pointers[id]["press_time_ms"],"end_ms":now})
		if _guard_intervals.size() > 256: _guard_intervals.pop_front()
	_pointers.erase(id)
	_sync_guard()
	if Conductor.is_paused: _paused_releases.append(id)
	else: touch_released.emit(id,now)


func _sync_guard() -> void:
	var down := has_valid_parry_hold(Conductor.input_time_ms()) != -1
	if down != _guard_down:
		_guard_down = down
		guard_changed.emit(down)


func _handle_drag(ev: InputEventScreenDrag) -> void:
	var tid: int = ev.index
	if not _pointers.has(tid):
		return
	var ptr: Dictionary = _pointers[tid] as Dictionary
	ptr["current_pos"] = ev.position

	var threshold: float = _get_swipe_threshold_px()
	var now_ms: float = Conductor.input_time_ms()

	if not bool(ptr["swipe_locked"]):
		var delta_vec: Vector2 = ev.position - (ptr["start_pos"] as Vector2)
		if delta_vec.length() >= threshold:
			var dir: String = direction_for(delta_vec)
			ptr["swipe_locked"] = true
			ptr["last_anchor_pos"] = ev.position
			stroke_visual.emit(ptr["start_pos"] as Vector2, ev.position, dir)
			swipe_detected.emit(tid, dir, false, now_ms)
	elif bool(ptr["hold_continue_ready"]):
		# Hold 尾判续滑支持：按住结束后直接向 end_note_dir 续滑，无需抬手
		var cont_delta: Vector2 = ev.position - (ptr["last_anchor_pos"] as Vector2)
		if cont_delta.length() >= threshold:
			var cont_dir: String = direction_for(cont_delta)
			ptr["hold_continue_ready"] = false
			stroke_visual.emit(ptr["last_anchor_pos"] as Vector2, ev.position, cont_dir)
			swipe_detected.emit(tid, cont_dir, true, now_ms)


func _get_swipe_threshold_px() -> float:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var short_edge: float = minf(vp_size.x, vp_size.y)
	return maxf(short_edge * SWIPE_SHORT_EDGE_RATIO, 24.0)


static func direction_for(vec: Vector2) -> String:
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
		if not ptr.can_parry or float(ptr.press_time_ms) > now_ms: continue
		if not GameManager.assist_mode:
			if int(ptr.hold_owner_id) != -1: continue
			if not ptr.parry_engaged and now_ms - float(ptr.press_time_ms) > PARRY_PREHOLD_MAX_MS:
				ptr.parry_expired = true
				continue
		return tid
	return -1


func parry_pointer_between(start_ms: float, end_ms: float) -> int:
	# Keep released intervals too: a release delivered before the next frame must
	# not erase a guard that was held when a projectile actually arrived.
	for key: Variant in _pointers:
		var ptr: Dictionary = _pointers[key]
		if bool(ptr["can_parry"]) and float(ptr["press_time_ms"]) <= end_ms: return int(key)
	for interval: Dictionary in _guard_intervals:
		if float(interval["start_ms"]) <= end_ms and float(interval["end_ms"]) > start_ms:
			return int(interval["id"])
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
