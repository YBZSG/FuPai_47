class_name ChartBeatGrid
extends RefCounted

## 小节首拍使用录音播放位置（毫秒），前奏另计。没有标记的谱沿用固定速度。
var bars: PackedFloat64Array
var period: float

func _init(bpm: float, downbeats := PackedFloat64Array()) -> void:
	period = 60000.0 / bpm
	bars = downbeats

func beat_at(ms: float) -> float:
	if bars.is_empty(): return ms / period
	var i := clampi(bars.bsearch(ms, false)-1, 0, bars.size()-2)
	return 4.0 * (i + (ms-bars[i]) / (bars[i+1]-bars[i]))

func time_at(beat: float) -> float:
	if bars.is_empty(): return beat * period
	var bar := beat / 4.0
	var i := clampi(floori(bar), 0, bars.size()-2)
	return lerpf(bars[i], bars[i+1], bar-i)

func snap(ms: float, divisor: int) -> float:
	var t := time_at(roundf(beat_at(ms)*divisor)/divisor)
	return t if bars.is_empty() else roundf(t)
