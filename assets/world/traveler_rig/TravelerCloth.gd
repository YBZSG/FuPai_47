extends SkeletonModifier3D

@export var pattern: JSON = preload("cloth.json")
const STEP := 1.0 / 60.0

var skeleton: Skeleton3D
var drivers := PackedInt32Array()
var driver_pose: Array[Transform3D] = []
var driver_inverse: Array[Transform3D] = []
var influence_point := PackedInt32Array()
var influence_driver := PackedInt32Array()
var influence_local := PackedVector3Array()
var influence_weight := PackedFloat32Array()
var mobility := PackedFloat32Array()
var slack := PackedFloat32Array()
var gravity := PackedFloat32Array()
var contacts: Array[PackedInt32Array] = []
var plane_start := PackedInt32Array()
var plane_normal := PackedVector3Array()
var plane_clearance := PackedFloat32Array()
var links: Array[Vector4] = []
var controls := PackedInt32Array()
var control_parent := PackedInt32Array()
var control_points: Array[PackedInt32Array] = []
var control_gain := PackedFloat32Array()
var capsule_driver := PackedInt32Array()
var capsule_local_a := PackedVector3Array()
var capsule_local_b := PackedVector3Array()
var capsule_a := PackedVector3Array()
var capsule_b := PackedVector3Array()
var last_capsule_a := PackedVector3Array()
var last_capsule_b := PackedVector3Array()
var sampled_a := PackedVector3Array()
var sampled_axis := PackedVector3Array()
var inverse_axis_length_sq := PackedFloat32Array()
var radius := PackedFloat32Array()
var goals := PackedVector3Array()
var last_input := PackedVector3Array()
var step_goal := PackedVector3Array()
var particles := PackedVector3Array()
var previous := PackedVector3Array()
var render_offsets := PackedVector3Array()
var last_pose := Transform3D.IDENTITY
var remainder := 0.0
var reset_requested := true
var knees := PackedInt32Array()
var root_bone: int
var ankles := PackedInt32Array()
var flow_bones := PackedInt32Array()
var flow_base := PackedInt32Array()
var flow_parent := PackedInt32Array()
var flow_rest: Array[Basis] = []
var flow_base_inverse: Array[Basis] = []
var flow_parameters := PackedVector3Array()
var lift := PackedFloat32Array()
var scarf_lengths := PackedFloat32Array()
var scarf_colliders := PackedInt32Array()
var scarf_radius := PackedFloat32Array()
var shoulder_contact := PackedByteArray()
var scarf_rest_tip := PackedVector3Array()
var scarf_direction := PackedVector3Array()
var scarf_velocity := PackedVector3Array()
var scarf_knot: Vector3
var previous_knot: Vector3
var apparent_wind := Vector3.ZERO
var pleat_bones := PackedInt32Array()
var pleat_points := PackedInt32Array()
var pleat_motion := PackedVector2Array()
var hip_bone: int
var chest_bone: int
var vent_bones := PackedInt32Array()
var vent_rest := PackedVector3Array()
var vent_travel := PackedVector3Array()
var previous_root := Vector3.ZERO
var previous_stride := Vector2.ZERO
var in_place_speed := 0.0

