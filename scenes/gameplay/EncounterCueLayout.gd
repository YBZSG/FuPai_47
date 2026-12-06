extends RefCounted

# Resolve readability in actual viewport coordinates, not song time.
# Order is temporal priority; movements retain their own target via a leader.
static func solve(targets: Array[Vector3], field: Rect2) -> PackedVector2Array:
	var output := PackedVector2Array()
	for j in targets.size():
		var target := targets[j]
		var pt := Vector2(target.x,target.y)
		var radius := target.z
		var safe := field.grow(-radius)
		if safe.size.x<=0. or safe.size.y<=0.: safe=field
		var anchor := pt.clamp(safe.position,safe.end)
		var final := anchor
		var penalty := INF
		var offsets: Array[Vector2] = [Vector2.ZERO]
		for ring in range(1,5):
			var step := (radius+65.)*ring
			for axis: Vector2 in [Vector2.UP,Vector2(-.7,-.72),Vector2(.7,-.72),Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN,Vector2(-.7,.72),Vector2(.7,.72)]:
				offsets.append(axis*step)
		for offset: Vector2 in offsets:
			var p := (anchor+offset).clamp(safe.position,safe.end)
			var load := p.distance_to(anchor)
			for k in output.size():
				var gap := p.distance_to(output[k])-(radius+targets[k].z+12.)
				if gap<0.:load += 10000.-gap*90.
			if load<penalty:
				penalty=load
				final=p
		output.append(final)
	return output
