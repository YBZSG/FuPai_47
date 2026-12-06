class_name JudgeEngine
extends Node

## 核心判定引擎：处理五类音符判定、血量、Fever 能量、连击、得分与防作弊边缘逻辑

signal judgement_made(note_id: int, result: String, detail: String, note_type: String, dir: String)
signal seal_assisted(words: String)
signal hp_changed(current_hp: float, max_hp: float)
signal score_changed(score: int, combo: int, max_combo: int)
signal fever_changed(energy: float, max_energy: float, is_active: bool, time_left_ms: float)
signal fever_activated()
signal fever_ended()
signal player_defeated()
signal note_updated(note_data: Dictionary)
signal hold_state_changed(is_holding: bool, dir: String)
signal parry_deflected(note_id: int, shot_index: int)
signal boat_position_changed(tier: int, max_tier: int, rope_charges: int, rope_qte_left_ms: float)
signal villager_rescued(total_rescued: int, label: String, is_optional: bool)
signal chase_moved(action: String, direction: String, time_ms: float)

const MAX_HP: float = 100.0
const MAX_FEVER: float = 100.0
const MAX_BOAT_TIER: int = 4
const TIER_DROP_INVULN_MS: float = 600.0
const FEVER_DURATION_MS: float = 10000.0
const HOLD_EARLY_RELEASE_GRACE_MS: float = 150.0
const HOLD_BREAK_INVULN_MS: float = 500.0
const PARRY_HIT_INVULN_MS: float = 300.0

var hp: float = MAX_HP
var fever_energy: float = 0.0
var is_fever_active: bool = false
var _manual_fever := false
var fever_end_time_ms: float = 0.0
var fever_lesson_until_ms := 0.0
var _fever_length_ms := FEVER_DURATION_MS
var score: int = 0
var combo: int = 0
var max_combo: int = 0
var perfect_count: int = 0
var good_count: int = 0
var miss_count: int = 0
var is_defeated: bool = false

var notes: Array[Dictionary] = []

var _touch_input: TouchInputManager = null
var shield_used: bool = false
var retained_bonus: float = 0.0
var _invincible_until_ms: float = -1.0
var _parry_hit_invuln_until_ms: float = -1.0
var _active_hold_note_id: int = -1
var boat_tier: int = 3
var rope_charges: int = 1
var rope_qte_active: bool = false
var rope_qte_end_ms: float = 0.0
var rope_beat_ms: float = 0.0
var rescued_count: int = 0
var last_missed_rescue_hint: String = ""
var chase_returning := false
var _regained_lead := false
var _tier_invuln_until_ms: float = -1.0


func setup(touch_input: TouchInputManager, chart_notes: Array[Dictionary]) -> void:
	_touch_input = touch_input
	if not _touch_input.swipe_detected.is_connected(_on_swipe_detected):
		_touch_input.swipe_detected.connect(_on_swipe_detected)
	if not _touch_input.touch_released.is_connected(_on_touch_released):
		_touch_input.touch_released.connect(_on_touch_released)
	if not _touch_input.frenzy_tap.is_connected(_on_frenzy_tap):
		_touch_input.frenzy_tap.connect(_on_frenzy_tap)

	hp = MAX_HP
	shield_used = GameManager.has_endless_mod("lone_blade")
	retained_bonus = 0.0
	fever_energy = 0.0
	is_fever_active = false
	fever_end_time_ms = 0.0
	fever_lesson_until_ms = 0.0
	_fever_length_ms = FEVER_DURATION_MS
	score = 0
	combo = 0
	max_combo = 0
	perfect_count = 0
	good_count = 0
	miss_count = 0
	is_defeated = false
	_invincible_until_ms = -1.0
	_parry_hit_invuln_until_ms = -1.0
	_active_hold_note_id = -1
	boat_tier = 4 if GameManager.difficulty == GameManager.Difficulty.STORY else 3
	rope_charges = 0 if GameManager.has_endless_mod("no_rope") else (2 if GameManager.difficulty == GameManager.Difficulty.STORY else 1)
	rope_qte_active = false
	rope_qte_end_ms = 0.0
	endless_pier_changed()
	rescued_count = 0
	last_missed_rescue_hint = ""
	_tier_invuln_until_ms = -1.0
	if GameManager.endless:
		hp = float(boat_tier) / float(MAX_BOAT_TIER) * MAX_HP

	notes.clear()
	for raw: Dictionary in chart_notes:
		var item: Dictionary = _build_runtime_note(raw)
		notes.append(item)

	hp_changed.emit(hp, MAX_HP)
	score_changed.emit(score, combo, max_combo)
	fever_changed.emit(fever_energy, MAX_FEVER, is_fever_active, 0.0)
	if GameManager.endless:
		boat_position_changed.emit(boat_tier, MAX_BOAT_TIER, rope_charges, 0.0)


