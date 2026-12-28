"""Amostrador vetorizado NumPy com cache incremental por intervalo sujo (Dirty-Range Cache)."""
from __future__ import annotations

from contextlib import contextmanager
from dataclasses import dataclass, field
import hashlib
import math
import re
import time
from typing import Any

import bpy
from mathutils import Quaternion, Vector
import numpy as np

from .models import RigMap


_BONE_PATH_RE = re.compile(r'^pose\.bones\["([^"]+)"\]\.(.+)$')


def iter_action_fcurves(action, slot=None):
    """Itera FCurves compatível com Layered Actions do Blender 5.x (filtrando slot quando possível)."""
    if action is None:
        return
    slot_handle = getattr(slot, "handle", None) if slot is not None else None
    yielded = False
    for layer in getattr(action, "layers", ()):
        for strip in getattr(layer, "strips", ()):
            for bag in getattr(strip, "channelbags", ()):
                bag_slot = getattr(bag, "slot", None)
                bag_handle = getattr(bag, "slot_handle", getattr(bag_slot, "handle", None))
                if slot_handle is not None and bag_handle is not None and bag_handle != slot_handle:
                    continue
                for curve in getattr(bag, "fcurves", ()):
                    yielded = True
                    yield curve
    if not yielded and slot_handle not in {s.handle for s in getattr(action, "slots", ())}:
        # Fallback caso o slot não tenha batido ou seja Action legada. Slot desta Action, mas sem curvas, é rig parado
        for layer in getattr(action, "layers", ()):
            for strip in getattr(layer, "strips", ()):
                for bag in getattr(strip, "channelbags", ()):
                    for curve in getattr(bag, "fcurves", ()):
                        yielded = True
                        yield curve
    if not yielded:
        for curve in getattr(action, "fcurves", ()):
            yield curve


@dataclass(slots=True)
class CurveFingerprint:
    key_hash: str
    keyframes_x: np.ndarray        # float32 ordenado
    keyframes_blob: np.ndarray     # (K, 11): co.x, co.y, hl.x, hl.y, hr.x, hr.y, interp, easing, amplitude, period, back
    extrapolation: str = "CONSTANT"
    has_modifiers: bool = False


@dataclass
class SampleBuffer:
    armature_name: str
    action_name: str
    slot_id: str
    rig_signature: str
    frames: np.ndarray                         # (N,) int32
    fps: float
    roles: dict[str, str]                      # role -> bone_name
    positions: dict[str, np.ndarray]           # role -> (N, 3) float64 (head world)
    tails: dict[str, np.ndarray]               # role -> (N, 3) float64 (tail world)
    rotations: dict[str, np.ndarray]           # role -> (N, 4) float64 (world quat w,x,y,z)
    scales: dict[str, np.ndarray]              # role -> (N, 3) float64 (local basis scale)
    local_eulers: dict[str, np.ndarray]        # role -> (N, 3) float64 (radianos)
    raw_euler_fcurves: dict[str, np.ndarray]   # role -> (N, 3) float64 (radianos diretos da FCurve)
    rotation_modes: dict[str, str]
    bone_positions: dict[str, np.ndarray]      # bone_name -> (N, 3) para cadeias extras
    keyed_frames: set[int]
    keyed_frames_by_bone: dict[str, set[int]]
    mesh_min_z: np.ndarray                     # (N,) float64 (nan se sem malha)
    raw_quat_fcurves: dict[str, np.ndarray] = field(default_factory=dict)  # role -> (N, 4) float64
    curve_map: dict[str, CurveFingerprint] = field(default_factory=dict)
    world_hash: str = ""
    mesh_sig: str = ""
    state_sig: str = ""
    cache_stats: dict[str, Any] = field(default_factory=dict)
    _legacy_vecs_cache: Any = field(default=None, repr=False)

    def legacy_vectors(self) -> tuple[
        dict[str, list[Vector]],
        dict[str, list[Quaternion]],
        dict[str, list[Vector]],
        list[float | None],
    ]:
        if self._legacy_vecs_cache is None:
            pos_out = {
                role: [Vector((float(row[0]), float(row[1]), float(row[2]))) for row in arr]
                for role, arr in self.positions.items()
            }
            rot_out = {
                role: [Quaternion((float(row[0]), float(row[1]), float(row[2]), float(row[3]))) for row in arr]
                for role, arr in self.rotations.items()
            }
            scl_out = {
                role: [Vector((float(row[0]), float(row[1]), float(row[2]))) for row in arr]
                for role, arr in self.scales.items()
            }
            mz_out = [None if np.isnan(val) else float(val) for val in self.mesh_min_z]
            self._legacy_vecs_cache = (pos_out, rot_out, scl_out, mz_out)
        return self._legacy_vecs_cache


