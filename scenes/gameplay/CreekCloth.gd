class_name CreekCloth
extends RefCounted

const WIDTH := 8
const ITERATIONS := 5
const AIR_DRAG := 8.
const WIND := Vector3(.08,0.,.32)
const GROUND_LAYER := 1 << 19
var patches: Array[Dictionary] = []
var seams: Array[Dictionary] = []
var atlas: Image
var motion: ImageTexture
var previous_ms := -INF
var ground: PhysicsDirectSpaceState3D
var ground_ray := PhysicsRayQueryParameters3D.new()
var ground_ceiling := -INF
var costume: ShaderMaterial
var handheld := OS.has_feature("mobile")

func set_ground_surfaces(surfaces: Array[MeshInstance3D]) -> void:
	ground = surfaces[0].get_world_3d().direct_space_state
	ground_ray.collision_mask = GROUND_LAYER
	var bounds := surfaces[0].global_transform*surfaces[0].get_aabb()
	for surface in surfaces:
		bounds=bounds.merge(surface.global_transform*surface.get_aabb())
		var body := StaticBody3D.new()
		body.collision_layer = GROUND_LAYER
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		shape.shape = surface.mesh.create_trimesh_shape()
		body.add_child(shape)
		surface.add_child(body)
	ground_ceiling=bounds.end.y+.012
	preload("res://scenes/gameplay/CreekGroundContact.gd").bind(surfaces,bounds,costume)