func _ready() -> void:
	skeleton = get_skeleton()
	root_bone = skeleton.find_bone("Root")
	ankles = PackedInt32Array([skeleton.find_bone("Foot.L"), skeleton.find_bone("Foot.R")])
	hip_bone = skeleton.find_bone("Hips")
	chest_bone = skeleton.find_bone("Chest")
	for row: Array in pattern.data.hem_vents:
		var vent := skeleton.find_bone(row[0])
		var parent := skeleton.get_bone_parent(vent)
		vent_bones.append(vent)
		vent_rest.append(skeleton.get_bone_rest(vent).origin)
		vent_travel.append(skeleton.get_bone_global_rest(parent).basis.inverse() * _vector(row[2]))
	for row: Array in pattern.data.flows:
		var index := skeleton.find_bone(row[0])
		var base := skeleton.find_bone(row[1])
		flow_bones.append(index)
		flow_parent.append(skeleton.get_bone_parent(index))
		flow_base.append(base)
		flow_rest.append(skeleton.get_bone_global_rest(index).basis)
		flow_base_inverse.append(skeleton.get_bone_global_rest(base).basis.inverse())
		flow_parameters.append(Vector3(row[2], row[3], row[4]))
		if base == hip_bone:
			scarf_lengths.append(0.)
		else:
			var child := skeleton.get_bone_children(index)[0]
			scarf_lengths.append(skeleton.get_bone_rest(child).origin.length())
		shoulder_contact.append(int(str(row[0]).ends_with("Flow1") or str(row[0]).ends_with("Flow2")))
		var segment := skeleton.get_bone_global_rest(index)
		scarf_rest_tip.append(skeleton.get_bone_global_rest(base).affine_inverse()*(segment.origin+segment.basis.y*scarf_lengths[-1]))
	lift.resize(flow_bones.size())
	scarf_direction.resize(flow_bones.size())
	scarf_velocity.resize(flow_bones.size())
	if not flow_bones.is_empty():
		var knot := skeleton.get_bone_global_rest(skeleton.find_bone("ScarfUpperFlow1")).origin
		scarf_knot = skeleton.get_bone_global_rest(chest_bone).affine_inverse()*knot
	for row: Array in pattern.data.front_pleats:
		pleat_bones.append(skeleton.find_bone(row[0]))
		pleat_points.append(row[1])
		pleat_motion.append(Vector2(row[2],row[3]))
	var plane_count := 0
	for description: Array in pattern.data.points:
		var idx := mobility.size()
		var position := _vector(description[0])
		var weights: Dictionary = description[1]
		for name_bone: String in weights:
			var driver := _driver(name_bone)
			influence_point.append(idx)
			influence_driver.append(driver)
			influence_weight.append(weights[name_bone])
			influence_local.append(skeleton.get_bone_global_rest(drivers[driver]).affine_inverse() * position)
		mobility.append(1.0 - float(description[2]))
		slack.append(description[3])
		contacts.append(PackedInt32Array(description[4]))
		plane_start.append(plane_count)
		plane_count += contacts[idx].size()
		gravity.append(description[5])
	plane_start.append(plane_count)
	plane_normal.resize(plane_count)
	plane_clearance.resize(plane_count)
	for edge: Array in pattern.data.links:
		var a: int = edge[0]
		var b: int = edge[1]
		var total := mobility[a] + mobility[b]
		if total > 0.0:
			links.append(Vector4(a, b, float(edge[2]) * mobility[a] / total, float(edge[2]) * mobility[b] / total))
	for control: Array in pattern.data.controls:
		var bone := skeleton.find_bone(control[0])
		controls.append(bone)
		control_parent.append(_driver(skeleton.get_bone_name(skeleton.get_bone_parent(bone))))
		control_points.append(PackedInt32Array(control[1]))
		control_gain.append(control[2])
	for cap: Array in pattern.data.capsules:
		var d := _driver(cap[0])
		var inverse := skeleton.get_bone_global_rest(drivers[d]).affine_inverse()
		capsule_driver.append(d)
		capsule_local_a.append(inverse * _vector(cap[1]))
		capsule_local_b.append(inverse * _vector(cap[2]))
		radius.append(cap[3])
		# The scarf touches the outside of the coat, including the wide sleeve above
		# each elbow. The other garments use the smaller body capsules underneath.
		var joint := String(cap[0])
		if joint in ["Chest","Hips"] or joint.begins_with("UpperArm.") or joint.begins_with("Forearm."):
			scarf_colliders.append(radius.size()-1)
			var padding := .023 if joint=="Hips" else .005
			if joint.begins_with("UpperArm."): padding = .050
			if joint.begins_with("Forearm."): padding = .032
			scarf_radius.append(radius[-1]+padding)
	for side in [".L", ".R"]:
		for stem in ["Thigh", "Shin", "KneeVolume"]:
			knees.append(skeleton.find_bone(stem + side))
	driver_pose.resize(drivers.size())
	driver_inverse.resize(drivers.size())
	capsule_a.resize(radius.size())
	capsule_b.resize(radius.size())
	sampled_a.resize(radius.size())
	sampled_axis.resize(radius.size())
	inverse_axis_length_sq.resize(radius.size())
	goals.resize(mobility.size())
	render_offsets.resize(mobility.size())

func _vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])

func _driver(bone_name: String) -> int:
	var bone := skeleton.find_bone(bone_name)
	var index := drivers.find(bone)
	if index < 0:
		index = drivers.size()
		drivers.append(bone)
	return index

## Call after teleporting or seeking directly to a different pose.
func reset_motion() -> void:
	reset_requested = true