func continue_performance(previous: JudgeEngine, previous_end: float, start: float) -> void:
	hp=previous.hp
	score=previous.score
	combo=previous.combo
	max_combo=previous.max_combo
	perfect_count=previous.perfect_count
	good_count=previous.good_count
	miss_count=previous.miss_count
	shield_used=previous.shield_used
	retained_bonus=previous.retained_bonus
	fever_energy=previous.fever_energy
	var remaining := maxf(0.,previous.fever_end_time_ms-previous_end)
	is_fever_active=previous.is_fever_active and remaining>0.
	fever_end_time_ms=start+remaining
	_manual_fever=previous._manual_fever
	_fever_length_ms=previous._fever_length_ms
	_invincible_until_ms=start+maxf(0.,previous._invincible_until_ms-previous_end)
	_parry_hit_invuln_until_ms=start+maxf(0.,previous._parry_hit_invuln_until_ms-previous_end)
	hp_changed.emit(hp,MAX_HP)
	score_changed.emit(score,combo,max_combo)
	fever_changed.emit(fever_energy,MAX_FEVER,is_fever_active,remaining)


func reset_wave_notes(chart_notes: Array[Dictionary], previous_end: float, start: float) -> void:
	if _active_hold_note_id != -1 and _touch_input != null:
		_touch_input.release_hold_owner(_active_hold_note_id)
		_active_hold_note_id = -1
		hold_state_changed.emit(false, "")
	var remaining := maxf(0.0, fever_end_time_ms - previous_end)
	is_fever_active = is_fever_active and remaining > 0.0
	fever_end_time_ms = start + remaining
	_invincible_until_ms = start + maxf(0.0, _invincible_until_ms - previous_end)
	_parry_hit_invuln_until_ms = start + maxf(0.0, _parry_hit_invuln_until_ms - previous_end)
	_tier_invuln_until_ms = start + maxf(0.0, _tier_invuln_until_ms - previous_end)
	if rope_qte_active:
		rope_qte_end_ms = start + maxf(0.0, rope_qte_end_ms - previous_end)
		rope_beat_ms += start - previous_end
	notes.clear()
	for raw: Dictionary in chart_notes:
		notes.append(_build_runtime_note(raw))
	fever_changed.emit(fever_energy, MAX_FEVER, is_fever_active, remaining)


func endless_pier_changed() -> void:
	chase_returning = false
	_regained_lead = false


func _shift_boat_position(step: int) -> void:
	if step > 0:
		if _regained_lead or boat_tier >= MAX_BOAT_TIER: return
		_regained_lead = true
	boat_tier = clampi(boat_tier + step, 1, MAX_BOAT_TIER)
	hp = float(boat_tier) / MAX_BOAT_TIER * MAX_HP
	hp_changed.emit(hp, MAX_HP)
	boat_position_changed.emit(boat_tier, MAX_BOAT_TIER, rope_charges, 0.)


func on_harbor_reached(leg_misses: int) -> String:
	var msgs: Array[String] = []
	if leg_misses == 0 and boat_tier < MAX_BOAT_TIER:
		boat_tier += 1
		hp = float(boat_tier) / float(MAX_BOAT_TIER) * MAX_HP
		hp_changed.emit(hp, MAX_HP)
		msgs.append("顺水抢前 +1档")
	if not GameManager.has_endless_mod("no_rope") and rope_charges < 1:
		rope_charges = 1
		msgs.append("灯港补绳")
	if GameManager.has_art(2) and not GameManager.has_endless_mod("lone_blade") and shield_used:
		shield_used = false
		seal_assisted.emit("护心符重燃")
		msgs.append("护心重燃")
	boat_position_changed.emit(boat_tier, MAX_BOAT_TIER, rope_charges, 0.0)
	return " · ".join(msgs)


func on_boat_departed(boat_misses: int, boat_goods: int, boats_sent: int, recent_3_misses: int, local_ms: float) -> String:
	var note_text := ""
	if boat_misses == 0 and not GameManager.has_endless_mod("no_heal"):
		var heal := 15.0 if boat_goods == 0 else 10.0
		if hp >= MAX_HP - 0.01:
			var added := minf(25., MAX_FEVER - fever_energy)
			if is_fever_active:
				fever_end_time_ms += added / MAX_FEVER * _fever_length_ms
				_update_fever(local_ms)
			else:
				_add_fever(added, local_ms)
			note_text = "澄明" if boat_goods == 0 else "息气"
			note_text += " · 蓄意 +%d" % roundi(added) if added>=.5 else " · 斩意已满"
		else:
			heal = minf(heal, MAX_HP - hp)
			hp += heal
			hp_changed.emit(hp, MAX_HP)
			note_text = "澄明息气 +%d" % int(heal) if boat_goods == 0 else "息气 +%d" % int(heal)
	if boat_misses == 0 and boat_goods == 0:
		score += roundi(500.0 * GameManager.endless_score_mult * GameManager.get_endless_mod_multiplier())
		score_changed.emit(score, combo, max_combo)
	if boats_sent > 0 and boats_sent % 3 == 0 and recent_3_misses <= 3 and GameManager.has_art(2):
		if shield_used:
			shield_used = false
			if note_text == "":
				note_text = "护心符重燃"
			else:
				note_text += " · 护心重燃"
	return note_text

