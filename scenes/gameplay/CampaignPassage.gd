class_name CampaignPassage
extends Node2D

## A camera orbits solid architecture. Two transparent impressions of the live stage
## carry the same painted ground and moving actors through both ends of the shot.
const ACTORS := 2
const GROUND := 4
const METRE := .01
const OVERSCAN := 1.72
const START := [0.,16100.,47800.,31000.,47900.,111400.]
const END := [0.,23900.,55800.,39000.,55900.,119450.]
var chapter: int
var entrance: float
var exit_ms: float
var amount := 0.
var turning := false
var stage_view: Viewport
var normal_mask: int
var captures: Array[SubViewport] = []
var layers: Array[MeshInstance3D] = []
var world := SubViewport.new()
var lens := Camera3D.new()
var printing := Sprite2D.new()
var set_mesh := MeshInstance3D.new()
var solid := SurfaceTool.new()
var set_ink := ShaderMaterial.new()
var distance_3d := 16.
var backdrop: ShaderMaterial

func configure(stage: GameStage) -> void:
	chapter=GameManager.chapter
	entrance=START[chapter]
	exit_ms=END[chapter]
	stage_view=stage.get_viewport()
	normal_mask=stage_view.canvas_cull_mask
	backdrop=stage._chapter_paper.material
	stage.visibility_layer |= ACTORS|GROUND
	stage.path_2d.visibility_layer=ACTORS
	stage.path_follow.visibility_layer=ACTORS
	stage.player.visibility_layer=ACTORS
	stage.notes_layer.visibility_layer=ACTORS
	stage._bursts.visibility_layer=ACTORS
	stage.terrain.visibility_layer=GROUND
	if stage._rider: stage._rider.visibility_layer=ACTORS
	for mask: int in [GROUND,ACTORS]:
		var capture := SubViewport.new()
		capture.disable_3d=true
		capture.transparent_bg=true
		capture.world_2d=stage_view.world_2d
		capture.canvas_cull_mask=mask
		capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
		add_child(capture)
		captures.append(capture)
	world.own_world_3d=true
	world.transparent_bg=true
	world.msaa_3d=Viewport.MSAA_2X
	world.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(world)
	world.add_child(lens)
	lens.current=true
	for i in captures.size():
		var layer := MeshInstance3D.new()
		layer.mesh=QuadMesh.new()
		var ink := StandardMaterial3D.new()
		ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		ink.cull_mode=BaseMaterial3D.CULL_DISABLED
		ink.albedo_texture=captures[i].get_texture()
		ink.render_priority=i+1
		layer.material_override=ink
		layer.position.z=.015 if i==0 else .035
		world.add_child(layer)
		layers.append(layer)
	set_ink.shader=preload("res://scenes/gameplay/PassageWood.gdshader")
	set_ink.set_shader_parameter("chapter",chapter)
	set_ink.set_shader_parameter("structure_ink",RouteTerrain.STRUCTURES)
	set_mesh.material_override=set_ink
	solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in stage.terrain.spans.size():
		var span:=stage.terrain.spans[i]
		if float(span["b"])<entrance-4500. or float(span["a"])>exit_ms+4500.: continue
		var left := stage.terrain.footprints[i]
		var waterline := float(stage.terrain.bridge_water.get(left.x,left.y+245.))
		_build_span(left,stage.terrain.footprints[i+1],str(span["kind"]),i,waterline)
	if stage.terrain.quay_end.is_finite() and exit_ms>stage.terrain.spans[-1]["a"]:
		var quay := stage.terrain.quay_end
		_build_span(quay,quay+Vector2.RIGHT*RouteTerrain.QUAY_LENGTH,"quay",0,quay.y)
	set_mesh.mesh=solid.commit()
	world.add_child(set_mesh)
	printing.texture=world.get_texture()
	printing.centered=false
	printing.z_index=30
	printing.hide()
	add_child(printing)

