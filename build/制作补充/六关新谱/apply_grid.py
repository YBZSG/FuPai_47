from pathlib import Path
def edit(p,fn):
 p=Path(p);s=p.read_text('utf-8-sig');v=fn(s);assert v!=s,p;p.write_text(v,'utf-8',newline='\n')
def rep(p, rs):
 def change(s):
  for a,b in rs:
   assert a in s,(p,a);s=s.replace(a,b)
  return s
 edit(p,change)
rep('autoload/Conductor.gd',[
('var bpm: float = 120.0','var bpm: float = 120.0\nvar beat_grid := ChartBeatGrid.new(120.)'),
('loop: bool = false) -> void:', 'loop: bool = false, downbeats := PackedFloat64Array()) -> void:'),
('bpm = maxf(new_bpm, 1.0)','bpm = maxf(new_bpm, 1.0)\n\tbeat_grid = ChartBeatGrid.new(bpm, downbeats)'),
('return 60000.0 / maxf(bpm, 1.0)','var beat := floorf(beat_grid.beat_at(song_time_ms))\n\treturn beat_grid.time_at(beat+1.) - beat_grid.time_at(beat)'),
('var ms_per_beat: float = get_ms_per_beat()\n\tif ms_per_beat <= 0.0:\n\t\treturn 0.0\n\treturn fposmod(song_time_ms, ms_per_beat) / ms_per_beat','return fposmod(beat_grid.beat_at(song_time_ms), 1.0)'),
('var ms_per_beat: float = get_ms_per_beat()\n\tvar beat_idx: int = int(floor(song_time_ms / ms_per_beat))','var beat_idx := floori(beat_grid.beat_at(song_time_ms))')])
rep('scenes/gameplay/GameStage.gd',[
(' + GameManager.audio_offset_ms, start, rate)',' + GameManager.audio_offset_ms, start, rate, false, PackedFloat64Array(_chart_data.get("bar_starts_ms", [])))'),
('var demonstration_ms := 8. * Conductor.get_ms_per_beat()','var demonstration_ms := Conductor.beat_grid.time_at(8.)\n\t\tvar answer_end := Conductor.beat_grid.time_at(16.)'),
('now_ms < 2. * demonstration_ms','now_ms < answer_end'),('2. * demonstration_ms / 1000.','answer_end / 1000.')])
rep('scenes/gameplay/HUD.gd',[
('var _eighth_ms := 250.0','var _score_grid: ChartBeatGrid') if 'var _eighth_ms := 250.0' in Path('scenes/gameplay/HUD.gd').read_text('utf8') else (next(l for l in Path('scenes/gameplay/HUD.gd').read_text('utf8').splitlines() if l.startswith('var _eighth_ms')),'var _score_grid: ChartBeatGrid'),
('_eighth_ms = 30000.0 / float(chart["bpm"])','_score_grid = ChartBeatGrid.new(chart["bpm"], PackedFloat64Array(chart.get("bar_starts_ms", [])))'),
('ceili(float(chart["phrases"][-1]["end_ms"]) / (8.0 * _eighth_ms))','ceili(_score_grid.beat_at(chart["phrases"][-1]["end_ms"]) / 4.0)'),
('roundi((float(note["time_ms"]) + offset) / _eighth_ms)','roundi(_score_grid.beat_at(float(note["time_ms"]) + offset) * 2.0)'),
('if eighth >> 3 < _rhythm_bars.size():','if eighth >= 0 and eighth >> 3 < _rhythm_bars.size():'),
('Conductor.song_time_ms / _eighth_ms','_score_grid.beat_at(Conductor.song_time_ms) * 2.0')])
rep('scenes/editor/ChartTimeline.gd',[
('var data: Dictionary = {}','var data: Dictionary = {}\nvar grid: ChartBeatGrid'),
('data = source','data = source\n\tgrid = ChartBeatGrid.new(data["bpm"], PackedFloat64Array(data.get("bar_starts_ms", [])))'),
('var step := 60000.0 / float(data["bpm"]) / divisor\n\treturn clampf(snappedf(ms, step), 0., (ceilf(float(data["phrases"][-1]["end_ms"])/step)-1.)*step)','var limit := float(data["phrases"][-1]["end_ms"])\n\tvar last := (ceilf(grid.beat_at(limit)*divisor)-1.) / divisor\n\treturn clampf(grid.snap(ms, divisor), 0., grid.snap(grid.time_at(last), divisor))'),
('var beat_ms := 60000.0/float(data["bpm"])','var scale_x := pixels_per_second/1000.0'),
('var bar_width := 4.*beat_ms*pixels_per_second/1000.\n\t\tfor i in 2:\n\t\t\tvar start := 110.+2.*i*bar_width','for i in 2:\n\t\t\tvar start := 110.+grid.time_at(i*8.)*scale_x\n\t\t\tvar width := (grid.time_at((i+1)*8.)-grid.time_at(i*8.))*scale_x'),
('2.*bar_width,35','width,35'),('ceili((size.x-110)*1000.0/pixels_per_second/beat_ms)','ceili(grid.beat_at((size.x-110)/scale_x))'),('110+beat*beat_ms*pixels_per_second/1000.0','110+grid.time_at(beat)*scale_x'),('x+division*beat_ms/divisor*pixels_per_second/1000.0','110+grid.time_at(beat+float(division)/divisor)*scale_x')])
rep('scenes/editor/ChartEditor.gd',[
('cursor - 4. * 60000. / float(document.data["bpm"])','timeline.grid.time_at(timeline.grid.beat_at(cursor)-4.)'),
(' + GameManager.audio_offset_ms, position_ms.value)',' + GameManager.audio_offset_ms, position_ms.value, 1., false, timeline.grid.bars)')])
rep('scenes/editor/RouteCanvas.gd', [('var snap_ms := 125.0','var grid := ChartBeatGrid.new(120.)'), ('snappedf(nearest_ms,snap_ms)','grid.snap(nearest_ms,divisor)')])
rep('scenes/editor/RouteEditor.gd',[
('snappedf(canvas.cursor_ms, canvas.snap_ms)','canvas.grid.snap(canvas.cursor_ms, canvas.divisor)'),('canvas.snap_ms = 60000.0/float(data["bpm"])/canvas.divisor','canvas.grid = ChartBeatGrid.new(data["bpm"], PackedFloat64Array(data.get("bar_starts_ms", [])))'),('transport.step = canvas.snap_ms','transport.step = 1.'),('playhead_changed.emit(ms))','playhead_changed.emit(clampf(canvas.grid.snap(ms, canvas.divisor), canvas.from_ms, canvas.to_ms)))'),('ms * float(data["bpm"]) / 60000.','maxf(0., canvas.grid.beat_at(ms))')])
rep('scripts/chart/ChartReader.gd',[
('if not number(data.get("audio_offset_ms", 0)):', '''if data.has("bar_starts_ms"):
		var bars: Variant = data["bar_starts_ms"]
		if not bars is Array or bars.size() < 2:
			errors.append("小节拍点至少需要两个时间")
		else:
			var previous_bar := -1.0
			for mark: Variant in bars:
				if not number(mark) or float(mark) < 0.0 or float(mark) <= previous_bar:
					errors.append("小节拍点必须按非负时间递增")
					break
				previous_bar = float(mark)
	if not number(data.get("audio_offset_ms", 0)):''')])