func _build_runtime_note(raw: Dictionary) -> Dictionary:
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
		"enemy_type": str(raw.get("enemy_type", "grunt")),
		"actor_lead_units": clampf(float(raw.get("actor_lead_units", 112.0)), 80.0, 112.0),
		"rescue_role": str(raw.get("rescue_role", "")),
		"rescue_label": str(raw.get("rescue_label", "")),
		"chase_action": str(raw.get("chase_action", "")),
		"chase_source": str(raw.get("chase_source", "")),
		"chase_lead_ms": float({"rear": 2850., "bridge": 4400., "boat": 4400., "shore": 2500.}.get(raw.get("chase_source", ""), 1750.)),
		"rescue_landed_ms": INF,
		"grace_tutorial": bool(raw.get("grace_tutorial", false)),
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

	if raw.has("portrait_path"): item["portrait_path"] = raw["portrait_path"]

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
			item["frenzy_end_ms"] = time_ms + maxf(duration_ms,float(item["roll_offsets_ms"][-1])+GameManager.get_good_window_ms())

	return item


func try_manual_activate_fever() -> bool:
	if is_defeated or is_fever_active:
		return false
	if fever_energy < MAX_FEVER:
		return false
	_activate_fever(Conductor.song_time_ms, true)
	return true


func _process(_delta: float) -> void:
	if is_defeated or not Conductor.is_playing or Conductor.is_paused:
		return

	var now_ms: float = Conductor.song_time_ms
	if GameManager.endless and rope_qte_active:
		var left_ms := maxf(0.0, rope_qte_end_ms - now_ms)
		boat_position_changed.emit(0, MAX_BOAT_TIER, rope_charges, left_ms)
		if now_ms >= rope_qte_end_ms:
			rope_qte_active = false
			is_defeated = true
			if last_missed_rescue_hint == "":
				last_missed_rescue_hint = "船尾脱节，未能抓住备用绳"
			hold_state_changed.emit(false, "")
			player_defeated.emit()
			return
	_update_fever(now_ms)
	_update_notes(now_ms)


func _update_fever(now_ms: float) -> void:
	if is_fever_active:
		var remaining: float = maxf(0.0, fever_end_time_ms - now_ms)
		fever_energy = clampf(remaining / _fever_length_ms, 0, 1) * MAX_FEVER
		fever_changed.emit(fever_energy, MAX_FEVER, true, remaining)
		if now_ms >= fever_end_time_ms:
			is_fever_active = false
			fever_energy = 0.0
			fever_changed.emit(0.0, MAX_FEVER, false, 0.0)
			fever_ended.emit()


func _update_notes(now_ms: float) -> void:
	var good_win: float = GameManager.get_good_window_ms()

	for note: Dictionary in notes:
		var state: String = str(note["state"])
		if now_ms >= float(note["rescue_landed_ms"]):
			note["rescue_landed_ms"] = INF
			rescued_count += 1
			villager_rescued.emit(rescued_count, note["rescue_label"], note["rescue_role"] == "optional")
		if state == "completed" or state == "missed":
			continue

		var ntype: String = str(note["type"])

		# Fever 期间将尚未结束的 Slash 自动转化为金色狂斩 (frenzy)
		if is_fever_active and ntype == "slash" and not note["keep_silver"]:
			var start_t: float = float(note["time_ms"])
			if now_ms >= start_t - 1200.0:
				note["type"] = "frenzy"
				ntype = "frenzy"
				note_updated.emit(note)

		match ntype:
			"note":
				var t: float = float(note["time_ms"])
				var rescue_role: String = str(note.get("rescue_role", ""))
				var rescue_label: String = str(note.get("rescue_label", ""))
				var action: String = note["chase_action"]
				if action == "choice" and now_ms > t + good_win:
					note["state"] = "completed"
					chase_returning = false
					chase_moved.emit("choice", "right", t)
					note_updated.emit(note)
				elif rescue_role == "optional" and not chase_returning and now_ms > t + good_win:
					note["state"] = "missed"
					last_missed_rescue_hint = "%s 留在岸台" % rescue_label
					note_updated.emit(note)
				elif action == "counter" and now_ms > t + good_win and _touch_input.has_valid_parry_hold(now_ms) != -1:
					note["state"] = "completed"
					good_count += 1
					judgement_made.emit(int(note["id"]), "parry", "架住 · 保位", "parry", str(note["dir"]))
					note_updated.emit(note)
				elif is_fever_active and rescue_role.is_empty() and action.is_empty() and now_ms > t + good_win:
					note["state"] = "completed"
					_fever_assist(note, 500., "斩意代击")
				elif now_ms > t + good_win:
					note["state"] = "missed"
					if not rescue_role.is_empty():
						last_missed_rescue_hint = "%s 未能接手" % rescue_label
					var dmg := 0.0 if bool(note.get("grace_tutorial", false)) else 10.0
					var reason := "稳住脚步" if dmg <= 0.0 else ("错过登船板" if action == "board" else "漏击")
					_apply_miss(int(note["id"]), reason, "note", str(note["dir"]), dmg, now_ms)
					note_updated.emit(note)

			"hold":
				_update_hold_note(note, now_ms, good_win)

			"parry":
				_update_parry_note(note, now_ms, good_win)

			"slash":
				_update_slash_note(note, now_ms, good_win)

			"frenzy":
				_update_frenzy_note(note, now_ms, good_win)


