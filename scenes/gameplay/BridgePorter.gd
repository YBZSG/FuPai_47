class_name BridgePorter
extends Node3D

enum Duty { CARRIER, BOATMAN, CHILD }
const PALM := Vector3(0,-.091,-.016)
const SUPPORT := Vector3(0.,-.0061,-.349)
const CHILD_JOG: Animation = preload("res://assets/world/campaign/child_jog.tres")
const CHILD_STRIDE := 1.94
const CHILD_RUNOUT := 1.30
const CHILD_LAST_STEP := 1.23
var rig: Dictionary[String,Node3D] = {}
var duty: Duty
var clothing: FigureSkin
var fabric: CreekCloth
var figure: BridgeFigure
var sun_direction: Vector3
var child_soles: Dictionary[String,PackedVector3Array] = {}

func _init(role := Duty.CARRIER, sunlight := Vector3(.38,.86,.26)) -> void:
	duty=role
	sun_direction=sunlight

func _ready() -> void:
	if duty==Duty.CARRIER:
		var carrier := preload("res://assets/world/bridge_figures/Carrier.glb").instantiate() as Node3D
		add_child(carrier)
		var dye := ShaderMaterial.new()
		dye.shader=preload("res://scenes/gameplay/BridgeFigureInk.gdshader")
		dye.set_shader_parameter("wash",preload("res://assets/art/costume_brush_wash.png"))
		FigureOutline.attach(dye)
		dye.set_shader_parameter("sun_direction",sun_direction)
		figure=BridgeFigure.new(carrier,"carrier",dye)
		rig=figure.joints
		rotation.y=-PI*.5
		return
	var form: PackedScene=preload("res://assets/world/campaign/child.glb") if duty==Duty.CHILD else preload("res://assets/world/campaign/porter.glb")
	var body := form.instantiate()
	add_child(body)
	var ink := ShaderMaterial.new()
	ink.shader=preload("res://scenes/gameplay/CampaignTailoredFigure.gdshader")
	ink.set_shader_parameter("wash",preload("res://assets/art/costume_brush_wash.png"))
	ink.set_shader_parameter("sun_direction",sun_direction)
	ink.set_shader_parameter("cloth_ink_guide",FigureSkin.CLOTH_FOLDS["child" if duty==Duty.CHILD else "porter"])
	for part: Node3D in body.find_children("*","Node3D",true,false):
		rig[str(part.name).get_slice("__",1)]=part
		if part is MeshInstance3D: (part as MeshInstance3D).material_override=ink
	FigureSkin.use_cast_atlas(ink,rig["InkPartTunic"])
	(rig["InkPartTunic"] as MeshInstance3D).set_instance_shader_parameter(&"ink_cloth_piece",true)
	FigureSkin.bind_ink_skin(rig["InkPartTunic"],true)
	ink.set_shader_parameter("face_mask",preload("res://assets/art/story/face_masks/child.png") if duty==Duty.CHILD else preload("res://assets/art/story/face_masks/porter.png"))
	FigureOutline.attach(ink)
	clothing=FigureSkin.new(rig)
	if duty==Duty.CHILD:
		scale=Vector3.ONE*.73
		for side: String in ["L","R"]:
			var shoe := rig["Shoe"+side] as MeshInstance3D
			var vertices: PackedVector3Array=shoe.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var support := PackedVector3Array()
			for pitch: float in [-.60,-.44,-.28,-.14,0.,.14,.28]:
				var up := Basis(Vector3.RIGHT,-pitch).y
				var lowest := vertices[0]
				for point: Vector3 in vertices:
					if point.dot(up)<lowest.dot(up): lowest=point
				support.append(lowest)
			child_soles[side]=support
	rotation.y=-PI*.5
	var pattern: JSON=preload("res://assets/world/campaign/child_cloth.json") if duty==Duty.CHILD else preload("res://assets/world/campaign/porter_cloth.json")
	fabric=CreekCloth.new()
	fabric.configure([rig],[pattern.data],ink)
	if duty==Duty.CHILD:
		# Solver particles are in world space. Scale the child's sewn lengths to match.
		for panel: Dictionary in fabric.patches:
			var links: Array[Vector4] = panel["links"]
			for i in links.size():
				var link := links[i]
				link.z*=scale.x
				links[i]=link