# The scarf is modelled hanging. Root travel supplies air speed for moving actors.
# A supporting ankle supplies the same cue when a run cycle plays in place.
func _update_airflow(delta: float, previous_to_current: Transform3D) -> void:
	var center := skeleton.get_bone_global_pose(root_bone).origin
	var travel := center - previous_to_current * previous_root
	var stride := Vector2.ZERO
	var foot_speed := 0.0
	for i in ankles.size():
		var foot := skeleton.get_bone_global_pose(ankles[i]).origin - center
		stride[i] = foot.z
		if delta > 0.0 and foot.y < .106:
			foot_speed = maxf(foot_speed, (previous_stride[i] - foot.z) / delta)
	var resetting := reset_requested or delta > .12 or travel.length() > .18
	var chest := skeleton.get_bone_global_pose(chest_bone)
	var knot := chest*scarf_knot
	if resetting:
		in_place_speed = 0.0
		apparent_wind = Vector3.ZERO
		# Seek into an authored clip at its baked wind pose. A resting pose starts slack.
		for i in flow_bones.size():
			var anchor: Basis = skeleton.get_bone_global_pose(flow_base[i]).basis * flow_base_inverse[i]
			var pose := skeleton.get_bone_global_pose(flow_bones[i]).basis
			var relative: Basis = anchor.inverse() * pose * flow_rest[i].inverse()
			lift[i] = clampf(atan2(relative.y.z, relative.y.y) / flow_parameters[i].x, 0., 1.)
			scarf_direction[i] = pose.y.normalized()
			scarf_velocity[i] = Vector3.ZERO
	elif delta > 0.0:
		var speed := Vector2(travel.x, travel.z).length() / delta
		in_place_speed = maxf(foot_speed, in_place_speed * exp(-delta / .22))
		var air_speed := speed if speed > .18 else maxf(speed, in_place_speed)
		var relative_air := (previous_to_current*previous_knot-knot)/delta
		if speed < .18: relative_air.z -= in_place_speed
		apparent_wind = (previous_to_current.basis*apparent_wind).lerp(relative_air,1.-exp(-delta/.072))
		for i in flow_bones.size():
			if scarf_lengths[i] > 0.: continue
			var target := smoothstep(.12, 1.70, air_speed)
			var tau := flow_parameters[i].y if target > lift[i] else flow_parameters[i].z
			lift[i] = lerpf(lift[i], target, 1.0 - exp(-delta / tau))
	previous_root = center
	previous_stride = stride
	previous_knot = knot
	var down := (skeleton.global_basis.inverse()*Vector3.DOWN).normalized()
	for i in flow_bones.size():
		var anchor: Basis = skeleton.get_bone_global_pose(flow_base[i]).basis * flow_base_inverse[i]
		var world: Basis
		if scarf_lengths[i] > 0.:
			var rest := (anchor*flow_rest[i]).orthonormalized()
			# A seek has no velocity history, but the new pose still has sleeves.
			_swing_scarf(i,rest,anchor,down,Basis.IDENTITY if resetting else previous_to_current.basis,0. if resetting else delta)
			world = Basis(Quaternion(rest.y,scarf_direction[i]))*rest
		else:
			world = anchor * Basis(Vector3.RIGHT, lift[i] * flow_parameters[i].x) * flow_rest[i]
		var local := skeleton.get_bone_global_pose(flow_parent[i]).basis.inverse() * world
		skeleton.set_bone_pose_rotation(flow_bones[i], local.orthonormalized().get_rotation_quaternion())
	# Open the trailing vent on the side that is recovering its foot.
	var hips := skeleton.get_bone_global_pose(hip_bone).origin
	for i in vent_bones.size():
		var heel := skeleton.get_bone_global_pose(ankles[i]).origin - hips
		var raised := smoothstep(-.445, -.29, heel.y) * smoothstep(.055, .15, -heel.z)
		skeleton.set_bone_pose_position(vent_bones[i], vent_rest[i] + vent_travel[i] * raised)

