"""Gerenciamento não destrutivo de camadas NLA (Blender 5.x Layered Actions) para edição AI-first."""
from __future__ import annotations

import math
import re
from typing import Any

import bpy

from .fixes.action_utils import assign_action_with_slot, unique_action_name
from .sampler import _restore_frame, action_span, iter_action_fcurves


LAYER_PREFIX = "ML_Layer_"
BASE_TRACK_NAME = "ML_Base"
VALID_BLEND_TYPES = frozenset({"REPLACE", "COMBINE", "ADD", "SUBTRACT", "MULTIPLY"})

_POSE_BONE_RE = re.compile(r'^pose\.bones\["([^"]+)"\]\.')
_OBJ_TRANSFORM_PATHS = frozenset({
    "location",
    "rotation_quaternion",
    "rotation_euler",
    "rotation_axis_angle",
    "scale",
})


def _require_obj(obj) -> Any:
    if obj is None:
        raise RuntimeError("Nenhum objeto valido informado para operacao NLA")
    ad = getattr(obj, "animation_data", None)
    if ad is not None and getattr(ad, "use_tweak_mode", False):
        raise RuntimeError(
            f"'{obj.name}' esta em NLA Tweak Mode: saia da edicao da faixa antes de alterar camadas"
        )
    return obj


def _unique_track_name(ad, base_name: str) -> str:
    if ad.nla_tracks.get(base_name) is None:
        return base_name
    idx = 1
    while ad.nla_tracks.get(f"{base_name}_{idx:02d}") is not None:
        idx += 1
    return f"{base_name}_{idx:02d}"


def _bind_strip_slot(strip, action, preferred_slot=None, obj=None) -> Any:
    """Vincula com segurança `strip.action_slot` no Blender 5.x preservando o slot do objeto."""
    if action is None or not hasattr(strip, "action_slot"):
        return None
    slots = list(getattr(action, "slots", ()))
    chosen = None
    if preferred_slot is not None:
        pref_id = getattr(preferred_slot, "identifier", None)
        chosen = next((s for s in slots if getattr(s, "identifier", None) == pref_id), None)
    if chosen is None:
        chosen = getattr(strip, "action_slot", None)
    if chosen is None and slots:
        obj_slots = [s for s in slots if getattr(s, "target_id_type", "OBJECT") in ("OBJECT", "UNSPECIFIED")]
        posing = (
            [s for s in obj_slots if any(fc.data_path.startswith("pose.") for fc in iter_action_fcurves(action, s))]
            if getattr(obj, "pose", None)
            else []
        )
        chosen = (posing or obj_slots or slots)[0]
    if chosen is not None:
        try:
            strip.action_slot = chosen
        except Exception:
            pass
    return getattr(strip, "action_slot", chosen)


def _strip_metadata(strip) -> dict[str, Any]:
    return {
        "name": strip.name,
        "action": strip.action.name if getattr(strip, "action", None) is not None else None,
        "action_slot": getattr(getattr(strip, "action_slot", None), "identifier", None),
        "frame_start": float(strip.frame_start),
        "frame_end": float(strip.frame_end),
        "influence": float(strip.influence),
        "blend_type": str(strip.blend_type),
        "use_animated_influence": bool(getattr(strip, "use_animated_influence", False)),
    }


def _track_metadata(track) -> dict[str, Any]:
    strips = [_strip_metadata(s) for s in track.strips]
    first = track.strips[0] if len(track.strips) > 0 else None
    return {
        "name": track.name,
        "is_ml_layer": track.name.startswith(LAYER_PREFIX),
        "mute": bool(track.mute),
        "blend_type": str(getattr(track, "blend_type", first.blend_type if first is not None else "COMBINE")),
        "influence": float(getattr(track, "influence", first.influence if first is not None else 1.0)),
        "strips": strips,
    }


def _find_layer_track(ad, layer_name: str):
    track = ad.nla_tracks.get(layer_name)
    if track is None and not layer_name.startswith(LAYER_PREFIX):
        track = ad.nla_tracks.get(f"{LAYER_PREFIX}{layer_name}")
    return track


