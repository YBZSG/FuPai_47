extends Node2D

const CONTACT_TIME := Player.FREE_SWING_CONTACT / Player.SLASH_FADE_SPEED
const STRAW := Color("#ad7d43")
const DUST := [Vector2(56, -91), Vector2(109, -58), Vector2(84, -13),
	Vector2(27, -102), Vector2(123, -32), Vector2(35, 6)]

@onready var _player: Player = $Player
@onready var _dummy: Sprite2D = $Dummy
@onready var _hint: Label = $Hint
@onready var _hit_sound: AudioStreamPlayer = $HitSound

var _clock := 0.0
var _contact_left := 0.0
var _hit_age := 1.0


func _ready() -> void:
	_hit_sound.stream = BeatGenerator.create_sfx_hit(false)
	_hint.text = "轻点挥斩" if GameManager.uses_touch_ui() else "点击或按空格挥斩"
	visibility_changed.connect(_reset)
	_reset()


func _reset() -> void:
	set_process(is_visible_in_tree())
	set_process_input(is_visible_in_tree())
	_player.reset()
	_player.set_bamboo_stance(0.0, false)
	_dummy.rotation = 0.0
	_hit_sound.stop()
	_contact_left = 0.0
	_hit_age = 1.0
	_clock = 0.0
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_slash()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"ui_right"):
		_slash()
		get_viewport().set_input_as_handled()


func _slash() -> void:
	_player.play_slash("right", true)
	if _contact_left <= 0.0:
		_contact_left = CONTACT_TIME


func _process(delta: float) -> void:
	# A shader warm-up can take a long frame. Keep the cut legible on the following frames.
	var step := minf(delta, 1.0 / 30.0)
	_clock += step
	_player.set_bamboo_stance(_clock * 1000.0, false)
	_player.advance_motion(step)
	_hit_age += step
	if _contact_left > 0.0:
		_contact_left -= step
		if _contact_left <= 0.0:
			_hit_age = 0.0
			_hit_sound.play()
	_dummy.rotation = .42 * sin(_hit_age * 18.0) * exp(-_hit_age * 6.5)
	queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(10, 98), 0.0, Vector2(1.0, .055))
	draw_circle(Vector2.ZERO, 256.0, Color("#5d604515"))
	draw_set_transform(Vector2.ZERO)
	if _hit_age >= .42:
		return
	var impact := _dummy.position + Vector2(-22, -165)
	var ink := Color(STRAW, 1.0 - smoothstep(.14, .42, _hit_age))
	for drift: Vector2 in DUST:
		var at := impact + drift * (_hit_age * 2.8) + Vector2(0, 420.0 * _hit_age * _hit_age)
		draw_line(at, at + Vector2(9, -3).rotated(drift.angle() + _hit_age * 8.0), ink, 2.4, true)
