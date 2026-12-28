"""Monta no Blender uma gravação de gesto + voo: carta, trilha do dedo, câmera do jogo e slots.

A matriz gravada pode ter cisalhamento, que um objeto sozinho não guarda. Ela é dividida em dois objetos:
o EMPTY pai leva posição, rotação U e escala S; a carta, filha dele, leva a rotação V' e o esticão do corpo.
U . S . V' . corpo reproduz a matriz original. Só a pose no mundo muda de Y para cima (Godot) para Z para cima:
os eixos da própria carta (X largura, Y altura, Z normal) continuam os mesmos.
"""
from __future__ import annotations

from dataclasses import replace
import json
import math
from types import SimpleNamespace
from typing import Any

import bpy
import numpy as np

from .prop_bridge import throw_track
from .throw.blender_io import _card_mesh as _hull_mesh, _matrix
from .trajectory import GODOT_TO_BLENDER, MotionTrack, REFERENCE_FPS, align_quats, card_points, grid, resample, to_quats


ROOT_COLLECTION = "ML_Gesto"
RELEASE_NAME = "SOLTOU"


def to_blender_space(track: MotionTrack) -> MotionTrack:
    """A trilha com o mundo de Z para cima. Uma que já veio assim volta igual."""
    if track.z_up:
        return track
    c = GODOT_TO_BLENDER
    pos, extra = track.pos @ c.T, dict(track.extra)
    if extra.get("amostras", {}).get("pos") is track.pos:       # o que veio por quadro continua valendo: só o mundo virou
        extra["amostras"] = {**extra["amostras"], "pos": pos}
    goal = extra.get("pose_final")
    if goal:
        extra["pose_final"] = {**goal, **({"pos": (c @ np.asarray(goal["pos"], dtype=np.float64)).tolist()} if goal.get("pos") else {}),
                               **({"base": (np.asarray(goal["base"], dtype=np.float64).reshape(3, 3) @ c.T).ravel().tolist()} if goal.get("base") else {})}
    return replace(track, pos=pos, matrix=np.einsum("ij,njk->nik", c, track.matrix), extra=extra,
                   target={**track.target, "eixo_vertical": "Z"}, camera=track.camera.transformed(c) if track.camera else None)


def split_shear(matrix: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """M = U . diag(s) . V' com U e V rotações próprias e o mais parecidas possível de um quadro para o outro."""
    n = len(matrix)
    us, ss, vs = np.empty((n, 3, 3)), np.empty((n, 3)), np.empty((n, 3, 3))
    last = np.eye(3)
    orders = ((0, 1, 2), (0, 2, 1), (1, 0, 2), (1, 2, 0), (2, 0, 1), (2, 1, 0))
    for i, m in enumerate(matrix):
        u, s, vt = np.linalg.svd(m)
        if np.linalg.det(m) <= 0.0:
            raise ValueError("Matriz espelhada ou achatada: nao da para montar a carta")
        if s[0] - s[2] < 1e-7 * s[0]:           # escala igual nos três eixos: qualquer V serve, fica o anterior
            v = last
        else:
            v = vt.T
            pick = max(orders, key=lambda o: float(np.abs(np.sum(v[:, o] * last, axis=0)).sum()))
            v, s = v[:, pick], s[list(pick)]
            v = v * np.where(np.sum(v * last, axis=0) < 0.0, -1.0, 1.0)
            if np.linalg.det(v) < 0.0:
                worst = int(np.argmin(np.abs(np.sum(v * last, axis=0))))
                v[:, worst] *= -1.0
        us[i], ss[i], vs[i] = m @ v / s, s, v
        last = v
    return us, ss, vs


def _write_curves(owner, action_name: str, frames: np.ndarray, channels: dict[str, np.ndarray]) -> Any:
    action = bpy.data.actions.new(action_name)
    owner.animation_data_create().action = action
    for path, values in channels.items():
        values = np.atleast_2d(np.asarray(values, dtype=np.float64).T).T
        for index in range(values.shape[1]):
            curve = action.fcurve_ensure_for_datablock(owner, path, index=index)
            curve.keyframe_points.add(len(frames))
            curve.keyframe_points.foreach_set("co", np.column_stack((frames, values[:, index])).ravel())
            curve.keyframe_points.foreach_set("interpolation", np.full(len(frames), 1, dtype=np.int32))  # LINEAR
            curve.update()
    return action


def _card_mesh(size: tuple[float, float], rows: int = 13):
    w, h = size
    ys = np.linspace(-0.5, 0.5, rows)
    verts = [(x * w, y * h, 0.0) for y in ys for x in (-0.5, 0.5)]
    faces = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(rows - 1)]
    mesh = bpy.data.meshes.new("ML_Carta")
    mesh.from_pydata(verts, [], faces)
    layer = mesh.uv_layers.new(name="UV")
    for loop in mesh.loops:
        x, y, _z = verts[loop.vertex_index]
        layer.data[loop.index].uv = (x / w + 0.5, y / h + 0.5)
    mesh.update()
    return mesh


