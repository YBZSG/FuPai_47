extends CanvasLayer

signal scene_revealed

const MAIN_MENU := "res://scenes/menu/MainMenu.tscn"
const RESOURCE_PORTION := .76

@onready var standby_music: AudioStreamPlayer = $StandbyMusic
@onready var _practice: Node2D = $Paper/Center/Practice
@onready var _landscape: TextureRect = $Paper/Landscape
@onready var _status: Label = %Status
@onready var _progress: ProgressBar = %Progress
@onready var _retry: Button = %Retry

var _path := ""
var _landscape_path := ""
var _cover: Texture2D
var _loading := false
var _installing := false
var _pending_setup := 0


func _ready() -> void:
	_cover = ValleyArt.landscape(0)
	_retry.pressed.connect(func() -> void: open(_path, _landscape_path))


func play_standby() -> void:
	if standby_music.stream_paused:
		standby_music.stream_paused = false
	elif not standby_music.playing:
		standby_music.play()


func open(path: String, landscape_path: String = "") -> void:
	if _loading:
		return
	_loading = true
	_path = path
	_landscape_path = landscape_path
	Conductor.stop_song()
	play_standby()
	get_tree().current_scene.process_mode = Node.PROCESS_MODE_DISABLED
	_landscape.texture = _cover if landscape_path.is_empty() else null
	_landscape.flip_h = landscape_path.is_empty()
	_status.text = "加载中"
	_progress.value = 0.0
	_retry.hide()
	show()
	_practice.show()
	_load_scene.call_deferred()


func begin_scene_setup() -> bool:
	if not _installing:
		return false
	_pending_setup += 1
	return true


func update_setup_progress(fraction: float) -> void:
	_progress.value = maxf(_progress.value, lerpf(RESOURCE_PORTION, 1.0, fraction))


func finish_scene_setup() -> void:
	_pending_setup -= 1


func _load_scene() -> void:
	var tree := get_tree()
	await tree.process_frame
	var error := ResourceLoader.load_threaded_request(_path, "PackedScene")
	if error != OK:
		_failed(error_string(error))
		return
	var loading_landscape := not _landscape_path.is_empty()
	if loading_landscape and ResourceLoader.load_threaded_request(_landscape_path, "Texture2D") != OK:
		_show_cover_after_landscape_error()
		loading_landscape = false
	var progress: Array = []
	var status := ResourceLoader.load_threaded_get_status(_path, progress)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS or loading_landscape:
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_progress.value = maxf(_progress.value, float(progress[0]) * RESOURCE_PORTION)
		if loading_landscape:
			var landscape_status := ResourceLoader.load_threaded_get_status(_landscape_path)
			if landscape_status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_landscape.texture = ResourceLoader.load_threaded_get(_landscape_path) as Texture2D
				if _landscape.texture == null:
					_show_cover_after_landscape_error()
				loading_landscape = false
		await tree.process_frame
		status = ResourceLoader.load_threaded_get_status(_path, progress)
	var scene := ResourceLoader.load_threaded_get(_path) as PackedScene
	if scene == null:
		_failed("无法取得 PackedScene（状态 %d）" % status)
		return
	_progress.value = RESOURCE_PORTION
	await tree.process_frame
	_installing = true
	error = tree.change_scene_to_packed(scene)
	if error != OK:
		_failed(error_string(error))
		return
	await tree.scene_changed
	while _pending_setup > 0:
		await tree.process_frame
	_progress.value = 1.0
	await tree.process_frame
	_installing = false
	_loading = false
	_practice.hide()
	hide()
	if _path != MAIN_MENU: standby_music.stop()
	scene_revealed.emit()


func _show_cover_after_landscape_error() -> void:
	push_warning("加载页背景无法读取：%s" % _landscape_path)
	_landscape.texture = _cover
	_landscape.flip_h = true


func _failed(reason: String) -> void:
	push_error("场景加载失败 %s：%s" % [_path, reason])
	_installing = false
	_loading = false
	_status.text = "加载失败"
	_practice.hide()
	_retry.show()
	_retry.grab_focus()
