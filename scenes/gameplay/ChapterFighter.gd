class_name ChapterFighter
extends RefCounted

const STROKES := {
	"thrower":preload("res://assets/art/campaign/thrower_strokes.png"),
	"pole":preload("res://assets/art/campaign/pole_strokes.png"),
	"captain":preload("res://assets/art/campaign/captain_strokes.png"),
	"stockade_guard":preload("res://assets/art/campaign/stockade_guard_strokes.png"),
	"knife":preload("res://assets/art/campaign/knife_strokes.png"),
}
const HANDS := preload("res://assets/art/campaign/stroke_hands.json")
const CELL := Vector2(272,224)
const SOLES := Vector2(136,214)
const SHOE_X := 64.
const PAPER_SCALE := .89
var form := "thrower"
var paper_role: String
var horse := false
var launch_from := Vector2.ZERO
var finale := false
var hand := Vector2.ZERO
var painted := false
var paper_root := Vector2.ZERO
var paper_scale := 1.
var paper_sole_offsets := Vector2.ZERO
var paper_opacity := 1.
var air := 0.
var ascent := 0.
var load_weight := 0.
const COLUMNS := [-136.,-78.,-34.,0.,34.,78.,136.]
const ROWS := [-214.,-149.,-107.,-71.,-35.,-16.,0.,10.]
static var pose_grid := PackedVector2Array()
static var faces := PackedInt32Array()
var shape := PackedVector2Array()
var coords := PackedVector2Array()
var pebbles := PackedVector2Array()
var attacks := PackedFloat64Array()

func _init(chapter: int,data: Dictionary,launch: Vector2,last: bool, encounter_ms := CampaignRider.ENCOUNTER_MS) -> void:
	launch_from=launch
	var kind: String=data["enemy_type"]
	match chapter:
		1: form="pole" if kind in ["pole","elite"] else "thrower"
		2: form="thrower" if kind=="archer_volley" else "captain"
		3: form="knife"
		4,5:
			horse=not data.has("route_offset") and float(data["time_ms"])>=encounter_ms and data["type"]!="parry"
			if horse: form="general"
			elif kind in ["pole","elite"]: form="pole"
	finale=last and horse
	if GameManager.endless:
		horse = kind == "rider"
		form = "general" if horse else (kind if kind in ["knife","captain","pole"] else ("thrower" if data["type"]=="parry" else "pole"))
	match data["type"]:
		"parry":
			for shot: Dictionary in data["volley"]: attacks.append(float(shot["time_ms"])-NoteObject.ARROW_FLIGHT_MS)
		"slash":
			for stroke: Dictionary in data["sub_hits"]: attacks.append(float(stroke["time_ms"]))
		_:
			attacks.append(float(data["time_ms"]))
	if pose_grid.is_empty():
		for row in ROWS.size():
			for col in COLUMNS.size():
				pose_grid.append(Vector2(COLUMNS[col],ROWS[row]))
				if row==0 or col==0: continue
				var n := row*COLUMNS.size()+col
				var above := n-COLUMNS.size()
				faces.append_array(PackedInt32Array([above-1,above,n,above-1,n,n-1]))
	shape.resize(pose_grid.size())
	coords.resize(pose_grid.size())

func stroke_frame(ms: float) -> float:
	var next := attacks.bsearch(ms)
	var before := attacks[next-1] if next>0 else -INF
	var after := attacks[next] if next<attacks.size() else INF
	var gap := after-before
	if gap<650.:
		# Keep the weapon up across quick sub-beats. Both ends are the contact drawing.
		var u := (ms-before)/gap
		if u<.28: return lerpf(40.,48.,smoothstep(0.,.28,u))
		if u<.68: return lerpf(48.,32.,smoothstep(.28,.68,u))
		return lerpf(32.,40.,smoothstep(.68,1.,u))
	var tail := minf(360.,gap*.40)
	if ms-before<tail:
		var recovery := (ms-before)/tail
		if recovery<.27: return lerpf(40.,48.,smoothstep(0.,.27,recovery))
		return lerpf(48.,56.,smoothstep(.27,1.,recovery))
	var lead := minf(720. if form=="captain" else 540.,gap*.60)
	var age := ms-after
	if age< -lead: return 0.
	var hold_at := -lead*(.46 if form=="captain" else .30)
	var release := -72. if form=="captain" else -106.
	if age<hold_at: return 24.*smoothstep(-lead,hold_at,age)
	if age<release: return 24.+8.*smoothstep(hold_at,release,age)
	return 32.+8.*smoothstep(release,0.,age)

