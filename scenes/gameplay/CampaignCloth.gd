class_name CampaignCloth
extends RefCounted

var folder := "res://assets/world/campaign/cloth/"
var data: Dictionary
var pigments: Array[ShaderMaterial] = []
var hems: Array[ShaderMaterial] = []
var attack_ms := -INF
var attack_direction := "right"
var previous_slash := 0.
var previous_ms := -INF

func build(actor: CampaignActor) -> void:
	if actor.form in ["knife","thrower","pole"]: folder="res://assets/world/campaign/cloth_"+actor.form+"/"
	data=(load(folder+"manifest.json") as JSON).data
	for piece: Dictionary in data["pieces"]:
		var name: String=piece["name"]
		var mesh := MeshInstance3D.new()
		mesh.name=name
		mesh.mesh=load(folder+name+".res") as ArrayMesh
		var pigment := actor.pigment.duplicate() as ShaderMaterial
		if actor.pigment.next_pass: FigureOutline.attach(pigment)
		FigureOutline.set_parameter(pigment,&"animated_cloth",true)
		if actor.form in ["thrower","pole"]:
			if name.begins_with("LinenSleeve"): pigment.set_shader_parameter("cloth_trim_start",.894)
			elif name.begins_with("WrapPanel"): pigment.set_shader_parameter("cloth_trim_start",.956)
		if actor.form=="knife": pigment.set_shader_parameter("cloth_dye",Vector3(.43,.41,.40))
		FigureOutline.set_parameter(pigment,&"cloth_cache",load(folder+name+"_motion.res"))
		mesh.material_override=pigment
		actor.rig[piece["parent"]].add_child(mesh)
		pigments.append(pigment)
		if name.begins_with("WrapPanel"): hems.append(pigment)

func _frames(label: String,frame: float,loop: bool) -> Vector3:
	var clip: Dictionary=data["clips"][label]
	var count := int(clip["count"])
	var p := fposmod(frame,float(count)) if loop else clampf(frame,0.,count-1.)
	var first := floori(p)
	var next := (first+1)%count if loop else mini(first+1,count-1)
	return Vector3(int(clip["start"])+first,int(clip["start"])+next,p-first)

func pose(ms: float,actor: Player) -> void:
	if ms<previous_ms or ms-previous_ms>250.:
		attack_ms=-INF
		previous_slash=0.
	if actor._slash_alpha>previous_slash+.1:
		attack_ms=ms-(1.-actor._slash_alpha)/4.5*1000.
		attack_direction=actor._slash_dir
	previous_slash=actor._slash_alpha
	previous_ms=ms
	var phase := fposmod(actor.stride_phase*.25,1.)
	var run := _frames("run",phase*40.,true)
	var other := _frames("walk",phase*40.,true)
	var blend := 1.-smoothstep(.25,.80,actor.run_drive)
	var walk := other
	var walking := blend
	var attack_age := (ms-attack_ms)*.001
	if not actor._ready_dir.is_empty() and actor._ready_ms<200. and actor.state==Player.ActionState.RUN:
		other=_frames(actor._ready_dir,12.-actor._ready_ms*.06,false)
		blend=smoothstep(200.,110.,actor._ready_ms)
	elif attack_age>=0. and attack_age<.82:
		other=_frames(attack_direction,12.+attack_age*60.,false)
		blend=1.-smoothstep(.42,.82,attack_age)
	elif actor.state==Player.ActionState.PARRY:
		other=_frames("guard",phase*40.,true)
		blend=actor._cut_weight
	elif actor.push_weight>.002:
		other=_frames("push",phase*40.,true)
		blend=actor.push_weight
	for pigment: ShaderMaterial in pigments:
		FigureOutline.set_parameter(pigment,&"cloth_frames",Vector4(run.x,run.y,other.x,other.y))
		FigureOutline.set_parameter(pigment,&"cloth_blend",Vector3(run.z,other.z,blend))
	# The split hems follow the same distance-driven advance as the legs.
	# Upper garments retain the cut's shoulder and arm collision poses.
	var advance := _frames("advance",actor.footwork_phase*40.,true)
	for pigment: ShaderMaterial in hems:
		FigureOutline.set_parameter(pigment,&"cloth_frames",Vector4(run.x,run.y,walk.x,walk.y))
		FigureOutline.set_parameter(pigment,&"cloth_blend",Vector3(run.z,walk.z,walking))
		FigureOutline.set_parameter(pigment,&"cloth_secondary_frames",Vector4(advance.x,advance.y,advance.x,advance.y))
		FigureOutline.set_parameter(pigment,&"cloth_secondary_blend",Vector3(advance.z,advance.z,0.))
		FigureOutline.set_parameter(pigment,&"cloth_secondary_weight",actor.footwork_weight)