_SAMPLE_CACHE: dict[tuple[str, str, str, int, int, str], SampleBuffer] = {}
_MAX_CACHE_ENTRIES = 16


def clear_sample_cache() -> None:
    _SAMPLE_CACHE.clear()


def fast_mesh_min_z(meshes: list[Any], depsgraph) -> float:
    """Extração vetorizada em C/NumPy do menor Z global das malhas deformadas."""
    if not meshes:
        return float("nan")
    best = float("inf")
    found = False
    for ob in meshes:
        ev = ob.evaluated_get(depsgraph)
        me = ev.to_mesh()
        try:
            n_verts = len(me.vertices)
            if n_verts == 0:
                continue
            buf = np.empty(n_verts * 3, dtype=np.float32)
            me.vertices.foreach_get("co", buf)
            pts = buf.reshape(n_verts, 3)
            mat = np.asarray(ev.matrix_world, dtype=np.float32)
            z_vals = pts @ mat[2, :3] + mat[2, 3]
            local_min = float(z_vals.min())
            if local_min < best:
                best = local_min
                found = True
        finally:
            ev.to_mesh_clear()
    return best if found else float("nan")


_CHANNELS = {"location": 3, "rotation_euler": 3, "rotation_quaternion": 4, "rotation_axis_angle": 4, "scale": 3}


def _posed(objects) -> dict[tuple[str, str], Any]:
    """Tudo o que se posa à mão: (objeto, "") e (objeto, osso)."""
    out = {}
    for ob in objects:
        out[ob.name, ""] = ob
        out.update({(ob.name, pb.name): pb for pb in (ob.pose.bones if ob.pose else ())})
    return out


def _numbers(holder) -> dict[str, float]:
    """As propriedades numéricas criadas nele, como a chave IK/FK do Rigify."""
    return {key: value for key, value in holder.items() if isinstance(value, (int, float))}


@contextmanager
def _restore_frame(scene):
    """Devolve o quadro e a pose: o que foi ajustado à mão, ainda sem chave, sumiria no frame_set."""
    frame, subframe = scene.frame_current, scene.frame_subframe
    bpy.context.view_layer.update()             # curva ou Action trocada há pouco ainda não chegou à pose
    before = {key: (_numbers(it), [tuple(getattr(it, name)) for name in _CHANNELS]) for key, it in _posed(scene.objects).items()}
    try:
        yield
    finally:
        scene.frame_set(frame, subframe=subframe)
        touched = False
        for key, it in _posed(scene.objects).items():
            numbers, values = before.get(key, ({}, ()))
            for name, value in numbers.items():
                if name in it and it[name] != value:
                    it[name], touched = value, True
                    it.id_data.update_tag()
            for name, value in zip(_CHANNELS, values):
                if tuple(getattr(it, name)) != value:
                    setattr(it, name, value)
                    touched = True
        if touched:
            bpy.context.view_layer.update()


def _settings(owner, path: str = "", moving=()) -> list[Any]:
    """Os valores que o usuário regula em um modificador ou restrição, menos os que uma curva ou driver já move."""
    out = []
    for prop in owner.bl_rna.properties:
        name = prop.identifier
        if prop.type == 'COLLECTION':
            out.append([_settings(item) for item in getattr(owner, name)])
        elif not prop.is_readonly and f"{path}{name}[0]" not in moving:
            value = getattr(owner, name)
            if prop.type == 'POINTER':
                value = getattr(value, "name", None)
            elif getattr(prop, "is_array", False):
                value = np.asarray(value).tolist()
            out.append((name, value))
    return out


def _muted(curve) -> bool:
    return curve.mute or (curve.group is not None and curve.group.mute)