func palm_at(frame: int) -> Vector2:
	var point: Array=HANDS.data[paper_role][frame]
	return Vector2(point[0],point[1])

func paint(canvas: Node2D,note: NoteObject,opacity: float) -> void:
	if not painted: return
	var ms := Conductor.song_time_ms
	var pose := stroke_frame(ms)
	if note.note_data["type"]=="hold":
		var age := ms-attacks[0]
		var duration := float(note.note_data["duration_ms"])
		if age>=0. and age<=duration:
			pose=40.+5.*(.5-.5*cos(TAU*age/Conductor.get_ms_per_beat()))
		elif age>duration:
			var release := age-duration
			var last := 40.+5.*(.5-.5*cos(TAU*duration/Conductor.get_ms_per_beat()))
			pose=lerpf(last,56.,smoothstep(0.,280.,release))
	var key := roundi(pose)
	var hit_age := ms-note.feedback_ms
	var recoil := smoothstep(5.,74.,hit_age)*(1.-smoothstep(80.,265.,hit_age)) if note._grade!="miss" else 0.
	var light := note.is_light_impact()
	var reaction := InkRun.action_pose(&"light_hit" if light else &"hit",hit_age/(210. if light else 265.)) if note._grade!="miss" else Vector3.ZERO
	if light: recoil*=.64
	var frame := Transform2D(.045*recoil,Vector2.ONE*paper_scale,0.,paper_root)
	var rest := 1.-smoothstep(0.,17.,pose)*(1.-smoothstep(48.,56.,pose))
	var breath := sin(ms*.00285+float(note.note_data["id"])*2.1)
	var weight := Vector2(4.2*breath*rest+4.5*recoil+15.*reaction.y,1.8*cos(ms*.0033)*rest+18.*load_weight-95.*reaction.x)
	var reaching := smoothstep(-.64,.60,-ascent)
	hand=frame*paper_pose(palm_at(key),weight,reaching)
	canvas.draw_set_transform_matrix(frame)
	var sheet: Texture2D=STROKES[paper_role]
	var source := Vector2(key%8,floori(key/8.))*CELL
	for i in pose_grid.size():
		var p := pose_grid[i]
		shape[i]=paper_pose(p,weight,reaching)
		coords[i]=(source+(p+SOLES).clamp(Vector2.ONE*.5,CELL-Vector2.ONE*.5))/sheet.get_size()
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),faces,shape,
		PackedColorArray([Color(Color.WHITE,opacity*paper_opacity)]),coords,PackedInt32Array(),PackedFloat32Array(),sheet.get_rid())
	canvas.draw_set_transform(Vector2.ZERO)

func paper_pose(p: Vector2,weight: Vector2,reaching: float) -> Vector2:
	var trunk := smoothstep(0.,109.,-p.y)
	var boot := 1.-smoothstep(5.,94.,-p.y)
	var lead := 1.-smoothstep(-32.,26.,p.x)
	var tuck := lerpf(18.+26.*reaching,43.-34.*reaching,lead)
	var shift := weight*trunk
	shift.y += lerpf(paper_sole_offsets.x, paper_sole_offsets.y, inverse_lerp(-SHOE_X, SHOE_X, p.x)) * boot
	shift.y-=air*boot*tuck
	shift.x+=air*boot*(-p.x*.27-13.*lead*reaching)
	var ankle := Vector2(lerpf(61.,-54.,lead),-16.)
	var pitch := air*lerpf(lerpf(.62,.32,reaching),-lerpf(.36,.06,reaching),lead)
	shift+=((p-ankle).rotated(pitch)-(p-ankle))*(1.-smoothstep(12.,42.,-p.y))
	shift.x-=load_weight*9.*sin(PI*clampf(-p.y/109.,0.,1.))
	return p+shift
