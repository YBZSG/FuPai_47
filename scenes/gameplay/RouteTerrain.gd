class_name RouteTerrain
extends Node2D

const BAMBOO := preload("res://assets/art/valley_bamboo.png")
const MATURE_BAMBOO := preload("res://assets/art/valley_bamboo_mature.png")
var bamboo: Dictionary[int,Dictionary] = {}

const TREES := preload("res://assets/art/valley_grove.png")
const EARTH := preload("res://assets/art/mountain_earth.png")
const ROCK_WASH := preload("res://assets/art/valley_rock_wash.png")
const STONES := preload("res://assets/art/valley_stones.png")
const UNDERSTORY := preload("res://assets/art/valley_understory.png")
const MOSS_LEDGE := preload("res://assets/art/valley_moss_ledge.png")
const STRUCTURES := preload("res://assets/art/campaign_structures.png")
const BANK_FACES := preload("res://assets/art/campaign/bank_faces.png")
const ROAD_SURFACES := preload("res://assets/art/campaign/road_surfaces.png")
var chapter_style := -1
# 取图集实测的冠顶和根颈，单位为对应区域内的像素。
const FRAMES := [Rect2(12,103,615,461),Rect2(645,30,664,539),Rect2(26,612,557,566),Rect2(592,646,761,529)]
const CROWNS := [Vector2(265,16),Vector2(287,17),Vector2(397,18),Vector2(372,16)]
const ARCHER_PERCH_X := [304.,320.,403.,416.]
# 鞋底范围内每九像素取一次树冠轮廓，留三像素压入松针。
const PERCH_SURFACES := [
	[10.,9.,10.,11.,14.,17.,18.,18.,19.,23.,28.], [14.,11.,10.,10.,14.,16.,24.,26.,28.,38.,61.],
	[20.,21.,22.,20.,16.,12.,12.,13.,19.,19.,19.], [14.,16.,17.,13.,10.,9.,14.,28.,33.,37.,41.]]
const ROOTS := [Vector2(287,442),Vector2(317,519),Vector2(160,546),Vector2(294,505)]
var ink_valley := false
var soil := PackedVector2Array()
var grove: Array[Dictionary] = []
var understory: Array[Dictionary] = []
var creek_floor: Dictionary[int, bool] = {}
var bridge_water: Dictionary[float,float] = {}
var village_roofs: Array[Dictionary] = []
var roof_actions: Array[Dictionary] = []
var rooftop_spans: Dictionary[float, bool] = {}
var quay_end := Vector2.INF
const QUAY_LENGTH := 2300.
var moss_ledges: Array[ArrayMesh] = []
var canopy_sections: Array[Vector2] = []

const STEP := 50.0
const GUIDE_Y := -72.0
var curve := Curve2D.new()
var spans: Array[Dictionary] = []
var distances := PackedFloat32Array()
var samples := PackedVector2Array()
var footprints := PackedVector2Array()
var clock_ms := 0.0
const Wayside := preload("res://scenes/gameplay/RouteScenery.gd")
var scenery: Wayside

var motion_path: ChartMotionPath
var runner_track: RunnerMotionTrack
var sample_times := PackedFloat64Array()
var cue_marks := PackedFloat64Array()
var song_marks := PackedFloat64Array()

# 摄影、走位原画有自己的时间轴。判定和编辑器始终使用录音毫秒。
static func map_time(ms: float, src: PackedFloat64Array, dst: PackedFloat64Array) -> float:
	if src.is_empty(): return ms
	var i := clampi(src.bsearch(ms, false)-1, 0, src.size()-2)
	return lerpf(dst[i], dst[i+1], (ms-src[i])/(src[i+1]-src[i]))

func song_at_cue(ms: float) -> float:
	return map_time(ms, cue_marks, song_marks)

func cue_at_song(ms: float) -> float:
	return map_time(ms, song_marks, cue_marks)

static func chart_layout(chart: Dictionary, chapter: int) -> Array:
	var routes: Array = (preload("res://data/story/routes.json") as JSON).data
	return chart.get("route", routes[mini(chapter, 4)])

func build_chart(chart: Dictionary, chapter: int, endless_section := false, scenery_enabled := true) -> void:
	if chart.has("runner_motion") and not chart.has("motion_path"):
		runner_track = RunnerMotionTrack.new(chart["runner_motion"],chart["speed_segments"],float(chart["phrases"][-1]["end_ms"]))
	for mark: Array in chart.get("stage_cues_ms", []):
		cue_marks.append(mark[0])
		song_marks.append(mark[1])
	var layout := chart_layout(chart, chapter)
	ink_valley = chart.get("stage_profile", chart["song_id"]) == "valley"
	chapter_style = chapter if not endless_section and Campaign.IDS.find(chart["song_id"]) > 0 else -1
	var duration := float(chart["phrases"][-1]["end_ms"])
	build(layout, duration, horizontal_at.bind(chart["speed_segments"]), chart.get("motion_path", []), scenery_enabled and runner_track == null)

static func horizontal_at(ms: float, segments: Array) -> float:
	var distance := 0.0
	for i in segments.size():
		var start := float(segments[i]["start_ms"])
		var end := minf(ms, float(segments[i+1]["start_ms"])) if i+1 < segments.size() else ms
		distance += maxf(0., end-start) * float(segments[i]["move_speed"]) / 1000.
		if end >= ms: break
	return distance

