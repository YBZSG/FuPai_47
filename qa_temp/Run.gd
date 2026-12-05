extends Node

const STRIKE_KEYS := {"up": KEY_W, "left": KEY_A, "down": KEY_S, "right": KEY_D}

var visual: bool
var faults: int = 0
var kinds: Dictionary = {}
func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name") == "符拍 (Fupai)":
		push_error("请在独立测试工程中运行，正式存档不可用于流程测试。")
		get_tree().quit(2)
		return
	run.call_deferred()

func check(value: bool, caption: String) -> void:
	if not value:
		faults += 1
		print("FAIL ", caption)
	else:
		print("PASS ", caption)

func frames(count: int = 4) -> void:
	for i in range(count):
		await get_tree().process_frame

func cutting_distance(creek: CreekCrossing) -> float:
	var local_hit := creek.joints["Dao"].to_local(creek.duel.impact)
	var nearest := INF
	for i in range(1,creek.cutting_edge.size()):
		var point := Geometry3D.get_closest_point_to_segment(local_hit,creek.cutting_edge[i-1],creek.cutting_edge[i])
		nearest = minf(nearest,point.distance_to(local_hit))
	return nearest

func click_control(item: Control) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = item.get_global_transform_with_canvas()*(item.size*.5)
	for down: bool in [true,false]:
		event.pressed = down
		get_viewport().push_input(event,true)

func shot(label: String) -> void:
	if visual:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://build/previews/" + label + ".png"))

