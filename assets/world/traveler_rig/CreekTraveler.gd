extends Node3D

const GarmentSolver := preload("res://assets/world/traveler_rig/TravelerCloth.gd")
const SUPPORT_GRIP := Vector3(0.,0.,.105)
@onready var skeleton: Skeleton3D = $Body/Traveler/Skeleton3D
@onready var garments: GarmentSolver = skeleton.get_node("GarmentMotion")
var joints: Dictionary[String,Node3D] = {}
var markers: Array[Node3D] = []
var bones := PackedInt32Array()
var parents := PackedInt32Array()
var bind: Array[Basis] = []
var fingers := PackedInt32Array()
var loose: Array[Quaternion] = []
var grasp: Array[Quaternion] = []
var closure := 0.
var support_grip := Vector2.ZERO
var last_ms := -INF
var ankle_height := 0.0
var palm_offsets: Dictionary[String,Vector3] = {}
var cutting_edge := PackedVector3Array()

func _ready() -> void:
	for part: Node3D in $Equipment.find_children("*","Node3D",true,false):
		joints[part.name] = part
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	# Sample the artist's two hand shapes once. The level controls when the sword is drawn.
	var clips: AnimationPlayer = $Body/AnimationPlayer
	clips.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for side in [".L",".R"]:
		for digit in ["Thumb","Index","Middle","Ring","Little"]:
			for joint in range(1,4):
				fingers.append(skeleton.find_bone("%s%d%s"%[digit,joint,side]))
	clips.play(&"Ready")
	clips.seek(0.,true)
	for index in fingers: loose.append(skeleton.get_bone_pose_rotation(index))
	clips.play(&"GuardGrip")
	clips.seek(.52,true)
	for index in fingers: grasp.append(skeleton.get_bone_pose_rotation(index))
	clips.stop(true)
	skeleton.reset_bone_poses()
	_bind_joint("Pelvis","Hips")
	_bind_joint("Torso","Spine")
	_bind_joint("Head","Neck")
	for side: String in ["L","R"]:
		_bind_joint("Shoulder"+side,"UpperArm."+side,"Elbow"+side,"Forearm."+side)
		_bind_joint("Elbow"+side,"Forearm."+side,"Wrist"+side,"Hand."+side)
		_bind_joint("Wrist"+side,"Hand."+side)
		var palm := skeleton.get_bone_global_rest(skeleton.find_bone("Grip."+side)).origin
		var hand := skeleton.get_bone_global_rest(skeleton.find_bone("Hand."+side)).origin
		palm_offsets[side] = joints["Wrist"+side].global_basis.inverse()*skeleton.global_basis*(palm-hand)
		_bind_joint("Thigh"+side,"Thigh."+side,"Shin"+side,"Shin."+side)
		_bind_joint("Shin"+side,"Shin."+side,"Ankle"+side,"Foot."+side)
		_bind_joint("Ankle"+side,"Foot."+side)
		var ankle := joints["Ankle"+side]
		var foot_rest := skeleton.get_bone_global_rest(skeleton.find_bone("Foot."+side))
		var toe_rest := skeleton.get_bone_global_rest(skeleton.find_bone("Toe."+side))
		var toe := Node3D.new()
		toe.name = "Toe"+side
		ankle.add_child(toe)
		toe.position = ankle.global_basis.inverse()*skeleton.global_basis*(toe_rest.origin-foot_rest.origin)
		joints["Toe"+side] = toe
		_bind_joint("Toe"+side,"Toe."+side)
	var foot := skeleton.get_bone_global_rest(skeleton.find_bone("Foot.R")).origin
	ankle_height = to_local(skeleton.to_global(foot)).y
	_prepare_blade()