func configure(rigs: Array, documents: Array, pigment: ShaderMaterial) -> void:
	costume = pigment
	var height := 0
	for document: Dictionary in documents:
		for patch: Dictionary in document["patches"]: height += int(patch["rows"])+1
	atlas = Image.create(WIDTH,height,false,Image.FORMAT_RGBAF)
	atlas.fill(Color(0,0,0,0))
	motion = ImageTexture.create_from_image(atlas)
	FigureOutline.set_parameter(pigment,&"cloth_motion",motion)
	var row_start := 0
	for role in rigs.size():
		var rig: Dictionary = rigs[role]
		var document: Dictionary = documents[role]
		var tailored := rig.has("InkPartTunic")
		if tailored:
			for name: String in rig:
				if name.begins_with("InkPart"):
					(rig[name] as MeshInstance3D).set_instance_shader_parameter("pattern_start",float(row_start))
		var role_patches := {}
		var capsules := {}
		for capsule: Dictionary in document["colliders"]:
			capsules[capsule["name"]] = {
				"a_joint":rig[capsule["a_joint"]],"b_joint":rig[capsule["b_joint"]],
				"a":Vector3(capsule["a"][0],capsule["a"][1],capsule["a"][2]),
				"b":Vector3(capsule["b"][0],capsule["b"][1],capsule["b"][2]),
				"radius":float(capsule["radius"])+.007}
		for source: Dictionary in document["patches"]:
			var rest := PackedVector3Array()
			for p: Array in source["points"]: rest.append(Vector3(p[0],p[1],p[2]))
			var cols := int(source["cols"])
			var rows := int(source["rows"])
			var weights := PackedFloat32Array(source["inv_mass"])
			var free := PackedInt32Array()
			for i in weights.size():
				if weights[i]>0.: free.append(i)
			var links: Array[Vector4] = []
			for row in rows:
				for col in cols:
					var a := row*cols+col
					for offset: Vector2i in [Vector2i(1,0),Vector2i(0,1),Vector2i(1,1),Vector2i(-1,1),Vector2i(2,0),Vector2i(0,2)]:
						var x := col+offset.x
						var y := row+offset.y
						if x<0 or x>=cols or y>=rows: continue
						var b := y*cols+x
						if weights[a]+weights[b]==0.: continue
						var stiffness := .96 if offset.length_squared()==1 else (.68 if offset.length_squared()==2 else .28)
						links.append(Vector4(a,b,rest[a].distance_to(rest[b]),stiffness/(weights[a]+weights[b])))
			var collisions: Array[Dictionary] = []
			for name: String in source["colliders"]:
				var capsule: Dictionary = capsules[name].duplicate()
				capsule["last_a"] = (capsule["a_joint"] as Node3D).to_global(capsule["a"])
				capsule["last_b"] = (capsule["b_joint"] as Node3D).to_global(capsule["b"])
				collisions.append(capsule)
			var anchor: Node3D = rig[source["anchor"]]
			var pins: Array[Dictionary] = []
			for i in weights.size():
				if weights[i]!=0.: continue
				var node := anchor
				var local := rest[i]
				if source["pin_targets"].has(str(i)):
					var target: Dictionary = source["pin_targets"][str(i)]
					node = rig[target["joint"]]
					local = Vector3(target["local"][0],target["local"][1],target["local"][2])
				pins.append({"index":i,"node":node,"local":local,"last":node.to_global(local)})
			var hem: bool = source.get("ground_contact",false)
			var wide_sleeve: bool = source.get("hanging_sleeve",false)
			var fitted := str(source["name"]).begins_with("Sleeve") and not wide_sleeve
			var scarf := str(source["name"]).begins_with("Scarf")
			var hem_joints: Array[Node3D] = []
			var hem_rest := PackedVector3Array()
			var hem_weights := PackedVector4Array()
			var rim_directions := PackedVector3Array()
			var chord_weights := PackedVector2Array()
			for joint_name: String in source.get("hem_joints",[]):
				var joint: Node3D = rig[joint_name]
				hem_joints.append(joint)
				hem_rest.append(anchor.to_local(joint.global_position))
			var supports: Array[Dictionary] = []
			var pin_by_index := {}
			for pin: Dictionary in pins: pin_by_index[pin["index"]] = pin
			for i in free:
				var support := anchor
				var local := rest[i]
				var hanging_offset := Vector3.ZERO
				var depth := float(floori(float(i)/cols))/(rows-1)
				var slack := lerpf(.045,.14,depth)
				if wide_sleeve or hem:
					# The cuff hangs from the arm slit, the skirt from the waist.
					var lip := i-i%cols if wide_sleeve else i%cols
					var pin: Dictionary = pin_by_index[lip]
					support = pin["node"]
					local = pin["local"]
					hanging_offset = rest[i]-rest[lip]
					slack = lerpf(.04,.14,float(i%cols)/(cols-1)) if wide_sleeve else lerpf(.045,.15,depth)
					if not hem_joints.is_empty():
						var knee_y := (hem_rest[0].y+hem_rest[2].y)*.5
						var foot_y := (hem_rest[1].y+hem_rest[3].y)*.5
						var below_waist := 1.-smoothstep(knee_y,rest[lip].y,rest[i].y)
						var below_knee := 1.-smoothstep(foot_y,knee_y,rest[i].y)
						var side := smoothstep(hem_rest[0].x,hem_rest[2].x,rest[i].x)
						var knee := below_waist*(1.-below_knee)
						hem_weights.append(Vector4(knee*(1.-side),below_knee*(1.-side),knee*side,below_knee*side))
					if source.get("stride_envelope",false):
						rim_directions.append(Vector3(rest[i].x,0.,rest[i].z+.008).normalized())
					if source.has("free_edge_chord"):
						var fall := float(i%cols)/(cols-1)
						chord_weights.append(Vector2(depth,smoothstep(.12,.92,fall)*float(source["free_edge_chord"])))
				elif fitted:
					var nearest := INF
					for pin: Dictionary in pins:
						var distance := rest[i].distance_squared_to(rest[pin["index"]])
						if distance<nearest:
							nearest = distance
							support = pin["node"]
					local = support.to_local(anchor.to_global(rest[i]))
					slack = .045
				elif scarf:
					slack = lerpf(.065,.35,depth)
				if source.has("max_slack"): slack=minf(slack,float(source["max_slack"]))
				supports.append({"node":support,"local":local,"drop":hanging_offset,"slack":slack})
			var region := Vector4(.5/WIDTH,(row_start+.5)/height,float(cols-1)/WIDTH,float(rows-1)/height)
			if not tailored:
				for name: String in source["parts"]:
					var part := rig[name] as MeshInstance3D
					part.set_instance_shader_parameter("cloth_region",region)
					if hem: part.set_instance_shader_parameter("hem_contact",true)
					for shape in part.get_blend_shape_count(): part.set_blend_shape_value(shape,0.)
			patches.append({"name":str(role)+"/"+str(source["name"]),"anchor":anchor,
				"rest":rest,"positions":PackedVector3Array(),"previous":PackedVector3Array(),
				"weights":weights,"free":free,"links":links,"colliders":collisions,"pins":pins,"cols":cols,"row_start":row_start,
				"ground_contact":hem,"wide_sleeve":wide_sleeve,"supports":supports,
				"drape_residual":source.get("drape_residual",false),
				"hem_joints":hem_joints,"hem_rest":hem_rest,"hem_weights":hem_weights,
				"rim_directions":rim_directions,"chord_weights":chord_weights,
				"drape_frame":rig["Torso"] if wide_sleeve else anchor,
				"follow":.22 if scarf else (.75 if hem else .62),
				"previous_anchor":anchor.global_position,"dt":1./120.})
			var limits := PackedFloat32Array()
			for support: Dictionary in supports: limits.append(support["slack"])
			patches[-1]["slack"] = limits
			role_patches[source["name"]] = patches[-1]
			row_start += rows+1
		for seam: Dictionary in document.get("seams",[]):
			seams.append({"a":role_patches[seam["a_patch"]],"b":role_patches[seam["b_patch"]],"pairs":seam["pairs"]})

