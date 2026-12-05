extends RefCounted

const BPM := 112.0
const SEC := 60.0 / BPM
const END := 224.0
const STARTS := [0, 40, 80, 120, 152, 188, 224]
const TITLES := ["竹径斩竹", "草人推手", "踏石过溪", "树梢接叶", "隐士试招", "金斩重奏"]
const GLYPHS := ["竹", "势", "渡", "叶", "试", "斩"]
const TOUCH_HINTS := [
	"红符进白环时，向箭头方向滑动",
	"沿箭头滑动，按住直到红色长线走完",
	"踩准溪石，沿红符箭头滑动",
	"黄月牙进环前按住，接下一串竹叶",
	"银三角进环时，依次向箭头方向滑动",
	"红符仍需定向滑动；金圆出现时连续点按",
]
const KEY_HINTS := [
	"红符进白环时，按对应方向键",
	"按住对应方向键，直到红色长线走完",
	"踩准溪石，按红符所指的方向键",
	"黄月牙进环前按住空格，接下一串竹叶",
	"银三角进环时，依次按对应方向键",
	"红符仍用方向键；金圆出现时连按空格",
]
const VECTORS := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
const SPEEDS := [106.0, 101.0, 107.0, 112.0, 98.0, 98.0]

static func section(beat: float) -> int:
	for i in range(1, STARTS.size()):
		if beat < STARTS[i]:
			return i - 1
	return 5

static func distance(beat: float) -> float:
	var result := 0.0
	for i in SPEEDS.size():
		result += clampf(beat - STARTS[i], 0.0, STARTS[i+1] - STARTS[i]) * SPEEDS[i]
	return result + minf(beat, 0.0) * SPEEDS[0] + maxf(beat - END, 0.0) * SPEEDS[-1]

static func height_at(meters: float) -> float:
	return 451.0 + 28.0 * sin(meters / 450.0) + 15.0 * sin(meters / 213.0)

# Slash events own their three sub-beats; the same phrase returns as two capped gold windows.
static func chart() -> Array[Dictionary]:
	var notes: Array[Dictionary] = []
	var dirs := [0, 3, 2, 1, 3, 0, 2, 3, 1, 0, 3]
	for i in 10:
		notes.append(note("note", [8,12,16,20,24,26,28,32,34,36][i], dirs[i]))
	for i in 5:
		var b: int = [44,52,60,68,74][i]
		notes.append(note("hold", b, [0,3,2,0,1][i], 3 if i < 4 else 2))
		notes.append(note("note", [48,56,64,72,78][i], dirs[i + 1]))
	for i in 11:
		notes.append(note("note", [84,88,92,96,98,100,104,108,110,112,116][i], dirs[i]))
	for i in 4:
		notes.append(note("blade", 124 + i * 8, 0, 2))
		if i < 3:
			notes.append(note("note", 128 + i * 8, dirs[i]))
	for start: int in [152,188]:
		for i in 5:
			notes.append(note("note", start + 4 + i * 4, dirs[i]))
		notes.append(note("slash", start + 28, 3, 2.5))
		notes.append(note("slash", start + 32, 3, 2.5))
	return notes

static func note(kind: String, beat: float, dir: int, length := 0.0) -> Dictionary:
	return {"kind":kind, "b":beat, "dir":dir, "len":length, "mode":"", "state":"waiting",
		"finger":-1, "step":0, "taps":0, "last_grade":"", "flash_beat":-999.0}
