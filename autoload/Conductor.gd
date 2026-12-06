extends Node

## 全局音频时钟单例（严格 Audio-Driven）
## 所有音符淡入、显现、判定与推进均严格绑定 song_time_ms。

signal beat_changed(beat_index: int, beat_in_measure: int)
signal measure_changed(measure_index: int)
signal song_finished()
signal loop_wrapped()
signal section_changed(index: int, chapter: int)

var bpm: float = 120.0
var beat_grid := ChartBeatGrid.new(120.)
var beats_per_measure: int = 4
var audio_offset_ms: float = 0.0
var song_time_ms: float = 0.0
var song_length_ms: float = 0.0
var is_playing: bool = false
var is_paused: bool = false
var current_beat: int = -1
var current_measure: int = -1

var _audio_player: AudioStreamPlayer = null
var speed: float = 1.0
var looping: bool = false
var _transport_start_usec := 0
var _seek_floor: float = 0.0
var _paused_time_ms: float = 0.0
var _endless: EndlessScore
var _section_index := 0
var _elapsed_ms := 0.
var _beat_pulse := 0.0


func _ready() -> void:
	_audio_player = AudioStreamPlayer.new()
	_audio_player.name = "MusicPlayer"
	_audio_player.bus = &"Master"
	add_child(_audio_player)
	_audio_player.finished.connect(_on_audio_finished)


func play_stream(stream: AudioStream, new_bpm: float, offset_ms: float = 0.0, start_ms: float = 0.0, rate: float = 1.0, loop: bool = false, downbeats := PackedFloat64Array()) -> void:
	_endless=null
	bpm = maxf(new_bpm, 1.0)
	beat_grid = ChartBeatGrid.new(bpm, downbeats)
	audio_offset_ms = offset_ms
	song_time_ms = 0.0
	_paused_time_ms = 0.0
	current_beat = -1
	current_measure = -1
	is_paused = false
	song_length_ms = stream.get_length() * 1000.0 if stream != null else 0.0
	_audio_player.stream = stream
	_audio_player.stream_paused = false
	speed = rate
	looping = loop
	_audio_player.pitch_scale = speed
	_seek_floor = start_ms
	song_time_ms = start_ms
	_transport_start_usec = Time.get_ticks_usec()
	_audio_player.play(start_ms / 1000.0)
	is_playing = true

func play_endless(score: EndlessScore,offset_ms: float) -> void:
	play_stream(score.stream,EndlessScore.BPM,offset_ms)
	_endless=score
	_elapsed_ms=0.
	_section_index=-1
	song_time_ms=0.
	score.attach(_audio_player.get_stream_playback() as AudioStreamGeneratorPlayback)


func seek_to(ms: float) -> void:
	song_time_ms = ms
	_seek_floor = ms
	current_beat = -1
	current_measure = -1
	_transport_start_usec = Time.get_ticks_usec()
	_audio_player.play(ms / 1000.0)
	is_playing = true
	is_paused = false
	_audio_player.stream_paused = false

func stop_song() -> void:
	is_playing = false
	is_paused = false
	_audio_player.stop()
	_endless=null
	_beat_pulse = 0.0
	RenderingServer.global_shader_parameter_set(&"beat_pulse", 0.0)


func set_paused(paused: bool) -> void:
	if not is_playing:
		return
	if is_paused == paused:
		return
	is_paused = paused
	if paused:
		_paused_time_ms = song_time_ms
		_audio_player.stream_paused = true
	else:
		_transport_start_usec=Time.get_ticks_usec()
		_audio_player.stream_paused = false


func get_ms_per_beat() -> float:
	var beat := floorf(beat_grid.beat_at(song_time_ms))
	return beat_grid.time_at(beat+1.) - beat_grid.time_at(beat)


func get_beat_progress() -> float:
	return fposmod(beat_grid.beat_at(song_time_ms), 1.0)


func playback_time_ms() -> float:
	# 第一块声音提交前，上次混音可能属于加载界面或跳转前的曲段。
	var since_start := (Time.get_ticks_usec()-_transport_start_usec)*.000001
	var interpolation := minf(AudioServer.get_time_since_last_mix(),since_start)
	return (
		_audio_player.get_playback_position()
		+ (interpolation - AudioServer.get_output_latency()) * speed
	) * 1000.0 + audio_offset_ms


func input_time_ms() -> float:
	# Sample at event delivery, rather than borrowing the previous render frame.
	# Manual clock/replay and paused transports intentionally keep their exact time.
	if not is_processing() or not is_playing or is_paused or not _audio_player.playing:
		return song_time_ms
	if _endless:
		var elapsed := _endless.heard_ms() + minf(AudioServer.get_time_since_last_mix(), (Time.get_ticks_usec()-_transport_start_usec)*.000001)*1000. + audio_offset_ms
		var local_ms := fmod(elapsed, EndlessScore.LENGTH_MS)
		# The section owner changes on the process tick, not inside an input callback.
		return maxf(song_time_ms, local_ms) if floori(elapsed/EndlessScore.LENGTH_MS) == _section_index else song_time_ms
	var sampled := maxf(song_time_ms, maxf(_seek_floor, playback_time_ms()))
	return minf(sampled, song_length_ms + audio_offset_ms) if song_length_ms > 0 else sampled


func _process(delta: float) -> void:
	if not is_playing or is_paused or not _audio_player.playing:
		if _beat_pulse > 0.001:
			_beat_pulse = maxf(0.0, _beat_pulse - delta * 4.0)
			RenderingServer.global_shader_parameter_set(&"beat_pulse", _beat_pulse)
		return

	# 架构铁律：严格使用音频硬件时钟计算当前精准乐曲时间（ms）
	if _endless:
		var interpolation := minf(AudioServer.get_time_since_last_mix(),(Time.get_ticks_usec()-_transport_start_usec)*.000001)
		_elapsed_ms=maxf(_elapsed_ms,_endless.heard_ms()+(interpolation-AudioServer.get_output_latency())*1000.+audio_offset_ms)
		var index := floori(_elapsed_ms / EndlessScore.LENGTH_MS)
		song_time_ms = fmod(_elapsed_ms, EndlessScore.LENGTH_MS)
		if index!=_section_index:
			_section_index=index
			current_beat=-1
			current_measure=-1
			section_changed.emit(index,GameManager.chapter)
	else:
		var raw_time_ms := playback_time_ms()
		if looping and song_time_ms > song_length_ms - 1000.0 and raw_time_ms < 1000.0:
			song_time_ms = 0.0
			_seek_floor = 0.0
			current_beat = -1
			loop_wrapped.emit()
		song_time_ms = maxf(song_time_ms, maxf(_seek_floor, raw_time_ms))

	var beat_progress: float = get_beat_progress()
	# Asymmetric impact envelope: instantaneous drum pulse on the beat, smooth organic decay.
	_beat_pulse = exp(-beat_progress * 5.4)
	RenderingServer.global_shader_parameter_set(&"beat_pulse", _beat_pulse)

	var beat_idx := floori(beat_grid.beat_at(song_time_ms))
	if beat_idx != current_beat and beat_idx >= 0:
		current_beat = beat_idx
		var beat_in_measure: int = beat_idx % beats_per_measure
		beat_changed.emit(current_beat, beat_in_measure)
		var measure_idx: int = int(beat_idx / beats_per_measure)
		if measure_idx != current_measure:
			current_measure = measure_idx
			measure_changed.emit(current_measure)


func _on_audio_finished() -> void:
	if is_playing and not is_paused:
		is_playing = false
		song_finished.emit()
