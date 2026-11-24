class_name EndlessScore
extends RefCounted

# 每段对应原关卡 32–48 秒。按同一顺序拼接采样和谱面，循环点由音频设备处理。
static func assemble() -> Dictionary:
	var order := range(Campaign.IDS.size())
	order.shuffle()
	var audio := AudioStreamWAV.new()
	audio.mix_rate = 16000
	audio.stereo = false
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	var bytes := PackedByteArray()
	var phrases: Array = []
	var notes: Array = []
	for k in range(order.size()):
		var chapter := int(order[k])
		var src := Campaign.chart(Campaign.path_for(chapter))
		var sample: AudioStreamWAV = load("res://assets/audio/%s_phrase.wav" % Campaign.IDS[chapter]) as AudioStreamWAV
		assert(sample.format == audio.format and not sample.stereo and sample.mix_rate == audio.mix_rate)
		bytes.append_array(sample.data)
		var base := k * 16000
		phrases.append({"name": Campaign.TITLES[chapter], "start_ms": base, "end_ms": base + 16000, "plate": Campaign.PLATES[chapter]})
		for raw: Dictionary in src["notes"]:
			var time := int(raw["time_ms"])
			if time >= 32000 and time < 48000:
				var note := raw.duplicate(true)
				note["time_ms"] = base + time - 32000
				note["id"] = notes.size() + 1
				notes.append(note)
	audio.data = bytes
	audio.loop_mode = AudioStreamWAV.LOOP_FORWARD
	audio.loop_end = bytes.size() >> 1
	return {"stream": audio, "song_id": "endless", "bpm": 120, "phrases": phrases,
		"speed_segments": [{"start_ms": 0, "move_speed": 400.0, "camera_anchor_x": 0.30}], "notes": notes}
