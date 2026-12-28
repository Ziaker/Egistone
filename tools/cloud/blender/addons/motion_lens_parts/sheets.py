"""Contact sheets, silhuetas e skeleton sheets acelerados em NumPy."""
from __future__ import annotations

import os
import shutil
import tempfile

import bpy
from mathutils import Vector
import numpy as np

from .common import (
    _armature,
    _color,
    _context,
    _ensure_output_dir,
    _meshes_of,
    _parse_frames,
    _remove_object_and_data,
    _restore_frame,
    _world_point,
)
from .graphs import np_draw_line, np_draw_text
from .sampler import scene_span


def sheet_frames(scene, start: float, end: float) -> list[int]:
    """Os quadros do campo Frames que caem na animação; se nenhum cai, até 11 espalhados do começo ao fim dela."""
    first, last = int(round(start)), int(round(end))
    asked = [f for f in _parse_frames(scene.motion_lens_frames, scene) if first <= f <= last]
    return asked or sorted({int(round(f)) for f in np.linspace(first, last, 11)})


def rig_frames(scene, arm) -> list[int]:
    """`sheet_frames` para o que o rig toca na cena: a Action dele ou, sem ela, o intervalo da cena."""
    moving = arm.animation_data and arm.animation_data.action
    return sheet_frames(scene, *(scene_span(arm.animation_data) if moving else (scene.frame_start, scene.frame_end)))


def _evaluated_bounds(context, meshes):
    depsgraph = context.evaluated_depsgraph_get()
    points = []
    for ob in meshes:
        ev = ob.evaluated_get(depsgraph)
        for corner in ev.bound_box:
            points.append(ev.matrix_world @ Vector(corner))
    if not points:
        raise RuntimeError("Nenhuma malha deformada ligada ao armature")
    lo = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    hi = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    return lo, hi


def _camera_for_view(camera, center, size, view):
    direction = {"FRONT": Vector((0, -1, 0)), "SIDE": Vector((1, 0, 0)), "TOP": Vector((0, 0, 1))}[view]
    camera.location = center + direction * max(2.0, size * 3.0)
    up = 'Y' if view != "TOP" else 'X'
    camera.rotation_euler = (-direction).to_track_quat('-Z', up).to_euler()
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = max(0.1, size * 1.25)


def _bounds_for_frames(context, scene, meshes, frames):
    lows, highs = [], []
    with _restore_frame(scene):
        for frame in frames:
            scene.frame_set(frame)
            lo, hi = _evaluated_bounds(context, meshes)
            lows.append(lo)
            highs.append(hi)
    lo = Vector((min(v.x for v in lows), min(v.y for v in lows), min(v.z for v in lows)))
    hi = Vector((max(v.x for v in highs), max(v.y for v in highs), max(v.z for v in highs)))
    return lo, hi


def _capture_skeleton_frames(scene, arm, frames):
    result = []
    with _restore_frame(scene):
        for frame in frames:
            scene.frame_set(frame)
            result.append([
                (pb.name.split(":")[-1], _world_point(arm, pb, False).copy(), _world_point(arm, pb, True).copy())
                for pb in arm.pose.bones
            ])
    return result


def render_skeleton_sheet(context=None, frames=None, output_path=None, cell_size=320, armature_name=None):
    context = _context(context)
    scene = context.scene
    arm = _armature(context, armature_name)
    if arm is None:
        raise RuntimeError("Selecione um armature")
    frames = _parse_frames(frames, scene) if isinstance(frames, str) else list(frames or rig_frames(scene, arm))
    if not frames:
        raise RuntimeError("Nenhum frame valido")
    captures = _capture_skeleton_frames(scene, arm, frames)
    points = [p for capture in captures for _, a, b in capture for p in (a, b)]
    views = ("FRONT", "SIDE", "TOP")
    width, height = cell_size * len(frames), cell_size * len(views)

    canvas = np.empty((height, width, 4), dtype=np.float32)
    canvas[..., 0] = 0.04
    canvas[..., 1] = 0.04
    canvas[..., 2] = 0.05
    canvas[..., 3] = 1.0

    def project(point, view):
        if view == "FRONT":
            return point.x, point.z
        if view == "SIDE":
            return point.y, point.z
        return point.x, point.y

    labels = {
        "Hips": "HIPS", "Head": "HEAD", "LeftHand": "LHAND", "RightHand": "RHAND",
        "LeftFoot": "LFOOT", "RightFoot": "RFOOT", "Crest": "CREST", "Tail4": "TAIL4",
    }

    for row, view in enumerate(views):
        projected = [project(p, view) for p in points]
        lo_x, hi_x = min(p[0] for p in projected), max(p[0] for p in projected)
        lo_y, hi_y = min(p[1] for p in projected), max(p[1] for p in projected)
        span = max(hi_x - lo_x, hi_y - lo_y, 1e-5) * 1.15
        center_x, center_y = (lo_x + hi_x) * 0.5, (lo_y + hi_y) * 0.5
        for col, (frame, capture) in enumerate(zip(frames, captures)):
            ox, oy = col * cell_size, (len(views) - 1 - row) * cell_size
            color = _color(col / max(1, len(frames) - 1))
            for name, a, b in capture:
                ax, ay = project(a, view)
                bx, by = project(b, view)
                x0 = ox + cell_size * (0.5 + (ax - center_x) / span)
                y0 = oy + cell_size * (0.5 + (ay - center_y) / span)
                x1 = ox + cell_size * (0.5 + (bx - center_x) / span)
                y1 = oy + cell_size * (0.5 + (by - center_y) / span)
                np_draw_line(canvas, x0, y0, x1, y1, color, 2)
                if name in labels:
                    np_draw_text(canvas, x0 + 4, y0 + 4, labels[name], (0.92, 0.92, 0.96), 1)
            np_draw_text(canvas, ox + 8, oy + 8, f"{view[0]} {frame}", (1.0, 1.0, 1.0), 2)

    image = bpy.data.images.get("ML_SkeletonSheet") or bpy.data.images.new("ML_SkeletonSheet", width, height)
    if image.size[0] != width or image.size[1] != height:
        bpy.data.images.remove(image)
        image = bpy.data.images.new("ML_SkeletonSheet", width, height)
    image.pixels.foreach_set(canvas.ravel())
    image.update()
    output_path = output_path or os.path.join(_ensure_output_dir(scene), "motion_lens_skeleton_sheet.png")
    image.filepath_raw = output_path
    image.file_format = 'PNG'
    image.save()
    return output_path


