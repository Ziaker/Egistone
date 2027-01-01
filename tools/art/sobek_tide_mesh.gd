extends SceneTree
## The crocodile of High Tide, from the approved film (docs/art-previews/efeitos-sobek-2026-12-28/cenas/opt_B.py, read in Blender) ->
## assets/models/sobek/tide.res: surfaces body, teeth, eye, nostril, skinned to 18 bones; meta "poses" = turn, x, y of each bone in each of the 118 pictures.
## python tools/debug/dbg.py script res://tools/art/sobek_tide_mesh.gd -- IN.json OUT.res


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var mesh := ArrayMesh.new()
	for part in ["body", "teeth", "eye", "nostril"]:
		var p: Dictionary = d[part]
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var uv := PackedVector2Array()
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		var t := PackedInt32Array()
		for i in p.v.size():
			v.append(Vector3(p.v[i][0], p.v[i][1], p.v[i][2]))
			n.append(Vector3(p.n[i][0], p.n[i][1], p.n[i][2]).normalized())
			uv.append(Vector2(p.uv[i][0], p.uv[i][1]))
			var sum := 0.0
			for w in p.w[i]:
				sum += float(w[1])
			for k in 4:
				var has: bool = k < p.w[i].size()
				bones.append(int(p.w[i][k][0]) if has else 0)
				weights.append(float(p.w[i][k][1]) / sum if has else 0.0)
		for tri in p.t:                          # the other way round: Godot's front is clockwise
			t.append_array(PackedInt32Array([int(tri[0]), int(tri[2]), int(tri[1])]))
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_BONES] = bones
		a[Mesh.ARRAY_WEIGHTS] = weights
		a[Mesh.ARRAY_INDEX] = t
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var poses := PackedFloat32Array()
	for row in d.poses:
		for x in row:
			poses.append(float(x))
	mesh.set_meta("poses", poses)
	print("saved ", ResourceSaver.save(mesh, args[1], ResourceSaver.FLAG_COMPRESS), " ", args[1], " ", poses.size())
	quit()
