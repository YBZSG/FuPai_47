class_name CampaignRider
extends Node3D

const LEGS := ["FrontL","FrontR","BackL","BackR"]
const OFFSETS := [0.,.50,.53,.03]
const STANCE := .45
const ENCOUNTER_MS := 60000.
const LEAD_MS := 445.
const LANE := -.62
const FALL_START_MS := 185.
const FALL_CONTACT_MS := 724.
const FALL_REST_MS := 1060.
# The hip joint sits above the ischial contact with the saddle.
const SEATED_HIP_HEIGHT := .095
const PAGE_TURN := .52
var stage: GameStage
var passage: CampaignPassage
var horse := CampaignActor.new()
var rider := CampaignActor.new()
var reins := ImmediateMesh.new()
var paper := preload("res://scenes/gameplay/RiderPainting.gd").new()
var marks: Array[NoteObject] = []
var starts := PackedFloat64Array()
var tail_clock := -INF
var tail_last_position := Vector3.ZERO
var tail_angles := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
var tail_rates := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])

func reset() -> void:
	tail_clock=-INF
	marks.clear()
	starts.clear()
	rider.strokes.clear()
	paper.hide()
	hide()

func configure(harbour: CampaignPassage) -> void:
	passage=harbour
	stage=harbour.stage
	add_child(horse)
	add_child(rider)
	horse.build("horse")
	rider.build("general",passage.sun_direction)
	FigureOutline.set_parameter(rider.pigment,&"saddle_profile",preload("res://assets/world/hunyuan/rider_saddle_contact.png"))
	var barrel := horse.rig["HorseBody"]
	for patch: Dictionary in rider.tailored_cloth.patches:
		if patch["anchor"]!=rider.rig["ThighL"] and patch["anchor"]!=rider.rig["ThighR"]: continue
		# The lower capsule follows the horse's barrel, the upper one the saddle.
		for section: Vector4 in [Vector4(.07,-.22,.24,.225),Vector4(.215,-.13,.19,.125)]:
			var a := Vector3(0.,section.x,section.y)
			var b := Vector3(0.,section.x,section.z)
			patch["colliders"].append({"a_joint":barrel,"b_joint":barrel,"a":a,"b":b,
				"last_a":barrel.to_global(a),"last_b":barrel.to_global(b),"radius":section.w})
	for side: String in ["L","R"]:
		rider.rig["Stirrup"+side].reparent(horse,false)
	var leather := MeshInstance3D.new()
	leather.mesh=reins
	leather.material_override=horse.pigment
	horse.add_child(leather)
	paper.material=stage.player.material
	paper.prepare()
	passage.add_child(paper)
	paper.hide()
	hide()

func _travel_time(ms: float) -> float:
	if not passage.berth: return ms+LEAD_MS
	var i := mini(starts.bsearch(ms),starts.size()-1)
	if i>0 and absf(ms-starts[i-1])<absf(ms-starts[i]): i-=1
	return ms+LEAD_MS+clampf(ms-starts[i],-1600.,1600.)


func pursuit_distance(ms: float) -> float:
	var route := stage.terrain
	var at := _travel_time(ms)
	var distance := route.sample_distance(at)
	if passage.berth: return distance
	var end := route.sample_times[-1]
	var speed := (route.distances[-1]-route.distances[-2])/(end-route.sample_times[-2])
	return distance+maxf(0.,at-end)*speed

func track(ms: float) -> Transform3D:
	var curve := stage.terrain.curve
	var distance := pursuit_distance(ms)
	var foot := curve.sample_baked(distance)
	var basis_3d := Basis(Vector3.UP,passage.route_angle(foot.x)-PI*.5)
	var beyond := maxf(0.,distance-curve.get_baked_length())*CampaignPassage.METRE
	return Transform3D(basis_3d,passage.point(foot)+basis_3d*Vector3(LANE,0.,-beyond))

func hoof_mark(ms: float,hip: Vector3) -> Vector3:
	var curve := stage.terrain.curve
	var distance := pursuit_distance(ms)-hip.z/CampaignPassage.METRE
	var p := curve.sample_baked(distance)
	var frame := track(ms).basis
	var beyond := maxf(0.,distance-curve.get_baked_length())*CampaignPassage.METRE
	return passage.point(p)+frame*Vector3(hip.x+LANE,.070,-beyond)