def _rotation_prop(holder) -> tuple[str, int]:
    mode = getattr(holder, "rotation_mode", "XYZ")
    if mode == "QUATERNION":
        return "rotation_quaternion", 4
    if mode == "AXIS_ANGLE":
        return "rotation_axis_angle", 4
    return "rotation_euler", 3


def ensure_base_pushed(obj) -> Any:
    """Empurra a Action ativa (se ativa e não mutada) para `ML_Base` apenas ao criar a primeira camada."""
    if obj is None:
        return None
    ad = getattr(obj, "animation_data", None)
    if ad is None:
        return None
    if getattr(ad, "use_tweak_mode", False):
        raise RuntimeError(
            f"'{obj.name}' esta em NLA Tweak Mode: saia da edicao da faixa antes de alterar camadas"
        )
    if len(ad.nla_tracks) > 0:
        return ad.nla_tracks.get(BASE_TRACK_NAME)

    action = ad.action
    if action is None or getattr(ad, "mute", False) or getattr(action, "mute", False):
        return None

    slot = getattr(ad, "action_slot", None)
    action.use_fake_user = True
    f_start, f_end = action_span(action, slot)
    start_frame = int(round(f_start))

    track = ad.nla_tracks.new()
    track.name = BASE_TRACK_NAME
    strip = track.strips.new(action.name, start_frame, action)
    if strip.frame_end <= strip.frame_start:
        try:
            strip.frame_end = max(float(start_frame + 1), float(f_end))
        except Exception:
            pass
    strip.extrapolation = getattr(ad, "action_extrapolation", "HOLD") or "HOLD"
    strip.blend_type = getattr(ad, "action_blend_type", "REPLACE") or "REPLACE"
    strip.influence = float(getattr(ad, "action_influence", 1.0))
    strip.use_auto_blend = False
    _bind_strip_slot(strip, action, preferred_slot=slot, obj=obj)

    assign_action_with_slot(obj, None)
    ad.use_nla = True
    return track


def list_layers(obj) -> list[dict[str, Any]]:
    """Lista todas as trilhas NLA do objeto com seus strips e metadados."""
    if obj is None:
        raise RuntimeError("Nenhum objeto valido informado para listar camadas NLA")
    ad = getattr(obj, "animation_data", None)
    if ad is None:
        return []
    return [_track_metadata(track) for track in ad.nla_tracks]


def create_layer(
    obj,
    layer_name: str,
    action=None,
    blend_type: str = "COMBINE",
    influence: float = 1.0,
    frame_start: int | None = None,
    duplicate_action: bool = False,
) -> dict[str, Any]:
    """Cria uma camada NLA `ML_Layer_<layer_name>` sem alterar a Action base original."""
    _require_obj(obj)
    clean_name = (layer_name or "").strip()
    if not clean_name:
        raise RuntimeError("Informe um nome valido para a camada NLA")

    blend = str(blend_type or "COMBINE").upper()
    if blend not in VALID_BLEND_TYPES:
        raise RuntimeError(f"blend_type invalido '{blend_type}': use um de {sorted(VALID_BLEND_TYPES)}")

    if obj.animation_data is None:
        obj.animation_data_create()
    ad = obj.animation_data

    ensure_base_pushed(obj)
    ad.use_nla = True

    if isinstance(action, str):
        resolved = bpy.data.actions.get(action)
        if resolved is None:
            raise RuntimeError(f"Action '{action}' nao encontrada")
        action = resolved

    preferred_slot = None
    if action is None:
        act_name = unique_action_name(f"{obj.name}_{clean_name}")
        target_action = bpy.data.actions.new(name=act_name)
        target_action.use_fake_user = True
        if hasattr(target_action, "slots") and not target_action.slots:
            try:
                preferred_slot = target_action.slots.new("OBJECT", obj.name)
            except Exception:
                preferred_slot = None
    else:
        action.use_fake_user = True
        if duplicate_action:
            target_action = action.copy()
            target_action.name = unique_action_name(f"{action.name}_{clean_name}")
            target_action.use_fake_user = True
        else:
            target_action = action

    if frame_start is not None:
        start_frame = int(frame_start)
    else:
        has_curves = any(iter_action_fcurves(target_action, preferred_slot))
        if not has_curves and not getattr(target_action, "use_frame_range", False):
            base_track = ad.nla_tracks.get(BASE_TRACK_NAME)
            if base_track is not None and len(base_track.strips) > 0:
                start_frame = int(round(base_track.strips[0].frame_start))
            else:
                start_frame = 1
        else:
            span_start, _ = action_span(target_action, preferred_slot)
            start_frame = int(round(span_start))

    raw_track_name = clean_name if clean_name.startswith(LAYER_PREFIX) else f"{LAYER_PREFIX}{clean_name}"
    track_name = _unique_track_name(ad, raw_track_name)
    track = ad.nla_tracks.new()
    track.name = track_name

    strip = track.strips.new(target_action.name, start_frame, target_action)
    if strip.frame_end <= strip.frame_start:
        try:
            base_track = ad.nla_tracks.get(BASE_TRACK_NAME)
            if base_track is not None and len(base_track.strips) > 0 and base_track.strips[0].frame_end > start_frame:
                strip.frame_end = float(base_track.strips[0].frame_end)
            else:
                strip.frame_end = float(start_frame + 1)
        except Exception:
            pass

    strip.blend_type = blend
    strip.influence = float(influence)
    strip.use_auto_blend = False
    strip.extrapolation = "HOLD"
    _bind_strip_slot(strip, target_action, preferred_slot=preferred_slot, obj=obj)

    return _track_metadata(track)


