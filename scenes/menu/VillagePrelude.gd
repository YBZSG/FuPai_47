extends Control

enum Phase { P1_INTRO, P1_STEP, P1_LAMP, P1_RAID, P2_INTRO, P2_SLASH, P2_BLOCK, P2_OUTRO }
const STORIES := {Phase.P1_INTRO:"prologue_village_intro", Phase.P1_LAMP:"prologue_village_lamp",
	Phase.P1_RAID:"prologue_village_raid", Phase.P2_INTRO:"prologue_bamboo_intro", Phase.P2_OUTRO:"prologue_bamboo_outro"}
const DIRECTIONS := ["up","down","left","right"]
const CUT_NAMES := ["↑　上挑","↓　下劈","←　左回斩","→　右横斩"]
const BEAT := 500.0
const WINDOW := 180.0
# Position, tip height and cut height, in the fighter's drawing coordinates.
const STALKS := [Vector3(87,136,104), Vector3(76,95,54), Vector3(-114,131,93), Vector3(117,129,93)]
const STORY := preload("res://scenes/story/StoryCutscene.tscn")
var phase := Phase.P1_INTRO
var story: StoryCutscene
var lesson := Control.new()
var heading := Ink.label("", 41, Ink.RED)
var prompt := Ink.label("", 50)
var feedback := Ink.label("", 32, Ink.SOFT)
var step_button := Ink.button("踏步",true,false)
var guide := Ink.button("随长辈走")
var skip := Ink.button("跳过教学",true,false)
var back := Ink.button("返回行卷")
var drummer := AudioStreamPlayer.new()
var drum: AudioStreamWAV
var fighter: Player
var boy := StoryArt.portrait("boy")
var elder := StoryArt.portrait("grandfather")
var response := {}
var early := false
var follow := false
var leaving := false
var view_ms := 0.0
var last_beat := -1
var target_ms := 1000.0
var count := 0
var held := false
var leaf_hit_ms := -INF
var cut_hit_ms := -INF
var facing_left := false
var pointer := -1
var origin := Vector2.ZERO
var touch_cut := false
var camera_scale := 1.0
var camera_pan := 0.0
var camera_tween: Tween

func _ready() -> void:
	var loading: bool = SceneLoader.begin_scene_setup()
	Conductor.stop_song()
	fighter = preload("res://scenes/gameplay/Player.tscn").instantiate()
	fighter.stage_fx = true
	add_child(fighter)
	add_child(lesson)
	lesson.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lesson.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card := Panel.new()
	card.add_theme_stylebox_override("panel", Ink.box(Color("f5eddfef")))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lesson.add_child(card)
	_place(card,.07,.69,.93,.964)
	for item: Control in [heading,prompt,feedback,step_button,guide,skip,back]:
		lesson.add_child(item)
	for label: Label in [heading,prompt,feedback]:
		label.add_theme_font_override("font",Ink.BRUSH)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_color_override("font_outline_color",Ink.PAPER)
	heading.add_theme_constant_override("outline_size",6)
	_place(heading,.08,.042,.64,.11)
	_place(prompt,.095,.703,.90,.787)
	_place(feedback,.096,.794,.91,.859)
	_place(step_button,.38,.864,.62,.944)
	_place(guide,.11,.866,.30,.944)
	_place(back,.71,.866,.90,.944)
	_place(skip,.82,.035,.94,.10)
	skip.custom_minimum_size = Vector2(158,60)
	skip.add_theme_font_size_override("font_size",32)
	step_button.button_down.connect(_step)
	guide.pressed.connect(_follow)
	back.pressed.connect(GameManager.return_home)
	skip.pressed.connect(_complete)
	drummer.stream = BeatGenerator.create_valley_percussion("bamboo")
	drummer.volume_db = -8
	add_child(drummer)
	drum = await BeatGenerator.create_demo_track_during_load(get_tree(), 120, 3) if loading else BeatGenerator.create_demo_track(120, 3)
	if loading:
		SceneLoader.finish_scene_setup()
		await SceneLoader.scene_revealed
	_enter(Phase.P1_INTRO)

func _place(item: Control, x0: float, y0: float, x1: float, y1: float) -> void:
	item.anchor_left = x0
	item.anchor_top = y0
	item.anchor_right = x1
	item.anchor_bottom = y1

