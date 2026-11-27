class_name BeatGenerator
extends RefCounted

## M1 阶段程序化音频生成器
## 内存中动态合成 120 BPM 四拍中国战鼓鼓点（突出「咚、咚、空、咚」母题）与打击音效。

const SAMPLE_RATE: int = 44100


static func create_demo_track(bpm: float = 120.0, total_measures: int = 18) -> AudioStreamWAV:
	var sec_per_beat: float = 60.0 / maxf(bpm, 1.0)
	var total_beats: int = total_measures * 4
	var total_duration: float = float(total_beats) * sec_per_beat + 1.0
	var total_samples: int = int(total_duration * float(SAMPLE_RATE))

	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(total_samples)

	# 五声音阶频率 (D 商调式：D4, E4, G4, A4, B4, D5)
	var pentatonic: Array[float] = [293.66, 329.63, 392.00, 440.00, 493.88, 587.33]

	for measure in range(total_measures):
		for beat in range(4):
			var beat_index: int = measure * 4 + beat
			var start_sample: int = int(float(beat_index) * sec_per_beat * float(SAMPLE_RATE))

			# 核心四拍舞步：「咚、咚、空、咚」
			if beat == 0:
				# 第1拍：重咚（低频战鼓 + 轻微铜锣共鸣）
				_mix_drum(buffer, start_sample, 138.0, 52.0, 0.28, 0.72)
				if measure % 4 == 0:
					_mix_gong(buffer, start_sample, 220.0, 0.85, 0.14)
				var note_freq: float = pentatonic[measure % pentatonic.size()]
				_mix_pluck(buffer, start_sample, note_freq, 0.35, 0.14)
			elif beat == 1:
				# 第2拍：中咚（干脆腰鼓）
				_mix_drum(buffer, start_sample, 165.0, 68.0, 0.22, 0.56)
			elif beat == 2:
				# 第3拍：空（极轻竹梆定位，保留呼吸留白）
				_mix_woodblock(buffer, start_sample, 860.0, 0.045, 0.13)
			else:
				# 第4拍：紧咚（收拍推进感）
				_mix_drum(buffer, start_sample, 152.0, 60.0, 0.20, 0.62)
				var accent_freq: float = pentatonic[(measure + 2) % pentatonic.size()]
				_mix_pluck(buffer, start_sample, accent_freq, 0.22, 0.10)

			# 轻柔八分音符竹板律动（后半拍）
			var half_sample: int = start_sample + int(0.5 * sec_per_beat * float(SAMPLE_RATE))
			if beat == 1 or beat == 3:
				_mix_woodblock(buffer, half_sample, 1180.0, 0.03, 0.08)

	return _float_buffer_to_wav(buffer)


static func create_sfx_hit(is_perfect: bool) -> AudioStreamWAV:
	var duration: float = 0.14 if is_perfect else 0.11
	var count: int = int(duration * float(SAMPLE_RATE))
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(count)
	var freq: float = 784.0 if is_perfect else 587.33
	_mix_woodblock(buffer, 0, freq, duration, 0.55 if is_perfect else 0.42)
	if is_perfect:
		_mix_pluck(buffer, 0, 1174.66, 0.12, 0.28)
	return _float_buffer_to_wav(buffer)


static func create_sfx_parry() -> AudioStreamWAV:
	var duration: float = 0.22
	var count: int = int(duration * float(SAMPLE_RATE))
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(count)
	_mix_gong(buffer, 0, 1046.5, duration, 0.45)
	_mix_woodblock(buffer, 0, 1680.0, 0.06, 0.35)
	return _float_buffer_to_wav(buffer)


static func create_sfx_duel() -> AudioStreamWAV:
	var buffer := PackedFloat32Array()
	buffer.resize(int(.24*SAMPLE_RATE))
	_mix_drum(buffer,0,146.8,73.4,.11,.43)
	_mix_gong(buffer,0,1468.,.21,.22)
	_mix_woodblock(buffer,0,2200.,.022,.24)
	return _float_buffer_to_wav(buffer)

static func create_sfx_miss() -> AudioStreamWAV:
	var duration: float = 0.18
	var count: int = int(duration * float(SAMPLE_RATE))
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(count)
	_mix_drum(buffer, 0, 95.0, 40.0, duration, 0.55)
	return _float_buffer_to_wav(buffer)


static func create_sfx_fever() -> AudioStreamWAV:
	var duration: float = 0.65
	var count: int = int(duration * float(SAMPLE_RATE))
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(count)
	_mix_gong(buffer, 0, 293.66, duration, 0.45)
	_mix_pluck(buffer, 0, 587.33, 0.45, 0.32)
	_mix_pluck(buffer, int(0.08 * float(SAMPLE_RATE)), 880.0, 0.45, 0.28)
	return _float_buffer_to_wav(buffer)

