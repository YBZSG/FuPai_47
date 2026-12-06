extends Control

const GAME_STAGE := preload("res://scenes/gameplay/GameStage.tscn")
var stage: GameStage
var stage_document: ChartDocument
var stage_refresh := Timer.new()
var chapter_index := -1
var picker := CenterContainer.new()
var picker_status := Label.new()
var music_dialog := FileDialog.new()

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
	var layer := CanvasLayer.new()
	layer.layer = 24
	add_child(layer)
	var interface := Control.new()
	interface.theme = theme
	interface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(interface)
	interface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color("ebe5d8")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	interface.add_child(background)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var root := VBoxContainer.new()
	interface.add_child(root)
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
	_button(bar,"选择音乐",_browse_music)
	_button(bar,"打开本关谱面",func() -> void: _guard(_browse_open))
	path_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_field.editable = false
	path_field.placeholder_text = "谱面文件"
	bar.add_child(path_field)
	_button(bar,"保存并应用",_save,"Ctrl + S")
	_button(bar,"导出 JSON",_browse_save)
	_button(bar,"撤销",_undo,"Ctrl + Z")
	_button(bar,"重做",_redo,"Ctrl + Shift + Z / Ctrl + Y")
	_button(bar,"路径编排",_open_route)
	_button(bar,"游玩测试",_preview)
	_button(bar,"返回",func() -> void: _guard(_home))
	var tools := HBoxContainer.new()
	root.add_child(tools)
	_button(tools,"播放 / 暂停",_toggle_audio,"Space")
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
	help.text = "空拍放音符 · 拖音符改拍 · 中键横移 · F 聚焦 · ←/→ 步进 · Esc 取消"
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
	_button(properties,"删除选中",_delete,"Delete")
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
	interface.add_child(route_editor)
	route_editor.hide()
	stage_refresh.one_shot = true
	stage_refresh.wait_time = 0.2
	stage_refresh.timeout.connect(_refresh_stage)
	add_child(stage_refresh)
	route_editor.visibility_changed.connect(func() -> void:
		var showing := route_editor.visible
		root.visible = not showing and document != null
		background.visible = not showing
		if is_instance_valid(stage):
			if not showing: route_editor.canvas.show_scene(false)
			stage.visible = showing
			stage.hud.visible = showing and not route_editor.canvas.overview
		if showing:
			route_editor.canvas.grab_focus.call_deferred()
			_queue_stage_refresh()
		elif document != null:
			timeline.grab_focus.call_deferred())
	route_editor.open_requested.connect(func() -> void: _guard(_browse_open))
	route_editor.export_requested.connect(_browse_save)
	route_editor.music_requested.connect(_browse_music)
	route_editor.note_requested.connect(_place)
	add_child(music_dialog)
	music_dialog.access = FileDialog.ACCESS_FILESYSTEM
	music_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	music_dialog.filters = PackedStringArray(["*.ogg, *.mp3, *.wav ; 音乐"])
	music_dialog.file_selected.connect(_set_music)
	route_editor.document_changed.connect(_commit)
	route_editor.playback_requested.connect(_toggle_audio)
	route_editor.playhead_changed.connect(_route_seek)
	route_editor.undo_requested.connect(_undo)
	route_editor.redo_requested.connect(_redo)
	_fill_chapters(route_editor.chapter_choice)
	route_editor.save_requested.connect(_save)
	route_editor.preview_requested.connect(_preview)
	route_editor.home_requested.connect(func() -> void: _guard(_home))
	_build_picker(interface)
	if GameManager.editor_session.is_empty():
		root.hide()
	else:
		var session := GameManager.editor_session
		picker.hide()
		GameManager.editor_session = {}
		path_field.text = session["path"]
		saved_document = session["saved_document"]
		history = session["history"]
		history_index = session["history_index"]
		document = history[history_index]
		chapter_index = Campaign.IDS.find(document.data["song_id"])
		root.show()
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
		route_editor.trial_start = session.get("trial_start", -1.0)
		route_editor.trial_end = session.get("trial_end", -1.0)
		if session["route"]: route_editor._update_trial()
		_route_seek(session["cursor"])
		if session["route"] and session.has("route_view"):
			var view: Dictionary = session["route_view"]
			route_editor.canvas.overview = view["overview"]
			route_editor.canvas.view_center = view["center"]
			route_editor.canvas.view_zoom = view["zoom"]
			route_editor.canvas.bridge_edit = view.get("bridge", false)
			route_editor.canvas.scene_view = view.get("scene", route_editor.canvas.bridge_edit)
			route_editor.canvas.bridge_note_id = view.get("note_id", -1)
			route_editor.canvas.bridge_step_ms = view.get("step_ms", -INF)
			route_editor.canvas.scene_zoom = view.get("scene_zoom", 1.0)
			route_editor.canvas.scene_pan = view.get("scene_pan", Vector2.ZERO)
			restore_route_view = true