def _state_signature(arm, meshes: list[Any], action, slot) -> str:
    """O que muda a medida sem estar nas chaves: canais sem chave, propriedades, restrições, repouso, modo e lugar das malhas."""
    ad = arm.animation_data
    moving = {f"{c.data_path}[{c.array_index}]" for c in (*iter_action_fcurves(action, slot), *(ad.drivers if ad else ())) if not _muted(c)}
    said: list[Any] = [arm.data.pose_position, arm.mode == 'EDIT', [np.asarray(m.matrix_world).tolist() for m in meshes]]
    if ad:
        said.append((ad.action_blend_type, ad.action_influence, ad.action_extrapolation))
    for name, size in (("matrix_local", 16), ("tail_local", 3)):
        rest = np.empty(len(arm.data.bones) * size, dtype=np.float32)
        arm.data.bones.foreach_get(name, rest)
        said.append(hashlib.blake2b(rest.tobytes(), digest_size=8).hexdigest())
    for (_ob, bone), it in _posed([arm]).items():
        owner = f'pose.bones["{bpy.utils.escape_identifier(bone)}"]' if bone else ""
        path = owner + "." if owner else ""
        said.append([it.rotation_mode, [(k, v) for k, v in _numbers(it).items() if f'{owner}["{bpy.utils.escape_identifier(k)}"][0]' not in moving]])
        said.append([value for name in _CHANNELS for i, value in enumerate(getattr(it, name)) if f"{path}{name}[{i}]" not in moving])
        said += [_settings(c, f'{path}constraints["{bpy.utils.escape_identifier(c.name)}"].', moving) for c in it.constraints]
    return hashlib.blake2b(repr(said).encode("utf-8"), digest_size=8).hexdigest()


def _fingerprint_action(
    action,
    slot,
) -> tuple[
    dict[str, CurveFingerprint],
    set[int],
    dict[str, set[int]],
    dict[tuple[str, int], Any],
    dict[tuple[str, int], Any],
]:
    curve_map: dict[str, CurveFingerprint] = {}
    keyed_all: set[int] = set()
    keyed_by_bone: dict[str, set[int]] = {}
    euler_fcurves: dict[tuple[str, int], Any] = {}
    quat_fcurves: dict[tuple[str, int], Any] = {}

    if action is None:
        return curve_map, keyed_all, keyed_by_bone, euler_fcurves, quat_fcurves

    for fc in iter_action_fcurves(action, slot):
        data_path = getattr(fc, "data_path", "")
        array_index = int(getattr(fc, "array_index", 0))
        curve_id = f"{data_path}[{array_index}]"
        extrap = str(getattr(fc, "extrapolation", "CONSTANT"))
        mods = getattr(fc, "modifiers", ())
        has_mods = len(mods) > 0
        n_kp = len(fc.keyframe_points)
        if n_kp == 0:
            curve_map[curve_id] = CurveFingerprint(
                key_hash=f"empty:{extrap}:{_muted(fc)}:{[_settings(m) for m in mods]}",
                keyframes_x=np.empty(0, dtype=np.float32),
                keyframes_blob=np.empty((0, 11), dtype=np.float32),
                extrapolation=extrap,
                has_modifiers=has_mods,
            )
            continue

        co = np.empty(n_kp * 2, dtype=np.float32)
        hl = np.empty(n_kp * 2, dtype=np.float32)
        hr = np.empty(n_kp * 2, dtype=np.float32)
        interp = np.empty(n_kp, dtype=np.int32)
        easing = np.empty(n_kp, dtype=np.int32)
        fc.keyframe_points.foreach_get("co", co)
        fc.keyframe_points.foreach_get("handle_left", hl)
        fc.keyframe_points.foreach_get("handle_right", hr)
        fc.keyframe_points.foreach_get("interpolation", interp)
        fc.keyframe_points.foreach_get("easing", easing)
        elastic = []
        for name in ("amplitude", "period", "back"):
            elastic.append(np.empty(n_kp, dtype=np.float32))
            fc.keyframe_points.foreach_get(name, elastic[-1])

        blob = np.column_stack((
            co.reshape(n_kp, 2),
            hl.reshape(n_kp, 2),
            hr.reshape(n_kp, 2),
            interp.astype(np.float32),
            easing.astype(np.float32),
            *elastic,
        ))
        h = hashlib.blake2b(digest_size=8)
        h.update(blob.tobytes())
        h.update(f"{extrap}:{_muted(fc)}:{[_settings(m) for m in mods]}".encode("utf-8"))
        xs = blob[:, 0].copy()
        curve_map[curve_id] = CurveFingerprint(
            key_hash=h.hexdigest(),
            keyframes_x=xs,
            keyframes_blob=blob,
            extrapolation=extrap,
            has_modifiers=has_mods,
        )

        rounded = {int(round(float(x))) for x in xs}
        keyed_all.update(rounded)
        m = _BONE_PATH_RE.match(data_path)
        if m:
            bname, prop = m.group(1), m.group(2)
            keyed_by_bone.setdefault(bname, set()).update(rounded)
            if prop == "rotation_euler" and 0 <= array_index < 3:
                euler_fcurves[(bname, array_index)] = fc
            elif prop == "rotation_quaternion" and 0 <= array_index < 4:
                quat_fcurves[(bname, array_index)] = fc

    return curve_map, keyed_all, keyed_by_bone, euler_fcurves, quat_fcurves


