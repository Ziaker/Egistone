"""Guias visuais SVG headless (silhueta 96x96 + arcos + linha de acao) e edicao de arco por offset."""
from __future__ import annotations

import math
from typing import Any

import bpy
from mathutils import Matrix, Vector
import numpy as np

from . import rig_resolver, visual_svg
from .common import _context
from .fixes.action_utils import (
    assign_action_with_slot,
    clone_active_action,
    get_bone_fcurves,
    refresh_frame,
    rewrite_window,
    unique_action_name,
    without_modifiers,
)
from .principles import blender_io as principles_blender_io
from .principles.clip import View
from .principles.staging import _tubes, raster
from .sampler import _restore_frame, action_span, iter_action_fcurves


_ACTION_LINE_ROLES: tuple[str, ...] = ("Hips", "Spine", "Chest", "Neck", "Head")
_BOX_TRIS = np.array(
    [
        [0, 1, 2], [0, 2, 3],
        [4, 5, 6], [4, 6, 7],
        [0, 1, 5], [0, 5, 4],
        [2, 3, 7], [2, 7, 6],
        [0, 3, 7], [0, 7, 4],
        [1, 2, 6], [1, 6, 5],
    ],
    dtype=np.int32,
)


def _resolve_object(name_or_obj: Any):
    if isinstance(name_or_obj, str):
        obj = bpy.data.objects.get(name_or_obj)
        if obj is None:
            raise RuntimeError(f"Objeto '{name_or_obj}' nao encontrado na cena")
        return obj
    if name_or_obj is None:
        raise RuntimeError("Objeto nao informado")
    return name_or_obj


def _resolve_camera(scene, camera_name: str = ""):
    if camera_name:
        cam = bpy.data.objects.get(camera_name)
        if cam is not None and cam.type == "CAMERA":
            return cam
    cam = getattr(scene, "camera", None)
    if cam is not None and cam.type == "CAMERA":
        return cam
    return None


def _object_frame_span(scene, obj) -> tuple[int, int]:
    ad = getattr(obj, "animation_data", None)
    if ad is not None and ad.action is not None:
        s, e = action_span(ad.action, getattr(ad, "action_slot", None))
        if e >= s:
            return int(round(s)), int(round(e))
    return int(scene.frame_start), int(max(scene.frame_start, scene.frame_end))


def _collect_scene_geometry(scene, depsgraph, obj) -> tuple[np.ndarray, np.ndarray]:
    """Extrai (vertices_mundo, triangulos) do objeto sem renderizar (malhas, capsulas de ossos ou bbox)."""
    meshes: list[Any] = []
    if obj.type == "MESH":
        meshes = [obj]
    elif obj.type == "ARMATURE":
        meshes = principles_blender_io.meshes_of(scene, obj)

    verts_list: list[np.ndarray] = []
    tris_list: list[np.ndarray] = []
    base = 0
    for m_obj in meshes:
        ev = m_obj.evaluated_get(depsgraph)
        mesh = ev.to_mesh()
        try:
            if len(mesh.vertices) == 0:
                continue
            mesh.calc_loop_triangles()
            if len(mesh.loop_triangles) == 0:
                continue
            co = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
            tri = np.empty(len(mesh.loop_triangles) * 3, dtype=np.int32)
            mesh.vertices.foreach_get("co", co)
            mesh.loop_triangles.foreach_get("vertices", tri)
            mw = np.asarray(ev.matrix_world, dtype=np.float64)
            v_world = co.reshape(-1, 3).astype(np.float64) @ mw[:3, :3].T + mw[:3, 3]
            verts_list.append(v_world)
            tris_list.append(tri.reshape(-1, 3) + base)
            base += len(v_world)
        finally:
            ev.to_mesh_clear()

    if verts_list and tris_list:
        return np.concatenate(verts_list, axis=0), np.concatenate(tris_list, axis=0)

    ev_obj = obj.evaluated_get(depsgraph)
    if obj.type == "ARMATURE" and getattr(ev_obj, "pose", None) is not None and len(ev_obj.pose.bones) > 0:
        mw = np.asarray(ev_obj.matrix_world, dtype=np.float64)
        heads = np.array([tuple(pb.head) for pb in ev_obj.pose.bones], dtype=np.float64) @ mw[:3, :3].T + mw[:3, 3]
        tails = np.array([tuple(pb.tail) for pb in ev_obj.pose.bones], dtype=np.float64) @ mw[:3, :3].T + mw[:3, 3]
        lengths = np.linalg.norm(tails - heads, axis=1)
        body_span = max(float(np.ptp(np.vstack([heads, tails]), axis=0).max()), 0.25)
        radii = np.clip(0.18 * lengths, 0.025 * body_span, 0.08 * body_span)
        return _tubes(heads, tails, radii, sides=8)

    # Fallback para objetos sem malha nem ossos: caixa envolvente no mundo
    mw = np.asarray(ev_obj.matrix_world, dtype=np.float64)
    corners = np.array([tuple(c) for c in ev_obj.bound_box], dtype=np.float64)
    if float(np.ptp(corners)) < 1e-6:
        corners = np.array(
            [
                [-0.1, -0.1, -0.1], [0.1, -0.1, -0.1], [0.1, 0.1, -0.1], [-0.1, 0.1, -0.1],
                [-0.1, -0.1, 0.1], [0.1, -0.1, 0.1], [0.1, 0.1, 0.1], [-0.1, 0.1, 0.1],
            ],
            dtype=np.float64,
        )
    v_world = corners @ mw[:3, :3].T + mw[:3, 3]
    return v_world, _BOX_TRIS.copy()


