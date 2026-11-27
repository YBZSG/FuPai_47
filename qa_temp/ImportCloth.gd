extends Node

func _ready() -> void:
	var source := OS.get_cmdline_user_args()[0]
	var output := OS.get_cmdline_user_args()[1]
	DirAccess.make_dir_recursive_absolute(output)
	var manifest: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(source+"/manifest.json"))
	for piece: Dictionary in manifest["pieces"]:
		var key: String=piece["name"]
		var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(source+"/"+key+".json"))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var uv := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		var color := Color(data["color"]).srgb_to_linear()
		for i in int(piece["width"]):
			var p: Array=data["first"][i]
			var n: Array=data["normal"][i]
			var t: Array=data["uv"][i]
			points.append(Vector3(p[0],p[1],p[2]))
			normals.append(Vector3(n[0],n[1],n[2]))
			uv.append(Vector2(t[0],t[1]))
			colors.append(color)
		for triangle: Array in data["triangles"]:
			indices.append_array(PackedInt32Array([triangle[2],triangle[1],triangle[0]]))
		arrays[Mesh.ARRAY_VERTEX]=points
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_TEX_UV]=uv
		arrays[Mesh.ARRAY_COLOR]=colors
		arrays[Mesh.ARRAY_INDEX]=indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.custom_aabb=AABB(Vector3(-1.2,-1.2,-1.2),Vector3(2.4,2.4,2.4))
		assert(ResourceSaver.save(mesh,output+"/"+key+".res",ResourceSaver.FLAG_COMPRESS)==OK)
		var image := Image.create_from_data(int(piece["width"]),int(piece["height"]),false,Image.FORMAT_RGBAH,FileAccess.get_file_as_bytes(source+"/"+key+".bin"))
		var texture := ImageTexture.create_from_image(image)
		assert(ResourceSaver.save(texture,output+"/"+key+"_motion.res",ResourceSaver.FLAG_COMPRESS)==OK)
	var file := FileAccess.open(output+"/manifest.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	print("IMPORTED_CLOTH ",manifest["pieces"].size())
	get_tree().quit()
