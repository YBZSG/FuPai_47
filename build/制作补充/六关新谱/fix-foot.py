from pathlib import Path
p=Path('scenes/gameplay/Player.gd');s=p.read_text('utf8')
s=s.replace('func set_running_motion(ms: float, beat_ms: float, rate: float, route: RouteTerrain) -> void:', '''func _drive_at(ms: float, tempo: float, rate: float, route: RouteTerrain) -> float:
	var start := maxf(0.,ms-100.)
	var stop := maxf(0.,ms)+100.
	var route_speed := (route.sample_distance(stop)-route.sample_distance(start))*1000./(stop-start)
	return .75*smoothstep(140.,455.,route_speed*rate)+.25*smoothstep(55.,155.,tempo)

func set_running_motion(ms: float, beat_ms: float, rate: float, route: RouteTerrain, beat_position := NAN) -> void:''')
s=s.replace('var cycle_ms := beat_ms if tempo<75. else beat_ms*4./3.\n\tstride_phase = ms*4./cycle_ms','var cycle_beats := 1. if tempo<75. else 4./3.\n\tvar cycle_ms := beat_ms * cycle_beats\n\tstride_phase = ms*4./cycle_ms if is_nan(beat_position) else beat_position*4./cycle_beats')
s=s.replace('var start := maxf(0.,ms-100.)\n\tvar route_speed := (route.sample_distance(ms+100.)-route.sample_distance(start))*1000./(ms+100.-start)\n\trun_drive = .75*smoothstep(140.,455.,route_speed*rate)+.25*smoothstep(55.,155.,tempo)','run_drive = _drive_at(ms, tempo, rate, route)')
s=s.replace('.75*smoothstep(140.,455.,route_speed)+.25*smoothstep(55.,155.,60000./beat_ms)','_drive_at(ms, 60000./beat_ms, 1., route)')
s=s.replace('var mark_ms := ms+outline.x*cycle_ms/InkRun.CYCLE','''var mark_ms := ms+outline.x*cycle_ms/InkRun.CYCLE
		if is_zero_approx(outline.y) and salute_step == 0.:
			var landing := ms-phase*cycle_ms
			var landing_cycle := cycle_ms
			if not is_nan(beat_position):
				var landing_beat := beat_position-phase*cycle_beats
				landing = Conductor.beat_grid.time_at(landing_beat)
				landing_cycle = Conductor.beat_grid.time_at(landing_beat+cycle_beats)-landing
			var drive := _drive_at(landing,60000.*rate*cycle_beats/landing_cycle,rate,route)
			mark_ms = landing+InkRun.sole(0.,drive).x*landing_cycle/InkRun.CYCLE''');p.write_text(s,'utf8')
p=Path('scenes/gameplay/GameStage.gd');s=p.read_text('utf8').replace('player.set_running_motion(motion_ms,Conductor.get_ms_per_beat(),Conductor.speed,terrain)','player.set_running_motion(motion_ms,Conductor.get_ms_per_beat(),Conductor.speed,terrain,Conductor.beat_grid.beat_at(motion_ms))');p.write_text(s,'utf8')
p=Path('README.md');s=p.read_text('utf8');pos=s.index('## 下载与游玩');s=s[:pos]+'''主线六章现使用《竹溪试锋》至《江上留一》的六份 MP3 录音。每章先听两小节，再跟拍，并在后面的乐句复习前章节奏。路径编排器、屏幕拍点和判定共用录音的小节标记。《待机界面》在主页和待机画面连续循环，校准时只播放木鱼声。[新谱与音乐对应表](music_source/主线录音.md)

'''+s[pos:];p.write_text(s,'utf8')
p=Path('PROJECT_PLAN.md');s=p.read_text('utf8');s=s.replace('两分钟正式关从','六首新曲的正式关从');s=s.replace('六个正式关卡各有一首从头演到尾的纯器乐。每首写成 120 BPM','目前主线使用[六首 MP3 和各自的节拍图](music_source/主线录音.md)，主页和待机共用独立录音。以下保留上一版的制作记录。\n\n早期六首纯器乐写成 120 BPM');s=s.replace('重制首关后，再用','当前 MP3 谱重编后，可用');p.write_text(s,'utf8')
