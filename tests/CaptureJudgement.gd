extends Node
func _ready() -> void:
	GameManager.editor_preview = true
	GameManager.current_chart_path = "res://data/charts/valley.json"
	var stage = load("res://scenes/gameplay/GameStage.tscn").instantiate()
	add_child(stage)
	await get_tree().process_frame
	Conductor.seek_to(3600)
	await get_tree().process_frame
	await get_tree().process_frame
	Conductor.set_paused(true)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("fupai-judgement.png"))
	Conductor.stop_song()
	stage.queue_free()
	await get_tree().create_timer(0.4).timeout
	get_tree().quit()