func build(plan: Array, duration_ms: float, x_at: Callable, points: Array = [], scenery_enabled := true) -> void:
	if not points.is_empty(): motion_path = ChartMotionPath.new(points)
	var y := 750.0
	for index in range(plan.size()):
		var item: Array = plan[index]
		var start := float(item[0])
		if start >= duration_ms: break
		var end := minf(duration_ms,float(plan[index+1][0])) if index+1 < plan.size() else duration_ms
		var kind := str(item[1])
		if chapter_style>=4 and kind=="roof": kind="quay"
		if kind == "pine" and ink_valley:
			if not canopy_sections.is_empty() and canopy_sections[-1].y == start:
				canopy_sections[-1].y = end
			else:
				canopy_sections.append(Vector2(start,end))
		var rise := float(item[2])
		var next := start
		var n := 0
		while next < end:
			var stride := 2000.0
			if kind == "stone":
				stride = 1000.0
			elif kind in ["pine","roof","scaffold"]:
				stride = [2000.0,2500.0,1500.0,3000.0][n%4]
			var stop := minf(end, song_at_cue(cue_at_song(next)+stride))
			if end-stop < 1.: stop = end
			var u := (stop-start)/(end-start)
			var relief := 0. if chapter_style==3 or kind=="dock" else sin(PI*u)*sin(n*1.37+index)*44
			var dest := y + rise*u + relief
			var origin := float(spans.back()["y1"]) if not spans.is_empty() else y
			var leap := 0.0
			if kind in ["pine","roof","scaffold","stone","ascent"]:
				leap = minf(210, (stop-next)*0.076) * (1.0 if kind in ["pine","ascent"] else 0.68)
			spans.append({"a":next,"b":stop,"y0":origin,"y1":dest,"lift":leap,"kind":kind,"n":n})
			footprints.append(Vector2(float(x_at.call(next)),origin))
			if kind=="bridge" and chapter_style in [1,4,5]:
				bridge_water[footprints[-1].x]=maxf(y,y+rise)+180.
			next = stop
			n += 1
		y += rise
	footprints.append(Vector2(float(x_at.call(duration_ms)),y))
	if chapter_style == 1:
		for i in range(plan.size()-1):
			var item: Array = plan[i]
			if item[1] == "roof" and item.size() > 3 and float(item[3].land_ms) <= duration_ms:
				_plan_village_roof(float(item[0]), float(plan[i+1][0]), item[3], x_at)
	if chapter_style>=4 and spans[-1]["kind"]=="bridge":
		quay_end=footprints[-1]
	if scenery_enabled: _plant_landscape()
	if scenery_enabled and chapter_style>0:
		scenery = Wayside.new()
		scenery.populate(self,chapter_style)
		add_child(scenery)
	var which := 0
	var length := 0.0
	if motion_path:
		sample_times = PackedFloat64Array(motion_path.bake_times(duration_ms, STEP))
	else:
		for i in range(ceili(duration_ms/STEP)+1): sample_times.append(minf(i*STEP, duration_ms))
		if runner_track:
			for jump: Dictionary in runner_track.jumps:
				for mark: float in [float(jump["time_ms"]),float(jump["time_ms"])+float(jump["duration_ms"])]:
					if not sample_times.has(mark): sample_times.append(mark)
			sample_times.sort()
		# Keep exact takeoffs and landings when the recording places them between samples.
		for span: Dictionary in spans + roof_actions:
			for t: float in [span.a, span.b] if span.has("rooftop") else [span.a]:
				var j := sample_times.bsearch(t)
				if absf(sample_times[j]-t) > .001 and (j == 0 or t-sample_times[j-1] > .001):
					sample_times.insert(j, t)
	for time: float in sample_times:
		while which + 1 < spans.size() and time >= float(spans[which]["b"]):
			which += 1
		var span := _roof_action_at(time, spans[which])
		var u := _ratio(span,time)
		var ground := lerpf(float(span["y0"]),float(span["y1"]),u)
		var arc := 4.*u*(1.-u) if span.has("rooftop") else _arch(u)
		var pos := motion_path.position_at(time) if motion_path else Vector2(float(x_at.call(time)),ground-arc*float(span["lift"]))
		if runner_track: pos = runner_track.position_at(time)
		if not samples.is_empty():
			length += samples[-1].distance_to(pos)
		samples.append(pos)
		distances.append(length)
		curve.add_point(pos)

func _ratio(s: Dictionary, time: float) -> float:
	return clampf((time-float(s["a"]))/(float(s["b"])-float(s["a"])),0,1)

func _arch(u: float) -> float:
	var flight := clampf((u - 0.08)/0.84,0,1)
	return 4.0*flight*(1.0-flight)

func sample_distance(ms: float) -> float:
	var next := clampi(sample_times.bsearch(ms), 1, sample_times.size()-1)
	var weight := clampf(inverse_lerp(sample_times[next-1], sample_times[next], ms), 0., 1.)
	return lerpf(distances[next-1], distances[next], weight)

func position_at_time(ms: float) -> Vector2:
	if runner_track: return runner_track.position_at(ms)
	return motion_path.position_at(ms) if motion_path else curve.sample_baked(sample_distance(ms))

func _span_at(ms: float) -> Dictionary:
	if runner_track: return runner_track.span_at(ms)
	for span: Dictionary in spans:
		if ms < float(span["b"]): return _roof_action_at(ms, span)
	return spans.back()

func _roof_action_at(ms: float, street: Dictionary) -> Dictionary:
	for action: Dictionary in roof_actions:
		if ms < float(action.a): break
		if ms < float(action.b): return action
	return street

func ground_at(ms: float) -> float:
	if runner_track: return runner_track.ground_at(ms).y
	var span := _span_at(ms)
	if motion_path: return motion_path.position_at(ms).y + _arch(_ratio(span, ms)) * float(span["lift"])
	return lerpf(float(span["y0"]),float(span["y1"]),_ratio(span,ms))

func canopy_camera_offset(ms: float) -> float:
	for section in canopy_sections:
		if ms >= section.x-1400 and ms <= section.y+1400:
			var framing := 100. if section.x<32000. else 154.
			return framing*smoothstep(section.x-1400,section.x+1400,ms)*(1.0-smoothstep(section.y-1400,section.y+1400,ms))
	return 0.0