def _has_temporal_simulation(arm, meshes: list[Any]) -> bool:
    """Se houver simulação física dependente de histórico, desativa atualização parcial de fatia."""
    sim_types = {"CLOTH", "SOFT_BODY", "DYNAMIC_PAINT", "FLUID"}
    for ob in [arm] + list(meshes):
        if getattr(ob, "rigid_body", None) is not None:
            return True
        for mod in getattr(ob, "modifiers", ()):
            if mod.type in sim_types:
                return True
    return False


def _driven_from_outside(arm, meshes: list[Any]) -> bool:
    """Algo que não é a Action do rig mexe nele ou na malha: pai, faixa NLA, restrição ou driver que olham para outro objeto?

    O cache só confere as curvas da Action. O IK e os drivers do próprio rig saem dela, e não o invalidam."""
    if any(m.parent not in (None, arm) or m.constraints or m.animation_data for m in meshes):
        return True
    ad = arm.animation_data
    if arm.parent is not None or (ad is not None and ad.use_nla and len(ad.nla_tracks) > 0):
        return True
    own = {None, arm, arm.data}
    if ad is not None and any(t.id not in own for d in ad.drivers for var in d.driver.variables for t in var.targets):
        return True
    for owner in (arm, *arm.pose.bones):
        for rule in owner.constraints:
            goals = [rule, *getattr(rule, "targets", ())] if not rule.mute else []
            if any(getattr(g, name, None) not in own for g in goals for name in ("target", "pole_target")):
                return True
    return False


def action_span(action, slot) -> tuple[float, float]:
    """Quadros da Action para este rig: o intervalo marcado nela ou o das curvas do slot dele, sem as dos outros slots."""
    # Curva sem chaves diz que vai de 0 a 0, e puxaria o começo para o quadro 0
    curves = [] if action.use_frame_range else [fc.range() for fc in iter_action_fcurves(action, slot) if len(fc.keyframe_points)]
    if not curves:
        return tuple(action.frame_range)
    return min(r[0] for r in curves), max(r[1] for r in curves)


def scene_span(anim_data) -> list[float]:
    """O intervalo da Action ativa em quadros da cena: na faixa NLA em edição, as chaves estão no tempo da faixa."""
    span = action_span(anim_data.action, anim_data.action_slot)
    return sorted(map(anim_data.nla_tweak_strip_time_to_scene, span)) if anim_data.use_tweak_mode else list(span)


