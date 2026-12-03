class_name BridgeFigure
extends RefCounted

const ClothMotion := preload("res://assets/world/traveler_rig/TravelerCloth.gd")
const THROWER_ANIMS := preload("res://assets/world/bridge_figures/ThrowerAnims.glb")
const THROW_RELEASE_S := 0.7333
const THROW_FOLLOW_MS := 100.
const THROW_RECOVERY_SPEED := 1.18
const THROW_STANCE := [Vector3(-.18,0.,-.13),Vector3(.21,0.,.17)]
const MELEE_CONTACT_S := 0.48
const MELEE_SPEED := 1.25
var skeleton: Skeleton3D
var cloth: ClothMotion
var anim_clips: Dictionary[String,Animation] = {}
var anim_tracks: Dictionary[String,Dictionary] = {}
var anim_bones := PackedInt32Array()
var rest_rot: Array[Quaternion] = []
var rest_pos := PackedVector3Array()
var hips_bone := -1
var foot_bones := PackedInt32Array()
var joints: Dictionary[String,Node3D] = {}
var boots: Dictionary[String,PackedVector3Array] = {}
var palms: Dictionary[String,Vector3] = {}
var palm_frames: Dictionary[String,Basis] = {}
var shaft_frames: Dictionary[String,Basis] = {}
var forearms := PackedInt32Array()
var elbow_folds := PackedInt32Array()
var wrists := PackedInt32Array()
var twist_bones := PackedInt32Array()
var forearm_axes := PackedVector3Array()
var upper_twist_of: Dictionary[int,int] = {}
var upper_local_axis: Dictionary[int,Vector3] = {}
var sole_height := 0.0
var root: Node3D
var drivers: Array[Node3D] = []
var bone_ids := PackedInt32Array()
var parents := PackedInt32Array()
var offsets: Array[Basis] = []
var fingers := PackedInt32Array()
var finger_sides := PackedInt32Array()
var finger_rest: Array[Quaternion] = []
var finger_turn: Array[Quaternion] = []
var stone_release_local := Vector3.ZERO
var last_ms := -INF

