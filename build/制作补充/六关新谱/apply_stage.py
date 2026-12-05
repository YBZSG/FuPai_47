from pathlib import Path
scope={}
exec(Path(__file__).with_name('apply_grid.py').read_text('utf-8-sig').split("rep('autoload/Conductor.gd'")[0],scope)
rep=scope['rep'];edit=scope['edit']
rep('scenes/loading/LoadingScreen.tscn',[
('[sub_resource type="AtlasTexture" id="StrawDummy"]','[ext_resource type="AudioStreamMP3" path="res://assets/audio/standby.mp3" id="6_music"]\n\n[sub_resource type="AtlasTexture" id="StrawDummy"]'),
('script = ExtResource("1_loader")','script = ExtResource("1_loader")\n\n[node name="StandbyMusic" type="AudioStreamPlayer" parent="."]\nstream = ExtResource("6_music")\nvolume_db = -6.0')])
rep('autoload/SceneLoader.gd',[
('@onready var _practice:', '@onready var standby_music: AudioStreamPlayer = $StandbyMusic\n@onready var _practice:'),
('func open(path:', '''func play_standby() -> void:
	if standby_music.stream_paused:
		standby_music.stream_paused = false
	elif not standby_music.playing:
		standby_music.play()


func open(path:'''),
('Conductor.stop_song()\n','Conductor.stop_song()\n\tplay_standby()\n'),
('_practice.hide()\n\thide()\n\tscene_revealed.emit()', '_practice.hide()\n\thide()\n\tif _path != MAIN_MENU: standby_music.stop()\n\tscene_revealed.emit()')])
rep('scenes/menu/MainMenu.gd',[
('var last_tap_beat: int = -1','var last_tap_beat: int = -1\nvar idle_seconds := 0.0\nvar standby := false'),
('Conductor.stop_song()\n\tbg.texture', 'Conductor.stop_song()\n\tSceneLoader.play_standby()\n\tbg.texture'),
('_page_title = heading','idle_seconds = 0.0\n\t_page_title = heading'),
('calibration = false\n\tfor item','calibration = false\n\t\tSceneLoader.play_standby()\n\tfor item'),
('calibration = true\n\tConductor.play_stream','calibration = true\n\tSceneLoader.standby_music.stream_paused = true\n\tConductor.play_stream'),
('wind_time += delta','''if _page_title.is_empty() and not standby:
		idle_seconds += delta
		if idle_seconds >= 45.0:
			standby = true
			mount.hide()
			book_title.text = "轻触或按任意键继续"
	wind_time += delta'''),
('func _input(event: InputEvent) -> void:\n','''func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event.is_pressed():
		idle_seconds = 0.0
	if standby:
		if event.is_pressed():
			standby = false
			book_title.text = ""
			mount.show()
			(sheet.get_child(2 if SaveManager.has_story else 1) as Button).grab_focus()
		get_viewport().set_input_as_handled()
		return
''')])
rep('music_source/extract_valley_accents.py',[
('str(root / "assets/audio/valley.ogg")','str(root / score["audio_path"].removeprefix("res://"))'),
('for start in np.arange(0, len(samples) / rate - step / 2, step):','bars = np.asarray(score["bar_starts_ms"]) / 1000\nfor start in np.interp(np.arange((len(bars)-1)*8) / 8, np.arange(len(bars)), bars):\n    if start + .23 > len(samples)/rate: break')])
rep('scenes/gameplay/ValleyPercussion.gd',[
('var beat := clampi(roundi(target/float(grid["step_ms"])),0,grid["strength"].size()-1)','var slot := target/float(grid["step_ms"]) if Conductor.beat_grid.bars.is_empty() else Conductor.beat_grid.beat_at(target)*2.0\n\tvar beat := clampi(roundi(slot),0,grid["strength"].size()-1)')])
rep('scenes/gameplay/RouteTerrain.gd',[
('var sample_times := PackedFloat64Array()','''var sample_times := PackedFloat64Array()
var cue_marks := PackedFloat64Array()
var song_marks := PackedFloat64Array()

# 摄影、走位原画有自己的时间轴。判定和编辑器始终使用录音毫秒。
static func map_time(ms: float, src: PackedFloat64Array, dst: PackedFloat64Array) -> float:
	if src.is_empty(): return ms
	var i := clampi(src.bsearch(ms, false)-1, 0, src.size()-2)
	return lerpf(dst[i], dst[i+1], (ms-src[i])/(src[i+1]-src[i]))

func song_at_cue(ms: float) -> float:
	return map_time(ms, cue_marks, song_marks)

func cue_at_song(ms: float) -> float:
	return map_time(ms, song_marks, cue_marks)'''),
('var layout := chart_layout(chart, chapter)','for mark: Array in chart.get("stage_cues_ms", []):\n\t\tcue_marks.append(mark[0])\n\t\tsong_marks.append(mark[1])\n\tvar layout := chart_layout(chart, chapter)'),
('var stop := minf(end,next+stride)','var stop := minf(end, song_at_cue(cue_at_song(next)+stride))\n\t\t\tif end-stop < 1.: stop = end')])
rep('scripts/chart/ChartReader.gd',[
('if data.has("motion_path"):', '''if data.has("stage_cues_ms"):
		var marks: Variant = data["stage_cues_ms"]
		if not marks is Array or marks.size() < 2:
			errors.append("演出时间轴至少需要两个锚点")
		else:
			var cue := -1.0
			var song := -1.0
			for m: Variant in marks:
				if not m is Array or m.size()!=2 or not number(m[0]) or not number(m[1]) or float(m[0])<=cue or float(m[1])<=song:
					errors.append("演出锚点的原时间和录音时间必须分别递增")
					break
				cue = float(m[0])
				song = float(m[1])
	if data.has("motion_path"):'''),
('var steps := 0\n\tfor i in route.size():','var steps := 0\n\tvar cues := PackedFloat64Array()\n\tvar songs := PackedFloat64Array()\n\tfor mark: Array in data.get("stage_cues_ms", []):\n\t\tcues.append(mark[0])\n\t\tsongs.append(mark[1])\n\tfor i in route.size():'),
('ceili((last-at) / 1000.)','ceili((RouteTerrain.map_time(last,songs,cues) - RouteTerrain.map_time(at,songs,cues) - .001) / 1000.)')])
rep('scenes/editor/RouteEditor.gd',[('data.get("route"), data["speed_segments"]','data.get("route"), data.get("stage_cues_ms"), data["speed_segments"]')])
rep('scenes/gameplay/GameStage.gd',[
('player.salute_step = Player.salute_phase_at(now_ms)','var cue_ms := terrain.cue_at_song(now_ms)\n\t\tplayer.salute_step = Player.salute_phase_at(cue_ms)'),
('motion_ms = Player.salute_motion_time(now_ms)','motion_ms = terrain.song_at_cue(Player.salute_motion_time(cue_ms))'),
('ChapterFighter.new(chapter_index,note,departure,story_finale)','ChapterFighter.new(chapter_index,note,departure,story_finale, terrain.song_at_cue(CampaignRider.ENCOUNTER_MS))')])
rep('scenes/gameplay/Player.gd',[('route.sample_distance(SALUTE_STOP_MS)','route.sample_distance(route.song_at_cue(SALUTE_STOP_MS))')])
rep('scenes/gameplay/ValleyDuel.gd',[
('if at<64000.:','if at < terrain.song_at_cue(64000.):'),
('visible = ms>=62600.', 'var cue_ms := terrain.cue_at_song(ms)\n\tvisible = cue_ms>=62600.'),
('smoothstep(62600.,63100.,ms)','smoothstep(62600.,63100.,cue_ms)'),
('),119100.)','),terrain.song_at_cue(119100.))'),
('smoothstep(118160.,118720.,ms)','smoothstep(118160.,118720.,cue_ms)')])
rep('scenes/gameplay/ChapterFighter.gd',[('launch: Vector2,last: bool)', 'launch: Vector2,last: bool, encounter_ms := CampaignRider.ENCOUNTER_MS)'),('>=CampaignRider.ENCOUNTER_MS and','>=encounter_ms and')])
rep('scenes/gameplay/CampaignRider.gd',[
('var opacity := smoothstep(ENCOUNTER_MS-1750.,ENCOUNTER_MS-420.,ms)','var cue_ms := stage.terrain.cue_at_song(ms)\n\tvar opacity := smoothstep(ENCOUNTER_MS-1750.,ENCOUNTER_MS-420.,cue_ms)'),
('smoothstep(118510.,119500.,ms)','smoothstep(118510.,119500.,cue_ms)')])
def stage(s):
 s=s.replace('depth_shots.append(Vector4(phrase.x,phrase.x+TURN_MS,phrase.y-TURN_MS,phrase.y))','depth_shots.append(Vector4(stage.terrain.song_at_cue(phrase.x),stage.terrain.song_at_cue(phrase.x+TURN_MS),stage.terrain.song_at_cue(phrase.y-TURN_MS),stage.terrain.song_at_cue(phrase.y)))')
 s=s.replace('var ending := chapter>=4 and not berth and ms>=117830.', 'var cue_ms := stage.terrain.cue_at_song(ms)\n\tvar ending := chapter>=4 and not berth and cue_ms>=117830.')
 s=s.replace('bridge_camera(ms) if chapter==1 else stockade_camera(ms)','bridge_camera(cue_ms) if chapter==1 else stockade_camera(cue_ms)').replace('if chapter==1 and ms>117500.:','if chapter==1 and cue_ms>117500.:').replace('117500.,119500.,ms','117500.,119500.,cue_ms')
 s=s.replace('orbit_span.x+2200.,ms','orbit_span.x+2200.,cue_ms').replace('orbit_span.y,ms','orbit_span.y,cue_ms')
 s=s.replace('pose_bridge_carriers(ms)\n','pose_bridge_carriers(cue_ms)\n').replace('bridge_open_ms = Conductor.song_time_ms','bridge_open_ms = stage.terrain.cue_at_song(Conductor.song_time_ms)')
 a=s.index('var coda :=');b=s.index('if orbit_mix<1.:',a)
 s=s[:a]+s[a:b].replace(',ms)',',cue_ms)').replace('update_ferry(ms)','update_ferry(cue_ms)').replace('finish_harbour(ms,board)','finish_harbour(cue_ms,board)')+s[b:]
 import re
 s=re.sub(r'stage.terrain.(sample_distance|ground_at)\((moment|route_ms|[0-9]{5}\.)\)',r'stage.terrain.\1(stage.terrain.song_at_cue(\2))',s)
 a=s.index('func update_ferry');b=s.index('func child_track',a)
 s=s[:a]+re.sub(r'stage.terrain.sample_distance\((ms(?:[+-]50\.)?)\)',r'stage.terrain.sample_distance(stage.terrain.song_at_cue(\1))',s[a:b])+s[b:]
 s=s.replace('stage.terrain.sample_distance(clock)','stage.terrain.sample_distance(stage.terrain.song_at_cue(clock))')
 return s
edit('scenes/gameplay/CampaignPassage.gd',stage)
