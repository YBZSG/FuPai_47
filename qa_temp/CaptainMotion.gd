extends Node

var faults := 0

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: faults+=1

func _ready() -> void:
	var actor := CampaignActor.new()
	add_child(actor)
	actor.build("captain")
	var steel: MeshInstance3D=actor.rig["Blade"]
	var vertices: PackedVector3Array=steel.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var note := NoteObject.new()
	var axes := []
	for direction: String in ["right","left","up","down"]:
		note.note_data={"id":0,"type":"note","time_ms":2500.,"dir":direction,"state":"pending"}
		var last := Vector3.ZERO
		var worst := 0.
		var clearance := INF
		for frame in 1501:
			actor.enemy_pose(1800.+frame,note)
			for vertex in vertices:
				clearance=minf(clearance,steel.to_global(vertex).y)
			var tip := actor.rig["SwordGrip"].to_global(Vector3(0,0,-.98))
			if frame: worst=maxf(worst,tip.distance_to(last))
			last=tip
		check(worst<.085,"%s 80 ms saber attack stays within 85 m/s at 1 ms sampling: %.4f m/ms"%[direction,worst])
		check(clearance>=0.,"%s cut keeps the blade above the deck: %.3f m"%[direction,clearance])
		actor.enemy_pose(2500.,note)
		check(absf(actor.lowest_sole("L").y)<.015 and absf(actor.lowest_sole("R").y)<.015,"%s stance keeps both soles on the ground: %.4f / %.4f m"%[direction,actor.lowest_sole("L").y,actor.lowest_sole("R").y])
		axes.append(-actor.rig["SwordGrip"].global_basis.z.normalized())
	check((axes[0] as Vector3).dot(axes[1])<0. and (axes[2] as Vector3).dot(axes[3])<0.,"horizontal and vertical cuts have opposing contact axes")
	note.note_data={"id":0,"type":"slash","time_ms":2500.,"state":"pending","sub_hits":[{"time_ms":2500.,"dir":"up","state":"pending"},{"time_ms":3000.,"dir":"left","state":"pending"},{"time_ms":3500.,"dir":"down","state":"pending"}]}
	var last := Vector3.ZERO
	var worst := 0.
	var previous_torso := Quaternion.IDENTITY
	var torso_jump := 0.
	for frame in 2001:
		actor.enemy_pose(2200.+frame,note,1.)
		var tip := actor.rig["SwordGrip"].to_global(Vector3(0,0,-.98))
		if frame:
			worst=maxf(worst,tip.distance_to(last))
			torso_jump=maxf(torso_jump,actor.rig["Torso"].quaternion.angle_to(previous_torso))
		last=tip
		previous_torso=actor.rig["Torso"].quaternion
	check(worst<.085,"three-hit blade speed stays within the same bound at 1 ms sampling: %.4f m/ms"%worst)
	check(torso_jump<.035,"torso also blends across successive cuts: %.4f radians/ms"%torso_jump)
	var seam_error := 0.
	for edge: float in [2170.,2420.,2500.,2615.,2620.,2780.,2920.,3000.,3115.,3120.,3280.,3420.,3500.]:
		actor.enemy_pose(edge-.01,note)
		var a := actor.rig["SwordGrip"].to_global(Vector3(0,0,-.98))
		actor.enemy_pose(edge+.01,note)
		seam_error=maxf(seam_error,a.distance_to(actor.rig["SwordGrip"].to_global(Vector3(0,0,-.98))))
	check(seam_error<.002,"0.02 ms samples at windup, release and combo seams show no position jump: %.6fm"%seam_error)
	note.note_data={"id":0,"type":"note","time_ms":2500.,"dir":"down","state":"pending"}
	actor.enemy_pose(2190.,note)
	var raised := -actor.rig["SwordGrip"].global_basis.z.normalized()
	actor.enemy_pose(2400.,note)
	var held := -actor.rig["SwordGrip"].global_basis.z.normalized()
	check(raised.dot(held)>.998 and held.y>.55,"raised blade holds its anticipation through the delayed contact")
	actor.enemy_pose(2500.,note)
	check((-actor.rig["SwordGrip"].global_basis.z.normalized()).y<-.5,"descending blade reaches the contact axis on the chart beat")
	note.free()
	print("CAPTAIN_MOTION_DONE failures=",faults)
	get_tree().quit(1 if faults else 0)