func _enter(next: Phase) -> void:
	if leaving: return
	phase = next
	view_ms = 0.0
	last_beat = -1
	count = 0
	target_ms = 1000.0
	pointer = -1
	held = false
	leaf_hit_ms = -INF
	cut_hit_ms = -INF
	facing_left = false
	fighter.set_guard(false)
	fighter.visible = phase in [Phase.P2_SLASH,Phase.P2_BLOCK]
	if fighter.visible:
		fighter.set_bamboo_stance(0., phase == Phase.P2_BLOCK)
		fighter.prepare_cut("", INF)
	lesson.visible = not STORIES.has(phase)
	queue_redraw()
	if STORIES.has(phase):
		Conductor.stop_song()
		var id: String = STORIES[phase]
		if SaveManager.has_seen_cutscene(id):
			_after_story.call_deferred()
			return
		story = STORY.instantiate()
		add_child(story)
		story.camera_cue_requested.connect(_pan)
		story.tutorial_skip_requested.connect(_complete, CONNECT_ONE_SHOT)
		story.cutscene_finished.connect(func(done: String, _skipped: bool) -> void:
			SaveManager.mark_cutscene_seen(done)
			story = null
			camera_scale = 1.0
			camera_pan = 0.0
			_after_story(), CONNECT_ONE_SHOT)
		story.play(id,true)
		return
	guide.visible = phase == Phase.P1_STEP
	step_button.visible = phase == Phase.P1_STEP
	if phase == Phase.P1_STEP:
		heading.text = "宁村 · 教步"
		prompt.text = "先听一遍。咚、咚、空、咚。"
		feedback.text = "跟阿公走。一、二、四拍踏步，第三拍等一等。"
		step_button.text = "踏步" if GameManager.uses_touch_ui() else "空格踏步"
		step_button.grab_focus()
		Conductor.play_stream(drum,120,GameManager.audio_offset_ms)
	elif phase == Phase.P2_SLASH:
		heading.text = "山径 · 斩竹"
		prompt.text = CUT_NAMES[count]
		feedback.text = "跟竹梆，顺箭头滑动。" if GameManager.uses_touch_ui() else "跟竹梆，用 WASD 或方向键顺着箭头出刀。"
		skip.release_focus()
	else:
		heading.text = "山径 · 接叶"
		prompt.text = "竹叶连着来了，按住格挡。"
		feedback.text = "按住屏幕，接完四枚竹叶。" if GameManager.uses_touch_ui() else "按住空格，接完四枚竹叶。"

func _after_story() -> void:
	match phase:
		Phase.P1_INTRO: _enter(Phase.P1_STEP)
		Phase.P1_LAMP: _enter(Phase.P1_RAID)
		Phase.P1_RAID: _enter(Phase.P2_INTRO)
		Phase.P2_INTRO: _enter(Phase.P2_SLASH)
		Phase.P2_OUTRO: _complete()

func _pan(cue: String) -> void:
	if camera_tween: camera_tween.kill()
	camera_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	var reset := cue == "reset"
	var seconds := .25 if reset else 2.4
	camera_tween.tween_property(self,"camera_scale",1.0 if reset else 1.10,seconds)
	camera_tween.tween_property(self,"camera_pan",.024 if cue == "quay" else 0.0,seconds)

func _follow() -> void:
	follow = true
	response.clear()
	early = false
	guide.hide()
	step_button.disabled = true
	feedback.text = "一、二、停、四。跟着阿公一道走。"
	Conductor.seek_to(1900)

func _step() -> void:
	if phase != Phase.P1_STEP or follow or leaving: return
	var ms := Conductor.song_time_ms
	if ms < 1770: return
	var beat := roundi(ms / BEAT)
	if beat == 6:
		early = true
		feedback.text = "这拍留空，等人跟上。"
	elif beat in [4,5,7] and absf(ms-beat*BEAT) <= 205:
		response[beat] = true
		feedback.text = "落步　%d / 3" % response.size()