def set_layer(
    obj,
    layer_name: str,
    influence: float | None = None,
    mute: bool | None = None,
    blend_type: str | None = None,
) -> dict[str, Any]:
    """Atualiza influência, mute ou modo de mistura de uma camada NLA existente."""
    _require_obj(obj)
    ad = getattr(obj, "animation_data", None)
    if ad is None:
        raise RuntimeError(f"'{obj.name}' nao possui animation_data / camadas NLA")

    track = _find_layer_track(ad, layer_name)
    if track is None:
        raise RuntimeError(f"Camada NLA '{layer_name}' nao encontrada em '{obj.name}'")

    blend = None
    if blend_type is not None:
        blend = str(blend_type).upper()
        if blend not in VALID_BLEND_TYPES:
            raise RuntimeError(f"blend_type invalido '{blend_type}': use um de {sorted(VALID_BLEND_TYPES)}")

    if mute is not None:
        track.mute = bool(mute)
    for strip in track.strips:
        if influence is not None:
            strip.influence = float(influence)
        if blend is not None:
            strip.blend_type = blend

    return _track_metadata(track)


def _combined_nla_span(scene, ad) -> tuple[int, int]:
    active_spans = [
        (float(s.frame_start), float(s.frame_end))
        for t in ad.nla_tracks
        if not t.mute
        for s in t.strips
        if not getattr(s, "mute", False)
    ]
    spans = active_spans or [
        (float(s.frame_start), float(s.frame_end))
        for t in ad.nla_tracks
        for s in t.strips
    ]
    if ad.action is not None:
        a_start, a_end = action_span(ad.action, getattr(ad, "action_slot", None))
        spans.append((float(a_start), float(a_end)))
    if not spans:
        return int(scene.frame_start), int(max(scene.frame_start, scene.frame_end))
    f_start = int(math.floor(min(s[0] for s in spans)))
    f_end = int(math.ceil(max(s[1] for s in spans)))
    return f_start, max(f_start, f_end)


