extends SceneTree
var stage
var clock
var counter := -1
var first := -1
var hits := []
const START := 3333.3333333333
const LENGTH := 205

func _initialize() -> void:
	open.call_deferred()

func open() -> void:
	var manager=root.get_node("GameManager")
	clock=root.get_node("Conductor")
	manager.chapter=2
	manager.current_chart_path="res://data/charts/stockade.json"
	var scene=load("res://scenes/gameplay/GameStage.tscn")
	change_scene_to_packed(scene)
	await scene_changed
	stage=current_scene
	for tick in 900:
		if clock.is_playing:break
		await process_frame
	if not clock.is_playing:
		push_error("Chapter did not start");quit(1);return
	stage.set_process(false)
	stage.judge_engine.set_process(false)
	clock.set_process(false)
	stage._reset_notes(0.)
	stage._active_phrase=-1
	clock.seek_to(START)
	var vp:Vector2=stage.get_viewport_rect().size
	stage.camera.position=Vector2(stage.terrain.curve.sample_baked(stage.terrain.sample_distance(START)).x+vp.x*(.5-stage._get_camera_anchor_x(START)),stage.terrain.ground_at(START)-vp.y*.15)
	stage.camera.reset_smoothing()
	for i in range(-24,0):
		clock.song_time_ms=START+i*1000./60.
		stage._process(1./60.)
	counter=0

func _process(_delta:float)->bool:
	if counter<0:return false
	if first<0:
		first=Engine.get_frames_drawn()
		print("FILM_START ",first)
	var t:=START+counter*1000./60.
	clock.song_time_ms=t
	stage._process(1./60.)
	for id in [1,2,3]:
		var n=stage._note_nodes[id]
		if absf(t-float(n.note_data.time_ms))<8.3 and n.note_data.state=="pending":
			stage.judge_engine._on_swipe_detected(1,str(n.note_data.dir),false,t)
			hits.append([id,n.note_data.state,t])
	stage.judge_engine._process(1./60.)
	stage.camera.force_update_scroll()
	counter+=1
	if counter>LENGTH:
		print("FILM_END ",Engine.get_frames_drawn()," paper ",stage._passage.cast_mix," hits ",JSON.stringify(hits))
		quit()
	return false