func pose(distance: float,moving: float,offset: float,time: float) -> void:
	var child := duty==Duty.CHILD
	if child: (rig["InkPartTunic"] as MeshInstance3D).set_blend_shape_value(1,moving)
	var stride := 1.36 if child else .88
	var phase := distance/stride+offset
	var wave := sin(phase*TAU)
	var waiting := 1.-moving
	var breath := sin(time*2.1+offset*7.)
	var shift := sin(time*1.13+offset*11.)*waiting
	var glance := (.5+.5*sin(time*1.37+offset*9.))*waiting
	var double_step := cos(phase*TAU*2.)
	var bounce := sin(phase*TAU*2.-.65)
	rig["Pelvis"].position=Vector3(.026*shift-.032*wave*moving,.815+.008*breath*waiting+(.042 if child else .022)*double_step*moving,0.)
	var lean := -.125 if duty==Duty.CARRIER else -.050
	if child:
		lean-=.21*moving
		rig["Pelvis"].quaternion=Quaternion.IDENTITY
	rig["Torso"].rotation=Vector3(lean-.028*glance-.022*bounce*moving,-.09*shift+(.15 if child else .13)*wave*moving,.036*shift+(.034 if duty==Duty.CARRIER else .024)*wave*moving)
	rig["Head"].rotation=Vector3((-.12 if child else .065)+.038*breath*waiting+.018*bounce*moving,-.48*glance+.07*wave*moving,-.028*shift-.018*wave*moving)
	if duty==Duty.CARRIER:
		rig["Yoke"].rotation=Vector3(.048*wave*moving+.030*bounce*moving+.026*shift,.018*wave*moving,-.034*shift-.022*wave*moving)
	for i in 2:
		var suffix := "L" if i==0 else "R"
		var side := -1. if i==0 else 1.
		var p := fposmod(phase+i*.5,1.)
		var stance := .32 if child else .56
		var swing := clampf((p-stance)/(1.-stance),0.,1.)
		var z := (p-stance*.5-smoothstep(0.,1.,swing))*stride/scale.x
		var lift := (.20 if child else .096)*pow(sin(PI*swing),2.)
		var heel_lift := (.54 if child else .36)*smoothstep(stance*.60,stance,p)*(1.-smoothstep(.10,.60,swing))
		var pitch := (-heel_lift+.13*sin(PI*smoothstep(.52,1.,swing)))*moving
		var height := figure.sole_height if figure else .04
		var rocker := Vector3(0.,-height,-.13 if pitch<=0. else .052)
		var ankle := Vector3(side*.10,height+lift*moving,lerpf(side*.105,z,moving))
		ankle+=(rocker-rocker.rotated(Vector3.RIGHT,pitch))*(1.-smoothstep(.02,.34,swing))
		CreekCrossing.place_boot(rig,suffix,ankle,pitch)
		var sweep := wave*moving*side
		var arm_swing := (.64 if child else .39)*sweep
		rig["Shoulder"+suffix].rotation=Vector3(arm_swing+.08*glance,side*.07-.06*sweep,side*(.13+.04*moving))
		if figure and suffix=="R": rig["ShoulderR"].rotation.z+=.13
		rig["Elbow"+suffix].rotation.x=.25+(.76 if child else .20)*moving+maxf(0.,-sweep)*.26-.16*sweep
		rig["Wrist"+suffix].rotation=Vector3(-.09-.08*sweep,side*.06,0)
		if not figure: rig["Coat"+suffix].rotation.x=-.11*moving+.11*wave*side*moving
		if duty==Duty.CARRIER:
			rig["Basket"+suffix].rotation=Vector3(.135*sin(phase*TAU-.72+side*.16)*moving-.036*shift,0.,-.038*shift+.024*breath*waiting+.032*bounce*moving)
	if duty==Duty.CARRIER:
		support_yoke()

