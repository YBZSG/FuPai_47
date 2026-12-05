extends "res://field.gd"

const SONG = preload("res://assets/bamboo.ogg")
const CUT = preload("res://assets/cut.wav")
const MISS = preload("res://assets/miss.wav")
const TICK = preload("res://assets/count.wav")
const DIR_ACTIONS := ["cut_right","cut_down","cut_left","cut_up"]
const SAVE := "user://mountain.cfg"
var screen := "title"
var rule: Rules
var music := AudioStreamPlayer.new()
var sound := AudioStreamPlayer.new()
var buttons := Control.new()
var prefs := ConfigFile.new()
var best := 0
var muted := false
var auto_fever := true
var touch_labels := false
var fingers := {}
var camera_m := 0.0
var elapsed := 0.0
var countdown := 0.0
var count_digit := 0
var resume_song := false
var practice_part := -1
var death_time := 0.0
var last_word := ""
var word_at := -99.0
var latency := 0.0

func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	touch_labels = OS.has_feature("mobile")
	for i in 4:
		bind_keys(DIR_ACTIONS[i],[[KEY_RIGHT,KEY_D],[KEY_DOWN,KEY_S],[KEY_LEFT,KEY_A],[KEY_UP,KEY_W]][i])
	bind_keys("strike_tap",[KEY_SPACE])
	bind_keys("ignite_fever",[KEY_F])
	bind_keys("score_pause",[KEY_ESCAPE,KEY_P])
	if FileAccess.file_exists(SAVE) and prefs.load(SAVE)==OK:
		best=prefs.get_value("stage","best",0)
		muted=prefs.get_value("sound","muted",false)
		auto_fever=prefs.get_value("stage","automatic",true)
	add_child(music)
	add_child(sound)
	music.stream=SONG
	sound.volume_db=-6
	AudioServer.set_bus_mute(0,muted)
	add_child(buttons)
	buttons.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	buttons.mouse_filter=Control.MOUSE_FILTER_IGNORE
	latency = AudioServer.get_output_latency()
	show_screen("title")

func bind_keys(action: String, keys: Array) -> void:
	InputMap.add_action(action)
	for code: Key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode=code
		InputMap.action_add_event(action,ev)

func store() -> void:
	prefs.set_value("stage","best",best)
	prefs.set_value("stage","automatic",auto_fever)
	prefs.set_value("sound","muted",muted)
	var error := prefs.save(SAVE)
	if error!=OK:
		push_warning("试玩记录写入失败：" + error_string(error))

func box(bg: Color, edge: Color, thickness := 1) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=bg
	style.border_color=edge
	style.set_border_width_all(thickness)
	style.set_corner_radius_all(2)
	return style

func button(label: String, area: Rect2, action: Callable, primary := false, small := false) -> Button:
	var btn:=Button.new()
	btn.text=label
	btn.position=area.position
	btn.size=area.size
	btn.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font",BODY)
	btn.add_theme_font_size_override("font_size",16 if small else 21)
	btn.add_theme_color_override("font_color",CREAM if primary else INK)
	btn.add_theme_color_override("font_focus_color",CREAM if primary else INK)
	btn.add_theme_color_override("font_hover_color",CREAM if primary else INK)
	btn.add_theme_color_override("font_pressed_color",CREAM if primary else INK)
	btn.add_theme_stylebox_override("normal",box(RED if primary else Color(PAPER,.93),RED if primary else Color("#899589")))
	btn.add_theme_stylebox_override("hover",box(Color("#92392c") if primary else CREAM,RED if primary else INK))
	btn.add_theme_stylebox_override("pressed",box(Color("#803123") if primary else Color("#d5dbc9"),INK))
	var focus:=box(Color.TRANSPARENT,Color("#786747"),2)
	focus.expand_margin_left=3
	focus.expand_margin_right=3
	focus.expand_margin_top=3
	focus.expand_margin_bottom=3
	btn.add_theme_stylebox_override("focus",focus)
	btn.pressed.connect(action)
	buttons.add_child(btn)
	return btn

