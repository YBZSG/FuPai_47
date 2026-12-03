class_name StoryCutscene
extends CanvasLayer

const ACTING := preload("res://scenes/story/CubismDialogue.gd")
const POSTURE_SHADER := preload("res://scenes/story/DialoguePosture.gdshader")

signal cutscene_finished(cutscene_id: String, skipped: bool)
signal camera_cue_requested(cue: String)
signal tutorial_skip_requested

@onready var frame: Control = $Frame
@onready var left: TextureRect = $Frame/Left
@onready var right: TextureRect = $Frame/Right
@onready var still: TextureRect = $Frame/CG
@onready var film: VideoStreamPlayer = $Frame/Film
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
var _entrance: Tween
var _pose_tweens: Dictionary = {}
var _stage_offsets: Dictionary = {}
var _animation_frame: AtlasTexture
var _acting_slot: TextureRect
var _action_name := ""
var _frame_times := PackedFloat32Array()
var _frame_columns := 0
var _frame_index := 0
var _pose_clock := 0.0
var _pose_audio_latency := 0.0
var _scene_time := 0.0
var _posture_mix := Vector2.ZERO
var skip: Button
var skip_lesson: Button
var _ending_results: Button

func _ready() -> void:
	for slot: TextureRect in [left, right]:
		var posture_material := ShaderMaterial.new()
		posture_material.shader = POSTURE_SHADER
		slot.material = posture_material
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
	frame.resized.connect(_layout_images)
	frame.modulate.a = 0.0

func _style(label: Label, pixels: int, color: Color) -> void:
	label.add_theme_font_override("font", Ink.BRUSH)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)

func play(id: String, tutorial: bool = false) -> void:
	_stage_offsets.clear()
	_scene_time = 0.0
	_posture_mix = Vector2.ZERO
	cutscene_id = id
	scene = StoryScript.get_scene(id)
	title.text = scene["title"]
	skip_lesson.visible = tutorial
	ambience.stream = load("res://assets/audio/story/foley/%s.ogg" % scene["ambient"])
	ambience.play()
	# Establish the two speakers before the narrator opens the scene.
	for line: Dictionary in scene["lines"]:
		var side: String = line["side"]
		if side == "left" and left.texture == null: _portrait(left, line["portrait"])
		if side == "right" and right.texture == null: _portrait(right, line["portrait"])
	_layout_images()
	camera_cue_requested.emit(scene["camera_cue"])
	_show_line()
	_entrance = create_tween()
	_entrance.tween_property(frame, "modulate:a", 1.0, .35)

func _portrait(slot: TextureRect, id: String, pose: String = "") -> void:
	if slot.get_meta("portrait", "") == id and slot.get_meta("pose", "") == pose: return
	slot.set_meta("portrait", id)
	slot.set_meta("pose", pose)
	slot.texture = StoryArt.portrait(id, pose)
	var faces_right := id in ["traveler","boy","porter","deckhand"]
	slot.flip_h = (slot == left) != faces_right

func _start_portrait_animation(slot: TextureRect, pose: String, beats: Array) -> void:
	var sheet := StoryArt.animation_sheet(slot.get_meta("portrait"), pose)
	if sheet == null: return
	var dense := sheet.get_width() == sheet.get_height()
	var side := StoryArt.MOTION_CELL if dense else sheet.get_height()
	_frame_columns = floori(float(sheet.get_width()) / side)
	var count := (beats.size() - 1) * StoryArt.STEPS_PER_KEY + 1 if dense else _frame_columns
	var move_time := .56 if pose in ["wait", "fan", "grain", "guide"] else .51
	var walk: bool = pose == "depart" or (pose == "point" and slot.get_meta("portrait") == "boy")
	_frame_times.resize(count)
	_frame_times[0] = 0.0
	_frame_index = 0
	_pose_audio_latency = AudioServer.get_output_latency()
	_pose_clock = -_pose_audio_latency
	if dense:
		var samples := PackedFloat32Array([0.0])
		var shortest := 1.0
		for step in range(1, StoryArt.STEPS_PER_KEY + 1):
			var eased := ACTING.arrival(step, walk)
			shortest = minf(shortest, eased - samples[step - 1])
			samples.append(eased)
		for segment in beats.size() - 1:
			var arrival: float = beats[segment + 1]
			var onset := maxf(beats[segment], arrival - move_time)
			var span := arrival - onset
			var even_step := span / StoryArt.STEPS_PER_KEY
			# Use the full Cubism curve where the voice leaves room. In short accents keep the drawings legible at 60 Hz.
			var minimum := minf(1.0 / 60.0, span / (StoryArt.STEPS_PER_KEY + .5))
			var weight := clampf(inverse_lerp(even_step, shortest * span, minimum), 0.0, 1.0)
			for step in range(1, StoryArt.STEPS_PER_KEY + 1):
				var phase := lerpf(float(step) / StoryArt.STEPS_PER_KEY, samples[step], weight)
				_frame_times[segment * StoryArt.STEPS_PER_KEY + step] = lerpf(onset, arrival, phase)
	else:
		for i in range(1, count):
			var k := float(i * (beats.size() - 1)) / (count - 1)
			_frame_times[i] = lerpf(beats[floori(k)], beats[ceili(k)], k - floorf(k))
	_animation_frame = AtlasTexture.new()
	_animation_frame.atlas = sheet
	_animation_frame.filter_clip = true
	_animation_frame.region = Rect2(1, 1, side - 2, side - 2)
	_acting_slot = slot
	_action_name = "%s_%s" % [slot.get_meta("portrait"), pose]
	StoryArt.register_frame(_animation_frame, _action_name, 0, count)
	slot.texture = _animation_frame

