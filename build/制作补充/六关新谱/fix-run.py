from pathlib import Path
p=Path('scenes/gameplay/RouteTerrain.gd');s=p.read_text('utf8').replace('for i in range(ceili(duration_ms/STEP)+1): sample_times.append(minf(i*STEP, duration_ms))','''for i in range(ceili(duration_ms/STEP)+1): sample_times.append(minf(i*STEP, duration_ms))
		# Keep exact takeoffs and landings when the recording places them between samples.
		for span: Dictionary in spans:
			var t := float(span["a"])
			var j := sample_times.bsearch(t)
			if absf(sample_times[j]-t) > .001 and (j == 0 or t-sample_times[j-1] > .001):
				sample_times.insert(j, t)''')
p.write_text(s,'utf8')
p=Path('scenes/gameplay/CampaignRider.gd');s=p.read_text('utf8').replace('var end := (route.distances.size()-1)*RouteTerrain.STEP','var end := route.sample_times[-1]').replace('(route.distances[-1]-route.distances[-2])/RouteTerrain.STEP','(route.distances[-1]-route.distances[-2])/(end-route.sample_times[-2])');p.write_text(s,'utf8')
p=Path('scenes/gameplay/CreekCrossing.gd');s=p.read_text('utf8').replace('return clampf((x-landings[0].x)/(landings[1].x-landings[0].x),0,stones.size()-1)','''for i in range(1, landings.size()):
		if x <= landings[i].x:
			return i-1 + clampf(inverse_lerp(landings[i-1].x, landings[i].x, x), 0., 1.)
	return landings.size()-1''');p.write_text(s,'utf8')
p=Path('scenes/gameplay/ValleyDuel.gd');s=p.read_text('utf8').replace('minf(ms+lerpf(245.,765.,leaving*arriving),terrain.song_at_cue(119100.))','terrain.song_at_cue(minf(cue_ms+lerpf(245.,765.,leaving*arriving),119100.))').replace('var settle := clampf((ms-contacts[-1])/730.,0.,1.)','var last_cue := terrain.cue_at_song(contacts[-1])\n\t\tvar settle := clampf((cue_ms-last_cue)/730.,0.,1.)').replace('at = lerpf(contacts[-1]+245.,contacts[-1]+1065.,smoothstep(0.,1.,settle))+730.*settle*pow(1.-settle,2.)','at = terrain.song_at_cue(last_cue+lerpf(245.,1065.,smoothstep(0.,1.,settle))+730.*settle*pow(1.-settle,2.))');p.write_text(s,'utf8')
p=Path('qa_temp/Run.gd');s=p.read_text('utf8').replace('for stamp in [7040, 7500, terrain.song_at_cue(8000.), 8550, 8920]','for stamp in [7040, 7500, 8000, 8550, 8920]').replace('terrain.song_at_cue(terrain.song_at_cue(48000.)+1000.*stone)','terrain.song_at_cue(48000.+1000.*stone)').replace('terrain.song_at_cue(58285.)','creek_at[1]+1285.').replace('terrain.song_at_cue(58318.)','creek_at[1]+1318.')
a=s.index('g.player.set_running_motion(15960.');b=s.index('g.player.set_running_motion(2000.',a)
s=s[:a]+'''var change := float(g._speed_segments[1].start_ms)
	var planted_at := change-40.
	var test_beat := planted_at/32.
	g.player.set_running_motion(planted_at,test_beat,1.,g.terrain)
	var mark_x := g.terrain.sample_distance(planted_at)+g.player.run_feet[0].x
	g.player.set_running_motion(change+80.,test_beat,1.,g.terrain)
	check(absf(g.terrain.sample_distance(change+80.)+g.player.run_feet[0].x-mark_x)<.02,"musical step locks a planted shoe across a chart speed change")
	'''+s[b:]
s=s.replace('var test_beat := planted_at/32.', 'var test_beat := planted_at/32.\n\tg.player.set_process(false)') if False else s
s=s.replace('g = endless_stage.stage\n\tcheck(endless_stage.current_boat','g = endless_stage.stage\n\tConductor.set_process(true)\n\tif endless_stage.current_boat < 0: await Conductor.section_changed\n\tcheck(endless_stage.current_boat')
p.write_text(s,'utf8')