func _init(body: Node3D, kind: String, ink: ShaderMaterial) -> void:
	root=body
	skeleton=body.find_child("Skeleton3D",true,false) as Skeleton3D
	skeleton.modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	cloth=ClothMotion.new()
	cloth.pattern=preload("ThrowerCloth.json") if kind=="thrower" else preload("CarrierCloth.json")
	var grasp: JSON=preload("ThrowerGrip.json") if kind=="thrower" else preload("CarrierGrip.json")
	skeleton.add_child(cloth)
	var fabrics := skeleton.find_children("*","MeshInstance3D",true,false)
	var dye := (fabrics[0] as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
	ink.set_shader_parameter("figure_colors",dye.albedo_texture)
	ink.set_shader_parameter("fabric_normals",dye.normal_texture)
	ink.set_shader_parameter(&"cloth_ink_guide",FigureSkin.CLOTH_FOLDS[kind])
	for mesh: MeshInstance3D in fabrics:
		mesh.material_override=ink
		mesh.set_instance_shader_parameter(&"woven_piece",true)
		if mesh.name in [&"CrossedJacket", &"Jacket", &"JacketHem", &"Lapel", &"LapelAndSash", &"Sash",
				&"Sleeve_L", &"Sleeve_R", &"Cuff_L", &"Cuff_R", &"Trousers", &"Wrap_L", &"Wrap_R"]:
			mesh.set_instance_shader_parameter(&"ink_cloth_piece",true)
		if mesh.name in [&"Face", &"Hair", &"Arm_L", &"Arm_R"]:
			mesh.set_instance_shader_parameter(&"ink_face_piece",true)
	_pivot("Pelvis","Hips",root)
	_pivot("Torso","Spine",joints["Pelvis"])
	_pivot("Head","Neck",joints["Torso"])
	for side: String in ["L","R"]:
		var suffix := "."+side
		_pivot("Shoulder"+side,"UpperArm"+suffix,joints["Torso"],"Forearm"+suffix)
		_pivot("Elbow"+side,"Forearm"+suffix,joints["Shoulder"+side],"Hand"+suffix,"UpperArm"+suffix)
		_pivot("Wrist"+side,"Hand"+suffix,joints["Elbow"+side],"","Forearm"+suffix)
		_pivot("Thigh"+side,"Thigh"+suffix,joints["Pelvis"],"Shin"+suffix)
		_pivot("Shin"+side,"Shin"+suffix,joints["Thigh"+side],"Foot"+suffix,"Thigh"+suffix)
		_pivot("Ankle"+side,"Foot"+suffix,joints["Shin"+side],"","Shin"+suffix)
		joints["Shoe"+side]=joints["Ankle"+side]
		var fit: Dictionary=grasp.data[side]
		palms[side]=_vector(fit.center)
		var distal := _vector(fit.distal)
		var across := _vector(fit.across)
		palm_frames[side]=Basis(distal,across,distal.cross(across))
		var shaft := _vector(fit.shaft)
		var transverse := distal.slide(shaft).normalized()
		shaft_frames[side]=Basis(transverse,shaft,transverse.cross(shaft))
		forearms.append(skeleton.find_bone("Forearm"+suffix))
		elbow_folds.append(skeleton.find_bone("ElbowFold"+suffix))
		wrists.append(skeleton.find_bone("Hand"+suffix))
		twist_bones.append(skeleton.find_bone("ForearmTwist"+suffix))
		forearm_axes.append((_rest("Hand"+suffix).origin-_rest("Forearm"+suffix).origin).normalized())
		var ua_bone := skeleton.find_bone("UpperArm"+suffix)
		var ut_bone := skeleton.find_bone("UpperArmTwist"+suffix)
		if ua_bone>=0 and ut_bone>=0:
			upper_twist_of[ua_bone]=ut_bone
			var ua_rest := skeleton.get_bone_global_rest(ua_bone)
			var fa_rest := skeleton.get_bone_global_rest(skeleton.find_bone("Forearm"+suffix))
			upper_local_axis[ua_bone]=(ua_rest.basis.inverse()*(fa_rest.origin-ua_rest.origin)).normalized()
		boots[side]=_outsole(skeleton.get_node("Shoe_"+side),_rest("Foot"+suffix).origin)
		for point: Vector3 in boots[side]: sole_height=maxf(sole_height,-point.y)
		for digit: String in ["Thumb","Index","Middle","Ring","Little"]:
			for phalanx in [1,2,3]:
				var joint := digit+str(phalanx)
				var bone := skeleton.find_bone(joint+suffix)
				var face := skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
				var pose: Array=fit.turns[joint]
				var turn := Quaternion(pose[0],pose[1],pose[2],pose[3]).normalized()
				var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
				fingers.append(bone)
				finger_sides.append(0 if side=="L" else 1)
				if kind=="carrier" and side=="R":
					var idle: Array=fit.rest_turns[joint]
					var relaxed := Quaternion(idle[0],idle[1],idle[2],idle[3]).normalized()
					finger_rest.append(rest*face.inverse()*relaxed*face)
				else:
					finger_rest.append(rest)
				finger_turn.append(rest*face.inverse()*turn*face)
	var load_scene: PackedScene=preload("StoneHeld.glb") if kind=="thrower" else preload("Yoke.glb")
	var load_node := load_scene.instantiate() as Node3D
	if kind=="thrower":
		joints["WristR"].add_child(load_node)
		load_node.scale=Vector3.ONE*.72
		load_node.position=palms["R"]
		joints["StoneHeld"]=load_node
		_load_thrower_anims()
		_apply_clip_pose(_sample_clip("throw",THROW_RELEASE_S),0.,0.,Vector3.ZERO,.18,1.,true)
		stone_release_local=root.to_local(load_node.global_position)
		skeleton.reset_bone_poses()
		_sync_drivers()
	else:
		joints["Torso"].add_child(load_node)
		load_node.position=joints["ShoulderL"].position+Vector3(.030,.052,0.)
		joints["Yoke"]=load_node
		for side: String in ["L","R"]: joints["Basket"+side]=load_node.find_child("Basket"+side,true,false)
	for mesh: MeshInstance3D in load_node.find_children("*","MeshInstance3D",true,false):
		mesh.material_override=ink
	if load_node is MeshInstance3D: (load_node as MeshInstance3D).material_override=ink

func _load_thrower_anims() -> void:
	hips_bone=skeleton.find_bone("Hips")
	foot_bones=PackedInt32Array([skeleton.find_bone("Foot.L"),skeleton.find_bone("Foot.R")])
	var scene := THROWER_ANIMS.instantiate()
	var player := scene.find_child("AnimationPlayer",true,false) as AnimationPlayer
	var bone_set: Dictionary[int,bool] = {}
	if player:
		for clip_name: String in ["idle","hit","melee","throw"]:
			if not player.has_animation(clip_name): continue
			var anim := player.get_animation(clip_name)
			anim_clips[clip_name]=anim
			var map: Dictionary = {}
			for t in anim.get_track_count():
				var path := anim.track_get_path(t)
				if path.get_subname_count()==0: continue
				var b := skeleton.find_bone(String(path.get_subname(0)))
				if b<0: continue
				bone_set[b]=true
				if not map.has(b): map[b]=[-1,-1]
				var kind := anim.track_get_type(t)
				if kind==Animation.TYPE_ROTATION_3D: map[b][0]=t
				elif kind==Animation.TYPE_POSITION_3D: map[b][1]=t
			anim_tracks[clip_name]=map
	scene.free()
	for b: int in bone_set.keys():
		anim_bones.append(b)
		var r := skeleton.get_bone_rest(b)
		rest_rot.append(r.basis.orthonormalized().get_rotation_quaternion())
		rest_pos.append(r.origin)

func _sample_clip(clip_name: String, time_s: float) -> Dictionary:
	var anim := anim_clips[clip_name]
	var t := clampf(time_s,0.,anim.length)
	var tracks: Dictionary = anim_tracks[clip_name]
	var rots: Dictionary = {}
	var pos := Vector3.ZERO
	for i in anim_bones.size():
		var b := anim_bones[i]
		if not tracks.has(b): continue
		var pair: Array = tracks[b]
		if pair[0]>=0: rots[b]=anim.rotation_track_interpolate(pair[0],t)
		if b==hips_bone and pair[1]>=0: pos=anim.position_track_interpolate(pair[1],t)
	return {"rot":rots,"hips":pos}

func _blend_samples(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	if w<=.0001: return a
	if w>=.9999: return b
	var ra: Dictionary = a["rot"]
	var rb: Dictionary = b["rot"]
	var out: Dictionary = {}
	for i in anim_bones.size():
		var bone := anim_bones[i]
		var qa: Quaternion = ra.get(bone,rest_rot[i])
		var qb: Quaternion = rb.get(bone,rest_rot[i])
		if qa.dot(qb)<0.: qb=-qb
		out[bone]=qa.slerp(qb,w).normalized()
	return {"rot":out,"hips":(a["hips"] as Vector3).lerp(b["hips"],w)}

func _apply_upper_twist(bone: int, pose_rot: Quaternion) -> void:
	if not upper_twist_of.has(bone):
		skeleton.set_bone_pose_rotation(bone,pose_rot)
		return
	var ut := upper_twist_of[bone]
	var axis := upper_local_axis[bone]
	var rest_ua := skeleton.get_bone_rest(bone).basis.orthonormalized().get_rotation_quaternion()
	var delta := rest_ua.inverse()*pose_rot
	if delta.w<0.: delta=-delta
	var proj := Vector3(delta.x,delta.y,delta.z).project(axis)
	var twist := Quaternion(proj.x,proj.y,proj.z,delta.w)
	twist=twist.normalized() if twist.length_squared()>1e-8 else Quaternion.IDENTITY
	if twist.w<0.: twist=-twist
	var swing := delta*twist.inverse()
	var shoulder_twist := Quaternion.IDENTITY.slerp(twist,.18)
	var lower_twist := shoulder_twist.inverse()*twist
	skeleton.set_bone_pose_rotation(bone,rest_ua*swing*shoulder_twist)
	var rest_ut := skeleton.get_bone_rest(ut).basis.orthonormalized().get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(ut,rest_ut*(rest_ut.inverse()*lower_twist*rest_ut))

func play_melee_pose(ms: float, age: float, previous_age: float, overlap: float, recoil: float, air: float, compression: float, impact: Vector3) -> void:
	var idle_t := fposmod(ms*.001,anim_clips["idle"].length)
	var pose := _sample_clip("idle",idle_t)
	var action_name := "melee"
	var action_t := MELEE_CONTACT_S+age*.001*MELEE_SPEED
	var action_len := anim_clips[action_name].length
	var action_w := smoothstep(-.08,.10,action_t)*(1.-smoothstep(action_len-.14,action_len+.06,action_t))
	var act_pose := _sample_clip(action_name,action_t)
	if overlap>.001 and previous_age<INF:
		var prev_t := MELEE_CONTACT_S+previous_age*.001*MELEE_SPEED
		var prev_w := smoothstep(-.08,.10,prev_t)*(1.-smoothstep(action_len-.14,action_len+.06,prev_t))
		var prev_pose := _sample_clip(action_name,prev_t)
		act_pose=_blend_samples(act_pose,prev_pose,overlap)
		action_w=lerpf(action_w,prev_w,overlap)
	pose=_blend_samples(pose,act_pose,action_w)
	if recoil>.001 and anim_clips.has("hit"):
		var hit_t := clampf(recoil*.55,0.,anim_clips["hit"].length)
		pose=_blend_samples(pose,_sample_clip("hit",hit_t),recoil*.85)
	_apply_clip_pose(pose,air,compression,impact,.18,.61)
	_advance_cloth(ms)

func play_throw_pose(ms: float, age: float, previous_age: float, hit_age: float, recoil: float, impact: Vector3) -> void:
	var gap := previous_age-age
	var quick_reload := gap<360.
	# Short volleys reuse the front half of the arm swing after recovery.
	var gather_ms := maxf(-age-172.,0.)
	var windup_s := age*.00064 if quick_reload else age*.00086-gather_ms*.00045*smoothstep(0.,72.,gather_ms)
	var time := THROW_RELEASE_S+windup_s
	if age>0.: time=THROW_RELEASE_S+age*.001*THROW_RECOVERY_SPEED
	var length := anim_clips["throw"].length
	var action := smoothstep(-.03,.12,time)*(1.-smoothstep(length-.14,length+.04,time))
	var idle_t := fposmod(ms*.001,anim_clips["idle"].length)
	var pose := _blend_samples(_sample_clip("idle",idle_t),_sample_clip("throw",time),action)
	if age<0. and is_finite(previous_age):
		var reload := smoothstep(THROW_FOLLOW_MS,minf(330.,gap-26.),previous_age)
		if reload<1.:
			var previous_time := THROW_RELEASE_S+previous_age*.001*THROW_RECOVERY_SPEED
			pose=_blend_samples(_sample_clip("throw",previous_time),pose,reload)
	# Retain the authored palm pose through release when an earlier stone is blocked.
	var reaction := 1.-smoothstep(-90.,-24.,age)*(1.-smoothstep(24.,THROW_FOLLOW_MS,age))
	if recoil>.001 and reaction>.001:
		pose=_blend_samples(pose,_sample_clip("hit",hit_age*.001),.40*recoil*reaction)
	var opening := smoothstep(-16.,24.,age)*(1.-smoothstep(65.,132.,age))
	opening=maxf(opening,1.-smoothstep(65.,132.,previous_age))
	_apply_clip_pose(pose,0.,0.,impact*reaction,.18,1.-.92*opening,true)
	_advance_cloth(ms)
	joints["StoneHeld"].visible=age<0. and previous_age>=132.

func stone_release_position() -> Vector3:
	return root.to_global(stone_release_local)

func _apply_clip_pose(pose: Dictionary, air: float, compression: float, impact: Vector3, left_grip: float, right_grip: float, throwing := false) -> void:
	# Retain the upper-arm twist distribution of the skinned mesh.
	var rots: Dictionary = pose["rot"]
	for i in anim_bones.size():
		var b := anim_bones[i]
		var q: Quaternion = rots.get(b,rest_rot[i])
		skeleton.set_bone_pose_position(b,rest_pos[i])
		_apply_upper_twist(b,q)
	var hips_pos: Vector3 = pose["hips"]
	if hips_pos==Vector3.ZERO: hips_pos=skeleton.get_bone_rest(hips_bone).origin
	hips_pos.y+=.045*air-.13*compression+impact.x
	hips_pos.z+=.25*impact.y
	skeleton.set_bone_pose_position(hips_bone,hips_pos)
	if throwing:
		_plant_throw_feet()
		_limit_throw_arms()
	# Keep soles planted cleanly on ground plane using exact Shoe driver frames.
	_sync_drivers()
	if air<.999:
		var lowest_y := INF
		for sname: String in ["L","R"]:
			var shoe := joints["Shoe"+sname]
			for vertex: Vector3 in boots[sname]:
				lowest_y=minf(lowest_y,shoe.to_global(vertex).y)
		var floor_err := lowest_y-root.global_position.y
		hips_pos.y-=floor_err*(1.-air)
		skeleton.set_bone_pose_position(hips_bone,hips_pos)
	# Secondary elbow fold, forearm twist, fingers and live cloth
	for i in 2:
		var fore := forearms[i]
		var hand := wrists[i]
		var twist := twist_bones[i]
		var fold := elbow_folds[i]
		var elbow_turn := skeleton.get_bone_pose_rotation(fore)*skeleton.get_bone_rest(fore).basis.get_rotation_quaternion().inverse()
		skeleton.set_bone_pose_rotation(fold,Quaternion.IDENTITY.slerp(elbow_turn,.5)*skeleton.get_bone_rest(fold).basis.get_rotation_quaternion())
		var fore_turn := skeleton.get_bone_global_pose(fore).basis*skeleton.get_bone_global_rest(fore).basis.inverse()
		var hand_turn := skeleton.get_bone_global_pose(hand).basis*skeleton.get_bone_global_rest(hand).basis.inverse()
		var axis := (fore_turn*forearm_axes[i]).normalized()
		var wide := palm_frames["L" if i==0 else "R"].y
		var angle := (fore_turn*wide).slide(axis).signed_angle_to((hand_turn*wide).slide(axis),axis)
		var local_axis := skeleton.get_bone_global_rest(twist).basis.inverse()*forearm_axes[i]
		var rest := skeleton.get_bone_rest(twist).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(twist,rest*Quaternion(local_axis.normalized(),angle*.83))
	var closure := Vector2(left_grip,right_grip)
	for i in fingers.size():
		skeleton.set_bone_pose_rotation(fingers[i],finger_rest[i].slerp(finger_turn[i],closure[finger_sides[i]]))
	_sync_drivers()

func _plant_throw_feet() -> void:
	# Keep the clip's knee direction while the shoes stay planted on the bridge.
	var to_skin := skeleton.global_transform.affine_inverse()
	var root_frame := to_skin*root.global_transform
	for i in 2:
		var side := "L" if i==0 else "R"
		var f := foot_bones[i]
		var s := skeleton.get_bone_parent(f)
		var h := skeleton.get_bone_parent(s)
		var thigh := skeleton.get_bone_global_pose(h)
		var shin := skeleton.get_bone_global_pose(s)
		var foot := skeleton.get_bone_global_pose(f)
		var upper := shin.origin-thigh.origin
		var lower := foot.origin-shin.origin
		var foot_frame := Basis(Vector3.UP,.12 if i==0 else -.12)
		var sole_y := INF
		for vertex: Vector3 in boots[side]:
			sole_y=minf(sole_y,(foot_frame*vertex).y)
		var goal: Vector3 = root_frame*(THROW_STANCE[i]-Vector3.UP*sole_y)
		var span := goal-thigh.origin
		var axis := span.normalized()
		var length := clampf(span.length(),absf(upper.length()-lower.length())+.001,upper.length()+lower.length()-.001)
		var along := (upper.length_squared()-lower.length_squared()+length*length)/(2.*length)
		var bend := upper.slide(axis).normalized()
		var knee := axis*along+bend*sqrt(maxf(0.,upper.length_squared()-along*along))
		var thigh_frame := Basis(Quaternion(upper.normalized(),knee.normalized()))*thigh.basis
		var shin_frame := Basis(Quaternion(lower.normalized(),(axis*length-knee).normalized()))*shin.basis
		var shoe := drivers.find(joints["Shoe"+side])
		var foot_basis := root_frame.basis*foot_frame*offsets[shoe]
		var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(h)).basis
		skeleton.set_bone_pose_rotation(h,(parent.inverse()*thigh_frame).get_rotation_quaternion())
		skeleton.set_bone_pose_rotation(s,(thigh_frame.inverse()*shin_frame).get_rotation_quaternion())
		skeleton.set_bone_pose_rotation(f,(shin_frame.inverse()*foot_basis).get_rotation_quaternion())
		var toe := skeleton.find_bone("Toe."+side)
		skeleton.set_bone_pose_rotation(toe,skeleton.get_bone_rest(toe).basis.get_rotation_quaternion())

func _limit_throw_arms() -> void:
	var shoulder := skeleton.find_bone("UpperArm.L")
	var shoulder_pos := skeleton.get_bone_global_pose(shoulder).origin
	var elbow_pos := skeleton.get_bone_global_pose(forearms[0]).origin
	_soft_limit_direction(shoulder,elbow_pos-shoulder_pos,Vector3.DOWN,.68,.22)
	for i in 2:
		var side := "L" if i==0 else "R"
		var hand := skeleton.get_bone_global_pose(wrists[i])
		var fore := skeleton.get_bone_global_pose(forearms[i])
		var marker := drivers.find(joints["Wrist"+side])
		var long_axis := -(hand.basis*offsets[marker].inverse()).y
		_soft_limit_direction(wrists[i],long_axis,hand.origin-fore.origin,.37,.18)

func _soft_limit_direction(bone: int, direction: Vector3, target: Vector3, start: float, softness: float) -> void:
	var excess := direction.angle_to(target)-start
	if excess<=0.: return
	var correction := excess-softness*(1.-exp(-excess/softness))
	var turn := Basis(Quaternion(direction.cross(target).normalized(),correction))
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis
	var pose := skeleton.get_bone_global_pose(bone).basis
	skeleton.set_bone_pose_rotation(bone,(parent.inverse()*turn*pose).get_rotation_quaternion())

func _sync_drivers() -> void:
	for i in drivers.size():
		var g := skeleton.global_transform*skeleton.get_bone_global_pose(bone_ids[i])
		drivers[i].global_transform=Transform3D(g.basis.orthonormalized()*offsets[i].inverse(),g.origin)

func _advance_cloth(ms: float) -> void:
	var dt := (ms-last_ms)*.001
	if dt<0. or dt>.12:
		cloth.reset_motion()
		dt=0.
	last_ms=ms
	skeleton.advance(dt)

func _rest(bone: String) -> Transform3D:
	return skeleton.get_bone_global_rest(skeleton.find_bone(bone))

func _vector(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])