func flight_at(ms: float) -> float:
	var phase := jump_phase_at(ms)
	return _arch(phase) if phase >= 0 else 0.0

func jump_phase_at(ms: float) -> float:
	if runner_track: return runner_track.jump_phase_at(ms)
	var span := _span_at(ms)
	return _ratio(span,ms) if float(span["lift"]) > 0 else -1.0

func soil_height(x: float) -> float:
	var i := 1
	while i < soil.size()-1 and soil[i].x < x:
		i += 1
	var a := soil[i-1]
	var b := soil[i]
	return lerpf(a.y, b.y, clampf(inverse_lerp(a.x,b.x,x),0,1))

func paper_floor_at(x: float) -> float:
	for house: Dictionary in village_roofs:
		var left: Vector2 = house.left
		var right: Vector2 = house.right
		if x >= left.x and x <= right.x:
			var edge_distance := minf(x-left.x, right.x-x)
			return left.y + 23.*(1.-smoothstep(10., 53., edge_distance))
	var index := clampi(footprints.bsearch(Vector2(x, INF))-1, 0, spans.size()-1)
	var a := footprints[index]
	var b := footprints[index+1]
	if spans[index].kind == "bridge" or soil.is_empty():
		return lerpf(a.y, b.y, clampf(inverse_lerp(a.x, b.x, x), 0., 1.))
	for i in range(maxi(0, index-1), mini(spans.size(), index+2)):
		var kind: String = spans[i].kind
		if kind != "scaffold" and (kind != "roof" or rooftop_spans.has(float(spans[i].a))): continue
		var half := 195. if kind == "roof" else 171.5
		if absf(x - footprints[i].x) < half: return footprints[i].y
		if (i+1 == spans.size() or spans[i+1].kind != kind) and absf(x - footprints[i+1].x) < half:
			return footprints[i+1].y
	return soil_height(x)

func landing_near(ms: float) -> Vector2:
	var span := _span_at(ms)
	var at := ms
	if float(span["lift"]) > 0:
		at = float(span["a"]) if _ratio(span,ms) < 0.5 else float(span["b"])
	return curve.sample_baked(sample_distance(at))

func archer_perch(ms: float, foot_offset := 0.) -> Vector2:
	var landing := landing_near(ms)
	for tree: Dictionary in grove:
		var crown: Vector2 = tree["landing"]
		if crown.distance_squared_to(landing)<16.0:
			var variant := int(tree["variant"])
			var factor := float(tree["scale"])
			var sample := clampf(5.+foot_offset/(factor*9.),0.,10.)
			var top: Array = PERCH_SURFACES[variant]
			var y := lerpf(top[floori(sample)],top[ceili(sample)],fmod(sample,1.))
			var pixel := Vector2(ARCHER_PERCH_X[variant]+foot_offset/factor,y)
			return crown+(pixel-Vector2(CROWNS[variant]))*factor
	var x := landing.x+79.+foot_offset
	return Vector2(x,soil_height(x))

func _plant_landscape() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_MIRROR
	var pins := PackedVector2Array()
	var far_bank := false
	for i in range(footprints.size()):
		var p := footprints[i]
		var before := str(spans[maxi(0,i-1)]["kind"])
		var after := str(spans[mini(i,spans.size()-1)]["kind"])
		var ground := p
		far_bank = ink_valley and after=="pine" and (before in ["stone","ascent"] or far_bank)
		if far_bank or (before == "pine" and after == "pine" and i%8 != 2):
			var variant: int = [0,1,3,0,2,3,1][i%7]
			var tree_height: float = [290,244,345,266,318][i%5]
			if ink_valley: tree_height = [725,665,780,705,760][i%5]
			var scale_factor := tree_height / (float(ROOTS[variant].y) - float(CROWNS[variant].y))
			ground.x += (float(ROOTS[variant].x)-float(CROWNS[variant].x))*scale_factor
			ground.y += tree_height-12
			grove.append({"root":ground,"variant":variant,"scale":scale_factor,"landing":p})
		elif before in ["bridge","roof","scaffold"] and after in ["bridge","roof","scaffold"]:
			ground.y += 210 + sin(i*0.8)*38
		elif before=="stone" or after=="stone":
			if not ink_valley or (before=="stone" and after=="stone"):
				ground.y += 84
		pins.append(ground)
	soil.append(pins[0]-Vector2(1800,0))
	for i in range(spans.size()):
		var a := pins[i]
		var b := pins[i+1]
		soil.append(a)
		var kind := str(spans[i]["kind"])
		if ink_valley and kind == "stone":
			creek_floor[soil.size()-1] = true
		if kind == "pine":
			var middle := a.lerp(b,0.49) + Vector2(0,45+21*sin(i*1.6))
			if ink_valley:
				_add_cliff_shelves(a,middle,i)
			soil.append(middle)
			if ink_valley:
				_add_cliff_shelves(middle,b,i+1)
			if i%3 != 0:
				grove.append({"root":middle,"variant":(i+1)%4,"scale":0.22+0.09*(i%3),"landing":Vector2.INF})
	soil.append(pins[-1])
	soil.append(pins[-1]+Vector2(1800,0))
	var pine_ink: ShaderMaterial
	if ink_valley:
		pine_ink = ShaderMaterial.new()
		pine_ink.shader = preload("res://scenes/gameplay/ValleyPine.gdshader")
	for tree: Dictionary in grove:
		var kind := int(tree["variant"])
		var factor := float(tree["scale"])
		var root_pos: Vector2 = tree["root"]
		var pine := Sprite2D.new()
		pine.texture = TREES
		pine.centered = false
		pine.region_enabled = true
		pine.region_rect = FRAMES[kind]
		pine.region_filter_clip_enabled = true
		pine.position = root_pos + Vector2(0,12) - Vector2(ROOTS[kind])*factor
		pine.scale = Vector2.ONE * factor
		pine.self_modulate.a = 1.0 if tree["landing"] != Vector2.INF else 0.65
		pine.material = pine_ink
		pine.show_behind_parent = true
		add_child(pine)
	if ink_valley:
		var moss_cover := PackedFloat32Array()
		for i in range(soil.size()-1):
			var segment := soil[i+1] - soil[i]
			var cover := 1.0 - smoothstep(0.26,0.86,absf(segment.y/segment.x))
			moss_cover.append(0.0 if creek_floor.has(i) else cover)
		moss_ledges.resize(moss_cover.size())
		for i in range(moss_cover.size()):
			if moss_cover[i] > 0:
				moss_ledges[i] = _make_ledge(i,moss_cover)
		var rng := RandomNumberGenerator.new()
		rng.seed = 57419
		var x := soil[0].x + 150.0
		var section := 0
		while x < soil[-1].x:
			while section + 1 < spans.size() and x > footprints[section+1].x:
				section += 1
			var kind := str(spans[section]["kind"])
			var slope := (soil_height(x + 80) - soil_height(x - 80)) / 160.0
			if absf(slope) < 0.53:
				var choices := [0,1,3,3,4]
				if kind == "stone": choices = [5]
				elif kind == "pine": choices = [0,2,2,3,4]
				var variant := int(choices[rng.randi_range(0,choices.size()-1)])
				var width := rng.randf_range(200,345) if kind == "pine" else rng.randf_range(118,195)
				if kind == "stone": width = rng.randf_range(165,255)
				var y := soil_height(x)
				var half := width * 0.5
				var edge_gap := maxf(soil_height(x-half)-(y-half*slope), soil_height(x+half)-(y+half*slope))
				if edge_gap < 9:
					understory.append({"root":Vector2(x,y), "slope":slope, "width":width,
						"variant":variant, "flip":rng.randf() < 0.45})
			x += rng.randf_range(300,690)