func run_to_hand(distance: float,destination: float,speed: float,time: float,track: Callable) -> void:
	var route: Transform3D=track.call(distance,0.)
	position=route.origin
	rotation.y=route.basis.get_euler().y
	var brake := destination-CHILD_RUNOUT
	var travel := minf(distance-brake,CHILD_LAST_STEP)
	var stretch := CHILD_STRIDE-CHILD_LAST_STEP
	# Map distance to a cycle with progressively shorter steps during braking.
	var phase := travel/CHILD_STRIDE
	if travel>0.: phase=2.*travel/(CHILD_STRIDE+sqrt(CHILD_STRIDE*CHILD_STRIDE-4.*stretch*travel))
	var moving := smoothstep(.17,3.45,speed)
	(rig["InkPartTunic"] as MeshInstance3D).set_blend_shape_value(1,moving)
	var clip_phase := fposmod(phase,1.)
	var pelvis := rig["Pelvis"]
	var displacement := CHILD_JOG.position_track_interpolate(0,clip_phase)*Vector3(.85,.36,.60)
	pelvis.position=Vector3(0.,.814+.005*sin(time*2.1)*(1.-moving),0.)+displacement*moving
	pelvis.quaternion=Quaternion.IDENTITY.slerp(CHILD_JOG.rotation_track_interpolate(1,clip_phase),.55*moving)
	var chest := Quaternion.IDENTITY.slerp(CHILD_JOG.rotation_track_interpolate(2,clip_phase),.47)
	chest=Quaternion(Vector3.RIGHT,-.046).slerp(chest,moving)
	rig["Torso"].quaternion=pelvis.quaternion.inverse()*chest
	var head := Quaternion.IDENTITY.slerp(CHILD_JOG.rotation_track_interpolate(3,clip_phase),.55)
	rig["Head"].quaternion=chest.inverse()*Quaternion(Vector3.RIGHT,.034).slerp(head,moving)
	var source_stance := float(CHILD_JOG.get_meta(&"source_stance"))
	var targets := PackedVector3Array()
	var frames: Array[Basis] = []
	for i in 2:
		var side := -1. if i==0 else 1.
		var suffix := "L" if i==0 else "R"
		var clip_track := 4+i*4
		var offset := i*.5
		var touchdown := floorf(phase+offset)-offset
		var p := phase-touchdown
		var stance := .30
		if touchdown==0.: stance=.35
		elif touchdown>=.5: stance=.61
		var swing := clampf((p-stance)/(1.-stance),0.,1.)
		var foot_phase := source_stance*minf(p/stance,1.)+swing*(1.-source_stance)
		var step := CHILD_JOG.position_track_interpolate(clip_track+3,foot_phase)
		var blend := lerpf(smoothstep(0.,1.,swing),step.x,moving)
		# The last two steps are shorter. Each step keeps the same ground mark
		# from touchdown until lift-off, including while the body is slowing.
		var plant := child_step_distance(touchdown,brake,destination,side)
		var next := child_step_distance(touchdown+1.,brake,destination,side)
		var ground: Transform3D=track.call(lerpf(plant,next,blend),side*.078)
		var sole := ground.origin
		sole.y+=lerpf(.028*pow(sin(PI*swing),2.),step.y*.40*scale.x,moving)
		var pitch := step.z*.33*moving
		var rolling := Basis(Vector3.RIGHT,pitch)
		var support := child_soles[suffix][0]
		for sample: Vector3 in child_soles[suffix]:
			if (rolling*sample).y<(rolling*support).y: support=sample
		var pivot := Vector3(support.x,0.,support.z)-rolling*support
		var target := to_local(sole+ground.basis*pivot*scale.x)
		targets.append(target)
		frames.append(ground.basis*rolling)
		var hip_offset := pelvis.basis*rig["Thigh"+suffix].position
		var reach := rig["Shin"+suffix].position.length()+rig["Ankle"+suffix].position.length()-.004
		var offset_xz := Vector2(target.x-pelvis.position.x-hip_offset.x,target.z-pelvis.position.z-hip_offset.z)
		pelvis.position.y=minf(pelvis.position.y,target.y-hip_offset.y+sqrt(reach*reach-offset_xz.length_squared()))
		pose_child_arm(suffix,side,clip_track,clip_phase,moving)
	for i in 2:
		var suffix := "L" if i==0 else "R"
		# The shared leg solver expects an unrotated pelvis. Keep its length and hinge
		# constraints while applying the animated pelvis turn above the planted foot.
		var target := pelvis.position+pelvis.quaternion.inverse()*(targets[i]-pelvis.position)
		CreekCrossing.place_boot(rig,suffix,target,0.)
		var ankle := rig["Ankle"+suffix]
		ankle.basis=ankle.get_parent_node_3d().global_basis.orthonormalized().inverse()*frames[i]

func pose_child_arm(suffix: String,side: float,track: int,phase: float,moving: float) -> void:
	var shoulder := rig["Shoulder"+suffix]
	var elbow := rig["Elbow"+suffix]
	var wrist := rig["Wrist"+suffix]
	# Keep the captured arm/foot timing, with a shorter shoulder swing for this smaller rig.
	var upper := CHILD_JOG.position_track_interpolate(track,phase)
	var swing := clampf((.22-upper.z)/.42,-1.,1.)
	var pitch := .18+.55*swing
	var running := Quaternion.from_euler(Vector3(pitch,-side*.09,side*.093))
	shoulder.quaternion=Quaternion.from_euler(Vector3(0.,side*.035,side*.094)).slerp(running,moving)
	elbow.rotation=Vector3(lerpf(.34,1.47+.11*swing,moving),0.,0.)
	wrist.rotation=Vector3(lerpf(-.069,-.035,moving),side*lerpf(.055,.12,moving),0.)
	rig["Coat"+suffix].rotation.x=(-.055+.11*upper.z)*moving