func _fever_assist(note: Dictionary, points: float, caption: String) -> void:
	if GameManager.endless:
		good_count += 1
		if GameManager.has_endless_mod("strict_combo"): combo = 0
	_add_score(points, 1., true)
	score_changed.emit(score, combo, max_combo)
	var suffix := " · 保势" if GameManager.endless and not GameManager.endless_auto_fever_scoring else " · 半分"
	judgement_made.emit(int(note["id"]), "good", caption + suffix, note["type"], note["dir"])


func _update_hold_note(note: Dictionary, now_ms: float, good_win: float) -> void:
	var state: String = str(note["state"])
	var start_t: float = float(note["time_ms"])
	var end_t: float = start_t + float(note["duration_ms"])
	var nid: int = int(note["id"])

	if state == "pending":
		if is_fever_active and now_ms > start_t + good_win:
			note["state"] = "completed"
			_fever_assist(note, 500.0 + float(note["duration_ms"]) * 0.25, "斩意代推")
		elif now_ms > start_t + good_win:
			note["state"] = "missed"
			_apply_miss(nid, "漏击", "hold", str(note["dir"]), 10.0, now_ms)
			note_updated.emit(note)
		return

	if state == "active":
		var body_done: bool = bool(note["hold_body_done"])
		if not body_done:
			# 持续按住期间按 500 分/秒 累分
			var last_tick: float = float(note["hold_last_tick_ms"])
			var dt_ms: float = maxf(0.0, minf(now_ms, end_t) - last_tick)
			if dt_ms >= 50.0:
				note["hold_last_tick_ms"] = minf(now_ms, end_t)
				var base_pts: float = 500.0 * (dt_ms / 1000.0)
				_add_score(base_pts, 1.0)

			# 在接近尾部时允许直接续滑触发 end_note_dir
			var end_dir: String = str(note["end_note_dir"])
			if end_dir != "" and now_ms >= end_t - good_win:
				var tid: int = int(note["hold_touch_id"])
				if tid != -1:
					_touch_input.enable_hold_continue_swipe(tid)

			if now_ms >= end_t:
				note["hold_body_done"] = true
				hold_state_changed.emit(false, "")
				if end_dir == "":
					note["state"] = "completed"
					_touch_input.release_hold_owner(nid)
					_active_hold_note_id = -1
					_add_score(500.0, 1.0)
					_add_fever(5.0, now_ms)
					judgement_made.emit(nid, "perfect", "推斩完结", "hold", str(note["dir"]))
					note_updated.emit(note)
		else:
			# 主体已完成，等待可选尾判 end_note_dir
			var end_state: String = str(note["end_note_state"])
			if end_state == "pending" and now_ms > end_t + good_win:
				note["end_note_state"] = "missed"
				note["state"] = "completed"
				_touch_input.release_hold_owner(nid)
				_active_hold_note_id = -1
				_apply_miss(nid, "收刀漏击", "hold", str(note["end_note_dir"]), 10.0, now_ms)
				note_updated.emit(note)


