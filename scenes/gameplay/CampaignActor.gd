class_name CampaignActor
extends Node3D

const FORMS := {
	"traveler": preload("res://assets/world/campaign/road_traveler.glb"),
	"thrower": preload("res://assets/world/campaign/thrower.glb"),
	"pole": preload("res://assets/world/campaign/pole.glb"),
	"captain": preload("res://assets/world/campaign/captain.glb"),
	"knife": preload("res://assets/world/campaign/night_swordsman.glb"),
	"general": preload("res://assets/world/campaign/harbour_general.glb"),
	"horse": preload("res://assets/world/campaign/harbour_horse.glb")
}
const SWORD_IDLE: Animation = preload("res://assets/world/campaign/sword_idle.tres")
const PUSH_LOOP: Animation = preload("res://assets/world/campaign/push_loop.tres")
var form: String
var note_id := -1
var rig: Dictionary[String,Node3D] = {}
var pigment := ShaderMaterial.new()
var blade := ImmediateMesh.new()
var strokes: Array[Dictionary] = []
var cloth: CampaignCloth
var tailored_cloth: CreekCloth
var leg_skin: FigureSkin
var sole_vertices := PackedVector3Array()
var boots: Dictionary[String,PackedVector3Array] = {}
var retreat_feet := PackedVector3Array()
var retreat_ankles: Array[Basis] = []
var retreat_phase := 0.
var retreat_weight := 0.
var lantern := Vector4.ZERO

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

