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
var history: Array[ChartDocument] = []
var history_index := -1
var selected := -1
var is_event := false
var saved_document: ChartDocument
var confirm := ConfirmationDialog.new()
var pending_action: Callable
var chapter_choice := OptionButton.new()
var scroller := ScrollContainer.new()
var original := Button.new()
var snap := OptionButton.new()
var zoom := HSlider.new()
var playing := false
var file_dialog := FileDialog.new()

func _ready() -> void:
	theme = Theme.new()
	theme.default_font = preload("res://assets/fonts/LXGWWenKaiLite-Regular.ttf")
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
	theme.set_color("font_focus_color", "Button", Ink.BLACK)
	theme.set_color("font_focus_color", "OptionButton", Ink.BLACK)
	theme.set_color("font_placeholder_color", "LineEdit", Ink.SOFT)
	theme.set_stylebox("read_only", "LineEdit", paper)
	theme.set_color("font_uneditable_color", "LineEdit", Ink.SOFT)
	theme.set_color("caret_color", "TextEdit", Ink.RED)
	theme.set_color("caret_color", "LineEdit", Ink.RED)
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
	var chapters := HBoxContainer.new()
	root.add_child(chapters)
	chapters.add_child(chapter_choice)
	_fill_chapters(chapter_choice)
	original.text = "载入内置原谱"
	original.pressed.connect(func() -> void: _guard(_load_original))
	chapters.add_child(original)
	var bar := HBoxContainer.new()
	root.add_child(bar)
	_button(bar,"新谱",func() -> void: _guard(_new_chart))
	_button(bar,"打开",func() -> void: _guard(_browse_open))
	path_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_field.editable = false
	path_field.placeholder_text = "谱面文件"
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
	position_ms.value_changed.connect(func(_ms: float) -> void: _seek())
	position_ms.step = 1
	position_ms.suffix = "ms"
	position_ms.custom_minimum_size.x = 160
	tools.add_child(position_ms)
	_button(tools,"定位",_seek)
	for value in [1,2,3,4,6,8,12,16]: snap.add_item("吸附 1/%d 拍" % value,value)
	snap.select(3)
	snap.item_selected.connect(func(index: int) -> void: timeline.divisor = snap.get_item_id(index); timeline.queue_redraw())
	tools.add_child(snap)
	zoom.min_value = 35
	zoom.max_value = 280
	zoom.value = 95
	zoom.custom_minimum_size.x = 160
	zoom.value_changed.connect(func(value: float) -> void: timeline.pixels_per_second = value; timeline.refresh(document.data))
	tools.add_child(zoom)
	for dir: String in ["上", "下", "左", "右"]: direction.add_item(dir)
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
	help.text = "点击小节号定位，点击空拍放音符，拖动音符移拍。长条内的刻度标出子拍。"
	root.add_child(help)
	scroller.custom_minimum_size.y = 465
	scroller.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroller)
	scroller.add_child(timeline)
	timeline.place.connect(_place)
	timeline.select_item.connect(_select)
	timeline.move_item.connect(_move)
	timeline.seek_requested.connect(_route_seek)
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
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.filters = PackedStringArray(["*.json ; 谱面 JSON"])
	file_dialog.file_selected.connect(_file_selected)
	add_child(route_editor)
	route_editor.hide()
	route_editor.visibility_changed.connect(func() -> void: root.visible = not route_editor.visible)
	route_editor.document_changed.connect(_commit)
	route_editor.playback_requested.connect(_toggle_audio)
	route_editor.playhead_changed.connect(_route_seek)
	route_editor.undo_requested.connect(_undo)
	route_editor.redo_requested.connect(_redo)
	_fill_chapters(route_editor.chapter_choice)
	route_editor.save_requested.connect(_save)
	route_editor.preview_requested.connect(_preview)
	route_editor.home_requested.connect(func() -> void: _guard(_home))
	if GameManager.editor_session.is_empty():
		_load_chapter(0)
		_open_route()
		route_editor.canvas.call_deferred("fit")
	else:
		var session := GameManager.editor_session
		GameManager.editor_session = {}
		path_field.text = session["path"]
		saved_document = session["saved_document"]
		history = session["history"]
		history_index = session["history_index"]
		document = history[history_index]
		selected = session["selected"]
		is_event = session["is_event"]
		section.select(session["section"])
		snap.select(session["snap"])
		timeline.divisor = snap.get_selected_id()
		zoom.value = session["zoom"]
		_refresh()
		scroller.set_deferred("scroll_horizontal", session["scroll"])
		if session["route"]:
			_open_route()
			route_editor.ranges.select(session["range"])
			route_editor._range(false)
			if session["point"] >= 0: route_editor._select(session["point"])
			route_editor.canvas.scale_factor = session["scale"]
			route_editor.canvas.origin = session["origin"]
		_route_seek(session["cursor"])

