extends "res://qa_temp/ProtectedReview.gd"
func run() -> void:
	dst=OS.get_cmdline_user_args()[0]
	GameManager.chapter=1
	GameManager.current_chart_path=Campaign.path_for(1)
	stage=preload("res://scenes/gameplay/GameStage.tscn").instantiate()
	add_child(stage)
	stage.set_process(false)
	Conductor.set_process(false)
	stage.judge_engine.set_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var p:=stage._passage
	setup(30800.)
	var who:=0
	var best:=INF
	for id: int in p.opponents:
		var actor:=p.opponents[id] as CampaignActor
		var note:=stage._note_nodes[id] as NoteObject
		var drift:=absf(float(note.note_data["time_ms"])-32000.)
		if actor.form=="pole" and drift<best:
			who=id
			best=drift
	var actor:=p.opponents[who] as CampaignActor
	for ms: int in [31800,32000,32072]:
		for n in 12: step(ms-(11-n)*16.6667,1./60.)
		var tag:=str(ms)
		await snap(tag+"-game",get_viewport())
		var cp:=actor.rig["Torso"].global_position
		await zoom(tag+"-front",p.lens,p.world,cp+Vector3.UP*.11,actor.global_basis*Vector3(.44,.16,-1.),1.45)
		await zoom(tag+"-back",p.lens,p.world,cp+Vector3.UP*.11,actor.global_basis*Vector3(.44,.20,1.),1.45)
		print("REVIEW ",who," ",ms," visible ",actor.is_visible_in_tree())
	Conductor.stop_song()
	stage.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit()
