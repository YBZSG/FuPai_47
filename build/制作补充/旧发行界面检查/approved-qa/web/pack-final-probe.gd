extends SceneTree

func _initialize() -> void:
    var failed := false
    for song: String in ["lantern", "valley", "bridge", "stockade", "beacons", "watergate", "endless_chasing_boat", "endless_watergate"]:
        var path := "res://data/charts/%s.json" % song
        if not FileAccess.file_exists(path) or JSON.parse_string(FileAccess.get_file_as_string(path)) == null:
            failed = true
            print("Chart missing or invalid: ", path)
        else:
            print("Chart OK: ", song)
    for relative: String in [
            "campaign/captain_captain_dye.png", "campaign/child_child_dye.png",
            "campaign/harbour_horse_horse_dye.png", "campaign/night_swordsman_knife_dye.png",
            "campaign/porter_boatman_dye.png", "hunyuan/rider_rider_dye.png"]:
        var texture := load("res://assets/world/" + relative) as Texture2D
        if texture == null or texture.get_size() != Vector2(4096, 4096):
            failed = true
            print("Texture missing or wrong dimensions: ", relative)
        else:
            print("Texture OK: ", relative, " ", texture.get_size())
    for item: Array in [["stockade_guard_guard_dye.jpg", 4096], ["pole_pole_reference_dye.jpg", 2048]]:
        var tex := load("res://assets/world/campaign/" + str(item[0])) as Texture2D
        if tex == null or tex.get_size() != Vector2(item[1], item[1]):
            failed = true
            print("Texture failed: ", item[0])
        else:
            print("Texture OK: ", item[0], " ", tex.get_size())
    quit(int(failed))