func _update_parry_note(note: Dictionary, now_ms: float, good_win: float) -> void:
	var volley: Array = note["volley"] as Array
	var nid: int = int(note["id"])
	var all_done: bool = true

	for i in range(volley.size()):
		var shot: Dictionary = volley[i] as Dictionary
		var s_state: String = str(shot["state"])
		if s_state != "pending":
			continue

		var shot_t: float = float(shot["time_ms"])
		if now_ms < shot_t - 45.0:
			all_done = false
			continue

		# Fever 期间刀光自动承接
		if is_fever_active and not GameManager.endless:
			shot["state"] = "parried"
			_on_parry_shot_success(note, i, now_ms)
			continue

		var p_tid: int = int(note["parry_touch_id"])
		var holding_ok: bool = false

		if p_tid != -1:
			if _touch_input.is_pointer_down(p_tid):
				holding_ok = true
			else:
				# 中途松手
				note["parry_touch_id"] = -1
				p_tid = -1

		if not holding_ok:
			var valid_tid: int = _touch_input.has_valid_parry_hold(now_ms)
			if valid_tid != -1:
				note["parry_touch_id"] = valid_tid
				_touch_input.mark_parry_engaged(valid_tid)
				holding_ok = true

		if holding_ok:
			shot["state"] = "parried"
			_on_parry_shot_success(note, i, now_ms)
		elif is_fever_active:
			shot["state"] = "parried"
			_fever_assist(note, 175., "斩意代挡")
			parry_deflected.emit(nid, i)
		elif now_ms > shot_t + minf(good_win * 0.65, 80.0):
			shot["state"] = "missed"
			note["parry_had_miss"] = true
			# 300ms 连续受击保护
			var dmg: float = 10.0 if now_ms >= _parry_hit_invuln_until_ms else 0.0
			if dmg > 0.0:
				_parry_hit_invuln_until_ms = now_ms + PARRY_HIT_INVULN_MS
			var reason: String = "预按超时" if _touch_input.is_any_parry_expired() else "未格挡"
			_apply_miss(nid, reason, "parry", "", dmg, now_ms)
		else:
			all_done = false

	if all_done:
		note["state"] = "completed"
		if not bool(note["parry_had_miss"]):
			_add_fever(8.0, now_ms)
			judgement_made.emit(nid, "parry", "完破弹列", "parry", "")
		note_updated.emit(note)


func _on_parry_shot_success(note: Dictionary, shot_idx: int, _now_ms: float) -> void:
	var nid: int = int(note["id"])
	note["state"] = "active"
	combo += 1
	max_combo = maxi(max_combo, combo)
	perfect_count += 1
	_add_score(350.0, 1.0)
	score_changed.emit(score, combo, max_combo)
	parry_deflected.emit(nid, shot_idx)
	judgement_made.emit(nid, "parry", "格挡", "parry", "")
	note_updated.emit(note)


func _update_slash_note(note: Dictionary, now_ms: float, good_win: float) -> void:
	var sub_hits: Array = note["sub_hits"] as Array
	var nid: int = int(note["id"])
	var all_resolved: bool = true

	for sub_var: Variant in sub_hits:
		var sub: Dictionary = sub_var as Dictionary
		if str(sub["state"]) != "pending":
			continue
		var hit_t: float = float(sub["time_ms"])
		if now_ms > hit_t + good_win:
			sub["state"] = "missed"
			# 漏单拍仅扣该拍血量，不中断后续子拍
			_apply_miss(nid, "连斩漏拍", "slash", str(sub["dir"]), 10.0, now_ms)
			note_updated.emit(note)
		else:
			all_resolved = false

	if all_resolved:
		note["state"] = "completed"
		note_updated.emit(note)


func _update_frenzy_note(note: Dictionary, now_ms: float, good_win: float) -> void:
	var start_t: float = float(note["time_ms"])
	var end_t: float = float(note["frenzy_end_ms"])
	if str(note["state"]) == "pending" and now_ms >= start_t - good_win:
		note["state"] = "active"
		note_updated.emit(note)
	if now_ms >= end_t:
		note["state"] = "completed"
		note_updated.emit(note)