func _update_portrait_animation(delta: float) -> void:
	var last := _frame_times.size() - 1
	if voice.playing:
		# The mixed cursor advances in blocks. Draw smoothly between them and follow it after a stall.
		var cursor := voice.get_playback_position() - _pose_audio_latency
		_pose_clock = clampf(_pose_clock, cursor - .032, cursor + .032)
	# Finish the step and scarf follow-through after the last syllable.
	var index := clampi(_frame_times.bsearch(_pose_clock, false) - 1, 0, last)
	_pose_clock += delta
	if index > _frame_index:
		_frame_index = index
		var side := _animation_frame.region.size.x + 2
		var cell := Vector2(index % _frame_columns, floori(float(index) / _frame_columns))
		_animation_frame.region.position = cell * side + Vector2.ONE
		StoryArt.register_frame(_animation_frame, _action_name, index, last + 1)
		_place_portrait(_acting_slot)
	if index == last:
		# The actor can hold this full drawing while listening to the next speaker.
		_animation_frame = null

func _layout_images() -> void:
	var extent := frame.size
	# In the closing shot the traveler's hat sits near the top of the painting.
	var cover := Vector2(16, 9) * maxf(extent.x / 16.0, extent.y / 9.0)
	var framing := Vector2(.5, .12 if _active_cg.begins_with("cg_epilogue_two_boats") else .5)
	if $Frame/FilmMatte.visible:
		cover = Vector2(16, 9) * minf(extent.x / 16.0, extent.y / 9.0)
	for picture: Control in [still, film]:
		picture.size = cover
		picture.position = (extent - cover) * framing
	for slot: TextureRect in [left, right]:
		if slot.texture != null: _place_portrait(slot)

func _place_portrait(slot: TextureRect) -> void:
	var extent := frame.size
	var id: String = slot.get_meta("portrait")
	var h := extent.y * (.51 if id in ["boy","child"] else .72 if id == "traveler" else .67)
	var half_span := extent.x * .25
	if cutscene_id == "ch1_bridge_outro":
		# Stage the conversation between the outer carriers, with the same central axis on wider displays.
		half_span = minf(extent.x * .22, extent.y * .31)
		if id == "porter": h = extent.y * .60
	var anchor: Vector2 = slot.texture.get_meta(&"standing_anchor")
	anchor.x -= float(slot.texture.get_meta(&"planted_x", 0.0))
	if slot.flip_h: anchor.x = 1.0 - anchor.x
	var across := extent.x * .5 + (-half_span if slot == left else half_span)
	slot.size = Vector2(h,h)
	slot.position = Vector2(across + h * float(_stage_offsets.get(slot, 0.0)), extent.y * .732) - h * anchor
	var material := slot.material as ShaderMaterial
	material.set_shader_parameter(&"side_pixels", h)
	material.set_shader_parameter(&"sole_fraction", anchor.y)

func _foot_from_mark(slot: TextureRect) -> float:
	var anchor: Vector2 = slot.texture.get_meta(&"standing_anchor")
	var offset := float(slot.texture.get_meta(&"foot_x")) + float(slot.texture.get_meta(&"planted_x", 0.0)) - anchor.x
	return -offset if slot.flip_h else offset