func _fill_chapters(choice: OptionButton) -> void:
	for i in Campaign.IDS.size():
		choice.add_item("卷%s　%s" % ["一二三四五六"[i], Campaign.TITLES[i]])
	choice.item_selected.connect(func(index: int) -> void:
		_sync_chapter()
		_guard(_load_chapter.bind(index)))

func _sync_chapter() -> void:
	var index := Campaign.IDS.find(document.data["song_id"])
	chapter_choice.select(index)
	route_editor.chapter_choice.select(index)
	original.disabled = index < 0

func _load_chapter(index: int) -> void:
	var copy := "user://charts/%s.json" % Campaign.IDS[index]
	_load(copy if FileAccess.file_exists(copy) else Campaign.path_for(index))

func _load_original() -> void:
	_load(Campaign.path_for(chapter_choice.selected))

func _button(parent: Node, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)

func _is_dirty() -> bool:
	return saved_document == null or document.data != saved_document.data

func _guard(action: Callable) -> void:
	if document and _is_dirty():
		pending_action = action
		confirm.popup_centered()
	else: action.call()

func _load(path: String) -> void:
	var result := ChartReader.read(path)
	if not result["errors"].is_empty():
		_feedback(str(result["errors"]))
		return
	_stop_audio()
	document = result["document"]
	path_field.text = path
	position_ms.set_value_no_signal(0)
	timeline.cursor_ms = 0.
	scroller.scroll_horizontal = 0
	is_event = false
	route_editor.selected = -1
	saved_document = document
	history = [document]
	history_index = 0
	selected = -1
	_refresh()
	if route_editor.visible: route_editor.refresh(document.data, true, _is_dirty())
	_route_seek(0.)

func _refresh() -> void:
	_sync_chapter()
	path_field.tooltip_text = ProjectSettings.globalize_path(path_field.text)
	position_ms.max_value = float(document.data["phrases"][-1]["end_ms"])
	timeline.selected = selected
	timeline.selected_event = is_event
	timeline.refresh(document.data)
	if route_editor.visible: route_editor.refresh(document.data, false, _is_dirty())
	var choice := phrase_choice.selected
	phrase_choice.clear()
	for phrase: Dictionary in document.data["phrases"]:
		phrase_choice.add_item(str(phrase.get("name", phrase.get("id", "乐句"))))
	if phrase_choice.item_count > 0: phrase_choice.select(clampi(choice,0,phrase_choice.item_count-1))
	_show_phrase_binding()
	_inspect()
	var lesson: Dictionary = document.data.get("rhythm_lesson", {})
	status.text = (str(lesson["name"]) + "　" + str(lesson["count"]) + "　|　" if not lesson.is_empty() else "") + "%d 个音符 · %d 行演出事件%s" % [document.data["notes"].size(),document.data.get("performance", {}).get("events", []).size()," · 已修改" if _is_dirty() else ""]

func _inspect() -> void:
	if document == null: return
	var data := document.data
	var value: Variant = {}
	match section.selected:
		0:
			var items: Array = data.get("performance", {}).get("events", []) if is_event else data["notes"]
			if selected >= 0 and selected < items.size(): value = items[selected]
		1:
			value = data.duplicate(true)
			value.erase("notes")
			value.erase("performance")
		2: value = data.get("performance", {})
	inspector.text = JSON.stringify(value,"  ")

