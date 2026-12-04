class_name StoryCutscene
extends CanvasLayer

signal cutscene_finished(cutscene_id: String, skipped: bool)
signal camera_cue_requested(cue: String)
signal tutorial_skip_requested
signal departure_finished

enum Departure { NONE, WAITING_FOR_VOICE, WALKING, OFFSTAGE }

@onready var frame: Control = $Frame
@onready var left: AnimatedSprite2D = $Frame/Left
@onready var right: AnimatedSprite2D = $Frame/Right
@onready var still: TextureRect = $Frame/CG
@onready var film: VideoStreamPlayer = $Frame/Film
@onready var insert: VideoStreamPlayer = $Frame/Insert
@onready var floor_grain: Sprite2D = $Frame/FloorGrain
@onready var speaker: Label = $Frame/Paper/Speaker
@onready var words: Label = $Frame/Paper/Line
@onready var counter: Label = $Frame/Paper/Counter
@onready var title: Label = $Frame/Title
@onready var caption: Label = $Frame/EndPaper/Caption
var unlock: Label
@onready var voice: AudioStreamPlayer = $Voice
@onready var ambience: AudioStreamPlayer = $Ambience
@onready var foley: AudioStreamPlayer = $Foley

var cutscene_id := ""
var scene: Dictionary
var line_index := 0
var closing := false
var showing_caption := false
var _letters := 0.0
var _speaking_side := ""
var _active_cg := ""
var _insert_actor: AnimatedSprite2D
var _grain_lift_origin: AtlasTexture
var _departure := Departure.NONE
var _departing_actor: AnimatedSprite2D
var _continue_after_departure := false
var _entrance: Tween
var _pose_tweens: Dictionary = {}
var _stage_offsets: Dictionary = {}
var skip: Button
var skip_lesson: Button
var _ending_results: Button

func _ready() -> void:
	for slot: AnimatedSprite2D in [left, right]:
		slot.frame_changed.connect(_place_portrait.bind(slot))
		slot.animation_finished.connect(_continue_stride.bind(slot))
		slot.animation_looped.connect(_continue_stride.bind(slot))
	var actions: HBoxContainer = $Frame/Actions
	skip_lesson = Ink.button("跳过教学", true, false)
	skip = Ink.button("跳过", true, false)
	for button: Button in [skip_lesson, skip]:
		button.custom_minimum_size = Vector2(128 if button == skip else 184, 64)
		button.add_theme_font_size_override("font_size", 32)
		actions.add_child(button)
	skip.pressed.connect(_finish.bind(true))
	skip_lesson.pressed.connect(func() -> void: tutorial_skip_requested.emit())
	_style(speaker, 38, Ink.RED)
	_style(words, 38, Ink.BLACK)
	_style(title, 42, Ink.PAPER)
	title.add_theme_color_override("font_shadow_color", Color("17251ddd"))
	title.add_theme_constant_override("shadow_offset_y", 2)
	_style(counter, 25, Ink.SOFT)
	_style(caption, 71, Ink.RED)
	ambience.finished.connect(ambience.play)
	film.finished.connect(film.hide)
	insert.finished.connect(_end_insert)
	voice.finished.connect(_start_departure)
	frame.resized.connect(_layout_images)
	frame.modulate.a = 0.0

func _style(label: Label, pixels: int, color: Color) -> void:
	label.add_theme_font_override("font", Ink.BRUSH)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)

func play(id: String, tutorial: bool = false) -> void:
	_stage_offsets.clear()
	cutscene_id = id
	scene = StoryScript.get_scene(id)
	title.text = scene["title"]
	skip_lesson.visible = tutorial
	ambience.stream = load("res://assets/audio/story/foley/%s.ogg" % scene["ambient"])
	ambience.play()
	# Establish the two speakers before the narrator opens the scene.
	for line: Dictionary in scene["lines"]:
		var side: String = line["side"]
		if side == "left" and not left.has_meta(&"portrait"): _portrait(left, line["portrait"])
		if side == "right" and not right.has_meta(&"portrait"): _portrait(right, line["portrait"])
	_layout_images()
	camera_cue_requested.emit(scene["camera_cue"])
	_show_line()
	_entrance = create_tween()
	_entrance.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_entrance.tween_property(frame, "modulate:a", 1.0, .12)

