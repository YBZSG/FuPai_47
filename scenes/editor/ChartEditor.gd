extends Control

var route_editor := RouteEditor.new()
var document: ChartDocument
var timeline := ChartTimeline.new()
var status := Label.new()
var path_field := LineEdit.new()
var inspector := TextEdit.new()
var section := OptionButton.new()
var phrase_choice := OptionButton.new()
var enemy_field := LineEdit.new()
var portrait_field := LineEdit.new()
var direction := OptionButton.new()
var duration := SpinBox.new()
var position_ms := SpinBox.new()
var clip_field := LineEdit.new()
var history: Array[String] = []
var history_index := -1
var selected := -1
var is_event := false
var saved_text := ""
var confirm := ConfirmationDialog.new()
var pending_action: Callable
var audio := AudioStreamPlayer.new()
var play_start_ms := 0.0
var playing := false
var file_dialog := FileDialog.new()

func _ready() -> void:
	theme = Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei"])
	theme.default_font = font
	theme.default_font_size = 22
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("faf7f0")
	paper.border_color = Color("c8c7b9")
	paper.set_border_width_all(1)
	paper.set_content_margin_all(7)
	var hovered := paper.duplicate() as StyleBoxFlat
	hovered.bg_color = Color("dce6d6")
	for control_type: String in ["Button", "OptionButton", "LineEdit", "TextEdit", "Label"]:
		theme.set_color("font_color", control_type, Color("24382d"))
		theme.set_color("font_hover_color", control_type, Color("24382d"))
		theme.set_color("font_pressed_color", control_type, Color("24382d"))
		theme.set_stylebox("normal", control_type, paper)
		theme.set_stylebox("hover", control_type, hovered)
		theme.set_stylebox("pressed", control_type, hovered)
		theme.set_stylebox("focus", control_type, hovered)
	Conductor.stop_song()
	var background := ColorRect.new()
	background.color = Color("ebe5d8")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var root := VBoxContainer.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_right = -24
	root.offset_top = 18
	root.offset_bottom = -18
	var bar := HBoxContainer.new()
	root.add_child(bar)
	_button(bar,"新谱",func() -> void: _guard(_new_chart))
	_button(bar,"打开",func() -> void: _guard(_browse_open))
	path_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_field.text = GameManager.editor_chart_path
	bar.add_child(path_field)
	_button(bar,"保存",_save)
	_button(bar,"另存为",_browse_save)
	_button(bar,"撤销",_undo)
	_button(bar,"重做",_redo)
	_button(bar,"路径编排",_open_route)
	_button(bar,"游玩测试",_preview)
	_button(bar,"返回",func() -> void: _guard(_home))
	var tools := HBoxContainer.new()
	root.add_child(tools)
	_button(tools,"播放 / 暂停",_toggle_audio)
	position_ms.max_value = 3600000
	position_ms.step = 1
	position_ms.suffix = "ms"
	position_ms.custom_minimum_size.x = 160
	tools.add_child(position_ms)
	_button(tools,"定位",_seek)
	var snap := OptionButton.new()
	for value in [1,2,3,4,6,8,12,16]: snap.add_item("吸附 1/%d 拍" % value,value)
	snap.select(3)
	snap.item_selected.connect(func(index: int) -> void: timeline.divisor = snap.get_item_id(index); timeline.queue_redraw())
	tools.add_child(snap)
	var zoom := HSlider.new()
	zoom.min_value = 35
	zoom.max_value = 280
	zoom.value = 95
	zoom.custom_minimum_size.x = 160
	zoom.value_changed.connect(func(value: float) -> void: timeline.pixels_per_second = value; timeline.refresh(document.to_dict()))
	tools.add_child(zoom)
	for dir: String in ChartNote.DIRECTIONS: direction.add_item(dir)
	tools.add_child(direction)
	duration.custom_minimum_size.x = 180
	duration.max_value = 60000
	duration.value = 1000
	duration.suffix = "ms"
	tools.add_child(duration)
	clip_field.placeholder_text = "3D clip_id"
	clip_field.text = "creek_duel"
	clip_field.custom_minimum_size.x = 180
	tools.add_child(clip_field)
	var cast_bar := HBoxContainer.new()
	root.add_child(cast_bar)
	cast_bar.add_child(phrase_choice)
	enemy_field.placeholder_text = "enemy_type，如 hermit"
	enemy_field.custom_minimum_size.x = 230
	cast_bar.add_child(enemy_field)
	portrait_field.placeholder_text = "乐句立绘 Texture2D 资源路径，可留空"
	portrait_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cast_bar.add_child(portrait_field)
	_button(cast_bar,"应用整句敌人立绘",_bind_phrase)
	phrase_choice.item_selected.connect(func(_index: int) -> void: _show_phrase_binding())
	var help := Label.new()
	help.text = "点击空白放音符，点音符选中，拖动起点移拍。进入 / 退出 3D 各放一行，同名 clip_id 配对。"
	root.add_child(help)
	var scroller := ScrollContainer.new()
	scroller.custom_minimum_size.y = 410
	root.add_child(scroller)
	scroller.add_child(timeline)
	timeline.place.connect(_place)
	timeline.select_item.connect(_select)
	timeline.move_item.connect(_move)
	var properties := HBoxContainer.new()
	root.add_child(properties)
	for label: String in ["选中对象", "乐句 / 时间 / 音频 / 路线", "敌人立绘 / 3D 资源与事件"]: section.add_item(label)
	section.item_selected.connect(func(_index: int) -> void: _inspect())
	properties.add_child(section)
	_button(properties,"应用属性",_apply)
	_button(properties,"复制音符到定位时间",_duplicate)
	_button(properties,"删除选中",_delete)
	inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspector.custom_minimum_size.y = 150
	inspector.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	root.add_child(inspector)
	root.add_child(status)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color",Color("283f30"))
	add_child(confirm)
	confirm.dialog_text = "当前修改尚未保存，继续会离开这些修改。"
	confirm.confirmed.connect(func() -> void: pending_action.call())
	add_child(file_dialog)
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters = PackedStringArray(["*.json ; 谱面 JSON"])
	file_dialog.file_selected.connect(_file_selected)
	add_child(route_editor)
	route_editor.hide()
	route_editor.document_changed.connect(_commit)
	route_editor.playback_requested.connect(_toggle_audio)
	route_editor.playhead_changed.connect(_route_seek)
	route_editor.undo_requested.connect(_undo)
	route_editor.redo_requested.connect(_redo)
	add_child(audio)
	if not GameManager.editor_draft.is_empty():
		document = ChartDocument.new(JSON.parse_string(GameManager.editor_draft))
		saved_text = GameManager.editor_saved_text
		history = [ChartWriter.serialize(document)]
		history_index = 0
		GameManager.editor_draft = ""
		_refresh()
	else:
		_load(path_field.text)