# The knot travels with the collar. Below it each segment keeps its length and
# carries momentum through a turn. Shoulder contact only pushes the silk outward.
func _swing_scarf(i: int, rest: Basis, anchor: Basis, down: Vector3, space: Basis, delta: float) -> void:
	var parameters := flow_parameters[i]
	var behind := (anchor*Vector3.FORWARD).slide(down).normalized()
	var horizontal := apparent_wind.slide(down)
	var speed := horizontal.length()
	var strength := smoothstep(.28,2.25,speed)
	var trail := horizontal.slide(behind) + behind*maxf(horizontal.dot(behind),speed*.32)
	var quiet := rest.y.slerp(down,clampf(parameters.x*.38,0.,.60))
	var angle := strength*parameters.x
	var target := (quiet*cos(angle)+trail.normalized()*sin(angle)
		+down*clampf(apparent_wind.dot(down)*.12,-.52,.48)*strength).normalized()
	var direction := (space*scarf_direction[i]).normalized()
	var velocity := space*scarf_velocity[i]
	var frequency := 1.65/parameters.y
	var steps := maxi(1,ceili(delta/STEP))
	var dt := delta/steps
	for step in steps:
		velocity += ((target-direction)*frequency*frequency-velocity*(1.42*frequency))*dt
		direction = (direction+velocity*dt).normalized()
		velocity = velocity.slide(direction)
	var start := skeleton.get_bone_global_pose(flow_bones[i]).origin
	for j in scarf_colliders.size():
		var c := scarf_colliders[j]
		for reach: float in [.55,1.]:
			var length := scarf_lengths[i]*reach
			var sample := start+direction*length
			var nearest := Geometry3D.get_closest_point_to_segment(sample,capsule_a[c],capsule_b[c])
			var outward := sample-nearest
			var distance := outward.length()
			if distance < scarf_radius[j] and distance > .00001:
				outward /= distance
				var tangent := outward.slide(direction)
				var correction := (scarf_radius[j]-distance)/(length*maxf(.24,tangent.length_squared()))
				direction = (direction+tangent*minf(.8,correction)).normalized()
				if velocity.dot(outward)<0.: velocity = velocity.slide(outward)
	var tip := start+direction*scarf_lengths[i]
	if shoulder_contact[i]:
		# The blade of the shoulder is wider than the chest capsule. The scarf can
		# separate or slide sideways freely, but its inner edge cannot fold through it.
		var back := (anchor*Vector3.FORWARD).normalized()
		var surface := skeleton.get_bone_global_pose(flow_base[i])*scarf_rest_tip[i]
		var limit := clampf((surface-start).dot(back)/scarf_lengths[i]-.06,-1.,.98)
		var along := start.direction_to(tip)
		if along.dot(back)<limit:
			tip=start+scarf_lengths[i]*(along.slide(back).normalized()*sqrt(1.-limit*limit)+back*limit)
			if velocity.dot(back)<0.: velocity=velocity.slide(back)
	scarf_velocity[i] = velocity
	scarf_direction[i] = start.direction_to(tip)
	lift[i] = clampf(quiet.angle_to(scarf_direction[i])/parameters.x,0.,1.)

func _sample_body() -> void:
	for i in drivers.size():
		driver_pose[i] = skeleton.get_bone_global_pose(drivers[i])
		driver_inverse[i] = driver_pose[i].affine_inverse()
	goals.fill(Vector3.ZERO)
	for i in influence_point.size():
		goals[influence_point[i]] += (driver_pose[influence_driver[i]] * influence_local[i]) * influence_weight[i]