func show_screen(next: String) -> void:
	screen=next
	for child in buttons.get_children():
		buttons.remove_child(child)
		child.queue_free()
	var first: Button
	match next:
		"title":
			first=button("入山试招   →",Rect2(78,454,213,58),begin.bind(-1),true)
			button("操作图谱",Rect2(307,454,153,58),show_screen.bind("guide"))
			button("声音 · 关" if muted else "声音 · 开",Rect2(1015,37,105,40),toggle_sound,false,true)
			button("退出",Rect2(1133,37,75,40),get_tree().quit,false,true)
		"guide":
			first=button("入山试招   →",Rect2(822,580,183,54),begin.bind(-1),true)
			button("返回",Rect2(1023,580,111,54),show_screen.bind("title"))
			button("满能自动开启" if auto_fever else "满能手动开启",Rect2(145,580,198,54),toggle_auto,false,true)
		"pause":
			first=button("继续演奏",Rect2(476,358,328,52),resume,true)
			button("从头挑战",Rect2(476,425,155,48),begin.bind(-1),false,true)
			button("返回标题",Rect2(649,425,155,48),home,false,true)
		"fail","result":
			first=button("再试一次" if next=="fail" else "再奏一遍",Rect2(383,442,166,54),begin.bind(-1),true)
			if next=="fail":
				button("练习本段",Rect2(562,442,153,54),begin.bind(Stage.section(rule.beat)))
				button("返回标题",Rect2(728,442,163,54),home)
			else:
				button("返回标题",Rect2(575,442,183,54),home)
	if first and not touch_labels:
		first.grab_focus()
	queue_redraw()

func toggle_sound() -> void:
	muted=not muted
	AudioServer.set_bus_mute(0,muted)
	store()
	show_screen("title")

func toggle_auto() -> void:
	auto_fever=not auto_fever
	store()
	show_screen("guide")

func home() -> void:
	music.stop()
	fingers.clear()
	show_screen("title")

func begin(part: int) -> void:
	music.stop()
	practice_part=part
	rule=Rules.new()
	rule.begin(Stage.STARTS[part] if part>=0 else 0,part>=0,auto_fever)
	rule.judged.connect(on_judged)
	camera_m=Stage.distance(rule.beat)
	last_word=""
	word_at=-99
	fingers.clear()
	resume_song=false
	start_count()

func start_count() -> void:
	countdown=3*Stage.SEC
	count_digit=3
	sfx(TICK)
	show_screen("count")

func pause_play() -> void:
	if screen not in ["playing","count"]:
		return
	if screen=="playing":
		music.stream_paused=true
		resume_song=true
	rule.clear_contacts()
	fingers.clear()
	show_screen("pause")

func resume() -> void:
	start_count()

func sfx(stream: AudioStream) -> void:
	sound.stream=stream
	sound.play()

func on_judged(word: String, _event: Dictionary) -> void:
	last_word=word
	word_at=rule.beat
	if word!="自动":
		sfx(MISS if word=="失拍" else CUT)

func song_beat() -> float:
	var pos:=music.get_playback_position()+AudioServer.get_time_since_last_mix()-latency
	return maxf(rule.beat,pos/Stage.SEC)

func step_play(b: float) -> void:
	rule.advance(b)
	if rule.hp<=0:
		music.stop()
		fingers.clear()
		death_time=0
		show_screen("fall")
	elif practice_part>=0 and b>=Stage.STARTS[practice_part+1]:
		begin(practice_part)
	elif b>=Stage.END:
		music.stop()
		best=maxi(best,rule.score)
		store()
		show_screen("result")

func _process(dt: float) -> void:
	elapsed+=dt
	match screen:
		"playing":
			step_play(song_beat())
			camera_m=lerpf(camera_m,Stage.distance(rule.beat),1-exp(-dt*18))
		"count":
			countdown-=dt
			var digit:=ceili(countdown/Stage.SEC)
			if digit<=0:
				if resume_song:
					music.stream_paused=false
				else:
					music.stream_paused=false
					music.play(rule.beat*Stage.SEC)
				show_screen("playing")
			elif digit!=count_digit:
				count_digit=digit
				sfx(TICK)
		"fall":
			death_time+=dt
			if death_time>=1:
				show_screen("fail")
	queue_redraw()

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		pause_play()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		if screen in ["playing","count"]:
			pause_play()
		elif screen=="pause":
			resume()
		elif screen in ["guide","result","fail"]:
			home()

func _input(e: InputEvent) -> void:
	if e.is_action_pressed("score_pause"):
		if screen=="pause":
			resume()
		elif screen in ["playing","count"]:
			pause_play()
		elif screen in ["guide","fail","result"]:
			home()
		get_viewport().set_input_as_handled()
		return
	if screen not in ["playing","count"]:
		return
	if screen=="playing":
		step_play(song_beat())
		if screen!="playing":
			return
	if e is InputEventKey:
		if e.echo:
			return
		var id: int=-int(e.physical_keycode)-20
		for i in 4:
			if e.is_action_pressed(DIR_ACTIONS[i]):
				touch_labels=false
				rule.down(id,false)
				if screen=="playing":
					rule.swipe(Stage.VECTORS[i],id)
				return
			if e.is_action_released(DIR_ACTIONS[i]):
				rule.up(id)
				return
		if e.is_action_pressed("strike_tap"):
			touch_labels=false
			rule.down(id,screen=="playing")
		elif e.is_action_released("strike_tap"):
			rule.up(id)
		elif e.is_action_pressed("ignite_fever") and screen=="playing":
			rule.ignite()
	elif e is InputEventScreenTouch:
		touch_labels=true
		contact(e.index,e.position,e.pressed)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		drag(e.index,e.position)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.device!=InputEvent.DEVICE_ID_EMULATION and e.button_index==MOUSE_BUTTON_LEFT:
		contact(-1,e.position,e.pressed)
	elif e is InputEventMouseMotion and e.device!=InputEvent.DEVICE_ID_EMULATION:
		drag(-1,e.position)

