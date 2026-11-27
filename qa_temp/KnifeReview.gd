extends Node3D

var actor := CampaignActor.new()
var note := NoteObject.new()
var camera := Camera3D.new()
var frame := 0
var caption := Label.new()

func _ready() -> void:
	add_child(actor)
	actor.build("knife")
	var environment := WorldEnvironment.new()
	var paper := Environment.new()
	paper.background_mode=Environment.BG_COLOR
	paper.background_color=Color("e6dfcc")
	environment.environment=paper
	add_child(environment)
	add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.45
	camera.current=true
	var stage := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(20,20)
	stage.mesh=plane
	var ink := StandardMaterial3D.new()
	ink.albedo_color=Color("e6dfcc")
	ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	stage.material_override=ink
	add_child(stage)
	for i in range(-2,15):
		var marker := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size=Vector3(3.,.002,.025)
		marker.mesh=box
		marker.position=Vector3(0,.001,i)
		var material := StandardMaterial3D.new()
		material.albedo_color=Color("b4b1a3")
		material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		marker.material_override=material
		add_child(marker)
	var light := DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-55,-35,0)
	light.shadow_enabled=true
	add_child(light)
	caption.position=Vector2(30,30)
	caption.add_theme_color_override("font_color",Color("343b3a"))
	caption.add_theme_font_size_override("font_size",28)
	add_child(caption)

func _process(_delta: float) -> void:
	var segment := mini(frame/90,7)
	var direction: String=["right","left","up","down"][segment%4]
	var ms := 2000.+(frame%90)*1000./60.
	var air := 1. if segment>=4 else 0.
	actor.retreat_feet.clear()
	actor.retreat_weight=0.
	note.note_data={"id":0,"type":"note","time_ms":2750.,"dir":direction,"state":"pending"}
	note._grade=""
	note.feedback_ms=-INF
	actor.pigment.set_shader_parameter("dissolve",0.)
	caption.text=("AIR  " if air else "GROUND  ")+direction.to_upper()
	if frame>=720:
		ms=2000.+(frame-720)*1000./60.
		note.note_data={"id":0,"type":"slash","time_ms":2500.,"state":"pending","sub_hits":[{"time_ms":2500.,"dir":"up"},{"time_ms":3000.,"dir":"left"},{"time_ms":3500.,"dir":"down"}]}
		air=.5+.5*sin((ms-2000.)*.003)
		caption.text="THREE CUTS / HIT / INK DISSOLVE"
		if ms>=3500.:
			note._grade="perfect"
			note.feedback_ms=3500.
			actor.pigment.set_shader_parameter("dissolve",smoothstep(3920.,4420.,ms))
	actor.position.y=.30*air
	if frame>=870:
		ms=1750.+(frame-870)*1000./60.
		air=0.
		note.note_data={"id":0,"type":"slash","time_ms":2500.,"state":"pending","sub_hits":[{"time_ms":2500.,"dir":"up"},{"time_ms":3000.,"dir":"left"},{"time_ms":3500.,"dir":"right"},{"time_ms":4000.,"dir":"down"}]}
		note._grade=""
		note.feedback_ms=-INF
		actor.pigment.set_shader_parameter("dissolve",0.)
		actor.transform=track(ms)
		actor.retreat_steps(ms,2300.,500.,track)
		caption.text="MOVING COMBINATION / PLANTED SUPPORT / STOP"
	actor.enemy_pose(ms,note,air,0.,0.)
	var angle := .50+.55*sin(float(frame)*.004)
	if frame>=870: angle=1.05+.12*sin(float(frame)*.01)
	camera.position=actor.position+Vector3(sin(angle)*4.5,1.5,-cos(angle)*4.5)
	camera.look_at(actor.position+Vector3(0,.90,0))
	if frame in [45,135,225,315,405,495,585,675,825,861,930,936,942,948,954,960,966,972,1110]:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("KNIFE_CAPTURE")+"/frame_%03d.png"%frame)
	frame+=1
	if frame==1140:
		note.free()
		print("KNIFE_REVIEW 1140 frames")
		get_tree().quit()

func track(ms: float) -> Transform3D:
	var travel := ms
	if ms<2700.:
		var u := clampf((ms-2300.)/400.,0.,1.)
		travel=2500.+400.*(u*u*u-.5*u*u*u*u)
	elif ms>3800.:
		var u := clampf((ms-3800.)/400.,0.,1.)
		travel=3800.+400.*(u-u*u*u+.5*u*u*u*u)
	return Transform3D(Basis.IDENTITY,Vector3(0,0,(travel-2500.)*.004))