def _collect_animated_channels(obj, ad) -> tuple[list[str], bool]:
    """Identifica ossos animados e se há canais de transformação no próprio objeto."""
    actions_and_slots: list[tuple[Any, Any]] = []
    if ad.action is not None:
        actions_and_slots.append((ad.action, getattr(ad, "action_slot", None)))
    for track in ad.nla_tracks:
        for strip in track.strips:
            if getattr(strip, "action", None) is not None:
                actions_and_slots.append((strip.action, getattr(strip, "action_slot", None)))

    bone_set: set[str] = set()
    obj_animated = obj.type != "ARMATURE"
    for act, slot in actions_and_slots:
        for fc in iter_action_fcurves(act, slot):
            dp = getattr(fc, "data_path", "")
            m = _POSE_BONE_RE.match(dp)
            if m:
                bone_set.add(m.group(1))
            elif dp in _OBJ_TRANSFORM_PATHS:
                obj_animated = True

    if obj.type == "ARMATURE" and obj.pose is not None:
        bones = [pb.name for pb in obj.pose.bones if pb.name in bone_set]
        if not bones:
            bones = [pb.name for pb in obj.pose.bones]
        return bones, obj_animated
    return [], True


def _write_baked_curves(action, obj, frames: list[int], path_samples: dict[str, list[tuple[float, ...]]]) -> int:
    created = 0
    n_frames = len(frames)
    for data_path, samples in path_samples.items():
        if not samples:
            continue
        dim = len(samples[0])
        for idx in range(dim):
            fc = action.fcurve_ensure_for_datablock(obj, data_path, index=idx)
            if len(fc.keyframe_points) > 0:
                fc.keyframe_points.clear()
            fc.keyframe_points.add(n_frames)
            coords = []
            for f, val in zip(frames, samples):
                coords.append(float(f))
                coords.append(float(val[idx]))
            fc.keyframe_points.foreach_set("co", coords)
            for kp in fc.keyframe_points:
                kp.interpolation = "LINEAR"
            fc.update()
            created += 1
    return created


def bake_layers(
    context,
    obj,
    out_action_name: str = "",
    clear_ml_layers: bool = False,
) -> dict[str, Any]:
    """Avalia toda a pilha NLA quadro a quadro e grava o resultado numa NOVA Action derivada."""
    context = context or bpy.context
    _require_obj(obj)
    scene = context.scene
    ad = getattr(obj, "animation_data", None)
    if ad is None:
        raise RuntimeError(f"'{obj.name}' nao possui animation_data para assar camadas")

    # Preserva todas as Actions originais antes de criar a derivada
    if ad.action is not None:
        ad.action.use_fake_user = True
    for track in ad.nla_tracks:
        for strip in track.strips:
            if getattr(strip, "action", None) is not None:
                strip.action.use_fake_user = True

    f_start, f_end = _combined_nla_span(scene, ad)
    frames = list(range(f_start, f_end + 1))
    bones, bake_obj_transforms = _collect_animated_channels(obj, ad)

    bone_rot_props: dict[str, str] = {}
    if obj.type == "ARMATURE" and obj.pose is not None:
        for bname in bones:
            bone_rot_props[bname] = _rotation_prop(obj.pose.bones[bname])[0]
    obj_rot_prop = _rotation_prop(obj)[0]

    samples: dict[str, list[tuple[float, ...]]] = {}
    if bake_obj_transforms:
        for prop in ("location", obj_rot_prop, "scale"):
            samples[prop] = []
    for bname in bones:
        prefix = f'pose.bones["{bpy.utils.escape_identifier(bname)}"].'
        for prop in ("location", bone_rot_props[bname], "scale"):
            samples[prefix + prop] = []

    with _restore_frame(scene):
        for f in frames:
            scene.frame_set(f)
            depsgraph = context.evaluated_depsgraph_get()
            ev_obj = obj.evaluated_get(depsgraph)

            if bake_obj_transforms:
                samples["location"].append(tuple(float(v) for v in ev_obj.location))
                samples[obj_rot_prop].append(tuple(float(v) for v in getattr(ev_obj, obj_rot_prop)))
                samples["scale"].append(tuple(float(v) for v in ev_obj.scale))

            if obj.type == "ARMATURE" and ev_obj.pose is not None:
                for bname in bones:
                    ev_pb = ev_obj.pose.bones[bname]
                    prefix = f'pose.bones["{bpy.utils.escape_identifier(bname)}"].'
                    samples[prefix + "location"].append(tuple(float(v) for v in ev_pb.location))
                    rot_p = bone_rot_props[bname]
                    samples[prefix + rot_p].append(tuple(float(v) for v in getattr(ev_pb, rot_p)))
                    samples[prefix + "scale"].append(tuple(float(v) for v in ev_pb.scale))

    base_name = (out_action_name or "").strip() or f"{obj.name}_Baked"
    baked_action = bpy.data.actions.new(name=unique_action_name(base_name))
    baked_action.use_fake_user = True
    prev_action, prev_slot = ad.action, getattr(ad, "action_slot", None)
    try:
        assign_action_with_slot(obj, baked_action)
        curves_written = _write_baked_curves(baked_action, obj, frames, samples)
    except Exception:
        assign_action_with_slot(obj, prev_action, prev_slot)
        bpy.data.actions.remove(baked_action)
        raise

    removed_tracks: list[str] = []
    if clear_ml_layers:
        for track in [t for t in ad.nla_tracks if t.name.startswith(LAYER_PREFIX)]:
            removed_tracks.append(track.name)
            ad.nla_tracks.remove(track)
        remaining = list(ad.nla_tracks)
        if len(remaining) == 1 and remaining[0].name == BASE_TRACK_NAME:
            removed_tracks.append(remaining[0].name)
            ad.nla_tracks.remove(remaining[0])

    # Desliga NLA para que a Action assada atribuída seja a avaliada sem dupla aplicação da pilha
    ad.use_nla = False
    slot = assign_action_with_slot(obj, baked_action)

    return {
        "object": obj.name,
        "object_type": obj.type,
        "active_action": baked_action.name,
        "action_slot": getattr(slot, "identifier", None),
        "frame_start": f_start,
        "frame_end": f_end,
        "baked_bones": bones,
        "baked_object_transforms": bake_obj_transforms,
        "curves_written": curves_written,
        "removed_tracks": removed_tracks,
    }