func contact(id: int, p: Vector2, down: bool) -> void:
	if not down:
		if fingers.erase(id):
			rule.up(id)
		return
	if Rect2(38,20,70,65).has_point(p):
		pause_play()
	elif p.distance_to(Vector2(1185,541))<=52:
		if screen=="playing":
			rule.ignite()
	elif p.y>90 and p.y<632:
		fingers[id]=p
		rule.down(id,screen=="playing")

func drag(id: int, p: Vector2) -> void:
	if not fingers.has(id) or screen!="playing":
		return
	var delta: Vector2=p-fingers[id]
	if delta.length()>=21.6:
		rule.swipe(delta.normalized(),id)
		fingers[id]=p

func _draw() -> void:
	if screen in ["title","guide"]:
		menu_art(elapsed)
		if screen=="title":
			draw_title()
		else:
			draw_guide()
	elif screen in ["fall","fail"]:
		rect(0,0,1280,720,INK)
		if screen=="fall":
			actor(Vector2(640,416),2.3,death_time,"fallen")
		else:
			draw_result(false)
	elif rule:
		world(rule,camera_m,elapsed)
		match screen:
			"playing","count":
				draw_hud()
				if screen=="count":
					count_overlay()
			"pause":
				draw_pause()
			"result":
				draw_result(true)

func draw_title() -> void:
	seal(Vector2(78,41),38)
	txt(128,68,"符 拍   /   山 野 卷",18)
	ln(78,95,1207,95,Color(INK,.30))
	rect(81,170,28,3,RED)
	txt(120,178,"第 一 关",16,RED)
	txt(73,321,"符拍",143,INK,BRUSH)
	txt(83,383,"竹影试招",42,INK,BRUSH)
	txt(84,421,"循鼓穿过竹林，在溪山深处向隐士问招。",20,MUTED)
	ln(80,595,471,595,Color(INK,.32))
	for i in 4:
		var p:=Vector2(88+i*25,625)
		draw_circle(p,5.2,RED if i!=2 else MUTED,i!=2,-1.0 if i!=2 else 1.3,true)
	txt(199,631,"咚　咚　空　咚",16,MUTED)
	txt(80,675,"112 BPM     /     02:00",16,MUTED)
	if best>0:
		txt(283,675,"最佳  %06d"%best,16,MUTED)
	# A short title cartouche identifies the mountain scene in the print.
	rect(1124,129,39,119,Color(PAPER,.84))
	draw_rect(Rect2(1124,129,39,119),Color(INK,.44),false,1)
	for i in 3:
		txt(1127,161+i*34,["山","野","卷"][i],27,INK,BRUSH,33,HORIZONTAL_ALIGNMENT_CENTER)

func draw_guide() -> void:
	rect(0,0,1280,720,Color(INK,.38))
	rect(104,47,1072,626,PAPER)
	seal(Vector2(145,80),34)
	txt(194,111,"操作图谱",37,INK,BRUSH)
	txt(146,162,"符号与身前白环重合时出手。手机在画面中部任意位置操作。",21)
	ln(145,183,1133,183,Color(INK,.32))
	var names:=["定向斩","推势","接叶","银色追击","金色狂斩"]
	var how:=["向箭头方向滑一次","沿箭头滑动并保持到长线末端","在月牙到达前按住屏幕","跟每个银三角的箭头换向","在金圆持续期间连续点按，最多三次"]
	var key:=["方向键 / WASD","按住对应方向键","提前按住空格","依次按方向键","连按空格"]
	for i in 5:
		var y:=225+i*60
		if i==1:
			ln(169,y,200,y,RED,7)
		glyph(Vector2(169,y),["note","hold","blade","slash","gold"][i],3,17)
		txt(219,y+7,names[i],20)
		txt(405,y+7,how[i],19,MUTED)
		txt(879,y+7,key[i],18,MUTED)
		ln(146,y+29,1132,y+29,Color(INK,.14))
	txt(146,541,"满能后可发动「斩」，持续八拍。手动模式点右下能量瓶，键盘按 F。",18,MUTED)

