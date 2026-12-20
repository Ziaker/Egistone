extends SceneTree

func _initialize() -> void:
	var ps: PackedScene = load("res://assets/art/stones/seal.glb")
	var root := ps.instantiate()
	var mi := _find_mi(root)
	if mi == null:
		print("NO MESH")
		quit()
		return
	var mesh: ArrayMesh = mi.mesh
	print("surfaces=", mesh.get_surface_count(), " aabb=", mesh.get_aabb())
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cols = arr[Mesh.ARRAY_COLOR]
		print("surface ", s, " verts=", verts.size(), " has_colors=", cols != null and cols.size() > 0, " has_uv=", arr[Mesh.ARRAY_TEX_UV] != null, " has_normals=", arr[Mesh.ARRAY_NORMAL] != null)
		if cols != null and cols.size() > 0:
			var seen := {}
			var bounds := {}
			for i in cols.size():
				var c: Color = cols[i]
				var k := "%.2f,%.2f,%.2f,%.2f" % [c.r, c.g, c.b, c.a]
				seen[k] = int(seen.get(k, 0)) + 1
				var v: Vector3 = verts[i]
				if not bounds.has(k):
					bounds[k] = [v, v]
				else:
					bounds[k][0] = (bounds[k][0] as Vector3).min(v)
					bounds[k][1] = (bounds[k][1] as Vector3).max(v)
			print("colors=", seen)
			for k in bounds:
				print("  ", k, " min=", bounds[k][0], " max=", bounds[k][1])
		var mn := Vector3(1e9, 1e9, 1e9)
		var mx := Vector3(-1e9, -1e9, -1e9)
		for v in verts:
			mn = mn.min(v)
			mx = mx.max(v)
		print("min=", mn, " max=", mx)
	root.free()
	quit()


func _find_mi(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mi(c)
		if r != null:
			return r
	return null
