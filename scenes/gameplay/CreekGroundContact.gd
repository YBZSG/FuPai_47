extends RefCounted

const TILE_SIZE := .5
const ATLAS_WIDTH := 768  # Three adjacent texels describe one triangle.

static func bind(surfaces: Array[MeshInstance3D], bounds: AABB, material: ShaderMaterial) -> void:
	var origin := Vector2(bounds.position.x,bounds.position.z)
	var size := Vector2i((Vector2(bounds.size.x,bounds.size.z)/TILE_SIZE).ceil())+Vector2i.ONE
	var tiles: Array[PackedInt32Array] = []
	tiles.resize(size.x*size.y)
	var faces := PackedColorArray()
	for surface in surfaces:
		var transform := surface.global_transform
		var vertices := surface.mesh.get_faces()
		for i in range(0,vertices.size(),3):
			var a := transform*vertices[i]
			var b := transform*vertices[i+1]
			var c := transform*vertices[i+2]
			var normal := (c-a).cross(b-a)  # Godot front faces wind clockwise.
			if normal.y<=.35*normal.length(): continue
			var start := Vector2(a.x,a.z)
			var u := Vector2(b.x,b.z)-start
			var v := Vector2(c.x,c.z)-start
			var det := u.cross(v)
			var idx := faces.size()
			faces.append(Color(a.x,a.z,a.y,maxf(a.y,maxf(b.y,c.y))))
			faces.append(Color(v.y/det,-v.x/det,b.y-a.y,0.))
			faces.append(Color(-u.y/det,u.x/det,c.y-a.y,0.))
			var lo := (start+Vector2.ZERO.min(u).min(v)-origin)/TILE_SIZE
			var hi := (start+Vector2.ZERO.max(u).max(v)-origin)/TILE_SIZE
			for z in range(maxi(0,floori(lo.y)),mini(size.y-1,floori(hi.y))+1):
				for x in range(maxi(0,floori(lo.x)),mini(size.x-1,floori(hi.x))+1):
					tiles[z*size.x+x].append(idx)

	# Build the lookup once from the same transformed meshes as the physics world.
	# A tile only narrows the search; contact uses the exact triangle outline.
	var count := 0
	for members in tiles: count+=members.size()
	var height := maxi(1,ceili(3.*count/ATLAS_WIDTH))
	var planes := PackedColorArray()
	planes.resize(ATLAS_WIDTH*height)
	var cells := Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBAF)
	var cursor := 0
	for z in size.y:
		for x in size.x:
			var members := tiles[z*size.x+x]
			if members.is_empty(): continue
			var first := cursor
			var top := -INF
			for idx in members:
				top=maxf(top,faces[idx].a)
				planes[cursor]=faces[idx]
				planes[cursor+1]=faces[idx+1]
				planes[cursor+2]=faces[idx+2]
				cursor+=3
			cells.set_pixel(x,z,Color(first,members.size(),top,0.))
	var table := Image.create_from_data(ATLAS_WIDTH,height,false,Image.FORMAT_RGBAF,planes.to_byte_array())
	material.set_shader_parameter("ground_grid",Vector3(origin.x,origin.y,1./TILE_SIZE))
	material.set_shader_parameter("ground_cells",ImageTexture.create_from_image(cells))
	material.set_shader_parameter("ground_faces",ImageTexture.create_from_image(table))
