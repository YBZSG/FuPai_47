extends Control

const Layout := preload("res://scenes/menu/MenuLayout.gd")

const SPLASH_TEXTURE := preload("res://assets/art/startup_splashes.png")
const SPLASH_SHADER := preload("res://scenes/loading/InkSplash.gdshader")
const SPLASH_REGIONS: Array[Rect2] = [
	Rect2(84, 114, 526, 513),
	Rect2(824, 120, 500, 460),
	Rect2(1548, 100, 523, 532),
]

@onready var _ink_layer: Control = $InkSplashes
@onready var _ink_timer: Timer = $InkTimer

var _ink_rng := RandomNumberGenerator.new()
var _ink_material := ShaderMaterial.new()


func _ready() -> void:
	# Keep one player alive from the title page through the loading screen into the menu.
	SceneLoader.play_standby()
	$Paper.color = Layout.PAPER_BACKGROUND
	$Backdrop/InkRiver.self_modulate = Layout.IDLE_TINT
	%Enter.pressed.connect(_enter_game)
	%Enter.grab_focus()
	_ink_material.shader = SPLASH_SHADER
	_ink_rng.randomize()
	_ink_timer.timeout.connect(_splash_ink)
	_ink_timer.start(_ink_rng.randf_range(.22, .48))


func _splash_ink() -> void:
	var region := SPLASH_REGIONS[_ink_rng.randi_range(0, SPLASH_REGIONS.size() - 1)]
	var side := -1.0 if _ink_rng.randf() < .5 else 1.0
	var position_ratio := Vector2(.5 + side * _ink_rng.randf_range(.225, .37), _ink_rng.randf_range(.20, .72))
	if _ink_layer.get_child_count() > 0:
		var last_splash := _ink_layer.get_child(-1) as Sprite2D
		if position_ratio.distance_to(last_splash.position / _ink_layer.size) < .26:
			position_ratio.x = 1.0 - position_ratio.x
	var final_scale := _ink_rng.randf_range(106.0, 240.0) / region.size.x
	var peak := _ink_rng.randf_range(.36, .63)
	var wash_seconds := _ink_rng.randf_range(1.25, 2.10)

	var splash := Sprite2D.new()
	splash.texture = SPLASH_TEXTURE
	splash.region_enabled = true
	splash.region_rect = region
	splash.region_filter_clip_enabled = true
	splash.material = _ink_material
	splash.position = _ink_layer.size * position_ratio
	splash.rotation = _ink_rng.randf_range(-PI, PI)
	splash.scale = Vector2.ONE * final_scale * .38
	splash.modulate = Color(.11, .12, .11, 0.0)
	_ink_layer.add_child(splash)

	var spread := splash.create_tween().set_parallel()
	spread.tween_property(splash, "scale", Vector2.ONE * final_scale, .16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	spread.tween_property(splash, "modulate:a", peak, .08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	spread.chain().tween_property(splash, "scale", Vector2.ONE * final_scale * 1.17, wash_seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	spread.parallel().tween_property(splash, "modulate:a", 0.0, wash_seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	spread.chain().tween_callback(splash.queue_free)
	_ink_timer.start(_ink_rng.randf_range(.97, 1.67))


func _enter_game() -> void:
	SceneLoader.open(SceneLoader.MAIN_MENU)
