extends SceneTree
func _initialize() -> void:
	for m in ClassDB.class_get_method_list("AudioStreamPlayback",true): print(m.name)
	quit()