func _button(parent: Node, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)

func _guard(action: Callable) -> void:
	if document and ChartWriter.serialize(document) != saved_text:
		pending_action = action
		confirm.popup_centered()
	else: action.call()

func _load(path: String) -> void:
	var result := ChartReader.read(path)
	if not result["errors"].is_empty():
		status.text = str(result["errors"])
		return
	_stop_audio()
	document = result["document"]
	path_field.text = path
	GameManager.editor_chart_path = path
	saved_text = ChartWriter.serialize(document)
	history = [saved_text]
	history_index = 0
	selected = -1
	_refresh()

func _refresh() -> void:
	timeline.selected = selected
	timeline.selected_event = is_event
	timeline.refresh(document.to_dict())
	if route_editor.visible: route_editor.refresh(document.to_dict())
	var choice := phrase_choice.selected
	phrase_choice.clear()
	for phrase: Dictionary in document.data["phrases"]:
		phrase_choice.add_item(str(phrase.get("name", phrase.get("id", "乐句"))))
	if phrase_choice.item_count > 0: phrase_choice.select(clampi(choice,0,phrase_choice.item_count-1))
	_show_phrase_binding()
	_inspect()
	status.text = "%d 个音符 · %d 行演出事件%s" % [document.notes.size(),document.data["performance"]["events"].size()," · 已修改" if ChartWriter.serialize(document) != saved_text else ""]

func _inspect() -> void:
	if document == null: return
	var data := document.to_dict()
	var value: Variant = {}
	match section.selected:
		0:
			var items: Array = data["performance"]["events"] if is_event else data["notes"]
			if selected >= 0 and selected < items.size(): value = items[selected]
		1:
			value = data.duplicate(true)
			value.erase("notes")
			value.erase("performance")
		2: value = data["performance"]
	inspector.text = JSON.stringify(value,"  ")

func _commit(data: Dictionary) -> void:
	# An unmatched 3D row is retained as an editor draft. Save and preview validate the pair.
	document = ChartDocument.new(data)
	history.resize(history_index+1)
	history.append(ChartWriter.serialize(document))
	history_index += 1
	_refresh()

