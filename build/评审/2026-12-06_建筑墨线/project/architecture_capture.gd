extends SceneTree

func _initialize() -> void:
    capture.call_deferred()

func capture() -> void:
    assert(ProjectSettings.get_setting("application/config/name") == "FuPai Architecture Ink QA 20261206")
    var args := OS.get_cmdline_user_args()
    var destination := args[0]
    DirAccess.make_dir_recursive_absolute(destination)
    create_timer(180.0).timeout.connect(func() -> void:
        push_error("Architecture capture timed out")
        quit(3)
    )
    var game = root.get_node("GameManager")
    var conductor = root.get_node("Conductor")
    var save = root.get_node("SaveManager")
    save.has_story = false
    save.village_learned = true
    var campaign = load("res://data/story/Campaign.gd")
    print("Reading GameStage.tscn")
    var packed := load("res://scenes/gameplay/GameStage.tscn") as PackedScene
    print("Read GameStage.tscn")
    var chapters: Array[int] = [1, 2, 3, 4, 5]
    if args.size() > 1:
        chapters.assign([int(args[1])])
    for chapter: int in chapters:
        print("Creating chapter ", chapter)
        game.chapter = chapter
        game.current_chart_path = campaign.path_for(chapter)
        if change_scene_to_packed(packed) != OK:
            push_error("Could not launch chapter %d" % chapter)
            quit(2)
            return
        await scene_changed
        await process_frame
        var stage = current_scene
        if stage.scene_file_path != "res://scenes/gameplay/GameStage.tscn":
            push_error("Expected a GameStage after loading chapter %d" % chapter)
            quit(2)
            return
        print("CHAPTER READY ", chapter)
        stage.set_process(false)
        conductor.set_process(false)
        stage.judge_engine.set_process(false)
        for shot: Vector4 in stage._passage.depth_shots:
            var stamp := lerpf(shot.y, shot.z, .43)
            stage._reset_notes(maxf(0., stamp - 1700.))
            stage._active_phrase = -1
            conductor.seek_to(stamp)
            conductor._audio_player.stream_paused = true
            var viewport: Vector2 = stage.get_viewport_rect().size
            var route_position: Vector2 = stage.terrain.curve.sample_baked(stage.terrain.sample_distance(stamp))
            stage.camera.position = Vector2(route_position.x + viewport.x * (.5 - stage._get_camera_anchor_x(stamp)),
                stage.terrain.ground_at(stamp) - viewport.y * .15)
            stage.camera.reset_smoothing()
            for frame in 4:
                conductor.song_time_ms = stamp
                stage._process(1.0 / 60.0)
                stage.camera.force_update_scroll()
                await process_frame
                RenderingServer.force_draw(false)
                RenderingServer.force_sync()
            var name := "%d-%06d" % [chapter + 1, int(stamp)]
            var view: SubViewport = stage._passage.world
            var image := view.get_texture().get_image()
            if image.save_png(destination.path_join(name + ".png")) != OK:
                push_error("Could not save " + name)
                quit(2)
                return
            print("SHOT ", name, " ", image.get_size(), " coverage=", stage._passage.coverage,
                " calls=", view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
                " primitives=", view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
            if args.size() > 2 and args[2] == "motion" and chapter == 1 and int(stamp) == 77631:
                for frame in 48:
                    conductor.song_time_ms = stamp + float(frame) * 1000.0 / 60.0
                    stage._process(1.0 / 60.0)
                    stage.camera.force_update_scroll()
                    await process_frame
                    RenderingServer.force_draw(false)
                    RenderingServer.force_sync()
                    if frame % 4 == 0:
                        var motion_frame := view.get_texture().get_image()
                        assert(motion_frame.save_png(destination.path_join("motion-%02d.png" % frame)) == OK)
    print("ARCHITECTURE CAPTURE DONE")
    quit()