func child_step_distance(touchdown: float,brake: float,destination: float,side: float) -> float:
	if touchdown>=.5: return destination+(.094 if side<0. else -.124)
	var mark := touchdown+.177
	return brake+mark*CHILD_STRIDE-maxf(mark,0.)*maxf(mark,0.)*(CHILD_STRIDE-CHILD_LAST_STEP)

func support_yoke() -> void:
	var shaft := (global_basis.inverse()*rig["Yoke"].global_basis.z).normalized()
	var grip := to_local(rig["Yoke"].to_global(SUPPORT))
	var shoulder := to_local(rig["ShoulderL"].global_position)
	var up := Vector3.UP.slide(shaft).normalized()
	var palm := Basis(up,shaft,up.cross(shaft))*figure.shaft_frames["L"].inverse()
	# Let the pole cross the four knuckles. The forearm approaches from the
	# little-finger side while the wrist turns slightly towards the thumb.
	var forearm := figure.forearm_axes[0].rotated(figure.palm_frames["L"].z,deg_to_rad(-24.))
	var lever := forearm*rig["WristL"].position.length()+figure.palms["L"]
	var reach := palm*lever
	var span := grip-shoulder-shaft*reach.dot(shaft)
	var radial := span.slide(shaft)
	var radius := reach.slide(shaft).length()
	var arm := rig["ElbowL"].position.length()
	var cosine := clampf((span.length_squared()+radius*radius-arm*arm)/(2.*radial.length()*radius),-1.,1.)
	var direction := radial.normalized()
	# Of the two elbow positions on this circle, the lower one keeps the
	# wrist in line with the forearm and the thumb on the shoulder side.
	var target := direction*cosine+shaft.cross(direction)*sqrt(1.-cosine*cosine)
	palm=Basis(shaft,reach.slide(shaft).signed_angle_to(target,shaft))*palm
	var elbow := grip-palm*lever
	FigureSkin.place_hand(self,rig,"L",grip-palm*figure.palms["L"],elbow-shoulder)
	rig["WristL"].global_basis=global_basis*palm

func brace_for_guest(reach: float, clasp: float) -> void:
	var pelvis := rig["Pelvis"]
	pelvis.position += Vector3(-.022,-.030,-.046)*reach
	var torso := rig["Torso"]
	torso.rotation += Vector3(-.035-.115*reach,-.18*reach,.045*reach)
	rig["Head"].rotation=Vector3(-.035-.055*reach,.14*reach,.025*reach)
	# The near foot takes the traveller's weight. Both soles stay on the deck.
	var left_sole := (rig["ShoeL"] as MeshInstance3D).mesh.get_aabb().position.y
	var right_sole := (rig["ShoeR"] as MeshInstance3D).mesh.get_aabb().position.y
	CreekCrossing.place_boot(rig,"L",Vector3(-.128,-left_sole,-.161),0.)
	CreekCrossing.place_boot(rig,"R",Vector3(.126,-right_sole,.147),0.)
	rig["ShoulderL"].rotation=Vector3(.26+.63*reach,-.16,-.17-.045*reach)
	rig["ElbowL"].rotation=Vector3(.57+.48*reach,0.,0.)
	rig["WristL"].rotation=Vector3(-.19-.10*reach,.12,.05)
	offer_hand("L",reach*(1.-.68*clasp))
	# Leave the other arm beside the vest as the torso turns into the offered hand.
	rig["ShoulderR"].rotation=Vector3(-.07-.12*reach,.02,.14+.10*reach)
	rig["ElbowR"].rotation=Vector3(.30+.16*reach,0.,0.)
	rig["WristR"].rotation=Vector3(-.11,-.10,-.03)


func offer_hand(side: String, weight: float) -> void:
	rig["Wrist"+side].rotate_object_local(Vector3.UP,(-.57 if side=="L" else .57)*weight)
	(rig["InkPartTunic"] as MeshInstance3D).set_blend_shape_value(0,weight)

func offered_palm(side: String) -> Vector3:
	return rig["Wrist"+side].to_global(Vector3(.033 if side=="L" else -.025,-.092,-.004 if side=="L" else -.026))

func follow_pose(ms: float) -> void:
	if figure: figure.follow_pose(ms,1.,0.)
	else:
		clothing.follow_pose()
		fabric.advance(ms)
