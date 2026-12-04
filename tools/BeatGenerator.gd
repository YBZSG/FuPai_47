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


static func create_demo_track_during_load(tree: SceneTree, bpm: float, total_measures: int) -> AudioStreamWAV:
	var track: Array[AudioStreamWAV] = [null]
	var task := WorkerThreadPool.add_task(func() -> void:
		track[0] = create_demo_track(bpm, total_measures))
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return track[0]


static func create_sfx_hit(is_perfect: bool) -> AudioStreamWAV:
	var duration: float = 0.135 if is_perfect else 0.105
	var count: int = int(duration * float(SAMPLE_RATE))
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(count)
	var freq: float = 784.0 if is_perfect else 587.33
	_mix_woodblock(buffer, 0, freq, duration, 0.49 if is_perfect else 0.42)
	if is_perfect:
		# Crisp jade/bamboo harmonic shimmer for instant Perfect vs Good ear distinction.
		_mix_drum(buffer, 0, 156.0, 72.0, 0.081, 0.23)
		_mix_pluck(buffer, 0, 1174.66, 0.098, 0.23)
		_mix_brush(buffer, 0, 0.024, 0.11, 41)
	else:
		_mix_drum(buffer, 0, 195.0, 98.0, 0.065, 0.14)
	return _float_buffer_to_wav(buffer)


static func create_sfx_parry() -> AudioStreamWAV:
	var duration: float = 0.28
	var count: int = int(duration * float(SAMPLE_RATE))
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(count)
	_mix_blade(buffer, 0, 1318.5, duration, 0.44)
	_mix_gong(buffer, 0, 1046.5, duration * 0.92, 0.34)
	_mix_woodblock(buffer, 0, 1760.0, 0.048, 0.26)
	return _float_buffer_to_wav(buffer)


static func create_sfx_duel() -> AudioStreamWAV:
	var buffer := PackedFloat32Array()
	buffer.resize(int(.28 * SAMPLE_RATE))
	_mix_drum(buffer, 0, 152.0, 68.0, .125, .44)
	_mix_blade(buffer, 0, 1568.0, .24, .34)
	_mix_gong(buffer, 0, 1174.66, .22, .18)
	_mix_woodblock(buffer, 0, 2200.0, .024, .20)
	return _float_buffer_to_wav(buffer)

static func create_sfx_miss() -> AudioStreamWAV:
	var duration: float = 0.20
	var count: int = int(duration * float(SAMPLE_RATE))
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(count)
	# Muted low thud + brief dry brush scrape (clear miss cue without ear fatigue).
	_mix_drum(buffer, 0, 96.0, 38.0, duration, 0.50)
	_mix_woodblock(buffer, int(0.008 * float(SAMPLE_RATE)), 235.0, 0.065, 0.18)
	_mix_brush(buffer, 0, 0.055, 0.14, 97)
	return _float_buffer_to_wav(buffer)


static func create_sfx_fever() -> AudioStreamWAV:
	var duration: float = 0.78
	var count: int = int(duration * float(SAMPLE_RATE))
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(count)
	# Rising D-pentatonic guzheng arpeggio sweep + war-gong bloom + ink-wind whoosh.
	_mix_brush(buffer, 0, 0.18, 0.16, 131)
	_mix_drum(buffer, 0, 146.8, 55.0, 0.24, 0.36)
	_mix_gong(buffer, 0, 293.66, duration, 0.42)
	_mix_pluck(buffer, 0, 587.33, 0.48, 0.28)
	_mix_pluck(buffer, int(0.055 * float(SAMPLE_RATE)), 659.25, 0.44, 0.24)
	_mix_pluck(buffer, int(0.110 * float(SAMPLE_RATE)), 880.0, 0.48, 0.26)
	_mix_pluck(buffer, int(0.165 * float(SAMPLE_RATE)), 1174.66, 0.52, 0.24)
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
	buf.resize(int(SAMPLE_RATE * .32))
	if kind == "seal":
		# Weighted stone-seal stamp + warm jade resonance.
		_mix_drum(buf, 0, 158.0, 78.0, .115, .38)
		_mix_woodblock(buf, 0, 420.0, .042, .16)
		_mix_pluck(buf, int(.006 * SAMPLE_RATE), 587.33, .24, .18)
	else:
		# Delicate Xuan-paper brush rustle + soft bamboo click.
		_mix_brush(buf, 0, .055, .13, 19)
		_mix_woodblock(buf, 0, 610.0, .050, .24)
		_mix_pluck(buf, int(.018 * SAMPLE_RATE), 880.0, .18, .12)
	return _float_buffer_to_wav(buf)

