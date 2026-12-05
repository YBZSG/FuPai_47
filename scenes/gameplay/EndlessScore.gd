class_name EndlessScore
extends RefCounted

const BPM := 120.
const LENGTH_MS := 120000

var stream := AudioStreamGenerator.new()
var playback: AudioStreamGeneratorPlayback
var frames: PackedVector2Array
var capacity: int
var submitted := 0
var rate := int(AudioServer.get_mix_rate())

func prepare(recording: AudioStream) -> void:
	stream.mix_rate = rate
	stream.buffer_length = .75
	var reader := recording.instantiate_playback()
	reader.start()
	frames = reader.mix_audio(1., rate * LENGTH_MS / 1000)
	reader.stop()


func attach(output: AudioStreamGeneratorPlayback) -> void:
	playback = output
	capacity = playback.get_frames_available()
	heard_ms()


func heard_ms() -> float:
	var free := playback.get_frames_available()
	var consumed := submitted - (capacity - free)
	if free >= rate / 8:
		while free > 0:
			var offset := submitted % frames.size()
			var count := mini(frames.size() - offset, free)
			var pushed := playback.push_buffer(frames.slice(offset, offset + count))
			assert(pushed, "The audio output rejected reserved frames.")
			submitted += count
			free -= count
	return consumed * 1000. / rate
