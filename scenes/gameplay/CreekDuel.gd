class_name CreekDuel
extends Node3D

## One fan master crosses the river ahead of the player. His three exchanges
## come from the chart, with a landing and a return to guard between them.
var joints: Dictionary[String,Node3D] = {}
var contacts := PackedFloat64Array()
var perches := PackedVector3Array()
var slots := PackedInt32Array()
var hit_ms := -10000.
var hit_beat := -10000.
var flash_mesh := ImmediateMesh.new()
var fan: MeshInstance3D
var body: Node3D
var impact := Vector3.ZERO
var struck_at := Vector3.ZERO
const GUARD_HEIGHT := [0.,-.26,.20]

func configure(world: Node3D, stones: PackedVector3Array, first: float, last: float, notes: Array, pigment: ShaderMaterial) -> void:
	body = $Master
	for node in body.find_children("*","Node3D",true,false):
		joints[str(node.name)] = node
		if node is MeshInstance3D: (node as MeshInstance3D).material_override = pigment
	fan = joints["PaperFan"]
	perches = stones.duplicate()
	for note: Dictionary in notes:
		if note.get("opponent","") != "fan_master": continue
		var beat := float(note["time_ms"])
		var i := roundi((beat-first)*(stones.size()-1)/(last-first))
		contacts.append(beat)
		slots.append(i)
	if slots.is_empty():
		hide()
		return
	for i in range(slots[0],perches.size()-1,2):
		var rock := world.find_child("Stone%02d"%i,true,false) as MeshInstance3D
		var rest := MeshInstance3D.new()
		rest.mesh = rock.mesh
		rest.material_override = rock.material_override
		world.add_child(rest)
		rest.global_transform = rock.global_transform.scaled_local(Vector3(.59,.93,.79))
		perches[i] += Vector3(1.49,.05,-.67) if slots.has(i) else Vector3(2.52,.16,-1.0)
		rest.global_position = perches[i]
	var flash := MeshInstance3D.new()
	flash.mesh = flash_mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	flash.material_override = material
	add_child(flash)
	visible = not contacts.is_empty()

func register_hit(beat: float, ms: float) -> void:
	if contacts.has(beat):
		hit_beat = beat
		hit_ms = ms
		struck_at = impact