func _pivot(key: String, bone_name: String, parent: Node3D, next := "", previous := "") -> void:
	var marker := Node3D.new()
	marker.name=key
	parent.add_child(marker)
	var bone := skeleton.find_bone(bone_name)
	var rest := skeleton.get_bone_global_rest(bone)
	if previous.is_empty():
		marker.global_position=skeleton.to_global(rest.origin)
	else:
		marker.position=Vector3.DOWN*rest.origin.distance_to(_rest(previous).origin)
	var facing := (skeleton.global_basis*rest.basis).orthonormalized()
	if not next.is_empty():
		var direction := (skeleton.global_basis*(_rest(next).origin-rest.origin)).normalized()
		facing=Basis(Quaternion(direction,-root.global_basis.y.normalized()))*facing
	joints[key]=marker
	drivers.append(marker)
	bone_ids.append(bone)
	parents.append(skeleton.get_bone_parent(bone))
	offsets.append(marker.global_basis.orthonormalized().inverse()*facing)

func _outsole(shoe: MeshInstance3D, ankle: Vector3) -> PackedVector3Array:
	var vertices: PackedVector3Array=shoe.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var support := PackedVector3Array()
	for pitch: float in [-.72,-.37,0.,.22,.55]:
		for roll: float in [-.4,0.,.4]:
			var up := (Basis(Vector3.BACK,roll)*Basis(Vector3.RIGHT,pitch)).y
			var low := vertices[0]
			for vertex in vertices:
				if up.dot(vertex)<up.dot(low): low=vertex
			var point := low-ankle
			if not support.has(point): support.append(point)
	return support