func _on_swipe_detected(touch_id: int, dir: String, is_continue_swipe: bool, now_ms: float) -> void:
	if is_defeated or not Conductor.is_playing or Conductor.is_paused:
		return

	if GameManager.endless and rope_qte_active:
		if dir != "up" or absf(now_ms - rope_beat_ms) > GameManager.get_good_window_ms(): return
		rope_qte_active = false
		rope_charges = maxi(0, rope_charges - 1)
		boat_tier = 1
		hp = float(boat_tier) / float(MAX_BOAT_TIER) * MAX_HP
		_tier_invuln_until_ms = now_ms + 900.0
		hp_changed.emit(hp, MAX_HP)
		boat_position_changed.emit(boat_tier, MAX_BOAT_TIER, rope_charges, 0.0)
		chase_moved.emit("rope", dir, now_ms)
		judgement_made.emit(-1, "perfect", "抓住船尾绳！", "note", dir)
		return

	var good_win: float = GameManager.get_good_window_ms()
	if GameManager.endless and not is_continue_swipe and dir in ["left", "right"]:
		for note: Dictionary in notes:
			if note["chase_action"] != "choice" or note["state"] != "pending": continue
			var at := float(note["time_ms"])
			if now_ms < at - 1750. or now_ms > at + good_win: continue
			if dir == "left" and boat_tier < 2: return
			chase_returning = dir == "left"
			_shift_boat_position(-1 if chase_returning else 1)
			note["state"] = "completed"
			chase_moved.emit("choice", dir, now_ms)
			note_updated.emit(note)
			return

	# 1. 优先检查 Hold 尾判（支持续滑或抬手重滑）
	for note: Dictionary in notes:
		if str(note["type"]) != "hold":
			continue
		if str(note["state"]) != "active":
			continue
		var end_dir: String = str(note["end_note_dir"])
		if end_dir == "" or str(note["end_note_state"]) != "pending":
			continue
		var end_t: float = float(note["time_ms"]) + float(note["duration_ms"])
		var diff: float = absf(now_ms - end_t)
		if diff <= good_win:
			var nid: int = int(note["id"])
			note["hold_body_done"] = true
			hold_state_changed.emit(false, "")
			_touch_input.release_hold_owner(nid)
			_active_hold_note_id = -1
			if dir == end_dir:
				note["end_note_state"] = "hit"
				note["state"] = "completed"
				_apply_hit(nid, diff, 500.0, "hold", dir, "收刀斩", now_ms)
			else:
				note["end_note_state"] = "missed"
				note["state"] = "completed"
				_apply_miss(nid, "方向错误", "hold", end_dir, 10.0, now_ms)
			note_updated.emit(note)
			return

	# 如果是 Hold 续滑但未命中尾判，不误触发其他音符
	if is_continue_swipe:
		return

	# 2. 查找时间窗内最近的待判定目标（note / hold 起点 / slash 子拍）
	var best_kind: String = ""
	var best_note: Dictionary = {}
	var best_sub: Dictionary = {}
	var best_diff: float = good_win + 1.0

	for note: Dictionary in notes:
		var state: String = str(note["state"])
		if state == "completed" or state == "missed":
			continue
		var ntype: String = str(note["type"])

		if (ntype == "note" or ntype == "hold") and state == "pending":
			var diff: float = absf(now_ms - float(note["time_ms"]))
			if diff <= good_win and diff < best_diff:
				best_diff = diff
				best_kind = ntype
				best_note = note
		elif ntype == "slash":
			var subs: Array = note["sub_hits"] as Array
			for sub_var: Variant in subs:
				var sub: Dictionary = sub_var as Dictionary
				if str(sub["state"]) != "pending":
					continue
				var s_diff: float = absf(now_ms - float(sub["time_ms"]))
				if s_diff <= good_win and s_diff < best_diff:
					best_diff = s_diff
					best_kind = "slash"
					best_note = note
					best_sub = sub

	if best_kind == "":
		return

	var target_id: int = int(best_note["id"])

	if best_kind == "note":
		var target_dir: String = str(best_note["dir"])
		var rescue_role: String = str(best_note.get("rescue_role", ""))
		var rescue_label: String = str(best_note.get("rescue_label", ""))
		var action: String = best_note["chase_action"]
		if action == "choice" or (rescue_role == "optional" and not chase_returning): return
		if dir == target_dir:
			best_note["state"] = "completed"
			var detail_text := ""
			if not rescue_role.is_empty():
				best_note["rescue_landed_ms"] = float(best_note["time_ms"]) + Conductor.get_ms_per_beat()
				chase_moved.emit("rescue", dir, now_ms)
				detail_text = "接稳"
			elif action in ["vault", "board"]:
				chase_moved.emit(action, dir, now_ms)
				detail_text = "跃栏" if action == "vault" else "上船"
			elif action == "counter" and best_diff <= GameManager.get_perfect_window_ms():
				_shift_boat_position(1)
				chase_moved.emit(action, dir, now_ms)
			_apply_hit(target_id, best_diff, 1000.0, "note", dir, detail_text, now_ms)
		else:
			best_note["state"] = "missed"
			if rescue_role != "":
				last_missed_rescue_hint = "%s 接手失手" % rescue_label
			var dmg := 0.0 if bool(best_note.get("grace_tutorial", false)) else 10.0
			_apply_miss(target_id, "抢救失手 · 掉档" if rescue_role == "optional" else "方向错误", "note", target_dir, dmg, now_ms)
		note_updated.emit(best_note)

	elif best_kind == "hold":
		var target_dir: String = str(best_note["dir"])
		if dir == target_dir:
			best_note["state"] = "active"
			best_note["hold_touch_id"] = touch_id
			best_note["hold_last_tick_ms"] = now_ms
			_active_hold_note_id = target_id
			_touch_input.mark_hold_owner(touch_id, target_id)
			hold_state_changed.emit(true, dir)
			_apply_hit(target_id, best_diff, 500.0, "hold", dir, "推敌!", now_ms)
		else:
			best_note["state"] = "missed"
			_apply_miss(target_id, "方向错误", "hold", target_dir, 10.0, now_ms)
		note_updated.emit(best_note)

	elif best_kind == "slash":
		var target_dir: String = str(best_sub["dir"])
		if dir == target_dir:
			best_sub["state"] = "hit"
			_apply_hit(target_id, best_diff, 1000.0, "slash", dir, "连斩!", now_ms)
		else:
			# 错向仅判该子拍 Miss，不中断后续子拍
			best_sub["state"] = "missed"
			_apply_miss(target_id, "方向错误", "slash", target_dir, 10.0, now_ms)
		note_updated.emit(best_note)


