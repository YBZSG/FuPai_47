extends SceneTree
var failed := 0
func _initialize() -> void:
	run.call_deferred()

func require(ok: bool, why: String) -> void:
	if not ok:
		failed += 1
		push_error("R2_CHECK: "+why)

func sample(stage: Node,clock: Node,ms: float) -> Vector2:
	clock.song_time_ms=ms
	stage._process(1./60.)
	return stage.path_follow.position

# Use actual node transforms and actual chapter data at the reported transitions.
# This probes two resolution paths, not physical touch or human judgement.
func cue_transition(stage: Node, clock: Node, first_id: int, next_id: int, beat: float, tail: bool, success: bool) -> void:
	stage._reset_notes(0.)
	await process_frame
	var leader: Node = stage._note_nodes[first_id]
	var next: Node = stage._note_nodes[next_id]
	for id: int in stage._note_nodes:
		var obj: Node = stage._note_nodes[id]
		if id!=first_id and float(obj.note_data["time_ms"])<beat-310.:
			obj.note_data["state"]="completed"
	if tail:
		leader.note_data["state"]="active"
		leader.note_data["hold_body_done"]=true
		require(is_inf(leader.r2_body_cue_ms()),"held start must not compete with its release")
		require(leader.r2_tail_cue_ms()==beat,"release timing remains reserved after body completion")
	else:
		for shot: Dictionary in leader.note_data["volley"]:
			if float(shot["time_ms"])<beat: shot["state"]="hit"
		require(leader.r2_body_cue_ms()==beat,"guard deadline follows its last unresolved projectile")
	var paired := 0
	for frame in range(42):
		var ms := beat-310.+float(frame)*1000./60.
		clock.song_time_ms=ms
		leader._process(0.)
		next._process(0.)
		sample(stage,clock,ms)
		var a := 2*first_id+(1 if tail else 0)
		var b := 2*next_id
		if stage._r2_cue_offsets.has(a) and stage._r2_cue_offsets.has(b):
			var local: Vector2 = leader.r2_tail_center()+leader.r2_tail_displacement if tail else leader.cue_center()
			var pa: Vector2 = leader.get_global_transform_with_canvas()*local
			var pb: Vector2 = next.get_global_transform_with_canvas()*next.cue_center()
			require(pa.distance_to(pb)>103.,"overlapping actionable centers near "+str(ms))
			paired+=1
		var release_ms := beat+(6. if success else 185.)
		if ms>=release_ms and leader.note_data["state"]!="completed":
			# Prime the hit/timeout aftermath; the smoke's opening verifies real input.
			if tail:
				leader.note_data["end_note_state"]="hit" if success else "missed"
			else:
				leader.note_data["volley"][-1]["state"]="hit" if success else "missed"
			leader.note_data["state"]="completed"
	require(paired>1,"transition did not exercise two simultaneously scheduled cues")
	print("R2_CUE_TRANSITION ",first_id," -> ",next_id," resolved_as=",("hit" if success else "miss")," paired_frames=",paired)


func run() -> void:
	var manager := root.get_node("GameManager")
	var clock := root.get_node("Conductor")
	manager.chapter=0
	manager.current_chart_path="res://data/charts/valley.json"
	var packed := load("res://scenes/gameplay/GameStage.tscn") as PackedScene
	require(packed!=null,"GameStage not loadable")
	if packed==null: quit(1);return
	change_scene_to_packed(packed)
	await scene_changed
	var stage := current_scene
	for i in 900:
		if clock.is_playing:break
		await process_frame
	if not clock.is_playing: push_error("Valley audio did not start");quit(1);return
	stage.set_process(false)
	stage.judge_engine.set_process(false)
	clock.set_process(false)
	stage._reset_notes(0.)
	require(stage._independent_encounters,"chapter did not activate authored encounters")
	require(stage._note_nodes.size()==57,"57 presented scripted encounters")
	require(stage.creek.stones.size()==17,"16 stones and one exit")
	await process_frame
	var note: Node = stage._note_nodes.get(1)
	var plant: Dictionary=stage._chart_data["encounters"]["1"]
	var p := Vector2(plant["target"][0],plant["target"][1])
	require(Vector2(stage.terrain.bamboo[1]["cut"]).distance_to(p)<.08,"bamboo target uses authored anchor")
	var _pos := sample(stage,clock,4569.)
	stage.judge_engine._on_swipe_detected(0,"right",false,4569.)
	require(note.note_data["state"]=="completed","real simulator swipe resolves first note")
	var before:=sample(stage,clock,5638.)
	stage.judge_engine._update_notes(5980.)
	var after:=sample(stage,clock,6050.)
	require(after.x>before.x+100.,"intentional miss did not halt route")
	var target: Node=stage._note_nodes.get(23)
	require(target!=null and target.valley_straw_root.is_finite(),"straw owns a fixed support")
	var pinned:Vector2=target.valley_straw_root
	_pos=sample(stage,clock,37120.)
	require(pinned==target.valley_straw_root,"straw foot unchanged during hold")
	_pos=sample(stage,clock,57068.)
	require(stage.creek.duel.contacts.has(57068.),"three-dimensional fan strike still registered")
	_pos=sample(stage,clock,127876.)
	require(stage._note_nodes.has(90),"coda authored last note remains")
	for success: bool in [true,false]:
		await cue_transition(stage,clock,28,30,45283.,true,success)
		await cue_transition(stage,clock,53,58,79569.,false,success)
		await cue_transition(stage,clock,60,61,83056.,false,success)
	print("R2_NATIVE_SMOKE failures=",failed)
	quit(1 if failed else 0)
