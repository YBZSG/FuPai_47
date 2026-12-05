extends Node

func _ready() -> void:
    print("mobile feature = ", OS.has_feature("mobile"))
    get_tree().quit(0 if OS.has_feature("mobile") else 1)