func _street_grade(x: float) -> float:
	var i := clampi(footprints.bsearch(Vector2(x, INF))-1, 0, spans.size()-1)
	var a := footprints[i]
	var b := footprints[i+1]
	return lerpf(a.y, b.y, clampf(inverse_lerp(a.x, b.x, x), 0., 1.))

func _plan_village_roof(up: float, arrive: float, exit: Dictionary, x_at: Callable) -> void:
	var leave := float(exit.leave_ms)
	var down := float(exit.land_ms)
	var from_x := float(x_at.call(up))
	var arrive_x := float(x_at.call(arrive))
	var leave_x := float(x_at.call(leave))
	var down_x := float(x_at.call(down))
	var left := arrive_x - (arrive_x-from_x)*.29
	var right := leave_x + minf((leave_x-arrive_x)*.165, (down_x-leave_x)*.74)
	var ridge := _street_grade((left+right)*.5) - 218.
	village_roofs.append({"left": Vector2(left, ridge), "right": Vector2(right, ridge),
		"times": Vector4(up, arrive, leave, down)})
	for span: Dictionary in spans:
		if float(span.a) >= up and float(span.a) < arrive: rooftop_spans[float(span.a)] = true
	var times := [up, arrive, leave, down]
	var levels := [_street_grade(from_x), ridge, ridge, _street_grade(down_x)]
	# Cross the far eave before falling through ridge height. A short house needs only a small hop.
	var eave_phase := (right-leave_x)/(down_x-leave_x)
	var lifts := [absf(levels[0]-ridge)*.55, 0., absf(levels[3]-ridge)*maxf(.43, .25/(1.-eave_phase))]
	for i in 3:
		roof_actions.append({"a": times[i], "b": times[i+1], "y0": levels[i], "y1": levels[i+1],
			"lift": lifts[i], "kind": "roof", "rooftop": true})

func _add_cliff_shelves(a: Vector2, b: Vector2, index: int) -> void:
	var width := b.x-a.x
	if width < 190 or absf(b.y-a.y) < width*0.70: return
	var downhill := b.y > a.y
	var high := a if downhill else b
	var drop := (b if downhill else a) - high
	var shelf := 0.31 + 0.065*sin(index*1.73)
	# 突出的岩肩托住一块缓坡，再转入下方断崖。两端仍接原来的起跳点和树根。
	var ledges := PackedVector2Array([
		high+drop*Vector2(0.11,0.025), high+drop*Vector2(shelf,0.35),
		high+drop*Vector2(shelf+0.20,0.38), high+drop*Vector2(0.69,0.79),
		high+drop*Vector2(0.84,0.82)])
	var root_pos := ledges[1].lerp(ledges[2],0.53)
	var terrace_width := width*0.20
	understory.append({"root":root_pos,"slope":(ledges[2].y-ledges[1].y)/(ledges[2].x-ledges[1].x),
		"width":minf(170,terrace_width*1.14),"variant":0 if index%3==0 else 3,"flip":downhill})
	if not downhill: ledges.reverse()
	soil.append_array(ledges)

func plant_bamboo(id: int, foot: Vector2, dir: String) -> void:
	var reach: Vector2 = {"left":Vector2(-78,-105),"right":Vector2(105,-109),
		"up":Vector2(83,-132),"down":Vector2(89,-48)}[dir]
	var cut := foot+reach
	var crown := 112.+18.*sin(id*2.3)
	var depth := soil_height(cut.x)+9.-cut.y
	var mature := depth>260.
	var width := clampf((depth+crown)*.46,175.,405.) if mature else 126.+20.*cos(id*1.9)
	var root_row := 762. if mature else 752.
	var ring_row := clampf(root_row*crown/(depth+crown),70.,236.) if mature else 450.
	var ring_x := lerpf(258.,199.,smoothstep(64.,245.,ring_row)) if mature else 219.
	var mirror := -1. if id%3==0 else 1.
	var root_x := cut.x+((214. if mature else 219.)-ring_x)*width/512.*mirror
	bamboo[id] = {"root":Vector2(root_x,soil_height(root_x)+9.), "cut":cut, "crown":crown,
		"width":width, "ring":Vector2(ring_x,ring_row), "root_row":root_row, "mirror":mirror,
		"mature":mature, "severed":-INF, "side":-1. if dir=="left" else 1.}