func trot(ms: float,period: float) -> float:
	horse.transform=track(ms)
	var body := horse.rig["HorseBody"]
	var cycle := ms/period
	var rock := cos(TAU*(cycle*2.-.31))
	var height := 1.018-.021*rock
	var targets := PackedVector3Array()
	for i in 4:
		var thigh := horse.rig[LEGS[i]]
		var phase := fposmod(cycle-OFFSETS[i],1.)
		var midstance := ms+(.5*STANCE-phase)*period
		var swing := clampf((phase-STANCE)/(1.-STANCE),0.,1.)
		var target := hoof_mark(midstance,thigh.position)
		if swing>0.:
			target=target.lerp(hoof_mark(midstance+period,thigh.position),smoothstep(0.,1.,swing))
			target.y+=(.135 if i<2 else .105)*pow(sin(PI*swing),2.)
		target=horse.to_local(target)
		targets.append(target)
		var gap := Vector2(target.x-thigh.position.x,target.z-thigh.position.z)
		var reach := horse.rig[LEGS[i]+"Shin"].position.length()+horse.rig[LEGS[i]+"Hoof"].position.length()-.001
		height=minf(height,target.y-thigh.position.y+sqrt(maxf(.01,reach*reach-gap.length_squared())))
	body.position.y=height
	horse.rig["HorseNeck"].rotation.x=.058*sin(TAU*(cycle*2.-.09))
	horse.rig["HorseHead"].rotation.x=-.038*sin(TAU*(cycle*2.-.18))
	pose_tail(ms,cycle)
	for i in 4:
		var thigh := horse.rig[LEGS[i]]
		var shin := horse.rig[LEGS[i]+"Shin"]
		var hoof := horse.rig[LEGS[i]+"Hoof"]
		var delta := targets[i]-body.position-thigh.position
		var axis := delta.normalized()
		var a := shin.position.length()
		var b := hoof.position.length()
		var reach := clampf(delta.length(),absf(a-b)+.001,a+b-.001)
		var along := (a*a+reach*reach-b*b)/(2.*reach)
		var bend := (Vector3.FORWARD if i<2 else Vector3.BACK).slide(axis).normalized()
		var knee := axis*along+bend*sqrt(maxf(0.,a*a-along*along))
		thigh.quaternion=Quaternion(shin.position.normalized(),knee.normalized())
		shin.quaternion=thigh.quaternion.inverse()*Quaternion(hoof.position.normalized(),(axis*reach-knee).normalized())
		hoof.quaternion=(thigh.quaternion*shin.quaternion).inverse()
	return rock

func pose_tail(ms: float,cycle: float) -> void:
	if ms==tail_clock: return
	var dt := (ms-tail_clock)*.001
	var travel := Vector3.ZERO
	if dt<=0. or dt>.20:
		tail_angles.fill(Vector2.ZERO)
		tail_rates.fill(Vector2.ZERO)
		dt=0.
	else:
		travel=horse.global_basis.inverse()*(horse.global_position-tail_last_position)/dt
	tail_clock=ms
	tail_last_position=horse.global_position
	var trot_weight := smoothstep(.15,2.0,Vector2(travel.x,travel.z).length())
	var target := Vector2(-.14+.095*sin(TAU*(cycle-.10)),.11*sin(TAU*(cycle+.18)))*trot_weight
	target.y+=clampf(-.07*travel.x,-.18,.18)
	var steps := maxi(1,ceili(dt*120.))
	var step := dt/steps
	for k in steps:
		var rest := target
		for i in 3:
			var stiffness := 370.-65.*i
			tail_rates[i]+=((rest-tail_angles[i])*stiffness-tail_rates[i]*(21.-3.*i))*step
			tail_angles[i]+=tail_rates[i]*step
			rest=tail_angles[i]*1.35
	var previous := Quaternion.IDENTITY
	for i in 3:
		var turn := Quaternion.from_euler(Vector3(tail_angles[i].x,0.,tail_angles[i].y))
		horse.rig[["HorseTail","HorseTailMid","HorseTailTip"][i]].quaternion=previous.inverse()*turn
		previous=turn