func pose(ms: float, hero: Vector3, bank_target: Vector3, bank_blend: float, camera: Camera3D) -> void:
	if contacts.is_empty(): return
	var idx := clampi(contacts.bsearch(ms-250.),0,contacts.size()-1)
	var beat := contacts[idx]
	var guard_height: float = GUARD_HEIGHT[idx % GUARD_HEIGHT.size()]
	var age := ms-beat
	var stone := slots[idx]
	var here := perches[stone]
	var travel := 0.
	var yaw_to := hero
	var launch := 0.
	var moving_from := idx-1
	if ms > contacts[-1]+250.: moving_from = contacts.size()-1
	if moving_from >= 0:
		var a := slots[moving_from]
		var b := slots[moving_from+1] if moving_from+1<slots.size() else perches.size()-1
		var count := ceili((b-a)*.5)
		var hops := clampf((ms-contacts[moving_from]-250.)/870.,0.,count)
		var k := mini(floori(hops),count-1)
		var s := a+2*k
		var next := mini(s+2,b)
		var t := hops-k
		travel = sin(PI*t)
		launch = sin(TAU*t)
		here = perches[s].lerp(perches[next],smoothstep(0.,1.,t)) + Vector3(.82,1.43,0.)*travel
		yaw_to = hero.lerp(here+perches[next]-perches[s],smoothstep(0.,.46,travel))
	body.position = here.lerp(bank_target,bank_blend)
	var delta := yaw_to-body.position
	if delta.length_squared()>.001:
		body.rotation.y = atan2(-delta.x,-delta.z)
	var windup := smoothstep(-640.,-180.,age)*(1.-smoothstep(-130.,0.,age))
	var cast := smoothstep(-145.,-8.,age)*(1.-smoothstep(55.,235.,age))
	var hurt_age := ms-hit_ms
	var recoil := 0.
	if hurt_age>=0. and hurt_age<280. and hit_beat==beat:
		recoil = smoothstep(0.,74.,hurt_age)*(1.-smoothstep(80.,280.,hurt_age))
	var knee := .40+.30*windup+.76*travel+.26*recoil
	var pelvis_y := .055+.83*cos(knee)*cos(.18)
	joints["Pelvis"].position.y = pelvis_y
	joints["Torso"].rotation = Vector3(-.13-.18*windup-.31*cast+.44*recoil-.25*travel,.33*windup-.63*cast+.35*recoil,.08*launch)
	joints["Head"].rotation = Vector3(.10+.16*travel,-.20*windup+.37*cast,0)
	for side: float in [-1.,1.]:
		var tail := "L" if side<0. else "R"
		var thigh := knee+side*(.18+.46*travel)
		var shin := -2.*knee+side*.23*travel
		joints["Thigh"+tail].rotation.x = thigh
		joints["Shin"+tail].rotation.x = shin
		joints["Ankle"+tail].rotation.x = -thigh-shin
		joints["Shoulder"+tail].rotation = Vector3(.28+.73*travel*side,-.05,side*(.43+.42*travel))
		joints["Elbow"+tail].rotation = Vector3(.84-.36*travel,.06*side,0)
		joints["Coat"+tail].rotation = Vector3(-.18-.61*travel,0.,side*(.16+.14*travel))
		joints["Ribbon"+tail].rotation = Vector3(.19+.10*sin(ms*.012+side),side*.18,.13*launch)
		joints["RibbonEnd"+tail].rotation.x = .27*sin(ms*.012+side-.73)
	joints["ShoulderL"].rotation = Vector3(.70+.83*windup+1.16*cast+.29*recoil+guard_height*(windup+cast),-.42+.67*cast,-.76-.36*windup)
	joints["ElbowL"].rotation = Vector3(.67+.67*windup-.54*cast,0.,.22)
	var fan_target := hero+Vector3.UP*(.85+guard_height)
	var forward := (fan_target-fan.global_position).normalized()
	forward = forward.rotated(Vector3.UP,-.68*windup+.30*(1.-cast)+.42*recoil)
	forward.y += .05+(.51+guard_height*1.8)*windup-.08*cast
	var z := -forward.normalized()
	var normal := (camera.global_position-fan.global_position).slide(z).normalized()
	fan.global_basis = Basis(normal,z.cross(normal),z).rotated(-z,guard_height*1.8).scaled_local(Vector3.ONE*1.03)
	fan.set_blend_shape_value(0,clampf(.40+.52*travel-.36*windup-.40*cast,.02,.98))
	impact = fan.to_global(Vector3(0,0,-.49))
	_flash(hurt_age,camera)

func _flash(age: float, camera: Camera3D) -> void:
	flash_mesh.clear_surfaces()
	if age<0. or age>=133.: return
	var t := age/133.
	var x := camera.global_basis.x
	var y := camera.global_basis.y
	flash_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for a: float in [-2.87,-2.37,-.70,.30,.89,2.02]:
		var along := x*cos(a)+y*sin(a)
		var normal := y*cos(a)-x*sin(a)
		var start := struck_at+along*(.04+.19*t)
		var width := (.038+.012*cos(a*5))*(1.-t)
		flash_mesh.surface_set_color(Color(.99,.84,.56,1.-t))
		flash_mesh.surface_add_vertex(start-normal*width)
		flash_mesh.surface_add_vertex(start+normal*width)
		flash_mesh.surface_add_vertex(struck_at+along*(.18+(.42+.21*sin(a*4))*sin(PI*t*.65)))
	flash_mesh.surface_end()
