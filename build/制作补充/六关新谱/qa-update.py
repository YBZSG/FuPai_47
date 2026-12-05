from pathlib import Path
import json,re
p=Path('qa_temp/Run.gd');s=p.read_text('utf8')
s=s.replace('absf(g._stream.get_length()-120.0)<0.02, "story entry plays 120 s music"','g._stream is AudioStreamMP3 and absf(g._stream.get_length()*1000.-g._phrases[-1]["end_ms"])<60., "story entry plays the full chapter MP3"')
a=s.index('var bowman: NoteObject');b=s.index('var valley_traveler :=',a)
v=s[a:b]
v=v.replace('var bowman: NoteObject = g._note_nodes[5]\n\tvar volley: NoteObject = g._note_nodes[4]','''var volley: NoteObject
	var bowman: NoteObject
	var first_hold: Dictionary
	var canopy_cue: NoteObject
	var leaf_guards: Array[NoteObject] = []
	for n: Dictionary in g._chart_data.notes:
		var obj: NoteObject = g._note_nodes[int(n.id)]
		if n.enemy_type == "archer_volley" and not volley: volley = obj
		if n.enemy_type == "archer_body" and volley and not bowman: bowman = obj
		if n.type == "hold" and first_hold.is_empty(): first_hold = n
		if n.enemy_type == "bamboo" and g.terrain.bamboo[int(n.id)].mature and not canopy_cue: canopy_cue = obj
		if n.enemy_type == "leaf_fan": leaf_guards.append(obj)
	var first_hit := float(g._chart_data.notes[0].time_ms)
	var creek_at: PackedFloat64Array = g.creek.duel.contacts
	var terrain := g.terrain''')
v=v.replace('6320.+i*1000./60.', 'float(volley.note_data.time_ms)-680.+i*1000./60.').replace('Conductor.song_time_ms = 9780.','Conductor.song_time_ms = float(canopy_cue.note_data.time_ms)-220.').replace('\tvar canopy_cue: NoteObject = g._note_nodes[6]\n','').replace('g.terrain.bamboo[6]', 'g.terrain.bamboo[int(canopy_cue.note_data.id)]')
v=v.replace('var leaf_guard: NoteObject = g._note_nodes[56]', 'var leaf_guard := leaf_guards[1]').replace('for stamp: float in [67650.,67750.,68085.]:','for lead: float in [-350.,-250.,85.]:\n\t\tvar stamp := float(leaf_guard.note_data.time_ms) + lead')
v=v.replace('var stamp := 48000.0+1000.0*stone','var stamp := terrain.song_at_cue(48000.0+1000.0*stone)').replace('var stamp: float = 48000.+1000.*stone','var stamp := terrain.song_at_cue(48000.+1000.*stone)')
for n in [79500,65000,66720,66785,7000,8000,9000,58285,58318,64500,65500,64000,68000,67000,63700,54000,64800,69000,82500,51000,8350,16005,48000,48220]:
 v=re.sub(r'(?<![\w.])'+str(n)+r'(?:\.(?!\d))?(?![\w.])',f'terrain.song_at_cue({n}.)',v)
# Timed interactions use the real recording and the point of contact on the real fan.
for key,new in [(53000,'creek_at[0]'),(57000,'creek_at[1]'),(61000,'creek_at[2]'),(52840,'(creek_at[0]-160.)'),(60800,'(creek_at[2]-200.)'),(60700,'(creek_at[2]-300.)'),(61160,'(creek_at[2]+160.)'),(60980,'(creek_at[2]-20.)'),(3730,'(first_hit-270.)'),(4000,'first_hit'),(13000,'float(first_hold.time_ms)')]:
 v=re.sub(r'(?<![\w.])'+str(key)+r'(?:\.(?!\d))?(?![\w.])',new,v)
