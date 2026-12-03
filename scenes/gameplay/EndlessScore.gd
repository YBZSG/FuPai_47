class_name EndlessScore
extends RefCounted

## 《渡口留灯·舟行》先奏四小节引子，此后每船十六小节。换段交叠半秒原曲。

const INTRO_MS := 8000
const LENGTH_MS := 32000
const DEPART_MS := LENGTH_MS - 500
const TAIL_MS := 500
const PARTS := {
	"intro": preload("res://assets/audio/endless_intro.ogg"),
	"wave_a": preload("res://assets/audio/endless_wave_a.ogg"),
	"wave_b": preload("res://assets/audio/endless_wave_b.ogg"),
	"wave_c": preload("res://assets/audio/endless_wave_c.ogg"),
	"wave_d": preload("res://assets/audio/endless_wave_d.ogg"),
}

var clips: Dictionary = {}
var stream := AudioStreamGenerator.new()
var playback: AudioStreamGeneratorPlayback
var intro_frames: int
var frames_per_section: int
var tail_frames: int
var capacity: int
var submitted := 0
var rate := int(AudioServer.get_mix_rate())


func prepare() -> void:
	stream.mix_rate = rate
	stream.buffer_length = 0.65
	intro_frames = rate * INTRO_MS / 1000
	frames_per_section = rate * LENGTH_MS / 1000
	tail_frames = rate * TAIL_MS / 1000
	for part: String in PARTS:
		var music: AudioStream = PARTS[part]
		var reader := music.instantiate_playback()
		var body_frames := intro_frames if part == "intro" else frames_per_section
		reader.start()
		clips[part] = reader.mix_audio(1.0, body_frames + tail_frames)
		reader.stop()


static func boat_profile(boat_index: int) -> Dictionary:
	if boat_index <= 1:
		return {
			"wave_id": "wave_a",
			"chart_key": "wave_a",
			"stage_name": "雾起",
			"window_scale": 1.0,
			"approach_scale": 1.0,
			"damage_scale": 1.0,
			"score_mult": 1.0,
			"fire_intensity": 0.12 + boat_index * 0.10,
			"auto_fever_scoring": true,
		}
	if boat_index <= 3:
		return {
			"wave_id": "wave_b",
			"chart_key": "wave_b",
			"stage_name": "叠桨",
			"window_scale": 0.92,
			"approach_scale": 0.92,
			"damage_scale": 1.15,
			"score_mult": 1.3,
			"fire_intensity": 0.35 + (boat_index - 2) * 0.12,
			"auto_fever_scoring": true,
		}
	if boat_index <= 5:
		return {
			"wave_id": "wave_c",
			"chart_key": "wave_c",
			"stage_name": "映水",
			"window_scale": 0.84,
			"approach_scale": 0.84,
			"damage_scale": 1.30,
			"score_mult": 1.6,
			"fire_intensity": 0.60 + (boat_index - 4) * 0.12,
			"auto_fever_scoring": false,
		}
	if boat_index <= 7:
		return {
			"wave_id": "wave_d",
			"chart_key": "wave_d" if boat_index % 2 == 0 else "wave_d_alt",
			"stage_name": "孤守",
			"window_scale": 0.76,
			"approach_scale": 0.76,
			"damage_scale": 1.50,
			"score_mult": 2.0,
			"fire_intensity": 0.85,
			"auto_fever_scoring": false,
		}
	var extra_tiers: int = (boat_index - 8) / 2
	var use_c := boat_index % 3 == 2
	var chart_key := ("wave_c" if boat_index % 2 == 0 else "wave_c_alt") if use_c else ("wave_d" if boat_index % 2 == 0 else "wave_d_alt")
	return {
		"wave_id": "wave_c" if use_c else "wave_d",
		"chart_key": chart_key,
		"stage_name": "长明",
		"window_scale": 0.70,
		"approach_scale": 0.70,
		"damage_scale": 1.65 + extra_tiers * 0.15,
		"score_mult": 2.3 + extra_tiers * 0.3,
		"fire_intensity": 1.0,
		"auto_fever_scoring": false,
	}


func wave_at(boat_index: int) -> String:
	return str(boat_profile(boat_index)["wave_id"])


func attach(output: AudioStreamGeneratorPlayback) -> void:
	playback = output
	capacity = playback.get_frames_available()
	heard_ms()


func heard_ms() -> float:
	var free := playback.get_frames_available()
	var consumed := submitted - (capacity - free)
	if free >= rate / 8:
		while free > 0:
			var frames: PackedVector2Array
			if submitted < intro_frames:
				var intro: PackedVector2Array = clips["intro"]
				frames = intro.slice(submitted, mini(intro_frames, submitted + free))
			else:
				var in_boats := submitted - intro_frames
				var section := in_boats / frames_per_section
				var offset := in_boats % frames_per_section
				var clip: PackedVector2Array = clips[wave_at(section)]
				frames = clip.slice(offset, mini(frames_per_section, offset + free))
				if offset < tail_frames:
					var previous: PackedVector2Array = clips["intro" if section == 0 else wave_at(section - 1)]
					var tail_start := previous.size() - tail_frames + offset
					for i in mini(frames.size(), tail_frames - offset):
						frames[i] += previous[tail_start + i]
			var ok := playback.push_buffer(frames)
			assert(ok, "The audio output rejected reserved frames.")
			submitted += frames.size()
			free -= frames.size()
	return consumed * 1000.0 / rate
