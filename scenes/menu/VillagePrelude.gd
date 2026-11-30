extends Control

var background := ValleyArt.landscape(3)
var drum: AudioStreamWAV
var response := {}
var early := false
var finished := false
var raid_time := 0.0
var prompt: Label
var step_button: Button
var feedback: Label
var view_ms := 0.0
var last_beat := -1
var follow := false
var guide: Button
var back: Button

func _ready() -> void:
	var column := VBoxContainer.new()
	add_child(column)
	column.anchor_left = 0.08
	column.anchor_right = 0.94
	column.anchor_top = 0.08
	column.add_theme_constant_override("separation",12)
	column.add_child(Ink.label("宁村 · 教步",42,Ink.RED))
	prompt = Ink.label("先听一遍。咚、咚、空、咚。", 40,Ink.BLACK)
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(prompt)
	feedback = Ink.label("“阿公，今天迎汤公呀？”　“嗯。第三拍等等我，咱俩一道走。”",29,Ink.BLACK)
	column.add_child(feedback)
	step_button = Ink.button("空格踏步" if OS.has_feature("pc") else "跟拍踏步",true,false)
	add_child(step_button)
	step_button.anchor_left = 0.37
	step_button.anchor_right = 0.63
	step_button.anchor_top = 0.84
	step_button.anchor_bottom = 0.92
	step_button.button_down.connect(_step)
	step_button.grab_focus()
	guide = Ink.button("随长辈走")
	add_child(guide)
	guide.anchor_left = .13
	guide.anchor_right = .32
	guide.anchor_top = .84
	guide.anchor_bottom = .92
	guide.pressed.connect(func() -> void:
		follow = true
		response.clear()
		early = false
		guide.hide()
		step_button.disabled = true
		step_button.focus_mode = Control.FOCUS_NONE
		back.grab_focus()
		feedback.text = "一、二、停、四。"
		Conductor.seek_to(1900))
	back = Ink.button("返回行卷")
	add_child(back)
	back.anchor_left = 0.71
	back.anchor_right = 0.93
	back.anchor_top = 0.88
	back.anchor_bottom = 0.94
	back.pressed.connect(GameManager.return_home)
	drum = BeatGenerator.create_demo_track(120,3)
	Conductor.play_stream(drum,120,GameManager.audio_offset_ms)

func _process(delta: float) -> void:
	if finished:
		raid_time += delta
		if raid_time >= 1.0 and follow:
			set_process(false)
			GameManager.play_chapter(0)
			return
		if raid_time >= .7 and step_button.disabled and not follow:
			step_button.disabled = false
			step_button.focus_mode = Control.FOCUS_ALL
			if get_viewport().gui_get_focus_owner() == null: step_button.grab_focus()
		queue_redraw()
		return
	view_ms = Conductor.song_time_ms
	var beat := floori(view_ms / 500.0)
	if beat != last_beat and beat >= 4:
		last_beat = beat
		prompt.text = "一、二、四拍踏步，第三拍留空。"
	if follow:
		for step: int in [4,5,7]:
			if view_ms >= step*500: response[step] = true
	if view_ms >= 3850:
		if response.size() == 3 and not early:
			finished = true
			guide.hide()
			Conductor.stop_song()
			prompt.text = "弦响穿过人群。你伸出手，长辈已被人潮隔开。"
			feedback.text = "多年后，竹溪的隐士问起那一拍。"
			step_button.text = "循竹径入山"
			step_button.disabled = true
			step_button.focus_mode = Control.FOCUS_NONE
			SaveManager.village_learned = true
			SaveManager.save_data()
		else:
			response.clear()
			early = false
			feedback.text = "再来一遍。第三拍等一等，第四拍一起落脚。"
			Conductor.seek_to(0)
			prompt.text = "长辈回身等你。先听一遍。"
			last_beat = -1
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.is_action_pressed(&"ui_cancel"):
			get_viewport().set_input_as_handled()
			GameManager.return_home()
		elif event.keycode == KEY_SPACE:
			get_viewport().set_input_as_handled()
			if event.pressed and not event.echo and not follow: _step()
		return
	if follow or event.device == InputEvent.DEVICE_ID_EMULATION: return
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		if not event.pressed: return
		if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT: return
		for button: Button in [step_button,guide,back]:
			if button.visible and button.get_global_rect().has_point(event.position): return
	else: return
	get_viewport().set_input_as_handled()
	_step()

func _step() -> void:
	if finished:
		if raid_time >= 0.7: GameManager.play_chapter(0)
		return
	var ms := Conductor.song_time_ms
	if ms < 1770: return
	var beat := roundi(ms / 500.0)
	if beat == 6:
		early = true
		feedback.text = "这拍留空，等人跟上。"
	elif beat in [4,5,7] and absf(ms - beat*500.0) <= 205.0:
		response[beat] = true
		feedback.text = "落步　%d / 3" % response.size()
	else:
		feedback.text = "听清下一声，再落脚。"
	queue_redraw()

func _draw() -> void:
	draw_texture_rect(background,Rect2(Vector2.ZERO,size),false)
	draw_texture_rect(ValleyArt.CLOTH,Rect2(size.x*0.77,-22,115,226),false)
	var phase := posmod(floori(view_ms/500.0),4)
	var frame := 2 if finished else (1 if phase == 2 else 0)
	var src := ValleyArt.strip_region(ValleyArt.FAMILY,frame)
	var height := size.y * 0.32
	var w := height * src.size.x / src.size.y
	var bob := 0.0 if finished or phase == 2 else sin(fmod(view_ms,500.0)/500.0*PI)*4.0
	var bank := Vector2(size.x*0.50,size.y*0.73)
	var shore := PackedVector2Array([Vector2(0,size.y*.81),bank-Vector2(size.x*.20,-14),bank-Vector2(size.x*.07,4),bank+Vector2(size.x*.09,-2),Vector2(size.x,size.y*.85),size,Vector2(0,size.y)])
	var mapping := PackedVector2Array()
	for p in shore:
		mapping.append(Vector2(p.x/size.x,(p.y/size.y-.70)*2.8))
	draw_polygon(shore,PackedColorArray([Color("#ded9c8")]),mapping,RouteTerrain.ROCK_WASH)
	draw_set_transform(bank,0,Vector2(1,0.16))
	Brush.line(self,Vector2(-w*.36,0),Vector2(w*.40,-6),34,Color("#4d554b96"),-5)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect_region(ValleyArt.FAMILY,Rect2(size.x*0.50-w*0.50,size.y*0.73-height-bob,w,height),src)
	if finished:
		var sweep := clampf(raid_time / 0.40,0,1)
		var end := Vector2(size.x*lerpf(1.02,0.10,sweep),size.y*0.37)
		if sweep < 1:
			Brush.line(self,end,end+Vector2(138,-21),7,Ink.BLACK)
		return
	for i in range(4):
		var center := Vector2(size.x*0.5 + (i-1.5)*78,size.y*0.78)
		var color := Ink.RED if response.has(i+4) else Ink.BLACK
		if i == 2:
			Brush.line(self,center-Vector2(12,0),center+Vector2(12,0),3,color)
		else:
			draw_circle(center, 12 if phase == i else 8, color)
		if phase == i: draw_arc(center,22,-1.4,4.5,24,color,2.5,true)