func _draw_bamboo(plant: Dictionary, id: int) -> void:
	var root: Vector2 = plant["root"]
	var cut: Vector2 = plant["cut"]
	var crown := float(plant["crown"])
	var width := float(plant["width"])
	var ring: Vector2 = plant["ring"]
	var x := -width*ring.x/512.
	var mature := bool(plant["mature"])
	var texture := MATURE_BAMBOO if mature else BAMBOO
	var tint := Color("#a9b9a8")
	var mirror := Vector2(float(plant["mirror"]),1.)
	# Slice one painting at blade height. Keep the lower culms planted after the hit.
	draw_set_transform(cut,0.,mirror)
	draw_texture_rect_region(texture,Rect2(x,0.,width,root.y-cut.y),Rect2(0,ring.y,512,float(plant["root_row"])-ring.y),tint)
	var age := (clock_ms-float(plant["severed"]))/1000.
	var severed := is_finite(age)
	if severed and not mature:
		for node_x: float in [148.,224.,295.]:
			var lip := Vector2(x+width*node_x/512.,0.)
			draw_line(lip-Vector2(1.5,-.6),lip+Vector2(1.5,-.6),Color("#c6bd92"),1.3,true)
	draw_set_transform(Vector2.ZERO)
	if severed and age>=.42: return
	var angle := .018*sin(clock_ms*.002+id)
	if severed:
		angle += float(plant["side"])*age*(1.2+3.2*age)
		cut += Vector2(float(plant["side"])*age*82.,age*(510.*age-106.))
		tint.a = 1.-smoothstep(.18,.42,age)
	draw_set_transform(cut,angle,mirror)
	draw_texture_rect_region(texture,Rect2(x,-crown,width,crown),Rect2(0,0,512,ring.y),tint)
	draw_set_transform(Vector2.ZERO)



var editor_overview := false

