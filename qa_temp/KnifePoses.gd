extends Node

const JOINTS := ["Pelvis","Torso","Head","ShoulderL","ShoulderR","ElbowL","ElbowR","WristL","WristR","ThighL","ThighR","ShinL","ShinR","AnkleL","AnkleR","CoatL","CoatR","RibbonL","RibbonR","RibbonEndL","RibbonEndR"]

func _ready() -> void:
	call_deferred("capture")

func capture() -> void:
	var actor := CampaignActor.new()
	add_child(actor)
	actor.build("knife")
	actor.cloth.pigments.clear()
	actor.cloth.hems.clear()
	var note := NoteObject.new()
	var clips := {}
	for label: String in ["guard","right","left","up","down","air_right","air_left","air_up","air_down","recoil","air_recoil","push","retreat"]:
		var direction := label.trim_prefix("air_")
		if direction in ["guard","recoil","push","retreat"]: direction="right"
		note.note_data={"id":0,"type":"hold" if label=="push" else "note","time_ms":2400.,"dir":direction,"state":"active" if label=="push" else "pending"}
		note.feedback_ms=2400. if label.ends_with("recoil") else -INF
		note._grade="perfect" if label.ends_with("recoil") else ""
		var frames := []
		for frame in 240:
			var ms := frame*1000./60.
			var air := 1. if label.begins_with("air_") else 0.
			if label in ["guard","push","retreat"]: note.note_data["time_ms"]=ms+2000.
			if label=="retreat":
				actor.transform=track(ms)
				actor.retreat_steps(ms,0.,500.,track)
			actor.enemy_pose(ms,note,air,0.,0.)
			var pose := {}
			for key: String in JOINTS:
				var joint := actor.rig[key]
				var q := joint.quaternion
				var p := joint.position
				pose[key]=[p.x,p.y,p.z,q.x,q.y,q.z,q.w]
			frames.append(pose)
		clips[label]=frames
	var file := FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	file.store_string(JSON.stringify({"fps":60,"contact_frame":144,"clips":clips}))
	file.close()
	print("KNIFE_POSES ",clips.size()," x 240 frames")
	note.free()
	actor.free()
	get_tree().quit()

func track(ms: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY,Vector3(0,0,ms*.004))
