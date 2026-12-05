extends SceneTree

func _initialize() -> void:
    var menu := BoxContainer.new()
    menu.vertical = true
    print("BoxContainer vertical: ", menu.vertical)
    print("Display safe area API: ", DisplayServer.has_method("get_display_safe_area"))
    print("Mobile feature: ", OS.has_feature("mobile"))
    menu.free()
    quit()
