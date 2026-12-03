class_name FigureSkin
extends RefCounted

const MAX_ELBOW_FLEX := deg_to_rad(148.)
const CLOTH_FOLDS := {
	"stockade_guard": preload("res://assets/world/cloth_ink/stockade_guard.png"),
	"captain": preload("res://assets/world/cloth_ink/captain.png"),
	"knife": preload("res://assets/world/cloth_ink/knife.png"),
	"pole": preload("res://assets/world/cloth_ink/pole.png"),
	"porter": preload("res://assets/world/cloth_ink/porter.png"),
	"child": preload("res://assets/world/cloth_ink/child.png"),
	"general": preload("res://assets/world/cloth_ink/rider.png"),
	"thrower": preload("res://assets/world/cloth_ink/thrower.png"),
	"carrier": preload("res://assets/world/cloth_ink/carrier.png"),
}

# The game animates joint markers. Transfer their final (including IK) poses to the
# weighted trouser mesh, retaining the Blender bone roll at bind.
var skeleton: Skeleton3D
var markers: Array[Node3D] = []
var binds: Array[Transform3D] = []
var knee_folds: Array[Node3D] = []
var shins: Array[Node3D] = []

static func use_cast_atlas(pigment: ShaderMaterial, body: MeshInstance3D) -> void:
	var cloth := body.mesh.surface_get_material(0) as BaseMaterial3D
	pigment.set_shader_parameter("figure_colors",cloth.albedo_texture)
	pigment.set_shader_parameter("cast_normals",cloth.normal_texture)
	pigment.set_shader_parameter("cast_relief",.72)

static func bind_ink_skin(body: MeshInstance3D, bare_forearms := false) -> void:
	# Welded hands share the clothing atlas. Their skin weights identify the wrists.
	var binds := Vector4i(-1,-1,-1,-1)
	for i in body.skin.get_bind_count():
		match String(body.skin.get_bind_name(i)).trim_suffix("_2"):
			"ClothWristL": binds.x=i
			"ClothWristR": binds.y=i
			"ClothElbowL": binds.z=i if bare_forearms else -1
			"ClothElbowR": binds.w=i if bare_forearms else -1
	assert(binds.x>=0 and binds.y>=0, "%s needs both wrist binds for ink shading" % body.name)
	body.set_instance_shader_parameter(&"ink_arm_binds",binds)
	# The boatman's and child's sewn hand surfaces have no dye-atlas UVs.
	body.set_instance_shader_parameter(&"ink_sewn_hands",bare_forearms)

func _init(rig: Dictionary[String,Node3D]) -> void:
	skeleton=rig["TrouserRig"].get_node("Skeleton3D")
	for side: String in ["L","R"]:
		if rig.has("KneeFold"+side):
			knee_folds.append(rig["KneeFold"+side])
			shins.append(rig["Shin"+side])
	for i in skeleton.get_bone_count():
		var marker := rig[String(skeleton.get_bone_name(i)).trim_suffix("_2").trim_prefix("Cloth")]
		markers.append(marker)
		binds.append(marker.global_transform.affine_inverse()*skeleton.global_transform*skeleton.get_bone_global_rest(i))

func follow_pose() -> void:
	for i in knee_folds.size():
		knee_folds[i].quaternion=Quaternion.IDENTITY.slerp(shins[i].quaternion,.5)
	var poses: Array[Transform3D] = []
	var to_skeleton := skeleton.global_transform.affine_inverse()
	for i in markers.size():
		var pose := to_skeleton*markers[i].global_transform*binds[i]
		var parent := skeleton.get_bone_parent(i)
		skeleton.set_bone_pose(i,pose if parent<0 else poses[parent].affine_inverse()*pose)
		poses.append(pose)

