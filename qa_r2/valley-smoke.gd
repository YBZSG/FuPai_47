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
	print("R2_NATIVE_SMOKE failures=",failed)
	quit(1 if failed else 0)