func _build_picker(parent: Control) -> void:
	parent.add_child(picker)
	picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 360
	panel.add_theme_constant_override("separation", 10)
	picker.add_child(panel)
	var title := Label.new()
	title.text = "选择要编排的关卡"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(title)
	for index in Campaign.IDS.size():
		_button(panel, "第%d关　%s" % [index + 1, Campaign.TITLES[index]], _load_chapter.bind(index))
	_button(panel, "返回主菜单", _home)
	panel.add_child(picker_status)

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
	var path := Campaign.playable_path_for(index)
	var draft := "user://charts/%s.json" % Campaign.IDS[index]
	if path == Campaign.path_for(index) and FileAccess.file_exists(draft):
		if _load(draft, index): return
	_load(path, index)

func _load_original() -> void:
	_load(Campaign.path_for(chapter_index), chapter_index)

func _button(parent: Node, text: String, action: Callable, keys := "") -> void:
	var button := Button.new()
	button.text = text
	button.tooltip_text = keys
	button.pressed.connect(action)
	parent.add_child(button)

func _is_dirty() -> bool:
	return saved_document == null or document.data != saved_document.data

func _guard(action: Callable) -> void:
	if document and _is_dirty():
		pending_action = action
		confirm.popup_centered()
	else: action.call()

func _load(path: String, expected_chapter: int) -> bool:
	var result := ChartReader.read(path)
	if not result["errors"].is_empty():
		_feedback(str(result["errors"]))
		return false
	var loaded: ChartDocument = result["document"]
	if not Campaign.accepts_arrangement(loaded.data, expected_chapter):
		_feedback("请选择本关的谱面。")
		return false
	var first := document == null
	fit_loaded_chart = true
	restore_route_view = false
	route_editor.canvas.cancel_drag()
	chapter_index = expected_chapter
	_stop_audio()
	document = loaded
	if first:
		picker.hide()
		_open_route()
	route_editor.trial_start = -1.0
	route_editor.trial_end = -1.0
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
	return true

func _refresh() -> void:
	_sync_chapter()
	path_field.tooltip_text = ProjectSettings.globalize_path(path_field.text)
	position_ms.max_value = float(document.data["phrases"][-1]["end_ms"])
	timeline.selected = selected
	timeline.selected_event = is_event
	timeline.refresh(document.data)
	if route_editor.visible:
		route_editor.refresh(document.data, false, _is_dirty())
		_queue_stage_refresh()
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
	if not Campaign.accepts_arrangement(data, chapter_index):
		_feedback("谱面必须属于当前关卡。")
		return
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
	if not event and items[index].has("bridge_offset"):
		var bridge := route_editor.canvas.bridge_passage()
		if bridge == null or not bridge.bridge_position(ms, items[index]["bridge_offset"]).is_finite():
			_feedback("该拍点不能保留当前桥面偏移，请在可编辑桥段内改拍。")
			return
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
	var path := Campaign.arranged_path_for(chapter_index)
	var error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	if error != OK:
		_feedback("无法创建谱面目录 " + error_string(error))
		return
	_save_to(path, true)

