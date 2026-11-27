extends Node

const JOINTS := ["Pelvis","Torso","Head","ShoulderL","ShoulderR","ElbowL","ElbowR","WristL","WristR","ThighL","ThighR","ShinL","ShinR","AnkleL","AnkleR","CoatL","CoatR","RibbonL","RibbonR","RibbonEndL","RibbonEndR"]

func _ready() -> void:
	capture.call_deferred()

func capture() -> void:
	var form := OS.get_cmdline_user_args()[0]
	var actor := CampaignActor.new()
	add_child(actor)
	actor.build(form)
	var clips := {}
	var labels := ["guard","motion","recoil"] if form=="thrower" else ["guard","motion","push","recoil","retreat"]
	labels.append_array(["air_guard","air_motion","air_recoil"] if form=="thrower" else ["air_guard","air_motion","air_push","air_recoil"])
	for label: String in labels:
		var action := label.trim_prefix("air_")
		var frames := []
		for frame in 240:
			var ms := frame*1000./60.
			actor.retreat_feet.clear()
			actor.retreat_weight=0.
			if label=="retreat":
				actor.transform=track(ms)
				actor.retreat_steps(ms,0.,500.,track)
			else: actor.transform=Transform3D.IDENTITY
			var recoil := smoothstep(0.,70.,ms-2400.)*(1.-smoothstep(120.,430.,ms-2400.)) if action=="recoil" else 0.
			actor.bridge_body(ms,ms-2400. if action=="motion" else INF,1. if action=="push" else 0.,recoil,INF,1. if label.begins_with("air_") else 0.)
			var pose := {}
			for key: String in JOINTS:
				var joint := actor.rig[key]
				var q := joint.quaternion
				var p := joint.position
				pose[key]=[p.x,p.y,p.z,q.x,q.y,q.z,q.w]
			if form=="pole":
				var joint := actor.rig["Pole"]
				var q := joint.quaternion
				var p := joint.position
				pose["Pole"]=[p.x,p.y,p.z,q.x,q.y,q.z,q.w]
			frames.append(pose)
		clips[label]=frames
	var file := FileAccess.open(OS.get_cmdline_user_args()[1],FileAccess.WRITE)
	file.store_string(JSON.stringify({"fps":60,"contact_frame":144,"clips":clips}))
	file.close()
	print("BRIDGE_POSES ",form," ",clips.size()," x 240 frames")
	actor.free()
	get_tree().quit()

func track(ms: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY,Vector3(0,0,ms*.004))
