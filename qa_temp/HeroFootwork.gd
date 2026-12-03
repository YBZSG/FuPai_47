extends Node

var faults := 0

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: faults+=1

func _ready() -> void:
	if ProjectSettings.get_setting("application/config/name")=="符拍 (Fupai)":
		get_tree().quit(2)
		return
	var hero := CampaignActor.new()
	add_child(hero)
	hero.build("traveler")
	var player := Player.new()
	add_child(player)
	player.set_process(false)
	var sliding := 0.
	var sinking := 0.
	var reach_error := 0.
	var samples := 0
	for speed: float in [140.,260.,360.,455.]:
		var previous: Array[Vector3]=[]
		var old_phase := Vector2(-1,-1)
		for tick in range(0,2001,4):
			var ms := float(tick)
			var distance := ms*.001*speed
			player.run_drive=.8
			player.stride_phase=ms/500.*3.
			player.footwork_phase=fposmod(distance/InkRun.ADVANCE_CYCLE,1.)
			player.footwork_weight=1.
			hero.position=Vector3(0,0,-distance*.01)
			for side in 2:
				player.run_feet[side]=InkRun.advance_sole(fposmod(player.footwork_phase+side*.5,1.))
			hero.hero_body(ms,player)
			var now: Array[Vector3]=[]
			for side in 2:
				var suffix := "L" if side==0 else "R"
				var p := fposmod(player.footwork_phase+side*.5,1.)
				var sole := hero.lowest_sole(suffix)
				sinking=maxf(sinking,-sole.y)
				var at := hero.to_local(hero.rig["Ankle"+suffix].global_position)
				reach_error=maxf(reach_error,absf(at.z+player.run_feet[side].x*.01))
				var toe := hero.rig["Toe"+suffix].global_position
				now.append(toe)
				if not previous.is_empty() and p<=InkRun.ADVANCE_STANCE and old_phase[side]<=InkRun.ADVANCE_STANCE and p>old_phase[side]:
					sliding=maxf(sliding,toe.distance_to(previous[side]))
					samples+=1
				old_phase[side]=p
			previous=now
	check(sliding<.0001,"planted soles stay in world space at four route speeds: %.7f m / 4 ms, %d samples"%[sliding,samples])
	check(sinking<.001,"no ground penetration during advance: %.6f m"%sinking)
	check(reach_error<.001,"lower-body targets stay within actual leg reach: %.6f m"%reach_error)
	player.reset()
	player.play_frenzy()
	var max_change := 0.
	var previous_weight := 0.
	var held_weight := 0.
	for frame in 120:
		if frame<60 and frame%12==0: player.play_frenzy()
		player._process(1./60.)
		max_change=maxf(max_change,absf(player.footwork_weight-previous_weight))
		previous_weight=player.footwork_weight
		if frame==59: held_weight=player.footwork_weight
	check(held_weight==1.,"rapid cuts retain a loaded lower body between hits")
	check(player.footwork_weight==0.,"recovery returns to normal run after the last cut")
	check(max_change<=.134,"entering and leaving combat does not snap the blend: %.4f"%max_change)
	player.jump_phase=.5
	player.play_frenzy()
	player._process(1./60.)
	check(player.footwork_weight==0.,"airborne cuts preserve the airborne legs")
	check_sword_hand(hero,player)
	print("HERO_FOOTWORK_DONE failures=",faults)
	get_tree().quit(faults)

func check_sword_hand(hero: CampaignActor,player: Player) -> void:
	var skeleton := hero.traveler.skeleton
	var hand_bone := skeleton.find_bone("Grip.R")
	var grip := hero.rig["SwordGrip"]
	var wrist := hero.rig["WristR"]
	var elbow := hero.rig["ElbowR"]
	var hand_error := 0.
	var wrist_bend := 0.
	var tip_error := 0.
	var drawn := 0
	var ms := 0.
	for direction: String in ["left","right","up","down"]:
		player.reset()
		player.play_slash(direction,true)
		for frame in 35:
			ms+=1000./60.
			player._process(1./60.)
			hero.hero_pose(ms,player)
			var forearm := elbow.global_position.direction_to(wrist.global_position)
			wrist_bend=maxf(wrist_bend,forearm.angle_to(-wrist.global_basis.y))
			if not hero.rig["Dao"].visible: continue
			var palm := grip.to_local(skeleton.to_global(skeleton.get_bone_global_pose(hand_bone).origin))
			var on_handle := Geometry3D.get_closest_point_to_segment(palm,Vector3.FORWARD*.091,Vector3.BACK*.147)
			hand_error=maxf(hand_error,palm.distance_to(on_handle))
			if not hero.strokes.is_empty() and hero.strokes[-1]["ms"]==ms:
				tip_error=maxf(tip_error,grip.to_global(hero.traveler.cutting_edge[-1]).distance_to(hero.strokes[-1]["tip"]))
				drawn+=1
	check(drawn>=20 and hand_error<.015,"four cuts keep the skinned palm on the hilt: %.4f m"%hand_error)
	check(wrist_bend<deg_to_rad(35.),"four cuts keep wrist flexion under 35 degrees: %.1f"%rad_to_deg(wrist_bend))
	check(tip_error<.001,"the stroke follows the finished pose and the modeled blade tip: %.5f m"%tip_error)
	check(hero.traveler.closure<.01 and not hero.rig["Dao"].visible and hero.rig["SheathedGrip"].visible,"the hand relaxes and the hilt returns to the sheath")
	player.set_hold_push(true,"right")
	var contact := hero.to_global(Vector3(.04,1.34,-.52))
	for frame in 30:
		ms+=1000./60.
		player._process(1./60.)
		hero.hero_body(ms,player)
		hero.meet_blade(contact,player.push_weight)
		hero.finish_hero_pose(ms,player)
	var touch := grip.to_local(contact)
	var edge := hero.traveler.cutting_edge
	var edge_error := INF
	for i in range(1,edge.size()):
		edge_error=minf(edge_error,touch.distance_to(Geometry3D.get_closest_point_to_segment(touch,edge[i-1],edge[i])))
	check(edge_error<.003 and hero.traveler.closure>.99,"the drawn, gripped blade meets the bind on its curved edge: %.5f m"%edge_error)