func _save_to(path: String, apply_to_chapter := false) -> void:
	var target := ProjectSettings.globalize_path(path).simplify_path().to_lower()
	if not apply_to_chapter:
		for folder in ["res://data/charts", "user://charts", "user://chapter_charts"]:
			if target.begins_with(ProjectSettings.globalize_path(folder).simplify_path().to_lower() + "/"):
				_feedback("这里存放原谱或主线谱。请导出到其他目录；更新本机关卡请用「保存并应用」。")
				return
	elif FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) != ChartWriter.serialize(document):
		if not ChartReader.validate(document.data).is_empty():
			_feedback("谱面未通过校验，未替换本机谱。")
			return
		var copy := path + ".%d-%d.bak" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()]
		if DirAccess.copy_absolute(path, copy) != OK:
			_feedback("无法备份原有本机谱，取消应用。")
			return
	var result := ChartWriter.save(document, path)
	if not result["errors"].is_empty():
		_feedback(str(result["errors"]))
		return
	path_field.text = path
	saved_document = document
	_refresh()
	var caption := "已应用到第%d关　" % (chapter_index + 1) if apply_to_chapter else "已导出　"
	_feedback(caption + ProjectSettings.globalize_path(path))

func _feedback(words: String) -> void:
	status.text = words
	picker_status.text = words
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
	if file_dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE:
		_load(path, chapter_index)
	else:
		_save_to(path)

func _browse_music() -> void:
	music_dialog.popup_centered_ratio(0.75)

func _set_music(path: String) -> void:
	_stop_audio()
	var stream := ChartReader.load_recording(path)
	if stream == null:
		_feedback("无法加载所选音乐。")
		return
	if stream.get_length() * 1000.0 < float(document.data["phrases"][-1]["end_ms"]) - 2.0:
		_feedback("所选音乐短于本关谱面。")
		return
	var data := document.to_dict()
	var local_path := ProjectSettings.localize_path(path)
	data["audio_path"] = local_path
	_commit(data)
	_feedback("已更换本关音乐　" + path.get_file())

func _preview(start_ms := -1.0, end_ms := -1.0) -> void:
	var errors := ChartReader.validate(document.data)
	if not errors.is_empty():
		_feedback(str(errors))
		return
	var stage_script: Script = load("res://scenes/gameplay/GameStage.gd")
	if stage_script == null or not stage_script.can_instantiate():
		_feedback("正式关卡不可用，当前修改仍保留在编辑器。")
		return
	_stop_audio()
	GameManager.preview_chart(_trial_session(start_ms, end_ms))

func _trial_session(start_ms: float, end_ms: float) -> Dictionary:
	var cursor := timeline.cursor_ms
	return {
		"chart": document.to_dict(), "path": path_field.text, "saved_document": saved_document,
		"history": history, "history_index": history_index, "selected": selected, "is_event": is_event,
		"section": section.selected, "snap": snap.selected, "zoom": zoom.value, "scroll": scroller.scroll_horizontal,
		"route": route_editor.visible, "point": route_editor.selected, "range": route_editor.ranges.selected,
		"cursor": cursor, "trial_start": route_editor.trial_start, "trial_end": route_editor.trial_end,
		"route_view": {"overview": route_editor.canvas.overview, "center": route_editor.canvas.view_center, "zoom": route_editor.canvas.view_zoom,
			"scene": route_editor.canvas.scene_view, "bridge": route_editor.canvas.bridge_edit,
			"note_id": route_editor.canvas.bridge_note_id, "step_ms": route_editor.canvas.bridge_step_ms,
			"scene_zoom": route_editor.canvas.scene_zoom, "scene_pan": route_editor.canvas.scene_pan},
		"start_ms": start_ms if start_ms >= 0 else maxf(0., timeline.grid.time_at(timeline.grid.beat_at(cursor)-4.)),
		"end_ms": end_ms if end_ms >= 0 else INF
	}

func _home() -> void:
	_stop_audio()
	SceneLoader.open(SceneLoader.MAIN_MENU)

func _toggle_audio() -> void:
	if playing:
		_stop_audio()
		return
	var path := str(document.data["audio_path"])
	var stream := BeatGenerator.create_demo_track(120, 17) if path.begins_with("procedural:") else ChartReader.load_recording(path)
	if stream == null:
		_feedback("无法加载音频")
		return
	if position_ms.value >= position_ms.max_value: _route_seek(0.)
	Conductor.play_stream(stream, float(document.data["bpm"]), float(document.data.get("audio_offset_ms", 0)) + GameManager.audio_offset_ms, position_ms.value, 1., false, timeline.grid.bars)
	playing = true