func _commit(data: Dictionary) -> void:
	if data == document.data: return
	# An unmatched 3D row is retained as an editor draft. Save and preview validate the pair.
	document = ChartDocument.new(data)
	history.resize(history_index+1)
	history.append(document)
	history_index += 1
	_refresh()

func _place(ms: float, kind: String) -> void:
	var data := document.to_dict()
	is_event = kind in ["enter_3d","exit_3d"]
	if is_event:
		var events: Array = data.get_or_add("performance", {}).get_or_add("events", [])
		events.append({"time_ms":ms,"type":kind,"clip_id":clip_field.text})
		events.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return float(a["time_ms"]) < float(b["time_ms"]))
		selected = -1
	else:
		var id := 1
		for note: Dictionary in data["notes"]: id = maxi(id,int(note["id"])+1)
		var note := {"id":id,"type":kind,"time_ms":ms,"dir":ChartNote.DIRECTIONS[direction.selected]}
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
	var items: Array = data.get("performance", {}).get("events", []) if event else data["notes"]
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
			var items: Array = data.get("performance", {}).get("events", []) if is_event else data["notes"]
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
	var items: Array = data.get("performance", {}).get("events", []) if is_event else data["notes"]
	if selected < 0 or selected >= items.size(): return
	if not is_event: data.get("performance", {}).get("note_bindings", {}).erase(str(int(items[selected]["id"])))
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
	note["time_ms"] = timeline.snap_ms(position_ms.value)
	data["notes"].append(note)
	if data.get("performance", {}).get("note_bindings", {}).has(old_id): data["performance"]["note_bindings"][str(id)] = data["performance"]["note_bindings"][old_id].duplicate(true)
	selected = data["notes"].size()-1
	_commit(data)

func _undo() -> void:
	if history_index > 0:
		history_index -= 1
		document = history[history_index]
		selected = -1
		_refresh()

func _redo() -> void:
	if history_index+1 < history.size():
		history_index += 1
		document = history[history_index]
		selected = -1
		_refresh()

func _save() -> void:
	var path := path_field.text
	if path.begins_with("res://"):
		path = "user://charts/" + path.get_file()
		var error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://charts"))
		if error != OK:
			_feedback("无法创建谱面目录 " + error_string(error))
			return
	_save_to(path)

func _save_to(path: String) -> void:
	var result := ChartWriter.save(document, path)
	if not result["errors"].is_empty():
		_feedback(str(result["errors"]))
		return
	path_field.text = path
	saved_document = document
	_refresh()
	_feedback("已保存　" + ProjectSettings.globalize_path(path))

func _feedback(words: String) -> void:
	status.text = words
	if route_editor.visible: route_editor.message.text = words

func _browse_open() -> void:
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.current_dir = ProjectSettings.globalize_path("user://")
	file_dialog.popup_centered_ratio(0.75)

func _browse_save() -> void:
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.current_dir = ProjectSettings.globalize_path("user://")
	file_dialog.current_file = path_field.text.get_file()
	file_dialog.popup_centered_ratio(0.75)

func _file_selected(path: String) -> void:
	if file_dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE: _load(path)
	else: _save_to(path)

func _new_chart() -> void:
	var data := {"format_version":2,"song_id":"untitled","route":[[0,"rock",0]],"stage_profile":"generic","bpm":120,"audio_path":"procedural:demo","audio_offset_ms":0,"phrases":[{"id":"p1","name":"新乐句","start_ms":0,"end_ms":16000}],"speed_segments":[{"start_ms":0,"move_speed":365,"camera_anchor_x":0.3}],"notes":[],"performance":{"note_bindings":{},"phrase_bindings":{},"clips":{},"events":[]}}
	_stop_audio()
	document = ChartDocument.new(data)
	path_field.text = "user://untitled.json"
	_route_seek(0.)
	history = [document]
	history_index = 0
	saved_document = null
	selected = -1
	_refresh()

