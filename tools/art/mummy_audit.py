"""Blender-assembly audit for a mummy-block option blend (headless).

blender -b docs/art-previews/mummy-block-2026-12-16/option1.blend -P tools/art/mummy_audit.py -- OUT_JSON
Checks: per-mesh triangles/bounds, transforms applied (rotation 0, scale 1), overlap with the
block's padded bounds (no detached part), armature/parent check, action/frame setup.
"""
import bpy
import json
import os
import sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out_json = argv[0] if argv else None
sc = bpy.context.scene
asset = None
for c in bpy.data.collections:
    if c.name.startswith("Mummy_"):
        asset = c
        break
report = {"file": bpy.data.filepath, "collection": asset.name if asset else None, "objects": [], "checks": {}}
if asset is None:
    print("NO_ASSET_COLLECTION")
    sys.exit(0)
arm = None
for ob in asset.objects:
    if ob.type == 'ARMATURE':
        arm = ob
arm_world_ok = arm is not None and all(abs(v) < 1e-5 for v in arm.location) and all(abs(v) < 1e-5 for v in arm.rotation_euler) \
    and all(abs(s - 1.0) < 1e-5 for s in arm.scale)
report["armature"] = {"name": arm.name if arm else None, "bones": len(arm.data.bones) if arm else 0,
                      "world_transform_identity": bool(arm_world_ok)}

# block bounds (padded) for attachment check
block = None
for ob in asset.objects:
    if ob.type == 'MESH' and "Block" in ob.name:
        block = ob
        break
dg = bpy.context.evaluated_depsgraph_get()
sc.frame_set(1)
dg = bpy.context.evaluated_depsgraph_get()


def bounds_of(ob):
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    mw = ev.matrix_world
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for v in me.vertices:
        w = mw @ v.co
        mn.x, mn.y, mn.z = min(mn.x, w.x), min(mn.y, w.y), min(mn.z, w.z)
        mx.x, mx.y, mx.z = max(mx.x, w.x), max(mx.y, w.y), max(mx.z, w.z)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    ev.to_mesh_clear()
    return mn, mx, tris


bmn = bmx = None
if block is not None:
    bmn, bmx, _ = bounds_of(block)
pad = 0.14
total_tris = 0
rot_ok = True
scale_ok = True
attached_all = True
for ob in sorted(asset.objects, key=lambda o: o.name):
    if ob.type != 'MESH':
        continue
    mn, mx, tris = bounds_of(ob)
    total_tris += tris
    e = ob.rotation_euler
    r_ok = max(abs(e.x), abs(e.y), abs(e.z)) < 1e-4
    s_ok = max(abs(ob.scale.x - 1.0), abs(ob.scale.y - 1.0), abs(ob.scale.z - 1.0)) < 1e-4
    rot_ok = rot_ok and r_ok
    scale_ok = scale_ok and s_ok
    attached = True
    if block is not None and ob is not block:
        # overlap with the block padded box in all three axes (wrap layers overlap or touch the block)
        ov = [(min(mx[i], bmx[i] + pad) - max(mn[i], bmn[i] - pad)) for i in range(3)]
        attached = ov[0] > 0.0 and ov[1] > 0.0 and ov[2] > 0.0
    attached_all = attached_all and attached
    report["objects"].append({
        "name": ob.name, "tris": tris, "rot_zero": bool(r_ok), "scale_one": bool(s_ok),
        "parent": ob.parent.name if ob.parent else None,
        "bounds_min": [round(v, 3) for v in mn], "bounds_max": [round(v, 3) for v in mx],
        "attached_to_block": bool(attached), "materials": [m.name for m in ob.data.materials if m],
    })
report["total_tris"] = total_tris
report["tri_cap_4000"] = total_tris <= 4000
report["floor"] = {"camera": sc.camera.name if sc.camera else None,
                   "motion_lens_ground_z": round(getattr(sc, "motion_lens_ground_z", 0.0), 3),
                   "action": arm.animation_data.action.name if arm and arm.animation_data and arm.animation_data.action else None,
                   "actions": [{"name": a.name, "range": [round(v, 1) for v in a.frame_range]} for a in bpy.data.actions],
                   "frame_range": [sc.frame_start, sc.frame_end], "fps": sc.render.fps, "engine": sc.render.engine}
report["checks"] = {
    "total_tris_under_4000": total_tris <= 4000,
    "all_rot_zero": bool(rot_ok), "all_scale_one": bool(scale_ok),
    "all_attached_to_block": bool(attached_all),
    "armature_identity": bool(arm_world_ok),
}
print("AUDIT", json.dumps({k: report[k] for k in ("total_tris", "checks", "floor")}, ensure_ascii=False))
if out_json:
    with open(os.path.abspath(out_json), "w", encoding="utf-8") as fh:
        json.dump(report, fh, ensure_ascii=False, indent=2)