def _compute_dirty_frame_window(
    old_curves: dict[str, CurveFingerprint],
    new_curves: dict[str, CurveFingerprint],
    frame_start: int,
    frame_end: int,
) -> tuple[int, int] | None:
    """Retorna None se nada mudou, ou (dirty_start, dirty_end) cobrindo apenas o intervalo afetado."""
    all_ids = set(old_curves) | set(new_curves)
    dirty_lo = frame_end + 1
    dirty_hi = frame_start - 1
    any_diff = False

    for cid in all_ids:
        old_fp = old_curves.get(cid)
        new_fp = new_curves.get(cid)
        if old_fp is not None and new_fp is not None and old_fp.key_hash == new_fp.key_hash:
            continue
        any_diff = True
        if (
            old_fp is None
            or new_fp is None
            or len(old_fp.keyframes_blob) == 0
            or len(new_fp.keyframes_blob) == 0
            or old_fp.has_modifiers
            or new_fp.has_modifiers
            or old_fp.extrapolation != new_fp.extrapolation
        ):
            return (frame_start, frame_end)

        # Compara segmentos cúbicos [k -> k+1]: depende de (co[k], hr[k], interp[k] em diante, hl[k+1], co[k+1])
        old_b, new_b = old_fp.keyframes_blob, new_fp.keyframes_blob
        if len(old_b) != len(new_b) or not np.allclose(old_b[:, 0], new_b[:, 0], atol=1e-5):
            # Inserção/remoção ou mudança de X das chaves: encontra prefixo/sufixo pela linha inteira, com as alças
            n_common = min(len(old_b), len(new_b))
            prefix = 0
            while prefix < n_common and np.array_equal(old_b[prefix], new_b[prefix]):
                prefix += 1
            suffix = 0
            while suffix < n_common - prefix and np.array_equal(old_b[len(old_b) - 1 - suffix], new_b[len(new_b) - 1 - suffix]):
                suffix += 1
            lo = max(frame_start, int(math.floor(min(float(old_b[prefix - 2, 0]), float(new_b[prefix - 2, 0]))))) if prefix >= 2 else frame_start
            hi = min(frame_end, int(math.ceil(max(float(old_b[len(old_b) - 1 - (suffix - 2), 0]), float(new_b[len(new_b) - 1 - (suffix - 2), 0]))))) if suffix >= 2 else frame_end
        else:
            if len(old_b) == 1:
                if np.allclose(old_b[0], new_b[0], atol=1e-6):
                    continue
                return (frame_start, frame_end)
            leaving = [0, 1, *range(4, old_b.shape[1])]
            seg_old = np.hstack((old_b[:-1, leaving], old_b[1:, [2, 3, 0, 1]]))
            seg_new = np.hstack((new_b[:-1, leaving], new_b[1:, [2, 3, 0, 1]]))
            seg_diff = np.max(np.abs(seg_old - seg_new), axis=1) > 1e-6
            diff_idxs = np.where(seg_diff)[0]
            if diff_idxs.size == 0:
                # Verifica handles externos das chaves de borda caso extrapolação seja LINEAR
                if old_fp.extrapolation == "LINEAR" and not np.allclose(old_b[[0, -1]], new_b[[0, -1]], atol=1e-6):
                    return (frame_start, frame_end)
                continue
            first_seg = int(diff_idxs[0])
            last_seg = int(diff_idxs[-1])
            lo = max(frame_start, int(math.floor(float(new_b[first_seg, 0]))))
            hi = min(frame_end, int(math.ceil(float(new_b[last_seg + 1, 0]))))
            # Se a primeira ou última chave mudou de valor/handle externo, a extrapolação afeta até a borda da ação
            if first_seg == 0 and not np.allclose(old_b[0, :4], new_b[0, :4], atol=1e-6):
                lo = frame_start
            if last_seg == (len(new_b) - 2) and not np.allclose(old_b[-1, [0, 1, 4, 5]], new_b[-1, [0, 1, 4, 5]], atol=1e-6):
                hi = frame_end

        dirty_lo = min(dirty_lo, lo)
        dirty_hi = max(dirty_hi, hi)
        if dirty_lo <= frame_start and dirty_hi >= frame_end:
            return (frame_start, frame_end)

    if not any_diff or dirty_lo > dirty_hi:
        return None
    return (max(frame_start, dirty_lo), min(frame_end, dirty_hi))