func advance(ms: float, robe_release: float=0., robe_trail: Vector3=Vector3.ZERO) -> void:
	var elapsed := (ms-previous_ms)*.001
	var reset := elapsed<0. or elapsed>.25
	if is_zero_approx(elapsed): return
	previous_ms = ms
	var steps := 1
	if not reset:
		if handheld:
			steps = clampi(ceili(elapsed * 90. - .00001), 1, 3)
		else:
			# Keep two steps when a 60 FPS frame is slightly late, while
			# allowing four at 30 FPS and bounding work after longer stalls.
			steps = clampi(roundi(elapsed * 120.), 1, 4)
	var dt := 1./120. if reset else minf(elapsed / steps, 1./30.)
	var iterations := 1 if handheld else ITERATIONS
	for patch: Dictionary in patches:
		var anchor: Node3D = patch["anchor"]
		var rest: PackedVector3Array = patch["rest"]
		var targets := PackedVector3Array()
		for pin: Dictionary in patch["pins"]: targets.append((pin["node"] as Node3D).to_global(pin["local"]))
		patch["targets"] = targets
		patch["transform"] = anchor.global_transform
		# Moving both Verlet samples carries the cut with its wearer without adding velocity.
		var hem_joints: Array[Node3D] = patch["hem_joints"]
		var follow: float = patch["follow"]
		if not hem_joints.is_empty(): follow-=.23*robe_release
		patch["transport"] = Vector3.ZERO if reset else (anchor.global_position-(patch["previous_anchor"] as Vector3))*(follow/steps)
		patch["previous_anchor"] = anchor.global_position
		var guides := PackedVector3Array()
		var drape := Basis(Vector3.UP,(patch["drape_frame"] as Node3D).global_rotation.y)
		for support: Dictionary in patch["supports"]:
			guides.append((support["node"] as Node3D).to_global(support["local"])+drape*(support["drop"] as Vector3))
		var chord: PackedVector2Array = patch["chord_weights"]
		# In a broad scholar's sleeve the loose edge spans the bent elbow.
		# The armhole and the cuff still turn with their own pins.
		for i in chord.size():
			var control := chord[i]
			var pin_id: int = patch["free"][i]
			var pin_row := floori(float(pin_id)/int(patch["cols"]))
			guides[i]+=(targets[0].lerp(targets[-1],control.x)-targets[pin_row])*control.y
		# A rising knee carries its side of a long robe. The foot clears the
		# rear vent while the opposite side still drags on the stone.
		if not hem_joints.is_empty():
			var shifts := PackedVector3Array()
			for k in hem_joints.size():
				shifts.append(hem_joints[k].global_position-anchor.to_global(patch["hem_rest"][k]))
			var weights: PackedVector4Array = patch["hem_weights"]
			for i in guides.size():
				var w := weights[i]
				var carry := shifts[0]*w.x+shifts[1]*w.y+shifts[2]*w.z+shifts[3]*w.w
				var drop: Vector3 = patch["supports"][i]["drop"]
				# Roll out the length that was lying on the stone. Adjacent panels
				# have the same field at the seam, including the painted facings.
				var back := smoothstep(.14,.75,drop.z)*smoothstep(.26,.96,-drop.y)
				var hanging := drop.rotated(Vector3.RIGHT,.62*back*robe_release)
				guides[i] += drape*(hanging-drop)+robe_trail*smoothstep(.20,1.,-drop.y)
				guides[i] += carry*Vector3(.77,.57,.77)
			var rim: PackedVector3Array = patch["rim_directions"]
			if not rim.is_empty():
				var hem_rest: PackedVector3Array = patch["hem_rest"]
				var hips: Vector3 = anchor.global_position
				var kl := hem_joints[0].global_position
				var al := hem_joints[1].global_position
				var kr := hem_joints[2].global_position
				var ar := hem_joints[3].global_position
				var hl := anchor.to_global(Vector3(hem_rest[0].x,0,0))
				var hr := anchor.to_global(Vector3(hem_rest[2].x,0,0))
				var fl := hem_joints[1].to_global(Vector3(0,-.02,-.12))
				var fr := hem_joints[3].to_global(Vector3(0,-.02,-.12))
				var planes := PackedFloat32Array()
				var directions := PackedVector3Array()
				var lift_floors := PackedFloat32Array()
				for i in guides.size():
					var n := drape*rim[i]
					var drop: Vector3 = patch["supports"][i]["drop"]
					var train := smoothstep(.20,.94,-drop.y)
					guides[i].y+=robe_release*train*lerpf(.13,.22,.5+.5*rim[i].z)
					var y := guides[i].y
					var support_height := maxf(_leg_extent(hl,kl,al,fl,n,y),_leg_extent(hr,kr,ar,fr,n,y))
					var amount := smoothstep(.04,.24,hips.y-y)
					var outside := maxf(0.,support_height-n.dot(guides[i]))*amount
					guides[i]+=n*outside
					planes.append(n.dot(guides[i])-lerpf(.085,.018,amount))
					directions.append(n)
					lift_floors.append(guides[i].y-lerpf(.40,.032,train*robe_release))
				patch["motion_planes"]=planes
				patch["motion_normals"]=directions
				patch["lift_floors"]=lift_floors
		patch["guides"] = guides
		if reset: patch["last_guides"] = guides
		var collisions: Array = []
		for capsule: Dictionary in patch["colliders"]:
			var a: Node3D = capsule["a_joint"]
			var b: Node3D = capsule["b_joint"]
			collisions.append([capsule["last_a"],capsule["last_b"],a.to_global(capsule["a"]),b.to_global(capsule["b"]),capsule["radius"]])
		patch["capsule_frames"] = collisions
		if reset:
			var positions := PackedVector3Array()
			positions.resize(rest.size())
			var free: PackedInt32Array = patch["free"]
			for slot in free.size(): positions[free[slot]] = guides[slot]
			for p in targets.size(): positions[patch["pins"][p]["index"]] = targets[p]
			patch["positions"] = positions
			patch["previous"] = positions.duplicate()
	for step in steps:
		var blend := float(step+1)/steps
		for patch: Dictionary in patches:
			var positions: PackedVector3Array = patch["positions"]
			var previous: PackedVector3Array = patch["previous"]
			var free: PackedInt32Array = patch["free"]
			var targets: PackedVector3Array = patch["targets"]
			for p in targets.size():
				var pin: Dictionary = patch["pins"][p]
				var i: int = pin["index"]
				positions[i] = (pin["last"] as Vector3).lerp(targets[p],blend)
				previous[i] = positions[i]
			var step_capsules: Array = []
			for capsule: Array in patch["capsule_frames"]:
				var a := (capsule[0] as Vector3).lerp(capsule[2],blend)
				var b := (capsule[1] as Vector3).lerp(capsule[3],blend)
				var radius: float = capsule[4]
				var axis := b-a
				step_capsules.append([a,axis,1./maxf(.0000001,axis.length_squared()),radius,
					AABB(a,Vector3.ZERO).expand(b).grow(radius)])
			patch["step_capsules"] = step_capsules
			var previous_dt: float = patch["dt"]
			var drag := (dt/previous_dt)*exp(-AIR_DRAG*dt)
			var transport: Vector3 = patch["transport"]
			var acceleration := (Vector3.DOWN*9.81+WIND*AIR_DRAG)*dt*dt
			var guides: PackedVector3Array = patch["guides"]
			var old_guides: PackedVector3Array = patch["last_guides"]
			var limits: PackedFloat32Array = patch["slack"]
			for slot in free.size():
				var i := free[slot]
				var point := positions[i]
				var guide := old_guides[slot].lerp(guides[slot],blend)
				var predicted := point+(point-previous[i])*drag+acceleration+transport+(guide-point)*(48.*dt*dt)
				var excursion := predicted-guide
				var correction := (excursion.limit_length(limits[slot])-excursion)*.55
				positions[i] = predicted+correction
				previous[i] = point+transport+correction
			patch["positions"] = positions
			patch["previous"] = previous
			patch["dt"] = dt
		for iteration in iterations:
			for patch: Dictionary in patches:
				var positions: PackedVector3Array = patch["positions"]
				var weights: PackedFloat32Array = patch["weights"]
				for link: Vector4 in patch["links"]:
					var a := int(link.x)
					var b := int(link.y)
					var separation := positions[b]-positions[a]
					var length := separation.length()
					if length<.000001: continue
					var correction := separation*((length-link.z)/length*link.w)
					positions[a] += correction*weights[a]
					positions[b] -= correction*weights[b]
				if patch["wide_sleeve"]:
					var rest: PackedVector3Array = patch["rest"]
					var cols: int = patch["cols"]
					for i: int in patch["free"]:
						var lip := i-i%cols
						var ceiling := positions[lip].y+.025+.40*minf(0.,rest[i].y-rest[lip].y)
						positions[i].y=minf(positions[i].y,ceiling)
				patch["positions"] = positions
				if iteration==2 or iteration==iterations-1: _collide(patch,false)
			for seam: Dictionary in seams:
				var a: Dictionary = seam["a"]
				var b: Dictionary = seam["b"]
				var a_points: PackedVector3Array = a["positions"]
				var b_points: PackedVector3Array = b["positions"]
				var a_weights: PackedFloat32Array = a["weights"]
				var b_weights: PackedFloat32Array = b["weights"]
				for pair: Array in seam["pairs"]:
					var i := int(pair[0])
					var j := int(pair[1])
					var mass := a_weights[i]+b_weights[j]
					if mass==0.: continue
					var correction := (b_points[j]-a_points[i])/mass
					a_points[i] += correction*a_weights[i]
					b_points[j] -= correction*b_weights[j]
				a["positions"] = a_points
				b["positions"] = b_points
		for patch: Dictionary in patches:
			if not patch["ground_contact"]:
				_collide(patch,true)
				continue
			var positions: PackedVector3Array = patch["positions"]
			var previous: PackedVector3Array = patch["previous"]
			var free: PackedInt32Array = patch["free"]
			var current: Transform3D = patch["transform"]
			if not (patch["rim_directions"] as PackedVector3Array).is_empty():
				var planes: PackedFloat32Array = patch["motion_planes"]
				var normals: PackedVector3Array = patch["motion_normals"]
				var lift_floors: PackedFloat32Array = patch["lift_floors"]
				# A quick step can carry a calf clear through a coarse sheet
				# between simulation samples. Keep its outer fabric outside both legs.
				for slot in free.size():
					var point_id := free[slot]
					var n := normals[slot]
					var correction := n*maxf(0.,planes[slot]-n.dot(positions[point_id]))
					correction.y=maxf(0.,lift_floors[slot]-positions[point_id].y)
					positions[point_id]+=correction
					previous[point_id]+=correction
			for i in free:
				var point := positions[i]
				if point.y>ground_ceiling: continue
				ground_ray.from = Vector3(point.x,maxf(maxf(point.y,previous[i].y),current.origin.y)+.1,point.z)
				ground_ray.to = point-Vector3.UP*.35
				var hit := ground.intersect_ray(ground_ray)
				if not hit.is_empty() and (hit["normal"] as Vector3).y>.35:
					var height := (hit["position"] as Vector3).y+.012
					if point.y<height:
						positions[i].y = height
						previous[i].y = height
						previous[i].x = lerpf(previous[i].x,point.x,.18)
						previous[i].z = lerpf(previous[i].z,point.z,.18)
			patch["positions"] = positions
			patch["previous"] = previous
			# Sewing and ground can bring cloth back inside two touching legs.
			# Move outward horizontally to preserve floor height and the shared seam.
			_collide(patch,true)
	for patch: Dictionary in patches:
		patch["last_guides"] = patch["guides"]
		var targets: PackedVector3Array = patch["targets"]
		for p in targets.size(): patch["pins"][p]["last"] = targets[p]
		for capsule: Dictionary in patch["colliders"]:
			capsule["last_a"] = (capsule["a_joint"] as Node3D).to_global(capsule["a"])
			capsule["last_b"] = (capsule["b_joint"] as Node3D).to_global(capsule["b"])
		var positions: PackedVector3Array = patch["positions"]
		# Emit a collision-resolved first frame with no velocity from the old pose.
		if reset: patch["previous"] = positions.duplicate()
		var rest: PackedVector3Array = patch["rest"]
		var current: Transform3D = patch["transform"]
		var cols: int = patch["cols"]
		var row_start: int = patch["row_start"]
		if not (patch["rim_directions"] as PackedVector3Array).is_empty():
			# The guided train clears the raised leg. Retain the simulated sway
			# without drawing a single contact particle stretched across the boot.
			var free: PackedInt32Array = patch["free"]
			var guides: PackedVector3Array = patch["guides"]
			var normals: PackedVector3Array = patch["motion_normals"]
			var slack: PackedFloat32Array = patch["slack"]
			for slot in free.size():
				var point := free[slot]
				var sway := positions[point]-guides[slot]
				var ease := .62*slack[slot]
				sway *= ease/sqrt(ease*ease+sway.length_squared())
				sway += normals[slot]*maxf(0.,-.012-sway.dot(normals[slot]))
				var delta := guides[slot]+sway-current*rest[point]
				atlas.set_pixel(point%cols,row_start+floori(float(point)/cols),Color(delta.x,delta.y,delta.z,1.))
			continue
		if patch["drape_residual"]:
			# These sleeves already carry the hanging silhouette on the rig.
			# Store only the motion of the loose fabric around each moving support.
			var free: PackedInt32Array = patch["free"]
			var guides: PackedVector3Array = patch["guides"]
			var slack: PackedFloat32Array = patch["slack"]
			for slot in free.size():
				var point := free[slot]
				var delta := positions[point]-guides[slot]
				# The arm and hanging edge already carry the swing. A collision
				# correction on the coarse grid must not fold the visual sleeve through itself.
				delta *= slack[slot]/sqrt(slack[slot]*slack[slot]+delta.length_squared())
				atlas.set_pixel(point%cols,row_start+floori(float(point)/cols),Color(delta.x,delta.y,delta.z,1.))
			continue
		for i in positions.size():
			var offset := positions[i]-current*rest[i]
			atlas.set_pixel(i%cols,row_start+floori(float(i)/cols),Color(offset.x,offset.y,offset.z,1.))
	motion.update(atlas)

