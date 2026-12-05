extends SceneTree
var out_dir: String
var stage
var clock
var passage
var events := []
var errors := 0
var actor_ids := {}
var pairing_ok := false

func _initialize() -> void:
	run.call_deferred()

func fail(detail: String) -> void:
	errors+=1
	push_error(detail)

func run() -> void:
	out_dir=OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var manager=root.get_node("GameManager")
	clock=root.get_node("Conductor")
	change_scene_to_file("res://scenes/loading/Boot.tscn")
	await scene_changed
	manager.chapter=2
	manager.current_chart_path="res://data/charts/stockade.json"
	print("Loading stockade")
	var gameplay=load("res://scenes/gameplay/GameStage.tscn")
	print("Loaded stockade resources")
	change_scene_to_packed(gameplay)
	await scene_changed
	for tick in 1600:
		await process_frame
		if current_scene and current_scene.scene_file_path=="res://scenes/gameplay/GameStage.tscn" and clock.is_playing: break
	stage=current_scene
	if not stage or stage.scene_file_path!="res://scenes/gameplay/GameStage.tscn" or not clock.is_playing:
		fail("Chapter 3 did not enter gameplay")
		quit(1)
		return
	passage=stage._passage
	stage.set_process(false)
	stage.judge_engine.set_process(false)
	clock.set_process(false)
	clock._audio_player.stream_paused=true
	print("STOCKADE shots ",passage.depth_shots)
	for phase in [["paper",3800.,4450.],["guard",17400.,18400.],["volley",39300.,41300.],["chief",83500.,84500.],["chiefpaper",114550.,115180.]]:
		await scan(phase[0],phase[1],phase[2])
	await scan("turn",17870.,18238.,17,17840.,18200.)
	var crosses=[]
	for entry in events:
		if str(entry.tag).begins_with("turn"):crosses.append(entry)
	if crosses.size()<3 or crosses[0].mix!=0. or crosses[-1].mix!=1.:
		fail("Missing endpoint of the chapter 3 reveal")
	for entry in crosses:
		if entry.actor_id!=crosses[0].actor_id:fail("Cast changed during the turn")
	var baked=load("res://assets/art/campaign/stockade_guard_strokes.png").get_image()
	baked.save_png(out_dir+"/packed-sheet.png")
	var f=FileAccess.open(out_dir+"/fight.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(events,"\t"));f.close()
	print("FIGHT_DONE samples=",events.size()," errors=",errors)
	quit(1 if errors else 0)

func scan(label:String,from_ms:float,to_ms:float,target:=-1,reveal_a:=0.,reveal_b:=0.) -> void:
	stage._reset_notes(maxf(0.,from_ms-1800.))
	stage._active_phrase=-1
	clock.seek_to(from_ms)
	clock._audio_player.stream_paused=true
	var viewport: Vector2=stage.get_viewport_rect().size
	stage.camera.position=Vector2(stage.terrain.curve.sample_baked(stage.terrain.sample_distance(from_ms)).x+viewport.x*(.5-stage._get_camera_anchor_x(from_ms)),stage.terrain.ground_at(from_ms)-viewport.y*.15)
	stage.camera.reset_smoothing()
	await process_frame
	var saved={}
	for i in ceili((to_ms-from_ms)*60./1000.)+1:
		var ms:=from_ms+i*1000./60.
		clock.song_time_ms=ms
		stage._process(1./60.)
		stage.camera.force_update_scroll()
		var id=target
		if label=="paper": id=1
		if label=="guard": id=17
		if label=="chief": id=105
		if label=="chiefpaper":id=139
		if label=="volley":id=48 if ms<40180. else 49
		var n=stage._note_nodes[id]
		var actor=passage.opponents[int(passage._cast_anchor(n).note_data.id)]
		if label=="volley" and stage._note_nodes.has(48) and stage._note_nodes.has(49):
			if actor.stockade_guard or actor.form!="thrower":fail("Paired volley and body have wrong cast")
			if n.fighter.painted and n.fighter.paper_role!="thrower":fail("Paired volley and body changed costume")
		if label in ["paper","guard","turn"] and not actor.stockade_guard:fail("Guard cast lost at "+str(ms))
		if label in ["chief","chiefpaper"] and (actor.stockade_guard or actor.form!="captain"):fail("Elite lost chief cast")
		var shots: Array=[]
		match label:
			"paper":shots=[3933.,4117.,4233.,4250.,4317.]
			"guard":shots=[17667.,17983.,18000.,18100.,18150.,18200.]
			"chief":shots=[83667.,83983.,84000.]
			"chiefpaper":shots=[114750.,114983.,115000.]
			"volley":shots=[39733.,40267.,40983.]
			"turn":shots=[lerpf(reveal_a,reveal_b,.41),lerpf(reveal_a,reveal_b,.65),lerpf(reveal_a,reveal_b,.71),lerpf(reveal_a,reveal_b,.99)]
		for k in shots.size():
			if ms<shots[k] or saved.has(k):continue
			saved[k]=true
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var tag="%s-%d"%[label,roundi(ms)]
			var img:=root.get_texture().get_image()
			var p:Vector2=passage.project_point(actor.position)
			var pos:Vector2=stage.get_canvas_transform()*p*Vector2(img.get_size())/viewport
			var height:float=passage.project_point(actor.position+Vector3.UP).distance_to(p)*img.get_height()/viewport.y
			var event={"tag":tag,"id":id,"actor_id":actor.get_instance_id(),"actor":actor.form,"guard":actor.stockade_guard,"paper":n.fighter.paper_role,"painted":n.fighter.painted,"visible":actor.visible,"mix":passage.cast_mix,"time":ms,"foot":[pos.x,pos.y],"px_per_m":height,"state":n.note_data.state,"cell":roundi(n.fighter.stroke_frame(ms))}
			events.append(event)
			if n.fighter.painted and n.fighter.paper_role!=("stockade_guard" if actor.stockade_guard else actor.form):fail("Mismatched paper sheet "+tag)
			if img.save_png(out_dir+"/"+tag+".png")!=OK:fail("Screenshot "+tag)
			print("FRAME ",JSON.stringify(event))
		if n.note_data.type=="note" and absf(ms-float(n.note_data.time_ms))<8.34 and n.note_data.state=="pending":
			stage.judge_engine._on_swipe_detected(1,str(n.note_data.dir),false,ms)
		stage.judge_engine._process(1./60.)
