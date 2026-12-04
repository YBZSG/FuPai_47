extends Node


func _ready() -> void:
	SceneLoader.open.call_deferred(SceneLoader.MAIN_MENU)
