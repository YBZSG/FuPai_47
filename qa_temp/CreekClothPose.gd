extends "res://qa_temp/Clip.gd"

var sample_time := -1.
var worst_panel := {}
var worst_sleeve := {}

func _ready() -> void:
	super()
	if "--cloth-part-colors" in OS.get_cmdline_user_args():
		var diagnostic := Shader.new()
		diagnostic.code = creek.costume.shader.code.replace("varying vec3 sheet;","varying vec3 sheet;\ninstance uniform vec3 part_color;").replace("ALBEDO*=light_blend;","ALBEDO=vec3(0.); EMISSION=part_color;")
		creek.costume.shader = diagnostic
		for rig: Dictionary in [creek.joints,creek.duel.joints]:
			for key: String in rig:
				var part := rig[key] as MeshInstance3D
				if not part: continue
				var label := key.to_lower()
				var color := Color(.55,.53,.5)
				if "sleeve" in label: color=Color(.04,.40,.94)
				if "sleeve end" in label: color=Color(.05,.95,.92)
				if "gore" in label or "robe facing" in label: color=Color(.12,.75,.28)
				if "hand" in label: color=Color(.99,.73,.02)
				if "forearm" in label or "bracer" in label: color=Color(1.,.03,.08)
				if "breeches" in label or "gaiter" in label: color=Color(.95,.03,.62)
				if "fan" in label: color=Color(.52,.16,.80)
				part.set_instance_shader_parameter("part_color",Vector3(color.r,color.g,color.b))

func _process(delta: float) -> void:
	super(delta)
	var ms := Conductor.song_time_ms
	if not capturing or not creek.camera or not creek.camera.current: return
	if ms<48400. or ms>64200. or ms<=sample_time: return
	sample_time = ms
	var centers := PackedVector2Array()
	for pos: Vector3 in [creek.figure.global_position,creek.duel.body.global_position]:
		var pixel := creek.camera.unproject_position(pos+Vector3.UP*.9)
		centers.append(get_canvas_transform()*(creek.area.position+pixel/Vector2(creek.view.size)*creek.area.size))
	var peak := -INF
	var penetration := 0.
	for patch: Dictionary in creek.cloth.patches:
		var p: PackedVector3Array = patch["positions"]
		if p.is_empty(): continue
		var cols: int = patch["cols"]
		for i in patch["free"]:
			var name3: String = patch["name"]
			if name3.begins_with("1/Sleeve") and i>=cols*3:
				var rise: float = p[i].y-p[i-i%cols].y
				peak=maxf(peak,rise)
				if rise>float(worst_sleeve.get(name3,[0.])[0]): worst_sleeve[name3]=[rise,roundi(ms),i]
			for cap: Dictionary in patch["colliders"]:
				var nearest := Geometry3D.get_closest_point_to_segment(p[i],cap["last_a"],cap["last_b"])
				var overlap := float(cap["radius"])-p[i].distance_to(nearest)
				penetration=maxf(penetration,overlap)
				if overlap>float(worst_panel.get(name3,[.001])[0]):
					worst_panel[name3]=[overlap,roundi(ms),i,cap["a_joint"].name]
	print("CLOTH_POSE ",Engine.get_frames_drawn()," ",roundi(ms)," ",roundi(centers[0].x)," ",roundi(centers[0].y),
		" ",roundi(centers[1].x)," ",roundi(centers[1].y)," ",snappedf(peak,.0001)," ",snappedf(penetration,.0001))
	if ms>64145.: print("CLOTH_OUTLIERS ",JSON.stringify([worst_panel,worst_sleeve]))