func draw_hud() -> void:
	var b:=rule.beat
	var part:=Stage.section(b)
	rect(0,0,1280,92,Color(PAPER,.96))
	ln(43,90,1236,90,Color(INK,.25))
	draw_rect(Rect2(48,27,50,43),Color(INK,.72),false,1.3)
	rect(64,39,4,18,INK)
	rect(77,39,4,18,INK)
	txt(122,43,"气 血",15,MUTED)
	for i in 5:
		var x:=123+i*24
		poly([Vector2(x,52),Vector2(x+20,52),Vector2(x+16,62),Vector2(x-4,62)],RED if i<rule.hp else Color("#c8cbbb"))
	for i in 3:
		var p:=Vector2(284+i*23,52)
		line_points([p+Vector2(-6,0),p+Vector2(0,-6),p+Vector2(6,0),p+Vector2(0,6),p+Vector2(-6,0)],Color("#a4ad9e"),1)
	txt(484,55,"第一关   /   竹影试招",20,INK,BODY,310,HORIZONTAL_ALIGNMENT_CENTER)
	txt(992,54,"得分",16,MUTED)
	txt(1041,59,"%06d"%rule.score,31,INK,BODY,182,HORIZONTAL_ALIGNMENT_RIGHT)
	txt(61,152,Stage.TITLES[part],40,INK,BRUSH)
	if practice_part>=0:
		txt(62,183,"乐句循环练习",17,RED)
	elif rule.combo>=2:
		txt(62,183,"%d 连击"%rule.combo,18,MUTED)
	if last_word!="" and b-word_at<1.25:
		var pos:=target_at(b,camera_m)
		var alpha:=clampf((1.25-(b-word_at))/.40,0,1)
		txt(pos.x-79,pos.y-52-(b-word_at)*8,last_word,29,Color(RED if last_word=="失拍" else INK,alpha),BRUSH,158,HORIZONTAL_ALIGNMENT_CENTER)
	energy_orb(rule,elapsed)
	rect(0,636,1280,84,INK)
	var hint: String=(Stage.TOUCH_HINTS if touch_labels else Stage.KEY_HINTS)[part]
	if part==5 and b>=213 and b<221:
		if rule.energy>=100:
			hint="能量已满，点右下「斩」开启狂斩" if touch_labels else "能量已满，按 F 开启狂斩"
		elif rule.in_fever():
			hint="看见金圆就连续点按，每枚最多三次" if touch_labels else "看见金圆就连按空格，每枚最多三次"
	if b<6 and practice_part<0:
		hint="听四拍入山：咚、咚、空、咚。第一枚红符向右。"
	txt(57,688,hint,22,CREAM)
	var seconds:=clampi(floori(b*Stage.SEC),0,120)
	txt(1044,684,"%02d:%02d   /   02:00"%[seconds/60,seconds%60],17,CREAM,BODY,178,HORIZONTAL_ALIGNMENT_RIGHT)
	rect(0,635,1280,3,Color("#899d86"))
	rect(0,635,1280*clampf(b/Stage.END,0,1),3,GOLD)

func count_overlay() -> void:
	rect(480,209,320,192,Color(PAPER,.96))
	draw_rect(Rect2(487,216,306,178),Color(INK,.32),false,1)
	txt(490,266,"准备接拍" if resume_song else "听鼓入拍",29,INK,BRUSH,300,HORIZONTAL_ALIGNMENT_CENTER)
	txt(490,346,str(count_digit),68,RED,BRUSH,300,HORIZONTAL_ALIGNMENT_CENTER)
	txt(490,378,"长音可提前重新按住" if resume_song else "一百一十二拍 / 分",16,MUTED,BODY,300,HORIZONTAL_ALIGNMENT_CENTER)

func draw_pause() -> void:
	rect(0,0,1280,720,Color(INK,.64))
	rect(411,190,458,338,PAPER)
	txt(442,274,"暂歇",56,INK,BRUSH,396,HORIZONTAL_ALIGNMENT_CENTER)
	txt(442,319,"第一关  ·  "+Stage.TITLES[Stage.section(rule.beat)],20,MUTED,BODY,396,HORIZONTAL_ALIGNMENT_CENTER)

func draw_result(won: bool) -> void:
	if won:
		rect(0,0,1280,720,Color(INK,.66))
	rect(301,145,678,427,PAPER)
	draw_rect(Rect2(312,156,656,405),Color(INK,.32),false,1)
	txt(383,221,"第一关   /   竹影试招",18,RED)
	txt(379,298,"隐士收招" if won else "此句未竟",62,INK,BRUSH)
	txt(384,343,"隐士收剑，留了一拍，等你跟上。" if won else "再听一次鼓点，或从刚才的乐句练起。",21,MUTED)
	ln(383,369,898,369,Color(INK,.37))
	txt(384,410,"得分  %06d       最长连击  %d       失拍  %d"%[rule.score,rule.best_combo,rule.misses],20)