v=v.replace('duel.contacts==PackedFloat64Array([creek_at[0],creek_at[1],creek_at[2]])','duel.contacts.size()==3 and duel.slots==PackedInt32Array([5,9,13])')
v=v.replace('is_equal_approx(gust.z,57.)','is_equal_approx(gust.z,creek_at[1]*.001)')
v=v.replace('for time: float in [47000.,47400.,47900.,48600.,49400.,62800.,63600.,64300.]:\n\t\tConductor.song_time_ms = time','for time: float in [47000.,47400.,47900.,48600.,49400.,62800.,63600.,64300.]:\n\t\tConductor.song_time_ms = terrain.song_at_cue(time)')
v=v.replace('Conductor.song_time_ms=start+frame*','Conductor.song_time_ms=terrain.song_at_cue(start)+frame*')
v=v.replace('g.terrain.jump_phase_at(stamp)','g.terrain.jump_phase_at(terrain.song_at_cue(stamp))')
v=v.replace('stamp+995.','terrain.song_at_cue(48000.+(stone+1)*1000.)-5.')
v=v.replace('grid.size()==480','grid.size()>=floori(Conductor.beat_grid.beat_at(g._stream.get_length()*1000.)*2.)-1')
v=v.replace('Conductor.song_time_ms = 32000','Conductor.song_time_ms = Conductor.beat_grid.time_at(60.)').replace('Conductor.song_time_ms = 32250','Conductor.song_time_ms = Conductor.beat_grid.time_at(60.5)+.01')
v=v.replace('g._sage.set_time(terrain.song_at_cue(65000.))','g._sage.set_time(terrain.song_at_cue(65000.))')
v=v.replace('g.judge_engine.notes.back()["time_ms"] < 16000','g.judge_engine.notes.back()["time_ms"] < g._phrases[0].end_ms')
# After loading a new instance, rebind the terrain immediately.
v=v.replace('g = get_tree().current_scene\n','g = get_tree().current_scene\n\tterrain = g.terrain\n')
s=s[:a]+v+s[b:]
s=s.replace('float(chart["notes"][0]["time_ms"]) >= 4000.','float(chart["notes"][0]["time_ms"]) >= Conductor.beat_grid.time_at(8.)-.5')
s=s.replace('if shot_range.w<120000.:','if shot_range.w<chart.phrases[-1].end_ms:')
a=s.index('if chapter>0 and visual:');b=s.index('for raw: Dictionary in chart["notes"]:',a);v=s[a:b]
v=re.sub(r'passage.set_time\(((?:11\d{4}\.|CampaignPassage\.FERRY_[A-Z_]+)(?:\+tick\*18\.)?),',r'passage.set_time(g.terrain.song_at_cue(\1),',v)
v=v.replace('var stamp := 119820.+tick*20.', 'var stamp := g.terrain.song_at_cue(119820.+tick*20.)').replace('g.terrain.sample_distance(118430.)','g.terrain.sample_distance(g.terrain.song_at_cue(118430.))')
v=v.replace('passage.set_time(at,area,feet)','passage.set_time(at,area,feet)');s=s[:a]+v+s[b:]
a=s.index('for raw: Dictionary in chart["notes"]:',a);b=s.index('if g.story:',s.index('manual ink orb converts',a))
v=s[a:b]
for num in [80000,96000,112000,118240,118800]:
 v=re.sub(r'(?<![\w.])'+str(num)+r'(?:\.0|\.(?!\d))?(?![\w.])',f'g.terrain.song_at_cue({num}.)',v)
v=v.replace('Conductor.song_time_ms = 80220','Conductor.song_time_ms = float(silver.time_ms)+220.').replace('96048.0','g.terrain.song_at_cue(96000.)+48.')
v=v.replace('Conductor.seek_to(119650.0)','Conductor.seek_to(g._phrases[-1].end_ms-350.)').replace('Conductor.seek_to(119700)','Conductor.seek_to(g._phrases[-1].end_ms-300.)')
s=s[:a]+v+s[b:];p.write_text(s,'utf8')
p=Path('scenes/gameplay/Player.gd');p.write_text(p.read_text('utf8').replace('floori(Conductor.song_time_ms / 250.0)','floori(Conductor.beat_grid.beat_at(Conductor.song_time_ms)*2.0 + .000001)'),'utf8')
p=Path('scenes/gameplay/CreekCrossing.gd');s=p.read_text('utf8').replace('(ms-first_ms)/2000.0','(terrain.cue_at_song(ms)-terrain.cue_at_song(first_ms))/2000.0').replace('(ms-first_ms)*(stones.size()-1)/(last_ms-first_ms)','(terrain.cue_at_song(ms)-terrain.cue_at_song(first_ms))*(stones.size()-1)/(terrain.cue_at_song(last_ms)-terrain.cue_at_song(first_ms))');p.write_text(s,'utf8')
