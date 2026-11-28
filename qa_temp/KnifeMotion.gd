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
	for direction: String in ["right","left","up","down"]:
		note.note_data={"id":0,"type":"note","time_ms":2500.,"dir":direction,"state":"pending"}
		var last := Vector3.ZERO
		var worst := 0.
		for frame in 1501:
			actor.enemy_pose(1800.+frame,note)
			var tip := actor.rig["SwordGrip"].to_global(Vector3(0,0,-.64))
			if frame: worst=maxf(worst,tip.distance_to(last))
			last=tip
		check(worst<.035,"%s blade remains continuous at 1 ms sampling: %.4f m/ms"%[direction,worst])
		actor.enemy_pose(2500.,note)
		check(absf(actor.lowest_sole("L").y)<.015 and absf(actor.lowest_sole("R").y)<.015,"%s stance keeps both soles on the ground: %.4f / %.4f m"%[direction,actor.lowest_sole("L").y,actor.lowest_sole("R").y])
		axes.append(-actor.rig["SwordGrip"].global_basis.z.normalized())
	check((axes[0] as Vector3).dot(axes[1])<0. and (axes[2] as Vector3).dot(axes[3])<0.,"horizontal and vertical cuts have opposing contact axes")
	note.note_data={"id":0,"type":"slash","time_ms":2500.,"state":"pending","sub_hits":[{"time_ms":2500.,"dir":"up"},{"time_ms":3000.,"dir":"left"},{"time_ms":3500.,"dir":"down"}]}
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
	check(actor.tailored_cloth.patches.size()==4 and actor.leg_skin.skeleton.get_bone_count()==9,"four live coat panels and nine bones bind both sleeve seams and knees")
	note.feedback_ms=3500.
	note._grade="perfect"
	actor.pigment.set_shader_parameter("dissolve",1.)
	actor.enemy_pose(4500.,note,1.)
	var vanished := true
	for side: String in ["L","R"]:
		for piece: String in ["Gathered upper sleeve ","Front riding gore ","Back riding gore "]:
			var dye := (actor.rig[piece+side] as MeshInstance3D).material_override as ShaderMaterial
			vanished=vanished and float(dye.get_shader_parameter("dissolve"))==1.
	check(vanished,"clothes dissolve with the body without floating remains")
	note.free()
	print("KNIFE_MOTION_DONE failures=",faults)
	get_tree().quit(1 if faults else 0)
