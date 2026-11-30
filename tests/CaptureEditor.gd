extends Node
func _ready() -> void:
	var editor = load("res://scenes/editor/ChartEditor.tscn").instantiate()
	add_child(editor)
	await get_tree().process_frame
	var route_mode := OS.get_cmdline_user_args().has("--route")
	if route_mode:
		editor._open_route()
		editor.route_editor._enable()
		await get_tree().process_frame
		editor.route_editor._select(5)
		editor.route_editor._handles()
		editor.route_editor.canvas.fit()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("fupai-route-editor.png" if route_mode else "fupai-editor.png"))
	get_tree().quit()