func contact(steel: bool) -> Vector3:
	var at := rider.rig["SwordGrip"].to_global(Vector3.FORWARD * .38) if steel else rider.rig["Torso"].to_global(Vector3(.13,.18,.04))
	if paper.visible:
		var on_page := (paper.contact(steel) - passage.area.position) / passage.printing.scale
		return passage.lens.project_position(on_page, -passage.lens.to_local(at).z)
	return at

func cue_position(data: Dictionary, ms: float) -> Vector2:
	if data.type in ["hold","parry"]: return passage.project_point(contact(true))
	var chest := passage.project_point(contact(false))
	if data.type == "slash" and data.sub_hits.size() > 1:
		var last := float(data.sub_hits[-1].time_ms)
		var previous := float(data.sub_hits[-2].time_ms)
		return passage.project_point(contact(true)).lerp(chest, smoothstep(previous, last, ms))
	return chest

func defeat_age(ms: float) -> float:
	if marks.is_empty(): return -INF
	var last := marks.back() as NoteObject
	if last.fighter.finale and last.note_data["state"]=="completed" and last._grade!="miss":
		return ms-last.feedback_ms
	return -INF

func pose(ms: float) -> void:
	if marks.is_empty(): return
	var closest := starts.bsearch(ms)
	# Encounter lifetime belongs to the chapter, including rests and practice
	# starting mid-fight. Individual notes only supply gesture and contact times.
	var fall_age := defeat_age(ms)
	var defeated := fall_age>=0.
	var cue_ms := stage.terrain.cue_at_song(ms)
	var opacity := smoothstep(ENCOUNTER_MS-1750.,ENCOUNTER_MS-420.,cue_ms)
	if not defeated: opacity*=1.-smoothstep(118510.,119500.,cue_ms)
	if passage.berth:
		var slot := mini(closest,marks.size()-1)
		if slot>0 and ms < starts[slot]-1750.: slot-=1
		opacity = smoothstep(starts[slot]-1750.,starts[slot]-1250.,ms)*(1.-smoothstep(passage._end_ms(marks[slot].note_data)+470.,passage._end_ms(marks[slot].note_data)+1050.,ms))
	visible=opacity>.002
	# The two profiles have different legs and weapons. Match the projected
	# hoof line, then cut on one silhouette while the camera continues its turn.
	var in_depth := passage.cast_mix>=PAGE_TURN
	paper.visible=visible and not in_depth
	if not visible: return
	var period := Conductor.get_ms_per_beat()
	var loosen := smoothstep(36.,FALL_START_MS,fall_age)
	var detach := smoothstep(128.,268.,fall_age)
	var settle := smoothstep(FALL_CONTACT_MS,FALL_REST_MS,fall_age)
	var retreat := 480.*smoothstep(138.,820.,fall_age)+.31*maxf(0.,fall_age-820.)
	var rock := trot(ms+retreat,period)
	var swing := 0.
	var chamber := 0.
	var finish := 0.
	var direction := 0.
	var recoil := 0.
	var impact_age := INF
	var previous := -INF
	var upcoming := INF
	var prev_dir := "right"
	var next_dir := "right"
	for i in range(maxi(0,closest-2),mini(marks.size(),closest+2)):
		var mark := marks[i]
		var d := mark.note_data
		var hits: Array=d["sub_hits"] if d["type"]=="slash" else [d]
		for h: Dictionary in hits:
			var age := ms-float(h["time_ms"])
			var beat := float(h["time_ms"])
			if beat<=ms and beat>previous:
				previous=beat
				prev_dir=h["dir"]
			elif beat>ms and beat<upcoming:
				upcoming=beat
				next_dir=h["dir"]
			var ready := smoothstep(-350.,-124.,age)*(1.-smoothstep(-105.,-6.,age))
			var blade := smoothstep(-116.,-4.,age)*(1.-smoothstep(28.,252.,age))
			var follow := smoothstep(0.,66.,age)*(1.-smoothstep(66.,258.,age))
			var vertical := 1. if h["dir"]=="up" else -1. if h["dir"]=="down" else 0.
			chamber+=ready
			swing+=blade
			finish+=follow
			direction+=vertical*blade
		if mark._grade!="miss":
			var age := ms-mark.feedback_ms
			if age>=0.: impact_age=minf(impact_age,age)
			recoil=maxf(recoil,smoothstep(10.,79.,age)*(1.-smoothstep(96.,320.,age)))
	if paper.visible:
		paper.paint(ms,ms/period,previous,prev_dir,upcoming,next_dir,recoil)
		var flat := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(ms+LEAD_MS))
		var root := passage.project_point(horse.position)
		var registration := maxf(passage.orbit_mix,smoothstep(0.,PAGE_TURN,passage.cast_mix))
		paper.position=flat.lerp(root,registration)
		var pixels := root.distance_to(passage.project_point(horse.position+Vector3.UP))
		paper.skew=0.
		paper.scale=Vector2.ONE*lerpf(100.,pixels,registration)/84.
		paper.modulate.a=opacity*(1.-.14*smoothstep(.40,PAGE_TURN,passage.cast_mix))
	horse.visible=in_depth
	rider.visible=in_depth
	var depth_ink := .86+.14*smoothstep(PAGE_TURN,.64,passage.cast_mix)
	horse.set_page_opacity(depth_ink)
	rider.set_page_opacity(depth_ink)
	var rg := rider.rig
	rider.transform=horse.transform
	var saddle := horse.rig["HorseBody"].position+Vector3(0.,.395,.06)
	var seated := saddle+Vector3.UP*(SEATED_HIP_HEIGHT-.72)
	rider.position+=horse.basis*(seated+Vector3(.17,.13,.07)*loosen)
	rider.rotate_object_local(Vector3.BACK,-.24*loosen)
	var seat := sin(TAU*(ms/period*2.-.38))
	var impact := InkRun.action_pose(&"hit",impact_age/320.)
	rg["Pelvis"].position=Vector3(.005*rock,.72+.005*seat+.006*chamber-.005*swing+.24*impact.x,-.004*rock+.007*chamber-.008*swing)
	rg["Pelvis"].position=rg["Pelvis"].position.lerp(Vector3(0,.72,0),detach)
	rg["Torso"].rotation=Vector3(-.115+.048*seat+.11*chamber-.22*swing-.06*finish+.12*recoil+.42*impact.y,
		-.38+.36*chamber-.82*swing-.26*finish,.035-.08*chamber+.13*swing+.22*loosen)
	rg["Torso"].rotation=rg["Torso"].rotation.lerp(Vector3(.23-.28*settle,.41-.32*settle,-.22+.185*settle),detach)
	var gaze := -.34-.18*chamber-.22*swing
	rg["Head"].rotation=Vector3(.032-.028*rock-rg["Torso"].rotation.x*.32,gaze-rg["Torso"].rotation.y,-.025-rg["Torso"].rotation.z*.5)
	rg["Head"].rotation=rg["Head"].rotation.lerp(Vector3(.25-.12*settle,-.23+.35*settle,.13-.24*settle),detach)
	for i in 2:
		var side := -1. if i==0 else 1.
		var s := "L" if i==0 else "R"
		# The thigh opens around the saddle. Its knee and the shin clear the
		# barrel on the near side of the horse even in a strict side view.
		var thigh := rg["Thigh"+s]
		var shin := rg["Shin"+s]
		var ankle := rg["Ankle"+s]
		var boot := Vector3(side*.435,.049,-.035+side*.029)
		var delta := boot-rg["Pelvis"].position-thigh.position
		var axis_leg := delta.normalized()
		var upper := shin.position.length()
		var lower := ankle.position.length()
		var along := (upper*upper-lower*lower+delta.length_squared())/(2.*delta.length())
		var knee := axis_leg*along+Vector3(side*.81,0.,-1.18).slide(axis_leg).normalized()*sqrt(maxf(0.,upper*upper-along*along))
		thigh.quaternion=Quaternion(Vector3.DOWN,knee.normalized())
		shin.quaternion=thigh.quaternion.inverse()*Quaternion(Vector3.DOWN,(delta-knee).normalized())
		ankle.quaternion=(thigh.quaternion*shin.quaternion).inverse()*Quaternion(Vector3.RIGHT,-.09)
		rg["Stirrup"+s].transform=Transform3D(Basis.IDENTITY,seated)*rider.global_transform.affine_inverse()*ankle.global_transform
		if detach>0.:
			var tucked := Vector3(side*.22,.29 if i==0 else .19,.21 if i==0 else -.15)
			var resting := Vector3(side*.16,-.054 if i==0 else .105,.095 if i==0 else .070)
			var pitch := lerpf(-.09,lerpf(.27,-.30,settle),detach)
			CreekCrossing.place_boot(rg,s,boot.lerp(tucked.lerp(resting,settle),detach),pitch)
		rg["Coat"+s].rotation=Vector3(-.25+.055*rock*(1.-detach),side*.10,side*.18)
		rg["Ribbon"+s].rotation=Vector3(.07*rock,.12*swing,side*.10)
		rg["RibbonEnd"+s].rotation=Vector3(.07*sin(TAU*(ms/period-.11)),0.,side*.06)
	rg["Cape"].rotation=Vector3(-.16+.085*rock-.22*finish-.08*swing,.18*finish,.08*swing)
	var reins_hand := Vector3(-.15-.02*swing,1.075+.019*seat+.025*chamber-.025*swing+.04*recoil,-.305+.055*chamber-.025*swing)
	var released_hand := Vector3(-.46,1.18,-.36).lerp(Vector3(-.34,.86,.035),settle)
	var reins_elbow := Vector3(-.22,-.43,.18).lerp(Vector3(-.49,-.51,.18),loosen)
	rider.place_hand("L",reins_hand.lerp(released_hand,loosen),reins_elbow)
	rg["WristL"].global_basis=rg["ElbowL"].global_basis*Basis(Vector3.RIGHT,-.16)
	var sweep_arc := sin(PI*clampf(swing,0.,1.))
	var hand := Vector3(.30,1.17,.08)+Vector3(.07,.24,-.16)*chamber+Vector3(.06+.09*sweep_arc,.04+.18*direction,.34)*swing+Vector3(-.14,-.08,.12)*finish
	var axis := Vector3(.44,.70,-.12).normalized().slerp(Vector3(.38,.88,-.29).normalized(),clampf(chamber,0.,1.))
	var height := direction/swing if swing>.001 else 0.
	axis=axis.slerp(Vector3(.18,-.36+.58*height,.94).normalized(),clampf(swing,0.,1.))
	axis=axis.slerp(Vector3(-.35,-.45,.82).normalized(),clampf(finish*.65,0.,1.))
	var slash_hand := hand+Vector3(.015,.10,.08)*recoil
	var falling_hand := Vector3(.43,1.44,.23).lerp(Vector3(.26,.94,-.065),settle)
	axis=axis.slerp(Vector3(.47,.41,.78).normalized().slerp(Vector3(.54,-.833,-.12).normalized(),settle),detach)
	rider.aim_sword(slash_hand.lerp(falling_hand,detach),Basis.looking_at(axis))
	if detach>0.: fall_off(ms-fall_age,fall_age,detach,settle)
	if paper.visible and passage.cast_mix>0.:
		var blade_grip := rg["SwordGrip"]
		paper.match_camera(smoothstep(0.,.45,passage.cast_mix),
			passage.project_point(rg["Torso"].to_global(Vector3(.13,.18,.04))),
			passage.project_point(blade_grip.global_position),passage.project_point(blade_grip.to_global(Vector3.FORWARD*.90)))
	if passage.cast_visible:
		FigureOutline.set_parameter(rider.pigment,&"saddle_from_world",horse.rig["HorseBody"].global_transform.affine_inverse())
		rider.finish_dressed_pose(ms)
	if passage.cast_visible:
		horse.leg_skin.follow_pose()
	draw_tack(loosen,rock)
	FigureOutline.set_parameter(rider.pigment,&"dissolve",1.-opacity)
	FigureOutline.set_parameter(horse.pigment,&"dissolve",1.-opacity)
	rider.trail(ms,swing>.53 and detach<.20,false)