func build(kind: String) -> void:
	form=kind
	var body := (FORMS[form] as PackedScene).instantiate() as Node3D
	add_child(body)
	pigment.shader=preload("res://scenes/gameplay/CampaignFigure.gdshader")
	if form in ["traveler","knife"]:
		pigment.shader=preload("res://scenes/gameplay/CampaignTailoredFigure.gdshader")
	pigment.set_shader_parameter("wash",preload("res://assets/art/costume_brush_wash.png"))
	for part: Node3D in body.find_children("*","Node3D",true,false):
		var joint_name := str(part.name) if form in ["traveler","knife"] else str(part.name).get_slice("__",1)
		rig[joint_name]=part
		if part is MeshInstance3D: (part as MeshInstance3D).material_override=pigment
	if form in ["traveler","knife"]:
		for s: String in ["L","R"]: rig["Shoe"+s]=rig["Soft boot "+s]
		leg_skin=FigureSkin.new(rig)
		tailored_cloth=CreekCloth.new()
		var pattern: JSON=preload("res://assets/world/campaign/road_cloth.json") if form=="traveler" else preload("res://assets/world/campaign/night_cloth.json")
		tailored_cloth.configure([rig],[pattern.data],pigment)
	if form!="horse":
		for side: String in ["L","R"]:
			boots[side]=(rig["Shoe"+side] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if form=="traveler":
		var shoe := rig["ShoeL"] as MeshInstance3D
		var vertices: PackedVector3Array=shoe.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for vertex: Vector3 in vertices: sole_vertices.append(shoe.transform*vertex)
	if form in ["thrower","pole"]:
		cloth=CampaignCloth.new()
		cloth.build(self)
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
	pigment.set_shader_parameter("page_opacity",weight)
	if cloth:
		for dye: ShaderMaterial in cloth.pigments: dye.set_shader_parameter("page_opacity",weight)

func light_from_lantern(anchor: Vector4) -> void:
	if lantern==anchor: return
	lantern=anchor
	pigment.set_shader_parameter("lantern",anchor)
	if cloth:
		for dye: ShaderMaterial in cloth.pigments: dye.set_shader_parameter("lantern",anchor)

func hero_pose(ms: float, actor: Player) -> void:
	hero_body(ms,actor)
	finish_dressed_pose(ms)

func finish_dressed_pose(ms: float) -> void:
	leg_skin.follow_pose()
	for side: String in ["L","R"]:
		var forearm := rig["Wrist"+side].quaternion.inverse()
		(rig["Anatomical hand "+side] as MeshInstance3D).set_instance_shader_parameter("forearm_rotation",Vector4(forearm.x,forearm.y,forearm.z,forearm.w))
	tailored_cloth.advance(ms)

func hero_body(ms: float, actor: Player) -> void:
	var phase := actor.stride_phase*.25
	var cycle := phase*TAU
	var air := actor.jump_phase
	var flight := sin(PI*clampf(air,0.,1.)) if air>=0. else 0.
	var drive := actor.run_drive
	var weight := actor._cut_weight
	var advance := actor.footwork_weight*(1.-flight)
	var transfer := sin(TAU*(actor.footwork_phase-.03))
	var cut := actor._cut_pose
	var lean := -InkRun.torso_lean(fposmod(phase,1.),actor.ground_angle,drive)
	# On the way up the trunk follows the push, then opens before the reaching foot.
	var air_turn := sin(TAU*clampf(air,0.,1.))
	lean=lerpf(lean,-.23-.10*air_turn,flight)
	lean=lerpf(lean,-deg_to_rad(cut.w),weight)
	var twist := .11*sin(cycle)*(1.-weight)+.48*actor._cut_turn*sin((1.-actor._slash_alpha)*PI)*weight
	rig["Pelvis"].position=Vector3(.014*sin(cycle),lerpf(.89,.84,drive)+.025*cos(2.*cycle)+.04*flight,0.)
	rig["Pelvis"].position=rig["Pelvis"].position.lerp(Vector3(-.024*transfer,.817+.012*cos(actor.footwork_phase*TAU*2.),-.035),advance)
	var pressure := sin(2.*cycle-.75)
	lean=lerpf(lean,-.245-.034*pressure,actor.push_weight)
	rig["Torso"].rotation=Vector3(lean+.23*actor._hurt_flash,twist*(1.-actor.push_weight),.035*air_turn*(1.-weight))
	# Track the opponent with the eyes and chin while the shoulders twist underneath.
	rig["Head"].global_basis=global_basis*Basis(Vector3.UP,-.13+.14*twist)*Basis(Vector3.RIGHT,.095*lean+.035*air_turn+.08*actor._hurt_flash)
	for side: float in [-1.,1.]:
		var suffix := "L" if side<0. else "R"
		var p := fposmod(phase+(.5 if side>0. else 0.),1.)
		var sole := actor.run_feet[0 if side<0. else 1]
		var descent := smoothstep(.50,.96,air)
		var airborne := Vector2(lerpf(-8.,43.,descent),-37.+31.*descent) if side<0. else Vector2(-49.+30.*descent,-43.+33.*descent)
		sole=sole.lerp(airborne,flight)
		var pitch := -InkRun.shoe_pitch(p,drive)*(1.-flight)*.55
		pitch=lerpf(pitch,0.,advance)
		var clearance := INF
		var rolling := Basis(Vector3.RIGHT,pitch)
		for vertex: Vector3 in sole_vertices: clearance=minf(clearance,(rolling*vertex).y)
		CreekCrossing.place_boot(rig,suffix,Vector3(side*lerpf(.105,.16,advance),-clearance-sole.y*.01,-sole.x*.01),pitch)
		var run := InkRun.arm_angles(p,drive)
		var shoulder := run.x-lean
		var elbow := run.y-run.x
		shoulder=lerpf(shoulder,.20-.22*side+.24*air_turn*side,flight)
		elbow=lerpf(elbow,.78+.16*side+.14*air_turn,flight)
		var wrist := -.20
		if side>0.:
			shoulder=lerp_angle(shoulder,deg_to_rad(cut.x)-lean,weight)
			elbow=lerp_angle(elbow,deg_to_rad(cut.y-cut.x),weight)
			wrist=lerp_angle(wrist,-deg_to_rad(cut.z)-(lean+shoulder+elbow),weight)
		else:
			shoulder=lerpf(shoulder,-.70-lean,weight)
			elbow=lerpf(elbow,.85,weight)
		rig["Shoulder"+suffix].rotation=Vector3(shoulder,side*.10,side*.13)
		rig["Elbow"+suffix].rotation=Vector3(elbow,0,0)
		rig["Wrist"+suffix].rotation=Vector3(wrist,0,0)
		rig["Coat"+suffix].rotation=Vector3(-.25-.24*drive+.10*sin(cycle+side),side*.05,side*.08)
		rig["Ribbon"+suffix].rotation=Vector3(-lean+.07*sin(ms*.012+side),-.24*twist,.08*sin(ms*.009))
		rig["RibbonEnd"+suffix].rotation=Vector3(.12*sin(ms*.012+side-.7),0,.12*sin(ms*.009-.9))
	rig["SwordGrip"].visible=weight>.04 or actor.push_weight>.015
	rig["SheathedGrip"].visible=not rig["SwordGrip"].visible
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
			hand.global_basis=old_wrist.slerp(global_basis*stance,actor.push_weight)
	trail(ms,weight>.45 and actor.state in [Player.ActionState.SLASH,Player.ActionState.FRENZY],actor.is_fever)

func enemy_pose(ms: float,note: NoteObject,air: float=0.,compression: float=0.,ascent: float=0.) -> void:
	var data := note.note_data
	var contact := float(data["time_ms"])
	var direction := "right"
	var previous_contact := -INF
	var previous_direction := "right"
	if data["type"] in ["note","hold"]: direction=data["dir"]
	if data["type"]=="parry":
		for shot: Dictionary in data["volley"]:
			if float(shot["time_ms"])!=float(data["volley"][0]["time_ms"]): previous_contact=contact
			contact=float(shot["time_ms"])-NoteObject.ARROW_FLIGHT_MS
			if contact+165.>=ms: break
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
	var recoil := smoothstep(0.,70.,hit_age)*(1.-smoothstep(120.,430.,hit_age)) if note._grade!="miss" else 0.
	var push := 1. if data["type"]=="hold" and data["state"]=="active" else 0.
	if form in ["thrower","pole"]:
		bridge_body(ms,age,push,recoil,ms-previous_contact,air,compression,ascent)
		pigment.set_shader_parameter("hit",(1.-smoothstep(0.,75.,hit_age))*.13 if hit_age>=0. else 0.)
		cloth.bridge_pose(ms,age,push,hit_age if note._grade!="miss" else INF,ms-previous_contact,air,self)
		if form=="thrower": rig["StoneHeld"].visible=data["type"]=="parry" and age<0.
		return
	var breath := sin(ms*.004+float(data["id"]))
	rig["Pelvis"].position=Vector3(0,.71-.035*prep+.018*breath-.13*compression+.045*air,-.06*strike+.07*recoil)
	rig["Torso"].rotation=Vector3(-.10+.12*prep-.27*strike+.30*recoil-.14*push-.18*air-.14*compression,.30*prep-.55*strike,.06*recoil)
	if form=="captain":
		rig["Pelvis"].position.y-=.045*prep+.065*strike
		rig["Torso"].rotation.x-=.13*strike
	rig["Head"].rotation=Vector3(.07-.10*prep+.12*strike-.15*recoil,-.20*prep+.35*strike,0)
	if not retreat_feet.is_empty():
		rig["Pelvis"].position.y-=.04*retreat_weight
		rig["Pelvis"].position.x+=.025*sin(retreat_phase*TAU)*retreat_weight
		rig["Torso"].rotation.x+=.08*retreat_weight
	for side: float in [-1.,1.]:
		var s := "L" if side<0. else "R"
		var step := Vector3(side*.16,.04,side*.33-.14*strike)
		if not retreat_feet.is_empty(): step=retreat_feet[0 if side<0. else 1]
		var folded := Vector3(side*.13,.23+.17*maxf(ascent,0.) if side<0. else .39,.37 if side<0. else -.31)
		step=step.lerp(folded,air)
		CreekCrossing.place_boot(rig,s,step,-.22*air)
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

func bridge_body(ms: float,age: float,push: float,recoil: float,previous_age: float=INF,air: float=0.,compression: float=0.,ascent: float=0.) -> void:
	var windup := smoothstep(-420.,-160.,age)*(1.-smoothstep(-150.,10.,age))
	var release := smoothstep(-160.,0.,age)*(1.-smoothstep(80.,360.,age))
	var follow := smoothstep(0.,100.,age)*(1.-smoothstep(160.,380.,age))
	var overlap := 1.-smoothstep(165.,295.,previous_age)
	if overlap>0.:
		windup=lerpf(windup,smoothstep(-420.,-160.,previous_age)*(1.-smoothstep(-150.,10.,previous_age)),overlap)
		release=lerpf(release,smoothstep(-160.,0.,previous_age)*(1.-smoothstep(80.,360.,previous_age)),overlap)
		follow=lerpf(follow,smoothstep(0.,100.,previous_age)*(1.-smoothstep(160.,380.,previous_age)),overlap)
	var breath := sin(ms*.003)*.006
	rig["Pelvis"].position=Vector3(.02*windup-.025*release,.68-.025*windup-.045*push+breath,.05*windup-.045*release+.045*recoil)
	rig["Pelvis"].rotation=Vector3.ZERO
	rig["Torso"].rotation=Vector3(-.08+.08*windup-.18*release+.20*recoil-.16*push,.42*windup-.47*release-.15*follow,0)
	rig["Head"].rotation=Vector3(.03,-.18*windup+.20*release,0)
	rig["Pelvis"].position.y+=.045*air-.13*compression
	rig["Torso"].rotation.x-=.15*air+.13*compression
	if not retreat_feet.is_empty():
		rig["Pelvis"].position.y-=.04*retreat_weight
		rig["Pelvis"].position.x+=.025*sin(retreat_phase*TAU)*retreat_weight
	for i in 2:
		var side := -1. if i==0 else 1.
		var suffix := "L" if i==0 else "R"
		var foot := Vector3(side*.18,.04,side*.26)
		if not retreat_feet.is_empty(): foot=retreat_feet[i]
		var folded := Vector3(side*.14,.24+.14*maxf(ascent,0.) if i==0 else .38,.33 if i==0 else -.28)
		foot=foot.lerp(folded,air)
		CreekCrossing.place_boot(rig,suffix,foot,0.)
		rig["Ankle"+suffix].global_basis=global_basis if retreat_ankles.is_empty() or retreat_feet.is_empty() else retreat_ankles[i]
		var floor_error := lowest_sole(suffix).y-global_position.y
		foot.y-=(floor_error if retreat_feet.is_empty() else minf(floor_error,0.))*(1.-air)
		CreekCrossing.place_boot(rig,suffix,foot,0.)
		rig["Ankle"+suffix].global_basis=global_basis if retreat_ankles.is_empty() or retreat_feet.is_empty() else retreat_ankles[i]
		rig["Coat"+suffix].rotation=Vector3(-.10-.12*release,side*.04,side*.08)
		rig["Ribbon"+suffix].rotation=Vector3(-.12*release,.06*sin(ms*.007+side),0)
		rig["RibbonEnd"+suffix].rotation=Vector3(.08*sin(ms*.009+side),0,0)
	if form=="thrower":
		var hand := throw_hand(age).lerp(throw_hand(previous_age),overlap)
		hand=hand.lerp(Vector3(.22,1.18,-.21),recoil)
		place_hand("R",hand)
		rig["WristR"].global_basis=global_basis*Basis(Vector3.RIGHT,-.7*windup+.5*release)
		place_hand("L",Vector3(-.27,.95,-.20).lerp(Vector3(-.39,1.12,.10),windup).lerp(Vector3(-.28,1.10,-.25),recoil))
	else:
		var staff := rig["Pole"]
		var axis := Vector3(-.62,.10,-.78).normalized()
		axis=axis.slerp(Vector3(-.50,.61,-.62).normalized(),windup)
		axis=axis.slerp(Vector3(-.23,-.09,-.97).normalized(),release*.65)
		axis=axis.slerp(Vector3(-.95,.08,-.30).normalized(),push)
		staff.position=Vector3(.02,1.02,-.19)+Vector3(.05,.03,.16)*windup+Vector3(-.02,-.08,-.10)*release+Vector3(0,-.10,-.04)*push+Vector3(0,.08,.06)*recoil
		staff.basis=Basis(Quaternion(Vector3.FORWARD,axis))
		for suffix: String in ["L","R"]:
			var grip := staff.position+axis*(-.28 if suffix=="R" else .28)
			var wrist := Basis(Vector3.UP,atan2(-axis.x,-axis.z))
			place_hand(suffix,grip-wrist*Vector3(0,-.098,-.018))
			rig["Wrist"+suffix].global_basis=global_basis*wrist

func throw_hand(age: float) -> Vector3:
	var ready := Vector3(.29,.89,-.13)
	var cocked := Vector3(.32,1.38,.11)
	var extended := Vector3(.13,1.20,-.40)
	if age< -160.: return ready.lerp(cocked,smoothstep(-420.,-160.,age))
	if age<0.: return cocked.lerp(extended,smoothstep(-160.,0.,age))
	if age<100.: return extended.lerp(Vector3(-.15,.94,-.36),smoothstep(0.,100.,age))
	return Vector3(-.15,.94,-.36).lerp(ready,smoothstep(100.,380.,age))

func _knife_shape(age: float,direction: String) -> Array:
	# Wrist positions and blade axes describe readable silhouettes in actor space.
	var ready := Vector3(.265,.84,-.085)
	var ready_axis := (Vector3(.16,-.94,-.28) if form=="knife" else Vector3(-.11,.94,-.32)).normalized()
	var poses: Array
	match direction:
		"up": poses=[Vector3(.32,.72,-.10),Vector3(.16,1.22,-.43),Vector3(.05,1.49,-.23),Vector3(.12,-.78,-.62),Vector3(0,.76,-.65),Vector3(-.12,.96,-.25),-.25,.30]
		"down": poses=[Vector3(.26,1.58,.02),Vector3(.12,1.06,-.47),Vector3(.05,.77,-.31),Vector3(.12,.80,.59),Vector3(0,-.80,-.60),Vector3(-.15,-.96,-.22),.32,-.25]
		"left": poses=[Vector3(-.23,1.22,-.20),Vector3(.18,1.12,-.46),Vector3(.40,1.04,-.15),Vector3(-.94,.22,-.26),Vector3(.91,.04,-.41),Vector3(.97,-.15,.18),-.60,.67]
		_: poses=[Vector3(.43,1.17,.10),Vector3(.10,1.09,-.48),Vector3(-.22,1.02,-.26),Vector3(.95,.24,.20),Vector3(-.89,-.08,-.45),Vector3(-.98,-.12,.16),.64,-.66]
	var t := smoothstep(-550.,-165.,age)
	var hand := ready.lerp(poses[0],t)
	var ready_rotation := Basis.looking_at(ready_axis,Vector3.RIGHT).get_rotation_quaternion()
	var axis := ready_rotation.slerp(Quaternion(Vector3.FORWARD,(poses[3] as Vector3).normalized()),t)
	var turn := float(poses[6])*t
	if age>=-165.:
		t=smoothstep(-165.,0.,age)
		hand=(poses[0] as Vector3).lerp(poses[1],t)
		axis=Quaternion(Vector3.FORWARD,(poses[3] as Vector3).normalized()).slerp(Quaternion(Vector3.FORWARD,(poses[4] as Vector3).normalized()),t)
		turn=lerpf(poses[6],poses[7],t)
	if age>=0.:
		t=smoothstep(0.,115.,age)
		hand=(poses[1] as Vector3).lerp(poses[2],t)
		axis=Quaternion(Vector3.FORWARD,(poses[4] as Vector3).normalized()).slerp(Quaternion(Vector3.FORWARD,(poses[5] as Vector3).normalized()),t)
		turn=poses[7]
	if age>=115.:
		t=smoothstep(115.,420.,age)
		hand=(poses[2] as Vector3).lerp(ready,t)
		axis=Quaternion(Vector3.FORWARD,(poses[5] as Vector3).normalized()).slerp(ready_rotation,t)
		turn=lerpf(poses[7],0.,t)
	return [hand,axis,turn]

func knife_stroke(ms: float,age: float,direction: String,recoil: float,air: float,push: float,previous_age: float=INF,previous_direction: String="right") -> void:
	var shape := _knife_shape(age,direction)
	var overlap := 1.-smoothstep(120.,280.,previous_age)
	if overlap>0.:
		var previous := _knife_shape(previous_age,previous_direction)
		shape[0]=(shape[0] as Vector3).lerp(previous[0],overlap)
		shape[1]=(shape[1] as Quaternion).slerp(previous[1],overlap)
		shape[2]=lerpf(shape[2],previous[2],overlap)
	var hand: Vector3=shape[0]
	var axis: Quaternion=shape[1]
	var turn: float=shape[2]
	var idle := 1.-smoothstep(-550.,-165.,age)*(1.-smoothstep(115.,420.,age))
	if overlap>0.: idle=lerpf(idle,smoothstep(115.,420.,previous_age),overlap)
	var t := fposmod(ms*.001,SWORD_IDLE.length)
	rig["Torso"].rotation.y=turn*(1.-recoil*.65)*(1.-push*.75)+.24*recoil
	var shoulder := to_local(rig["ShoulderR"].global_position)
	var motion := SWORD_IDLE.position_track_interpolate(0,t)
	hand=hand.lerp(shoulder+Vector3(motion.x*.48,motion.y*.89,motion.z*.44-.11),idle)
	hand=hand.lerp(Vector3(.29,1.04,-.18),recoil*.70)
	hand=hand.lerp(Vector3(.20,.94,-.25),push)
	var pole := SWORD_IDLE.position_track_interpolate(1,t)
	place_hand("R",hand,Vector3(.11,-.35,.12).lerp(pole,idle))
	rig["WristR"].global_basis=global_basis*Basis(axis)*rig["SwordGrip"].basis.inverse()
	var other := SWORD_IDLE.position_track_interpolate(2,t)
	var counterbalance := to_local(rig["ShoulderL"].global_position)+Vector3(other.x*.25,other.y*.82,other.z*.32+.10)
	counterbalance+=Vector3(-.04*absf(turn),.08*air,-.09*turn)
	counterbalance=counterbalance.lerp(Vector3(-.23,1.14,-.23),recoil*.8)
	place_hand("L",counterbalance.lerp(Vector3(-.14,1.08,-.35),push),SWORD_IDLE.position_track_interpolate(3,t)*Vector3(.30,1.,1.))
	rig["WristL"].global_basis=global_basis*Basis(Vector3.RIGHT,-.20+.85*push)
	rig["Head"].global_basis=global_basis*Basis(Vector3.UP,-.10+.14*turn)*Basis(Vector3.RIGHT,-.025-.055*air+.095*recoil)

func meet_blade(contact: Vector3,weight: float) -> void:
	var wrist := rig["WristR"]
	var to_bind := contact-wrist.global_position
	var grip := rig["SwordGrip"]
	var axis := -grip.basis.z.normalized()
	var perpendicular := grip.position.slide(axis)
	var along := sqrt(maxf(.0001,to_bind.length_squared()-perpendicular.length_squared()))
	var point := wrist.global_basis*(perpendicular+axis*along)
	var turn := Quaternion(point.normalized(),to_bind.normalized())
	wrist.global_basis=Basis(Quaternion.IDENTITY.slerp(turn,weight))*wrist.global_basis

func lowest_sole(side: String) -> Vector3:
	var shoe := rig["Shoe"+side]
	var lowest := Vector3(0,INF,0)
	for vertex: Vector3 in boots[side]:
		var at := shoe.to_global(vertex)
		if at.y<lowest.y: lowest=at
	return lowest

func settle_on_roof(space: PhysicsDirectSpaceState3D) -> void:
	var correction := 0.
	for side: String in ["L","R"]:
		var sole := lowest_sole(side)
		var support := space.intersect_ray(PhysicsRayQueryParameters3D.create(sole+Vector3.UP*.7,sole-Vector3.UP*.7,CampaignPassage.GROUND))
		if not support.is_empty():
			var plane: Vector3=support["normal"]
			var shoe := rig["Shoe"+side]
			for vertex: Vector3 in boots[side]:
				correction=maxf(correction,plane.dot(support["position"]-shoe.to_global(vertex))/plane.y)
	position.y+=correction

func place_hand(suffix: String,target: Vector3,bend_hint: Vector3=Vector3.ZERO) -> void:
	var upper := rig["Shoulder"+suffix]
	var fore := rig["Elbow"+suffix]
	var wrist := rig["Wrist"+suffix]
	var shoulder := to_local(upper.global_position)
	var delta := target-shoulder
	var length_a := fore.position.length()
	var length_b := wrist.position.length()
	var reach := clampf(delta.length(),absf(length_a-length_b)+.001,length_a+length_b-.001)
	var axis := delta.normalized()
	var bend := Vector3(-1. if suffix=="L" else 1.,-.25,.15)
	if bend_hint!=Vector3.ZERO: bend=bend_hint
	bend=(bend-axis*bend.dot(axis)).normalized()
	var along := (length_a*length_a+reach*reach-length_b*length_b)/(2.*reach)
	var elbow := shoulder+axis*along+bend*sqrt(maxf(0.,length_a*length_a-along*along))
	upper.global_basis=global_basis*Basis(Quaternion(fore.position.normalized(),(elbow-shoulder).normalized()))
	fore.global_basis=global_basis*Basis(Quaternion(wrist.position.normalized(),(shoulder+axis*reach-elbow).normalized()))
	wrist.global_basis=global_basis

func trail(ms: float,active: bool,gold: bool) -> void:
	while not strokes.is_empty() and (ms<float(strokes[0]["ms"]) or ms-float(strokes[0]["ms"])>100.): strokes.pop_front()
	if active:
		var sword := rig["SwordGrip"]
		strokes.append({"ms":ms,"tip":sword.to_global(Vector3(.025,0,-(.64 if form=="knife" else .98))),"base":sword.to_global(Vector3(0,0,-.20))})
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