func _leg_extent(hip: Vector3, knee: Vector3, ankle: Vector3, toe: Vector3, normal: Vector3, y: float) -> float:
	var thigh := clampf((hip.y-y)/maxf(.05,hip.y-knee.y),0.,1.)
	var calf := clampf((knee.y-y)/maxf(.05,knee.y-ankle.y),0.,1.)
	var center := hip.lerp(knee,thigh).lerp(ankle,calf)
	var radius := lerpf(.117,.079,calf)
	var sole := (1.-smoothstep(ankle.y+.045,ankle.y+.22,y))*maxf(0.,normal.dot(toe-ankle))
	return normal.dot(center)+radius+sole

func _collide(patch: Dictionary, after_sewing: bool) -> void:
	var positions: PackedVector3Array = patch["positions"]
	var previous: PackedVector3Array = patch["previous"]
	var free: PackedInt32Array = patch["free"]
	var radial: PackedVector3Array = patch["motion_normals"] if not (patch["rim_directions"] as PackedVector3Array).is_empty() else PackedVector3Array()
	var center: Vector3 = (patch["transform"] as Transform3D).origin
	for capsule: Array in patch["step_capsules"]:
		var start: Vector3 = capsule[0]
		var axis: Vector3 = capsule[1]
		var inv_length: float = capsule[2]
		var radius: float = capsule[3]
		var box: AABB = capsule[4]
		var radius2 := radius*radius
		for slot in free.size():
			var i := free[slot]
			var point := positions[i]
			if not box.has_point(point): continue
			var nearest := start+axis*clampf((point-start).dot(axis)*inv_length,0.,1.)
			var separation := point-nearest
			var squared := separation.length_squared()
			if squared>=radius2-.0000001: continue
			var normal := separation.normalized() if squared>.000000000001 else Vector3.RIGHT
			if after_sewing:
				var horizontal := radial[slot] if not radial.is_empty() else Vector3(point.x-center.x,0.,point.z-center.z).normalized()
				if horizontal.is_zero_approx(): horizontal=Vector3.RIGHT
				positions[i] = _exit_overlapping_capsules(point,horizontal,patch["step_capsules"])
			else:
				positions[i] = nearest+normal*radius
			var velocity := point-previous[i]
			previous[i] = positions[i]-(velocity-normal*minf(0.,velocity.dot(normal)))
	patch["positions"] = positions
	patch["previous"] = previous

func _exit_overlapping_capsules(point: Vector3, direction: Vector3, capsules: Array) -> Vector3:
	# Along one ray, a convex capsule can only be exited once. A neighbouring
	# capsule can be entered while leaving it, including one earlier in the list.
	for pass_index in capsules.size():
		var clear := true
		for capsule: Array in capsules:
			var box: AABB = capsule[4]
			if not box.has_point(point): continue
			var start: Vector3 = capsule[0]
			var axis: Vector3 = capsule[1]
			var inv_length: float = capsule[2]
			var radius: float = capsule[3]
			var offset := point-start
			var nearest := axis*clampf(offset.dot(axis)*inv_length,0.,1.)
			if offset.distance_squared_to(nearest)>=radius*radius-.0000001: continue
			clear = false
			var lo := 0.
			var hi := radius*2.+axis.length()
			for n in 10:
				var mid := (lo+hi)*.5
				var test := offset+direction*mid
				nearest=axis*clampf(test.dot(axis)*inv_length,0.,1.)
				if test.distance_squared_to(nearest)<radius*radius: lo=mid
				else: hi=mid
			point+=direction*hi
		if clear: break
	return point