## Wrist target and elbow hint are in the character's unscaled local space.
static func place_hand(body: Node3D,rig: Dictionary[String,Node3D],side: String,target: Vector3,bend_hint: Vector3,max_flex := MAX_ELBOW_FLEX) -> void:
	var upper := rig["Shoulder"+side]
	var fore := rig["Elbow"+side]
	var wrist := rig["Wrist"+side]
	var shoulder := body.to_local(upper.global_position)
	var delta := target-shoulder
	var a := fore.position.length()
	var b := wrist.position.length()
	var folded_reach := sqrt(a*a+b*b+2.*a*b*cos(max_flex))
	var reach := clampf(delta.length(),folded_reach,a+b-.001)
	var axis := delta.normalized()
	var along := (a*a+reach*reach-b*b)/(2.*reach)
	var bend := bend_hint.slide(axis).normalized()
	var elbow := axis*along+bend*sqrt(maxf(0.,a*a-along*along))
	var fore_dir := (axis*reach-elbow).normalized()
	var frame := upper_arm_frame(fore.position,elbow,fore_dir)
	upper.global_basis=body.global_basis*frame
	fore.basis=Basis(Quaternion(wrist.position.normalized(),frame.inverse()*fore_dir))
	wrist.global_basis=body.global_basis

## Turn the upper arm about its length so the elbow creases toward the palm.
static func upper_arm_frame(rest: Vector3,upper: Vector3,lower: Vector3) -> Basis:
	var axis := upper.normalized()
	var swing := Basis(Quaternion(rest.normalized(),axis))
	var crease := swing*(Vector3.RIGHT.cross(rest).normalized())
	var bend := lower.normalized().slide(axis)
	var roll := crease.signed_angle_to(bend,axis)*smoothstep(.025,.16,bend.length())
	return Basis(axis,roll)*swing

## Rotate the forearm about its long axis when turning the palm around a handle.
static func turn_palm(elbow: Node3D,wrist: Node3D,palm: Basis,max_bend := PI) -> void:
	var fore := elbow.global_position.direction_to(wrist.global_position)
	var hand_axis := (palm*wrist.position).normalized()
	var angle := fore.angle_to(hand_axis)
	if angle>max_bend:
		var aligned := fore.slerp(hand_axis,max_bend/angle)
		palm=Basis(Quaternion(hand_axis,aligned))*palm
		hand_axis=aligned
	var twist := Basis(Quaternion(hand_axis,fore))
	elbow.global_basis=twist*palm
	wrist.global_basis=palm

## The second link includes the grip and the point of contact on the prop.
static func meet_contact(shoulder: Node3D,elbow: Node3D,edge: Vector3,target: Vector3,bend_hint: Vector3,weight: float) -> void:
	var torso := shoulder.get_parent_node_3d()
	var toward := torso.to_local(target)-shoulder.position
	var pole := torso.global_basis.inverse()*bend_hint
	hinge_contact(shoulder,elbow,elbow.to_local(edge),toward,pole.cross(toward).normalized(),weight)

static func hinge_contact(shoulder: Node3D,elbow: Node3D,lower: Vector3,toward: Vector3,plane_normal: Vector3,weight: float) -> void:
	var upper := elbow.position
	var upper_yz := Vector2(upper.y,upper.z)
	var lower_yz := Vector2(lower.y,lower.z)
	var span_sq := toward.length_squared()-pow(upper.x+lower.x,2)
	var cosine := (span_sq-upper_yz.length_squared()-lower_yz.length_squared())/(2.*upper_yz.length()*lower_yz.length())
	var flex := clampf(acos(clampf(cosine,-1.,1.))-upper_yz.angle_to(lower_yz),.21,2.35)
	var hinge := Quaternion(Vector3.RIGHT,flex)
	var blade_direction := upper+hinge*lower
	var aim := Basis.looking_at(toward,plane_normal)*Basis.looking_at(blade_direction,Vector3.RIGHT).transposed()
	shoulder.quaternion=shoulder.quaternion.slerp(aim.get_rotation_quaternion(),weight)
	elbow.quaternion=elbow.quaternion.slerp(hinge,weight)