func _draw() -> void:
	if samples.is_empty(): return
	var cam := get_viewport().get_camera_2d()
	var viewport_size := get_viewport_rect().size / cam.zoom
	var left := cam.get_screen_center_position().x - viewport_size.x*0.5 - 420
	var right := left + viewport_size.x + 840
	var bottom := cam.get_screen_center_position().y + viewport_size.y*0.5 + 260
	var view := Rect2(cam.get_screen_center_position()-viewport_size*.5,viewport_size)
	if chapter_style>0:
		scenery.queue_redraw()
	if chapter_style>0:
		left -= viewport_size.x*.36
		right += viewport_size.x*.36
		bottom += viewport_size.y*.55
	for patch: Dictionary in understory:
		var root_pos: Vector2 = patch["root"]
		if root_pos.x < left or root_pos.x > right: continue
		var variant := int(patch["variant"])
		var cell := UNDERSTORY.get_size() / Vector2(3,2)
		var region := Rect2(Vector2(variant%3, floori(variant/3.0))*cell,cell)
		var width := float(patch["width"])
		var size := Vector2(width, width * cell.y / cell.x)
		var side := -1.0 if bool(patch["flip"]) else 1.0
		var axes := Transform2D(Vector2(side, side * float(patch["slope"])), Vector2.DOWN, root_pos)
		draw_set_transform_matrix(axes)
		draw_texture_rect_region(UNDERSTORY,Rect2(-size*Vector2(0.5,0.82),size),region,Color("#eee6cdda"))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	for id: int in bamboo:
		var plant := bamboo[id]
		var x := Vector2(plant["root"]).x
		if x>=left and x<=right: _draw_bamboo(plant,id)
	for i in range(soil.size()-1):
		var a := soil[i]
		var b := soil[i+1]
		if b.x<left or a.x>right: continue
		if a.x>=quay_end.x: continue
		if editor_overview and cam.zoom.x < 0.3:
			bottom = maxf(a.y, b.y) + 150.0
		if bridge_water.has(a.x):
			# Leave the painted river visible through the arches. The bank falls away at either abutment.
			var first := i==0 or not bridge_water.has(soil[i-1].x)
			var last := not bridge_water.has(b.x) and b.x!=quay_end.x
			if first:
				b = Vector2(lerpf(a.x,b.x,.28),bottom)
			elif last:
				a = Vector2(lerpf(a.x,b.x,.72),bottom)
			else:
				continue
		var floor_y := maxf(bottom,maxf(a.y,b.y)+5)
		var poly := PackedVector2Array([a,b,Vector2(b.x,floor_y),Vector2(a.x,floor_y)])
		var uv := PackedVector2Array([Vector2(a.x/1100,0),Vector2(b.x/1100,0),Vector2(b.x/1100,(floor_y-b.y)/550),Vector2(a.x/1100,(floor_y-a.y)/550)])
		if ink_valley:
			for j in range(uv.size()):
				uv[j].x *= 0.48
			draw_polygon(poly,PackedColorArray([Color("#b5b8a2"),Color("#b5b8a2"),Color("#e7dfcb"),Color("#e7dfcb")]),uv,ROCK_WASH)
			if moss_ledges[i]:
				draw_mesh(moss_ledges[i],MOSS_LEDGE)
		elif chapter_style>0:
			var tint: Color = [Color.WHITE,Color("#f8efdc"),Color("#eee7d5"),Color("#8494ab"),Color("#f6ecd6"),Color("#8c9fb4")][chapter_style]
			var row := .502 if chapter_style==2 else .002
			var lip := 14. if chapter_style==2 else 19.
			var edge := Vector2.DOWN*lip
			var u0 := a.x/795.
			var u1 := b.x/795.
			var surface_row := mini(chapter_style-1,3)*.25+.003
			var paving_tint := Color("#ede6d8") if chapter_style==3 else tint
			var depth: float = [0.,77.,66.,102.,84.,84.][chapter_style]
			var dry_a := not bridge_water.has(a.x) and (i==0 or not bridge_water.has(soil[i-1].x))
			var dry_b := not bridge_water.has(b.x) and not bridge_water.has(soil[i].x)
			var far_a := a-Vector2(0.,depth*.26) if dry_a else a
			var far_b := b-Vector2(0.,depth*.26) if dry_b else b
			var near_a := a+Vector2(0.,depth*.74) if dry_a else a
			var near_b := b+Vector2(0.,depth*.74) if dry_b else b
			if dry_a or dry_b:
				draw_primitive(PackedVector2Array([far_a,far_b,near_b,near_a]),PackedColorArray([paving_tint,paving_tint,paving_tint.darkened(.06),paving_tint.darkened(.06)]),
					PackedVector2Array([Vector2(u0,surface_row),Vector2(u1,surface_row),Vector2(u1,surface_row+.24),Vector2(u0,surface_row+.24)]),ROAD_SURFACES)
			draw_polygon(PackedVector2Array([near_a,near_b,near_b+edge,near_a+edge]),PackedColorArray([tint,tint,tint.darkened(.12),tint.darkened(.12)]),
				PackedVector2Array([Vector2(u0,row+.09),Vector2(u1,row+.09),Vector2(u1,row+.006),Vector2(u0,row+.006)]),BANK_FACES)
			poly[0]=near_a+edge
			poly[1]=near_b+edge
			poly[2].y=maxf(poly[2].y,poly[1].y+1.)
			poly[3].y=maxf(poly[3].y,poly[0].y+1.)
			# Keep stone courses at the same height as the camera rises above a bank.
			var max_depth := maxf(poly[2].y-poly[1].y,poly[3].y-poly[0].y)
			var course := 360. if chapter_style==2 else 214.
			for band in range(ceili(max_depth/course)):
				var top_l := Vector2(poly[0].x,minf(poly[3].y,poly[0].y+band*course))
				var top_r := Vector2(poly[1].x,minf(poly[2].y,poly[1].y+band*course))
				var end_l := Vector2(top_l.x,minf(poly[3].y,top_l.y+course))
				var end_r := Vector2(top_r.x,minf(poly[2].y,top_r.y+course))
				var start_v := row if band==0 else row+.092
				var strip := .487 if band==0 else .387
				var du := .39*band
				var shade := tint.darkened(.18*minf(1.,band*course/520.))
				draw_primitive(PackedVector2Array([top_l,top_r,end_r,end_l]),PackedColorArray([shade,shade,shade,shade]),
					PackedVector2Array([Vector2(u0+du,start_v),Vector2(u1+du,start_v),
					Vector2(u1+du,start_v+(end_r.y-top_r.y)*strip/course),Vector2(u0+du,start_v+(end_l.y-top_l.y)*strip/course)]),BANK_FACES)
		else:
			draw_polygon(poly,PackedColorArray([Color("#dde2d6")]),uv,EARTH)
			draw_line(a,b,Color("#6e806d7f"),2.6,true)
	for house: Dictionary in village_roofs:
		if house.right.x >= left and house.left.x <= right:
			_draw_village_house(house)
	for i in range(spans.size()):
		var a := footprints[i]
		var b := footprints[i+1]
		if b.x < left or a.x > right: continue
		var kind := str(spans[i]["kind"])
		if rooftop_spans.has(float(spans[i].a)): continue
		if chapter_style>0 and kind in ["bridge","roof","scaffold"]:
			_draw_structure(a,b,kind)
			if kind=="bridge":
				if i==0 or spans[i-1]["kind"]!="bridge": _draw_abutment(a,1.,bridge_water[a.x])
				if i==spans.size()-1 or spans[i+1]["kind"]!="bridge": _draw_abutment(b,-1.,bridge_water[a.x])
			elif i==spans.size()-1 or spans[i+1]["kind"]!=kind:
				# The last jump lands on the far platform before the dirt road resumes.
				_draw_structure(b,b+(b-a),kind)
			continue
		if kind == "stone" and ink_valley:
			var start_bank: bool = i == 0 or spans[i-1]["kind"] != "stone"
			var end_bank: bool = i == spans.size()-1 or spans[i+1]["kind"] != "stone"
			var surface_a := a.lerp(b,32.0/84.0) + Vector2(0,32) if start_bank else a+Vector2(0,32)
			var surface_b := b.lerp(a,32.0/84.0) + Vector2(0,32) if end_bank else b+Vector2(0,32)
			var water := PackedVector2Array([surface_a,surface_b])
			var water_ink := PackedColorArray([Color("#90aaa19c"),Color("#90aaa19c")])
			if not end_bank:
				water.append(b+Vector2(0,84))
				water_ink.append(Color("#c3cbb955"))
			if not start_bank:
				water.append(a+Vector2(0,84))
				water_ink.append(Color("#c3cbb955"))
			draw_polygon(water,water_ink)
			var frame := ValleyArt.strip_region(STONES,i%3)
			var stone_size := Vector2(154 + 12*sin(i*1.7),153)
			draw_texture_rect_region(STONES,Rect2(a-stone_size*Vector2(.5,.39),stone_size),frame)
		elif kind == "stone":
			draw_colored_polygon(PackedVector2Array([a+Vector2(-1,42),b+Vector2(1,42),b+Vector2(1,110),a+Vector2(-1,110)]),Color("#83adaa9c"))
			draw_line(a+Vector2(0,48),b+Vector2(0,48),Color("#6e969380"),3,true)
			draw_set_transform(a+Vector2(0,13),0,Vector2(1,0.29))
			draw_circle(Vector2.ZERO,49,Color("#50645c"),true,-1,true)
			draw_set_transform(Vector2.ZERO)
		elif kind in ["roof","scaffold"]:
			var deck := 115.0
			if kind == "roof":
				draw_colored_polygon(PackedVector2Array([a+Vector2(-deck-22,40),a+Vector2(-45,2),a+Vector2(35,2),a+Vector2(deck,40),a+Vector2(deck-12,50),a+Vector2(-deck,50)]),Color("#545954"))
			else:
				draw_line(a-Vector2(deck,0),a+Vector2(deck,0),Color("#665747"),13,true)
			for side in [-1,1]:
				var post := a+Vector2(side*(deck-32),10 if kind=="scaffold" else 45)
				draw_line(post,post+Vector2(0,230),Color("#736756"),12,true)
			if kind == "scaffold":
				draw_line(a+Vector2(-83,200),a+Vector2(83,15),Color("#7e6c54"),9,true)
		elif kind=="bridge":
			draw_colored_polygon(PackedVector2Array([a,b,b+Vector2(0,35),a+Vector2(0,35)]),Color("#8d9687"))
			draw_line(a+Vector2(0,28),a+Vector2(0,223),Color("#687467"),18,true)
			draw_line(a+Vector2(0,-47),b+Vector2(0,-47),Color("#6e796d"),6,true)
			for k in range(5):
				var rail := a.lerp(b,k/5.0)
				draw_line(rail,rail+Vector2(0,-52),Color("#758174"),6,true)
	if quay_end.is_finite() and right>quay_end.x:
		var level := bridge_water[footprints[-2].x]
		var sy := (level-quay_end.y)/(332.-105.)
		var height := 252.*sy
		var tint := Color("#bdc1d2") if chapter_style==5 else Color("#e2dfce")
		var width := QUAY_LENGTH/9.
		for i in 9:
			var source := Rect2(1086.+(31. if i%2==0 else 848.),362.+80.,185.,252.)
			var pos := quay_end+Vector2(i*width,-25.*sy)
			draw_texture_rect_region(STRUCTURES,Rect2(pos,Vector2(width+1.,height)),source,tint)
	if chapter_style>0:
		scenery.draw_sites(self,view,true)
		scenery.draw_near_bank(self,view)
	if not ink_valley:
		draw_guide(self)