func _portrait(slot: AnimatedSprite2D, id: String, pose: String = "") -> void:
	if slot.get_meta(&"portrait", "") == id and slot.get_meta(&"pose", "") == pose:
		return
	slot.pause()
	slot.set_meta(&"portrait", id)
	slot.set_meta(&"pose", pose)
	var faces_right := id in ["traveler", "boy", "porter", "deckhand"]
	slot.flip_h = (slot == left) != faces_right
	if pose == "depart":
		slot.flip_h = not slot.flip_h
	slot.sprite_frames = StoryArt.frames_for(id, pose)
	slot.set_frame_and_progress(0, 0.0)
	if slot.sprite_frames.get_frame_count(&"default") > 1:
		slot.play(&"default")

func _drawing(slot: AnimatedSprite2D) -> AtlasTexture:
	return slot.sprite_frames.get_frame_texture(slot.animation, slot.frame) as AtlasTexture

func _layout_images() -> void:
	var extent := frame.size
	# In the closing shot the traveler's hat sits near the top of the painting.
	var cover := Vector2(16, 9) * maxf(extent.x / 16.0, extent.y / 9.0)
	var framing := Vector2(.5, .12 if _active_cg.begins_with("cg_epilogue_two_boats") else .5)
	for picture: Control in [still, film, insert]:
		picture.size = cover
		picture.position = (extent - cover) * framing
	for slot: AnimatedSprite2D in [left, right]:
		if slot.has_meta(&"portrait"): _place_portrait(slot)

func _place_portrait(slot: AnimatedSprite2D) -> void:
	var extent := frame.size
	var id: String = slot.get_meta("portrait")
	var h := extent.y * (.51 if id in ["boy","child"] else .72 if id == "traveler" else .67)
	var half_span := extent.x * .25
	if cutscene_id == "ch1_bridge_outro":
		# Stage the conversation between the outer carriers, with the same central axis on wider displays.
		half_span = minf(extent.x * .22, extent.y * .31)
		if id == "porter": h = extent.y * .60
	var drawing := _drawing(slot)
	var anchor: Vector2 = drawing.get_meta(&"standing_anchor")
	anchor.x -= float(drawing.get_meta(&"planted_x", 0.0))
	if slot.flip_h: anchor.x = 1.0 - anchor.x
	var across := extent.x * .5 + (-half_span if slot == left else half_span)
	var mark := Vector2(across, extent.y * .732)
	slot.scale = Vector2.ONE * (h / drawing.get_height())
	slot.position = mark + Vector2.RIGHT * h * float(_stage_offsets.get(slot, 0.0)) - h * anchor
	if slot == left and _grain_lift_origin != null:
		var lift_anchor: Vector2 = _grain_lift_origin.get_meta(&"standing_anchor")
		floor_grain.position = mark - h * lift_anchor
		floor_grain.scale = Vector2.ONE * (h / _grain_lift_origin.get_height())

func _foot_from_mark(slot: AnimatedSprite2D) -> float:
	var drawing := _drawing(slot)
	var anchor: Vector2 = drawing.get_meta(&"standing_anchor")
	var offset := float(drawing.get_meta(&"foot_x")) + float(drawing.get_meta(&"planted_x", 0.0)) - anchor.x
	return -offset if slot.flip_h else offset

