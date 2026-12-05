extends SceneTree
func _initialize()->void:
	run.call_deferred()
func run()->void:
	var out_dir=OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var save=root.get_node("SaveManager")
	save.has_story=true
	save.cleared=4
	save.village_learned=true
	change_scene_to_file("res://scenes/loading/Boot.tscn")
	await scene_changed
	current_scene.get_node("%Enter").pressed.emit()
	await root.get_node("SceneLoader").scene_revealed
	for button in current_scene.find_children("*","Button",true,false):
		if button.text=="继续游戏":
			button.pressed.emit()
			break
	await process_frame
	var row=current_scene.find_child("Chapter3",true,false)
	if not row or row.disabled:
		push_error("Chapter 3 is missing from the chapter menu")
		quit(1);return
	row.pressed.emit()
	await process_frame
	current_scene.find_child("Play",true,false).pressed.emit()
	print("ENTRY chapter selected from menu")
	await root.get_node("SceneLoader").scene_revealed
	var stage=current_scene
	var clock=root.get_node("Conductor")
	if stage.chapter_index!=2:quit(2);return
	for frame in 720:
		await process_frame
		if clock.song_time_ms>3500.:
			await RenderingServer.frame_post_draw
			var n=stage._note_nodes[1]
			root.get_texture().get_image().save_png(out_dir+"/entry.png")
			print("ENTRY_DONE ",stage.scene_file_path," ",n.fighter.paper_role," time ",clock.song_time_ms)
			quit(0 if n.fighter.paper_role=="stockade_guard" else 3)
			return
	quit(4)