func _show_line() -> void:
	# A page turn freezes the drawing on screen. A new role or pose replaces it below.
	var onstage := {}
	for slot: TextureRect in [left, right]:
		if slot.visible and _stage_offsets.has(slot):
			onstage[slot] = [slot.get_meta("portrait"), slot.texture, float(_stage_offsets[slot]) + _foot_from_mark(slot)]
	_animation_frame = null
	var lines: Array = scene["lines"]
	var line: Dictionary = lines[line_index]
	_speaking_side = line["side"]
	var key: String = line["cg"]
	var filmed := false
	if scene.has("line_film"):
		var shot := "%s/line_%02d" % [scene["line_film"], line_index + 1]
		if ResourceLoader.exists("res://assets/art/story/" + shot + ".ogv"):
			key = shot
			filmed = true
	$Frame/FilmMatte.visible = filmed
	$Frame/Paper.anchor_top = .851 if filmed else .744
	$Frame/Paper.anchor_bottom = .992 if filmed else .96
	# A narrow film caption has room for two text lines beside the speaker's name.
	speaker.anchor_right = .16 if filmed else .70
	words.anchor_left = .183 if filmed else .032
	words.anchor_top = .07 if filmed else .33
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if filmed else VERTICAL_ALIGNMENT_TOP
	counter.anchor_left = .032 if filmed else .70
	counter.anchor_right = .172 if filmed else .965
	counter.anchor_top = .53 if filmed else .065
	counter.anchor_bottom = .93 if filmed else .30
	counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if filmed else HORIZONTAL_ALIGNMENT_RIGHT
	if key != _active_cg:
		_active_cg = key
		film.stop()
		film.hide()
		still.hide()
		$Frame/Fallback.hide()
		var path := "res://assets/art/story/" + key
		if ResourceLoader.exists(path + ".png"):
			still.texture = load(path + ".png")
			still.show()
			if ResourceLoader.exists(path + ".ogv"):
				film.stream = load(path + ".ogv")
				film.show()
				film.play()
		elif not key.is_empty():
			$Frame/Fallback.cg_key = key
			$Frame/Fallback.show()
			$Frame/Fallback.queue_redraw()
	var speaking_slot: TextureRect
	if _speaking_side in ["left", "right"]:
		speaking_slot = left if _speaking_side == "left" else right
		_portrait(speaking_slot, line["portrait"], line.get("pose", ""))
		if line.has("reaction"):
			var listener := right if speaking_slot == left else left
			_portrait(listener, listener.get_meta("portrait"), line["reaction"])
	for slot: TextureRect in [left, right]:
		slot.visible = key.is_empty() and slot.texture != null
		if slot.visible:
			var talking := slot == speaking_slot
			var emphasis := talking or _speaking_side == "center"
			if _pose_tweens.has(slot): (_pose_tweens[slot] as Tween).kill()
			var pose := create_tween().set_trans(Tween.TRANS_SINE)
			pose.tween_property(slot,"modulate",Color.WHITE if emphasis else Color("a3aaa1"),.20)
			_pose_tweens[slot] = pose
	speaker.text = str(line["speaker"]) + ("　·　画外" if _speaking_side == "off" else "")
	words.text = line["text"]
	words.visible_characters = 0
	_letters = 0.0
	counter.text = ("AI 配音　　" if line_index == 0 else "") + "%d / %d　›" % [line_index + 1, lines.size()]
	voice.stop()
	voice.stream = load("res://assets/audio/story/voice/%s_%02d.ogg" % [cutscene_id, line_index+1])
	if key.is_empty() and speaking_slot != null and line.has("pose_times"):
		_start_portrait_animation(speaking_slot, line["pose"], line["pose_times"])
	for slot: TextureRect in [left, right]:
		if not slot.visible: continue
		var previous: Array = onstage.get(slot, [])
		if previous.is_empty() or previous[0] != slot.get_meta("portrait"):
			_stage_offsets[slot] = 0.0
		elif previous[1] != slot.texture:
			# A returning speaker changes drawing on the spot where the previous pose actually stopped.
			_stage_offsets[slot] = float(previous[2]) - _foot_from_mark(slot)
	_layout_images()
	voice.play()
	foley.stop()
	if not str(line["sfx"]).is_empty():
		foley.stream = load("res://assets/audio/story/foley/%s.ogg" % line["sfx"])
		foley.play()

func _process(delta: float) -> void:
	if cutscene_id.is_empty() or closing or showing_caption: return
	_scene_time += delta
	if _animation_frame != null: _update_portrait_animation(delta)
	for i in 2:
		var slot := left if i == 0 else right
		if not slot.visible: continue
		var speaking := _speaking_side == ("left" if i == 0 else "right")
		_posture_mix[i] = move_toward(_posture_mix[i], 1.0 if speaking else 0.0, delta / .20)
		var phase := _scene_time + float(i) * .73
		var posture: Vector2 = ACTING.posture(phase, false).lerp(ACTING.posture(phase, true), _posture_mix[i])
		posture.x *= float(slot.texture.get_meta(&"facing_weight", 1.0))
		if slot == right: posture.x = -posture.x
		(slot.material as ShaderMaterial).set_shader_parameter(&"posture", posture)
	if words.visible_characters < 0: return
	_letters += delta * 32.0
	words.visible_characters = -1 if _letters >= words.text.length() else int(_letters)

func advance() -> void:
	if closing or cutscene_id.is_empty(): return
	if showing_caption:
		_finish(false)
	elif words.visible_characters >= 0:
		words.visible_characters = -1
	elif line_index + 1 < scene["lines"].size():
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
