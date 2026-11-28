extends SceneTree

# Run in a scratch Godot project containing the author's Standard GLB.
# godot --headless --script sample_quaternius.gd -- <output-directory>
func _initialize() -> void:
	sample.call_deferred()

func sample() -> void:
	var source := load("res://AnimationLibrary_Godot_Standard.glb") as PackedScene
	var model := source.instantiate()
	root.add_child(model)
	var skeleton := model.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	var player := model.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
	var joints: Array[int] = []
	for side: String in ["R","L"]:
		for part: String in ["upper_arm","forearm","hand"]:
			joints.append(skeleton.find_bone("DEF-"+part+"."+side))
	assert(-1 not in joints)
	var right := skeleton.get_bone_global_rest(joints[0]).origin-skeleton.get_bone_global_rest(joints[3]).origin
	right.y=0.
	right=right.normalized()
	var frame := Basis(right,Vector3.UP,right.cross(Vector3.UP))
	for clip: String in ["Sword_Idle","Push_Loop"]:
		# Godot's glTF importer consumes the loop suffix when naming animations.
		var imported := clip.trim_suffix("_Loop")
		if not player.has_animation(imported):
			push_error("Missing "+imported+" in "+str(player.get_animation_list()))
			quit(1)
			return
		player.play(imported)
		var duration := player.current_animation_length
		var sample_count := roundi(duration*30.)
		var motion := Animation.new()
		motion.length=duration
		motion.loop_mode=Animation.LOOP_LINEAR
		motion.resource_name=clip
		for joint: String in ["WristR","ElbowR","WristL","ElbowL"]:
			var idx := motion.add_track(Animation.TYPE_POSITION_3D)
			motion.track_set_path(idx,NodePath(joint))
		for i in sample_count+1:
			var t := duration*i/sample_count
			player.seek(t,true)
			skeleton.force_update_all_bone_transforms()
			for side in 2:
				var base := side*3
				var shoulder := skeleton.get_bone_global_pose(joints[base]).origin
				var elbow := skeleton.get_bone_global_pose(joints[base+1]).origin
				var wrist := skeleton.get_bone_global_pose(joints[base+2]).origin
				# Preserve elbow direction and remap each segment to the costume rig.
				var upper := frame.inverse()*(elbow-shoulder).normalized()*.255
				var fore := frame.inverse()*(wrist-elbow).normalized()*.225
				motion.position_track_insert_key(2*side,t,upper+fore)
				motion.position_track_insert_key(2*side+1,t,upper)
				if i==0 or i==sample_count/2: print(clip," ",side," arm ",upper," wrist ",upper+fore)
		var path := OS.get_cmdline_user_args()[0].path_join(clip.to_snake_case()+".tres")
		assert(ResourceSaver.save(motion,path)==OK)
	model.free()
	quit()