def render_contact_sheet(
    context=None,
    frames=None,
    output_path=None,
    cell_size=256,
    camera_names=None,
    silhouette=False,
    fixed_framing=True,
    armature_name=None,
):
    """Renderiza FRONT/SIDE/TOP em um único PNG, com blitting e binarização vetorizados em NumPy."""
    context = _context(context)
    scene = context.scene
    arm = _armature(context, armature_name)
    if arm is None:
        raise RuntimeError("Selecione um armature")
    meshes = _meshes_of(arm, context)
    if not meshes:
        raise RuntimeError("Nenhuma malha ligada ao armature")
    if frames is None:
        frames = rig_frames(scene, arm)
    elif isinstance(frames, str):
        frames = _parse_frames(frames, scene)
    frames = list(frames)
    if not frames:
        raise RuntimeError("Nenhum frame valido para o contact sheet")
    if len(frames) > 16:
        raise RuntimeError("Use no maximo 16 frames por contact sheet")
    if camera_names is None:
        camera_names = [s.strip() for s in scene.motion_lens_camera_names.split(",") if s.strip()]
    real_cameras = []
    for name in camera_names or []:
        camera = bpy.data.objects.get(name)
        if camera and camera.type == 'CAMERA':
            real_cameras.append(camera)
    views = [(f"CAM{i + 1}", camera) for i, camera in enumerate(real_cameras)]
    if not views:
        views = [(name, None) for name in ("FRONT", "SIDE", "TOP")]

    width, height = cell_size * len(frames), cell_size * len(views)
    sheet_arr = np.empty((height, width, 4), dtype=np.float32)
    sheet_arr[..., :3] = 0.08
    sheet_arr[..., 3] = 1.0

    cam_data = bpy.data.cameras.new("ML_TempCamera")
    cam = bpy.data.objects.new("ML_TempCamera", cam_data)
    scene.collection.objects.link(cam)
    view_layer = context.view_layer
    temp_dir = tempfile.mkdtemp(prefix="ml_contact_", dir=_ensure_output_dir(scene))
    hidden_state = [(ob, ob.hide_render) for ob in scene.objects]
    # O que a cena tiver ligado no render (borda, sequenciador, compositor, estéreo, carimbo) cortaria ou trocaria a célula.
    # Na silhueta, o recorte vem da transparência: não depende do World nem da exposição
    plain = {
        "resolution_x": cell_size, "resolution_y": cell_size, "resolution_percentage": 100, "pixel_aspect_x": 1.0, "pixel_aspect_y": 1.0,
        "engine": 'BLENDER_WORKBENCH', "film_transparent": silhouette, "filepath": scene.render.filepath, "use_border": False,
        "use_sequencer": False, "use_compositing": False, "use_multiview": False, "use_stamp": False,
    }
    old_render = {name: getattr(scene.render, name) for name in plain}
    old = {
        "camera": scene.camera,
        "color_mode": scene.render.image_settings.color_mode,
        "media": scene.render.image_settings.media_type,
        "fmt": scene.render.image_settings.file_format,
        "override": view_layer.material_override,
    }
    cell_buf = np.empty(cell_size * cell_size * 4, dtype=np.float32)

    try:
        for name, value in plain.items():
            setattr(scene.render, name, value)
        scene.render.image_settings.media_type = 'IMAGE'        # com a cena em vídeo, PNG nem existe na lista
        scene.render.image_settings.file_format = 'PNG'
        scene.render.image_settings.color_mode = 'RGBA'

        allowed = set(meshes + real_cameras + [cam])
        for ob in scene.objects:
            if ob not in allowed:
                ob.hide_render = True

        if silhouette:
            _shd = scene.display.shading
            old["shading"] = (_shd.light, _shd.color_type, tuple(_shd.single_color), _shd.show_object_outline, _shd.show_xray)
            _shd.light = 'FLAT'
            _shd.color_type = 'SINGLE'
            _shd.single_color = (0.0, 0.0, 0.0)
            _shd.show_object_outline = False
            _shd.show_xray = False

        fixed = _bounds_for_frames(context, scene, meshes, frames) if fixed_framing else None
        with _restore_frame(scene):
            for col, frame in enumerate(frames):
                scene.frame_set(frame)
                lo, hi = fixed if fixed else _evaluated_bounds(context, meshes)
                center = (lo + hi) * 0.5
                size = max((hi - lo).x, (hi - lo).y, (hi - lo).z)
                for row, (view, real_camera) in enumerate(views):
                    if real_camera:
                        scene.camera = real_camera
                    else:
                        scene.camera = cam
                        _camera_for_view(cam, center, size, view)
                    cell_path = os.path.join(temp_dir, f"cell_{col:02d}_{row:02d}.png")
                    scene.render.filepath = cell_path
                    bpy.ops.render.render(write_still=True)
                    result = bpy.data.images.load(cell_path, check_existing=False)
                    if len(result.pixels) != len(cell_buf):
                        actual_len = len(result.pixels)
                        bpy.data.images.remove(result)
                        raise RuntimeError(f"Render com tamanho inesperado: {actual_len}; esperado {len(cell_buf)}")
                    result.pixels.foreach_get(cell_buf)
                    bpy.data.images.remove(result)

                    cell_2d = cell_buf.reshape(cell_size, cell_size, 4)
                    if silhouette:
                        cell_2d[..., :3] = cell_2d[..., 3:] < 0.5
                        cell_2d[..., 3] = 1.0

                    ox, oy = col * cell_size, (len(views) - 1 - row) * cell_size
                    sheet_arr[oy:oy + cell_size, ox:ox + cell_size] = cell_2d
                    lbl_col = (0.1, 0.1, 0.12) if silhouette else (1.0, 1.0, 1.0)
                    np_draw_text(sheet_arr, ox + 8, oy + 8, f"{view[0]} {frame}", lbl_col, 2)
    finally:
        scene.camera = old["camera"]
        for name, value in old_render.items():
            setattr(scene.render, name, value)
        scene.render.image_settings.media_type = old["media"]
        scene.render.image_settings.file_format = old["fmt"]
        scene.render.image_settings.color_mode = old["color_mode"]
        for ob, hidden in hidden_state:
            if ob.name in bpy.data.objects:
                ob.hide_render = hidden
        view_layer.material_override = old["override"]
        if "shading" in old:
            _shd = scene.display.shading
            _shd.light, _shd.color_type, _shd.single_color, _shd.show_object_outline, _shd.show_xray = old["shading"]
        _remove_object_and_data(cam)
        shutil.rmtree(temp_dir, ignore_errors=True)

    # Se a última análise foi desta animação e achou cor animada, adiciona uma tira de cor na base do contact sheet
    try:
        from .analysis import get_last_analysis
        last_an = get_last_analysis()
        playing = arm.animation_data.action.name if arm.animation_data and arm.animation_data.action else ""
        mine = last_an is not None and last_an.armature == arm.name and last_an.action == playing
        cdata = (last_an.color_analysis if mine else {}) or {}
        strip = cdata.get("color_strip_srgb", []) if cdata.get("has_animated_color") else []
        if strip and not silhouette:
            strip_h = 34
            ext = np.empty((height + strip_h, width, 4), dtype=np.float32)
            ext[strip_h:, :, :] = sheet_arr
            ext[:strip_h, :, :3] = 0.06
            ext[:strip_h, :, 3] = 1.0
            n_s = len(strip)
            for i, rgb in enumerate(strip):
                x0 = int(width * (i / float(n_s)))
                x1 = max(x0 + 1, int(width * ((i + 1) / float(n_s))))
                ext[4:strip_h - 4, x0:min(width, x1), :3] = np.clip(rgb[:3], 0.0, 1.0)
            np_draw_text(ext, 8, 8, "COR", (1.0, 1.0, 1.0), 1)
            sheet_arr = ext
            height = height + strip_h
    except Exception:
        pass

    image = bpy.data.images.get("ML_ContactSheet") or bpy.data.images.new("ML_ContactSheet", width, height)
    if image.size[0] != width or image.size[1] != height:
        bpy.data.images.remove(image)
        image = bpy.data.images.new("ML_ContactSheet", width, height)
    image.pixels.foreach_set(sheet_arr.ravel())
    image.update()
    default_name = "motion_lens_silhouette_sheet.png" if silhouette else "motion_lens_contact_sheet.png"
    output_path = output_path or os.path.join(_ensure_output_dir(scene), default_name)
    image.filepath_raw = output_path
    image.file_format = 'PNG'
    image.save()
    return output_path