func _draw_village_house(house: Dictionary) -> void:
	var left: Vector2 = house.left
	var right: Vector2 = house.right
	var width := right.x-left.x
	var short_house := width < 720.
	var bays := [Vector2(115,265), Vector2(432,658), Vector2(822,972)] if short_house else [Vector2(115,432), Vector2(432,658), Vector2(658,972)]
	var scale_x := (width-110.)/(526. if short_house else 857.)
	var door_x := left.x + 55. + (213. if short_house else 380.)*scale_x
	var threshold := _street_grade(door_x+53.*scale_x)
	var door_height := (threshold-left.y)*.43
	draw_texture_rect_region(STRUCTURES, Rect2(door_x-3., threshold-door_height, 110.*scale_x+6., door_height+2.),
		Rect2(145., 568., 88., 111.), Color("#49443b"))
	# The roof ridge is level; the feet of the painted posts and the threshold meet the original street.
	var x := left.x
	var atlas := STRUCTURES.get_size()
	for panel: Vector2 in [Vector2(0,115)] + bays + [Vector2(972,1086)]:
		var next := x+55. if panel.x in [0., 972.] else x+(panel.y-panel.x)*scale_x
		var sy0 := (_street_grade(x)-left.y)/(338.-63.)
		var sy1 := (_street_grade(next)-left.y)/(338.-63.)
		var face := PackedVector2Array([Vector2(x,left.y-63.*sy0), Vector2(next,left.y-63.*sy1),
			Vector2(next,left.y+279.*sy1), Vector2(x,left.y+279.*sy0)])
		var uv := PackedVector2Array([Vector2(panel.x,362.)/atlas, Vector2(panel.y,362.)/atlas,
			Vector2(panel.y,704.)/atlas, Vector2(panel.x,704.)/atlas])
		draw_primitive(face, PackedColorArray([Color("#e2dfce")]), uv, STRUCTURES)
		x = next

