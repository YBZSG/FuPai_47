extends SceneTree

# Quaternius Universal Animation Library 1 v3, CC0 1.0.
# https://quaternius.itch.io/universal-animation-library
# Sample UAL1_Standard.glb with Godot --headless --script sample_child_jog.gd -- <GLB> <output.tres>.
const CONTACT := .043
const STANCE := .145
const ROOT_STRIDE := 5. # Measured from the matching Jog_Fwd_Loop in UAL1_Standard_RM.glb.
const SAMPLES := 60
const CLIP := "Jog_Fwd_Loop"

var skeleton: Skeleton3D
var player: AnimationPlayer
var clip_time: float
var frame: Basis

func _initialize() -> void:
	sample.call_deferred()

func sample() -> void:
	var args := OS.get_cmdline_user_args()
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var result := document.append_from_file(args[0],state)
	if result!=OK:
		push_error("Cannot load Quaternius GLB: "+error_string(result))
		quit(1)
		return
	var model := document.generate_scene(state)
	root.add_child(model)
	skeleton=model.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	player=model.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
	if not player.has_animation(CLIP):
		push_error("Missing "+CLIP+" in "+str(player.get_animation_list()))
		quit(1)
		return
	player.play(CLIP)
	clip_time=player.get_animation(CLIP).length
	var right := skeleton.get_bone_global_rest(skeleton.find_bone("upperarm_r")).origin-skeleton.get_bone_global_rest(skeleton.find_bone("upperarm_l")).origin
	right=right.slide(Vector3.UP).normalized()
	frame=Basis(right,Vector3.UP,right.cross(Vector3.UP)).transposed()
	var motion := Animation.new()
	motion.length=1.
	motion.loop_mode=Animation.LOOP_LINEAR
	motion.resource_name="Quaternius UAL1 Jog_Fwd_Loop (child)"
	motion.set_meta("source","https://quaternius.itch.io/universal-animation-library")
	motion.set_meta("license","CC0-1.0")
	motion.set_meta("source_stance",STANCE)
	add_track(motion,Animation.TYPE_POSITION_3D,"Pelvis")
	for body: String in ["Pelvis","Torso","Head"]:
		add_track(motion,Animation.TYPE_ROTATION_3D,body)
	for side: String in ["L","R"]:
		for part: String in ["Shoulder","Elbow","Wrist","Shoe"]:
			add_track(motion,Animation.TYPE_POSITION_3D,part+side)
	var hip := skeleton.find_bone("pelvis")
	var spine := skeleton.find_bone("spine_03")
	var head := skeleton.find_bone("Head")
	var start: Array[Vector3] = []
	var lift: Array[Vector3] = []
	for side: int in 2:
		seek(CONTACT+side*.5)
		start.append(foot_point("l" if side==0 else "r"))
		seek(CONTACT+side*.5+STANCE)
		lift.append(foot_point("l" if side==0 else "r"))
	for tick: int in SAMPLES+1:
		var t := float(tick)/SAMPLES
		seek(CONTACT+t)
		motion.position_track_insert_key(0,t,frame*(skeleton.get_bone_global_pose(hip).origin-skeleton.get_bone_global_rest(hip).origin))
		for pair: Vector2i in [Vector2i(1,hip),Vector2i(2,spine),Vector2i(3,head)]:
			var delta := skeleton.get_bone_global_pose(pair.y).basis*skeleton.get_bone_global_rest(pair.y).basis.inverse()
			motion.rotation_track_insert_key(pair.x,t,(frame*delta*frame.transposed()).orthonormalized().get_rotation_quaternion())
		# Keep the rear arm sweep as the broad source chest turn is reduced for the child's torso.
		var chest := Quaternion.IDENTITY.slerp(motion.rotation_track_interpolate(2,t),.58)
		var chest_space := Basis(chest).transposed()
		for side: int in 2:
			var suffix := "_l" if side==0 else "_r"
			var shoulder := joint("upperarm"+suffix)
			var elbow := joint("lowerarm"+suffix)
			var wrist := joint("hand"+suffix)
			var knuckle := joint("middle_01"+suffix)
			var track := 4+side*4
			motion.position_track_insert_key(track,t,chest_space*shoulder.direction_to(elbow))
			motion.position_track_insert_key(track+1,t,chest_space*elbow.direction_to(wrist))
			motion.position_track_insert_key(track+2,t,chest_space*wrist.direction_to(knuckle))
		for side: int in 2:
			# Store the source swing in world space before normalizing it to the game's foot marks.
			seek(CONTACT+side*.5+t)
			var foot := foot_point("l" if side==0 else "r")
			var u := smoothstep(STANCE,1.,t)
			var span := start[side].x+ROOT_STRIDE-lift[side].x-ROOT_STRIDE*STANCE
			var advance := clampf((foot.x+ROOT_STRIDE*t-lift[side].x-ROOT_STRIDE*STANCE)/span,0.,1.) if t>STANCE else 0.
			var rise := maxf(0.,foot.y-lerpf(lift[side].y,start[side].y,u)) if t>STANCE else 0.
			motion.position_track_insert_key(7+side*4,t,Vector3(advance,rise,foot.z))
	result=ResourceSaver.save(motion,args[1])
	print("Jog_Fwd_Loop duration ",clip_time,"s, ",motion.get_track_count()," tracks, ",SAMPLES+1," samples per track: ",error_string(result))
	model.free()
	quit(0 if result==OK else 1)

func add_track(motion: Animation,type: Animation.TrackType,path: String) -> void:
	var track := motion.add_track(type)
	motion.track_set_path(track,NodePath(path))

func seek(t: float) -> void:
	player.seek(fposmod(t,1.)*clip_time,true)
	skeleton.force_update_all_bone_transforms()

func joint(name: String) -> Vector3:
	return frame*skeleton.get_bone_global_pose(skeleton.find_bone(name)).origin

func foot_point(side: String) -> Vector3:
	var ankle := joint("foot_"+side)
	var toe := joint("ball_"+side)
	var tip := joint("ball_leaf_"+side)
	var rest_ankle := frame*skeleton.get_bone_global_rest(skeleton.find_bone("foot_"+side)).origin
	var rest_toe := frame*skeleton.get_bone_global_rest(skeleton.find_bone("ball_"+side)).origin
	var bend := toe-ankle
	var neutral := rest_toe-rest_ankle
	var pitch := atan2(bend.y,-bend.z)-atan2(neutral.y,-neutral.z)
	return Vector3(-ankle.z,minf(ankle.y-.089,minf(toe.y,tip.y)),pitch)
