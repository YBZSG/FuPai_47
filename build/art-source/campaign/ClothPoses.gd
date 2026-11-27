extends Node

const JOINTS := ["Pelvis","Torso","Head","ShoulderL","ShoulderR","ElbowL","ElbowR","WristL","WristR","ThighL","ThighR","ShinL","ShinR","AnkleL","AnkleR","CoatL","CoatR","RibbonL","RibbonR","RibbonEndL","RibbonEndR"]

func _ready() -> void:
	call_deferred("capture")

func capture() -> void:
	var actor := CampaignActor.new()
	add_child(actor)
	actor.build("traveler")
	var player := Player.new()
	add_child(player)
	player.set_process(false)
	var clips := {}
	for label: String in ["run","walk","advance","right","left","up","down","guard","push"]:
		player.reset()
		var frames := []
		for frame in 240:
			var ms := frame*1000./60.
			var phase := fposmod(float(frame)/40.,1.)
			player.run_drive=.25 if label=="walk" else .8
			player.stride_phase=phase*4.
			if label in ["right","left","up","down"]:
				if frame>=160 and frame<172: player.prepare_cut(label,(172-frame)*1000./60.)
				if frame==172: player.play_slash(label)
				if frame==173: player._ready_dir=""
			elif label=="guard" and frame>=160: player.set_guard(true)
			elif label=="push" and frame>=160: player.set_hold_push(true,"right")
			player._process(1./60.)
			player.footwork_phase=phase
			if label=="advance": player.footwork_weight=1.
			for side in 2:
				var p := fposmod(phase+side*.5,1.)
				player.run_feet[side]=(InkRun.sole(p,player.run_drive)*Vector2(.74,1.)).lerp(InkRun.advance_sole(p),player.footwork_weight)
			actor.hero_body(ms,player)
			var pose := {}
			for key: String in JOINTS:
				var joint := actor.rig[key]
				var q := joint.quaternion
				var p := joint.position
				pose[key]=[p.x,p.y,p.z,q.x,q.y,q.z,q.w]
			frames.append(pose)
		clips[label]=frames
	var output := OS.get_cmdline_user_args()[0]
	var file := FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify({"fps":60,"cycle":40,"clips":clips}))
	file.close()
	print("CLOTH_POSES ",clips.size()," x 240 frames")
	player.free()
	actor.free()
	get_tree().quit()
