class_name EndlessScore
extends RefCounted

## Eight bars per cut, with a two-beat pickup before the first downbeat.
const LENGTH_MS := 16000
const STARTS := [[47000,83000],[15000,67000],[11000,47000],[31000,71000],[15000,75000],[63000,95000]]
var first_take := PackedInt32Array()
var clips: Array[PackedVector2Array] = []
var stream := AudioStreamGenerator.new()
var playback: AudioStreamGeneratorPlayback
var order: Array[int] = []
var first_index := 0
var frames_per_section: int
var capacity: int
var submitted := 0
var rate := int(AudioServer.get_mix_rate())

func prepare() -> void:
	stream.mix_rate=rate
	stream.buffer_length=.65
	frames_per_section=rate*LENGTH_MS/1000
	for chapter in Campaign.IDS.size():
		first_take.append(randi_range(0,1))
		var chart := Campaign.chart(Campaign.path_for(chapter))
		var music: AudioStream = load(chart["audio_path"])
		var reader := music.instantiate_playback()
		for start: int in STARTS[chapter]:
			reader.start(start*.001)
			var frames := reader.mix_audio(1.,frames_per_section)
			reader.stop()
			var ramp := int(rate*.004)
			for i in ramp:
				var gain := smoothstep(0.,float(ramp),float(i))
				frames[i]*=gain
				frames[frames.size()-1-i]*=gain
			clips.append(frames)

func take_at(chapter: int,lap: int) -> int:
	return (first_take[chapter]+lap)%2

func start_at(chapter: int,lap: int) -> int:
	return STARTS[chapter][take_at(chapter,lap)]

func chapter_at(index: int) -> int:
	var count := Campaign.IDS.size()
	while index >= first_index+order.size():
		var next := range(count)
		next.shuffle()
		if not order.is_empty() and next[0]==order[-1]:
			next.push_back(next.pop_front())
		order.append_array(next)
		if order.size()>count*2:
			order=order.slice(count)
			first_index+=count
	return order[index-first_index]

func attach(output: AudioStreamGeneratorPlayback) -> void:
	playback=output
	capacity=playback.get_frames_available()
	heard_ms()

func heard_ms() -> float:
	var free := playback.get_frames_available()
	var consumed := submitted-(capacity-free)
	if free>=rate/8:
		while free>0:
			var offset := submitted%frames_per_section
			var section := submitted/frames_per_section
			var chapter := chapter_at(section)
			var clip := chapter*2+take_at(chapter,section/Campaign.IDS.size())
			var count := mini(free,frames_per_section-offset)
			var ok := playback.push_buffer(clips[clip].slice(offset,offset+count))
			assert(ok,"The audio output rejected reserved frames.")
			submitted+=count
			free-=count
	return consumed*1000./rate