def _build_projection(scene, depsgraph, cam, ref_verts: np.ndarray, size: int):
    """Retorna funcao que projeta pontos (..., 3) no mundo -> ((..., 2) pixels [0, size], valid_mask)."""
    if cam is not None and ref_verts.shape[0] > 0:
        cam_mat, cam_w, cam_h = principles_blender_io.camera_view(scene, cam, depsgraph)
        view = View(cam_mat, cam_w, cam_h, fixed=True)
        pts_cam, _depth, w = view.project(ref_verts, 0)
        scale = min(float(size) / max(float(cam_w), 1.0), float(size) / max(float(cam_h), 1.0))
        ox = (float(size) - float(cam_w) * scale) * 0.5
        oy = (float(size) - float(cam_h) * scale) * 0.5
        mapped = pts_cam * scale + np.array([ox, oy], dtype=np.float64)
        inside = (
            (w > 1e-4)
            & (mapped[:, 0] >= 0.0) & (mapped[:, 0] < float(size))
            & (mapped[:, 1] >= 0.0) & (mapped[:, 1] < float(size))
        )
        if np.any(inside):
            def _proj_cam(pts: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
                p2, _d, pw = view.project(pts, 0)
                return p2 * scale + np.array([ox, oy], dtype=np.float64), pw > 1e-4

            return _proj_cam

    # Fallback ortogonal frontal (eixo X horizontal, Z vertical) ajustado ao objeto
    if ref_verts.shape[0] > 0:
        xz = ref_verts[:, [0, 2]]
        lo = np.min(xz, axis=0)
        hi = np.max(xz, axis=0)
        span = max(float(hi[0] - lo[0]), float(hi[1] - lo[1]), 1e-4) * 1.2
        cx, cz = float(0.5 * (lo[0] + hi[0])), float(0.5 * (lo[1] + hi[1]))
    else:
        span, cx, cz = 2.0, 0.0, 0.0

    def _proj_ortho(pts: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        arr = np.asarray(pts, dtype=np.float64)
        u = ((arr[..., 0] - cx) / span + 0.5) * float(size)
        v = (0.5 - (arr[..., 2] - cz) / span) * float(size)
        return np.stack([u, v], axis=-1), np.ones(arr.shape[:-1], dtype=bool)

    return _proj_ortho


def capture_silhouette_mask(
    context,
    obj,
    frame: int,
    camera_name: str = "",
    size: int = 96,
) -> np.ndarray:
    """Captura silhueta booleana (size x size) em NumPy puro sem EEVEE/Cycles."""
    context = _context(context)
    scene = context.scene
    res = max(8, int(size))
    target_obj = _resolve_object(obj) if isinstance(obj, str) else obj
    if target_obj is None:
        return np.zeros((res, res), dtype=bool)

    cam = _resolve_camera(scene, camera_name)
    with _restore_frame(scene):
        scene.frame_set(int(frame))
        depsgraph = context.evaluated_depsgraph_get()
        verts, tris = _collect_scene_geometry(scene, depsgraph, target_obj)
        if verts.shape[0] == 0 or tris.shape[0] == 0:
            return np.zeros((res, res), dtype=bool)
        proj_fn = _build_projection(scene, depsgraph, cam, verts, res)
        pts_2d, valid = proj_fn(verts)
        tri_keep = valid[tris[:, 0]] & valid[tris[:, 1]] & valid[tris[:, 2]]
        tris_kept = tris[tri_keep]
        if tris_kept.shape[0] == 0:
            return np.zeros((res, res), dtype=bool)
        full, _near = raster(
            pts_2d,
            None,
            tris_kept,
            np.zeros(len(tris_kept), dtype=np.int32),
            1,
            res,
            res,
        )
        return full[0].astype(bool)


def _compute_action_line(
    context,
    scene,
    obj,
    clip,
    sil_frame: int,
    camera_name: str,
    size: int,
) -> np.ndarray | None:
    if obj.type != "ARMATURE" or getattr(obj, "pose", None) is None or len(obj.pose.bones) == 0:
        return None

    role_bones: list[str] = []
    resolved = None
    try:
        resolved = rig_resolver.resolve_rig(obj)
    except Exception:
        resolved = None

    for role in _ACTION_LINE_ROLES:
        bname = None
        if clip is not None:
            bname = clip.role(role)
        if not bname and resolved is not None:
            cand = resolved.bone_for(role) or resolved.control_for(role)
            if cand and cand in obj.pose.bones:
                bname = cand
        if not bname and role in obj.pose.bones:
            bname = role
        if bname and bname in obj.pose.bones and bname not in role_bones:
            role_bones.append(bname)

    if len(role_bones) < 2:
        return None

    cam = _resolve_camera(scene, camera_name)
    with _restore_frame(scene):
        scene.frame_set(int(sil_frame))
        depsgraph = context.evaluated_depsgraph_get()
        ev_obj = obj.evaluated_get(depsgraph)
        pts_world = np.array(
            [tuple(ev_obj.matrix_world @ ev_obj.pose.bones[b].head) for b in role_bones],
            dtype=np.float64,
        )
        ref_verts, _tris = _collect_scene_geometry(scene, depsgraph, obj)
        proj_fn = _build_projection(scene, depsgraph, cam, ref_verts if ref_verts.shape[0] > 0 else pts_world, size)
        pts_2d, valid = proj_fn(pts_world)

    pts_2d = pts_2d[valid]
    if pts_2d.shape[0] < 2:
        return None
    return np.clip(pts_2d / float(size), 0.0, 1.0)


def _sample_trajectory(
    context,
    scene,
    obj,
    clip,
    bone_name: str,
    f_start: int,
    f_end: int,
) -> tuple[np.ndarray, str]:
    chosen_bone = bone_name.strip()
    if obj.type == "ARMATURE" and getattr(obj, "pose", None) is not None:
        if not chosen_bone or chosen_bone not in obj.pose.bones:
            if clip is not None:
                chosen_bone = clip.role("RightHand") or clip.role("Hips") or (clip.names[0] if clip.names else "")
            if (not chosen_bone or chosen_bone not in obj.pose.bones) and "RightHand" in obj.pose.bones:
                chosen_bone = "RightHand"
            elif (not chosen_bone or chosen_bone not in obj.pose.bones) and len(obj.pose.bones) > 0:
                chosen_bone = obj.pose.bones[0].name

        if clip is not None and chosen_bone in clip.names:
            return clip.head(chosen_bone), chosen_bone

        frames = range(f_start, f_end + 1)
        pts = np.empty((f_end - f_start + 1, 3), dtype=np.float64)
        with _restore_frame(scene):
            for idx, f in enumerate(frames):
                scene.frame_set(f)
                depsgraph = context.evaluated_depsgraph_get()
                ev_obj = obj.evaluated_get(depsgraph)
                if chosen_bone and chosen_bone in ev_obj.pose.bones:
                    pt = ev_obj.matrix_world @ ev_obj.pose.bones[chosen_bone].head
                else:
                    pt = ev_obj.matrix_world.translation
                pts[idx] = (float(pt.x), float(pt.y), float(pt.z))
        return pts, chosen_bone or obj.name

    if clip is not None and clip.heads.shape[1] >= 1:
        return clip.heads[:, 0, :], obj.name

    frames = range(f_start, f_end + 1)
    pts = np.empty((f_end - f_start + 1, 3), dtype=np.float64)
    with _restore_frame(scene):
        for idx, f in enumerate(frames):
            scene.frame_set(f)
            ev_obj = obj.evaluated_get(context.evaluated_depsgraph_get())
            pt = ev_obj.matrix_world.translation
            pts[idx] = (float(pt.x), float(pt.y), float(pt.z))
    return pts, obj.name


def build_scene_svg_guides(
    context,
    obj,
    bone_name: str = "",
    before_masks: np.ndarray | None = None,
    before_points: np.ndarray | None = None,
    issue_frames: list[int] | None = None,
    camera_name: str = "",
    sil_frame: int | None = None,
) -> list[tuple[str, str]]:
    """Gera guias SVG da cena (silhueta 96x96 + linha de acao + arco com contas de velocidade)."""
    context = _context(context)
    scene = context.scene
    target_obj = _resolve_object(obj) if isinstance(obj, str) else obj
    if target_obj is None:
        return []

    f_start, f_end = _object_frame_span(scene, target_obj)
    cam = _resolve_camera(scene, camera_name)

    clip = None
    if f_end - f_start >= 2:
        try:
            clip = principles_blender_io.read(context, target_obj, f_start, f_end, camera=cam, with_mesh=False)
        except Exception:
            clip = None

    valid_issues = [int(f) for f in (issue_frames or []) if f_start <= int(f) <= f_end]
    if sil_frame is not None and f_start <= int(sil_frame) <= f_end:
        sil_frame = int(sil_frame)
    elif valid_issues:
        sil_frame = valid_issues[0]
    elif f_start <= int(scene.frame_current) <= f_end:
        sil_frame = int(scene.frame_current)
    else:
        sil_frame = (f_start + f_end) // 2

    mask_size = 96
    mask_after = capture_silhouette_mask(context, target_obj, sil_frame, camera_name=camera_name, size=mask_size)

    mask_before_slice: np.ndarray | None = None
    if before_masks is not None:
        arr = np.asarray(before_masks)
        if arr.ndim == 3 and arr.shape[0] > 4 and arr.shape[2] > 4:
            slice_idx = max(0, min(arr.shape[0] - 1, sil_frame - f_start))
            mask_before_slice = arr[slice_idx]
        else:
            mask_before_slice = arr

    action_line = _compute_action_line(context, scene, target_obj, clip, sil_frame, camera_name, mask_size)
    sil_title = f"Silhueta & Linha de Acao (q{sil_frame})"
    sil_svg = visual_svg.render_silhouette_svg(
        masks_before=mask_before_slice,
        masks_after=mask_after,
        title=sil_title,
        action_line=action_line,
    )

    points_after, traj_label = _sample_trajectory(context, scene, target_obj, clip, bone_name, f_start, f_end)
    issue_indices = [f - f_start for f in valid_issues]
    arc_title = f"Arco & Espacamento ({traj_label})"
    arc_svg = visual_svg.render_arc_beads_svg(
        points_after=points_after,
        points_before=before_points,
        issue_indices=issue_indices,
        title=arc_title,
    )

    return [(sil_title, sil_svg), (arc_title, arc_svg)]


def edit_arc_frame(
    context,
    obj,
    bone_name: str,
    frame: int,
    world_offset: tuple[float, float, float],
    smooth_window: int = 2,
    create_derived: bool = True,
) -> dict[str, Any]:
    """Edita um quadro do arco (equivalente headless de arrastar alca do Motion Trail) com peso cos^2/sin^2."""
    context = _context(context)
    scene = context.scene
    target_obj = _resolve_object(obj) if isinstance(obj, str) else obj
    if target_obj is None:
        raise RuntimeError("Objeto nao informado para edit_arc_frame")

    bname = (bone_name or "").strip()
    if bname:
        if target_obj.type != "ARMATURE" or getattr(target_obj, "pose", None) is None:
            raise RuntimeError(f"Objeto '{target_obj.name}' nao e uma Armature com pose")
        if bname not in target_obj.pose.bones:
            raise RuntimeError(f"Osso '{bname}' nao encontrado em '{target_obj.name}'")

    center_frame = int(frame)
    win = max(0, int(smooth_window))
    w_start = center_frame - win
    w_end = center_frame + win
    offset_w = Vector((float(world_offset[0]), float(world_offset[1]), float(world_offset[2])))

    if target_obj.animation_data is None:
        target_obj.animation_data_create()

    if create_derived:
        if target_obj.animation_data.action is not None:
            _src, src_slot, active_action = clone_active_action(target_obj, suffix="arc_edit")
            assign_action_with_slot(target_obj, active_action, src_slot)
        else:
            active_action = bpy.data.actions.new(name=unique_action_name(f"{target_obj.name}_arc_edit"))
            active_action.use_fake_user = True
            assign_action_with_slot(target_obj, active_action)
    else:
        if target_obj.animation_data.action is None:
            active_action = bpy.data.actions.new(name=unique_action_name(f"{target_obj.name}_arc_edit"))
            active_action.use_fake_user = True
            assign_action_with_slot(target_obj, active_action)
        else:
            active_action = target_obj.animation_data.action

    def _bell_weight(f: int) -> float:
        if win <= 0:
            return 1.0 if f == center_frame else 0.0
        t = (f - center_frame) / float(win)
        if abs(t) >= 1.0:
            return 0.0
        return math.cos(0.5 * math.pi * t) ** 2

    edit_frames = list(range(w_start, w_end + 1))
    target_locs: dict[int, Vector] = {}
    with _restore_frame(scene):
        for f in edit_frames:
            scene.frame_set(f)
            depsgraph = context.evaluated_depsgraph_get()
            ev_obj = target_obj.evaluated_get(depsgraph)
            if bname:
                ev_pb = ev_obj.pose.bones[bname]
                axes = (ev_obj.matrix_world @ (ev_pb.matrix @ ev_pb.matrix_basis.inverted_safe())).to_3x3()
                base_loc = ev_pb.location.copy()
            else:
                axes = ev_obj.parent.matrix_world.to_3x3() if ev_obj.parent is not None else Matrix.Identity(3)
                base_loc = ev_obj.location.copy()
            w = _bell_weight(f)
            local_delta = axes.inverted_safe() @ (offset_w * w)
            target_locs[f] = base_loc + local_delta

    data_path = f'pose.bones["{bpy.utils.escape_identifier(bname)}"].location' if bname else "location"
    slot = getattr(target_obj.animation_data, "action_slot", None)
    modified = 0

    for idx in range(3):
        existing = (
            [fc for fc in get_bone_fcurves(active_action, bname, prop_filter="location", slot=slot) if int(fc.array_index) == idx]
            if bname
            else [
                fc for fc in iter_action_fcurves(active_action, slot)
                if getattr(fc, "data_path", "") == "location" and int(fc.array_index) == idx
            ]
        )
        fc = existing[0] if existing else active_action.fcurve_ensure_for_datablock(target_obj, data_path, index=idx)
        vals = {f: float(target_locs[f][idx]) for f in edit_frames}
        if len(fc.keyframe_points) >= 2:
            with without_modifiers([fc]):
                if rewrite_window(fc, vals):
                    modified += 1
        else:
            for f, v in vals.items():
                kp = fc.keyframe_points.insert(float(f), v, options={"FAST"})
                kp.interpolation = "BEZIER"
                kp.handle_left_type = "AUTO_CLAMPED"
                kp.handle_right_type = "AUTO_CLAMPED"
            fc.update()
            modified += 1

    assign_action_with_slot(target_obj, active_action, slot)
    refresh_frame(scene)
    return {
        "active_action": active_action.name,
        "bone": bname,
        "frame": center_frame,
        "window": [w_start, w_end],
        "modified_curves": modified,
        "world_offset": [float(offset_w.x), float(offset_w.y), float(offset_w.z)],
    }