func _process(delta: float) -> void:
	if leaving: return
	queue_redraw()
	if STORIES.has(phase): return
	if phase == Phase.P1_STEP:
		view_ms = Conductor.song_time_ms
		if view_ms >= 2000: prompt.text = "一、二、四拍踏步，第三拍留空。"
		if follow:
			for step: int in [4,5,7]:
				if view_ms >= step*BEAT: response[step] = true
		if view_ms >= 3850:
			if response.size() == 3 and not early:
				_enter(Phase.P1_LAMP)
			else:
				response.clear()
				early = false
				prompt.text = "再听一遍。"
				feedback.text = "第三拍等等阿公，第四拍一起落脚。"
				Conductor.seek_to(0)
		return
	view_ms += delta * 1000.0
	fighter.set_bamboo_stance(view_ms, phase == Phase.P2_BLOCK)
	if count == 4:
		if fighter.state == Player.ActionState.RUN and fighter.guard_weight < .20:
			_enter(Phase.P2_BLOCK if phase == Phase.P2_SLASH else Phase.P2_OUTRO)
		return
	var beat := floori(view_ms / BEAT)
	if beat != last_beat:
		last_beat = beat
		drummer.pitch_scale = 1.12 if beat % 4 == 0 else 1.0
		drummer.play()
	if phase == Phase.P2_SLASH:
		var direction: String = DIRECTIONS[count]
		if fighter.state == Player.ActionState.RUN:
			facing_left = direction == "left"
		if view_ms > target_ms + WINDOW:
			feedback.text = "顺着箭势出刀，再来一拍。"
			target_ms += BEAT * ceilf((view_ms-target_ms-WINDOW)/BEAT)
		fighter.prepare_cut("right" if direction == "left" else direction, maxf(0.,target_ms-view_ms))
	elif view_ms >= target_ms:
		target_ms = (beat + 1) * BEAT
		if held:
			count += 1
			leaf_hit_ms = view_ms
			fighter.play_parry()
			feedback.text = "接住　%d / 4" % count
			if count == 4: fighter.set_guard(false)
		else:
			feedback.text = "莫急松手，按住接完这一串。"

func _cut(direction: String) -> void:
	if phase != Phase.P2_SLASH or count == 4: return
	facing_left = direction == "left"
	fighter.play_slash("right" if facing_left else direction)
	if direction != DIRECTIONS[count] or absf(view_ms-target_ms) > WINDOW:
		feedback.text = "顺着箭势出刀，再来一拍。"
		return
	count += 1
	cut_hit_ms = view_ms
	feedback.text = "斩竹　%d / 4" % count
	if count == 4:
		fighter.prepare_cut("", INF)
		prompt.text = "四竹已斩"
	else:
		target_ms += BEAT
		prompt.text = CUT_NAMES[count]

func _hold(down: bool) -> void:
	if phase != Phase.P2_BLOCK: return
	held = down
	fighter.set_guard(held and count < 4)
	if not down and count > 0 and count < 4:
		count = 0
		feedback.text = "莫急松手，按住接完这一串。"

