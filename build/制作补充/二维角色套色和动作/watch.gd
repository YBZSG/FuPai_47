extends SceneTree
var frames:=0
var t:=0
func _initialize() -> void:
	print("QA initialized")
	test.call_deferred()
func _process(_d:float)->bool:
	frames+=1
	var now:=Time.get_ticks_msec()
	if now>t+2000:
		t=now
		var loader=root.get_node("SceneLoader")
		print("tick ",frames," ",current_scene.scene_file_path if current_scene else "null"," load ",loader._loading," pend ",loader._pending_setup," visible ",root.visible," can render ",DisplayServer.window_can_draw())
		if frames%3==0:
			var img=root.get_texture().get_image()
			if img and not img.is_empty():img.save_jpg(OS.get_cmdline_user_args()[0]+"-watch.jpg")
	if now>42000:quit(0)
	return false
func test()->void:
	print("scene request ",change_scene_to_file("res://scenes/loading/Boot.tscn"))
	await scene_changed
	print("boot ready ",current_scene)
	root.get_node("GameManager").play_chapter(2,false,false)
	print("normal enter called")
