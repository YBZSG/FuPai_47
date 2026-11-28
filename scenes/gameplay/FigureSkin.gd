class_name FigureSkin
extends RefCounted

# The game animates joint markers. Transfer their final (including IK) poses to the
# weighted trouser mesh, retaining the Blender bone roll at bind.
var skeleton: Skeleton3D
var markers: Array[Node3D] = []
var binds: Array[Transform3D] = []

func _init(rig: Dictionary[String,Node3D]) -> void:
	skeleton=rig["TrouserRig"].get_node("Skeleton3D")
	for i in skeleton.get_bone_count():
		var marker := rig[String(skeleton.get_bone_name(i)).trim_suffix("_2").trim_prefix("Cloth")]
		markers.append(marker)
		binds.append(marker.global_transform.affine_inverse()*skeleton.global_transform*skeleton.get_bone_global_rest(i))

func follow_pose() -> void:
	var poses: Array[Transform3D] = []
	var to_skeleton := skeleton.global_transform.affine_inverse()
	for i in markers.size():
		var pose := to_skeleton*markers[i].global_transform*binds[i]
		var parent := skeleton.get_bone_parent(i)
		skeleton.set_bone_pose(i,pose if parent<0 else poses[parent].affine_inverse()*pose)
		poses.append(pose)
