class_name CampaignRider
extends Node3D

const LEGS := ["FrontL","FrontR","BackL","BackR"]
const OFFSETS := [0.,.50,.53,.03]
const STANCE := .45
const ENCOUNTER_MS := 60000.
const LEAD_MS := 445.
const LANE := -.62
# The hip joint sits above the ischial contact with the saddle.
const SEATED_HIP_HEIGHT := .095
var stage: GameStage
var passage: CampaignPassage
var horse := CampaignActor.new()
var rider := CampaignActor.new()
var reins := ImmediateMesh.new()
var paper := Sprite2D.new()
var marks: Array[NoteObject] = []
var starts := PackedFloat64Array()

func reset() -> void:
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
	rider.build("general")
	for side: String in ["L","R"]:
		rider.rig["Stirrup"+side].reparent(horse,false)
	var leather := MeshInstance3D.new()
	leather.mesh=reins
	leather.material_override=horse.pigment
	horse.add_child(leather)
	paper.texture=preload("res://assets/art/campaign/rider_strokes.png")
	paper.region_enabled=true
	paper.centered=false
	paper.offset=Vector2(-128,-210)
	paper.z_index=9
	passage.add_child(paper)
	paper.hide()
	hide()

func track(ms: float) -> Transform3D:
	var at := ms+LEAD_MS
	var foot := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(at))
	var basis_3d := Basis(Vector3.UP,passage.route_angle(foot.x)-PI*.5)
	return Transform3D(basis_3d,passage.point(foot)+basis_3d*Vector3(LANE,0.,0.))

func hoof_mark(ms: float,hip: Vector3) -> Vector3:
	var distance := stage.terrain.sample_distance(ms+LEAD_MS)-hip.z/CampaignPassage.METRE
	var p := stage.terrain.curve.sample_baked(clampf(distance,0.,stage.terrain.curve.get_baked_length()))
	var side := (track(ms).basis.x)*(hip.x+LANE)
	return passage.point(p)+side+Vector3.UP*.070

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
	horse.rig["HorseNeck"].rotation.x=.038*sin(TAU*(cycle*2.-.09))
	horse.rig["HorseHead"].rotation.x=-.024*sin(TAU*(cycle*2.-.18))
	horse.rig["HorseTail"].rotation=Vector3(.08+.036*sin(TAU*(cycle-.18)),.065*sin(TAU*cycle),.035*rock)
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
		thigh.quaternion=Quaternion(Vector3.DOWN,knee.normalized())
		shin.quaternion=thigh.quaternion.inverse()*Quaternion(Vector3.DOWN,(axis*reach-knee).normalized())
		hoof.quaternion=(thigh.quaternion*shin.quaternion).inverse()
	return rock