func _process_modification_with_delta(delta: float) -> void:
	if goals.is_empty():
		return
	var pose := skeleton.global_transform
	var space := pose.affine_inverse() * last_pose
	for i in radius.size():
		var bone_pose := skeleton.get_bone_global_pose(drivers[capsule_driver[i]])
		capsule_a[i] = bone_pose * capsule_local_a[i]
		capsule_b[i] = bone_pose * capsule_local_b[i]
	if not flow_bones.is_empty() or not vent_bones.is_empty():
		_update_airflow(delta, space)
	_sample_body()
	if reset_requested or delta > .12 or (space * last_input[0]).distance_to(goals[0]) > .18:
		particles = goals.duplicate()
		previous = goals.duplicate()
		step_goal = goals.duplicate()
		last_input = goals.duplicate()
		remainder = 0.0
		reset_requested = false
	else:
		if not space.is_equal_approx(Transform3D.IDENTITY):
			for i in particles.size():
				particles[i] = space * particles[i]
				previous[i] = space * previous[i]
				last_input[i] = space * last_input[i]
				step_goal[i] = space * step_goal[i]
			for i in radius.size():
				last_capsule_a[i] = space * last_capsule_a[i]
				last_capsule_b[i] = space * last_capsule_b[i]
		var next := STEP - remainder
		while delta > 0.0 and next <= delta + .000001:
			var t := clampf(next / delta, 0.0, 1.0)
			for i in step_goal.size():
				step_goal[i] = last_input[i].lerp(goals[i], t)
			_prepare_contacts(step_goal, t)
			_step()
			next += STEP
		remainder = clampf(delta + STEP - next, 0.0, STEP)
	last_pose = pose
	last_input = goals.duplicate()
	last_capsule_a = capsule_a.duplicate()
	last_capsule_b = capsule_b.duplicate()
	var between_steps := remainder > .000001
	if between_steps:
		_prepare_contacts(goals, 1.0)
	for i in particles.size():
		var offset := particles[i] - step_goal[i]
		render_offsets[i] = _clip_offset(i, offset) if between_steps else offset
	for i in controls.size():
		var center := Vector3.ZERO
		for idx in control_points[i]:
			center += goals[idx] + render_offsets[idx] * control_gain[i]
		center /= float(control_points[i].size())
		skeleton.set_bone_pose_position(controls[i], driver_inverse[control_parent[i]] * center)
	# A half-angle joint maintains the volume of the trouser knee on retargeted clips too.
	for start in [0, 3]:
		var upper := knees[start]
		var lower := knees[start+1]
		var helper := knees[start+2]
		var upper_rot := skeleton.get_bone_global_pose(upper).basis * skeleton.get_bone_global_rest(upper).basis.inverse()
		var lower_rot := skeleton.get_bone_global_pose(lower).basis * skeleton.get_bone_global_rest(lower).basis.inverse()
		var result := skeleton.get_bone_global_pose(helper)
		result.basis = upper_rot.orthonormalized().slerp(lower_rot.orthonormalized(), .5) * skeleton.get_bone_global_rest(helper).basis
		skeleton.set_bone_global_pose(helper, result)
	# The front flaps clear the bent knee, with a small amount of free cloth travel.
	for i in pleat_bones.size():
		var bone := pleat_bones[i]
		var parent := skeleton.get_bone_parent(bone)
		var cloth_offset := (render_offsets[pleat_points[i]] * pleat_motion[i].x).limit_length(pleat_motion[i].y)
		var local_offset := skeleton.get_bone_global_pose(parent).basis.inverse() * cloth_offset
		skeleton.set_bone_pose_position(bone, skeleton.get_bone_rest(bone).origin + local_offset)

# A tangent plane at each tailored rest offset keeps the cloth outside the capsule.
# Projecting towards a plane containing the attachment also preserves its travel limit.
func _prepare_contacts(target: PackedVector3Array, t: float) -> void:
	for c in radius.size():
		sampled_a[c] = last_capsule_a[c].lerp(capsule_a[c], t)
		sampled_axis[c] = last_capsule_b[c].lerp(capsule_b[c], t) - sampled_a[c]
		inverse_axis_length_sq[c] = 1.0 / sampled_axis[c].length_squared()
	for i in target.size():
		if mobility[i] == 0.0:
			continue
		var j := plane_start[i]
		for c in contacts[i]:
			var from_start := target[i] - sampled_a[c]
			var u := clampf(from_start.dot(sampled_axis[c]) * inverse_axis_length_sq[c], 0.0, 1.0)
			var radial := from_start - u * sampled_axis[c]
			var distance := radial.length()
			plane_normal[j] = radial / maxf(distance, .000001)
			plane_clearance[j] = maxf(-slack[i], distance - radius[c])
			j += 1

func _clip_offset(point: int, offset: Vector3) -> Vector3:
	var result := offset.limit_length(slack[point])
	for j in range(plane_start[point], plane_start[point + 1]):
		var inward := result.dot(plane_normal[j]) + plane_clearance[j]
		if inward < 0.0:
			result -= plane_normal[j] * inward
	return result

func _step() -> void:
	for i in particles.size():
		var current := particles[i]
		if mobility[i] == 0.0:
			particles[i] = step_goal[i]
		else:
			var pin := 1.0 - mobility[i]
			var velocity := (current - previous[i]) * exp(-STEP * (7.0 + 7.0 * pin))
			var acceleration := (step_goal[i] - current) * (78.0 + 640.0 * pin * pin)
			acceleration.y -= 9.81 * gravity[i]
			particles[i] = current + velocity + acceleration * STEP * STEP
		previous[i] = current
	for iteration in 3:
		for link in links:
			var a := int(link.x)
			var b := int(link.y)
			var span := particles[b] - particles[a]
			var length := span.length()
			if length > .00001:
				var correction := span * (1.0 - step_goal[a].distance_to(step_goal[b]) / length)
				particles[a] += correction * link.z
				particles[b] -= correction * link.w
		for i in particles.size():
			if mobility[i] == 0.0:
				continue
			particles[i] = step_goal[i] + _clip_offset(i, particles[i] - step_goal[i])
