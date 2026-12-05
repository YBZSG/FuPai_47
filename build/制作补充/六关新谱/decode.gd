extends SceneTree

func _initialize() -> void:
	var dir := OS.get_environment("FUPAI_VERIFY_DIR")
	for id: String in ["valley","bridge","stockade","lantern","watergate","beacons","standby"]:
		var stream: AudioStreamMP3 = load("res://assets/audio/"+id+".mp3")
		for sec: float in [1.12, 54.25, stream.get_length()-6.31]:
			var play := stream.instantiate_playback()
			play.start(sec)
			var rate := AudioServer.get_mix_rate()
			var block := play.mix_audio(1., roundi(.65*rate))
			var where := dir.path_join("%s-%d-%d.pcm"%[id,roundi(sec*1000.),rate])
			var f := FileAccess.open(where,FileAccess.WRITE)
			f.store_buffer(block.to_byte_array())
			play.stop()
	print("MP3 playback sampling complete")
	quit()
