extends RefCounted

const Stage = preload("res://stage.gd")
const GOOD := 0.120 / Stage.SEC
const PERFECT := 0.060 / Stage.SEC
const SLASH_DIRS := [3, 2, 0]
signal judged(word: String, target: Dictionary)

var notes := Stage.chart()
var beat := 0.0
var score := 0
var hp := 5
var combo := 0
var best_combo := 0
var misses := 0
var energy := 0.0
var fever_end := -1.0
var auto_fever := true
var practice := false
var boss_started := false
var gift := false
var pressed := {}

func begin(start: float, training: bool, automatic: bool) -> void:
	beat = start
	practice = training
	auto_fever = automatic
	for e in notes:
		if e.b < start:
			e.state = "done"

func in_fever() -> bool:
	return beat < fever_end

func ignite() -> void:
	if energy >= 100 and not in_fever():
		fever_end = beat + 8
		energy = 0

func advance(now: float) -> void:
	beat = now
	if hp <= 0:
		return
	if now >= 152 and not boss_started:
		boss_started = true
		energy = 0
		fever_end = -1
	if now >= 214 and not gift:
		gift = true
		energy = 100
		if auto_fever:
			ignite()
	for e in notes:
		if e.state == "done":
			continue
		if e.b - GOOD > now:
			break
		if e.mode == "":
			e.mode = "fever" if in_fever() else "manual"
		if e.kind == "slash" and e.mode == "fever":
			if now > e.b + e.len:
				e.state = "done"
				if e.taps == 0:
					lose(e)
		elif e.mode == "fever":
			if now >= e.b:
				e.state = "done"
				success(e, "自动", 50, 0)
		elif e.kind == "blade":
			if now >= e.b:
				e.state = "done"
				if not pressed.is_empty():
					success(e, "接住", 100, 5)
				else:
					lose(e)
		elif e.kind == "hold" and e.state == "holding":
			if now >= e.b + e.len:
				e.state = "done"
				if pressed.has(e.finger):
					success(e, "收势", 50, 2.5)
				else:
					lose(e)
		elif now > e.b + e.step + GOOD:
			finish_unit(e)
			lose(e)
		if hp <= 0:
			break

func finish_unit(e: Dictionary) -> void:
	if e.kind == "slash":
		e.step += 1
		if e.step == SLASH_DIRS.size():
			e.state = "done"
	else:
		e.state = "done"

func down(id: int, tap := true) -> void:
	pressed[id] = true
	for e in notes:
		if e.state == "holding" and e.finger == -999:
			e.finger = id
			return
	if not tap:
		return
	for e in notes:
		if e.kind == "slash" and e.state != "done" and e.mode == "fever" and beat >= e.b - GOOD and beat <= e.b + e.len:
			e.taps += 1
			success(e, "狂斩", 100, 0)
			if e.taps == 3:
				e.state = "done"
			return

func swipe(direction: Vector2, id: int) -> void:
	var nearest: Dictionary = {}
	var closest := GOOD + 0.000001
	for e in notes:
		if e.state != "waiting" or e.mode != "manual" or e.kind == "blade":
			continue
		var delta := absf(beat - e.b - e.step)
		var dir: int = SLASH_DIRS[e.step] if e.kind == "slash" else e.dir
		var sector := roundi(direction.angle() / (PI / 4))
		if delta < closest and Vector2.RIGHT.rotated(sector * PI / 4).dot(Stage.VECTORS[dir]) > 0.70:
			closest = delta
			nearest = e
	if nearest.is_empty():
		return
	var grade := "极准" if closest <= PERFECT else "合拍"
	var points := 100 if closest <= PERFECT else 70
	if nearest.kind == "hold":
		nearest.state = "holding"
		nearest.finger = id
		success(nearest, grade, points / 2, 2.5)
	else:
		finish_unit(nearest)
		success(nearest, grade, points, 5)

func up(id: int) -> void:
	pressed.erase(id)
	for e in notes:
		if e.state == "holding" and e.finger == id:
			e.state = "done"
			lose(e)

func clear_contacts() -> void:
	pressed.clear()
	for e in notes:
		if e.state == "holding":
			e.finger = -999

func success(e: Dictionary, word: String, points: int, charge: float) -> void:
	score += points
	if word != "自动":
		combo += 1
		best_combo = maxi(best_combo, combo)
	if not in_fever():
		energy = minf(100, energy + charge)
		if auto_fever:
			ignite()
	e.last_grade = word
	e.flash_beat = beat
	judged.emit(word, e)

func lose(e: Dictionary) -> void:
	misses += 1
	combo = 0
	if not practice:
		hp -= 1
	e.last_grade = "失拍"
	e.flash_beat = beat
	judged.emit("失拍", e)