func fall_off(hit_ms: float,age: float,detach: float,settle: float) -> void:
	# The airborne rider carries forward momentum from the release point. After
	# contact the body settles on the bridge while the horse keeps its own track.
	var launch := track(hit_ms+FALL_START_MS)
	var flight := clampf((age-FALL_START_MS)/(FALL_CONTACT_MS-FALL_START_MS),0.,1.)
	var slide := 1.-pow(1.-clampf((age-FALL_CONTACT_MS)/(FALL_REST_MS-FALL_CONTACT_MS),0.,1.),2.4)
	var floor_at := launch*Vector3(.19+1.14*flight+.16*slide,0.,-1.14*flight-.62*slide)
	var ground := floor_at.y
	var space := passage.world.find_world_3d().direct_space_state
	var support := space.intersect_ray(PhysicsRayQueryParameters3D.create(floor_at+Vector3.UP*.54,floor_at-Vector3.UP*.75,CampaignPassage.GROUND))
	if not support.is_empty(): ground=support["position"].y
	var hip := floor_at
	hip.y=ground+lerpf(1.61,.265,flight*flight)+.28*flight*(1.-flight)-.119*settle
	var tilt := Vector3(-.19+.48*flight,-.11-.68*flight,-.28-1.06*flight)
	var lying := Basis(Vector3.UP,1.13)*Basis(Vector3.RIGHT,1.52)
	var turn := launch.basis*Basis.from_euler(tilt).slerp(lying,settle)
	var p := rider.rig["Pelvis"]
	var hip_at := p.global_position.lerp(hip,detach)
	rider.basis=rider.basis.slerp(turn,detach)
	rider.position=hip_at-rider.basis*p.position
	if flight>.65:
		var rg := rider.rig
		var low := minf(rider.lowest_sole("L").y,rider.lowest_sole("R").y)
		low=minf(low,rg["Torso"].to_global(Vector3(0.,.20,0.)).y-.124)
		low=minf(low,rg["Head"].to_global(Vector3(0.,.075,0.)).y-.121)
		for side: String in ["L","R"]:
			var arm := minf(rg["Wrist"+side].global_position.y-.043,rg["Elbow"+side].global_position.y-.072)
			low=minf(low,arm)
		rider.position.y+=maxf(0.,ground-low)

