"""Lab only (runs on the isolated copy): puts `await _lap("name")` between the pieces of the long builders of game_3d.gd.
Without `staged` the waits never happen and the run is built exactly as today."""
import io, re, sys
src, dst = sys.argv[1], sys.argv[2]
t = io.open(src, encoding="utf-8").read()


def after(anchor, name, count=1, indent="\t"):
    global t
    assert anchor in t, anchor
    t = t.replace(anchor, anchor + "\n" + indent + 'await _lap("%s")' % name, count)


def before(anchor, name, indent="\t"):
    global t
    assert anchor in t, anchor
    t = t.replace(anchor, indent + 'await _lap("%s")\n' % name + anchor, 1)


t = t.replace("func _build_audio() -> void:\n", '''var staged := false
var laps := {}
var _lap_t := 0


func _lap(n: String) -> void:
	laps[n] = maxf(float(laps.get(n, 0.0)), snappedf((Time.get_ticks_usec() - _lap_t) / 1000.0, 0.1))
	if staged:
		await get_tree().process_frame
	_lap_t = Time.get_ticks_usec()


func _build_audio() -> void:
''', 1)

# _build_world
after("	world.add_child(sun_light)\n".rstrip("\n"), "sky and light")
after("		raw_ghosts[n] = rg", "stone", indent="\t\t")
after("		mats[bkey] = bmat", "burn", indent="\t\t")
after("		mats[wkey] = wmat", "walkers", indent="\t\t")
after('	raw_ghosts["seal"] = raw_ghosts["sun"]', "seal")
after('	raw_ghosts["ink"] = raw_ghosts["sun"]', "ink")
after("		raw_ghosts[skey] = steel_raw", "metal", indent="\t\t")
after("		raw_ghosts[key] = raw_ghosts[n]", "coin", indent="\t\t")
t = t.replace('	piece_mesh = meshes["sun"]\n	_build_well()\n', '	piece_mesh = meshes["sun"]\n	await _build_well()\n	await _lap("after well")\n', 1)
after("	spell_fx.setup(self)", "spell fx")
after("	mummy_fx = MummyBandFx.new()\n	world.add_child(mummy_fx)", "mummy fx")
after("	coin_fx = CoinFx.new()\n	world.add_child(coin_fx)", "coin fx")
after("	metal_fx.crush_style = metal_crush_style", "metal fx")
# _build_well
after('	var scene: PackedScene = load("res://assets/art/well/well.glb")\n	var root := scene.instantiate()\n	well_root = root\n	world.add_child(root)', "well scene")
after("	well_mats = [lit, back, sand]", "well mats")
before("	_build_pillars()\n	# Sand at the board's foot", "well walls")
after("		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF", "well sand", indent="\t")
after("	world.add_child(flames)\n	_build_soot_fx()", "flames")
before("	_build_map()\n\n\n## Pillar options", "spindrift")
io.open(dst, "w", encoding="utf-8", newline="\n").write(t)
print("ok", t.count("await _lap("))