func _exit_tree() -> void:
	if turning and is_instance_valid(stage_view): stage_view.canvas_cull_mask=normal_mask

func stop() -> void:
	if turning: stage_view.canvas_cull_mask=normal_mask
	turning=false
	printing.hide()
	world.render_target_update_mode=SubViewport.UPDATE_DISABLED
	for capture in captures: capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
	amount=0.
	backdrop.set_shader_parameter("lens_shift",Vector2.ZERO)
	backdrop.set_shader_parameter("lens_mix",0.)

func set_time(ms: float, rect: Rect2, hero: Vector2) -> void:
	if ms<entrance-260. or ms>exit_ms+260.:
		if world.render_target_update_mode!=SubViewport.UPDATE_DISABLED: stop()
		return
	var on_stage := ms>=entrance and ms<=exit_ms
	turning=on_stage
	stage_view.canvas_cull_mask=(normal_mask & ~(ACTORS|GROUND)) if turning else normal_mask
	printing.visible=turning
	world.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var actual:=Vector2(stage_view.get_texture().get_size())
	var output:=Vector2i((actual*minf(1.,1440./actual.x)).round())
	world.size=output
	var film_size:=rect.size*OVERSCAN
	for i in captures.size():
		var capture:=captures[i]
		capture.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		capture.size=Vector2i((Vector2(output)*OVERSCAN).round())
		var density:=Vector2(capture.size)/film_size
		capture.canvas_transform=Transform2D(0.,density,0.,-(rect.get_center()-film_size*.5)*density)
		(layers[i].mesh as QuadMesh).size=film_size*METRE
	printing.position=rect.position
	printing.scale=rect.size/Vector2(output)
	set_mesh.position=Vector3(-rect.get_center().x,rect.get_center().y,0.)*METRE
	var t:=clampf((ms-entrance)/(exit_ms-entrance),0.,1.)
	amount=CreekCrossing.smootherstep(entrance,entrance+1470.,ms)*(1.-CreekCrossing.smootherstep(exit_ms-1640.,exit_ms,ms))
	var yaw:float=[0.,-.34,.31,-.27,.43,-.37][chapter]
	var pitch:float=[0.,.16,.30,.11,.23,.14][chapter]
	var pull:float=[0.,1.65,1.05,2.48,1.48,2.42][chapter]
	match chapter:
		2: pitch+=.14*sin(PI*t)
		3: yaw+=.21*smoothstep(.30,.82,t)
		4: yaw-=.25*t
		5: pull+=1.14*CreekCrossing.smootherstep(116900.,117495.,ms)*(1.-CreekCrossing.smootherstep(117620.,118330.,ms))
	yaw*=amount
	pitch*=amount
	var pivot:=Vector3(hero.x-rect.get_center().x,rect.get_center().y-hero.y+90.,0.)*METRE
	pivot*=amount*.69
	var base:=Vector3(0.,0.,distance_3d)
	var orbit:=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
	lens.basis=orbit
	lens.position=pivot+orbit*(base-pivot-Vector3.BACK*amount*pull)
	lens.fov=rad_to_deg(2.*atan(rect.size.y*.5*METRE/distance_3d))
	set_ink.set_shader_parameter("wet",smoothstep(.015,.68,amount))
	backdrop.set_shader_parameter("lens_shift",Vector2(yaw*.14,-pitch*.105))
	backdrop.set_shader_parameter("lens_mix",amount)

func project_actor(point: Vector2) -> Vector2:
	var rect := Rect2(printing.position,Vector2(world.size)*printing.scale)
	var offset := point-rect.get_center()
	var location := Vector3(offset.x*METRE,-offset.y*METRE,layers[1].position.z)
	return lens.unproject_position(location)*printing.scale

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color) -> void:
	solid.set_color(color)
	for v: Vector3 in [a,b,c,a,c,d]: solid.add_vertex(v)

