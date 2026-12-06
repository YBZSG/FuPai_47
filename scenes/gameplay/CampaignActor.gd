class_name CampaignActor
extends Node3D

const FORMS := {
	"traveler": preload("res://assets/world/traveler_rig/CreekTraveler.tscn"),
	"thrower": preload("res://assets/world/bridge_figures/Thrower.glb"),
	"pole": preload("res://assets/world/campaign/pole.glb"),
	"captain": preload("res://assets/world/campaign/captain.glb"),
	"knife": preload("res://assets/world/campaign/night_swordsman.glb"),
	"general": preload("res://assets/world/hunyuan/rider.glb"),
	"horse": preload("res://assets/world/campaign/harbour_horse.glb")
}
const FACE_MASKS := {
	"pole": preload("res://assets/art/story/silhouette_masks/pole.png"),
	"captain": preload("res://assets/art/story/face_masks/captain.png"),
	"stockade_guard": preload("res://assets/art/story/face_masks/guard_silhouette.png"),
	"knife": preload("res://assets/art/story/face_masks/night_swordsman.png"),
	"general": preload("res://assets/art/story/face_masks/rider.png"),
}
const SABER_ACTIONS := {
	"knife":preload("res://assets/world/campaign/knife_actions.tres"),
	"captain":preload("res://assets/world/campaign/captain_actions.tres"),
}
const SWORD_IDLE: Animation = preload("res://assets/world/campaign/sword_idle.tres")
const CLOTH_PATTERNS := {
	"pole": preload("res://assets/world/campaign/pole_cloth.json"),
	"knife": preload("res://assets/world/campaign/night_cloth.json"),
	"captain": preload("res://assets/world/campaign/captain_cloth.json"),
	"general": preload("res://assets/world/hunyuan/rider_cloth.json")
}
const PUSH_LOOP: Animation = preload("res://assets/world/campaign/push_loop.tres")
const StageTraveler := preload("res://assets/world/traveler_rig/CreekTraveler.gd")
var form: String
var stockade_guard := false
var note_id := -1
var rig: Dictionary[String,Node3D] = {}
var traveler: StageTraveler
var bridge_figure: BridgeFigure
var pigment := ShaderMaterial.new()
var inks: Array[ShaderMaterial] = []
var blade := ImmediateMesh.new()
var strokes: Array[Dictionary] = []
var _hero_stroke_id := -1
var tailored_cloth: CreekCloth
var leg_skin: FigureSkin
var sole_samples: Dictionary[String,PackedVector4Array] = {}
var boots: Dictionary[String,PackedVector3Array] = {}
var retreat_feet := PackedVector3Array()
var retreat_ankles: Array[Basis] = []
var retreat_phase := 0.
var retreat_weight := 0.
var lantern := Vector4.ZERO
var lantern_fill := Vector4.ZERO

func retreat_steps(ms: float,start_ms: float,cycle_ms: float,track: Callable) -> void:
	# Plant in world space. Sampling the route at landing times also survives seeks.
	retreat_phase=fposmod((ms-start_ms)/cycle_ms,1.)
	var before: Transform3D=track.call(ms-160.)
	var after: Transform3D=track.call(ms+160.)
	retreat_weight=smoothstep(.04,.70,before.origin.distance_to(after.origin))
	retreat_feet.clear()
	retreat_ankles.clear()
	for side: float in [-1.,1.]:
		var offset := .42 if side<0. else 0.
		var cycle := floorf((ms-start_ms)/cycle_ms-offset)
		var landing := start_ms+(cycle+offset)*cycle_ms
		var phase := (ms-landing)/cycle_ms
		var a: Transform3D=track.call(landing+cycle_ms*.16)
		var b: Transform3D=track.call(landing+cycle_ms*1.16)
		var stance := Vector3(side*.16,0.,side*.08)
		var first := a*stance
		var next := b*stance
		var swing := clampf((phase-.32)/.68,0.,1.)
		var weight := smoothstep(.03,.80,first.distance_to(next))
		var foot := first.lerp(next,smoothstep(0.,1.,swing))
		foot.y+=.075*pow(sin(PI*swing),2.)*weight
		var local := to_local(foot)
		local.y+=.04
		retreat_feet.append(local)
		retreat_ankles.append(Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(),smoothstep(0.,1.,swing))))