func _show_line() -> void:
	# A page turn freezes the drawing on screen. A new role or pose replaces it below.
	var onstage := {}
	for slot: AnimatedSprite2D in [left, right]:
		if slot.visible and _stage_offsets.has(slot):
			onstage[slot] = [slot.get_meta("portrait"), _drawing(slot), float(_stage_offsets[slot]) + _foot_from_mark(slot)]
		slot.pause()
	var lines: Array = scene["lines"]
	var line: Dictionary = lines[line_index]
	_departure = Departure.WAITING_FOR_VOICE if line.has("after_pose") else Departure.NONE
	_continue_after_departure = false
	_departing_actor = null
	_speaking_side = line["side"]
	var key: String = line["cg"]
	var background: String = scene.get("backdrop", "") if key.is_empty() else key
	if background != _active_cg:
		_active_cg = background
		film.stop()
		film.hide()
		still.hide()
		$Frame/Fallback.hide()
		var path := "res://assets/art/story/" + background
		if ResourceLoader.exists(path + ".png"):
			still.texture = load(path + ".png")
			still.show()
			if ResourceLoader.exists(path + ".ogv"):
				film.stream = load(path + ".ogv")
				film.show()
				film.play()
		elif not background.is_empty():
			$Frame/Fallback.cg_key = background
			$Frame/Fallback.show()
			$Frame/Fallback.queue_redraw()
	_insert_actor = null
	insert.stop()
	insert.hide()
	var speaking_slot: AnimatedSprite2D
	if _speaking_side in ["left", "right"]:
		speaking_slot = left if _speaking_side == "left" else right
		_portrait(speaking_slot, line["portrait"], line.get("pose", ""))
		if _departure == Departure.WAITING_FOR_VOICE:
			_departing_actor = speaking_slot
		if line.has("reaction"):
			var listener := right if speaking_slot == left else left
			_portrait(listener, listener.get_meta("portrait"), line["reaction"])
	if cutscene_id == "ch1_bridge_outro" and speaking_slot == left:
		floor_grain.visible = line.get("pose", "") != "grain"
		if not floor_grain.visible: _grain_lift_origin = _drawing(left)
	if line.has("insert"):
		if speaking_slot != null and speaking_slot.is_playing():
			speaking_slot.pause()
			_insert_actor = speaking_slot
		insert.stream = load("res://assets/art/story/%s.ogv" % line["insert"])
		insert.show()
		insert.play()
	for slot: AnimatedSprite2D in [left, right]:
		slot.visible = key.is_empty() and slot.has_meta(&"portrait")
		if slot.visible:
			var talking := slot == speaking_slot
			var emphasis := talking or _speaking_side == "center"
			if _pose_tweens.has(slot): (_pose_tweens[slot] as Tween).kill()
			var pose := create_tween().set_trans(Tween.TRANS_SINE)
			pose.tween_property(slot, "modulate", Color.WHITE if emphasis else Color("c4c8bf"), .10)
			_pose_tweens[slot] = pose
	speaker.text = str(line["speaker"]) + ("　·　画外" if _speaking_side == "off" else "")
	words.text = line["text"]
	words.visible_characters = 0
	_letters = 0.0
	counter.text = ("AI 配音　　" if line_index == 0 else "") + "%d / %d　›" % [line_index + 1, lines.size()]
	voice.stop()
	voice.stream = load("res://assets/audio/story/voice/%s_%02d.ogg" % [cutscene_id, line_index+1])
	for slot: AnimatedSprite2D in [left, right]:
		if not slot.visible: continue
		var previous: Array = onstage.get(slot, [])
		if previous.is_empty() or previous[0] != slot.get_meta("portrait"):
			_stage_offsets[slot] = 0.0
		elif previous[1] != _drawing(slot):
			# A returning speaker changes drawing on the spot where the previous pose actually stopped.
			_stage_offsets[slot] = float(previous[2]) - _foot_from_mark(slot)
	_layout_images()
	voice.play()
	foley.stop()
	if not str(line["sfx"]).is_empty():
		foley.stream = load("res://assets/audio/story/foley/%s.ogg" % line["sfx"])
		foley.play()

func _end_insert() -> void:
	insert.hide()
	if _insert_actor != null:
		_insert_actor.play()
		_insert_actor = null

func _start_departure() -> void:
	if _departure != Departure.WAITING_FOR_VOICE or closing: return
	_departure = Departure.WALKING
	var slot := _departing_actor
	var previous_foot := float(_stage_offsets[slot]) + _foot_from_mark(slot)
	var line: Dictionary = scene["lines"][line_index]
	_portrait(slot, line["portrait"], line["after_pose"])
	_stage_offsets[slot] = previous_foot - _foot_from_mark(slot)
	_place_portrait(slot)
	foley.stream = load("res://assets/audio/story/foley/%s.ogg" % line["after_sfx"])
	foley.play()

func _continue_stride(slot: AnimatedSprite2D) -> void:
	if _departure != Departure.WALKING or slot != _departing_actor: return
	var distance := float(slot.sprite_frames.get_meta(&"stride_x"))
	_stage_offsets[slot] += -distance if slot.flip_h else distance
	if slot.animation != &"walk": slot.play(&"walk")
	_place_portrait(slot)