func run() -> void:
	reparent(get_tree().root)
	visual = "--visual" in OS.get_cmdline_user_args()
	get_tree().change_scene_to_file("res://scenes/menu/MainMenu.tscn")
	await frames(6)
	var menu = get_tree().current_scene
	var brush_chars := Ink.BRUSH.base_font.get_supported_chars()
	var chapter_text := ""
	for chapter in Campaign.IDS.size():
		var book := Campaign.chart(Campaign.path_for(chapter))
		chapter_text += Campaign.TITLES[chapter] + str(book["rhythm_lesson"]["name"])
		for phrase: Dictionary in book["phrases"]:
			chapter_text += str(phrase["name"])
	var missing := ""
	for character in chapter_text:
		if character.unicode_at(0) >= 0x4E00 and not brush_chars.contains(character):
			missing += character
	check(missing.is_empty(), "chapter and phrase titles have their own brush glyphs: " + missing)
	check(not SaveManager.has_story and menu.sheet.get_child(2).disabled, "new profile disables Continue")
	check(menu.sheet.get_child(1).has_focus(), "fresh cover focuses New Game")
	tap_key(KEY_S)
	check(menu.sheet.get_child(3).has_focus(), "S skips the locked Continue button")
	tap_key(KEY_KP_ENTER)
	check(menu.sheet.get_child(0).text == "见闻录", "keypad Enter opens the selected page")
	tap_key(KEY_BACKSPACE)
	check(menu.sheet.get_child(3).has_focus(), "Backspace restores the cover selection")
	await frames()
	tap_key(KEY_W)
	await shot("行卷")
	var calibration_link: Button = menu.sheet.get_child(4)
	check(calibration_link.text=="节拍校准","calibration is one click from the cover")
	click_control(calibration_link)
	await frames(4)
	check(menu.calibration and menu.taps.is_empty(),"cover click opens calibration without counting itself")
	var touch_beat := InputEventScreenTouch.new()
	touch_beat.position = Vector2(50,600)
	touch_beat.index = 2
	touch_beat.pressed = true
	await get_tree().create_timer(.57).timeout
	get_viewport().push_input(touch_beat,true)
	touch_beat.pressed = false
	get_viewport().push_input(touch_beat,true)
	check(menu.taps.size()==1,"outside-page screen touch counts on press")
	await shot("随拍校准")
	click_control(menu.calibration_exit)
	await frames(4)
	check(not menu.calibration and not Conductor.is_playing,"return cancels calibration without saving")
	menu._settings()
	menu._calibrate(menu._settings)
	for stamp: float in [535,1035,1535,1544,2035,2700,3035]:
		menu._record_tap(stamp)
	check(GameManager.audio_offset_ms == -35 and not menu.calibration,"all four beats count, double tap ignored, outlier resists median")
	await shot("校准结果")
	GameManager.audio_offset_ms = 0
	SaveManager.start_story()
	menu._new_game()
	check(menu.sheet.get_child(0).text == "另起一卷", "overwrite confirmation")
	menu.sheet.get_child(-1).pressed.emit()
	await SceneLoader.scene_revealed
	await frames()
	var village = get_tree().current_scene
	check(not SaveManager.village_learned and village.has_method("_step"), "new game opens the village tutorial")
	village.story.skip.pressed.emit()
	await get_tree().create_timer(.33).timeout
	await shot("村口教步")
	Conductor.set_process(false)
	for stamp in [2000,2500,3000,3500]:
		Conductor.song_time_ms = stamp
		village.step_button.button_down.emit()
	Conductor.song_time_ms = 3900
	village._process(0)
	check(village.phase == village.Phase.P1_STEP and village.response.is_empty(), "third beat retries the lesson")
	for stamp in [2000,2500,3500]:
		Conductor.song_time_ms = stamp
		village.step_button.button_down.emit()
	Conductor.song_time_ms = 3900
	village._process(0)
	check(village.phase == village.Phase.P1_LAMP, "one-two-rest-four unlocks Ningcun memory")
	await shot("村口失散")
	for story_id in ["prologue_village_lamp","prologue_village_raid","prologue_bamboo_intro"]:
		check(village.story.cutscene_id == story_id, "prologue reaches " + story_id)
		village.story.skip.pressed.emit()
		await get_tree().create_timer(.33).timeout
	for strike in [KEY_W, KEY_S, KEY_A, KEY_D]:
		village._process((village.target_ms - village.view_ms)/1000.)
		tap_key(strike)
	await get_tree().create_timer(.35).timeout
	check(village.phase == village.Phase.P2_BLOCK, "four directional strikes open the guard lesson")
	key(KEY_SPACE,true)
	for leaf in 4:
		village._process((village.target_ms - village.view_ms)/1000.)
	key(KEY_SPACE,false)
	await get_tree().create_timer(.35).timeout
	check(village.phase == village.Phase.P2_OUTRO, "four held guards complete the bamboo lesson")
	village.story.skip.pressed.emit()
	await SceneLoader.scene_revealed
	Conductor.set_process(true)
	await frames()
	var g: GameStage = get_tree().current_scene as GameStage
	check(SaveManager.village_learned and g.story != null, "finishing the lesson opens the first chapter")
	g.story.skip.pressed.emit()
	await get_tree().create_timer(.33).timeout
	check(g != null and g._stream is AudioStreamMP3 and absf(g._stream.get_length()*1000.-g._phrases[-1]["end_ms"])<60., "story entry plays the full chapter MP3")
	var planted_error := 0.
	var cycle_samples := PackedVector2Array()
	for tick in 60:
		var phase := tick/60.
		var sole := InkRun.sole(phase)
		cycle_samples.append(sole)
		if phase<=InkRun.STANCE:
			planted_error=maxf(planted_error,(sole+Vector2.RIGHT*phase*InkRun.CYCLE).distance_to(InkRun.sole(0.)))
	check(planted_error<.001 and cycle_samples[32].y < -20 and InkRun.sole(.99999).distance_to(InkRun.sole(0.))<.01,"running support holds its ground and the lifted heel returns through a continuous loop")
	var takeoff := InkRun.sole(.43)
	var incoming := InkRun.sole(.93)
	check(incoming.x-takeoff.x>110. and maxf(incoming.y,takeoff.y)<-5.,
		"the two shoes separate in flight before the next contact")
	var deepest_swing := Vector2.ZERO
	var front_lift := 0.
	for toe: Vector2 in cycle_samples:
		if toe.y<deepest_swing.y: deepest_swing = toe
		if toe.x>=26.: front_lift = maxf(front_lift,-toe.y)
	var rear := InkRun.sole(.34)
	var leading := InkRun.sole(.84)
	check(deepest_swing.x < -32. and front_lift<14. and rear.x< -65. and rear.y< -19.
		and leading.x<20. and leading.y< -12.,
		"the rear shoe extends behind while the lead shin folds, then opens for contact")
	var rear_arm := InkRun.arm_angles(.875,1.)
	var front_arm := InkRun.arm_angles(.375,1.)
	var arm_travel := 28.*(sin(front_arm.x)-sin(rear_arm.x))+24.*(sin(front_arm.y)-sin(rear_arm.y))
	check(arm_travel>70.,"the hands swing past opposing sides of the torso, %.1f px apart"%arm_travel)
	var change := float(g._speed_segments[1].start_ms)
	var planted_at := change-40.
	var test_beat := planted_at/32.
	g.player.set_running_motion(planted_at,test_beat,1.,g.terrain)
	var mark_x := g.terrain.sample_distance(planted_at)+g.player.run_feet[0].x
	g.player.set_running_motion(change+80.,test_beat,1.,g.terrain)
	check(absf(g.terrain.sample_distance(change+80.)+g.player.run_feet[0].x-mark_x)<.02,"musical step locks a planted shoe across a chart speed change")
	g.player.set_running_motion(2000.,500.,1.,g.terrain)
	var full_drive := g.player.run_drive
	var full_phase := g.player.stride_phase
	g.player.set_running_motion(2000.,625.,1.,g.terrain)
	check(g.player.run_drive<full_drive and g.player.stride_phase<full_phase,"slower BPM changes both posture and the foot contact schedule at equal route speed")
	g.player.set_running_motion(2000.,500.,.5,g.terrain)
	check(InkRun.torso_lean(0.,0.,full_drive)-InkRun.torso_lean(0.,0.,g.player.run_drive)>.27,"half-speed practice lifts the chest while preserving musical phase")
	var slow_clearance := 0.
	var double_support := false
	for tick in 60:
		g.player.set_running_motion(2000.+tick*500./60.,500.,.5,g.terrain)
		slow_clearance = maxf(slow_clearance,-minf(g.player.run_feet[0].y,g.player.run_feet[1].y))
		double_support = double_support or (g.player.run_feet[0].y==0. and g.player.run_feet[1].y==0.)
	check(slow_clearance<=10. and double_support,"upright slow gait rolls through double support; peak sole clearance %.1f px"%slow_clearance)
	g.player.set_running_motion(96500.,500.,1.,g.terrain)
	check(g.player.run_drive>full_drive,"a faster route at the same BPM drives a lower torso")
	if visual:
		var stage := SubViewport.new()
		stage.size = Vector2i(225,190)
		stage.transparent_bg = true
		stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(stage)
		var runner := Player.new()
		stage.add_child(runner)
		runner.set_process(false)
		runner.position = Vector2(98,160)
		var silhouettes := {}
		for tick in 60:
			runner.set_running_motion(2000.+tick/60.*(500.*4./3.),500.,1.,g.terrain)
			runner.queue_redraw()
			await RenderingServer.frame_post_draw
			var pixels := stage.get_texture().get_image()
			silhouettes[hash(pixels.get_data())] = true
		check(silhouettes.size()==60,"rendered %d distinct runner frames with a fixed camera and empty background"%silhouettes.size())
		stage.queue_free()
	Conductor.set_process(false)
	g.judge_engine.set_process(false)
	var volley: NoteObject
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
	var terrain := g.terrain
	check(volley.archer==null and bowman.launches.size()==4 and volley.arrow_origins==bowman.arrow_origins,
		"one perched archer owns the four releases and the melee counter")
	var bow_frames := {}
	for i in 60:
		Conductor.song_time_ms = float(volley.note_data.time_ms)-680.+i*1000./60.
		bowman._process(0.)
		bow_frames[hash(bowman.archer.bones)] = true
	check(bow_frames.size()>=58,"archer moves its joints across %d of 60 volley samples"%bow_frames.size())
	var fastest := 0.
	var previous_hand := Vector2.ZERO
	for i in 240:
		var t := terrain.song_at_cue(79500.)+i*1000./120.
		g._sage.set_time(t)
		var hand := g._sage.fan_position()-g._sage.position
		if i>0: fastest=maxf(fastest,hand.distance_to(previous_hand))
		previous_hand=hand
	check(fastest<12.,"fan hand stays continuous through the linked attacks, fastest 120 Hz step %.2f px"%fastest)
	g._sage.set_time(terrain.song_at_cue(65000.))
	var last_sage_x := g._sage.position.x
	var retreat_speed := Vector2(INF,0.)
	for tick in range(1,601):
		var ms := terrain.song_at_cue(65000.)+tick*1000./120.
		g._sage.set_time(ms)
		var route_step := g._time_ms_to_horizontal(ms)-g._time_ms_to_horizontal(ms-1000./120.)
		var ratio := (g._sage.position.x-last_sage_x)/route_step
		retreat_speed=Vector2(minf(retreat_speed.x,ratio),maxf(retreat_speed.y,ratio))
		last_sage_x=g._sage.position.x
	check(retreat_speed.x>.8 and retreat_speed.y<1.2,
		"the sage carries momentum across the bank and first canopy (%.2f to %.2f times route speed)"%[retreat_speed.x,retreat_speed.y])
	g._sage.set_time(terrain.song_at_cue(66720.))
	var before_hit := g._sage.fan_position()-g._sage.position
	g._sage.take_hit(terrain.song_at_cue(66720.),1.)
	g._sage.set_time(terrain.song_at_cue(66720.))
	check(before_hit.distance_to(g._sage.fan_position()-g._sage.position)<.01,"airborne recoil starts from the actual pre-hit hand position")
	g._sage.set_time(terrain.song_at_cue(66785.))
	var flinch := g._sage.fan_position()
	g._sage.impacts.clear()
	g._sage.set_time(terrain.song_at_cue(66785.))
	check(flinch.distance_to(g._sage.fan_position())>8.,"a confirmed airborne hit carries through the fan arm")
	var start_y := g.terrain.ground_at(0)
	var climb_y := g.terrain.ground_at(terrain.song_at_cue(7000.))
	check(start_y-climb_y > 200 and g.terrain.flight_at(terrain.song_at_cue(8000.))>0.9 and g.terrain.flight_at(terrain.song_at_cue(9000.))<0.01, "mountain climb, treetop apex and landing")
	check(g.terrain.archer_perch(terrain.song_at_cue(9000.)).x-g.terrain.landing_near(terrain.song_at_cue(9000.)).x>60,"first archer stands on a separate perch within sword reach")
	var grounded := true
	var species := {}
	var shortest_tree := INF
	for tree: Dictionary in g.terrain.grove:
		var kind := int(tree["variant"])
		var root_pos: Vector2 = tree["root"]
		species[kind] = true
		grounded = grounded and g.terrain.soil.has(root_pos)
		if tree["landing"] != Vector2.INF:
			shortest_tree = minf(shortest_tree,root_pos.y-Vector2(tree["landing"]).y+12)
			var crown := root_pos + Vector2(0,12) + (Vector2(RouteTerrain.CROWNS[kind])-Vector2(RouteTerrain.ROOTS[kind]))*float(tree["scale"])
			grounded = grounded and crown.distance_to(tree["landing"]) < 0.1
	check(grounded and species.size()==4, "all tree roots share a soil vertex; four silhouettes and exact crown contacts")
	var standing_height := 340.0*182.0/(Ink.TRAVELER.get_height()/2.0)*g.player.scale.y
	check(shortest_tree/standing_height > 4.7,"smallest load-bearing crown to root is %.2f standing heroes" % (shortest_tree/standing_height))
	Conductor.song_time_ms = float(canopy_cue.note_data.time_ms)-220.
	g._process(1.)
	g.camera.force_update_scroll()
	g._process(0.)
	var badge_y := (canopy_cue.get_global_transform_with_canvas()*canopy_cue.cue_center()).y
	check(badge_y>=g.get_viewport_rect().size.y*.12 and g.terrain.bamboo[int(canopy_cue.note_data.id)]["mature"],"treetop bamboo has mature branches and its arrow clears the top edge")
	var airborne: Array[int] = []
	for stamp in [7040, 7500, 8000, 8550, 8920]:
		g.player.jump_phase = g.terrain.jump_phase_at(terrain.song_at_cue(stamp))
		airborne.append(g.player.current_pose())
	check(airborne == [Player.Pose.BRANCH_COIL, Player.Pose.AIR_RISE, Player.Pose.AIR_TUCK, Player.Pose.AIR_REACH, Player.Pose.LAND], "takeoff, rise, tuck, reach, landing follow route time")
	g.player.jump_phase = 0.5
	for dir: String in ["up","down","left","right"]:
		g.player.play_slash(dir)
		check(g.player.current_pose()==Player.AIR_CUTS[dir],"airborne blade pose "+dir)
	g.player._process(0.17)
	check(g.player.current_pose()==Player.Pose.AIR_TUCK,"post strike stays tucked in air")
	g.player.play_parry()
	check(g.player.current_pose()==Player.Pose.AIR_GUARD,"air guard keeps both feet raised")
	g.player.play_hurt()
	check(g.player.current_pose()==Player.Pose.AIR_RECOIL,"airborne damage uses airborne recoil")
	g.player.reset()
	var cuts := {}
	for dir: String in ["up", "left", "down", "right"]:
		g.player.play_slash(dir)
		cuts[g.player.current_pose()] = true
	g.player._process(0.17)
	check(cuts.size() == 4 and g.player.current_pose() == Player.Pose.SHEATHE, "four strike silhouettes return to recovery")
	g.player.set_hold_push(true, "right")
	g.player._process(0.12)
	Conductor.song_time_ms = Conductor.beat_grid.time_at(60.)
	var first_push := g.player.current_pose()
	Conductor.song_time_ms = Conductor.beat_grid.time_at(60.5)+.01
	check(first_push == Player.Pose.PUSH_LEFT and g.player.current_pose() == Player.Pose.PUSH_RIGHT, "push changes supporting foot on the half beat")
	g.player.play_hurt()
	check(g.player.current_pose() == Player.Pose.RECOIL, "miss uses recoil pose")
	g.player.reset()
	var ground_error := 0.0
	var boot_error := 0.0
	for stone in range(g.creek.landings.size()-1):
		var stamp := terrain.song_at_cue(48000.0+1000.0*stone)
		Conductor.song_time_ms = stamp
		g._process(1.0)
		var stance := g.creek.joints["AnkleL" if stone%2==0 else "AnkleR"]
		var sole := stance.to_global(Vector3.DOWN*g.creek.figure.ankle_height)
		boot_error = maxf(boot_error,absf(sole.y-g.creek.stones[stone].y))
		if stone>0:
			Conductor.song_time_ms = stamp+37
			g._process(1.)
			check(sole.distance_to(stance.to_global(Vector3.DOWN*g.creek.figure.ankle_height))<.018,"supporting foot holds the stone during weight transfer %d" % stone)
			Conductor.song_time_ms = stamp
			g._process(1.)
		ground_error = maxf(ground_error,g.player.global_position.distance_to(g.creek.project(g.creek.landings[stone])))
	check(boot_error<.025,"articulated boot sole meets stone height, max %.3f m" % boot_error)
	check(ground_error<2.0,"stone tops meet hero pivot across all sixteen contacts, max %.2f px" % ground_error)
	for stone in [2,3]:
		var stamp := terrain.song_at_cue(48000.+1000.*stone)
		var side := "L" if stone%2==0 else "R"
		var support_ankle := g.creek.joints["Ankle"+side]
		var toe_marker := g.creek.joints["Toe"+side]
		Conductor.song_time_ms = stamp+30.
		g._process(1./60.)
		var toe_at := toe_marker.global_position
		Conductor.song_time_ms = stamp+85.
		g._process(1./60.)
		check(toe_at.distance_to(toe_marker.global_position)<.025 and support_ankle.global_basis.z.y>.13 and absf(toe_marker.global_basis.z.y)<.04,
				"the %s heel rises on a planted forefoot before takeoff"%side)
		Conductor.song_time_ms = stamp+333.
		g._process(1./60.)
		var swing_ankle := g.creek.joints["AnkleR" if side=="L" else "AnkleL"]
		check(support_ankle.global_basis.z.y>.62 and swing_ankle.global_basis.z.y>.15 and swing_ankle.global_basis.z.y<.5,
				"the trailing %s boot points in flight while the leading boot unfolds"%side)
		Conductor.song_time_ms = terrain.song_at_cue(48000.+(stone+1)*1000.)-5.
		g._process(1./60.)
		check(absf(swing_ankle.global_basis.z.y)<.04,"the receiving boot levels on the next stone")
	Conductor.song_time_ms=creek_at[1]+1285.
	g._process(1.)
	var first_plant := g.creek.duel.joints["AnkleL"].global_position
	Conductor.song_time_ms=creek_at[1]+1318.
	g._process(1.)
	check(first_plant.distance_to(g.creek.duel.joints["AnkleL"].global_position)<.035,"fan master settles onto the intermediate stone without skating")
	check(g.terrain.jump_phase_at(terrain.song_at_cue(64500.))<0. and g.terrain.jump_phase_at(terrain.song_at_cue(65500.))<0.,"leaving the creek includes two seconds of grounded bank travel")
	var bank_point := g.terrain.landing_near(terrain.song_at_cue(64000.))
	var tree_point := g.terrain.landing_near(terrain.song_at_cue(68000.))
	var bank_is_grounded := true
	var tree_has_root := false
	for tree: Dictionary in g.terrain.grove:
		bank_is_grounded = bank_is_grounded and (tree["landing"] as Vector2).distance_to(bank_point)>1.
		tree_has_root = tree_has_root or (tree["landing"] as Vector2).distance_to(tree_point)<1.
	check(bank_is_grounded and tree_has_root and g.terrain.jump_phase_at(terrain.song_at_cue(67000.))>=0.,"the bank remains ground and a visible ascent reaches the first rooted canopy")
	var stages := []
	for time: float in [47000.,47400.,47900.,48600.,49400.,62800.,63600.,64300.]:
		Conductor.song_time_ms = terrain.song_at_cue(time)
		g._process(1.)
		var lens := g.creek.camera
		var on_film := lens.unproject_position(g.creek.foot)/Vector2(g.creek.view.size)
		var on_paper := (g.player.global_position-g.creek.area.position)/g.creek.area.size
		check(on_film.distance_to(on_paper)<.001,"camera and drawn traveler share the crossing foot at %.0f ms"%time)
		stages.append(g.creek.turn)
	check(stages[0]<stages[1] and stages[1]<stages[2] and stages[2]<stages[3] and stages[4]>.96 and stages[5]>stages[6] and stages[6]>stages[7],"lens turns while both banks are visible and unwinds on exit")
	Conductor.song_time_ms = terrain.song_at_cue(63700.)
	g._process(1.)
	for cue: NoteObject in g._note_nodes.values():
		if cue.note_data["time_ms"] == terrain.song_at_cue(64000.):
			check(cue.to_global(cue.cue_center()).x-g.player.global_position.x>=145.9,"far-bank parry preview clears the traveler's hat")
	var leaf_guard := leaf_guards[1]
	for lead: float in [-350.,-250.,85.]:
		var stamp := float(leaf_guard.note_data.time_ms) + lead
		Conductor.song_time_ms = stamp
		g._process(1./60.)
		var seal := leaf_guard.to_global(leaf_guard.cue_center())
		check(seal.x-g._sage.position.x>125. and leaf_guard.guard_position.distance_to(g.player.global_position)<100.,
			"leaf cue clears the landing silhouette and the volley still reaches the guard at %.0f ms"%stamp)
	Conductor.song_time_ms = terrain.song_at_cue(54000.)
	g._process(1.0)
	check(g.creek.turn>.99 and g.creek.depth_scale(g.creek.landings[9].x)<.59,"oblique chase foreshortens three landings ahead")
	var chase := (g.creek.camera.position-g.creek.foot)
	var azimuth := rad_to_deg(atan2(absf(chase.x),chase.z))
	var ahead := g.creek.project(g.creek.landings[9])-g.creek.project(g.creek.landings[6])
	check(azimuth>29 and azimuth<48 and ahead.x>150 and ahead.y < -115,"diagonal chase %.1f deg, future stones travel up-right" % azimuth)
	g.player.play_slash("left")
	check(g.player.current_pose()==Player.Pose.AIR_BACK,"landing input retains its blade pose")
	check(g.hud._judge_label.get_theme_font("font").has_char("良".unicode_at(0)),"Good grade uses a real brush glyph")
	check(g.creek.stones.size()==17 and g.creek.figure.visible and g.creek.view.own_world_3d and g.creek.mirror.get_world_3d()==g.creek.camera.get_world_3d(),"Blender stones and articulated traveler share a reflected 3D river")
	var actual := g.creek.camera.unproject_position(g.creek.figure.global_position)/Vector2(g.creek.view.size)
	check((g.creek.area.position+actual*g.creek.area.size).distance_to(g.player.global_position)<.1,"3D figure and rhythm cue share the live Camera3D")
	var grid: Array = g._accompaniment.grid["strength"]
	check(grid.size()>=floori(Conductor.beat_grid.beat_at(g._stream.get_length()*1000.)*2.)-1 and grid.slice(192,256).max()-grid.slice(192,256).min()>25,"recorded eighth-note dynamics vary across the creek")
	Conductor.song_time_ms = terrain.song_at_cue(64800.)
	g._process(1.0)
	check(g.creek.turn==0 and g.player.position.length()<.01,"side view and route pivot restored on far bank")
	check(g.creek.bank_wash==1. and g.creek.paper.visible and g.creek.paper.z_index<0
		and not g.creek.figure.visible and g.creek.traveler_2d_alpha==1.,"painted actors return in front of the same 3D river and pavilion")
	Conductor.song_time_ms = terrain.song_at_cue(69000.)
	g._process(1.)
	check(g.creek.bank_foreground==1. and g.creek.bank_wash==1. and g.creek.turn==0. and g.creek.painted_bank.visible and not g.creek.paper.visible and g.creek.view.render_target_update_mode==SubViewport.UPDATE_DISABLED and g.creek.reflected.render_target_update_mode==SubViewport.UPDATE_DISABLED,"the painted river takes over both live render targets on the far bank")
	var pin := g.creek.painted_bank.position+Vector2(g.creek.painted_bank.texture.get_size())*g.creek.painted_bank.scale*CreekCrossing.PAINTED_PIN
	var projected := g.creek.area.position+g.creek.camera.unproject_position(CreekCrossing.ROOF_PIN)/Vector2(g.creek.view.size)*g.creek.area.size
	check(pin.distance_to(projected)<32., "painted pavilion and 3D roof share the frame (%.1f px)"%pin.distance_to(projected))
	for t: float in [64000.,64500.,65400.,67500.,76000.]:
		Conductor.song_time_ms = terrain.song_at_cue(t)
		g._process(1.)
		check(g.creek.camera.position.y>1.3 and absf(g.creek.camera.basis.x.y)<.002,"bank lens clears the shore and keeps the horizon level at %.0f ms"%t)
	Conductor.song_time_ms = terrain.song_at_cue(82500.)
	g._process(1.)
	check(not g.creek.paper.visible and g.creek.view.render_target_update_mode==SubViewport.UPDATE_DISABLED,"the river stops rendering beyond the bank")
	g._reset_notes(creek_at[0])
	var duel := g.creek.duel
	var dao := g.creek.joints["Dao"]
	var wrist := g.creek.joints["WristR"]
	var grip_mount := wrist.global_transform.affine_inverse()*dao.global_transform
	check(duel.contacts.size()==3 and duel.slots==PackedInt32Array([5,9,13]) and duel.fan.get_blend_shape_count()==1,"three authored stone encounters use a folding 3D fan")
	Conductor.song_time_ms = terrain.song_at_cue(51000.)
	g._process(1.)
	var rest_torso := duel.joints["Torso"]
	var back_hand := rest_torso.to_local(duel.joints["WristL"].global_position)
	var fan_hand := rest_torso.to_local(duel.joints["WristR"].global_position)
	check(back_hand.z>.09 and fan_hand.z<-.12 and fan_hand.y>.10,"resting fan master holds one hand behind the waist and supports the fan in front")
	check(duel.fan.get_blend_shape_value(0)<.01,"the resting fan is open across the chest")
	var previous_repose_hand := rest_torso.to_local(duel.joints["WristL"].global_position)
	var repose_hand_step := 0.
	var repose_step_time := 0.
	var back_wrist_bend := 0.
	for frame in range(1,241):
		Conductor.song_time_ms = terrain.song_at_cue(51000.)+frame*1000./120.
		g._process(1./120.)
		var hand := rest_torso.to_local(duel.joints["WristL"].global_position)
		var free_hand := duel.joints["WristL"]
		var free_forearm := free_hand.global_position-duel.joints["ElbowL"].global_position
		back_wrist_bend=maxf(back_wrist_bend,free_forearm.angle_to(-free_hand.global_basis.y))
		var travel_step := hand.distance_to(previous_repose_hand)
		if travel_step>repose_hand_step:
			repose_hand_step = travel_step
			repose_step_time = Conductor.song_time_ms
		previous_repose_hand = hand
	check(repose_hand_step<.06,"the hand leaves the resting pose continuously, max 120 Hz step %.3f m at %.1f ms"%[repose_hand_step,repose_step_time])
	check(rad_to_deg(back_wrist_bend)<30.,"fan master's resting hand follows the forearm behind his back")
	var minimum_flex := PI
	var side_bend := 0.
	var elbow_marker := g.creek.joints["ElbowR"]
	for beat in duel.contacts:
		for step in range(-12,19):
			Conductor.song_time_ms = beat+step*1000./60.
			g._process(1./60.)
			var arm_direction := elbow_marker.basis*wrist.position.normalized()
			minimum_flex = minf(minimum_flex,atan2(-arm_direction.z,-arm_direction.y)-atan2(-wrist.position.z,-wrist.position.y))
			side_bend = maxf(side_bend,absf(arm_direction.x))
		Conductor.song_time_ms = beat
		g._process(1.)
		var planted := duel.perches[duel.slots[duel.contacts.find(beat)]]
		check(duel.body.position.distance_to(planted)<.002 and g.creek.foot.distance_to(planted)>1.3,"fan master stands on his own stone at %.0f ms"%beat)
		check(duel.fan.get_parent()==duel.joints["WristR"] and (duel.joints["WristR"].global_transform*duel.fan.transform).is_equal_approx(duel.fan.global_transform),"fan stays aligned with the gripping wrist at %.0f ms"%beat)
		var planted_foot := duel.joints["AnkleL"].global_position
		Conductor.song_time_ms = beat+150.
		g._process(1./60.)
		check(planted_foot.distance_to(duel.joints["AnkleL"].global_position)<.025,"fan master transfers weight without sliding his planted foot")
	check(minimum_flex>.12 and side_bend<.052,"sword elbow bends forward in its hinge plane through all three exchanges")
	Conductor.song_time_ms = (creek_at[0]-160.)
	g._process(1.0)
	g.camera.force_update_scroll()
	await frames(4)
	await shot("斜向踏溪")
	swipe(g,8,creek_at[0]+GameManager.get_perfect_window_ms()+18,"right")
	g._process(1.0)
	check(duel.hit_beat==creek_at[0] and duel.hit_ms==Conductor.song_time_ms,"the actual Good input starts the fan master's recoil")
	var blade_gap := cutting_distance(g.creek)
	check(blade_gap<.035,"late Good meets the fan on the actual curved cutting edge, separation %.4f m"%blade_gap)
	check((wrist.global_transform*grip_mount).is_equal_approx(dao.global_transform),"blade contact preserves the modeled hilt position and angle in the palm")
	var skin := g.creek.figure.skeleton
	var grip_center := skin.to_global(skin.get_bone_global_pose(skin.find_bone("Grip.R")).origin)
	check(grip_center.distance_to(dao.to_global(Vector3(0,0,.018)))<.004,"the dressed hand closes on the actual handle at contact")
	g.camera.force_update_scroll()
	await get_tree().create_timer(.165).timeout
	check(g.hud._judge_label.text=="良","late creek swipe produces Good on screen")
	var verdict_center := g.hud._judge_label.get_global_transform_with_canvas()*(g.hud._judge_label.size*.5)
	check(verdict_center.distance_to(g.get_viewport_rect().size*Vector2(.5,.24))<1.0 and InkVerdict.EM>=195,"enlarged brush verdict sits on the horizontal centerline above the route")
	check(not g.hud._hint.visible and g.hud._judge_detail_label.text.is_empty(),"no repeated instruction or grade subtitle on a successful crossing")
	await shot("踏溪良判")
	g.hud._judge_timer = 0.0
	g.hud._judge_label.modulate.a = 0.0
	g.hud._judge_detail_label.modulate.a = 0.0
	# Review the final exchange both without input and through the touch path.
	g._reset_notes((creek_at[2]-200.))
	for t: float in [(creek_at[2]-300.),creek_at[2],(creek_at[2]+160.)]:
		Conductor.song_time_ms = t
		g._process(1./60.)
	check(g.creek.camera.fov>36.5 and duel.hit_beat<0,"third exchange holds the two-shot until the player connects")
	g._reset_notes((creek_at[2]-200.))
	Conductor.song_time_ms = (creek_at[2]-20.)
	g._process(1./60.)
	swipe(g,10,creek_at[2],"right")
	for elapsed: float in [0.,66.,133.,200.,350.,550.,800.]:
		Conductor.song_time_ms = creek_at[2]+elapsed
		g._process(1./60.)
		var lens := g.creek.camera
		var size_px := Vector2(g.creek.view.size)
		var left := lens.unproject_position(g.creek.joints["Head"].global_position)/size_px
		var right := lens.unproject_position(duel.joints["Head"].global_position)/size_px
		if elapsed<=200.:
			check(left.x>.07 and left.x<right.x-.12 and right.x<.93 and minf(left.y,right.y)>.08 and maxf(left.y,right.y)<.9,"close camera keeps both faces separated at +%.0f ms, hero %s master %s"%[elapsed,left,right])
			if elapsed==200.: await shot("第三击近景边界")
		if elapsed==133.:
			check(lens.fov<32.5 and is_equal_approx(lens.fov,g.creek.mirror.fov),"landed third strike takes the close-up and river reflection together")
		if elapsed==800.:
			check(lens.fov>40.9,"close-up returns to the chase before the next landing")
		for cue: NoteObject in g._note_nodes.values():
			var eta := float(cue.note_data["time_ms"])-Conductor.song_time_ms
			if cue.note_data["enemy_type"]=="stone" and eta>0. and eta<=650.:
				var badge := (cue.to_global(cue.cue_center())-g.creek.area.position)/g.creek.area.size
				check(Rect2(.045,.075,.91,.85).has_point(badge),"next stone stays inside the frame at +%.0f ms"%elapsed)
	for beat in duel.contacts:
		g._reset_notes(beat-180.)
		Conductor.song_time_ms = beat-30.
		g._process(1./60.)
		swipe(g,11,beat,"right")
		var widest := 0.
		var wrist_bend := 0.
		for elapsed: float in [0.,8.,16.,24.,32.]:
			Conductor.song_time_ms = beat+elapsed
			g._process(1./120.)
			widest = maxf(widest,cutting_distance(g.creek))
			wrist_bend = maxf(wrist_bend,rad_to_deg(Vector3.DOWN.angle_to(-wrist.basis.y)))
		check(duel.hit_beat==beat and widest<.035 and wrist_bend<30.,"%.0f ms edge stays on fan through impact, max %.4f m, wrist %.1f deg"%[beat,widest,wrist_bend])
		if beat==creek_at[1]:
			var gust: Vector4 = g.creek.water.get_shader_parameter(&"fan_sweep")
			check(is_equal_approx(gust.z,creek_at[1]*.001),"a confirmed second exchange sends a fan ripple to the water")
			g.creek.splash(g.path_follow.position,1.)
			g._reset_notes(47000.)
			gust = g.creek.water.get_shader_parameter(&"fan_sweep")
			var splash: Vector4 = g.creek.water.get_shader_parameter(&"hit")
			check(gust.z<0. and splash.z<0.,"rewinding the creek clears fan and landing ripples")
	var largest_turn := Vector3.ZERO
	for start: float in [53420.,54080.,57420.,58720.]:
		g._reset_notes(start)
		var previous: Array[Quaternion] = []
		for frame in 18:
			Conductor.song_time_ms=terrain.song_at_cue(start)+frame*(1000./120.)
			g._process(1./120.)
			var current: Array[Quaternion] = [g.creek.figure.quaternion,duel.fan.global_basis.orthonormalized().get_rotation_quaternion(),g.creek.camera.quaternion]
			if frame>0:
				for k in 3: largest_turn[k]=maxf(largest_turn[k],rad_to_deg(previous[k].angle_to(current[k])))
			previous=current
	check(largest_turn.x<7. and largest_turn.y<12. and largest_turn.z<2.,"recovery and retreat keep traveler, fan and camera continuous at 120 Hz: %s deg"%largest_turn)
	g._reset_notes(terrain.song_at_cue(8350.))
	check(duel.hit_ms<0,"seeking clears the fan contact")
	var clock_untouched := Conductor.song_time_ms
	for contact_beat in duel.contacts:
		duel.hit_ms=contact_beat
		duel.hit_beat=contact_beat
		var previous_time := contact_beat-1.
		var monotonic := true
		for elapsed in 241:
			var wall_time := contact_beat+elapsed
			var animation_time := duel.visual_time(wall_time)
			monotonic = monotonic and animation_time>=previous_time and animation_time<=wall_time and wall_time-animation_time<=58.001
			previous_time=animation_time
		check(monotonic and is_equal_approx(duel.visual_time(contact_beat+220.),contact_beat+220.),"contact %.0f holds only animation, advances monotonically and catches up by 220 ms"%contact_beat)
	check(Conductor.song_time_ms==clock_untouched,"three visual hit holds leave the music clock untouched")
	duel.hit_ms=-10000.
	duel.hit_beat=-10000.
	Conductor.song_time_ms = terrain.song_at_cue(8350.)
	g._process(1.0)
	g.camera.force_update_scroll()
	await frames(4)
	await shot("松梢跃进")
	g._reset_notes(0)
	Conductor.song_time_ms = (first_hit-270.)
	g.judge_engine.set_process(true)
	g._process(0.2)
	g.camera.force_update_scroll()
	await frames(3)
	await shot("竹溪演奏")
	# Input is delivered to the same viewport as the HUD and the game.
	g._reset_notes(0)
	Conductor.song_time_ms = 1000.
	var button := g.hud.find_children("*","Button",true,false)[0] as Button
	button.grab_focus()
	for code: Key in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:
		key(code,true)
		check(g.player._slash_dir==TouchInputManager.KEY_DIRECTIONS[code] and g.judge_engine.score==0,"unscored keyboard cut "+g.player._slash_dir)
		g.player._process(.03)
		var timer := g.player._state_timer
		key(code,true,true)
		check(g.player._state_timer==timer and g.touch_input.has_valid_parry_hold(1000.)==-1,"repeat cannot restart strike or guard")
		key(code,false)
	key(KEY_SPACE,true)
	check(g.touch_input.has_valid_parry_hold(1000.)==-KEY_SPACE and not Conductor.is_paused,"space guards while HUD has focus")
	Conductor.song_time_ms=2501.
	g.touch_input._process(0.)
	check(g.touch_input.has_valid_parry_hold(2501.)==-1 and g.touch_input.is_any_parry_expired(),"early keyboard guard expires")
	key(KEY_SPACE,false)
	check(not g.player._guard_held,"key release lowers guard")
	Conductor.song_time_ms=first_hit
	key(KEY_DOWN,true)
	key(KEY_DOWN,false)
	check(g.judge_engine.miss_count==1 and not is_finite(g.terrain.bamboo[1]["severed"]),"wrong direction leaves bamboo standing")
	g._reset_notes(0)
	Conductor.song_time_ms=float(first_hold.time_ms)
	key(KEY_S,true)
	tap_key(KEY_BACKSPACE)
	check(g.hud._resume_btn.has_focus() and Conductor.is_paused, "Backspace pauses on Resume")
	key(KEY_S,false)
	tap_key(KEY_ENTER)
	check(not Conductor.is_paused and g.judge_engine.miss_count==1 and not g.touch_input.is_pointer_down(-KEY_S),"Enter resumes and settles the held letter released during pause once")
	g._reset_notes(0)
	Conductor.song_time_ms=first_hit
	# Tap and drag through the viewport's normal touch route.
	Conductor.song_time_ms = first_hit
	var bamboo_cue: NoteObject = g._note_nodes[1]
	bamboo_cue._process(0.)
	check(bamboo_cue._cue_ring.is_visible_in_tree(),"the live bamboo cue shows its direction ring")
	var finger := InputEventScreenTouch.new()
	finger.index = 8
	finger.pressed = true
	finger.position = Vector2(750,760)
	get_viewport().push_input(finger,true)
	var drag := InputEventScreenDrag.new()
	drag.index = 8
	drag.position = Vector2(840,760)
	drag.relative = Vector2(90,0)
	get_viewport().push_input(drag,true)
	finger.pressed = false
	get_viewport().push_input(finger,true)
	check(g.judge_engine.score >= 1000 and g.terrain.bamboo[1]["severed"]==first_hit, "viewport touch cuts first planted bamboo")
	bamboo_cue._process(0.)
	check(bamboo_cue.visible and not bamboo_cue._cue_ring.visible,"the ring clears on contact while the bamboo reacts")
	await frames(8)
	await shot("墨笔命中")
	key(KEY_ESCAPE,true)
	key(KEY_ESCAPE,true,true)
	key(KEY_ESCAPE,false)
	check(Conductor.is_paused and g.hud._pause_panel.visible and not g.touch_input.input_enabled, "Escape freezes play and ignores held-key repeats")
	await get_tree().create_timer(.24).timeout
	await shot("暂停册页")
	g.hud.practice_requested.emit()
	key(KEY_ESCAPE,true)
	key(KEY_ESCAPE,false)
	check(g.hud._pause_panel.visible and not g.hud._practice_panel.visible and Conductor.is_paused,"Escape in the practice list returns to pause")
	g.hud.practice_requested.emit()
	g.hud.practice_selected.emit(0,0.5)
	await SceneLoader.scene_revealed
	await frames()
	g = get_tree().current_scene
	terrain = g.terrain
	check(Conductor.speed == 0.5 and g.judge_engine.notes.back()["time_ms"] < g._phrases[0].end_ms, "slow practice filters phrase")
	Conductor.song_time_ms = terrain.song_at_cue(16005.)
	g._process(0.0)
	check(Conductor.song_time_ms < 100 and SaveManager.cleared == 0, "practice loops without reward")
	g._on_retry_requested()
	await SceneLoader.scene_revealed
	await frames()
	g = get_tree().current_scene
	terrain = g.terrain
	g._rewind(3,false)
	Conductor.song_time_ms = terrain.song_at_cue(48000.)
	g._process(0.1)
	Conductor.song_time_ms = terrain.song_at_cue(48220.)
	g.judge_engine._process(0.0)
	await get_tree().create_timer(0.85).timeout
	check(Conductor.song_time_ms < terrain.song_at_cue(48000.) and g.judge_engine.hp < 100 and g.judge_engine.score == 0,"water penalty rewinds phrase")
	g._on_retry_requested()
	await SceneLoader.scene_revealed
	await frames()
	var valley_traveler := ""
	var learned_rhythms: Array[PackedByteArray] = []
	for chapter in range(6):
		g = get_tree().current_scene as GameStage
		if g.story:
			g.story.skip.pressed.emit()
			await get_tree().create_timer(.33).timeout
		var j := g.judge_engine
		var chart := g._chart_data
		var bars := g.hud._rhythm_bars
		var lesson := bars.slice(2, 4)
		check(bars.slice(0, 2) == lesson and float(chart["notes"][0]["time_ms"]) >= Conductor.beat_grid.time_at(8.)-.5,
			"chapter %d demonstrates the opening rhythm before accepting the first strike" % (chapter + 1))
		if lesson[0] == lesson[1]:
			lesson.resize(1)
		check(not learned_rhythms.has(lesson), "chapter %d introduces a distinct rhythm" % (chapter + 1))
		learned_rhythms.append(lesson)
		for rhythm in learned_rhythms:
			var heard_again := false
			for bar in range(8, bars.size() - rhythm.size() + 1):
				if bars.slice(bar, bar + rhythm.size()) == rhythm:
					heard_again = true
					break
			check(heard_again, "chapter %d reprises rhythm %s after its opening phrase" % [chapter + 1, rhythm])
		if chapter==0 and visual:
			valley_traveler=g.creek.figure.scene_file_path
		if chapter>0 and visual:
			var passage := g._passage
			check(passage.hero.traveler.scene_file_path==valley_traveler,"chapter %d instances the creek's split, skinned traveler"%(chapter+1))
			var area := Rect2(g.camera.get_screen_center_position()-g.get_viewport_rect().size*.5,g.get_viewport_rect().size)
			var feet := g.path_follow.position
			var expected := feet-area.position
			passage.set_time(0.,area,feet)
			check(g._chapter_paper.visible and g.terrain.visible and g.player.visible and not passage.printing.visible and not passage.hero.visible,"chapter %d opens on painted paper, terrain and figures"%(chapter+1))
			check(passage.world.render_target_update_mode==SubViewport.UPDATE_DISABLED and passage.reflection.render_target_update_mode==SubViewport.UPDATE_DISABLED,"chapter %d sleeps both 3D viewports on paper"%(chapter+1))
			for shot_range: Vector4 in passage.depth_shots:
				var start := shot_range.x
				passage.set_time(start,area,feet)
				check(passage.project_actor(feet).distance_to(expected)<.25,"chapter %d enters from the original ink footprint at %.0f ms"%[chapter+1,start])
				passage.set_time(lerpf(start,shot_range.y,.65),area,feet)
				check(g._chapter_paper.visible and passage.printing.visible and g.terrain.visible and passage.coverage>0. and passage.coverage<1.,"chapter %d reveals the same route across paper and perspective"% (chapter+1))
				var opacity := 1.-g.player.modulate.a
				var inked_together := true
				for ink in passage.hero.inks:
					inked_together=inked_together and is_equal_approx(float(ink.get_shader_parameter("page_opacity")),opacity)
				check(inked_together,"chapter %d clothes and equipment take over together from the ink sprite"%(chapter+1))
				check((feet+g.player.position).distance_to(passage.project_point(passage.hero.position))<.25,"chapter %d keeps a common projected foot in the wipe"%(chapter+1))
				passage.set_time(shot_range.y,area,feet)
				check(not g.player.visible and not g.terrain.visible and not g._chapter_paper.visible and passage.hero.visible and passage.turning,"chapter %d fully orbits into the charted encounter at %.0f ms"%[chapter+1,start])
				if shot_range.w<chart.phrases[-1].end_ms:
					passage.set_time(shot_range.w,area,feet)
					check(g.player.visible and g.terrain.visible and g._chapter_paper.visible and not passage.printing.visible and passage.project_actor(feet).distance_to(expected)<.25,"chapter %d returns to its actual painted landing"%(chapter+1))
			var covered := true
			var jumps := 0
			for span in g.terrain.spans:
				if span.kind=="bridge":
					for t: float in [span.a,lerpf(span.a,span.b,.5),span.b]:
						passage.set_time(t,area,feet)
						covered=covered and passage.coverage==1.
				elif chapter==2 and span.kind=="scaffold":
					passage.set_time(lerpf(span.a,span.b,.5),area,feet)
					covered=covered and passage.coverage==(0. if jumps==0 else 1.)
					jumps+=1
			check(covered,"chapter %d every bridge is in depth; only the first stockade leap stays on paper"%(chapter+1))
			if chapter>=4:
				passage.set_time(g.terrain.song_at_cue(119750.),area,feet)
				if chapter==4:
					var rim := passage.upper_step.global_position
					var pier := passage.lower_step.global_position
					var deck := passage.ferry_deck.global_position
					passage.set_time(g.terrain.song_at_cue(CampaignPassage.FERRY_TAKEOFF_MS),area,feet)
					check(passage.hero.lowest_sole("R").distance_to(rim)<.24 and absf(passage.hero.lowest_sole("R").y-rim.y)<.005,"traveler pushes off the upper board beyond the bridge parapet")
					var outside := Vector2(pier.x-rim.x,pier.z-rim.z).normalized()
					var inward := 0.
					for tick in 47:
						var stamp := lerpf(CampaignPassage.FERRY_TAKEOFF_MS,CampaignPassage.FERRY_PIER_CONTACT_MS,tick/46.)
						passage.set_time(g.terrain.song_at_cue(stamp),area,feet)
						var relative := passage.hero.position-rim
						if relative.y<-.08: inward=maxf(inward,-Vector2(relative.x,relative.z).dot(outside))
					check(inward<.01,"descent stays outside the stone bridge face")
					passage.set_time(g.terrain.song_at_cue(CampaignPassage.FERRY_PIER_CONTACT_MS),area,feet)
					var lead := passage.hero.lowest_sole("L")
					check(lead.distance_to(pier)<.35 and absf(lead.y-pier.y)<.005,"the leading boot lands on the modeled pier")
					var anchor := passage.hero.rig["AnkleL"].global_position
					passage.set_time(g.terrain.song_at_cue(CampaignPassage.FERRY_DECK_CONTACT_MS),area,feet)
					var step := passage.hero.lowest_sole("R")
					var support := passage.hero.rig["AnkleL"].global_position
					check(absf(step.y-deck.y)<.005 and Vector2(anchor.x,anchor.z).distance_to(Vector2(support.x,support.z))<.006,"the lead foot stays planted while the other steps down to the ferry")
					passage.set_time(g.terrain.song_at_cue(119960.),area,feet)
					check(passage.hero.position.distance_to(deck)<.015 and absf(passage.hero.lowest_sole("L").y-deck.y)<.005,"daytime traveler finishes with both boots aboard the waiting ferry")
					var hand_gap := 0.
					var head_spacing := 1.
					for tick in 8:
						var stamp := g.terrain.song_at_cue(119820.+tick*20.)
						var at := g.terrain.curve.sample_baked(g.terrain.sample_distance(stamp))
						passage.set_time(stamp,Rect2(at-Vector2(area.size.x*g._get_camera_anchor_x(stamp),area.size.y*.65),area.size),at)
						var host := passage.porters[1]
						passage.hero.finish_hero_pose(stamp,g.player)
						var skeleton := passage.hero.traveler.skeleton
						var middle_finger := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("Middle2.R")).origin)
						# Surface point where the boatman's left hand cradles the middle phalanx.
						var contact_surface := host.rig["WristL"].to_global(Vector3(.00301,-.09735,-.01345))
						hand_gap=maxf(hand_gap,middle_finger.distance_to(contact_surface))
						var head := passage.lens.unproject_position(passage.hero.rig["Head"].global_position)
						var other_head := passage.lens.unproject_position(host.rig["Head"].global_position)
						var height := head.distance_to(passage.lens.unproject_position(passage.hero.position))
						head_spacing=minf(head_spacing,absf(other_head.x-head.x)/height)
					check(hand_gap<.035,"traveler's right middle finger meets the boatman's left hand: %.3f m"%hand_gap)
					check(head_spacing>.34,"boarding holds two readable profiles: %.3f of the traveler's projected height"%head_spacing)
				else:
					check(passage.hero.visible and passage.printing.visible and not g.player.visible and passage.hero.position.distance_to(passage.point(g.terrain.curve.sample_baked(g.terrain.sample_distance(g.terrain.song_at_cue(118430.)))))<.02,"the final camera stays with the stopped traveler while the child catches up")
					var separation := passage.porters[1].position.distance_to(passage.hero.position)
					check(separation>.70 and separation<1.30,"child comes to rest within reach with a distinct silhouette: %.3f m"%separation)
					var hand_gap := 0.
					for tick in 8:
						var stamp := g.terrain.song_at_cue(119850.+tick*18.)
						passage.set_time(stamp,area,feet)
						passage.hero.finish_hero_pose(stamp,g.player)
						var skeleton := passage.hero.traveler.skeleton
						var offered := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("Middle3.L")).origin)
						var accepted := passage.porters[1].offered_palm("R")
						hand_gap=maxf(hand_gap,offered.distance_to(accepted))
					check(hand_gap<.035,"the child's right hand holds the traveler's left middle finger on the final beat: %.4f m"%hand_gap)

		for raw: Dictionary in chart["notes"]:
			var t := float(raw["time_ms"])
			var n: Dictionary = j.notes[int(raw["id"])-1]
			Conductor.song_time_ms = t-25
			g._update_active_phrase(t)
			j._process(0)
			var kind := str(n["type"])
			if chapter == 0 and str(raw["type"]) == "slash" and t >= g.terrain.song_at_cue(80000.) and t < g.terrain.song_at_cue(112000.):
				check(kind == ("slash" if t < g.terrain.song_at_cue(96000.) else "frenzy"), "first chapter replay teaches the correct form at %d" % int(t))
			kinds[kind] = true
			var tid := 1
			match kind:
				"note":
					if chapter==0: key_strike(t,raw["dir"])
					else: swipe(g,tid,t,str(raw["dir"]))
				"hold":
					if chapter==0: key_strike(t,raw["dir"],true)
					else: swipe(g,tid,t,str(raw["dir"]),true)
					Conductor.song_time_ms = t + float(n["duration_ms"])-5
					j._process(0)
					var tail := InputEventScreenDrag.new()
					tail.index = tid
					tail.position = Vector2(800,700)+direction(str(raw["dir"]))*90+direction(str(raw["end_note_dir"]))*90
					if chapter==0:
						if raw["dir"]==raw["end_note_dir"]: key(STRIKE_KEYS[raw["dir"]],false)
						key_strike(Conductor.song_time_ms,raw["end_note_dir"])
						key(STRIKE_KEYS[raw["dir"]],false)
					else:
						g.touch_input._unhandled_input(tail)
						touch(g,tid,false)
				"parry":
					if chapter==0: key(KEY_SPACE,true)
					else: touch(g,tid,true)
					for step: Dictionary in n["volley"]:
						Conductor.song_time_ms = step["time_ms"]
						j._process(0)
					if chapter==0: key(KEY_SPACE,false)
					else: touch(g,tid,false)
				"slash":
					for h: Dictionary in n["sub_hits"]:
						if chapter==0 and t==g.terrain.song_at_cue(80000.):
							Conductor.song_time_ms = h["time_ms"]
							g._process(1.0)
						if chapter==0: key_strike(h["time_ms"],h["dir"])
						else: swipe(g,tid,h["time_ms"],h["dir"])
					if chapter==0 and t==g.terrain.song_at_cue(80000.):
						check(g._combat_ink.strokes[-1]["final"],"silver last sub-hit triggers the finishing stroke")
						Conductor.song_time_ms += 72
						await frames(3)
						await shot("银斩收锋")
					j._process(0)
				"frenzy":
					for k in range(int(n["fever_max_taps"])):
						var offsets: Array = n["roll_offsets_ms"]
						Conductor.song_time_ms = t+(k*65 if offsets.is_empty() else float(offsets[k]))
						if chapter==0 and t==g.terrain.song_at_cue(96000.): g._process(1.0)
						j._process(0)
						if chapter==0: key_strike(Conductor.song_time_ms,"right")
						else:
							touch(g,tid,true)
							touch(g,tid,false)
					if chapter==0 and t==g.terrain.song_at_cue(96000.):
						check(g._combat_ink.strokes[-1]["final"],"gold cap tap triggers one finishing burst")
						check(n["roll_played"].size()==n["roll_offsets_ms"].size(),"each performed roll accent lands in its authored musical slot")
						Conductor.song_time_ms += 72
						await frames(3)
						await shot("金斩交锋")
			if j.is_defeated:
				break
		check(not j.is_defeated and j.miss_count == 0 and j.score>10000, "chapter %d performance score %d misses %d" % [chapter+1,j.score,j.miss_count])
		if chapter == 0:
			Conductor.song_time_ms = g.terrain.song_at_cue(80000.)
			g._process(1.0)
			check(g._sage.position.distance_to(g.path_follow.position)<145.,"duelist reaches blade distance on the written strike")
			Conductor.song_time_ms = g.terrain.song_at_cue(118240.)
			g._process(1.)
			var summit_plant := g._sage.position
			Conductor.song_time_ms = g.terrain.song_at_cue(118800.)
			g._process(1.)
			check(g._sage.position.distance_to(summit_plant)<.01, "summit bow holds the final landing")
			check(g._sage.bow_progress > .99 and g.player.saluting, "sage closes the fan and hero sheathes at the summit")
			await get_tree().create_timer(0.75).timeout
			await shot("隐士收招")
			Conductor.set_process(true)
			Conductor.seek_to(g._phrases[-1].end_ms-350.)
			await get_tree().create_timer(0.95).timeout
			check(g._stage_cleared and not Conductor.is_playing,"natural end of valley audio opens the result")
			Conductor.set_process(false)
		else:
			Conductor.stop_song()
			g._on_song_finished()
		check(SaveManager.cleared == chapter+1 and g.hud._casket.visible, "chapter %d reward saved before opening" % (chapter+1))
		check(g.hud._casket.chapter==chapter and g.hud.seal_chapter==chapter,
			"chapter %d uses its seal on the ink gauge and the casket" % (chapter+1))
		await frames(3)
		if chapter == 0: await shot("点匣前")
		if chapter == 0:
			click_control(g.hud._casket)
		else:
			tap_key(KEY_ENTER)
		check(g.hud._casket.screening and not g.hud._next.visible,"the selected casket opens on click or Enter")
		if chapter == 0:
			await get_tree().create_timer(.53).timeout
			await shot("开匣中段")
			await get_tree().create_timer(1.15).timeout
			check(g.hud._casket.opened > .99 and g.hud._casket.caption == Campaign.REWARDS[0],"Blender shot reveals the first seal after the last frame")
			await shot("开匣显符")
			await get_tree().create_timer(.80).timeout
			check(g.hud._next.visible and not g.hud._casket.screening,"result navigation returns after the film")
			check(g.hud._casket.unfolded==1.0 and g.hud._reward_detail.visible,"the collected print and its meaning stay on the result page")
			await shot("竹叶符入匣")
			var first_score := int(SaveManager.best_scores["valley"])
			g._on_retry_requested()
			await SceneLoader.scene_revealed
			await frames()
			g = get_tree().current_scene
			GameManager.set_auto_fever(false)
			g._reset_notes(g.terrain.song_at_cue(80000.))
			var silver: Dictionary = g.judge_engine.notes[0]
			Conductor.song_time_ms = float(silver.time_ms)+220.
			g.judge_engine._process(0)
			var second: Dictionary = silver["sub_hits"][1]
			swipe(g,1,second["time_ms"],second["dir"])
			check(silver["sub_hits"][0]["state"]=="missed" and second["state"]=="hit","missing the first slash preserves the second sub-hit")
			g._reset_notes(g.terrain.song_at_cue(96000.))
			Conductor.song_time_ms = g.terrain.song_at_cue(96000.)
			g._update_active_phrase(g.terrain.song_at_cue(96000.))
			g.judge_engine._process(0)
			check(g.judge_engine.notes[0]["type"]=="slash" and g.hud._fever_orb.mouse_filter==Control.MOUSE_FILTER_STOP,"manual replay waits for the full ink orb")
			click_control(g.hud._fever_orb)
			g.judge_engine._process(0)
			check(g.judge_engine.notes[0]["type"]=="frenzy","manual ink orb converts the replay to gold")
			var roll: Dictionary = g.judge_engine.notes[0]
			for stamp: float in [g.terrain.song_at_cue(96000.), g.terrain.song_at_cue(96000.)+48., g.terrain.song_at_cue(96000.) + float(roll["roll_offsets_ms"][1])]:
				Conductor.song_time_ms = stamp
				touch(g,1,true)
				touch(g,1,false)
			check(roll["frenzy_taps"]==3 and roll["roll_played"].size()==2,"free taps retain score while a written accent sounds only once")
			GameManager.set_auto_fever(true)
			Conductor.set_process(true)
			Conductor.seek_to(g._phrases[-1].end_ms-300.)
			g.judge_engine.set_process(false)
			await get_tree().create_timer(0.9).timeout
			check(not g.hud._casket.visible and SaveManager.cleared==1 and int(SaveManager.best_scores["valley"])==first_score,"repeat clear keeps the record and awards no second seal")
			Conductor.set_process(false)
		else:
			tap_key(KEY_BACKSPACE)
			check(g.hud._reward_detail.visible and not g.hud._casket.screening,"Backspace finishes the reveal on its own result page")
		if g.story:
			g.story.skip.pressed.emit()
			await get_tree().create_timer(.33).timeout
		check(g.hud._next.has_focus(),"continue is focused on the revealed or repeat result")
		tap_key(KEY_ENTER)
		await SceneLoader.scene_revealed
		await frames()
		if chapter < 5:
			tap_key(KEY_ENTER)
			await SceneLoader.scene_revealed
			await frames()
	check(kinds.size() == 5,"all five note types")
	SaveManager.load_data()
	check(SaveManager.cleared == 6 and SaveManager.best_scores.size() >= 6, "six chapters persisted")
	menu = get_tree().current_scene
	check(not menu.sheet.get_children().any(func(entry: Node) -> bool: return entry is Button and entry.text.contains("无尽")),
		"completed profiles do not expose endless mode on the main menu")
	GameManager.play_chapter(5, true)
	await SceneLoader.scene_revealed
	await frames()
	var endless_stage := get_tree().current_scene as EndlessStage
	var music := endless_stage.score
	check(music.frames.size() == music.rate * 120, "YuE2 chase loop is exactly 120 seconds")
	g = endless_stage.stage
	Conductor.set_process(true)
	if endless_stage.current_boat < 0: await Conductor.section_changed
	check(endless_stage.current_boat == 0 and g.judge_engine.notes[0]["time_ms"] == 2000., "first vault is playable two seconds into the score")
	Conductor.set_process(false)
	g.judge_engine.score = 4500
	g.judge_engine.combo = 12
	var story_before := SaveManager.reached.duplicate()
	for mark: Dictionary in g.judge_engine.notes: mark["state"] = "completed"
	for pier: float in EndlessStage.PIER_ENDS:
		endless_stage._settle_piers(pier)
		endless_stage._settle_piers(pier)
	check(endless_stage.boats_sent == 3 and g.hud._harbor_exit.visible, "each pier counts once before the harbor")
	Conductor.song_time_ms = 0.
	endless_stage._enter_river(1,5)
	check(g.judge_engine.score == 4500 and g.judge_engine.combo == 12 and not g.hud._harbor_exit.visible,
		"continuing from the harbor preserves score and combo")
	check(int(g.judge_engine.notes[0]["id"]) > 2000, "contiguous loop loads a later chart on the same stage")
	var end_score: int = g.judge_engine.score
	var end_hp: float = g.judge_engine.hp
	g.judge_engine._apply_miss(1,"试验","note","right",100,Conductor.song_time_ms)
	check(g.judge_engine.shield_used and g.judge_engine.hp == end_hp,"shield blocks first damage")
	check(g.hud._judge_detail_label.text.contains("护心符") and g.hud._judge_detail_label.text.contains("续势符"),"both seals are named when a shielded miss retains combo bonus")
	for drop in g.judge_engine.boat_tier:
		g.judge_engine._apply_miss(1,"试验","note","right",10,Conductor.song_time_ms+(drop+1)*1000.)
	check(g.judge_engine.boat_tier == 0 and g.judge_engine.rope_qte_active,"running out of boat positions offers the stern rope")
	Conductor.song_time_ms = g.judge_engine.rope_qte_end_ms + 10.
	g.judge_engine._process(0.)
	await get_tree().create_timer(1.3).timeout
	check(g.hud._modal_title.text.contains("今夜救起") and g.hud._modal_body.text.contains("渡口　3") and SaveManager.get_endless_record(GameManager.get_difficulty_key())["best_score"] == end_score,"endless defeat and rescue record")
	var rank_seal := g.hud.find_child("RankSeal", true, false) as Label
	var record_seal := g.hud.find_child("RecordSeal", true, false) as Label
	check(rank_seal != null and rank_seal.text == "初守" and record_seal != null and record_seal.text == "新铭", "three-pier result stamps its rank and new score")
	check(not g.player.visible, "completed defeat animation clears behind the result")
	key(KEY_ESCAPE,true)
	key(KEY_ESCAPE,false)
	check(not g.hud._pause_panel.visible and SaveManager.reached==story_before,"Escape leaves the endless result open and story progress intact")
	check(g.hud._retry_btn.has_focus(),"defeat selects Retry")
	tap_key(KEY_BACKSPACE)
	await SceneLoader.scene_revealed
	await frames()
	check(get_tree().current_scene.scene_file_path=="res://scenes/menu/MainMenu.tscn","Backspace returns from the endless result to the cover")
	GameManager.play_original()
	await SceneLoader.scene_revealed
	await frames()
	g = get_tree().current_scene
	check(g.terrain.ground_at(8000) - g.terrain.ground_at(6500) > 150 and g.terrain.ground_at(4500) < g.terrain.ground_at(3000), "hand sketch rises to the archer and descends for the hold")
	g._reset_notes(4500.)
	key_strike(4500.+GameManager.get_base_perfect_window_ms()+5.,"right")
	check(g.judge_engine.perfect_count==1 and g.hud._judge_detail_label.text.contains("听风符"),"the extra timing window credits the wind seal")
	key_strike(5000.,"up")
	check(g.judge_engine.perfect_count==2 and g.hud._judge_detail_label.text.is_empty(),"an unaided perfect keeps its original feedback")
	GameManager.set_auto_fever(false)
	key(KEY_F,true)
	key(KEY_F,false)
	check(not g.judge_engine.is_fever_active,"the seal hotkey needs a full gauge")
	g.judge_engine._add_fever(JudgeEngine.MAX_FEVER,Conductor.song_time_ms)
	g.hud._on_pause_pressed()
	key(KEY_F,true)
	key(KEY_F,false)
	check(not g.judge_engine.is_fever_active,"pause holds a fully inked seal")
	g.hud._on_pause_pressed()
	key(KEY_F,true)
	key(KEY_F,false)
	check(g.judge_engine.is_fever_active,"the hotkey casts the charged seal after resuming")
	Conductor.stop_song()
	g._on_song_finished()
	check(g.hud._modal_title.text.contains("试演完成") and g.hud._retry_btn.has_focus(),"demo clear selects Retry")
	tap_key(KEY_BACKSPACE)
	await SceneLoader.scene_revealed
	await frames()
	check(get_tree().current_scene.scene_file_path=="res://scenes/menu/MainMenu.tscn","Backspace leaves the demo result")
	get_tree().unload_current_scene()
	await get_tree().create_timer(.18).timeout
	print("DONE failures=", faults)
	get_tree().quit(1 if faults else 0)

func key(code: Key, pressed: bool, repeat: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.echo = repeat
	get_viewport().push_input(event,true)


func tap_key(code: Key) -> void:
	key(code,true)
	key(code,false)


func key_strike(ms: float, dir: String, hold: bool = false) -> void:
	Conductor.song_time_ms = ms
	var code: Key = STRIKE_KEYS[dir]
	key(code,true)
	if not hold: key(code,false)


func direction(dir: String) -> Vector2:
	return {"up":Vector2.UP,"down":Vector2.DOWN,"left":Vector2.LEFT,"right":Vector2.RIGHT}[dir]

func touch(g: GameStage, id: int, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = Vector2(800,700)
	event.pressed = pressed
	g.touch_input._unhandled_input(event)

func swipe(g: GameStage, id: int, time_ms: float, dir: String, hold: bool = false) -> void:
	Conductor.song_time_ms = time_ms
	touch(g,id,true)
	var ev := InputEventScreenDrag.new()
	ev.index = id
	ev.position = Vector2(800,700)+direction(dir)*90
	g.touch_input._unhandled_input(ev)
	if not hold:
		touch(g,id,false)