func follow_pose(ms: float, left_grip: float, right_grip: float) -> void:
	var to_skin := skeleton.global_transform.affine_inverse()
	for i in drivers.size():
		var driver := drivers[i]
		var bone := bone_ids[i]
		var parent := skeleton.get_bone_global_pose(parents[i])
		var basis := to_skin.basis.orthonormalized()*driver.global_basis.orthonormalized()*offsets[i]
		var local := parent.affine_inverse()*Transform3D(basis,to_skin*driver.global_position)
		if upper_twist_of.has(bone):
			var ut := upper_twist_of[bone]
			var axis := upper_local_axis[bone]
			var rest_ua := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
			var pose_ua := local.basis.orthonormalized().get_rotation_quaternion()
			var delta := rest_ua.inverse()*pose_ua
			if delta.w<0.: delta=-delta
			var proj := Vector3(delta.x,delta.y,delta.z).project(axis)
			var twist := Quaternion(proj.x,proj.y,proj.z,delta.w)
			twist=twist.normalized() if twist.length_squared()>1e-8 else Quaternion.IDENTITY
			if twist.w<0.: twist=-twist
			var swing := delta*twist.inverse()
			var shoulder_twist := Quaternion.IDENTITY.slerp(twist,.18)
			var lower_twist := shoulder_twist.inverse()*twist
			skeleton.set_bone_pose(bone,Transform3D(Basis(rest_ua*swing*shoulder_twist),local.origin))
			var rest_ut := skeleton.get_bone_rest(ut).basis.get_rotation_quaternion()
			skeleton.set_bone_pose_rotation(ut,rest_ut*(rest_ut.inverse()*lower_twist*rest_ut))
		else:
			skeleton.set_bone_pose(bone,local)
	for i in 2:
		var fore := forearms[i]
		var hand := wrists[i]
		var twist := twist_bones[i]
		var fold := elbow_folds[i]
		var elbow_turn := skeleton.get_bone_pose_rotation(fore)*skeleton.get_bone_rest(fore).basis.get_rotation_quaternion().inverse()
		skeleton.set_bone_pose_rotation(fold,Quaternion.IDENTITY.slerp(elbow_turn,.5)*skeleton.get_bone_rest(fold).basis.get_rotation_quaternion())
		var fore_turn := skeleton.get_bone_global_pose(fore).basis*skeleton.get_bone_global_rest(fore).basis.inverse()
		var hand_turn := skeleton.get_bone_global_pose(hand).basis*skeleton.get_bone_global_rest(hand).basis.inverse()
		var axis := (fore_turn*forearm_axes[i]).normalized()
		var wide := palm_frames["L" if i==0 else "R"].y
		var angle := (fore_turn*wide).slide(axis).signed_angle_to((hand_turn*wide).slide(axis),axis)
		var local_axis := skeleton.get_bone_global_rest(twist).basis.inverse()*forearm_axes[i]
		var rest := skeleton.get_bone_rest(twist).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(twist,rest*Quaternion(local_axis.normalized(),angle*.83))
	var closure := Vector2(left_grip,right_grip)
	for i in fingers.size():
		skeleton.set_bone_pose_rotation(fingers[i],finger_rest[i].slerp(finger_turn[i],closure[finger_sides[i]]))
	var dt := (ms-last_ms)*.001
	if dt<0. or dt>.12:
		cloth.reset_motion()
		dt=0.
	last_ms=ms
	skeleton.advance(dt)