static func calibration_clicks() -> AudioStreamWAV:
	var buffer := PackedFloat32Array()
	buffer.resize(4*SAMPLE_RATE)
	for beat in range(8):
		_mix_woodblock(buffer,roundi(beat*.5*SAMPLE_RATE),820,.075,.74)
	var stream := _float_buffer_to_wav(buffer)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = buffer.size()
	return stream

static func create_ui_sound(kind: String) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(SAMPLE_RATE*.30))
	if kind == "seal":
		_mix_drum(buf,0,151,82,.105,.38)
		_mix_pluck(buf,0,587.33,.22,.18)
	else:
		_mix_woodblock(buf,0,570,.052,.26)
		_mix_pluck(buf,int(.019*SAMPLE_RATE),880,.17,.11)
	return _float_buffer_to_wav(buf)

static func create_valley_percussion(voice: String) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.31*SAMPLE_RATE))
	match voice:
		"bamboo":
			_mix_woodblock(buf,0,620.0,0.088,0.48)
			_mix_woodblock(buf,0,1410.0,0.034,0.24)
		"skin":
			_mix_drum(buf,0,159.0,73.4,0.25,0.68)
			_mix_woodblock(buf,0,490.0,0.036,0.15)
		"stone":
			_mix_woodblock(buf,0,488.0,0.075,0.34)
			_mix_pluck(buf,0,880.0,0.16,0.31)
		"bronze":
			_mix_gong(buf,0,880.0,0.19,0.51)
			_mix_woodblock(buf,0,1760.0,0.03,0.17)
		"rim":
			_mix_woodblock(buf,0,432.0,0.068,0.47)
			_mix_drum(buf,0,220.0,110.0,0.105,0.31)
	return _float_buffer_to_wav(buf)


static func _mix_drum(
	buffer: PackedFloat32Array,
	start_sample: int,
	start_freq: float,
	end_freq: float,
	duration: float,
	amp: float
) -> void:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf_len: int = buffer.size()
	var phase: float = 0.0
	for i in range(count):
		var idx: int = start_sample + i
		if idx >= buf_len:
			break
		var t: float = float(i) / float(SAMPLE_RATE)
		var progress: float = t / duration
		var freq: float = lerpf(start_freq, end_freq, minf(progress * 3.2, 1.0))
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = exp(-progress * 6.5)
		var attack: float = minf(t / 0.004, 1.0)
		var click: float = sin(TAU * 420.0 * t) * exp(-t * 95.0) * 0.28
		buffer[idx] += (sin(phase) * env + click) * attack * amp


static func _mix_woodblock(
	buffer: PackedFloat32Array,
	start_sample: int,
	freq: float,
	duration: float,
	amp: float
) -> void:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf_len: int = buffer.size()
	for i in range(count):
		var idx: int = start_sample + i
		if idx >= buf_len:
			break
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t / (duration * 0.28))
		var sample_val: float = (
			sin(TAU * freq * t) * 0.75
			+ sin(TAU * freq * 2.71 * t) * 0.25
		)
		buffer[idx] += sample_val * env * amp


static func _mix_gong(
	buffer: PackedFloat32Array,
	start_sample: int,
	base_freq: float,
	duration: float,
	amp: float
) -> void:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf_len: int = buffer.size()
	for i in range(count):
		var idx: int = start_sample + i
		if idx >= buf_len:
			break
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t / (duration * 0.42))
		var attack: float = minf(t / 0.006, 1.0)
		var tone: float = (
			sin(TAU * base_freq * t) * 0.5
			+ sin(TAU * base_freq * 1.49 * t) * 0.3
			+ sin(TAU * base_freq * 2.13 * t) * 0.2
		)
		buffer[idx] += tone * env * attack * amp


static func _mix_pluck(
	buffer: PackedFloat32Array,
	start_sample: int,
	freq: float,
	duration: float,
	amp: float
) -> void:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf_len: int = buffer.size()
	for i in range(count):
		var idx: int = start_sample + i
		if idx >= buf_len:
			break
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t / (duration * 0.35))
		var attack: float = minf(t / 0.003, 1.0)
		var tone: float = (
			sin(TAU * freq * t) * 0.65
			+ sin(TAU * freq * 2.0 * t) * 0.25
			+ sin(TAU * freq * 3.0 * t) * 0.10
		)
		buffer[idx] += tone * env * attack * amp


static func _float_buffer_to_wav(buffer: PackedFloat32Array) -> AudioStreamWAV:
	var sample_count: int = buffer.size()
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(sample_count * 2)
	for i in range(sample_count):
		var clamped: float = clampf(buffer[i], -0.95, 0.95)
		var int_val: int = int(round(clamped * 32767.0))
		pcm.encode_s16(i * 2, int_val)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	return wav
