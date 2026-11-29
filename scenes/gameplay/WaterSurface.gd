extends RefCounted

var _surface: MeshInstance3D
var _ink: ShaderMaterial
var _flat_mesh: Mesh
var _wave_mesh: ArrayMesh
var _flat_shadow: GeometryInstance3D.ShadowCastingSetting
var _bounds: AABB
var _detail: Rect2
var _spacing: float


func _init(surface: MeshInstance3D, area: Rect2, spacing: float) -> void:
	_surface = surface
	_ink = surface.material_override as ShaderMaterial
	_flat_mesh = surface.mesh
	_flat_shadow = surface.cast_shadow
	_bounds = surface.global_transform * _flat_mesh.get_aabb()
	var footprint := Rect2(Vector2(_bounds.position.x,_bounds.position.z), Vector2(_bounds.size.x,_bounds.size.z))
	_detail = footprint.intersection(area)
	_spacing = spacing
	_ink.set_shader_parameter("wave_bounds", Vector4(_detail.position.x,_detail.position.y,_detail.end.x,_detail.end.y))


func set_geometric(enabled: bool) -> void:
	if enabled and _wave_mesh == null:
		_wave_mesh = _build_grid()
	_surface.mesh = _wave_mesh if enabled else _flat_mesh
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if enabled else _flat_shadow
	_ink.set_shader_parameter("geometric_waves", enabled)


func _build_grid() -> ArrayMesh:
	var x_coords := _axis(_bounds.position.x,_bounds.end.x,_detail.position.x,_detail.end.x)
	var z_coords := _axis(_bounds.position.z,_bounds.end.z,_detail.position.y,_detail.end.y)
	var top := _bounds.end.y
	var local_from_world := _surface.global_transform.affine_inverse()
	var columns := x_coords.size()
	var rows := z_coords.size()
	var vertices := PackedVector3Array()
	vertices.resize(columns * rows)
	for row in rows:
		for column in columns:
			vertices[row*columns+column] = local_from_world * Vector3(x_coords[column],top,z_coords[row])
	var triangles := PackedInt32Array()
	triangles.resize(6 * (columns-1) * (rows-1))
	var cursor := 0
	for row in rows-1:
		for column in columns-1:
			var corner := row*columns+column
			var opposite := corner+columns
			triangles[cursor] = corner
			triangles[cursor+1] = corner+1
			triangles[cursor+2] = opposite
			triangles[cursor+3] = corner+1
			triangles[cursor+4] = opposite+1
			triangles[cursor+5] = opposite
			cursor += 6
	# 桥头河面是薄盒子。只细分顶面，保留原模型的侧面和底面。
	if _bounds.size.y > .001:
		var faces := _flat_mesh.get_faces()
		var top_local := _flat_mesh.get_aabb().end.y
		for i in range(0,faces.size(),3):
			if is_equal_approx(faces[i].y,top_local) and is_equal_approx(faces[i+1].y,top_local) and is_equal_approx(faces[i+2].y,top_local):
				continue
			for j in range(i,i+3):
				triangles.append(vertices.size())
				vertices.append(faces[j])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = _flat_mesh.get_aabb().grow(.25)
	return mesh


func _axis(start: float, end: float, detail_start: float, detail_end: float) -> PackedFloat32Array:
	var coords := PackedFloat32Array()
	if start < detail_start:
		coords.append(start)
	var cells := ceili((detail_end-detail_start)/_spacing)
	for i in cells+1:
		coords.append(lerpf(detail_start,detail_end,float(i)/cells))
	if detail_end < end:
		coords.append(end)
	return coords