func _prepare_blade() -> void:
	var sword := joints["Dao"] as MeshInstance3D
	var arrays := sword.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var sections: Dictionary[float,Vector3] = {}
	for vertex in vertices:
		var depth := snappedf(-vertex.z,.001)
		if not sections.has(depth) or vertex.y < sections[depth].y:
			sections[depth] = vertex
	var depths := sections.keys()
	depths.sort()
	for depth: float in depths: cutting_edge.append(sections[depth])
	# Distance to the cutting edge drives the narrow steel highlight.
	var uv := PackedVector2Array()
	for vertex in vertices:
		uv.append(Vector2(vertex.y-sections[snappedf(-vertex.z,.001)].y,-vertex.z))
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var edged := ArrayMesh.new()
	edged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	sword.mesh = edged
	sword.set_instance_shader_parameter(&"steel_blade",true)

func edge_at(depth: float) -> Vector3:
	for i in range(1,cutting_edge.size()):
		var a := cutting_edge[i-1]
		var b := cutting_edge[i]
		if depth<=-b.z: return a.lerp(b,clampf(inverse_lerp(-a.z,-b.z,depth),0.,1.))
	return cutting_edge[-1]

func pose_guard(weight: float, flash: float, cycle: float) -> void:
	if weight<=.002: return
	var age := 1.-flash
	var load := smoothstep(0.,.18,age)*(1.-smoothstep(.24,.88,age))
	var breath := sin(TAU*cycle)
	var chest := to_local((joints["ShoulderL"].global_position+joints["ShoulderR"].global_position)*.5)
	var lead := chest+Vector3(.075-.018*load,.028+.012*breath-.052*load,-.392+.076*load)
	var axis := Vector3(.85-.11*load,.44+.21*load,-.24+.033*breath).normalized()
	var hilt := joints["SwordGrip"]
	_guard_hand("R",lead,axis,hilt.position,weight)
	var shaft := global_basis.inverse()*-hilt.global_basis.z
	var join := smoothstep(.09,.96,weight)
	_guard_hand("L",to_local(hilt.to_global(SUPPORT_GRIP)),shaft,palm_offsets["L"],join)

func _guard_hand(side: String, centre: Vector3, shaft: Vector3, offset: Vector3, weight: float) -> void:
	var wrist := joints["Wrist"+side]
	var elbow := joints["Elbow"+side]
	var shoulder := to_local(joints["Shoulder"+side].global_position)
	# Rotating the forearm and palm around the handle gives two elbow solutions.
	# Use the lower one to keep a small wrist bend as the two hands take the load.
	var lever := Basis(Vector3.RIGHT,-.20)*wrist.position+offset
	var span := centre-shoulder-shaft*lever.dot(Vector3.FORWARD)
	var radial := span.slide(shaft)
	var along := lever.slide(Vector3.FORWARD)
	var radius := along.length()
	var cosine := clampf((span.length_squared()+radius*radius-elbow.position.length_squared())/(2.*radius*radial.length()),-1.,1.)
	var tangent := radial.normalized()
	var down := tangent*cosine+shaft.cross(tangent)*sqrt(1.-cosine*cosine)
	var rest := Basis(along.normalized(),Vector3.FORWARD.cross(along.normalized()),Vector3.FORWARD)
	var palm := Basis(down,shaft.cross(down),shaft)*rest.transposed()
	var elbow_goal := centre-palm*lever-shoulder
	var current := global_basis.inverse()*wrist.global_basis
	var grip := Basis(current.get_rotation_quaternion().slerp(palm.get_rotation_quaternion(),weight))
	var point := to_local(wrist.to_global(offset)).lerp(centre,weight)
	var elbow_hint := (to_local(elbow.global_position)-shoulder).lerp(elbow_goal,weight)
	FigureSkin.place_hand(self,joints,side,point-grip*offset,elbow_hint,deg_to_rad(135.))
	FigureSkin.turn_palm(elbow,wrist,global_basis*grip)

