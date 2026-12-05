class_name ValleyPercussion
extends AudioStreamPlayer

var grid: Dictionary
var voices := {}
var performance: AudioStreamPlaybackPolyphonic
var _stroke_index: int = 0

func _ready() -> void:
	for voice: String in ["bamboo","skin","stone","bronze","rim"]:
		voices[voice] = BeatGenerator.create_valley_percussion(voice)
	var ensemble := AudioStreamPolyphonic.new()
	ensemble.polyphony = 16
	stream = ensemble
	play()
	performance = get_stream_playback() as AudioStreamPlaybackPolyphonic

func accompany(note: Dictionary, result: String, detail: String, kind: String, now: float) -> float:
	if result == "miss" or detail == "完破弹列" or performance == null: return 0.0
	var target := float(note["time_ms"])
	var voice := "bamboo"
	var gain := -5.0
	var tuning := 1.0
	match kind:
		"note":
			if note["enemy_type"] == "stone": voice = "stone"
			elif note["enemy_type"] != "bamboo": voice = "rim"
		"hold":
			if detail == "收刀斩":
				target += float(note["duration_ms"])
				voice = "rim"
			else: voice = "skin"
		"parry":
			voice = "bronze"
			target = now
			gain = -8.5
		"slash":
			voice = "rim"
			target = now
			if note["sub_hits"][-1]["state"] == "hit": voice = "skin"
		"frenzy":
			var slot := int(note["roll_slot"])
			var offsets: Array = note["roll_offsets_ms"]
			if slot < 0:
				# 原有自由连点照常判分，夹在鼓点间的触击仅作轻音。
				performance.play_stream(voices["rim"],0,-20,1.13)
				return .14
			var offset := float(offsets[slot])
			target += offset
			voice = "bamboo"
			gain = -8.0
			for sub: Dictionary in note["sub_hits"]:
				if float(sub["offset_ms"]) == offset:
					voice = "skin" if sub == note["sub_hits"][-1] else "rim"
					gain = -4.0
					break
	var slot := target/float(grid["step_ms"]) if Conductor.beat_grid.bars.is_empty() else Conductor.beat_grid.beat_at(target)*2.0
	var beat := clampi(roundi(slot),0,grid["strength"].size()-1)
	var accent := float(grid["strength"][beat])*.01
	gain += lerpf(-5.8,2.0,accent)
	if voice == "stone" and int(grid["midi"][beat]) >= 0:
		tuning = pow(2.0,(float(grid["midi"][beat])-81.0)/12.0)
		if accent > .62: performance.play_stream(voices["skin"],0,-19.0+4.0*accent,.90)
	elif voice in ["rim","bamboo"]:
		tuning = lerpf(1.09,.95,accent)
	if kind == "note" and note["enemy_type"] == "archer_body":
		performance.play_stream(voices["skin"],0,gain-6.5,.83)
	if result == "good": gain -= 2.5
	_stroke_index += 1
	# Subtle left/right drumstick asymmetry on non-pitched percussion.
	if voice != "stone":
		tuning *= 0.989 if (_stroke_index % 2 == 0) else 1.011
	performance.play_stream(voices[voice],0,gain,tuning)
	return accent
