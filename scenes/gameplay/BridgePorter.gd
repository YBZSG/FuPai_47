class_name BridgePorter
extends Node3D

var rig: Dictionary[String,Node3D] = {}

func _ready() -> void:
	var body := (preload("res://assets/world/campaign/porter.glb") as PackedScene).instantiate()
	add_child(body)
	var ink := ShaderMaterial.new()
	ink.shader=preload("res://scenes/gameplay/CampaignWorldInk.gdshader")
	ink.set_shader_parameter("wash",preload("res://assets/art/campaign/ink_strata.png"))
	ink.set_shader_parameter("warm_wash",true)
	for part: Node3D in body.find_children("*","Node3D",true,false):
		rig[str(part.name).get_slice("__",1)]=part
		if part is MeshInstance3D: (part as MeshInstance3D).material_override=ink
	rotation.y=-PI*.5

func pose(distance: float,moving: float,offset: float) -> void:
	var phase := distance/.88+offset
	var wave := sin(phase*TAU)
	rig["Pelvis"].position.y=.81+.012*cos(phase*TAU*2.)*moving
	rig["Torso"].rotation=Vector3(-.12,0.,.018*wave*moving)
	rig["Head"].rotation.x=.10
	for i in 2:
		var suffix := "L" if i==0 else "R"
		var side := -1. if i==0 else 1.
		var p := fposmod(phase+i*.5,1.)
		var z := lerpf(-.22,.22,p/.62) if p<.62 else lerpf(.22,-.22,smoothstep(.62,1.,p))
		var lift := 0. if p<.62 else .065*sin(PI*(p-.62)/.38)
		CreekCrossing.place_boot(rig,suffix,Vector3(side*.10,.04+lift*moving,z*moving),0.)
		rig["Shoulder"+suffix].rotation=Vector3(-.62 if i==0 else .22*wave*moving,0.,side*.08)
		rig["Elbow"+suffix].rotation.x=-1.12 if i==0 else -.16
		rig["Coat"+suffix].rotation.x=.09*wave*side*moving
		rig["Basket"+suffix].rotation.x=-.045*wave*moving
	rig["Yoke"].rotation.x=.025*wave*moving