func pose(ms: float) -> void:
	if marks.is_empty(): return
	var closest := starts.bsearch(ms)
	# Encounter lifetime belongs to the chapter, including rests and practice
	# starting mid-fight. Individual notes only supply gesture and contact times.
	var opacity := smoothstep(ENCOUNTER_MS-1750.,ENCOUNTER_MS-420.,ms)*(1.-smoothstep(118510.,119500.,ms))
	visible=opacity>.002
	paper.visible=visible and passage.cast_mix<1.
	if not visible: return
	var period := Conductor.get_ms_per_beat()
	var rock := trot(ms,period)
	var swing := 0.
	var chamber := 0.
	var finish := 0.
	var direction := 0.
	var recoil := 0.
	var fall := 0.
	var paper_beat := -INF
	var paper_dir := "right"
	for i in range(maxi(0,closest-2),mini(marks.size(),closest+2)):
		var mark := marks[i]
		var d := mark.note_data
		var hits: Array=d["sub_hits"] if d["type"]=="slash" else [d]
		for h: Dictionary in hits:
			var age := ms-float(h["time_ms"])
			if age>=-350. and age<300. and absf(age)<absf(ms-paper_beat):
				paper_beat=float(h["time_ms"])
				paper_dir=h["dir"]
			var ready := smoothstep(-350.,-124.,age)*(1.-smoothstep(-105.,-6.,age))
			var blade := smoothstep(-141.,-4.,age)*(1.-smoothstep(26.,267.,age))
			var follow := smoothstep(0.,76.,age)*(1.-smoothstep(76.,266.,age))
			var vertical := 1. if h["dir"]=="up" else -1. if h["dir"]=="down" else 0.
			chamber+=ready
			swing+=blade
			finish+=follow
			direction+=vertical*blade
		if mark._grade!="miss":
			var age := ms-mark.feedback_ms
			recoil=maxf(recoil,smoothstep(14.,90.,age)*(1.-smoothstep(96.,320.,age)))
			if mark.fighter.finale and d["state"]=="completed":
				fall=smoothstep(36.,790.,age)
	if paper.visible:
		var frame := roundi(fposmod(ms/period,1.)*30.)%30
		if is_finite(paper_beat):
			var strip := (1 if paper_dir=="up" else 2 if paper_dir=="down" else 0)+3*(roundi(paper_beat/period*2.)%2)
			frame=30+40*strip+clampi(roundi((ms-paper_beat+350.)*.06),0,39)
		paper.region_rect=Rect2(Vector2(frame%16,frame/16)*Vector2(256,224),Vector2(256,224))
		var flat := stage.terrain.curve.sample_baked(stage.terrain.sample_distance(ms+LEAD_MS))
		var root := passage.project_point(horse.position)
		paper.position=flat.lerp(root,passage.orbit_mix)
		var pixels := root.distance_to(passage.project_point(horse.position+Vector3.UP))
		paper.scale=Vector2.ONE*lerpf(100.,pixels,passage.orbit_mix)/70.
		paper.modulate.a=opacity*(1.-passage.cast_mix)
	horse.visible=passage.cast_visible
	rider.visible=passage.cast_visible
	horse.set_page_opacity(passage.cast_mix)
	rider.set_page_opacity(passage.cast_mix)
	var rg := rider.rig
	rider.transform=horse.transform
	var saddle := horse.rig["HorseBody"].position+Vector3(0.,.395,.06)
	rider.position+=horse.basis*(saddle+Vector3.UP*(SEATED_HIP_HEIGHT-.72)+Vector3(.70*fall,-.67*fall,.72*fall))
	rider.rotate_object_local(Vector3.BACK,-.91*fall)
	var seat := sin(TAU*(ms/period*2.-.38))
	rg["Pelvis"].position=Vector3(.010*rock,.72+.009*seat,-.008*rock)
	rg["Torso"].rotation=Vector3(-.115+.043*seat-.13*chamber+.19*finish+.11*recoil,
		-.40+.26*chamber-.70*swing-.20*finish,.035+.10*swing+.10*fall)
	var gaze := -.34-.20*chamber-.21*swing
	rg["Head"].rotation=Vector3(.032-.025*rock,gaze-rg["Torso"].rotation.y,-.025)
	for i in 2:
		var side := -1. if i==0 else 1.
		var s := "L" if i==0 else "R"
		# The thigh opens around the saddle. Its knee and the shin clear the
		# barrel on the near side of the horse even in a strict side view.
		var thigh := rg["Thigh"+s]
		var shin := rg["Shin"+s]
		var ankle := rg["Ankle"+s]
		var boot := Vector3(side*.435,.122,-.035+side*.029)
		var delta := boot-rg["Pelvis"].position-thigh.position
		var axis_leg := delta.normalized()
		var upper := shin.position.length()
		var lower := ankle.position.length()
		var along := (upper*upper-lower*lower+delta.length_squared())/(2.*delta.length())
		var knee := axis_leg*along+Vector3(side*.81,0.,-1.18).slide(axis_leg).normalized()*sqrt(maxf(0.,upper*upper-along*along))
		thigh.quaternion=Quaternion(Vector3.DOWN,knee.normalized())
		shin.quaternion=thigh.quaternion.inverse()*Quaternion(Vector3.DOWN,(delta-knee).normalized())
		ankle.quaternion=(thigh.quaternion*shin.quaternion).inverse()*Quaternion(Vector3.RIGHT,-.09)
		var seated := Transform3D(Basis.IDENTITY,saddle+Vector3.UP*(SEATED_HIP_HEIGHT-.72))
		rg["Stirrup"+s].transform=seated*rider.global_transform.affine_inverse()*ankle.global_transform
		rg["Coat"+s].rotation=Vector3(-.25+.055*rock,side*.10,side*.18)
		rg["Ribbon"+s].rotation=Vector3(.07*rock,.12*swing,side*.10)
		rg["RibbonEnd"+s].rotation=Vector3(.07*sin(TAU*(ms/period-.11)),0.,side*.06)
	rg["Cape"].rotation=Vector3(-.14+.07*rock-.16*finish,.14*finish,.06*swing)
	rider.place_hand("L",Vector3(-.15,1.015+.017*seat+.04*recoil,-.305+.036*chamber),Vector3(-.19,-.43,.15))
	rg["WristL"].global_basis=rg["ElbowL"].global_basis*Basis(Vector3.RIGHT,-.16)
	var hand := Vector3(.30,1.10,.08)+Vector3(-.02,.19,-.10)*chamber+Vector3(.02,.015+.14*direction,.27)*swing
	var axis := Vector3(.44,.70,-.12).normalized().slerp(Vector3(.33,.86,-.27).normalized(),chamber)
	var height := direction/swing if swing>.001 else 0.
	axis=axis.slerp(Vector3(.24,-.31+.51*height,.96).normalized(),clampf(swing,0.,1.))
	rider.aim_sword(hand+Vector3(.015,.10,.08)*recoil,Basis.looking_at(axis))
	rider.leg_skin.follow_pose()
	if passage.cast_visible:
		horse.leg_skin.follow_pose()
		draw_tack(fall,rock)
	var dissolve := maxf(1.-opacity,smoothstep(.80,1.,fall))
	rider.pigment.set_shader_parameter("dissolve",dissolve)
	horse.pigment.set_shader_parameter("dissolve",1.-opacity)
	rider.trail(ms,swing>.53,false)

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
