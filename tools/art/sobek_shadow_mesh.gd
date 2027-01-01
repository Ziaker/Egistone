extends SceneTree
## JSON of tools/art/sobek_shadow_mesh.py -> assets/models/sobek/shadow.res. python tools/debug/dbg.py script res://tools/art/sobek_shadow_mesh.gd -- IN.json OUT.res


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var parts: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var mesh := ArrayMesh.new()
	for eyes in [false, true]:
		var v := PackedVector3Array()
		var w := PackedFloat32Array()
		var t := PackedInt32Array()
		for part in parts:
			if (part.name == "eyes") != eyes:
				continue
			var first := v.size()
			for p in part.v:
				v.append(Vector3(p[0], p[1], p[2]))
			for q in part.w:
				w.append_array(PackedFloat32Array([q[0], q[1], q[2], q[3]]))
			for i in part.i:
				t.append(first + int(i))
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_CUSTOM0] = w
		a[Mesh.ARRAY_INDEX] = t
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	DirAccess.make_dir_recursive_absolute(args[1].get_base_dir())
	print("saved ", ResourceSaver.save(mesh, args[1], ResourceSaver.FLAG_COMPRESS), " ", args[1])
	quit()