func draw_tack(fall: float,rock: float) -> void:
	reins.clear_surfaces()
	reins.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.,1.]:
		var suffix := "L" if side<0. else "R"
		var bit := horse.to_local(horse.rig["HorseHead"].to_global(Vector3(side*.106,-.175,-.365)))
		var grip := horse.to_local(rider.rig["ReinGrip"+suffix].global_position)
		var rest := horse.rig["HorseBody"].position+Vector3(side*.013,.44,-.31)
		grip=grip.lerp(rest,smoothstep(.12,.70,fall))
		var sag := .085+.018*side*rock
		for i in 6:
			var a := float(i)/6.
			var b := float(i+1)/6.
			var p := bit.lerp(grip,a)+Vector3.DOWN*(4.*a*(1.-a)*sag)
			var q := bit.lerp(grip,b)+Vector3.DOWN*(4.*b*(1.-b)*sag)
			var up := Vector3.UP*.008
			for v: Vector3 in [p-up,q-up,q+up,p-up,q+up,p+up]:
				reins.surface_set_normal(Vector3.RIGHT*side)
				reins.surface_set_color(Color("#62503f"))
				reins.surface_add_vertex(v)
		var iron := rider.rig["Stirrup"+suffix]
		var loop := iron.transform*Vector3(0.,.076,-.051)
		var saddle := horse.rig["HorseBody"].position
		var strap := PackedVector3Array([saddle+Vector3(side*.213,.38,-.010),saddle+Vector3(side*.319,.23,.030),loop])
		var edge := Vector3.BACK*.014
		for i in 2:
			var a := strap[i]
			var b := strap[i+1]
			for v: Vector3 in [a-edge,a+edge,b+edge,a-edge,b+edge,b-edge]:
				reins.surface_set_normal(Vector3.RIGHT*side)
				reins.surface_set_color(Color("#66523b"))
				reins.surface_add_vertex(v)
	reins.surface_end()
