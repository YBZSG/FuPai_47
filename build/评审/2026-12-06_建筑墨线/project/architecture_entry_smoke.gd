extends SceneTree

func _initialize() -> void:
    smoke.call_deferred()

func smoke() -> void:
    assert(ProjectSettings.get_setting("application/config/name") == "FuPai Architecture Ink QA 20261206")
    create_timer(30.0).timeout.connect(func() -> void:
        push_error("Entry smoke timed out")
        quit(3)
    )
    var loader = root.get_node("SceneLoader")
    var game = root.get_node("GameManager")
    var save = root.get_node("SaveManager")
    save.has_story = false
    save.village_learned = true
    var entry: String = ProjectSettings.get_setting("application/run/main_scene")
    if change_scene_to_file(entry) != OK:
        quit(2)
        return
    await loader.scene_revealed
    await process_frame
    game.play_chapter(1)
    await loader.scene_revealed
    await process_frame
    var stage = current_scene
    var outline_count := 0
    for mesh: MeshInstance3D in stage._passage.lens.find_children("*", "MeshInstance3D", true, false):
        var material := mesh.material_override as ShaderMaterial
        if material and material.shader.resource_path == "res://scenes/gameplay/CampaignContour.gdshader":
            outline_count += 1
    print("ENTRY SMOKE ", stage.scene_file_path, " contour passes=", outline_count)
    quit(0 if outline_count == 1 else 1)
