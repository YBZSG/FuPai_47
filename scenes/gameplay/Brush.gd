class_name Brush
extends RefCounted

# 渐细的笔锋和留白沿曲线切线移动。种子固定，纸上的飞白不会逐帧抖动。
static func stroke(canvas: CanvasItem, path: PackedVector2Array, width: float, color: Color, seed_value: float = 0.0) -> void:
	if path.size() < 2:
		return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var dry := PackedVector2Array()
	var fringe := PackedVector2Array()
	for i in range(path.size()):
		var u := float(i) / (path.size() - 1)
		var normal := (path[mini(i+1, path.size()-1)] - path[maxi(i-1,0)]).normalized().orthogonal()
		var pressure := pow(sin(PI * clampf(u, 0.008, 0.992)), 0.50)
		var grain := sin(u * 39 + seed_value) * 0.055 + sin(u * 97 + seed_value * 1.3) * 0.035
		var radius := width * pressure * (0.43 + 0.10 * sin(u * TAU - 0.7) + grain)
		left.append(path[i] + normal * radius)
		right.append(path[i] - normal * radius)
		if u > 0.23 and u < 0.74:
			dry.append(path[i] - normal * radius * (0.50 + 0.12 * sin(u * 17)))
		if u > 0.52 and u < 0.96:
			fringe.append(path[i] + normal * (radius + maxf(1.2,width*0.16)))
	right.reverse()
	left.append_array(right)
	canvas.draw_colored_polygon(left, color)
	if width >= 5.5 and dry.size() > 1:
		canvas.draw_polyline(dry, Color(0.96,0.92,0.81,color.a*0.62), maxf(0.8,width*0.09), true)
	if fringe.size() > 1:
		canvas.draw_polyline(fringe, Color(color, color.a*0.42), maxf(0.8,width*0.10), true)

static func depth_stroke(canvas: CanvasItem, path: PackedVector2Array, width: float, color: Color, scales: PackedFloat32Array, opacities: PackedFloat32Array) -> void:
	var edge := Vector2.ZERO
	var dye := color
	# A projected hold can double back in a bend. Adjacent ribbon sections
	# share their two vertices and never require triangulating a crossed outline.
	for i in path.size():
		var u := float(i)/(path.size()-1)
		var normal := (path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized().orthogonal()
		var pressure := pow(sin(PI*clampf(u,.008,.992)),.45)
		var next_edge := normal*width*scales[i]*pressure*(.45+.06*sin(u*31.)+.03*sin(u*67.))
		var next_dye := Color(color,color.a*opacities[i])
		if i>0 and maxf(next_dye.a,dye.a)>0.:
			canvas.draw_primitive(PackedVector2Array([path[i-1]+edge,path[i]+next_edge,path[i]-next_edge,path[i-1]-edge]),
				PackedColorArray([dye,next_dye,next_dye,dye]),PackedVector2Array())
		edge=next_edge
		dye=next_dye

static func line(canvas: CanvasItem, start: Vector2, end: Vector2, width: float, color: Color, bend: float = 0.0) -> void:
	if start.distance_squared_to(end) < 0.1:
		return
	var normal := (end-start).normalized().orthogonal()
	var path := PackedVector2Array()
	for i in range(13):
		var u := i / 12.0
		path.append(start.lerp(end,u) + normal*sin(PI*u)*bend)
	stroke(canvas,path,width,color)

static func arc_stroke(canvas: CanvasItem, center: Vector2, radius: float, start: float, sweep: float, width: float, color: Color, seed_value: float = 0.0) -> void:
	var path := PackedVector2Array()
	var points := maxi(9,ceili(absf(sweep)*10))
	for i in range(points + 1):
		var a := start + sweep * i / points
		var wobble := 1.0 + 0.018*sin(3*a+seed_value) + 0.009*sin(7*a-0.5)
		path.append(center + Vector2.from_angle(a) * radius*wobble)
	stroke(canvas,path,width,color,seed_value)