## Samples of the actual outsole in ankle space. W is the toe bone's skin weight.
func sole_samples(side: String) -> PackedVector4Array:
	var shoe: MeshInstance3D = skeleton.get_node("part_15" if side=="L" else "part_3")
	var arrays := shoe.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := indices.size()/vertices.size()
	var toe := StringName("Toe."+side)
	var ankle := skeleton.get_bone_global_rest(skeleton.find_bone("Foot."+side)).origin
	var to_ankle := joints["Ankle"+side].global_basis.inverse()*skeleton.global_basis
	var unique: Dictionary[Vector3,float] = {}
	for i in vertices.size():
		var point := to_ankle*(vertices[i]-ankle)
		if point.y > .032-ankle_height or unique.has(point): continue
		var flex := 0.
		for j in stride:
			if shoe.skin.get_bind_name(indices[i*stride+j])==toe: flex+=weights[i*stride+j]
		unique[point]=flex
	var samples := PackedVector4Array()
	for point: Vector3 in unique: samples.append(Vector4(point.x,point.y,point.z,unique[point]))
	return samples

func _bind_joint(marker_name: String, bone_name: String, next_marker := "", next_bone := "") -> void:
	var marker := joints[marker_name]
	var bone := skeleton.find_bone(bone_name)
	var rest := skeleton.get_bone_global_rest(bone)
	var rest_basis := (skeleton.global_basis*rest.basis).orthonormalized()
	if not next_bone.is_empty():
		# The game solves a straight two-link limb. Keep the artist's A-pose bone roll.
		var end := skeleton.get_bone_global_rest(skeleton.find_bone(next_bone)).origin
		var from := (skeleton.global_basis*(end-rest.origin)).normalized()
		var to := marker.global_position.direction_to(joints[next_marker].global_position)
		rest_basis = Basis(Quaternion(from,to))*rest_basis
	markers.append(marker)
	bones.append(bone)
	parents.append(skeleton.get_bone_parent(bone))
	bind.append(marker.global_basis.orthonormalized().inverse()*rest_basis)

func dress(equipment_ink: ShaderMaterial) -> ShaderMaterial:
	FigureOutline.attach(equipment_ink)
	for mesh: MeshInstance3D in $Equipment.find_children("*","MeshInstance3D",true,false):
		mesh.material_override = equipment_ink
	var pieces := skeleton.find_children("*","MeshInstance3D",true,false)
	var colors := ((pieces[0] as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture
	var fabric := equipment_ink.duplicate() as ShaderMaterial
	FigureOutline.attach(fabric)
	fabric.set_shader_parameter("traveler_atlas",true)
	fabric.set_shader_parameter("figure_colors",colors)
	fabric.set_shader_parameter("traveler_ink_guide",preload("res://assets/world/traveler_rig/ink-shading.png"))
	for mesh: MeshInstance3D in pieces:
		mesh.material_override = fabric
		if mesh.name == &"part_14": # Woven hat in the traveler atlas.
			mesh.set_instance_shader_parameter(&"traveler_hat",true)
		elif mesh.name == &"part_16": # Trousers share the atlas with the coat.
			mesh.set_instance_shader_parameter(&"traveler_trousers",true)
		elif mesh.name in [&"part_0", &"part_1", &"part_2", &"part_9"]: # Hair, face and hands.
			mesh.set_instance_shader_parameter(&"traveler_silhouette",true)
	return fabric

func follow_pose(ms: float) -> void:
	var elapsed := (ms-last_ms)*.001
	var seek := elapsed < 0. or elapsed > .12
	if seek: garments.reset_motion()
	last_ms = ms
	var delta := 0. if seek else elapsed
	var to_skin := skeleton.global_basis.orthonormalized().inverse()
	var hip := skeleton.to_local(markers[0].global_position)
	skeleton.set_bone_pose_position(bones[0],skeleton.get_bone_global_pose(parents[0]).affine_inverse()*hip)
	for i in bones.size():
		var orientation := to_skin*markers[i].global_basis.orthonormalized()*bind[i]
		var parent := skeleton.get_bone_global_pose(parents[i]).basis.orthonormalized()
		skeleton.set_bone_pose_rotation(bones[i],(parent.inverse()*orientation).get_rotation_quaternion())
	var held := float(joints["Dao"].visible)
	closure = held if seek else move_toward(closure,held,delta*16.)
	for i in fingers.size():
		var curl := maxf(closure,support_grip.x if i<15 else support_grip.y)
		skeleton.set_bone_pose_rotation(fingers[i],loose[i].slerp(grasp[i],curl))
	skeleton.advance(delta)