func enemy_pose(ms: float,age: float,direction: String,hit_age: float,air: float,push: float,previous_age: float,previous_direction: String,actor: CampaignActor) -> void:
	var ground := _frames(direction,24.+age*.03,false)
	var airborne := _frames("air_"+direction,24.+age*.03,false)
	var secondary_ground := ground
	var secondary_air := airborne
	var weight := 1.-smoothstep(120.,280.,previous_age)
	if weight>0.:
		secondary_ground=_frames(previous_direction,24.+previous_age*.03,false)
		secondary_air=_frames("air_"+previous_direction,24.+previous_age*.03,false)
	if age< -800. or age>1200. or push>0.:
		ground=_frames("push" if push>0. else "guard",ms*.03,true)
		airborne=ground
	if hit_age>=0. and hit_age<600.:
		secondary_ground=_frames("recoil",24.+hit_age*.03,false)
		secondary_air=_frames("air_recoil",24.+hit_age*.03,false)
		weight=smoothstep(0.,70.,hit_age)*(1.-smoothstep(360.,600.,hit_age))
	for pigment: ShaderMaterial in pigments:
		FigureOutline.set_parameter(pigment,&"cloth_frames",Vector4(ground.x,ground.y,airborne.x,airborne.y))
		FigureOutline.set_parameter(pigment,&"cloth_blend",Vector3(ground.z,airborne.z,air))
		FigureOutline.set_parameter(pigment,&"cloth_secondary_frames",Vector4(secondary_ground.x,secondary_ground.y,secondary_air.x,secondary_air.y))
		FigureOutline.set_parameter(pigment,&"cloth_secondary_blend",Vector3(secondary_ground.z,secondary_air.z,air))
		FigureOutline.set_parameter(pigment,&"cloth_secondary_weight",weight)
		pigment.set_shader_parameter("hit",actor.pigment.get_shader_parameter("hit"))
		FigureOutline.set_parameter(pigment,&"dissolve",actor.pigment.get_shader_parameter("dissolve"))
	if actor.retreat_weight>0. and not hems.is_empty():
		# Only the two split hems need the moving legs' collision cache.
		# Sleeves and tunic keep the matching attack, guard and impact simulation.
		var steps := _frames("retreat",actor.retreat_phase*15.,true)
		for pigment: ShaderMaterial in hems:
			FigureOutline.set_parameter(pigment,&"cloth_frames",Vector4(ground.x,ground.y,steps.x,steps.y))
			FigureOutline.set_parameter(pigment,&"cloth_blend",Vector3(ground.z,steps.z,actor.retreat_weight*(1.-air)))
			FigureOutline.set_parameter(pigment,&"cloth_secondary_weight",0.)

func bridge_pose(ms: float,age: float,push: float,hit_age: float,previous_age: float,air: float,actor: CampaignActor) -> void:
	var idle := _frames("guard",ms*.03,true)
	var motion := _frames("motion",24.+age*.03,false)
	var blend := smoothstep(-500.,-420.,age)*(1.-smoothstep(380.,550.,age))
	var other := _frames("motion",24.+previous_age*.03,false)
	var overlap := 1.-smoothstep(165.,295.,previous_age)
	if push>0.:
		motion=_frames("push",ms*.03,true)
		blend=1.
		other=motion
		overlap=0.
	if hit_age>=0. and hit_age<600.:
		other=_frames("recoil",24.+hit_age*.03,false)
		overlap=smoothstep(0.,70.,hit_age)*(1.-smoothstep(360.,600.,hit_age))
	for pigment: ShaderMaterial in pigments:
		FigureOutline.set_parameter(pigment,&"cloth_frames",Vector4(idle.x,idle.y,motion.x,motion.y))
		FigureOutline.set_parameter(pigment,&"cloth_blend",Vector3(idle.z,motion.z,blend))
		FigureOutline.set_parameter(pigment,&"cloth_secondary_frames",Vector4(other.x,other.y,other.x,other.y))
		FigureOutline.set_parameter(pigment,&"cloth_secondary_blend",Vector3(other.z,other.z,0.))
		FigureOutline.set_parameter(pigment,&"cloth_secondary_weight",overlap)
		pigment.set_shader_parameter("hit",actor.pigment.get_shader_parameter("hit"))
		FigureOutline.set_parameter(pigment,&"dissolve",actor.pigment.get_shader_parameter("dissolve"))
	if air>0.:
		var flight := _frames("air_guard",ms*.03,true)
		if blend>.0: flight=_frames("air_push",ms*.03,true) if push>0. else _frames("air_motion",24.+age*.03,false)
		if overlap>0.:
			flight=_frames("air_recoil",24.+hit_age*.03,false) if hit_age>=0. and hit_age<600. else _frames("air_motion",24.+previous_age*.03,false)
		for pigment: ShaderMaterial in pigments:
			FigureOutline.set_parameter(pigment,&"cloth_secondary_frames",Vector4(flight.x,flight.y,flight.x,flight.y))
			FigureOutline.set_parameter(pigment,&"cloth_secondary_blend",Vector3(flight.z,flight.z,0.))
			FigureOutline.set_parameter(pigment,&"cloth_secondary_weight",air)
	if actor.retreat_weight>0. and air<.001:
		var steps := _frames("retreat",actor.retreat_phase*15.,true)
		for pigment: ShaderMaterial in hems:
			FigureOutline.set_parameter(pigment,&"cloth_secondary_frames",Vector4(steps.x,steps.y,steps.x,steps.y))
			FigureOutline.set_parameter(pigment,&"cloth_secondary_blend",Vector3(steps.z,steps.z,0.))
			FigureOutline.set_parameter(pigment,&"cloth_secondary_weight",actor.retreat_weight*(1.-air))