func _input(event: InputEvent) -> void:
	if leaving or STORIES.has(phase): return
	if event is InputEventKey:
		if event.echo: return
		if event.is_action_pressed(&"ui_cancel"):
			get_viewport().set_input_as_handled()
			GameManager.return_home()
		elif event.keycode == KEY_SPACE:
			get_viewport().set_input_as_handled()
			if phase == Phase.P1_STEP and event.pressed: _step()
			elif phase == Phase.P2_BLOCK: _hold(event.pressed)
		elif phase == Phase.P2_SLASH:
			for dir: String in DIRECTIONS:
				if event.is_action_pressed("ui_"+dir):
					get_viewport().set_input_as_handled()
					_cut(dir)
					break
		return
	if event.device == InputEvent.DEVICE_ID_EMULATION: return
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT: return
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		var id: int = event.index if event is InputEventScreenTouch else -2
		if event.pressed:
			for b: Button in [skip,back,guide,step_button]:
				if b.is_visible_in_tree() and b.get_global_rect().has_point(event.position): return
			if pointer != -1: return
			pointer = id
			origin = event.position
			touch_cut = false
			if phase == Phase.P1_STEP: _step()
			elif phase == Phase.P2_BLOCK: _hold(true)
		elif id == pointer:
			_swipe(event.position)
			pointer = -1
			_hold(false)
		else: return
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == pointer:
		_swipe(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and pointer == -2:
		_swipe(event.position)
		get_viewport().set_input_as_handled()

func _swipe(point: Vector2) -> void:
	if phase != Phase.P2_SLASH or touch_cut: return
	var travel := point-origin
	if travel.length() < minf(size.x, size.y) * TouchInputManager.SWIPE_SHORT_EDGE_RATIO: return
	touch_cut = true
	_cut(TouchInputManager.direction_for(travel))

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and held:
		pointer = -1
		_hold(false)

func _complete() -> void:
	if leaving: return
	leaving = true
	Conductor.stop_song()
	SaveManager.village_learned = true
	SaveManager.save_data()
	GameManager.play_chapter(0)

func _draw() -> void:
	var bamboo := phase >= Phase.P2_INTRO
	var extent := size * camera_scale
	draw_texture_rect(StoryArt.BAMBOO if bamboo else StoryArt.MARKET,
		Rect2((size-extent)*.5 - Vector2(size.x*camera_pan,0),extent), false)
	if STORIES.has(phase): return
	var ground := size * Vector2(.45, .536 if bamboo else .65)
	if phase == Phase.P1_STEP:
		var walking := posmod(floori(view_ms/BEAT),4) != 2
		var bob := 5.0 * sin(fmod(view_ms,BEAT)/BEAT*PI) if walking else 0.0
		var travel := clampf(view_ms/3800.,0,1)*size.x*.068
		for actor: int in 2:
			var height := size.y * (.235 if actor == 0 else .345)
			var x := ground.x + travel + (-.069 if actor == 0 else .04)*size.x
			draw_texture_rect(boy if actor == 0 else elder, Rect2(x-height*.5,ground.y-height-bob,height,height),false)
	else:
		fighter.position = ground
		var actor_scale := size.y/520.
		fighter.scale = Vector2(-1. if facing_left else 1.,1.)*actor_scale
		if phase == Phase.P2_SLASH:
			var age := clampf((view_ms-cut_hit_ms-24.)/185.,0.,1.)
			for i in STALKS.size():
				var stalk: Vector3 = STALKS[i]
				var foot := ground + Vector2(stalk.x,0)*actor_scale
				var tip := Vector2(-.08,-1.)*stalk.y*actor_scale
				var cut := Vector2(-.08,-1.)*stalk.z*actor_scale
				Brush.line(self,foot,foot+cut,8,Color("45593b"),1.)
				if i >= count or (i == count-1 and age < 1.):
					var moved := age if i < count else 0.
					var side := -1. if i == 2 else 1.
					var drift := Vector2(22.*side*moved,30.*moved*moved-14.*moved)*actor_scale
					draw_set_transform(foot+cut+drift,side*.95*moved)
					var alpha := 1.-smoothstep(.60,1.,moved)
					Brush.line(self,Vector2.ZERO,tip-cut,7,Color(Color("45593b"),alpha),1.)
					for j in 3:
						var joint := (tip-cut)*(.14+j*.33)
						draw_line(joint-Vector2(4,0),joint+Vector2(4,-1),Color(Ink.PAPER,alpha),2,true)
						var edge := joint + Vector2(24 if j%2 == 0 else -19,-12)
						draw_colored_polygon(PackedVector2Array([joint,edge,edge+Vector2(-9,9)]),Color(Color("50643f"),alpha))
					draw_set_transform(Vector2.ZERO)
			if count < 4:
				var next: Vector3 = STALKS[count]
				var aim := ground + Vector2(next.x-.08*next.y,-next.y-27.)*actor_scale
				var radius := 25. + 33.*clampf((target_ms-view_ms)/BEAT,0,1)
				draw_circle(aim,28,Ink.PAPER)
				draw_arc(aim,radius,0,TAU,48,Ink.RED,3,true)
				var axis: Vector2 = [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT][count]
				var head := aim + axis*16.
				draw_line(aim-axis*15.,head,Ink.BLACK,4,true)
				draw_polyline(PackedVector2Array([head-axis*9.+axis.orthogonal()*8.,head,head-axis*9.-axis.orthogonal()*8.]),Ink.BLACK,4,true)
		else:
			var at := ground + InkRun.LEAF_CONTACT*fighter.scale
			if count < 4:
				var reach := clampf(1.-(target_ms-view_ms)/BEAT,0,1)
				var leaf := at + Vector2((1.-reach)*size.x*.24,-sin(PI*reach)*size.y*.06)
				_draw_leaf(leaf,lerpf(-.55,.20,reach),1.)
			var age := (view_ms-leaf_hit_ms)/240.
			if age < 1.:
				var away := at + Vector2(39.*age,-26.*sin(PI*age)+18.*age*age)*fighter.scale
				_draw_leaf(away,lerpf(.2,2.1,age),1.-smoothstep(.55,1.,age))
	for i in 4:
		var at := size * Vector2(.5,.648) + Vector2((i-1.5)*63,0)
		var hit := response.has(i+4) if phase == Phase.P1_STEP else i < count
		var color := Ink.RED if hit else Ink.BLACK
		draw_circle(at,18,Ink.PAPER)
		if phase == Phase.P1_STEP and i == 2: draw_line(at-Vector2(9,0),at+Vector2(9,0),color,3,true)
		else: draw_circle(at,8,color)
		if posmod(floori(view_ms/BEAT),4) == i: draw_arc(at,21,0,TAU,32,color,3,true)

func _draw_leaf(at: Vector2, angle: float, opacity: float) -> void:
	draw_set_transform(at,angle,fighter.scale)
	draw_colored_polygon(PackedVector2Array([Vector2(-12,0),Vector2(-1,-4),Vector2(13,-3),Vector2(1,3)]),Color(Color("6c7b42"),opacity))
	draw_line(Vector2(-9,0),Vector2(9,-2),Color(Color("434e31"),opacity),1.,true)
	draw_set_transform(Vector2.ZERO)