func _seek() -> void:
	timeline.cursor_ms = position_ms.value
	timeline.queue_redraw()
	if playing: Conductor.seek_to(position_ms.value)
	if route_editor.visible:
		route_editor.set_cursor(timeline.cursor_ms)
		_seek_stage(timeline.cursor_ms, true, true)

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
		_seek_stage(timeline.cursor_ms, false, true)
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
	_seek_stage(position_ms.value, true)
	_queue_stage_refresh()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or document == null or picker.visible: return
	if confirm.visible or file_dialog.visible or music_dialog.visible: return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit or focused is SpinBox: return
	var key: Key = event.keycode
	if event.alt_pressed or event.meta_pressed: return
	if event.is_echo() and (event.ctrl_pressed or key not in [KEY_LEFT, KEY_RIGHT]): return
	if event.ctrl_pressed:
		if key == KEY_Z:
			if event.shift_pressed: _redo()
			else: _undo()
		elif key == KEY_Y and not event.shift_pressed: _redo()
		elif key == KEY_S and not event.shift_pressed: _save()
		else: return
	else:
		if event.shift_pressed: return
		match key:
			KEY_SPACE: _toggle_audio()
			KEY_LEFT, KEY_RIGHT: _shortcut_step(1 if key == KEY_RIGHT else -1)
			KEY_F, KEY_HOME: _shortcut_focus(key == KEY_HOME)
			KEY_DELETE:
				if route_editor.visible: route_editor.shortcut_delete()
				else: _delete()
			KEY_ESCAPE:
				if not _shortcut_cancel(): return
			_: return
	get_viewport().set_input_as_handled()

func _shortcut_step(direction: int) -> void:
	if route_editor.visible:
		route_editor.step_playhead(direction)
	else:
		var beat := timeline.grid.beat_at(timeline.cursor_ms)
		var tick := beat * timeline.divisor
		var next := floorf(tick + .00001) + 1.0 if direction > 0 else ceilf(tick - .00001) - 1.0
		_route_seek(timeline.snap_ms(timeline.grid.time_at(next / timeline.divisor)))
		_shortcut_focus(false, true)

func _shortcut_focus(reset: bool, playhead_only := false) -> void:
	if route_editor.visible:
		route_editor.shortcut_focus(reset)
		return
	if reset:
		scroller.scroll_horizontal = 0
		return
	var ms := timeline.cursor_ms
	var items: Array = document.data.get("performance", {}).get("events", []) if is_event else document.data["notes"]
	if not playhead_only and selected >= 0 and selected < items.size(): ms = float(items[selected]["time_ms"])
	var x := 110.0 + ms * timeline.pixels_per_second / 1000.0
	scroller.scroll_horizontal = maxi(0, roundi(x - scroller.size.x * .5))

func _shortcut_cancel() -> bool:
	if route_editor.visible:
		if route_editor.shortcut_cancel(): return true
	else:
		if timeline.shortcut_cancel(): return true
		if selected >= 0:
			selected = -1
			is_event = false
			_refresh()
			return true
	if not playing: return false
	_stop_audio()
	return true

func _route_seek(ms: float) -> void:
	position_ms.set_value_no_signal(ms)
	_seek()

func _queue_stage_refresh() -> void:
	if document != null and document != stage_document: stage_refresh.start()

var restore_route_view := false
var fit_loaded_chart := false

func _refresh_stage() -> void:
	if not route_editor.visible or document == stage_document: return
	var errors := ChartReader.validate(document.data)
	if not errors.is_empty():
		_feedback(str(errors))
		return
	var canvas := route_editor.canvas
	var fit: bool = fit_loaded_chart or stage_document == null or stage_document.data["song_id"] != document.data["song_id"]
	if is_instance_valid(stage):
		canvas.preview.remove_child(stage)
		stage.queue_free()
	var instance := GAME_STAGE.instantiate()
	stage = instance as GameStage
	if stage == null:
		instance.free()
		canvas.stage = null
		_feedback("正式关卡场景未能载入，无法预览。")
		return
	stage.editor_chart = document.to_dict()
	stage_document = document
	canvas.stage = stage
	canvas.preview.add_child(stage)
	if not stage.editor_view_ready: return
	if fit and not restore_route_view: canvas.fit_level()
	else: _seek_stage(position_ms.value, true)
	fit_loaded_chart = false
	restore_route_view = false

func _seek_stage(ms: float, snap_camera: bool, follow := false) -> void:
	route_editor.canvas.cursor_ms = ms
	route_editor.canvas.refresh_view(follow, snap_camera)