func _preview() -> void:
	var errors := ChartReader.validate(document.data)
	if not errors.is_empty():
		_feedback(str(errors))
		return
	var cursor := timeline.cursor_ms
	GameManager.preview_chart({
		"chart": document.to_dict(), "path": path_field.text, "saved_document": saved_document,
		"history": history, "history_index": history_index, "selected": selected, "is_event": is_event,
		"section": section.selected, "snap": snap.selected, "zoom": zoom.value, "scroll": scroller.scroll_horizontal,
		"route": route_editor.visible, "point": route_editor.selected, "range": route_editor.ranges.selected,
		"scale": route_editor.canvas.scale_factor, "origin": route_editor.canvas.origin, "cursor": cursor,
		"start_ms": maxf(0., timeline.grid.time_at(timeline.grid.beat_at(cursor)-4.))
	})

func _home() -> void:
	_stop_audio()
	SceneLoader.open(SceneLoader.MAIN_MENU)

func _toggle_audio() -> void:
	if playing:
		_stop_audio()
		return
	var path := str(document.data["audio_path"])
	var stream := BeatGenerator.create_demo_track(120, 17) if path.begins_with("procedural:") else load(path) as AudioStream
	if stream == null:
		_feedback("无法加载音频")
		return
	if position_ms.value >= position_ms.max_value: _route_seek(0.)
	Conductor.play_stream(stream, float(document.data["bpm"]), float(document.data.get("audio_offset_ms", 0)) + GameManager.audio_offset_ms, position_ms.value, 1., false, timeline.grid.bars)
	playing = true

func _seek() -> void:
	timeline.cursor_ms = position_ms.value
	timeline.queue_redraw()
	if route_editor.visible: route_editor.set_cursor(timeline.cursor_ms)
	if playing: Conductor.seek_to(position_ms.value)

func _stop_audio() -> void:
	Conductor.stop_song()
	playing = false

func _process(_delta: float) -> void:
	if not playing: return
	playing = Conductor.is_playing
	position_ms.set_value_no_signal(Conductor.song_time_ms if playing else position_ms.max_value)
	timeline.cursor_ms = position_ms.value
	timeline.queue_redraw()
	if route_editor.visible:
		route_editor.set_cursor(timeline.cursor_ms)
	else:
		var x := 110. + timeline.cursor_ms * timeline.pixels_per_second / 1000.
		if x >= scroller.scroll_horizontal + scroller.size.x - 25. or x < scroller.scroll_horizontal:
			scroller.scroll_horizontal = maxi(0, int(x - 110.))

func _show_phrase_binding() -> void:
	if document == null or phrase_choice.selected < 0: return
	var phrase: Dictionary = document.data["phrases"][phrase_choice.selected]
	var binding: Dictionary = document.data.get("performance", {}).get("phrase_bindings", {}).get(str(phrase.get("id", "")), {})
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
	var performance: Dictionary = data.get_or_add("performance", {})
	var phrases: Dictionary = performance.get_or_add("phrase_bindings", {})
	phrases[id] = binding
	# Applying to the whole phrase explicitly replaces per-note visual overrides in it.
	for note: Dictionary in data["notes"]:
		if float(note["time_ms"]) >= float(phrase["start_ms"]) and float(note["time_ms"]) < float(phrase["end_ms"]):
			note.erase("enemy_type")
			note.erase("portrait_path")
			var overrides: Dictionary = performance.get("note_bindings", {}).get(str(int(note["id"])), {})
			overrides.erase("enemy_type")
			overrides.erase("portrait_path")
	var errors := ChartReader.validate(data)
	if not errors.is_empty():
		status.text = str(errors)
		return
	_commit(data)

func _open_route() -> void:
	route_editor.selected = -1
	route_editor.canvas.divisor = timeline.divisor
	route_editor.show()
	route_editor.refresh(document.data, true, _is_dirty())
	route_editor.set_cursor(position_ms.value)
	route_editor.canvas.fit()

func _route_seek(ms: float) -> void:
	position_ms.set_value_no_signal(ms)
	_seek()