func build(kind: String, sun_direction := Vector3(.48,.84,-.28), moonlit := false) -> void:
	stockade_guard=kind=="stockade_guard"
	form="captain" if stockade_guard else kind
	var scene: PackedScene=preload("res://assets/world/campaign/stockade_guard.glb") if stockade_guard else FORMS[form]
	var body := scene.instantiate() as Node3D
	add_child(body)
	match form:
		"traveler": pigment.shader=preload("res://scenes/gameplay/CreekTravelerInk.gdshader")
		"thrower": pigment.shader=preload("res://scenes/gameplay/BridgeFigureInk.gdshader")
		"knife","captain","pole": pigment.shader=preload("res://scenes/gameplay/CampaignTailoredFigure.gdshader")
		"general": pigment.shader=preload("res://scenes/gameplay/CampaignMountedFigure.gdshader")
		_: pigment.shader=preload("res://scenes/gameplay/CampaignFigure.gdshader")
	pigment.set_shader_parameter("wash",preload("res://assets/art/costume_brush_wash.png"))
	if form!="horse": pigment.set_shader_parameter("sun_direction",sun_direction)
	if FACE_MASKS.has(kind): pigment.set_shader_parameter("face_mask",FACE_MASKS[kind])
	if form=="general": pigment.set_shader_parameter("atlas_cloth_mask",true)
	if kind in ["stockade_guard","captain","knife","pole","general"]:
		pigment.set_shader_parameter("cloth_ink_guide",FigureSkin.CLOTH_FOLDS[kind])
	if form!="traveler": FigureOutline.attach(pigment,1.05 if form=="horse" else 1.65)
	inks.append(pigment)
	if form=="traveler":
		traveler=body
		rig=traveler.joints
		pigment.set_shader_parameter("moonlit",moonlit)
		pigment.set_shader_parameter("light_blend",.78)
		inks.append(traveler.dress(pigment))
		for side: String in ["L","R"]:
			sole_samples[side]=traveler.sole_samples(side)
			pose_sole(side,0.,0.)
	elif form=="thrower":
		bridge_figure=BridgeFigure.new(body,form,pigment)
		rig=bridge_figure.joints
		boots=bridge_figure.boots
	else:
		for part: Node3D in body.find_children("*","Node3D",true,false):
			var joint_name := str(part.name) if form=="knife" else str(part.name).get_slice("__",1)
			rig[joint_name]=part
			if part is MeshInstance3D:
				var mesh := part as MeshInstance3D
				mesh.material_override=pigment
				if joint_name in ["BlackFace","HandL","HandR","ClosedGripL","ClosedGripR","Anatomical hand R"]:
					mesh.set_instance_shader_parameter(&"ink_face_piece",true)
				elif form!="horse" and joint_name in ["InkPartTunic","FittedGarments","WrapPanelL","WrapPanelR"]:
					mesh.set_instance_shader_parameter(&"ink_cloth_piece",true)
		if form in ["captain","knife","general","horse"]:
			FigureSkin.use_cast_atlas(pigment,rig["InkPartTunic"])
			if form in ["captain","knife"]: FigureSkin.bind_ink_skin(rig["InkPartTunic"])
		elif form=="pole":
			FigureSkin.use_cast_atlas(pigment,rig["FittedGarments"])
		if form=="knife":
			# The sewn right forearm has vertex colors and no dye-atlas UVs.
			(rig["InkPartTunic"] as MeshInstance3D).set_instance_shader_parameter(&"ink_sewn_hands",true)
			for s: String in ["L","R"]: rig["Shoe"+s]=rig["Soft boot "+s]
		if stockade_guard:
			(rig["InkPartTunic"] as MeshInstance3D).set_instance_shader_parameter(&"stockade_ink",true)
			(rig["GripBinding"] as MeshInstance3D).set_instance_shader_parameter(&"stockade_ink",true)
		if CLOTH_PATTERNS.has(form):
			tailored_cloth=CreekCloth.new()
			var pattern: JSON=preload("res://assets/world/campaign/stockade_guard_cloth.json") if stockade_guard else CLOTH_PATTERNS[form]
			tailored_cloth.configure([rig],[pattern.data],pigment)
		leg_skin=FigureSkin.new(rig)
		if form!="horse":
			for side: String in ["L","R"]:
				boots[side]=(rig["Shoe"+side] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var trace := MeshInstance3D.new()
	trace.mesh=blade
	var ink := ShaderMaterial.new()
	ink.shader=preload("res://scenes/gameplay/CampaignBladeInk.gdshader")
	ink.set_shader_parameter("brush",preload("res://assets/art/campaign/combat_brush_v1.png"))
	trace.material_override=ink
	add_child(trace)

var page_opacity := 1.

func set_page_opacity(weight: float) -> void:
	if weight==page_opacity: return
	page_opacity=weight
	for ink in inks: FigureOutline.set_parameter(ink,&"page_opacity",weight)

func light_from_lantern(anchor: Vector4, fill: Vector4) -> void:
	if lantern==anchor and lantern_fill==fill: return
	lantern=anchor
	lantern_fill=fill
	for ink in inks:
		ink.set_shader_parameter("lantern",anchor)
		ink.set_shader_parameter("lantern_fill",fill)

func hero_pose(ms: float, actor: Player) -> void:
	hero_body(ms,actor)
	finish_hero_pose(ms,actor)

func finish_hero_pose(ms: float,actor: Player) -> void:
	traveler.follow_pose(ms)
	if actor.stroke_id != _hero_stroke_id:
		strokes.clear()
		_hero_stroke_id = actor.stroke_id
	trail(ms,rig["Dao"].visible and actor._cut_weight>.45 and actor.state in [Player.ActionState.SLASH,Player.ActionState.FRENZY],actor.is_fever)

func finish_dressed_pose(ms: float) -> void:
	if form=="captain":
		for side: String in ["L","R"]:
			rig["SleeveCap"+side].quaternion=Quaternion.IDENTITY.slerp(rig["Shoulder"+side].quaternion,.5)
	leg_skin.follow_pose()
	if form=="knife":
		var forearm := rig["WristR"].quaternion.inverse()
		(rig["Anatomical hand R"] as MeshInstance3D).set_instance_shader_parameter("forearm_rotation",Vector4(forearm.x,forearm.y,forearm.z,forearm.w))
	tailored_cloth.advance(ms)

func hero_body(_ms: float, actor: Player) -> void:
	var phase := actor.stride_phase*.25
	var cycle := phase*TAU
	var air := actor.jump_phase
	var flight := InkRun.leap_weight(air)
	var jump_body := InkRun.leap_key(air,InkRun.LEAP_BODY) if air>=0. else Vector4.ZERO
	var jump_arms := InkRun.leap_key(air,InkRun.LEAP_ARMS) if air>=0. else Vector4.ZERO
	var drive := actor.run_drive
	var weight := actor._cut_weight
	var advance := actor.footwork_weight*(1.-flight)
	var transfer := sin(TAU*(actor.footwork_phase-.03))
	var cut := actor._cut_pose
	var lean := -InkRun.torso_lean(fposmod(phase,1.),actor.ground_angle,drive)
	# On the way up the trunk follows the push, then opens before the reaching foot.
	var air_turn := sin(TAU*clampf(air,0.,1.))
	lean=lerpf(lean,-jump_body.y,flight)
	lean=lerpf(lean,-deg_to_rad(cut.w),weight)
	var travel := InkRun.travel_pose(phase,air,drive)*(1.-advance)
	var combat := actor.combat_body_pose()
	var body_motion := travel+Vector3(combat.x,combat.y,combat.z)
	var twist := .11*sin(cycle)*(1.-weight)+.48*actor._cut_turn*sin((1.-actor._slash_alpha)*PI)*weight+body_motion.z
	rig["Pelvis"].position=Vector3(.014*sin(cycle),lerpf(.89,.84,drive)+.025*cos(2.*cycle),0.)
	rig["Pelvis"].position.y=lerpf(rig["Pelvis"].position.y,.13-.0092*jump_body.x,flight)
	rig["Pelvis"].position=rig["Pelvis"].position.lerp(Vector3(-.024*transfer,.756+.010*cos(actor.footwork_phase*TAU*2.),-.020),advance)
	rig["Pelvis"].position.y+=body_motion.x*(1.-actor.push_weight)
	rig["Pelvis"].position.z-=combat.w*(1.-actor.push_weight)*(1.-.46*flight)
	var pressure := sin(2.*cycle-.75)
	lean=lerpf(lean+body_motion.y,-.245-.034*pressure,actor.push_weight)
	rig["Torso"].rotation=Vector3(lean+.23*actor._hurt_flash,twist*(1.-actor.push_weight),.035*air_turn*(1.-weight))
	# Track the opponent with the eyes and chin while the shoulders twist underneath.
	rig["Head"].global_basis=global_basis*Basis(Vector3.UP,-.13+.14*twist)*Basis(Vector3.RIGHT,.095*lean+.035*air_turn+.08*actor._hurt_flash)
	for side: float in [-1.,1.]:
		var suffix := "L" if side<0. else "R"
		var p := fposmod(phase+(.5 if side>0. else 0.),1.)
		var foot_index := 0 if side<0. else 1
		var sole := actor.jump_feet[foot_index] if air>=0. else actor.run_feet[foot_index]
		var pitch := lerpf(-InkRun.shoe_pitch(p,drive)*.55,-(jump_body.z if side<0. else jump_body.w),flight)
		pitch=lerpf(pitch,0.,advance)
		# The ball stays loaded while the heel rolls off, and relaxes in free flight.
		var support := 1.-smoothstep(.0,7.,-sole.y)
		var toe_flex := maxf(0.,-pitch)*support
		var heel := pose_sole(suffix,pitch,toe_flex)
		var toe := rig["Toe"+suffix]
		var pivot := support*(toe.position-toe.position.rotated(Vector3.RIGHT,pitch))
		CreekCrossing.place_boot(rig,suffix,Vector3(side*lerpf(.105,.16,advance),heel-sole.y*.01,-sole.x*.01+pivot.z),pitch)
		var run := InkRun.arm_angles(p,drive)
		var shoulder := run.x-lean
		var elbow := run.y-run.x
		var upper := jump_arms.x if side>0. else jump_arms.z
		var lower := jump_arms.y if side>0. else jump_arms.w
		shoulder=lerpf(shoulder,upper-lean,flight)
		elbow=lerpf(elbow,lower-upper,flight)
		var wrist := -.20
		var turn := side*.10
		var opening := side*.13
		var roll := side*.10
		if side>0.:
			shoulder=lerp_angle(shoulder,deg_to_rad(cut.x)-lean,weight)
			elbow=lerpf(elbow,clampf(deg_to_rad(cut.y-cut.x),.12,FigureSkin.MAX_ELBOW_FLEX),weight)
			var direction := actor._ready_dir if actor.state==Player.ActionState.RUN else actor._slash_dir
			var cross_cut := direction in ["left","right"] and actor.state!=Player.ActionState.PARRY
			var swing := clampf(deg_to_rad(cut.x)*.64,-1.,1.)
			turn=lerpf(turn,-.18-.58*swing if cross_cut else -.22,weight)
			opening=lerpf(opening,.38+.33*(1.-swing) if cross_cut else .31,weight)
			var blade_roll := wrapf(-deg_to_rad(cut.z)-(lean+shoulder+elbow),-PI,PI)
			wrist=lerpf(wrist,clampf(blade_roll,-.49,.49),weight)
			roll=lerpf(roll,.42*swing if cross_cut else -.27,weight)
		else:
			shoulder=lerpf(shoulder,-.70-lean,weight)
			elbow=lerpf(elbow,.85,weight)
		rig["Shoulder"+suffix].rotation=Vector3(shoulder,turn,opening)
		var twist_axis := -rig["Wrist"+suffix].position.normalized()
		rig["Elbow"+suffix].quaternion=Quaternion(Vector3.RIGHT,elbow)*Quaternion(twist_axis,roll)
		rig["Wrist"+suffix].rotation=Vector3(wrist,0,0)
	rig["Dao"].visible=weight>.04 or actor.push_weight>.015
	rig["SheathedGrip"].visible=not rig["Dao"].visible
	if actor.push_weight>.002:
		var beat := fposmod(actor.footwork_phase,1.)*PUSH_LOOP.length
		for i in 2:
			var s := "R" if i==0 else "L"
			var hand := rig["Wrist"+s]
			var from := to_local(hand.global_position)
			var shoulder := to_local(rig["Shoulder"+s].global_position)
			var reach := PUSH_LOOP.position_track_interpolate(i*2,beat)
			var elbow := PUSH_LOOP.position_track_interpolate(i*2+1,beat)
			# The empty palm braces forward. The sword hand bears down below the crossing.
			var goal := shoulder+reach*Vector3(.65,.8,.88)+Vector3(.08,-.20,.16) if i==0 else shoulder+reach*.94
			var old_wrist := hand.global_basis
			place_hand(s,from.lerp(goal,actor.push_weight),elbow+Vector3(.04 if i==0 else -.02,-.19,.04))
			var stance := Basis.looking_at(Vector3(-.22,.86,-.47).normalized(),Vector3.RIGHT) if i==0 else Basis(Vector3.RIGHT,1.04)
			if i==0: stance=stance*rig["SwordGrip"].basis.inverse()
			var palm_rotation := old_wrist.get_rotation_quaternion().slerp((global_basis*stance).get_rotation_quaternion(), actor.push_weight)
			FigureSkin.turn_palm(rig["Elbow"+s],hand,Basis(palm_rotation),.56)
	traveler.pose_guard(actor.two_hand_guard(),actor._parry_flash,actor.stride_phase*.125)

func chase_run(ms: float, weight: float) -> void:
	var phase := fposmod(ms / 680., 1.)
	rig["Torso"].rotation.x = lerpf(rig["Torso"].rotation.x, -.31, weight)
	for i in 2:
		var side := "L" if i == 0 else "R"
		var step := fposmod(phase + .5 * i, 1.)
		var sole := InkRun.sole(step, 1.)
		var pitch := -.44 * InkRun.shoe_pitch(step, 1.)
		var ankle: Vector3 = to_local(rig["Ankle" + side].global_position)
		var target := Vector3(ankle.x, .066 - sole.y*.009, -sole.x*.008)
		CreekCrossing.place_boot(rig, side, ankle.lerp(target, weight), pitch * weight)
		rig["Shoulder" + side].rotation.x = lerpf(rig["Shoulder" + side].rotation.x, .55 * sin(TAU * step), weight)


func enemy_pose(ms: float,note: NoteObject,air: float=0.,compression: float=0.,ascent: float=0.) -> void:
	var data := note.note_data
	var contact := float(data["time_ms"])
	var direction := "right"
	var previous_contact := -INF
	var previous_direction := "right"
	if data["type"] in ["note","hold"]: direction=data["dir"]
	if data["type"]=="parry":
		var volley: Array = data["volley"]
		for i in volley.size():
			if i>0: previous_contact=contact
			contact=float(volley[i]["time_ms"])-NoteObject.ARROW_FLIGHT_MS
			if contact+(BridgeFigure.THROW_FOLLOW_MS if form=="thrower" else 165.)>=ms: break
	elif data["type"]=="slash" or (data["type"]=="frenzy" and not data["sub_hits"].is_empty()):
		for shot: Dictionary in data["sub_hits"]:
			if float(shot["time_ms"])!=float(data["time_ms"]):
				previous_contact=contact
				previous_direction=direction
			contact=float(shot["time_ms"])
			direction=shot["dir"]
			if contact+(120. if form in ["knife","captain"] else 200.)>=ms: break
	var age := ms-contact
	var prep := smoothstep(-800.,-230.,age)*(1.-smoothstep(-100.,25.,age))
	var strike := smoothstep(-120.,12.,age)*(1.-smoothstep(80.,390.,age))
	if form=="knife" and previous_contact> -INF:
		var previous_age := ms-previous_contact
		var overlap := 1.-smoothstep(120.,280.,previous_age)
		prep=lerpf(prep,smoothstep(-800.,-230.,previous_age)*(1.-smoothstep(-100.,25.,previous_age)),overlap)
		strike=lerpf(strike,smoothstep(-120.,12.,previous_age)*(1.-smoothstep(80.,390.,previous_age)),overlap)
	if form=="captain":
		prep=smoothstep(-900.,-330.,age)*(1.-smoothstep(-75.,8.,age))
		strike=smoothstep(-70.,12.,age)*(1.-smoothstep(110.,435.,age))
		if previous_contact> -INF:
			var previous_age := ms-previous_contact
			var overlap := 1.-smoothstep(120.,280.,previous_age)
			prep=lerpf(prep,smoothstep(-900.,-330.,previous_age)*(1.-smoothstep(-75.,8.,previous_age)),overlap)
			strike=lerpf(strike,smoothstep(-70.,12.,previous_age)*(1.-smoothstep(110.,435.,previous_age)),overlap)
	var hit_age := ms-note.feedback_ms
	var light := note.is_light_impact()
	var response_ms := 276. if light else 400.
	var recoil := smoothstep(0.,39. if light else 63.,hit_age)*(1.-smoothstep(76. if light else 112.,response_ms,hit_age))
	if light: recoil*=.64
	if note._grade=="miss": recoil=0.
	var impact := InkRun.action_pose(&"light_hit" if light else &"hit",hit_age/response_ms) if note._grade!="miss" else Vector3.ZERO
	var push := 1. if data["type"]=="hold" and data["state"]=="active" else 0.
	if form in ["thrower","pole"]:
		var ranged: bool = data["type"]=="parry"
		if form=="thrower" and ranged:
			bridge_figure.play_throw_pose(ms,age,ms-previous_contact,hit_age,recoil,impact)
		else:
			bridge_body(ms,age,push,recoil,ms-previous_contact,air,compression,ascent,ranged,direction,impact)
			if form=="thrower": rig["StoneHeld"].hide()
		pigment.set_shader_parameter("hit",(1.-smoothstep(0.,75.,hit_age))*.13 if hit_age>=0. else 0.)
		return
	var breath := sin(ms*.0032+float(data["id"]))
	var cut := InkRun.action_pose(&"slash",inverse_lerp(-60.,340.,age))
	var dir_x := -1. if direction=="left" else 1. if direction=="right" else 0.
	var dir_y := 1. if direction=="up" else -1. if direction=="down" else 0.
	if form in ["knife","captain"]:
		var previous_age := ms-previous_contact
		var carry := 1.-smoothstep(120.,280.,previous_age)
		cut=cut.lerp(InkRun.action_pose(&"slash",inverse_lerp(-60.,340.,previous_age)),carry)
		var prev_x := -1. if previous_direction=="left" else 1. if previous_direction=="right" else 0.
		var prev_y := 1. if previous_direction=="up" else -1. if previous_direction=="down" else 0.
		dir_x=lerpf(dir_x,prev_x,carry)
		dir_y=lerpf(dir_y,prev_y,carry)
	cut*=1.-maxf(recoil,push)
	var heavy := 1.25 if form=="captain" else 1.0
	rig["Pelvis"].position=Vector3(
		.025*breath-(.038+.032*dir_x)*strike+.028*dir_x*prep+.035*recoil,
		.77-(.052+.024*dir_y)*prep-(.028-.030*dir_y)*strike+.012*breath-.13*compression+.045*air+impact.x+.66*cut.x,
		.080*heavy*prep-.102*heavy*strike+.075*recoil+.29*impact.y)
	rig["Torso"].rotation=Vector3(
		-.09+(.13-.09*dir_y)*prep-(.28-.11*dir_y)*strike+.30*recoil-.14*push-.18*air-.14*compression+1.18*impact.y+.58*cut.y,
		.32*prep-.56*strike+impact.z,
		.06*recoil+(.065*prep-.085*strike)*dir_x)
	if form=="captain":
		rig["Pelvis"].position.y-=.055*prep+.078*strike
		rig["Torso"].rotation.x-=.15*strike
	rig["Head"].rotation=Vector3(.065-.10*prep+.12*strike-.15*recoil,-.20*prep+.35*strike,0)
	if not retreat_feet.is_empty():
		var step := InkRun.action_pose(&"retreat",1.-retreat_phase)*retreat_weight
		rig["Pelvis"].position.y+=step.x-.04*retreat_weight
		rig["Pelvis"].position.x+=.025*sin(retreat_phase*TAU)*retreat_weight
		rig["Torso"].rotation.x+=step.y+.08*retreat_weight
	for side: float in [-1.,1.]:
		var s := "L" if side<0. else "R"
		var step := Vector3(side*.15,.04,side*.23)
		if not retreat_feet.is_empty(): step=retreat_feet[0 if side<0. else 1]
		var descent := smoothstep(-.72,.55,-ascent)
		var folded := Vector3(side*.13,lerpf(.37,.075,descent) if side<0. else lerpf(.19,.31,descent),lerpf(-.13,-.29,descent) if side<0. else .25)
		step=step.lerp(folded,air)
		var pointed := lerpf(.37,.07,descent) if side<0. else lerpf(.68,.34,descent)
		CreekCrossing.place_boot(rig,s,step,-pointed*air)
		if not retreat_feet.is_empty() and air==0.: rig["Ankle"+s].global_basis=retreat_ankles[0 if side<0. else 1]
		rig["Shoulder"+s].rotation=Vector3(.60+side*.23+prep*(1.7 if side>0. else -.3)-strike*(.65 if side>0. else .2),side*.10,side*(.28+.25*prep))
		rig["Elbow"+s].rotation=Vector3(.85-.65*strike+.3*prep,0,0)
		rig["Wrist"+s].rotation=Vector3(-.45-.5*prep+.7*strike,0,side*.1)
		rig["Coat"+s].rotation=Vector3(-.10-.32*strike+.11*recoil-.34*air,side*.08,side*(.10+.16*air))
		rig["Ribbon"+s].rotation=Vector3(.10*breath-.25*strike-.38*air,.13*breath,0)
		rig["RibbonEnd"+s].rotation=Vector3(.13*sin(ms*.012+side-.7),0,.10*breath)
	if form=="knife":
		knife_stroke(ms,age,direction,recoil,air,push,ms-previous_contact,previous_direction)
	elif form=="captain":
		# The raised blade waits visibly; only the final 80 ms lead into contact.
		var delayed := captain_time(age)
		var previous_delayed := captain_time(ms-previous_contact)
		knife_stroke(ms,delayed,direction,recoil,air,push,previous_delayed,previous_direction)
	pigment.set_shader_parameter("hit",(1.-smoothstep(0.,75.,hit_age))*.13 if hit_age>=0. else 0.)
	trail(ms,strike>.4 and form not in ["thrower","pole"],false)

func captain_time(age: float) -> float:
	if age< -330.: return lerpf(-550.,-165.,clampf((age+900.)/570.,0.,1.))
	if age< -80.: return -165.
	if age<0.: return lerpf(-165.,0.,(age+80.)/80.)
	return age

func bridge_body(ms: float,age: float,push: float,recoil: float,previous_age: float=INF,air: float=0.,compression: float=0.,ascent: float=0.,ranged := true,direction := "right",impact := Vector3.ZERO) -> void:
	var windup := smoothstep(-420.,-160.,age)*(1.-smoothstep(-150.,10.,age))
	var release := smoothstep(-160.,0.,age)*(1.-smoothstep(80.,360.,age))
	var follow := smoothstep(0.,100.,age)*(1.-smoothstep(160.,380.,age))
	var overlap := 1.-smoothstep(BridgeFigure.THROW_FOLLOW_MS if ranged else 165.,330. if ranged else 295.,previous_age)
	if overlap>0.:
		windup=lerpf(windup,smoothstep(-420.,-160.,previous_age)*(1.-smoothstep(-150.,10.,previous_age)),overlap)
		release=lerpf(release,smoothstep(-160.,0.,previous_age)*(1.-smoothstep(80.,360.,previous_age)),overlap)
		follow=lerpf(follow,smoothstep(0.,100.,previous_age)*(1.-smoothstep(160.,380.,previous_age)),overlap)
	if form=="thrower" and not ranged and bridge_figure.anim_clips.has("melee") and retreat_feet.is_empty():
		bridge_figure.play_melee_pose(ms,age,previous_age,overlap,recoil,air,compression,impact)
		return
	var breath := sin(ms*.0031+float(note_id)*2.23)
	var balance := sin(ms*.00195+float(note_id)*1.71)
	var ready := .780 if form=="thrower" else .766
	if form=="thrower":
		var coil := _throw_phase(age,-510.,-136.,-109.,-18.)
		var drive := _throw_phase(age,-142.,-30.,51.,222.)
		var follow_throw := _throw_phase(age,-103.,15.,59.,259.)
		drive=lerpf(drive,_throw_phase(previous_age,-142.,-30.,51.,222.),overlap)
		follow_throw=lerpf(follow_throw,_throw_phase(previous_age,-103.,15.,59.,259.),overlap)
		coil*=1.-overlap
		rig["Pelvis"].position=Vector3(
			.009*balance+.041*coil-.038*drive+.036*recoil,
			ready-.050*coil-.029*drive-.050*push+.006*breath,
			.089*coil-.084*drive+.072*recoil)
		rig["Pelvis"].rotation=Vector3.ZERO
		rig["Torso"].rotation=Vector3(
			-.07+.079*coil-.233*follow_throw+.21*recoil-.16*push,
			.035*balance+.58*coil-.44*follow_throw,
			-.018*balance-.06*coil+.085*follow_throw)
		rig["Head"].rotation=Vector3(
			.035-rig["Torso"].rotation.x*.46+.022*breath,
			-rig["Torso"].rotation.y*.82,
			-rig["Torso"].rotation.z*.76)
	else:
		# Poleman: hip-then-shoulder kinetic chain with directional staff coil and rhythmic push drive.
		var p_load := _throw_phase(age,-420.,-175.,-155.,-25.)
		var p_drive := _throw_phase(age,-160.,-5.,105.,365.)
		var p_follow := _throw_phase(age,-10.,110.,175.,385.)
		if overlap>0.:
			p_load=lerpf(p_load,_throw_phase(previous_age,-420.,-175.,-155.,-25.),overlap)
			p_drive=lerpf(p_drive,_throw_phase(previous_age,-160.,-5.,105.,365.),overlap)
			p_follow=lerpf(p_follow,_throw_phase(previous_age,-10.,110.,175.,385.),overlap)
		var dir_p := .09 if direction=="down" else -.08 if direction=="up" else 0.
		var dir_y := -.16 if direction=="left" else .16 if direction=="right" else 0.
		var push_pulse := sin(ms*.0125)*push
		rig["Pelvis"].position=Vector3(
			.024*balance+.054*p_load-.062*p_drive+.036*recoil,
			ready-.062*p_load-.042*p_drive-.060*push-.012*push_pulse+.009*breath,
			.118*p_load-.106*p_drive-.035*push-.018*push_pulse+.072*recoil)
		rig["Pelvis"].rotation=Vector3.ZERO
		rig["Torso"].rotation=Vector3(
			-.07+(.12+dir_p)*p_load-(.25+dir_p*.5)*p_drive-.05*p_follow+.21*recoil-.18*push-.035*push_pulse,
			.14*balance+(.54+dir_y)*p_load-(.58+dir_y*.4)*p_drive-.15*p_follow,
			-.035*balance-.06*p_load+.085*p_drive)
		rig["Head"].rotation=Vector3(.035-rig["Torso"].rotation.x*.35+.022*breath,-rig["Torso"].rotation.y*.76,-rig["Torso"].rotation.z*.68)
	rig["Pelvis"].position.y+=.045*air-.13*compression+impact.x
	rig["Pelvis"].position.z+=.25*impact.y
	rig["Torso"].rotation+=Vector3(1.15*impact.y-.15*air-.13*compression,impact.z,0.)
	if not retreat_feet.is_empty():
		var step := InkRun.action_pose(&"retreat",1.-retreat_phase)*retreat_weight
		rig["Pelvis"].position.y+=step.x-.095*retreat_weight
		rig["Pelvis"].position.x+=.025*sin(retreat_phase*TAU)*retreat_weight
		rig["Torso"].rotation.x+=step.y
	for i in 2:
		var side := -1. if i==0 else 1.
		var suffix := "L" if i==0 else "R"
		var stagger := .19+.05*cos(float(note_id)*1.93) if form=="thrower" else .236
		var foot := Vector3(side*(.181 if form=="thrower" else .194),.04,side*stagger)
		if bridge_figure: foot.y=bridge_figure.sole_height
		if not retreat_feet.is_empty(): foot=retreat_feet[i]
		var descent := smoothstep(-.72,.55,-ascent)
		var folded := Vector3(side*.14,lerpf(.37,.08,descent) if i==0 else lerpf(.21,.33,descent),lerpf(-.12,-.28,descent) if i==0 else .25)
		foot=foot.lerp(folded,air)
		var pointed := lerpf(.37,.07,descent) if i==0 else lerpf(.68,.34,descent)
		var sole_frame := global_basis if retreat_feet.is_empty() else retreat_ankles[i]
		sole_frame = sole_frame*Basis(Vector3.RIGHT,-pointed*air)
		CreekCrossing.place_boot(rig,suffix,foot,0.)
		rig["Ankle"+suffix].global_basis=sole_frame
		var floor_error := lowest_sole(suffix).y-global_position.y
		foot.y-=(floor_error if retreat_feet.is_empty() else minf(floor_error,0.))*(1.-air)
		CreekCrossing.place_boot(rig,suffix,foot,0.)
		rig["Ankle"+suffix].global_basis=sole_frame
		if form=="pole":
			rig["Coat"+suffix].rotation=Vector3(-.10-.20*follow-.28*air,side*(.04+.09*windup),side*(.08+.12*air))
			rig["Ribbon"+suffix].rotation=Vector3(-.12*release,.06*sin(ms*.007+side),0)
			rig["RibbonEnd"+suffix].rotation=Vector3(.08*sin(ms*.009+side),0,0)
	if form=="thrower":
		var strike_goal := Vector3(.24,1.34,-.52) if direction=="up" else Vector3(.18,.94,-.52) if direction=="down" else Vector3(.02,1.15,-.50) if direction=="left" else Vector3(.38,1.15,-.54)
		var hand := Vector3(.34,.88,-.08).lerp(Vector3(.46,1.22,.16),windup).lerp(strike_goal,release)
		var offhand := Vector3(-.28,.96,-.26).lerp(Vector3(-.22,1.14,-.44),windup).lerp(Vector3(-.34,.86,.06),release)
		var elbow_r := Vector3(.48,-.56,.32).lerp(Vector3(.82,.10,.40),windup).lerp(Vector3(.62,-.10,-.24),release).lerp(Vector3(.55,-.42,.22),recoil)
		var elbow_l := Vector3(-.42,-.52,.28).lerp(Vector3(-.68,-.28,.64),release).lerp(Vector3(-.42,-.45,.25),recoil)
		hand+=Vector3(.018*balance,.011*breath,0.)*(1.-release)
		hand=hand.lerp(Vector3(.36,1.18,-.22),recoil)
		offhand=offhand.lerp(Vector3(-.30,1.16,-.26),recoil)
		FigureSkin.place_hand(self,rig,"R",hand,elbow_r,deg_to_rad(132.))
		var palm := rig["ElbowR"].global_basis*Basis(Vector3.RIGHT,-.16-.24*windup+.46*release)
		FigureSkin.turn_palm(rig["ElbowR"],rig["WristR"],palm)
		place_hand("L",offhand,elbow_l)
		rig["WristL"].global_basis=rig["ElbowL"].global_basis*Basis(Vector3.RIGHT,-.18)
	else:
		var staff := rig["Pole"]
		var axis := Vector3(-.95,.18+.14*balance,.14+.10*balance).normalized()
		var high := .72 if direction=="down" else -.28 if direction=="up" else .36
		var side_aim := -.22 if direction=="left" else -.44 if direction=="right" else -.36
		var strike_y := -.28 if direction=="down" else .40 if direction=="up" else -.06
		var push_pulse := sin(ms*.0125)*push
		axis=axis.slerp(Vector3(-.72,high,-.18).normalized(),windup)
		axis=axis.slerp(Vector3(side_aim,strike_y,-.90).normalized(),release)
		axis=axis.slerp(Vector3(-.95,.07+.04*push_pulse,-.30).normalized(),push)
		staff.position=Vector3(.058,.90+.023*breath,-.30)+Vector3(.062,.075,.14)*windup+Vector3(-.055,-.028,-.15)*release+Vector3(-.018,-.018,-.035)*follow+Vector3(0,-.080,-.055-.022*push_pulse)*push+Vector3(0,.08,.06)*recoil
		staff.basis=Basis(Quaternion(Vector3.FORWARD,axis))
		# Each palm rolls around the shaft towards its own forearm. Its centre
		# stays at the grip, even when the forward elbow is above the rear one.
		var centres := PackedVector3Array()
		for suffix: String in ["L","R"]:
			var station := .28 if suffix=="L" else -.28
			var shoulder := to_local(rig["Shoulder"+suffix].global_position)
			var pose := staff_grip(suffix,staff.position+axis*station,axis)
			centres.append(shoulder+pose.basis*Vector3(0,-.098,-.018)-axis*station)
		var left := centres[0]
		var right := centres[1]
		var span := left.distance_to(right)
		var reach := rig["ElbowL"].position.length()+rig["WristL"].position.length()-.002
		if maxf(staff.position.distance_to(left),staff.position.distance_to(right))>reach:
			var far := left if staff.position.distance_squared_to(left)>staff.position.distance_squared_to(right) else right
			var closest := far+(staff.position-far).limit_length(reach)
			if maxf(closest.distance_to(left),closest.distance_to(right))>reach+.00001:
				var mid := (left+right)*.5
				var rim := (staff.position-mid).slide((right-left).normalized())
				closest=mid+rim.limit_length(sqrt(maxf(0.,reach*reach-span*span*.25)))
			staff.position=closest
		for suffix: String in ["L","R"]:
			var grip := staff.position+axis*(-.28 if suffix=="R" else .28)
			var pose := staff_grip(suffix,grip,axis)
			var goal := grip-pose.basis*Vector3(0,-.098,-.018)
			place_hand(suffix,goal,pose.origin-to_local(rig["Shoulder"+suffix].global_position))
			FigureSkin.turn_palm(rig["Elbow"+suffix],rig["Wrist"+suffix],global_basis*pose.basis)
	if bridge_figure:
		bridge_figure.follow_pose(ms,.18,.61)
	else:
		leg_skin.follow_pose()
		tailored_cloth.advance(ms)

## The leading hand grips over the shaft. The rear hand rolls the opposite
## way so its elbow opens beside the ribs during a thrust.
func staff_grip(side: String,grip: Vector3,shaft: Vector3) -> Transform3D:
	var shoulder := to_local(rig["Shoulder"+side].global_position)
	var upper_length := rig["Elbow"+side].position.length()
	var rear := side=="R"
	var flex := .70 if rear else clampf((grip-shoulder).dot(shaft)*1.3,-.45,.45)
	var lever := Basis(Vector3.RIGHT,flex)*rig["Wrist"+side].position+Vector3(0,-.098,-.018)
	var centre := grip-shaft*lever.dot(Vector3.FORWARD)
	var span := centre-shoulder
	var radial := span.slide(shaft)
	var radius := lever.slide(Vector3.FORWARD).length()
	var roll_limit := .60 if rear else 1.
	var cosine := clampf((span.length_squared()+radius*radius-upper_length*upper_length)/(2.*radius*maxf(radial.length(),.0001)),-roll_limit,roll_limit)
	var tangent := radial.normalized()
	var outward := shaft.cross(tangent) if rear else -shaft.cross(tangent)
	var fingers := tangent*cosine+outward*sqrt(maxf(0.,1.-cosine*cosine))
	var wrist := Basis.looking_at(shaft,-fingers)
	return Transform3D(wrist,grip-wrist*lever)

func _throw_phase(age: float,rise_a: float,rise_b: float,fall_a: float,fall_b: float) -> float:
	return smoothstep(rise_a,rise_b,age)*(1.-smoothstep(fall_a,fall_b,age))

const STROKE_TURN := {"up":Vector2(-.25,.30),"down":Vector2(.32,-.25),"left":Vector2(-.60,.67),"right":Vector2(.64,-.66)}

func stroke_turn(age: float,direction: String) -> float:
	var turns: Vector2=STROKE_TURN[direction]
	if age< -142.: return turns.x*smoothstep(-550.,-142.,age)
	if age<0.:
		var u := (age+142.)/142.
		return lerpf(turns.x,turns.y,lerpf(u,smoothstep(0.,1.,u),.55))
	return turns.y*(1.-smoothstep(115.,460.,age))

func knife_stroke(ms: float,age: float,direction: String,recoil: float,air: float,push: float,previous_age: float=INF,previous_direction: String="right") -> void:
	var overlap := 1.-smoothstep(120.,280.,previous_age)
	var turn := stroke_turn(age,direction)
	if overlap>0.: turn=lerpf(turn,stroke_turn(previous_age,previous_direction),overlap)
	var idle := 1.-smoothstep(-550.,-142.,age)*(1.-smoothstep(115.,420.,age))
	if overlap>0.: idle=lerpf(idle,smoothstep(115.,420.,previous_age),overlap)
	var t := fposmod(ms*.001,SWORD_IDLE.length)
	rig["Torso"].rotation.y=turn*(1.-recoil*.65)*(1.-push*.75)+.24*recoil
	var library: AnimationLibrary=SABER_ACTIONS[form]
	var attack := library.get_animation(direction)
	var prior := library.get_animation(previous_direction)
	var track := 0
	for joint: String in ["ShoulderR","ElbowR","WristR"]:
		var key := attack.rotation_track_interpolate(track,clampf((age+550.)*.001,0.,1.01))
		if overlap>0.:
			key=key.slerp(prior.rotation_track_interpolate(track,clampf((previous_age+550.)*.001,0.,1.01)),overlap)
		if recoil>0. or push>0.:
			key=key.slerp(attack.rotation_track_interpolate(track,0.),maxf(recoil*.68,push))
		rig[joint].quaternion=key
		track+=1
	var other := SWORD_IDLE.position_track_interpolate(2,t)
	var counterbalance := to_local(rig["ShoulderL"].global_position)+Vector3(other.x*.25,other.y*.82-.080,other.z*.20-.105)
	var active_cut := 1.-idle
	counterbalance+=Vector3(-.075*absf(turn)-.035*active_cut,.08*air+.045*active_cut*clampf(-turn,-1.,1.),-.135*turn+.04*active_cut)
	counterbalance=counterbalance.lerp(Vector3(-.23,1.14,-.23),recoil*.8)
	var offhand := counterbalance.lerp(Vector3(-.14,1.08,-.35),push)
	if stockade_guard: offhand+=Vector3(-.026,0.,-.008)
	if form=="knife":
		FigureSkin.place_hand(self,rig,"L",offhand,Vector3(-.54,-.53,.39),deg_to_rad(124.))
	else:
		place_hand("L",offhand,Vector3(-.30,-.18,.70))
	if stockade_guard:
		rig["ElbowL"].rotate_object_local(rig["WristL"].position.normalized(),.65)
	rig["WristL"].basis=Basis(Vector3.RIGHT,-.09+.26*push)*Basis(Vector3.FORWARD,.10)
	rig["Head"].global_basis=global_basis*Basis(Vector3.UP,-.10+.14*turn)*Basis(Vector3.RIGHT,-.025-.055*air+.095*recoil)

## The chart fixes the blade direction. Let the elbow travel with the grip so
## reaching a high or low guard never requires folding the palm back over the cuff.
func aim_sword(hand_at: Vector3,blade_frame: Basis) -> void:
	var upper := rig["ShoulderR"]
	var forearm := rig["ElbowR"]
	var wrist := rig["WristR"]
	var shoulder_at := to_local(upper.global_position)
	var reach := hand_at-shoulder_at-Vector3(.40,-.66,.43)*forearm.position.length()
	reach/=sqrt(reach.length_squared()+.0144)
	var palm := blade_frame*rig["SwordGrip"].basis.inverse()
	var rest_axis := wrist.position.normalized()
	var blade_axis := -blade_frame.z
	var roll_from := (palm*rest_axis).slide(blade_axis).normalized()
	var roll := atan2(blade_axis.cross(roll_from).dot(reach),1.16+roll_from.dot(reach))
	palm=Basis(blade_axis,roll)*palm
	var fore_dir := (palm*rest_axis+.42*reach).normalized()
	var elbow_dir := hand_at-shoulder_at-fore_dir*wrist.position.length()
	var outside := Vector3(.80,-.50,.32).normalized()
	var clearance := elbow_dir.dot(outside)
	elbow_dir=elbow_dir.slide(outside)+outside*(.085+.5*(clearance+sqrt(clearance*clearance+.0016)))
	var flex := fore_dir.angle_to(elbow_dir)
	if flex>FigureSkin.MAX_ELBOW_FLEX:
		elbow_dir=fore_dir.slerp(elbow_dir.normalized(),FigureSkin.MAX_ELBOW_FLEX/flex)
	# Convert rotations without round-tripping the fixed joint positions through world space.
	upper.basis=upper.get_parent_node_3d().global_basis.inverse()*global_basis*FigureSkin.upper_arm_frame(forearm.position,elbow_dir,fore_dir)
	forearm.basis=forearm.get_parent_node_3d().global_basis.inverse()*global_basis*Basis(Quaternion(palm*rest_axis,fore_dir))*palm
	wrist.basis=wrist.get_parent_node_3d().global_basis.inverse()*global_basis*palm

func meet_blade(contact: Vector3,weight: float) -> void:
	var wrist := rig["WristR"]
	wrist.quaternion=wrist.quaternion.slerp(Quaternion.from_euler(Vector3(-.15,.10,.06)),weight)
	var grip := rig["SwordGrip"]
	var shoulder := rig["ShoulderR"]
	var depth := clampf(shoulder.global_position.distance_to(contact)-.22,.20,.61 if form=="knife" else .91)
	var edge := traveler.edge_at(depth) if traveler else Vector3.FORWARD*depth
	FigureSkin.meet_contact(shoulder,rig["ElbowR"],grip.to_global(edge),contact,
		global_basis*Vector3(.76,-.70,.36),weight)

func pose_sole(side: String,pitch: float,toe_flex: float) -> float:
	var toe := rig["Toe"+side]
	toe.rotation.x=toe_flex
	var samples := sole_samples[side]
	var shaped := PackedVector3Array()
	shaped.resize(samples.size())
	var rolling := Basis(Vector3.RIGHT,pitch)
	var toe_transform := toe.transform
	var height := 0.
	for i in samples.size():
		var v := samples[i]
		var rest := Vector3(v.x,v.y,v.z)
		var point := rest.lerp(toe_transform*(rest-toe_transform.origin),v.w)
		shaped[i]=point
		height=maxf(height,-(rolling*point).y)
	boots[side]=shaped
	return height

func lowest_sole(side: String) -> Vector3:
	var shoe := rig["Ankle"+side] if traveler else rig["Shoe"+side]
	var lowest := Vector3(0,INF,0)
	for vertex: Vector3 in boots[side]:
		var at := shoe.to_global(vertex)
		if at.y<lowest.y: lowest=at
	return lowest

func settle_on_roof(space: PhysicsDirectSpaceState3D,fit_stance := false) -> void:
	var correction := 0.
	if bridge_figure:
		# The thrower's soles span several tiles. Measure their actual contacts
		# so a steep tile seam cannot tilt the support plane under the whole body.
		var ray := PhysicsRayQueryParameters3D.new()
		ray.collision_mask=CampaignPassage.GROUND
		for side: String in boots:
			var shoe := rig["Shoe"+side]
			for vertex: Vector3 in boots[side]:
				var sole := shoe.to_global(vertex)
				ray.from=sole+Vector3.UP*.7
				ray.to=sole-Vector3.UP*.7
				var support := space.intersect_ray(ray)
				if not support.is_empty():
					correction=maxf(correction,support["position"].y-sole.y)
		position.y+=correction
		return
	var targets: Dictionary[String,Vector3] = {}
	for side: String in ["L","R"]:
		var sole := lowest_sole(side)
		var support := space.intersect_ray(PhysicsRayQueryParameters3D.create(sole+Vector3.UP*.7,sole-Vector3.UP*.7,CampaignPassage.GROUND))
		if support.is_empty(): continue
		var plane: Vector3=support["normal"]
		var shoe := rig["Ankle"+side] if traveler else rig["Shoe"+side]
		var lift := 0.
		if fit_stance:
			var ankle := rig["Ankle"+side]
			if not retreat_feet.is_empty():
				var phase := fposmod(retreat_phase-(.5 if side=="R" else 0.),1.)
				lift=.075*sin(PI*clampf((phase-.32)/.68,0.,1.))*global_basis.y.length()
			var align := Quaternion(ankle.global_basis.y.normalized(),plane)
			ankle.global_basis=Basis(Quaternion.IDENTITY.slerp(align,1.-smoothstep(0.,.055,lift)))*ankle.global_basis
		var shift := -INF
		for vertex: Vector3 in boots[side]:
			shift=maxf(shift,plane.dot(support["position"]-shoe.to_global(vertex))/plane.y)
		shift+=lift
		correction=shift if fit_stance and targets.is_empty() else maxf(correction,shift)
		if fit_stance: targets[side]=rig["Ankle"+side].global_position+Vector3.UP*shift
	position.y+=correction
	for side: String in targets:
		var ankle := rig["Ankle"+side]
		var orientation := ankle.global_basis
		CreekCrossing.place_boot(rig,side,to_local(targets[side]),0.)
		ankle.global_basis=orientation

func place_hand(suffix: String,target: Vector3,bend_hint: Vector3=Vector3.ZERO) -> void:
	var bend := Vector3(-1. if suffix=="L" else 1.,-.25,.15)
	if bend_hint!=Vector3.ZERO: bend=bend_hint
	FigureSkin.place_hand(self,rig,suffix,target,bend)

func trail(ms: float,active: bool,gold: bool) -> void:
	if not strokes.is_empty() and ms<float(strokes[-1]["ms"]): strokes.clear()
	while not strokes.is_empty() and (ms<float(strokes[0]["ms"]) or ms-float(strokes[0]["ms"])>100.): strokes.pop_front()
	if active and (strokes.is_empty() or ms>float(strokes[-1]["ms"])):
		var sword := rig["SwordGrip"]
		var tip := traveler.cutting_edge[-1] if traveler else Vector3(.025,0,-(.64 if form=="knife" else .98))
		var base := traveler.edge_at(.20) if traveler else Vector3(0,0,-.20)
		strokes.append({"ms":ms,"tip":sword.to_global(tip),"base":sword.to_global(base)})
	blade.clear_surfaces()
	if strokes.size()<2: return
	blade.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for mark: Dictionary in strokes:
		var age := clampf((ms-float(mark["ms"]))/100.,0.,1.)
		var alpha := (1.-age)*.82
		blade.surface_set_color(Color("#e5c276" if gold else "#d9ede2",alpha))
		blade.surface_set_uv(Vector2(age,1.))
		blade.surface_add_vertex(to_local(mark["tip"]))
		blade.surface_set_color(Color("#9c7c48" if gold else "#557e75",alpha*.32))
		blade.surface_set_uv(Vector2(age,0.))
		blade.surface_add_vertex(to_local(mark["base"]))
	blade.surface_end()
