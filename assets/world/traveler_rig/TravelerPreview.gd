extends Node3D

const GarmentSolver = preload("TravelerCloth.gd")
const STUDY := &"MovementStudy"

@onready var skeleton: Skeleton3D = $Actor/Traveler/Skeleton3D
@onready var cloth: GarmentSolver = $Actor/Traveler/Skeleton3D/GarmentMotion
@onready var player: AnimationPlayer = $Actor/AnimationPlayer
@onready var camera: Camera3D = $Camera
var elapsed := 0.0
var root_bone: int

func _ready() -> void:
	$Key.position = Vector3(-2.4, 3.8, 2.2)
	$Key.look_at(Vector3.ZERO)
	$Fill.position = Vector3(1.8, 1.6, -1.8)
	$Fill.look_at(Vector3.ZERO)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	root_bone = skeleton.find_bone("Root")
	player.play(STUDY)
	advance_study(0.0)

func _process(delta: float) -> void:
	advance_study(delta)

func advance_study(delta: float) -> void:
	elapsed += delta
	var duration := player.get_animation(STUDY).length
	if elapsed >= duration:
		elapsed = fmod(elapsed, duration)
		player.play(STUDY)
		player.seek(elapsed, true)
		cloth.reset_motion()
	else:
		player.advance(delta)
	skeleton.advance(delta)
	var follow := skeleton.global_transform * skeleton.get_bone_global_pose(root_bone).origin
	var approach := smoothstep(.18, 1.18, elapsed) * (1.0 - smoothstep(5.22, 5.99, elapsed))
	var guard_view := smoothstep(3.99, 4.93, elapsed) * (1.0 - smoothstep(5.14, 5.93, elapsed))
	var yaw := lerpf(-1.92, -1.34, approach) + .39 * guard_view
	var flight := smoothstep(3.48, 3.70, elapsed) * (1.0 - smoothstep(3.88, 4.16, elapsed))
	var target := follow + Vector3(-.012, .570 + .10 * flight, .028)
	camera.position = target + Vector3(sin(yaw) * 3.15, .235, cos(yaw) * 3.15)
	camera.look_at(target, Vector3.UP)