func _on_touch_released(touch_id: int, now_ms: float) -> void:
	if is_defeated or not Conductor.is_playing or Conductor.is_paused:
		return

	for note: Dictionary in notes:
		if str(note["type"]) != "hold" or str(note["state"]) != "active":
			continue
		if int(note["hold_touch_id"]) != touch_id:
			continue
		if bool(note["hold_body_done"]):
			continue

		var nid: int = int(note["id"])
		var end_t: float = float(note["time_ms"]) + float(note["duration_ms"])
		var remaining_ms: float = end_t - now_ms

		note["hold_touch_id"] = -1
		_touch_input.release_hold_owner(nid)
		hold_state_changed.emit(false, "")

		# 终点前 <= 150ms 松手均算完整通过
		if remaining_ms <= HOLD_EARLY_RELEASE_GRACE_MS:
			note["hold_body_done"] = true
			if str(note["end_note_dir"]) == "":
				note["state"] = "completed"
				_active_hold_note_id = -1
				_add_score(500.0, 1.0)
				_add_fever(5.0, now_ms)
				judgement_made.emit(nid, "perfect", "推斩完结", "hold", str(note["dir"]))
			note_updated.emit(note)
		else:
			# 中途松手立刻中断，判 Miss -15 HP，赋予 500ms 无敌帧继续前进
			note["state"] = "missed"
			_active_hold_note_id = -1
			_invincible_until_ms = maxf(_invincible_until_ms, now_ms + HOLD_BREAK_INVULN_MS)
			_apply_miss(nid, "蓄力中断", "hold", str(note["dir"]), 15.0, now_ms, true)
			note_updated.emit(note)


func _on_frenzy_tap(_touch_id: int, now_ms: float) -> void:
	if is_defeated or not Conductor.is_playing or Conductor.is_paused:
		return

	var good_win: float = GameManager.get_good_window_ms()
	for note: Dictionary in notes:
		if str(note["type"]) != "frenzy":
			continue
		var state: String = str(note["state"])
		if state == "completed" or state == "missed":
			continue
		var start_t: float = float(note["time_ms"])
		var end_t: float = float(note["frenzy_end_ms"])
		if now_ms < start_t - good_win or now_ms > end_t:
			continue

		note["state"] = "active"
		var taps: int = int(note["frenzy_taps"]) + 1
		note["frenzy_taps"] = taps
		var offsets: Array = note["roll_offsets_ms"]
		if not offsets.is_empty():
			# 自由连点仍计入原有上限。每个谱点只有第一次踩中时奏出重音。
			var closest := -1
			var distance := minf(82.0,good_win)
			for slot in range(offsets.size()):
				var error := absf(now_ms-start_t-float(offsets[slot]))
				if error <= distance:
					closest = slot
					distance = error
			var played: Dictionary = note["roll_played"]
			note["roll_slot"] = -1
			if closest >= 0 and not played.has(closest):
				note["roll_slot"] = closest
				played[closest] = true
		var max_taps: int = int(note["fever_max_taps"])
		var nid: int = int(note["id"])

		if taps <= max_taps:
			combo += 1
			max_combo = maxi(max_combo, combo)
			perfect_count += 1
			_add_score(200.0, 1.0)
			score_changed.emit(score, combo, max_combo)
			judgement_made.emit(nid, "frenzy", "狂斩 x%d" % taps, "frenzy", "")
		else:
			# 达到上限后停止加分但保留斩击演出
			judgement_made.emit(nid, "frenzy", "极斩!", "frenzy", "")

		note_updated.emit(note)
		return


func _apply_hit(
	note_id: int,
	error_ms: float,
	base_score: float,
	note_type: String,
	dir: String,
	detail: String,
	now_ms: float
) -> void:
	var perfect := is_fever_active or error_ms <= GameManager.get_perfect_window_ms()
	if not perfect and GameManager.has_endless_mod("strict_combo"):
		combo = 0
	else:
		combo += 1
		max_combo = maxi(max_combo, combo)
	if perfect:
		var has_wind_help := not is_fever_active and error_ms > GameManager.get_base_perfect_window_ms()
		perfect_count += 1
		_add_score(base_score, 1.0)
		_add_fever(5.0, now_ms)
		score_changed.emit(score, combo, max_combo)
		judgement_made.emit(note_id, "perfect", detail, note_type, dir)
		if has_wind_help: seal_assisted.emit("听风符 · 宽判入极")
	else:
		good_count += 1
		_add_score(base_score, 0.6)
		_add_fever(3.0, now_ms)
		score_changed.emit(score, combo, max_combo)
		judgement_made.emit(note_id, "good", "一念断连" if GameManager.has_endless_mod("strict_combo") else detail, note_type, dir)


