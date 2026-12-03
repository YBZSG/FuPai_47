extends Node

var faults := 0

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: faults+=1

func _ready() -> void:
	var actor := CampaignActor.new()
	add_child(actor)
	actor.build("knife")
	var note := NoteObject.new()
	var axes := []
	var peak_bend := Vector2.ZERO
	var deepest_fold := 0.
	var rearward := -INF
	for direction: String in ["right","left","up","down"]:
		note.note_data={"id":0,"type":"note","time_ms":2500.,"dir":direction,"state":"pending"}
		var last := Vector3.ZERO
		var worst := 0.
		for frame in 1501:
			actor.enemy_pose(1800.+frame,note)
			for s: String in ["L","R"]:
				var wrist := actor.rig["Wrist"+s]
				var fore := wrist.global_position-actor.rig["Elbow"+s].global_position
				var bend := rad_to_deg(fore.angle_to(-wrist.global_basis.y))
				if s=="L":
					peak_bend.x=maxf(peak_bend.x,bend)
					if frame<145: rearward=maxf(rearward,fore.z)
				else: peak_bend.y=maxf(peak_bend.y,bend)
				var upper := actor.rig["Elbow"+s].global_position-actor.rig["Shoulder"+s].global_position
				deepest_fold=maxf(deepest_fold,rad_to_deg(upper.angle_to(fore)))
			var tip := actor.rig["SwordGrip"].to_global(Vector3(0,0,-.64))
			if frame: worst=maxf(worst,tip.distance_to(last))
			last=tip
		check(worst<.035,"%s blade remains continuous at 1 ms sampling: %.4f m/ms"%[direction,worst])
		actor.enemy_pose(2500.,note)
		check(absf(actor.lowest_sole("L").y)<.015 and absf(actor.lowest_sole("R").y)<.015,"%s stance keeps both soles on the ground: %.4f / %.4f m"%[direction,actor.lowest_sole("L").y,actor.lowest_sole("R").y])
		axes.append(-actor.rig["SwordGrip"].global_basis.z.normalized())
	check((axes[0] as Vector3).dot(axes[1])<0. and (axes[2] as Vector3).dot(axes[3])<0.,"horizontal and vertical cuts have opposing contact axes")
	check(rearward<-.10,"idle left hand stays forward of the elbow by %.3f m"%-rearward)
	check(peak_bend.x<16. and peak_bend.y<30.,"forearm to hand across four cuts: left %.2f, sword %.2f degrees"%[peak_bend.x,peak_bend.y])
	check(deepest_fold<125.,"the swordsman's forearm clears the upper sleeve through all four cuts: %.1f degrees"%deepest_fold)
	var target := Vector3(.04,1.37,-.52)
	actor.meet_blade(target,1.)
	var touch := actor.rig["SwordGrip"].to_local(target)
	var bend := actor.rig["WristR"].global_position-actor.rig["ElbowR"].global_position
	check(Vector2(touch.x,touch.y).length()<.002 and -touch.z>.15 and -touch.z<.64 and bend.angle_to(-actor.rig["WristR"].global_basis.y)<.35,"the bound blade meets on its edge with a relaxed wrist")
	note.note_data={"id":0,"type":"slash","time_ms":2500.,"state":"pending","sub_hits":[{"time_ms":2500.,"dir":"up","state":"pending"},{"time_ms":3000.,"dir":"left","state":"pending"},{"time_ms":3500.,"dir":"down","state":"pending"}]}
	var last := Vector3.ZERO
	var worst := 0.
	var previous_torso := Quaternion.IDENTITY
	var torso_jump := 0.
	for frame in 2001:
		actor.enemy_pose(2200.+frame,note,1.)
		var tip := actor.rig["SwordGrip"].to_global(Vector3(0,0,-.64))
		if frame:
			worst=maxf(worst,tip.distance_to(last))
			torso_jump=maxf(torso_jump,actor.rig["Torso"].quaternion.angle_to(previous_torso))
		last=tip
		previous_torso=actor.rig["Torso"].quaternion
	check(worst<.035,"three-hit transitions remain continuous at 1 ms sampling: %.4f m/ms"%worst)
	check(torso_jump<.025,"torso also blends across successive cuts: %.4f radians/ms"%torso_jump)
	var patch_names := []
	for patch: Dictionary in actor.tailored_cloth.patches: patch_names.append(str(patch["name"]).get_slice("/",1))
	check(patch_names==["BackL","FrontL","BackR","FrontR","ScarfTie1","ScarfTie2","ScarfTie3"],"four live jacket panels and three headband ends bind to the fitted costume")
	var finger_hand := actor.rig["Anatomical hand R"] as MeshInstance3D
	check(finger_hand.get_parent()==actor.rig["WristR"] and actor.rig["SwordGrip"].get_parent()==finger_hand.get_parent(),"modeled palm and sword share the animated wrist")
	note.feedback_ms=3500.
	note._grade="perfect"
	actor.pigment.set_shader_parameter("dissolve",1.)
	actor.enemy_pose(4500.,note,1.)
	var vanished := true
	for part: Node in actor.rig.values():
		if part is MeshInstance3D:
			var dye := (part as MeshInstance3D).material_override as ShaderMaterial
			vanished=vanished and float(dye.get_shader_parameter("dissolve"))==1.
	check(vanished,"clothes dissolve with the body without floating remains")
	note.free()
	print("KNIFE_MOTION_DONE failures=",faults)
	get_tree().quit(1 if faults else 0)