func _place(ms: float, kind: String) -> void:
	var data := document.to_dict()
	is_event = kind in ["enter_3d","exit_3d"]
	if is_event:
		data["performance"]["events"].append({"time_ms":ms,"type":kind,"clip_id":clip_field.text})
		data["performance"]["events"].sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return float(a["time_ms"]) < float(b["time_ms"]))
		selected = -1
	else:
		var id := 1
		for note: Dictionary in data["notes"]: id = maxi(id,int(note["id"])+1)
		var note := {"id":id,"type":kind,"time_ms":ms,"dir":direction.get_item_text(direction.selected)}
		if kind in ["hold","parry","slash","frenzy"]: note["duration_ms"] = duration.value
		if kind == "slash": note["sub_hits"] = [{"offset_ms":0,"dir":note["dir"]},{"offset_ms":duration.value,"dir":note["dir"]}]
		data["notes"].append(note)
		selected = data["notes"].size()-1
	section.select(0)
	_commit(data)

func _select(index: int, event: bool) -> void:
	selected = index
	is_event = event
	section.select(0)
	_refresh()

func _move(index: int, event: bool, ms: float) -> void:
	var data := document.to_dict()
	var items: Array = data["performance"]["events"] if event else data["notes"]
	if index < 0 or index >= items.size(): return
	if float(items[index]["time_ms"]) == ms: return
	items[index]["time_ms"] = ms
	if event:
		items.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return float(a["time_ms"]) < float(b["time_ms"]))
		selected = -1
	_commit(data)

func _apply() -> void:
	var json := JSON.new()
	if json.parse(inspector.text) != OK or not json.data is Dictionary:
		status.text = "属性 JSON 无效 %s" % json.get_error_message()
		return
	var data := document.to_dict()
	match section.selected:
		0:
			var items: Array = data["performance"]["events"] if is_event else data["notes"]
			if selected < 0 or selected >= items.size(): return
			# Preserve identity, so visual bindings remain attached when editing rhythm fields.
			if not is_event: json.data["id"] = items[selected]["id"]
			items[selected] = json.data
		1: data.merge(json.data,true)
		2: data["performance"] = json.data
	var result := ChartReader.parse(JSON.stringify(data))
	if not result["errors"].is_empty():
		status.text = str(result["errors"])
		return
	_commit((result["document"] as ChartDocument).to_dict())

func _delete() -> void:
	var data := document.to_dict()
	var items: Array = data["performance"]["events"] if is_event else data["notes"]
	if selected < 0 or selected >= items.size(): return
	if not is_event: data["performance"]["note_bindings"].erase(str(int(items[selected]["id"])))
	items.remove_at(selected)
	selected = -1
	_commit(data)

func _duplicate() -> void:
	if is_event or selected < 0: return
	var data := document.to_dict()
	var note: Dictionary = data["notes"][selected].duplicate(true)
	var id := 1
	for item: Dictionary in data["notes"]: id = maxi(id,int(item["id"])+1)
	var old_id := str(int(note["id"]))
	note["id"] = id
	note["time_ms"] = position_ms.value
	data["notes"].append(note)
	if data["performance"]["note_bindings"].has(old_id): data["performance"]["note_bindings"][str(id)] = data["performance"]["note_bindings"][old_id].duplicate(true)
	selected = data["notes"].size()-1
	_commit(data)

func _undo() -> void:
	if history_index > 0:
		history_index -= 1
		document = ChartDocument.new(JSON.parse_string(history[history_index]))
		selected = -1
		_refresh()

func _redo() -> void:
	if history_index+1 < history.size():
		history_index += 1
		document = ChartDocument.new(JSON.parse_string(history[history_index]))
		selected = -1
		_refresh()

func _save() -> void:
	var result := ChartWriter.save(document,path_field.text)
	status.text = str(result["errors"])
	if result["errors"].is_empty():
		saved_text = ChartWriter.serialize(document)
		GameManager.editor_chart_path = path_field.text
		_refresh()
		status.text += " · 保存成功"

func _browse_open() -> void:
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.popup_centered_ratio(0.75)

func _browse_save() -> void:
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.popup_centered_ratio(0.75)

func _file_selected(path: String) -> void:
	if file_dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE: _load(path)
	else:
		path_field.text = path
		_save()