def clear_layers(obj, layer_name: str = "") -> dict[str, Any]:
    """Remove uma camada ML específica ou todas `ML_Layer_*` (restaurando `ML_Base` se restar só ela)."""
    _require_obj(obj)
    ad = getattr(obj, "animation_data", None)
    if ad is None:
        return {
            "object": obj.name,
            "removed": [],
            "restored_base_action": None,
            "remaining_tracks": [],
        }

    removed: list[str] = []
    if layer_name:
        track = _find_layer_track(ad, layer_name)
        if track is None:
            raise RuntimeError(f"Camada NLA '{layer_name}' nao encontrada em '{obj.name}'")
        for strip in track.strips:
            if getattr(strip, "action", None) is not None:
                strip.action.use_fake_user = True
        removed.append(track.name)
        ad.nla_tracks.remove(track)
    else:
        for track in [t for t in ad.nla_tracks if t.name.startswith(LAYER_PREFIX)]:
            for strip in track.strips:
                if getattr(strip, "action", None) is not None:
                    strip.action.use_fake_user = True
            removed.append(track.name)
            ad.nla_tracks.remove(track)

    restored_action_name: str | None = None
    remaining = list(ad.nla_tracks)
    if len(remaining) == 1 and remaining[0].name == BASE_TRACK_NAME and len(remaining[0].strips) == 1:
        base_track = remaining[0]
        base_strip = base_track.strips[0]
        base_action = getattr(base_strip, "action", None)
        base_slot = getattr(base_strip, "action_slot", None)
        if base_action is not None:
            base_action.use_fake_user = True
            assign_action_with_slot(obj, base_action, preferred_slot=base_slot)
            restored_action_name = base_action.name
        ad.nla_tracks.remove(base_track)
        ad.use_nla = False

    return {
        "object": obj.name,
        "removed": removed,
        "restored_base_action": restored_action_name,
        "remaining_tracks": [t.name for t in ad.nla_tracks],
    }


__all__ = [
    "BASE_TRACK_NAME",
    "LAYER_PREFIX",
    "VALID_BLEND_TYPES",
    "bake_layers",
    "clear_layers",
    "create_layer",
    "ensure_base_pushed",
    "list_layers",
    "set_layer",
]