func _apply_miss(
	note_id: int,
	reason: String,
	note_type: String,
	dir: String,
	base_damage: float,
	now_ms: float,
	bypass_invuln: bool = false
) -> void:
	if GameManager.endless and rope_qte_active: return
	retained_bonus = minf(0.5, floorf(combo / 10.0) * 0.1) * 0.5 if GameManager.has_art(4) else 0.0
	combo = 0
	miss_count += 1
	score_changed.emit(score, combo, max_combo)

	if GameManager.endless:
		if base_damage > 0.0 and (bypass_invuln or now_ms >= _tier_invuln_until_ms):
			if GameManager.has_art(2) and not shield_used:
				shield_used = true
				reason = "护心符 · 保住船位"
			else:
				boat_tier = maxi(0, boat_tier - 1)
				_tier_invuln_until_ms = now_ms + TIER_DROP_INVULN_MS
				hp = float(boat_tier) / float(MAX_BOAT_TIER) * MAX_HP
				if boat_tier == 0:
					if rope_charges > 0:
						rope_qte_active = true
						var beat := Conductor.get_ms_per_beat()
						rope_beat_ms = (floorf(now_ms / beat) + 4.) * beat
						rope_qte_end_ms = rope_beat_ms + GameManager.get_good_window_ms()
						reason = "第四拍向上攀绳"
					else:
						if last_missed_rescue_hint == "":
							last_missed_rescue_hint = "船尾绳已用尽，灯船远去"
			hp_changed.emit(hp, MAX_HP)
			boat_position_changed.emit(boat_tier, MAX_BOAT_TIER, rope_charges, maxf(0.0, rope_qte_end_ms - now_ms) if rope_qte_active else 0.0)
		judgement_made.emit(note_id, "miss", reason, note_type, dir)
		if retained_bonus > 0.0: seal_assisted.emit("续势符留分")
		if boat_tier == 0 and not rope_qte_active and not is_defeated:
			is_defeated = true
			hold_state_changed.emit(false, "")
			player_defeated.emit()
		return

	if base_damage > 0.0 and (bypass_invuln or now_ms >= _invincible_until_ms):
		var actual_dmg: float = base_damage * GameManager.get_damage_multiplier()
		if GameManager.has_art(2) and not shield_used:
			shield_used = true
			reason = "护心符 · 抵消伤害"
		else:
			hp = maxf(0.0, hp - actual_dmg)
		hp_changed.emit(hp, MAX_HP)

	judgement_made.emit(note_id, "miss", reason, note_type, dir)
	if retained_bonus > 0.0: seal_assisted.emit("续势符留分")

	if hp <= 0.0 and not is_defeated:
		is_defeated = true
		hold_state_changed.emit(false, "")
		player_defeated.emit()


func _add_score(base_pts: float, judge_mult: float, assisted: bool = false) -> void:
	var combo_bonus: float = minf(0.5, floor(float(combo) / 10.0) * 0.1)
	var combo_mult: float = 1.0 + maxf(combo_bonus, retained_bonus)
	var fever_mult: float = 1.0
	if is_fever_active:
		fever_mult = 1.8 if (GameManager.endless and _manual_fever) else 1.5
	var endless_mult: float = 1.0
	if GameManager.endless:
		endless_mult = GameManager.endless_score_mult * GameManager.get_endless_mod_multiplier()
		if assisted and not GameManager.endless_auto_fever_scoring: return
		if not assisted and boat_tier >= MAX_BOAT_TIER:
			endless_mult *= 1.25
		elif not assisted and boat_tier == 1:
			endless_mult *= 1.20
	var gained: int = int(round(base_pts * judge_mult * combo_mult * fever_mult * endless_mult))
	score += gained


func _add_fever(amount: float, now_ms: float) -> void:
	if is_fever_active:
		return
	fever_energy = minf(MAX_FEVER, fever_energy + amount)
	fever_changed.emit(fever_energy, MAX_FEVER, false, 0.0)
	if fever_energy >= MAX_FEVER and GameManager.auto_fever and not GameManager.has_endless_mod("lone_blade"):
		_activate_fever(now_ms)


func _activate_fever(now_ms: float, manual: bool = false) -> void:
	_manual_fever = manual
	is_fever_active = true
	_fever_length_ms = maxf(FEVER_DURATION_MS, fever_lesson_until_ms - now_ms)
	fever_end_time_ms = now_ms + _fever_length_ms
	fever_changed.emit(MAX_FEVER, MAX_FEVER, true, _fever_length_ms)
	fever_activated.emit()