def sample_motion(
    context,
    arm,
    rig_map: RigMap,
    meshes: list[Any],
    frames: list[int] | None = None,
    use_cache: bool = True,
) -> SampleBuffer:
    """Amostra pose e malhas usando NumPy e cache incremental de intervalo sujo.

    `use_cache` decide se o cache é lido; a medida nova entra nele de todo jeito, para o Auto-Live partir dela."""
    t0 = time.perf_counter()
    scene = context.scene
    anim_data = arm.animation_data
    action = anim_data.action if anim_data else None
    slot = getattr(anim_data, "action_slot", None) if anim_data else None
    tweaking = anim_data is not None and anim_data.use_tweak_mode       # editando uma faixa NLA, as chaves estão no tempo dela
    strip_time = anim_data.nla_tweak_strip_time_to_scene if tweaking else None

    if frames is None:
        if action is not None:
            f0, f1 = (int(round(x)) for x in scene_span(anim_data))
            frames = list(range(f0, f1 + 1))
        else:
            frames = list(range(scene.frame_start, scene.frame_end + 1))
    if len(frames) < 2:
        raise RuntimeError("O intervalo precisa ter pelo menos 2 frames")

    frame_arr = np.asarray(frames, dtype=np.int32)
    fps = float(scene.render.fps) / max(float(scene.render.fps_base), 1e-8)
    action_name = action.name if action else "__no_action__"
    slot_id = str(getattr(slot, "identifier", "")) if slot else ""
    rig_sig = rig_map.signature()
    world_mat = np.asarray(arm.matrix_world, dtype=np.float32)
    world_hash = hashlib.blake2b(world_mat.tobytes(), digest_size=6).hexdigest()
    mesh_sig = "|".join(f"{m.name}:{len(m.data.vertices)}" for m in meshes if getattr(m, "data", None))

    curve_map, keyed_all, keyed_by_bone, euler_fcurves, quat_fcurves = _fingerprint_action(action, slot)
    if tweaking:
        keyed_all = {round(strip_time(f)) for f in keyed_all}
        keyed_by_bone = {bone: {round(strip_time(f)) for f in keys} for bone, keys in keyed_by_bone.items()}

    is_contiguous = bool(len(frames) == (frames[-1] - frames[0] + 1) and np.all(np.diff(frame_arr) == 1))
    cache_key = (arm.name, action_name, slot_id, int(frames[0]), int(frames[-1]), rig_sig)
    cacheable = is_contiguous and action is not None and not _driven_from_outside(arm, meshes)
    state_sig = _state_signature(arm, meshes, action, slot) if cacheable else ""
    cached = _SAMPLE_CACHE.get(cache_key) if use_cache and cacheable else None

    roles = rig_map.legacy_roles_dict()
    # O osso medido é o que a malha segue; o que se anima (curvas, escala, modo de rotação) está no controle dele
    controls = {role: rig_map.control_for(role) for role in roles}
    for role, bname in roles.items():
        if controls[role] in keyed_by_bone:
            keyed_by_bone.setdefault(bname, keyed_by_bone[controls[role]])
    chain_bones = sorted({b for seq in rig_map.chains.values() for b in seq if b in arm.pose.bones})
    all_tracked_bones = sorted(set(roles.values()) | set(chain_bones))

    dirty_indices: range
    cache_mode = "cold"

    if (
        cached is not None
        and cached.world_hash == world_hash
        and cached.mesh_sig == mesh_sig
        and cached.state_sig == state_sig
        and cached.fps == fps
        and len(cached.frames) == len(frame_arr)
    ):
        dirty_win = _compute_dirty_frame_window(cached.curve_map, curve_map, int(frames[0]), int(frames[-1]))
        if dirty_win is None:
            elapsed_ms = (time.perf_counter() - t0) * 1000.0
            cached.cache_stats = {
                "mode": "hit",
                "sampled_frames": 0,
                "total_frames": len(frames),
                "elapsed_ms": round(elapsed_ms, 3),
            }
            return cached
        if not _has_temporal_simulation(arm, meshes):
            idx0 = dirty_win[0] - int(frames[0])
            idx1 = dirty_win[1] - int(frames[0])
            if (idx1 - idx0 + 1) < len(frames):
                cache_mode = "incremental"
                dirty_indices = range(idx0, idx1 + 1)
            else:
                dirty_indices = range(0, len(frames))
        else:
            dirty_indices = range(0, len(frames))
    else:
        dirty_indices = range(0, len(frames))

    n = len(frames)
    if cache_mode == "incremental" and cached is not None:
        positions = {r: arr.copy() for r, arr in cached.positions.items()}
        tails = {r: arr.copy() for r, arr in cached.tails.items()}
        rotations = {r: arr.copy() for r, arr in cached.rotations.items()}
        scales = {r: arr.copy() for r, arr in cached.scales.items()}
        local_eulers = {r: arr.copy() for r, arr in cached.local_eulers.items()}
        raw_eulers = {r: arr.copy() for r, arr in cached.raw_euler_fcurves.items()}
        raw_quats = {r: arr.copy() for r, arr in cached.raw_quat_fcurves.items()}
        bone_positions = {b: arr.copy() for b, arr in cached.bone_positions.items()}
        mesh_min_z = cached.mesh_min_z.copy()
        rotation_modes = dict(cached.rotation_modes)
    else:
        positions = {r: np.zeros((n, 3), dtype=np.float64) for r in roles}
        tails = {r: np.zeros((n, 3), dtype=np.float64) for r in roles}
        rotations = {r: np.zeros((n, 4), dtype=np.float64) for r in roles}
        scales = {r: np.ones((n, 3), dtype=np.float64) for r in roles}
        local_eulers = {r: np.zeros((n, 3), dtype=np.float64) for r in roles}
        raw_eulers = {}
        raw_quats = {}
        bone_positions = {b: np.zeros((n, 3), dtype=np.float64) for b in all_tracked_bones}
        mesh_min_z = np.full(n, np.nan, dtype=np.float64)
        rotation_modes = {r: arm.pose.bones[b].rotation_mode for r, b in controls.items()}

    # Avalia FCurves brutas de rotation_euler e rotation_quaternion diretamente (captura flips antes da matriz)
    for role, bname in controls.items():
        axes = [euler_fcurves.get((bname, ax)) for ax in range(3)]
        if any(fc is not None for fc in axes):
            arr = raw_eulers.get(role)
            if arr is None:
                arr = np.zeros((n, 3), dtype=np.float64)
                raw_eulers[role] = arr
            for idx in dirty_indices:
                f = strip_time(frames[idx], invert=True) if tweaking else float(frames[idx])
                for ax, fc in enumerate(axes):
                    arr[idx, ax] = float(fc.evaluate(f)) if fc is not None else 0.0
        elif role in raw_eulers and cache_mode == "incremental":
            del raw_eulers[role]

        q_axes = [quat_fcurves.get((bname, ax)) for ax in range(4)]
        if any(fc is not None for fc in q_axes):
            q_arr = raw_quats.get(role)
            if q_arr is None:
                q_arr = np.zeros((n, 4), dtype=np.float64)
                q_arr[:, 0] = 1.0
                raw_quats[role] = q_arr
            defaults = (1.0, 0.0, 0.0, 0.0)
            for idx in dirty_indices:
                f = strip_time(frames[idx], invert=True) if tweaking else float(frames[idx])
                for ax, fc in enumerate(q_axes):
                    q_arr[idx, ax] = float(fc.evaluate(f)) if fc is not None else defaults[ax]
        elif role in raw_quats and cache_mode == "incremental":
            del raw_quats[role]

    with _restore_frame(scene):
        for idx in dirty_indices:
            scene.frame_set(int(frames[idx]))
            depsgraph = context.evaluated_depsgraph_get()
            ev_arm = arm.evaluated_get(depsgraph)
            mw = ev_arm.matrix_world
            world_q = mw.to_quaternion()

            for bname in all_tracked_bones:
                pb = ev_arm.pose.bones[bname]
                head_w = mw @ pb.head
                bone_positions[bname][idx] = (head_w.x, head_w.y, head_w.z)

            for role, bname in roles.items():
                pb = ev_arm.pose.bones[bname]
                tail_w = mw @ pb.tail
                positions[role][idx] = bone_positions[bname][idx]
                tails[role][idx] = (tail_w.x, tail_w.y, tail_w.z)
                q = (world_q @ pb.matrix.to_quaternion()).normalized()
                rotations[role][idx] = (q.w, q.x, q.y, q.z)
                pb = ev_arm.pose.bones[controls[role]]
                sc = pb.matrix_basis.to_scale()
                scales[role][idx] = (sc.x, sc.y, sc.z)
                order = pb.rotation_mode if pb.rotation_mode not in ("QUATERNION", "AXIS_ANGLE") else "XYZ"
                eul = pb.matrix_basis.to_euler(order)
                local_eulers[role][idx] = (eul.x, eul.y, eul.z)
                rotation_modes[role] = pb.rotation_mode

            mesh_min_z[idx] = fast_mesh_min_z(meshes, depsgraph)

    elapsed_ms = (time.perf_counter() - t0) * 1000.0
    buf = SampleBuffer(
        armature_name=arm.name,
        action_name=action_name,
        slot_id=slot_id,
        rig_signature=rig_sig,
        frames=frame_arr,
        fps=fps,
        roles=roles,
        positions=positions,
        tails=tails,
        rotations=rotations,
        scales=scales,
        local_eulers=local_eulers,
        raw_euler_fcurves=raw_eulers,
        raw_quat_fcurves=raw_quats,
        rotation_modes=rotation_modes,
        bone_positions=bone_positions,
        keyed_frames=keyed_all,
        keyed_frames_by_bone=keyed_by_bone,
        mesh_min_z=mesh_min_z,
        curve_map=curve_map,
        world_hash=world_hash,
        mesh_sig=mesh_sig,
        state_sig=state_sig,
        cache_stats={
            "mode": cache_mode,
            "sampled_frames": len(dirty_indices),
            "total_frames": n,
            "elapsed_ms": round(elapsed_ms, 3),
        },
    )

    if cacheable:
        if len(_SAMPLE_CACHE) >= _MAX_CACHE_ENTRIES and cache_key not in _SAMPLE_CACHE:
            oldest_key = next(iter(_SAMPLE_CACHE))
            del _SAMPLE_CACHE[oldest_key]
        _SAMPLE_CACHE[cache_key] = buf

    return buf