func _new_chart() -> void:
	var data := {"format_version":2,"song_id":"untitled","route":[[0,"rock",0]],"stage_profile":"generic","bpm":120,"audio_path":"procedural:demo","audio_offset_ms":0,"phrases":[{"id":"p1","name":"新乐句","start_ms":0,"end_ms":16000}],"speed_segments":[{"start_ms":0,"move_speed":365,"camera_anchor_x":0.3}],"notes":[],"performance":{"note_bindings":{},"phrase_bindings":{},"clips":{},"events":[]}}
	_stop_audio()
	document = ChartDocument.new(data)
	path_field.text = "user://untitled.json"
	history = [ChartWriter.serialize(document)]
	history_index = 0
	saved_text = ""
	selected = -1
	_refresh()

func _preview() -> void:
	var path := "user://editor-preview.json"
	var result := ChartWriter.save(document,path)
	if not result["errors"].is_empty():
		status.text = str(result["errors"])
		return
	GameManager.editor_chart_path = path_field.text
	GameManager.editor_draft = ChartWriter.serialize(document)
	GameManager.editor_saved_text = saved_text
	GameManager.editor_preview = true
	GameManager.current_chart_path = path
	GameManager.endless = false
	GameManager.practice_phrase = -1
	GameManager.chapter = maxi(0,Campaign.IDS.find(str(document.data["song_id"])))
	get_tree().change_scene_to_file("res://scenes/gameplay/GameStage.tscn")

func _home() -> void:
	GameManager.editor_preview = false
	get_tree().change_scene_to_file("res://scenes/menu/MainMenu.tscn")

func _toggle_audio() -> void:
	if playing:
		position_ms.value = audio.get_playback_position()*1000.0-float(document.data.get("audio_offset_ms",0))
		_stop_audio()
		return
	var path := str(document.data["audio_path"])
	audio.stream = BeatGenerator.create_demo_track(120,17) if path.begins_with("procedural:") else load(path) as AudioStream
	if audio.stream == null:
		status.text = "无法加载音频"
		return
	audio.play(maxf(0,position_ms.value+float(document.data.get("audio_offset_ms",0)))/1000.0)
	playing = true

func _seek() -> void:
	timeline.cursor_ms = position_ms.value
	timeline.queue_redraw()
	if playing: audio.seek(maxf(0,position_ms.value+float(document.data.get("audio_offset_ms",0)))/1000.0)

func _stop_audio() -> void:
	audio.stop()
	playing = false

func _process(_delta: float) -> void:
	if route_editor.visible:
		route_editor.canvas.cursor_ms = timeline.cursor_ms
		route_editor.canvas.queue_redraw()
	if playing:
		playing = audio.playing
		timeline.cursor_ms = audio.get_playback_position()*1000.0-float(document.data.get("audio_offset_ms",0))
		timeline.queue_redraw()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and GameManager.editor_preview:
		_guard(_home)

func _show_phrase_binding() -> void:
	if document == null or phrase_choice.selected < 0: return
	var phrase: Dictionary = document.data["phrases"][phrase_choice.selected]
	var binding: Dictionary = document.data["performance"]["phrase_bindings"].get(str(phrase.get("id", "")), {})
	enemy_field.text = str(binding.get("enemy_type", "grunt"))
	portrait_field.text = str(binding.get("portrait_path", ""))

func _bind_phrase() -> void:
	var data := document.to_dict()
	var phrase: Dictionary = data["phrases"][phrase_choice.selected]
	var id := str(phrase.get("id", ""))
	if id.is_empty():
		status.text = "请先在乐句属性中填写唯一 id"
		return
	var binding := {"enemy_type": enemy_field.text if not enemy_field.text.is_empty() else "grunt"}
	if not portrait_field.text.is_empty(): binding["portrait_path"] = portrait_field.text
	data["performance"]["phrase_bindings"][id] = binding
	# Applying to the whole phrase explicitly replaces per-note visual overrides in it.
	for note: Dictionary in data["notes"]:
		if float(note["time_ms"]) >= float(phrase["start_ms"]) and float(note["time_ms"]) < float(phrase["end_ms"]):
			data["performance"]["note_bindings"].erase(str(int(note["id"])))
	var errors := ChartReader.validate(data)
	if not errors.is_empty():
		status.text = str(errors)
		return
	_commit(data)

func _open_route() -> void:
	route_editor.selected = -1
	route_editor.show()
	route_editor.refresh(document.to_dict(),true)
	route_editor.canvas.cursor_ms = position_ms.value
	route_editor.canvas.call_deferred("fit")

func _route_seek(ms: float) -> void:
	position_ms.value = ms
	_seek()