func _timber(a: Vector3,b: Vector3,width: float,thickness: float,color: Color) -> void:
	var along:=(b-a).normalized()
	var axis:=Vector3.UP if absf(along.y)<.85 else Vector3.RIGHT
	var x:=along.cross(axis).normalized()*width*.5
	var y:=along.cross(x).normalized()*thickness*.5
	_quad(a-x-y,b-x-y,b+x-y,a+x-y,color)
	_quad(a+x-y,b+x-y,b+x+y,a+x+y,color.darkened(.16))
	_quad(a+x+y,b+x+y,b-x+y,a-x+y,color.lightened(.055))
	_quad(a-x+y,b-x+y,b-x-y,a-x-y,color.darkened(.25))
	_quad(a-x-y,a+x-y,a+x+y,a-x+y,color)
	_quad(b-x-y,b-x+y,b+x+y,b+x-y,color)

func _build_span(left: Vector2,right: Vector2,kind: String,index: int,waterline: float) -> void:
	var a:=Vector3(left.x,-left.y,0.)*METRE
	var b:=Vector3(right.x,-right.y,0.)*METRE
	var wood:=Color("#645346")
	var rim:=Color("#93836b")
	var stone:=Color("#87918a") if chapter==4 else Color("#535e69")
	var roof:=kind=="roof"
	var scaffold:=kind=="scaffold"
	if roof or scaffold:
		b=a+Vector3.RIGHT*(1.71 if scaffold else 1.95)
		a-=Vector3.RIGHT*(1.71 if scaffold else 1.95)
	var deep:=2.55 if chapter>=4 else 1.85
	var back:=Vector3.FORWARD*deep
	var deck:=stone if chapter>=4 else (Color("#535157") if roof else rim)
	_quad(a,b,b+back,a+back,deck)
	var count:=maxi(3,roundi((b.x-a.x)/.57))
	for j in count:
		var near:=a.lerp(b,float(j)/count)
		_timber(near+Vector3.UP*.008,near+back+Vector3.UP*.008,.022,.018,deck.darkened(.22))
	if kind in ["bridge","scaffold","roof","gallery"]:
		for k in [0.,.5,1.]:
			var top:=a.lerp(b,k)+back
			if kind!="bridge" or chapter<4 or k!=.5:
				_timber(top,Vector3(top.x,-waterline*METRE,top.z),.12,.14,wood if chapter<4 else stone.darkened(.25))
			if not roof:
				_timber(top,top+Vector3.UP*.53,.086,.11,wood if chapter<4 else stone)
		_timber(a+back,b+back,.16,.19,wood if chapter<4 else stone)
		if not roof:
			_timber(a+back+Vector3.UP*.43,b+back+Vector3.UP*.43,.078,.088,rim if chapter<4 else stone.lightened(.10))
		if scaffold:
			_timber(a+back+Vector3.DOWN*2.25,b+back,.12,.12,wood)
			_timber(b+back+Vector3.DOWN*2.25,a+back,.12,.12,wood)
		if roof:
			var ridge:=Vector3(0,.12,-deep*.22)
			_quad(a+ridge,b+ridge,b+back+Vector3.DOWN*.61,a+back+Vector3.DOWN*.61,deck.darkened(.15))
		if kind=="bridge" and chapter>=4:
			var half:=(b.x-a.x)*.48
			var center:=(a+b)*.5
			var vault:=(center.y+waterline*METRE)*.72
			center.y=-waterline*METRE
			var last:=center+Vector3(-half,0.,0.)
			for step in range(1,13):
				var angle:=PI*(1.-step/12.)
				var point:=center+Vector3(half*cos(angle),vault*sin(angle),0.)
				_quad(last,point,point+back,last+back,stone.darkened(.17+.05*(step%3)))
				last=point
	elif index%2==0:
		_timber(a+back,b+back,.10,.16,deck.darkened(.18))
