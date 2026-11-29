class_name BridgePorter
extends Node3D

enum Duty { CARRIER, BOATMAN, CHILD }
const PALM := Vector3(0,-.091,-.016)
var rig: Dictionary[String,Node3D] = {}
var duty: Duty
var clothing: FigureSkin

func _init(role := Duty.CARRIER) -> void:
	duty=role

func _ready() -> void:
	var form: PackedScene=preload("res://assets/world/campaign/child.glb") if duty==Duty.CHILD else preload("res://assets/world/campaign/porter.glb")
	var body := form.instantiate()
	add_child(body)
	var ink := ShaderMaterial.new()
	ink.shader=preload("res://scenes/gameplay/CampaignFigure.gdshader")
	ink.set_shader_parameter("wash",preload("res://assets/art/costume_brush_wash.png"))
	for part: Node3D in body.find_children("*","Node3D",true,false):
		rig[str(part.name).get_slice("__",1)]=part
		if part is MeshInstance3D: (part as MeshInstance3D).material_override=ink
	clothing=FigureSkin.new(rig)
	if duty==Duty.CHILD:
		scale=Vector3.ONE*.73
	else:
		rig["Yoke"].visible=duty==Duty.CARRIER
		rig["HandL"].visible=duty==Duty.CARRIER
		rig["OpenHandL"].visible=duty==Duty.BOATMAN
		rig["BoatJacket"].visible=duty==Duty.BOATMAN
	rotation.y=-PI*.5

func pose(distance: float,moving: float,offset: float,time: float) -> void:
	var child := duty==Duty.CHILD
	var stride := 1.36 if child else .88
	var phase := distance/stride+offset
	var wave := sin(phase*TAU)
	var waiting := 1.-moving
	var breath := sin(time*2.1+offset*7.)
	var shift := sin(time*1.13+offset*11.)*waiting
	var glance := (.5+.5*sin(time*1.37+offset*9.))*waiting
	rig["Pelvis"].position=Vector3(.024*shift,.815+.007*breath*waiting+(.038 if child else .017)*cos(phase*TAU*2.)*moving,0.)
	var lean := -.10 if duty==Duty.CARRIER else -.045
	if child: lean-=.19*moving
	rig["Torso"].rotation=Vector3(lean-.026*glance,-.09*shift+.12*wave*moving,.034*shift+.020*wave*moving)
	rig["Head"].rotation=Vector3((-.12 if child else .06)+.035*breath*waiting,-.48*glance+.09*wave*moving,-.025*shift)
	if duty==Duty.CARRIER: rig["Yoke"].rotation=Vector3(.035*wave*moving+.025*shift,0.,-.029*shift)
	for i in 2:
		var suffix := "L" if i==0 else "R"
		var side := -1. if i==0 else 1.
		var p := fposmod(phase+i*.5,1.)
		var stance := .32 if child else .56
		var swing := clampf((p-stance)/(1.-stance),0.,1.)
		var z := (p-stance*.5-smoothstep(0.,1.,swing))*stride/scale.x
		var lift := (.20 if child else .093)*pow(sin(PI*swing),2.)
		CreekCrossing.place_boot(rig,suffix,Vector3(side*.10,.04+lift*moving,lerpf(side*.105,z,moving)),-.18*sin(TAU*swing)*moving)
		var sweep := wave*moving*side
		rig["Shoulder"+suffix].rotation=Vector3((.58 if child else .31)*sweep+.08*glance,side*.06,side*.12)
		rig["Elbow"+suffix].rotation.x=.23+(.72 if child else .12)*moving-.23*sweep
		rig["Wrist"+suffix].rotation=Vector3(-.09,side*.06,0)
		rig["Coat"+suffix].rotation.x=-.10*moving+.09*wave*side*moving
		if child:
			rig["Ribbon"+suffix].rotation=Vector3(-.26*moving+.085*sin(time*6.-side*.35),side*.07,.04*wave*moving)
		elif duty==Duty.CARRIER:
			rig["Basket"+suffix].rotation=Vector3(.105*sin(phase*TAU-.65+side*.14)*moving-.033*shift,0.,-.033*shift+.018*breath*waiting)
	if duty==Duty.CARRIER:
		var grip := rig["Yoke"].global_transform*Transform3D(Basis(Vector3.BACK,2.84),Vector3(0.,-.003,-.20))
		FigureSkin.place_hand(self,rig,"L",to_local(grip*(-PALM)),Vector3(-.22,-.62,.30))
		rig["WristL"].global_basis=grip.basis
