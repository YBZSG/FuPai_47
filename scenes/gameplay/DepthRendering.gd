extends RefCounted

static func configure_view(view: SubViewport, desktop_msaa: Viewport.MSAA) -> void:
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if OS.has_feature("mobile"):
		view.mesh_lod_threshold = 5.0
	else:
		view.msaa_3d = desktop_msaa

static func viewport_size(window: Vector2i, desktop_width: int) -> Vector2i:
	var scale := minf(1., float(desktop_width)/window.x)
	if OS.has_feature("mobile"):
		scale = minf(1., minf(1152./window.x, 540./window.y))
	return (Vector2(window)*scale).round()

static func warm_first_strike(lens: Camera3D, figure: Node3D, sword: Node3D, sheath: Node3D,
		ribbon: ImmediateMesh, to_local_space: Transform3D, effects: Array[Mesh]) -> void:
	# The first swing changes both visible meshes. Submit their posed transforms
	# now, before the scene tree's first deferred transform notification.
	var held := sword.visible
	var stowed := sheath.visible
	sword.show()
	sheath.show()
	for part: MeshInstance3D in figure.find_children("*","MeshInstance3D",true,false):
		part.force_update_transform()
	# Use the same vertex layout as a real blade stroke. An empty trail
	# does not compile its transparent pipeline when the set is first drawn.
	lens.force_update_transform()
	ribbon.clear_surfaces()
	ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for uv: Vector2 in [Vector2.ZERO, Vector2.DOWN, Vector2.RIGHT, Vector2.ONE]:
		var point := lens.to_global(Vector3((uv.x-.5)*.08,(uv.y-.5)*.08,-.5))
		ribbon.surface_set_color(Color.WHITE)
		ribbon.surface_set_uv(uv)
		ribbon.surface_add_vertex(to_local_space*point)
	ribbon.surface_end()
	var previews: Array[MeshInstance3D] = []
	for mesh in effects:
		var preview := MeshInstance3D.new()
		preview.mesh=mesh
		lens.add_child(preview)
		preview.position=Vector3(-.16+.32*previews.size(),0.,-1.3)
		preview.force_update_transform()
		previews.append(preview)
	RenderingServer.force_draw(false)
	RenderingServer.force_sync()
	ribbon.clear_surfaces()
	for preview in previews: preview.free()
	sword.visible = held
	sheath.visible = stowed