def _collection(name: str, parent):
    coll = bpy.data.collections.new(name)
    parent.children.link(coll)
    return coll


def _line_object(name: str, points: np.ndarray, coll, closed: bool = False):
    mesh = bpy.data.meshes.new(name)
    n = len(points)
    mesh.from_pydata([tuple(p) for p in points], [(i, i + 1) for i in range(n - 1)] + ([(n - 1, 0)] if closed else []), [])
    obj = bpy.data.objects.new(name, mesh)
    coll.objects.link(obj)
    return obj


def _on_frames(track: MotionTrack, fps: float) -> bool:
    """Cada amostra cai em um quadro inteiro, contando do instante de soltar, sem faltar nenhum?"""
    at = (track.t - (track.release_time if track.release is not None else float(track.t[0]))) * fps
    return bool(np.all(np.diff(np.round(at)) == 1.0) and np.abs(at - np.round(at)).max() < 0.05)


def import_gesture(context, tracks: dict[str, MotionTrack], fps: float | None = None, scene_name: str = "ML_Gesto") -> dict[str, Any]:
    """Cria uma cena nova com todas as gravações alinhadas no mesmo quadro de soltar. Não mexe nas cenas existentes.

    Sem `fps`, a cena tem a taxa das gravações. Quando elas não têm uma só, vale 60, e cada carta ganha uma chave por quadro.
    """
    if not tracks:
        raise ValueError("Nenhuma gravacao para importar")
    items = {name: to_blender_space(track) for name, track in tracks.items()}
    notes = [f"{name}: a camera anda nesta gravacao e ficou de fora; import-gesture ARQUIVO, sem --json, a traz"
             for name, track in items.items() if (track.extra.get("amostras") or {}).get("camera") is not None]
    if fps is None:
        fps = float(np.median([(len(track.t) - 1) / track.duration for track in items.values()]))
        fps = float(round(fps)) if abs(fps - round(fps)) < 3e-4 * fps else fps          # tempos arredondados no arquivo
        fps = fps if all(_on_frames(track, fps) for track in items.values()) else REFERENCE_FPS
    if not all(_on_frames(track, fps) for track in items.values()):
        # Entre duas chaves o eixo e a carta giram cada um por si, e a soma sairia do caminho: cada quadro da cena tem a chave dele
        items = {name: resample(track, grid(track, fps)) for name, track in items.items()}
        notes.append(f"Gravacoes de taxas diferentes, ou com quadros de duracao desigual: na cena elas foram reamostradas a {fps:.0f} por segundo, e a "
                     "nota de uma gravada mais devagar muda. Para medir, use prop-audit --json ou import-gesture ARQUIVO")
    parts = {}
    for name, track in items.items():       # tudo é conferido antes de criar qualquer coisa no arquivo
        try:
            parts[name] = split_shear(track.matrix)
        except ValueError as error:
            raise ValueError(f"Gravacao '{name}': {error}") from error
    lead = max(0.0 if track.release_time is None else track.release_time - float(track.t[0]) for track in items.values())
    release_frame = 1 + int(math.ceil(lead * fps - 1e-6))
    scene = bpy.data.scenes.new(scene_name)
    scene.render.fps = max(1, round(fps))
    scene.render.fps_base = scene.render.fps / fps
    root = _collection(ROOT_COLLECTION, scene.collection)
    has_release = any(track.release is not None for track in items.values())
    if has_release:
        scene.timeline_markers.new(RELEASE_NAME, frame=release_frame)
    last = release_frame + 1
    cards: dict[str, str] = {}
    slots: list[np.ndarray] = []

    for name, track in items.items():
        origin = track.release_time if track.release is not None else float(track.t[0])
        frames = release_frame + np.round((track.t - origin) * fps)
        last = max(last, int(math.ceil(frames[-1])))
        coll = _collection(name, root)
        u, s, v = parts[name]
        frame_obj = bpy.data.objects.new(f"{name}_Pose", None)
        frame_obj.empty_display_size = 0.2
        frame_obj.rotation_mode = 'QUATERNION'
        coll.objects.link(frame_obj)
        _write_curves(frame_obj, f"{name}_Pose", frames, {
            "location": track.pos, "rotation_quaternion": align_quats(to_quats(u)), "scale": s})

        piece, goal = track.extra.get("objeto") or {}, track.extra.get("pose_final") or {}
        contour = np.asarray(piece["contorno"], dtype=np.float64).reshape(-1, 3) if piece.get("contorno") else None
        card = bpy.data.objects.new(name, _hull_mesh(name, SimpleNamespace(outline=contour)) if contour is not None else _card_mesh(track.size))
        coll.objects.link(card)
        card.parent = frame_obj
        card.rotation_mode = 'QUATERNION'
        card["ml_take"] = name
        card["ml_size"] = [float(x) for x in track.size]
        # O que a nota lê da cena, com os nomes de `throw.blender_io`: sem isto ela mediria a malha, já esticada e curvada
        card["ml_medidas"], card["ml_corpo"] = [float(x) for x in track.size], 1
        if contour is not None:
            card["ml_contorno"] = contour.ravel().tolist()
        if piece.get("modo", "plano") != "plano":
            card["ml_modo"] = piece["modo"]
        if goal.get("pos") and goal.get("base"):
            slot = bpy.data.objects.new(f"{name}_Slot", None)
            slot.empty_display_size = 0.2
            slot.matrix_world = _matrix(np.asarray(goal["base"], dtype=np.float64).reshape(3, 3).T, goal["pos"])
            coll.objects.link(slot)
            card["ml_slot"] = slot.name
        seen = throw_track(track)
        card["ml_meta"] = json.dumps({k: v for k, v in seen.meta.items() if k not in ("notas", "alvo", "quadro_inicial")}, ensure_ascii=False)
        if seen.trails is not None:
            card["ml_rastro"] = json.dumps(seen.trails)
        channels = {
            "rotation_quaternion": align_quats(to_quats(np.transpose(v, (0, 2, 1)))),
            "scale": np.column_stack((track.body, np.ones(len(track.t)))),
        }
        if track.bend is not None:
            card["bend"] = 0.0
            channels['["bend"]'] = track.bend[:, None]
        _write_curves(card, name, frames, channels)
        if track.bend is not None:
            card.shape_key_add(name="Plana", from_mix=False)
            bent = card.shape_key_add(name="Curvatura", from_mix=False)
            for point, vert in zip(bent.data, card.data.vertices):
                point.co = (vert.co.x, vert.co.y, (vert.co.y / (track.size[1] * 0.5)) ** 2 - 0.33)
            bent.slider_min, bent.slider_max = -2.0, 2.0
            driver = bent.driver_add("value").driver
            driver.type = 'SUM'
            var = driver.variables.new()
            var.targets[0].id = card
            var.targets[0].data_path = '["bend"]'
        cards[name] = card.name

        if track.finger is not None and track.camera is not None:
            depth = track.camera.depth(track.pos)
            touch = np.array([track.camera.unproject(p, float(d)) for p, d in zip(track.finger, depth)])
            finger = bpy.data.objects.new(f"{name}_Dedo", None)
            finger.empty_display_type = 'SPHERE'
            finger.empty_display_size = 0.06
            coll.objects.link(finger)
            card["ml_dedo"] = finger.name
            _write_curves(finger, f"{name}_Dedo", frames, {"location": touch})
            end = (track.release or 0) + 1
            if end > 1:
                _line_object(f"{name}_Trilha_Dedo", touch[:end], coll)

        flat = replace(track, body=np.ones_like(track.body), bend=None)
        final = card_points(flat, 2, 2)[-1]
        outline = final[[0, 0, 1, 1], [0, 1, 1, 0]]
        if not any(np.linalg.norm(outline.mean(0) - other.mean(0)) < 0.25 * track.size[0] for other in slots):
            slots.append(outline)
            _line_object(f"ML_Slot_{len(slots) - 1}", outline, root, closed=True)

    camera = next((track.camera for track in items.values() if track.camera), None)
    if camera is not None:
        data = bpy.data.cameras.new("ML_Camera_Jogo")
        data.sensor_fit = 'HORIZONTAL'
        data.lens = data.sensor_width * 0.5 / camera.half_x
        size = camera.size
        center = camera.center or (size[0] * 0.5, size[1] * 0.5)
        data.shift_x = (size[0] * 0.5 - center[0]) / size[0]
        data.shift_y = (center[1] - size[1] * 0.5) / size[0]
        data.clip_start, data.clip_end = 0.05, 200.0
        obj = bpy.data.objects.new("ML_Camera_Jogo", data)
        obj.matrix_world = _matrix(camera.basis, camera.origin)
        root.objects.link(obj)
        scene.camera = obj
        scene.render.resolution_x, scene.render.resolution_y = int(size[0]), int(size[1])
        scene.render.resolution_percentage = 100
    scene.frame_start, scene.frame_end = 1, last
    scene.frame_set(1)
    return {"scene": scene.name, "cards": cards, "release_frame": release_frame if has_release else None,
            "fps": fps, "slots": len(slots), "camera": camera is not None, "notes": notes}
