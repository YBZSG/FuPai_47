extends Control

@onready var painting: TextureRect = $Painting
@onready var caption: Label = $Caption
@onready var stamp: TextureRect = $Seal
@onready var unlock: Label = $Unlock
@onready var results: Button = $Results


func _ready() -> void:
	resized.connect(_fit_painting)
	_fit_painting()
	modulate.a = 0.0
	for item: Control in [caption, stamp, unlock, results]:
		item.modulate.a = 0.0
	stamp.pivot_offset = stamp.size * .5
	stamp.scale = Vector2.ONE * 1.16
	var arrive := create_tween().set_parallel(true)
	arrive.tween_property(self, "modulate:a", 1.0, .27)
	arrive.tween_property(painting.material, "shader_parameter/ink", 1.0, .88).set_trans(Tween.TRANS_SINE)
	arrive.tween_property(caption, "modulate:a", 1.0, .42).set_delay(.16)
	arrive.tween_property(stamp, "modulate:a", 1.0, .14).set_delay(.46)
	arrive.tween_property(stamp, "scale", Vector2.ONE, .18).set_delay(.46).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	arrive.tween_property(unlock, "modulate:a", 1.0, .28).set_delay(.55)
	arrive.tween_property(results, "modulate:a", 1.0, .24).set_delay(.66)


func _fit_painting() -> void:
	var source := painting.texture.get_size()
	painting.size = source * maxf(size.x / source.x, size.y / source.y)
	# Keep the moon and the boat lanterns on the page together on wide phones.
	painting.position = (size - painting.size) * Vector2(.5, .36)
