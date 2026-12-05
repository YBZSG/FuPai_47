extends SceneTree

var failures := 0
var completed := false

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)

func _run() -> void:
	var packed := load("res://scenes/story/StoryCutscene.tscn") as PackedScene
	var story := packed.instantiate() as StoryCutscene
	root.add_child(story)
	story.cutscene_finished.connect(_closed)
	story.play("ch5_beacons_outro")
	for line: Dictionary in story.scene["lines"]:
		story.words.visible_characters = -1
		story.advance()
		await process_frame
	await create_timer(.95).timeout
	var ending := story.caption.get_parent()
	_check(story.showing_caption and story.caption.text == "守 · 望" and story.caption.modulate.a > .99, "chapter six still reveals its animated closing title")
	_check(not ending.has_node("Unlock"), "chapter six's ending does not show an endless unlock")
	var results := ending.get_node("Results") as Button
	_check(results.is_visible_in_tree() and results.has_focus(), "View Results remains visible and focused")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	root.push_input(enter, true)
	await create_timer(.42).timeout
	_check(completed, "Enter successfully leaves the closing scene for the results")
	var hud = load("res://scenes/gameplay/HUD.gd").new()
	root.add_child(hud)
	await process_frame
	hud._modal_body.text = ""
	hud.show_reward(false, 5)
	_check("第四拍落定" in hud._modal_body.text and "无尽" not in hud._modal_body.text, "the standard chapter-six results have no endless unlock banner")
	_check(hud._next.text == "返回行卷", "chapter-six results still offer a return to the menu")
	print("DONE failures=", failures)
	quit(0 if failures == 0 else 1)

func _closed(id: String, skipped: bool) -> void:
	completed = id == "ch5_beacons_outro" and not skipped