# --- Hook opcional de Live Auto-Update com Debounce ---
_LIVE_PENDING = False
_LIVE_CALLBACKS: list[Any] = []


def add_live_callback(fn) -> None:
    if fn not in _LIVE_CALLBACKS:
        _LIVE_CALLBACKS.append(fn)


def remove_live_callback(fn) -> None:
    if fn in _LIVE_CALLBACKS:
        _LIVE_CALLBACKS.remove(fn)


def _run_debounced_live_update():
    """Só libera o próximo aviso no fim: repor a pose avisa de novo, e o Auto-Live responderia a si mesmo sem parar."""
    global _LIVE_PENDING
    try:
        ctx = bpy.context
        if ctx is None or ctx.scene is None or not getattr(ctx.scene, "motion_lens_live_auto", False):
            return None
        for cb in list(_LIVE_CALLBACKS):
            cb(ctx)
    except Exception:
        pass
    finally:
        _LIVE_PENDING = False
    return None


@bpy.app.handlers.persistent
def _on_depsgraph_update(scene, depsgraph=None):
    global _LIVE_PENDING
    if _LIVE_PENDING or scene is None or not getattr(scene, "motion_lens_live_auto", False):
        return
    if depsgraph is not None:
        has_anim_edit = False
        for upd in getattr(depsgraph, "updates", ()):
            uid = getattr(upd, "id", None)
            if isinstance(uid, (bpy.types.Action, bpy.types.Object, bpy.types.Armature)):
                has_anim_edit = True
                break
        if not has_anim_edit:
            return
    _LIVE_PENDING = True
    try:
        bpy.app.timers.register(_run_debounced_live_update, first_interval=0.15)
    except Exception:
        _LIVE_PENDING = False


def register_live_sampler_handler() -> None:
    if _on_depsgraph_update not in bpy.app.handlers.depsgraph_update_post:
        bpy.app.handlers.depsgraph_update_post.append(_on_depsgraph_update)


def unregister_live_sampler_handler() -> None:
    global _LIVE_PENDING
    _LIVE_PENDING = False
    if _on_depsgraph_update in bpy.app.handlers.depsgraph_update_post:
        bpy.app.handlers.depsgraph_update_post.remove(_on_depsgraph_update)
    try:
        if bpy.app.timers.is_registered(_run_debounced_live_update):
            bpy.app.timers.unregister(_run_debounced_live_update)
    except Exception:
        pass