func _check_departure_edge() -> void:
	var slot := _departing_actor
	var drawing := _drawing(slot)
	var edges: Vector2 = drawing.get_meta(&"ink_edges")
	var width := drawing.get_width() * slot.scale.x
	var last_pixel := slot.position.x + width * (1.0 - edges.x if slot.flip_h else edges.x)
	if (slot.flip_h and last_pixel > 0.0) or (not slot.flip_h and last_pixel < frame.size.x): return
	slot.pause()
	slot.hide()
	_departure = Departure.OFFSTAGE
	departure_finished.emit()
	if _continue_after_departure and not showing_caption and not closing: _turn_page()

func _process(delta: float) -> void:
	if cutscene_id.is_empty() or closing or showing_caption: return
	if words.visible_characters >= 0:
		_letters += delta * 32.0
		words.visible_characters = -1 if _letters >= words.text.length() else int(_letters)
	if _departure == Departure.WAITING_FOR_VOICE and not voice.playing and words.visible_characters < 0:
		# Normal playback delivers finished during this frame. A stopped voice has no such signal.
		_start_departure.call_deferred()
	elif _departure == Departure.WALKING:
		_check_departure_edge()

func advance() -> void:
	if closing or cutscene_id.is_empty(): return
	if showing_caption:
		_finish(false)
	elif words.visible_characters >= 0:
		words.visible_characters = -1
	elif _departure in [Departure.WAITING_FOR_VOICE, Departure.WALKING]:
		_continue_after_departure = true
	else:
		_turn_page()

func _turn_page() -> void:
	if line_index + 1 < scene["lines"].size():
		line_index += 1
		_show_line()
	elif str(scene["transition_caption"]).is_empty():
		_finish(false)
	else:
		showing_caption = true
		voice.stop()
		foley.stop()
		$Frame/Paper.hide()
		title.hide()
		if cutscene_id == "ch5_beacons_outro":
			$Frame/Actions.hide()
			film.stop()
			film.hide()
			var ending := (load("res://scenes/story/StoryEnding.tscn") as PackedScene).instantiate()
			frame.add_child(ending)
			caption = ending.get_node("Caption")
			caption.text = scene["transition_caption"]
			unlock = ending.get_node("Unlock")
			_ending_results = ending.get_node("Results")
			_ending_results.pressed.connect(_finish.bind(false))
			_ending_results.grab_focus()
			return
		caption.text = scene["transition_caption"]
		var paper: ColorRect = $Frame/EndPaper
		paper.modulate.a = 0.0
		paper.show()
		var settle := create_tween()
		settle.tween_property(paper,"modulate:a",1.0,.38)
		settle.tween_interval(1.05)
		settle.tween_callback(_finish.bind(false))

func _input(event: InputEvent) -> void:
	if cutscene_id.is_empty(): return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if not event.pressed or event.echo or closing: return
		if event.keycode in [KEY_ESCAPE, KEY_BACKSPACE]:
			_finish(_ending_results == null)
		elif event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			advance()
	elif event is InputEventScreenTouch or event is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		if event.device == InputEvent.DEVICE_ID_EMULATION or closing or not event.pressed: return
		if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT: return
		if _ending_results != null:
			if _ending_results.get_global_rect().has_point(event.position): _finish(false)
		elif skip.get_global_rect().has_point(event.position):
			_finish(true)
		elif skip_lesson.visible and skip_lesson.get_global_rect().has_point(event.position):
			tutorial_skip_requested.emit()
		else:
			advance()
	elif event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()

func _finish(skipped: bool) -> void:
	if closing: return
	closing = true
	_insert_actor = null
	if _departure == Departure.WALKING: _departing_actor.pause()
	_departure = Departure.NONE
	_continue_after_departure = false
	if insert.visible: insert.paused = true
	if _ending_results:
		# Fading both paintings together would expose the previous bridge underneath the colophon.
		still.hide()
		$Frame/Fallback.hide()
		$Frame/Shade.hide()
	voice.stop()
	foley.stop()
	ambience.stop()
	if _entrance: _entrance.kill()
	camera_cue_requested.emit("reset")
	var fade := create_tween()
	fade.tween_property(frame,"modulate:a",0.0,.25)
	fade.tween_callback(func() -> void:
		set_process_input(false)
		hide()
		queue_free()
		cutscene_finished.emit(cutscene_id, skipped))
