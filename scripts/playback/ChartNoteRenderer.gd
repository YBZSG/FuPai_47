class_name ChartNoteRenderer
extends RefCounted

## Instantiate one independent visual per authored note. Terrain is a position provider.
const NOTE_SCENE: PackedScene = preload("res://scenes/gameplay/NoteObject.tscn")

func spawn(states: Array[Dictionary], route: Path2D, terrain: RouteTerrain, notes_layer: Node2D, valley: bool, sage: ValleyDuel, distance_at: Callable, document: ChartDocument) -> Dictionary:
	var nodes: Dictionary = {}
	for child: Node in notes_layer.get_children():
		child.queue_free()
	nodes.clear()
	terrain.bamboo.clear()

	var curve: Curve2D = route.curve
	var max_len: float = curve.get_baked_length()

	var volley: NoteObject
	for state: Dictionary in states:
		var note := state.duplicate()
		note.merge(document.presentation_for(state), true)
		var nid: int = int(note["id"])
		var t_ms: float = float(note["time_ms"])
		var dist: float = clampf(distance_at.call(t_ms), 0.0, max_len)
		var world_pos: Vector2 = curve.sample_baked(dist)

		var local_trail: PackedVector2Array = PackedVector2Array()
		if str(note["type"]) == "hold":
			var dur_ms: float = float(note["duration_ms"])
			var steps: int = 12
			for i in range(steps + 1):
				var sample_t: float = t_ms + dur_ms * (float(i) / float(steps))
				var sample_d: float = clampf(distance_at.call(sample_t), 0.0, max_len)
				var sample_p: Vector2 = curve.sample_baked(sample_d)
				local_trail.append(sample_p - world_pos)

		var node: NoteObject = NOTE_SCENE.instantiate() as NoteObject
		node.runtime_state = state
		node.valley = valley
		if valley:
			var kind := str(note["enemy_type"])
			if kind in ["archer_volley","archer_body"]:
				node.planted_at = terrain.archer_perch(t_ms + (1400. if kind == "archer_volley" else 0.))
			elif kind == "bamboo":
				terrain.plant_bamboo(nid,world_pos,str(note["dir"]))
		notes_layer.add_child(node)
		node.setup(note, world_pos, local_trail)
		nodes[nid] = node
		if valley and note["enemy_type"]=="leaf_fan":
			node.fan_source = sage
			node.arrow_origins.resize(note["volley"].size())
			node.arrow_origins.fill(Vector2.INF)
		if valley and note["enemy_type"]=="archer_volley":
			volley = node
			volley.prepare_archer(note["volley"])
		elif valley and note["enemy_type"]=="archer_body":
			if volley:
				# The same archer shoots the volley and stays on his branch for the counter.
				node.prepare_archer(volley.note_data["volley"])
				volley.archer = null
				volley.arrow_origins = node.arrow_origins
				volley = null
			else: node.prepare_archer([])


	return nodes

func update(nodes: Dictionary, engine: JudgeEngine, player: Player, camera: Camera2D, vp_size: Vector2, path_follow: PathFollow2D, valley: bool, creek: CreekCrossing, now_ms: float) -> Dictionary:
	var cue_at := Vector2.ZERO
	var cue_radius := 0.0
	var cue_time := INF
	var next_cut := INF
	var next_dir := ""
	for key: Variant in nodes.keys():
		var n_obj: NoteObject = nodes[key] as NoteObject
		n_obj.sync_runtime()
		n_obj.is_fever_active = engine.is_fever_active
		if valley and n_obj.note_data["enemy_type"] in ["bamboo","straw"]:
			n_obj.cue_top_limit = camera.get_screen_center_position().y-vp_size.y*.37-n_obj.position.y
		if valley and n_obj.note_data["enemy_type"] == "stone":
			n_obj.stone_turn = creek.coverage
			n_obj.position = creek.project(n_obj.route_point)
			n_obj.scale = Vector2.ONE*clampf(creek.depth_scale(n_obj.route_point.x),.76,1.2)
			n_obj.cue_clearance = maxf(78.0,(player.global_position.x+142.0-n_obj.position.x)/n_obj.scale.x)*creek.coverage
			n_obj.opponent_clearance = 0.
			if creek.coverage>.001 and creek.duel.contacts.has(float(n_obj.note_data["time_ms"])):
				# Either fighter can be higher on the approach. Leave a full brush circle
				# above the nearest hat, then keep it inside the playable screen.
				var crown := creek.duel.joints["HighKnot"].global_position+Vector3.UP*.15
				var hat := creek.joints["Head"].global_position+Vector3.UP*.60
				var head_y := minf(creek.camera.unproject_position(crown).y,creek.camera.unproject_position(hat).y)
				var cap := creek.area.position.y+maxf(creek.area.size.y*.165,head_y/creek.view.size.y*creek.area.size.y-73.)
				n_obj.opponent_clearance = maxf(0.,n_obj.cue_center().y+(n_obj.position.y-cap)/n_obj.scale.y)*creek.coverage
		if n_obj.visible and str(n_obj.note_data["type"]) in ["parry","slash","frenzy"]:
			var until := float(n_obj.note_data["time_ms"]) + maxf(float(n_obj.note_data["duration_ms"]), 1400)
			if now_ms >= float(n_obj.note_data["time_ms"]) and now_ms <= until:
				n_obj.position = path_follow.position + Vector2(92 if valley else 36,0)
		if valley and n_obj.note_data["enemy_type"] == "leaf_fan":
			n_obj.cue_clearance = maxf(0.0,player.global_position.x+146.-n_obj.position.x)*smoothstep(0.,.30,creek.coverage)
		var eta := float(n_obj.note_data["time_ms"])-now_ms
		if n_obj.note_data["state"] not in ["completed","missed"]:
			var lead := eta
			var direction := str(n_obj.note_data["dir"])
			if n_obj.note_data["type"] == "slash":
				for sub: Dictionary in n_obj.note_data["sub_hits"]:
					if sub["state"] == "pending":
						lead = float(sub["time_ms"])-now_ms
						direction = sub["dir"]
						break
			if n_obj.note_data["type"] in ["note","slash"] and lead >= -65. and lead < minf(next_cut,170.):
				next_cut = lead
				next_dir = direction
		if n_obj.visible and n_obj.note_data["state"] not in ["completed","missed"] and eta<cue_time and eta<850:
			var badge := n_obj.cue_center()
			cue_at = n_obj.get_global_transform_with_canvas()*badge
			cue_radius = n_obj.scale.x*57
			cue_time = eta
	player.prepare_cut(next_dir,next_cut)
	return {"position": cue_at, "radius": cue_radius}
