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

## Wrist target and elbow hint are in the character's unscaled local space.
static func place_hand(body: Node3D,rig: Dictionary[String,Node3D],side: String,target: Vector3,bend_hint: Vector3) -> void:
	var upper := rig["Shoulder"+side]
	var fore := rig["Elbow"+side]
	var wrist := rig["Wrist"+side]
	var shoulder := body.to_local(upper.global_position)
	var delta := target-shoulder
	var a := fore.position.length()
	var b := wrist.position.length()
	var reach := clampf(delta.length(),absf(a-b)+.001,a+b-.001)
	var axis := delta.normalized()
	var along := (a*a+reach*reach-b*b)/(2.*reach)
	var bend := bend_hint.slide(axis).normalized()
	var elbow := axis*along+bend*sqrt(maxf(0.,a*a-along*along))
	upper.global_basis=body.global_basis*Basis(Quaternion(fore.position.normalized(),elbow.normalized()))
	fore.global_basis=body.global_basis*Basis(Quaternion(wrist.position.normalized(),(axis*reach-elbow).normalized()))
	wrist.global_basis=body.global_basis

## Aim a held prop using shoulder and elbow. Its grip and wrist bend stay intact.
static func meet_contact(shoulder: Node3D,elbow: Node3D,edge: Vector3,target: Vector3,bend_hint: Vector3,weight: float) -> void:
	var upper := elbow.global_position-shoulder.global_position
	var lower := edge-elbow.global_position
	var toward := target-shoulder.global_position
	var axis := toward.normalized()
	var reach := clampf(toward.length(),absf(upper.length()-lower.length())+.001,upper.length()+lower.length()-.001)
	var along := (reach*reach+upper.length_squared()-lower.length_squared())/(2.*reach)
	var pole := bend_hint.slide(axis).normalized()
	var bend := axis*along+pole*sqrt(maxf(0.,upper.length_squared()-along*along))
	var lift := Basis(Quaternion(upper.normalized(),bend.normalized()))
	var swing := Basis(Quaternion((lift*lower).normalized(),(axis*reach-bend).normalized()))
	var shoulder_end := lift*shoulder.global_basis
	var elbow_end := shoulder_end.inverse()*swing*lift*elbow.global_basis
	shoulder.global_basis=shoulder.global_basis.slerp(shoulder_end,weight)
	elbow.quaternion=elbow.quaternion.slerp(elbow_end.orthonormalized().get_rotation_quaternion(),weight)