func _draw_abutment(foot: Vector2, inward: float, waterline: float) -> void:
	var depth := maxf(48.,waterline-foot.y)
	var tint := Color("#8290a5") if chapter_style==5 else Color("#d1cbb3")
	draw_set_transform(foot,0.,Vector2(inward,1.))
	var wing := PackedVector2Array([Vector2(-76,-3),Vector2(24,-3),Vector2(42,depth),Vector2(-76,depth+18)])
	draw_polygon(wing,PackedColorArray([tint]),PackedVector2Array([Vector2(.03,.02),Vector2(.21,.02),
		Vector2(.24,.43),Vector2(.03,.47)]),BANK_FACES)
	draw_texture_rect_region(BANK_FACES,Rect2(-78,-6,106,13),Rect2(56,17,145,19),tint.lightened(.09))
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw_structure(a: Vector2,b: Vector2,kind: String) -> void:
	var index := 2 if kind=="roof" else (1 if kind=="scaffold" else (3 if chapter_style>=4 else 0))
	var span := kind=="bridge"
	var width := b.x-a.x+3. if span else (390. if kind=="roof" else 343.)
	var origin := a-Vector2(1.,0.) if span else a-Vector2(width*.5,0.)
	var slope := (b.y-a.y)/(b.x-a.x) if span else 0.
	var walk: float = [159.,68.,45.,105.][index]
	var cell := Vector2(1086*(index%2),362*floori(index/2.))
	var source := Rect2(cell+Vector2(25.,0.),Vector2(1037,341))
	var tint := Color("#bdc1d2") if chapter_style in [3,5] else Color("#e2dfce")
	if span and bridge_water.has(a.x):
		source.size.y=332.
		var level := bridge_water[a.x]
		var rail_ratio := walk/(source.size.y-walk)
		var top_l := Vector2(a.x-1.,a.y-(level-a.y)*rail_ratio)
		var top_r := Vector2(b.x+1.,b.y-(level-b.y)*rail_ratio)
		var foot_l := Vector2(top_l.x,level)
		var foot_r := Vector2(top_r.x,level)
		var uv := Rect2(source.position/STRUCTURES.get_size(),source.size/STRUCTURES.get_size())
		var corners := PackedVector2Array([uv.position,Vector2(uv.end.x,uv.position.y),uv.end,Vector2(uv.position.x,uv.end.y)])
		# Broken horizontal reflections keep the river visible between bands of wet ink.
		for ripple in 6:
			var near := .014*ripple*ripple
			var far := near+.022+.003*ripple
			var drift := Vector2(4.*sin(.002*clock_ms+ripple*1.7),0.)
			var l := Vector2(0.,(level-top_l.y)*.44)
			var r := Vector2(0.,(level-top_r.y)*.44)
			var water := PackedVector2Array([foot_l+drift+l*far,foot_r+drift+r*far,foot_r+drift+r*near,foot_l+drift+l*near])
			var reflected_uv := PackedVector2Array([corners[3].lerp(corners[0],far),corners[2].lerp(corners[1],far),
				corners[2].lerp(corners[1],near),corners[3].lerp(corners[0],near)])
			var wet := Color("#6d7972",.30*(1.-near*1.8))
			draw_polygon(water,PackedColorArray([wet]),reflected_uv,STRUCTURES)
		draw_polygon(PackedVector2Array([top_l,top_r,foot_r,foot_l]),PackedColorArray([tint]),corners,STRUCTURES)
		return
	var depth := maxf(100.,maxf(soil_height(origin.x)-a.y,soil_height(origin.x+width)-a.y)+38.)
	var sy := depth/(source.size.y-walk)
	draw_set_transform_matrix(Transform2D(Vector2(1.,slope),Vector2.DOWN,origin))
	draw_texture_rect_region(STRUCTURES,Rect2(0.,-walk*sy,width,source.size.y*sy),source,tint)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func draw_guide(canvas: CanvasItem, coverage: float = 0.0, depth_scale: Callable = Callable(), project: Callable = Callable()) -> void:
	var first := maxi(0,sample_times.bsearch(clock_ms-360)-1)
	var last := mini(samples.size()-1,sample_times.bsearch(clock_ms+2120))
	var previous := Vector2.ZERO
	var previous_width := 0.0
	var previous_alpha := 0.0
	var span_index := 0
	for j in range(first,last+1):
		var t := sample_times[j]
		while span_index+1 < spans.size() and t >= float(spans[span_index]["b"]):
			span_index += 1
		var span := spans[span_index]
		var phase := _ratio(span,t)
		var pressure := .63+.37*sin(j*.106+.9*sin(j*.038))
		var wet := smoothstep(.035,.16,phase)*(1.0-smoothstep(.84,.973,phase)) if float(span["lift"])>0 else 1.0
		var envelope := smoothstep(clock_ms-360,clock_ms-80,t)*(1.0-smoothstep(clock_ms+930,clock_ms+2120,t))
		var p := samples[j]+Vector2(0,GUIDE_Y+1.5*sin(j*.11))
		var depth := 1.0
		if coverage > .001:
			depth = depth_scale.call(p.x)
			p.y += 65.0 * coverage
			p = project.call(p)
		var width := (1.1+2.4*pressure)*envelope*wet*minf(depth,1.3)
		var alpha := (.18+.16*pressure)*wet*envelope
		if j>first and width+previous_width>.28:
			var normal := (p-previous).normalized().orthogonal()
			var a := Color("#384b44",previous_alpha)
			var b := Color("#384b44",alpha)
			canvas.draw_primitive(PackedVector2Array([previous-normal*previous_width,p-normal*width,p+normal*width,previous+normal*previous_width]),PackedColorArray([a,b,b,a]),PackedVector2Array())
		previous = p
		previous_width = width
		previous_alpha = alpha

func _make_ledge(index: int, moss_cover: PackedFloat32Array) -> ArrayMesh:
	var a := soil[index]
	var b := soil[index+1]
	var cover := moss_cover[index]
	var start_cover := minf(cover,moss_cover[maxi(0,index-1)])
	var end_cover := minf(cover,moss_cover[mini(moss_cover.size()-1,index+1)])
	var segments := maxi(2,ceili((b.x-a.x)/100.0))
	var taper := minf(130,(b.x-a.x)*0.32)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var triangles := PackedInt32Array()
	for i in range(segments+1):
		var p := a.lerp(b, i/float(segments))
		var u := p.x/1170.0
		var from_left := lerpf(start_cover,cover,smoothstep(0,taper,p.x-a.x))
		var from_right := lerpf(end_cover,cover,smoothstep(0,taper,b.x-p.x))
		var opacity := minf(from_left,from_right) * smoothstep(0.0,0.43,absf(sin(PI*u)))
		var tint := Color(Color("#dde0ca"), opacity*0.91)
		points.append_array(PackedVector2Array([p+Vector2(0,-64), p+Vector2(0,9), p+Vector2(0,140)]))
		uvs.append_array(PackedVector2Array([Vector2(u,0.08), Vector2(u,0.45), Vector2(u,0.90)]))
		colors.append_array(PackedColorArray([tint,tint,Color(tint,0)]))
		if i < segments:
			for row in range(2):
				var k := i*3+row
				triangles.append_array(PackedInt32Array([k,k+3,k+4,k,k+4,k+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = triangles
	var ledge := ArrayMesh.new()
	ledge.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return ledge