static func create_valley_percussion(voice: String) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.34 * SAMPLE_RATE))
	match voice:
		"bamboo":
			_mix_woodblock(buf, 0, 620.0, 0.092, 0.48)
			_mix_woodblock(buf, 0, 1410.0, 0.036, 0.22)
		"skin":
			_mix_drum(buf, 0, 162.0, 72.0, 0.27, 0.66)
			_mix_woodblock(buf, 0, 490.0, 0.034, 0.14)
		"stone":
			_mix_woodblock(buf, 0, 488.0, 0.072, 0.32)
			_mix_pluck(buf, 0, 880.0, 0.19, 0.32)
		"bronze":
			_mix_blade(buf, 0, 1180.0, 0.20, 0.26)
			_mix_gong(buf, 0, 880.0, 0.22, 0.44)
			_mix_woodblock(buf, 0, 1760.0, 0.028, 0.15)
		"rim":
			_mix_woodblock(buf, 0, 442.0, 0.068, 0.46)
			_mix_drum(buf, 0, 224.0, 112.0, 0.105, 0.28)
	return _float_buffer_to_wav(buf)


static func _noise_at(sample_idx: int, seed_val: int) -> float:
	# Deterministic integer hash noise in [-1.0, 1.0] (zero unseeded RNG).
	var h: int = (sample_idx * 374761393 + seed_val * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = h ^ (h >> 16)
	return float(h & 0x7fff) / 16383.5 - 1.0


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
	var phase_m2: float = 0.0
	var phase_m3: float = 0.0
	var prev_noise: float = 0.0
	for i in range(count):
		var idx: int = start_sample + i
		if idx >= buf_len:
			break
		var t: float = float(i) / float(SAMPLE_RATE)
		var progress: float = t / maxf(duration, 0.001)
		# Exponential tension recoil: fast initial pitch drop settling into body resonance.
		var freq: float = end_freq + (start_freq - end_freq) * exp(-t * 28.0)
		var dphase: float = TAU * freq / float(SAMPLE_RATE)
		phase += dphase
		phase_m2 += dphase * 1.59
		phase_m3 += dphase * 2.14
		var env1: float = exp(-progress * 5.8)
		var env2: float = exp(-progress * 11.5)
		var env3: float = exp(-progress * 17.0)
		var attack: float = minf(t / 0.0025, 1.0)
		var raw_n: float = _noise_at(i, 17)
		var slap_n: float = (raw_n - prev_noise * 0.45) * exp(-t * 185.0) * 0.24
		prev_noise = raw_n
		var click: float = sin(TAU * 460.0 * t) * exp(-t * 110.0) * 0.22
		var body: float = sin(phase) * env1 * 0.78 + sin(phase_m2) * env2 * 0.16 + sin(phase_m3) * env3 * 0.08
		buffer[idx] += (body + click + slap_n) * attack * amp


static func _mix_woodblock(
	buffer: PackedFloat32Array,
	start_sample: int,
	freq: float,
	duration: float,
	amp: float
) -> void:
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf_len: int = buffer.size()
	var prev_n: float = 0.0
	for i in range(count):
		var idx: int = start_sample + i
		if idx >= buf_len:
			break
		var t: float = float(i) / float(SAMPLE_RATE)
		var attack: float = minf(t / 0.0012, 1.0)
		var env1: float = exp(-t / maxf(duration * 0.26, 0.003))
		var env2: float = exp(-t / maxf(duration * 0.14, 0.002))
		var env3: float = exp(-t / maxf(duration * 0.07, 0.0015))
		var raw_n: float = _noise_at(i, 53)
		var mallet: float = (raw_n - prev_n * 0.72) * exp(-t * 420.0) * 0.26
		prev_n = raw_n
		var sample_val: float = (
			sin(TAU * freq * t) * 0.68 * env1
			+ sin(TAU * freq * 2.58 * t) * 0.22 * env2
			+ sin(TAU * freq * 4.12 * t) * 0.10 * env3
			+ mallet
		)
		buffer[idx] += sample_val * attack * amp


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
		var env: float = exp(-t / maxf(duration * 0.44, 0.01))
		var hi_env: float = exp(-t / maxf(duration * 0.22, 0.006))
		var attack: float = minf(t / 0.005, 1.0)
		# Subtle metallic pitch bloom + inharmonic shimmer beating.
		var bloom: float = 1.0 + 0.006 * exp(-t * 14.0)
		var f: float = base_freq * bloom
		var strike: float = _noise_at(i, 79) * exp(-t * 260.0) * 0.18
		var tone: float = (
			sin(TAU * f * t) * 0.42 * env
			+ sin(TAU * f * 1.49 * t) * 0.24 * env
			+ sin(TAU * f * 2.13 * t) * 0.16 * hi_env
			+ sin(TAU * f * 2.87 * t) * 0.10 * hi_env
			+ sin(TAU * (f * 3.64 + 4.5) * t) * 0.08 * hi_env
			+ strike
		)
		buffer[idx] += tone * attack * amp


static func _mix_blade(
	buffer: PackedFloat32Array,
	start_sample: int,
	base_freq: float,
	duration: float,
	amp: float
) -> void:
	# Crisp steel-on-steel clash: high-pass metallic impact + shimmering harmonic ring.
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf_len: int = buffer.size()
	var prev_n: float = 0.0
	for i in range(count):
		var idx: int = start_sample + i
		if idx >= buf_len:
			break
		var t: float = float(i) / float(SAMPLE_RATE)
		var attack: float = minf(t / 0.001, 1.0)
		var ring_env: float = exp(-t / maxf(duration * 0.34, 0.008))
		var shimmer_env: float = exp(-t / maxf(duration * 0.16, 0.004))
		var raw_n: float = _noise_at(i, 113)
		var spark: float = (raw_n - prev_n * 0.85) * exp(-t * 240.0) * 0.35
		prev_n = raw_n
		var steel: float = (
			sin(TAU * base_freq * t) * 0.38 * ring_env
			+ sin(TAU * (base_freq * 1.503) * t) * 0.26 * ring_env
			+ sin(TAU * (base_freq * 2.317) * t) * 0.20 * shimmer_env
			+ sin(TAU * (base_freq * 3.41) * t) * 0.12 * shimmer_env
			+ spark
		)
		buffer[idx] += steel * attack * amp


static func _mix_brush(
	buffer: PackedFloat32Array,
	start_sample: int,
	duration: float,
	amp: float,
	seed_val: int = 31
) -> void:
	# Filtered ink-brush / Xuan-paper air transient.
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf_len: int = buffer.size()
	var lp: float = 0.0
	var prev_lp: float = 0.0
	for i in range(count):
		var idx: int = start_sample + i
		if idx >= buf_len:
			break
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / maxf(duration, 0.001)
		var env: float = sin(PI * clampf(u, 0.0, 1.0)) * exp(-u * 1.8)
		var n: float = _noise_at(i, seed_val)
		lp = lp * 0.62 + n * 0.38
		var bp: float = lp - prev_lp * 0.78
		prev_lp = lp
		buffer[idx] += bp * env * amp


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
		var attack: float = minf(t / 0.002, 1.0)
		# Natural silk-string damping: higher harmonics decay faster than fundamental.
		var e1: float = exp(-t / maxf(duration * 0.38, 0.008))
		var e2: float = exp(-t / maxf(duration * 0.24, 0.005))
		var e3: float = exp(-t / maxf(duration * 0.14, 0.003))
		var e4: float = exp(-t / maxf(duration * 0.08, 0.002))
		var vib: float = 1.0 + 0.0018 * sin(TAU * 5.6 * t) * minf(t * 8.0, 1.0)
		var f: float = freq * vib
		var plectrum: float = _noise_at(i, 67) * exp(-t * 520.0) * 0.14
		var tone: float = (
			sin(TAU * f * t) * 0.56 * e1
			+ sin(TAU * f * 2.0 * t) * 0.24 * e2
			+ sin(TAU * f * 3.0 * t) * 0.12 * e3
			+ sin(TAU * f * 4.0 * t) * 0.06 * e4
			+ plectrum
		)
		buffer[idx] += tone * attack * amp


static func _float_buffer_to_wav(buffer: PackedFloat32Array) -> AudioStreamWAV:
	var sample_count: int = buffer.size()
	var fade_samples: int = mini(int(0.002 * float(SAMPLE_RATE)), sample_count)
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(sample_count * 2)
	var inv_norm: float = 1.0 / tanh(1.15)
	for i in range(sample_count):
		var x: float = buffer[i]
		# Anti-click micro fade-out at buffer end.
		var remain: int = sample_count - 1 - i
		if remain < fade_samples and fade_samples > 0:
			x *= float(remain) / float(fade_samples)
		# Warm tanh soft-clipper instead of harsh hard clipping.
		var shaped: float = clampf(tanh(x * 1.15) * inv_norm, -0.96, 0.96)
		var int_val: int = int(round(shaped * 32767.0))
		pcm.encode_s16(i * 2, int_val)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	return wav
