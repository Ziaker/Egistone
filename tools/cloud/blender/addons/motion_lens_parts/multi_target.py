"""Auditoria e correcao multi-alvo / interacao entre dois objetos (handoff, hit-stop, space-switch)."""
from __future__ import annotations

from typing import Any

import bpy
from mathutils import Matrix
import numpy as np

from .common import _context
from .fixes.action_utils import (
    assign_action_with_slot,
    clone_active_action,
    handles_of,
    hold_outside,
    key_at,
    refresh_frame,
    split_curve,
    unique_action_name,
    without_modifiers,
)
from .sampler import _restore_frame, action_span, iter_action_fcurves


_CONSTRAINT_TYPES = frozenset({"CHILD_OF", "COPY_TRANSFORMS"})


def _resolve_object(name_or_obj: Any, role_label: str):
    if isinstance(name_or_obj, str):
        obj = bpy.data.objects.get(name_or_obj)
        if obj is None:
            raise RuntimeError(f"Objeto {role_label} '{name_or_obj}' nao encontrado na cena")
        return obj
    if name_or_obj is None:
        raise RuntimeError(f"Objeto {role_label} nao informado")
    return name_or_obj


def _validate_bone(obj, bone_name: str, role_label: str) -> None:
    if not bone_name:
        return
    if obj.type != "ARMATURE" or getattr(obj, "pose", None) is None:
        raise RuntimeError(f"Objeto {role_label} '{obj.name}' nao e uma Armature com pose para acessar osso '{bone_name}'")
    if bone_name not in obj.pose.bones:
        raise RuntimeError(f"Osso '{bone_name}' nao encontrado em '{obj.name}'")


def _object_span(scene, obj) -> tuple[int, int] | None:
    ad = getattr(obj, "animation_data", None)
    if ad is not None:
        if ad.action is not None:
            slot = getattr(ad, "action_slot", None)
            s, e = action_span(ad.action, slot)
            if e >= s:
                return int(round(s)), int(round(e))
        strip_spans = [
            (float(st.frame_start), float(st.frame_end))
            for tr in getattr(ad, "nla_tracks", ())
            for st in getattr(tr, "strips", ())
        ]
        if strip_spans:
            return int(round(min(p[0] for p in strip_spans))), int(round(max(p[1] for p in strip_spans)))
    return None


def _shared_span(scene, actor, target) -> tuple[int, int]:
    s_actor = _object_span(scene, actor)
    s_target = _object_span(scene, target)
    spans = [sp for sp in (s_actor, s_target) if sp is not None and sp[1] > sp[0]]
    if len(spans) == 2:
        ov_s = max(spans[0][0], spans[1][0])
        ov_e = min(spans[0][1], spans[1][1])
        if ov_e - ov_s >= 2:
            return ov_s, ov_e
        return min(spans[0][0], spans[1][0]), max(spans[0][1], spans[1][1])
    if len(spans) == 1:
        return spans[0]
    f_start = int(scene.frame_start)
    f_end = int(max(f_start, scene.frame_end))
    return f_start, f_end


def _world_point_evaluated(ev_obj, bone_name: str) -> np.ndarray:
    if bone_name:
        pb = ev_obj.pose.bones[bone_name]
        pt = ev_obj.matrix_world @ pb.head
    else:
        pt = ev_obj.matrix_world.translation
    return np.array((float(pt.x), float(pt.y), float(pt.z)), dtype=np.float64)


def _contiguous_runs(mask: np.ndarray, min_len: int = 1) -> list[tuple[int, int]]:
    runs: list[tuple[int, int]] = []
    start: int | None = None
    for idx, flag in enumerate(mask):
        if flag and start is None:
            start = idx
        elif not flag and start is not None:
            if idx - start >= min_len:
                runs.append((start, idx - 1))
            start = None
    if start is not None and len(mask) - start >= min_len:
        runs.append((start, len(mask) - 1))
    return runs


def _rotation_prop(holder) -> str:
    mode = getattr(holder, "rotation_mode", "XYZ")
    if mode == "QUATERNION":
        return "rotation_quaternion"
    if mode == "AXIS_ANGLE":
        return "rotation_axis_angle"
    return "rotation_euler"


def audit_multi_target(
    context,
    actor_name: str,
    target_name: str,
    actor_bone: str = "",
    target_bone: str = "",
    max_slip: float = 0.05,
    contact_radius: float = 0.25,
    hold_speed: float = 0.01,
) -> dict[str, Any]:
    """Audita interacao entre dois objetos (deslizamento em pegada, desincronia de impacto e hit-stop)."""
    context = _context(context)
    scene = context.scene

    actor = _resolve_object(actor_name, "ator")
    target = _resolve_object(target_name, "alvo")
    _validate_bone(actor, actor_bone, "ator")
    _validate_bone(target, target_bone, "alvo")

    f_start, f_end = _shared_span(scene, actor, target)
    frames = list(range(f_start, f_end + 1))
    n = len(frames)

    alertas: list[dict[str, Any]] = []
    nao_avaliado: dict[str, str] = {}

    if n < 3:
        nao_avaliado["tudo"] = f"intervalo compartilhado muito curto ({n} quadros; minimo 3)"
        return {
            "actor": actor.name,
            "target": target.name,
            "frames": frames,
            "closest_frame": frames[0] if frames else int(scene.frame_current),
            "closest_distance": 0.0,
            "alertas": alertas,
            "nao_avaliado": nao_avaliado,
            "julgamento": "a ferramenta mede; quem julga o visual e o criador",
        }

    actor_pos = np.empty((n, 3), dtype=np.float64)
    target_pos = np.empty((n, 3), dtype=np.float64)
    with _restore_frame(scene):
        for idx, frame in enumerate(frames):
            scene.frame_set(frame)
            depsgraph = context.evaluated_depsgraph_get()
            ev_actor = actor.evaluated_get(depsgraph)
            ev_target = target.evaluated_get(depsgraph)
            actor_pos[idx] = _world_point_evaluated(ev_actor, actor_bone)
            target_pos[idx] = _world_point_evaluated(ev_target, target_bone)

    distances = np.linalg.norm(actor_pos - target_pos, axis=1)
    actor_speed = np.zeros(n, dtype=np.float64)
    target_speed = np.zeros(n, dtype=np.float64)
    actor_speed[1:] = np.linalg.norm(np.diff(actor_pos, axis=0), axis=1)
    target_speed[1:] = np.linalg.norm(np.diff(target_pos, axis=0), axis=1)

    closest_idx = int(np.argmin(distances))
    closest_frame = int(frames[closest_idx])
    closest_distance = float(distances[closest_idx])

    actor_label = f"{actor.name}:{actor_bone}" if actor_bone else actor.name
    target_label = f"{target.name}:{target_bone}" if target_bone else target.name

    # 1. hand_prop_slip: deslize de distancia relativa durante janela de pegada/contato
    hold_runs = _contiguous_runs(distances < float(contact_radius), min_len=4)
    if not hold_runs:
        nao_avaliado["hand_prop_slip"] = "nenhuma janela de contato/pegada com 4+ quadros detectada"
    else:
        for r_start, r_end in hold_runs:
            seg = distances[r_start:r_end + 1]
            drift = float(np.max(seg) - np.min(seg))
            if drift > float(max_slip):
                alertas.append({
                    "tipo": "hand_prop_slip",
                    "nivel": "alerta",
                    "quadro": int(frames[r_start]),
                    "ate": int(frames[r_end]),
                    "parte": target_label,
                    "valor": round(drift, 4),
                    "texto": (
                        f"Deslizamento de {drift:.3f}m entre '{actor_label}' e '{target_label}' "
                        f"nos quadros {frames[r_start]}..{frames[r_end]} (limite {max_slip:.3f}m)."
                    ),
                    "corrigir": "Trave o objeto/prop na mao com space_switch_bake ou ajuste os quadros da pegada.",
                    "drift": round(drift, 5),
                    "max_slip": float(max_slip),
                })

    # 2. impact_desync: ataque vs inicio de reacao do alvo (> 20% do pico do alvo)
    actor_peak_idx = int(np.argmax(actor_speed))
    target_peak_idx = int(np.argmax(target_speed))
    actor_peak = float(actor_speed[actor_peak_idx])
    target_peak = float(target_speed[target_peak_idx])

    if actor_peak <= float(hold_speed):
        nao_avaliado["impact_desync"] = f"'{actor_label}' permanece praticamente parado (pico {actor_peak:.4f})"
    elif target_peak <= float(hold_speed):
        nao_avaliado["impact_desync"] = f"'{target_label}' nao apresenta reacao mensuravel (pico {target_peak:.4f})"
    else:
        thresh = max(float(hold_speed), 0.20 * target_peak)
        onset_idx = target_peak_idx
        while onset_idx > 0 and target_speed[onset_idx - 1] > thresh:
            onset_idx -= 1
        onset_frame = int(frames[onset_idx])
        delta_frames = onset_frame - closest_frame
        if abs(delta_frames) > 2:
            direction = "antecipada" if delta_frames < 0 else "atrasada"
            alertas.append({
                "tipo": "impact_desync",
                "nivel": "alerta",
                "quadro": onset_frame,
                "ate": closest_frame if delta_frames < 0 else onset_frame,
                "parte": target_label,
                "valor": float(delta_frames),
                "texto": (
                    f"Reacao {direction} de '{target_label}' no quadro {onset_frame} "
                    f"({delta_frames:+d} quadros em relacao ao contato em {closest_frame}; "
                    f"pico do ator em {frames[actor_peak_idx]})."
                ),
                "corrigir": "Alinhe o inicio da reacao do alvo para dentro de +-2 quadros do contato.",
                "contact_frame": closest_frame,
                "actor_peak_frame": int(frames[actor_peak_idx]),
                "reaction_onset_frame": onset_frame,
                "delta_frames": delta_frames,
            })

    # 3. hitstop_desync: pausa assimetrica (um congela enquanto o outro segue se movendo) apos o contato
    post_start = min(n - 1, closest_idx + 1)
    post_end = min(n, closest_idx + 9)
    if post_end - post_start < 2 or actor_peak <= float(hold_speed) or target_peak <= float(hold_speed):
        nao_avaliado["hitstop_desync"] = "janela pos-contato insuficiente ou sem movimento de ambos os alvos"
    else:
        win_actor = actor_speed[post_start:post_end]
        win_target = target_speed[post_start:post_end]
        actor_paused_target_moves = (win_actor <= float(hold_speed)) & (win_target > float(hold_speed))
        target_paused_actor_moves = (win_target <= float(hold_speed)) & (win_actor > float(hold_speed))

        for cond_mask, paused_name, moving_name in (
            (actor_paused_target_moves, actor_label, target_label),
            (target_paused_actor_moves, target_label, actor_label),
        ):
            for r_s, r_e in _contiguous_runs(cond_mask, min_len=2):
                f_a = int(frames[post_start + r_s])
                f_b = int(frames[post_start + r_e])
                alertas.append({
                    "tipo": "hitstop_desync",
                    "nivel": "alerta",
                    "quadro": f_a,
                    "ate": f_b,
                    "parte": paused_name,
                    "valor": float(r_e - r_s + 1),
                    "texto": (
                        f"Hit-stop dessincronizado nos quadros {f_a}..{f_b}: "
                        f"'{paused_name}' pausa enquanto '{moving_name}' continua se movendo."
                    ),
                    "corrigir": "Sincronize o congelamento de impacto nos dois objetos com apply_sync_hitstop.",
                    "contact_frame": closest_frame,
                })

    return {
        "actor": actor.name,
        "target": target.name,
        "actor_bone": actor_bone,
        "target_bone": target_bone,
        "frames": frames,
        "closest_frame": closest_frame,
        "closest_distance": round(closest_distance, 5),
        "actor_peak_frame": int(frames[actor_peak_idx]),
        "target_peak_frame": int(frames[target_peak_idx]),
        "alertas": alertas,
        "nao_avaliado": nao_avaliado,
        "julgamento": "a ferramenta mede; quem julga o visual e o criador",
    }


def _insert_hold_on_fcurve(fc, contact_frame: int, hold_frames: int) -> bool:
    keys = fc.keyframe_points
    if len(keys) == 0:
        return False

    split_curve(fc, float(contact_frame))
    k_contact = key_at(fc, float(contact_frame))
    if k_contact is None:
        return False

    before = handles_of(fc)
    x_contact = float(k_contact.co.x)
    y_contact = float(k_contact.co.y)
    orig_interp = str(k_contact.interpolation)
    orig_easing = str(k_contact.easing)
    orig_amp = float(k_contact.amplitude)
    orig_back = float(k_contact.back)
    orig_period = float(k_contact.period)
    orig_right_type = str(k_contact.handle_right_type)
    orig_right_handle = before[x_contact][1].copy()

    # Desloca todas as chaves posteriores a contact_frame em ordem reversa para manter ordenacao
    for kp in reversed(list(keys)):
        if kp.co.x > float(contact_frame) + 1e-3:
            kp.co.x += float(hold_frames)
            kp.handle_left.x += float(hold_frames)
            kp.handle_right.x += float(hold_frames)

    # Achata o segmento de saida da chave do contato ate contact_frame + hold_frames
    k_contact.interpolation = "LINEAR"
    k_contact.handle_right_type = "FREE"
    k_contact.handle_right = k_contact.co.copy()
    k_contact.handle_right.x += float(hold_frames) / 3.0

    for step in range(1, hold_frames + 1):
        new_x = float(contact_frame + step)
        new_kp = keys.insert(new_x, y_contact, options={"FAST"})
        if step < hold_frames:
            new_kp.interpolation = "LINEAR"
            new_kp.handle_left_type = "VECTOR"
            new_kp.handle_right_type = "VECTOR"
        else:
            new_kp.interpolation = orig_interp
            new_kp.easing = orig_easing
            new_kp.amplitude = orig_amp
            new_kp.back = orig_back
            new_kp.period = orig_period
            new_kp.handle_left_type = "FREE"
            new_kp.handle_left = new_kp.co.copy()
            new_kp.handle_left.x -= float(hold_frames) / 3.0
            new_kp.handle_right_type = "FREE" if orig_right_type in ("AUTO", "AUTO_CLAMPED", "ALIGNED") else orig_right_type
            new_kp.handle_right = new_kp.co + orig_right_handle

    fc.update()
    hold_outside(fc, before, float(contact_frame), float(contact_frame) + 0.01, shift=float(hold_frames))
    return True


def _apply_hitstop_to_object(obj, contact_frame: int, hold_frames: int, create_derived: bool) -> dict[str, Any]:
    ad = getattr(obj, "animation_data", None)
    if ad is None or ad.action is None:
        return {"object": obj.name, "applied": False, "action": None, "modified_curves": 0, "reason": "sem Action ativa"}

    if create_derived:
        _src, src_slot, active_action = clone_active_action(obj, suffix="hitstop")
        assign_action_with_slot(obj, active_action, src_slot)
    else:
        active_action = ad.action
        src_slot = getattr(ad, "action_slot", None)

    slot = getattr(obj.animation_data, "action_slot", src_slot)
    curves = [fc for fc in iter_action_fcurves(active_action, slot) if len(fc.keyframe_points) > 0]
    modified = 0
    with without_modifiers(curves):
        for fc in curves:
            if _insert_hold_on_fcurve(fc, contact_frame, hold_frames):
                modified += 1

    return {
        "object": obj.name,
        "applied": True,
        "action": active_action.name,
        "modified_curves": modified,
    }


def apply_sync_hitstop(
    context,
    actor_name: str,
    target_name: str,
    contact_frame: int,
    hold_frames: int = 3,
    create_derived: bool = True,
) -> dict[str, Any]:
    """Insere `hold_frames` quadros de pausa apos `contact_frame` nas Actions derivadas de ator e alvo."""
    context = _context(context)
    actor = _resolve_object(actor_name, "ator")
    target = bpy.data.objects.get(target_name) if isinstance(target_name, str) else target_name

    c_frame = int(contact_frame)
    h_frames = int(hold_frames)
    if h_frames <= 0:
        return {
            "actor": actor.name,
            "target": target.name if target is not None else str(target_name),
            "contact_frame": c_frame,
            "hold_frames": h_frames,
            "actor_result": {"object": actor.name, "applied": False, "modified_curves": 0},
            "target_result": {"object": target.name if target is not None else str(target_name), "applied": False, "modified_curves": 0},
            "notes": ["hold_frames <= 0: nenhuma alteracao aplicada"],
        }

    actor_res = _apply_hitstop_to_object(actor, c_frame, h_frames, create_derived)
    notes: list[str] = []
    if not actor_res["applied"]:
        raise RuntimeError(f"Ator '{actor.name}' nao possui Action ativa para aplicar hit-stop")

    if target is None:
        target_res = {"object": str(target_name), "applied": False, "action": None, "modified_curves": 0, "reason": "objeto alvo ausente"}
        notes.append(f"Alvo '{target_name}' nao encontrado; hit-stop aplicado apenas ao ator '{actor.name}'.")
    else:
        target_res = _apply_hitstop_to_object(target, c_frame, h_frames, create_derived)
        if not target_res["applied"]:
            notes.append(f"Alvo '{target.name}' nao possui Action ativa; hit-stop aplicado apenas ao ator '{actor.name}'.")

    refresh_frame(context.scene)
    return {
        "actor": actor.name,
        "target": target.name if target is not None else str(target_name),
        "contact_frame": c_frame,
        "hold_frames": h_frames,
        "actor_result": actor_res,
        "target_result": target_res,
        "notes": notes,
    }


def _target_world_matrix(depsgraph, target_obj, subtarget: str) -> Matrix:
    ev_target = target_obj.evaluated_get(depsgraph)
    if subtarget and getattr(ev_target, "pose", None) is not None and subtarget in ev_target.pose.bones:
        return (ev_target.matrix_world @ ev_target.pose.bones[subtarget].matrix).copy()
    return ev_target.matrix_world.copy()


def _constraint_matches(con, parent_obj, parent_bone: str) -> bool:
    if parent_obj is None or getattr(con, "target", None) != parent_obj:
        return False
    if parent_bone:
        return getattr(con, "subtarget", "") == parent_bone
    return True


def _set_influence_key(obj, con, frame: int, value: float, interp: str = "CONSTANT") -> None:
    con.influence = float(value)
    con.keyframe_insert("influence", frame=frame)
    ad = getattr(obj, "animation_data", None)
    if ad is not None and ad.action is not None:
        slot = getattr(ad, "action_slot", None)
        con_name_esc = bpy.utils.escape_identifier(con.name)
        suffix = f'.constraints["{con_name_esc}"].influence'
        for fc in iter_action_fcurves(ad.action, slot):
            if fc.data_path.endswith(suffix):
                kp = key_at(fc, float(frame))
                if kp is not None:
                    kp.interpolation = interp
                    fc.update()


def space_switch_bake(
    context,
    obj,
    bone_name: str,
    start_frame: int,
    end_frame: int,
    new_parent_obj=None,
    new_parent_bone: str = "",
    create_derived: bool = True,
    create_constraint: bool = False,
) -> dict[str, Any]:
    """Troca o espaco de restricao (CHILD_OF / COPY_TRANSFORMS) de um osso preservando M_world(f) sem pop."""
    context = _context(context)
    scene = context.scene
    view_layer = context.view_layer

    arm = _resolve_object(obj, "armature")
    if arm.type != "ARMATURE" or getattr(arm, "pose", None) is None:
        raise RuntimeError(f"Objeto '{arm.name}' precisa ser uma Armature")
    _validate_bone(arm, bone_name, "armature")

    parent_obj = None
    if isinstance(new_parent_obj, str) and new_parent_obj:
        parent_obj = bpy.data.objects.get(new_parent_obj)
        if parent_obj is None:
            raise RuntimeError(f"Objeto pai '{new_parent_obj}' nao encontrado")
    elif new_parent_obj is not None and not isinstance(new_parent_obj, str):
        parent_obj = new_parent_obj
    if parent_obj is not None and new_parent_bone:
        _validate_bone(parent_obj, new_parent_bone, "pai")

    f_start, f_end = sorted((int(start_frame), int(end_frame)))
    frames = list(range(f_start, f_end + 1))

    if arm.animation_data is None:
        arm.animation_data_create()

    if create_derived:
        if arm.animation_data.action is not None:
            _src, src_slot, active_action = clone_active_action(arm, suffix="space_switch")
            assign_action_with_slot(arm, active_action, src_slot)
        else:
            active_action = bpy.data.actions.new(name=unique_action_name(f"{arm.name}_space_switch"))
            active_action.use_fake_user = True
            assign_action_with_slot(arm, active_action)
    else:
        if arm.animation_data.action is None:
            active_action = bpy.data.actions.new(name=unique_action_name(f"{arm.name}_space_switch"))
            active_action.use_fake_user = True
            assign_action_with_slot(arm, active_action)
        else:
            active_action = arm.animation_data.action

    pb = arm.pose.bones[bone_name]
    rot_prop = _rotation_prop(pb)
    slot = getattr(arm.animation_data, "action_slot", None)
    a_start, a_end = action_span(active_action, slot)
    a_start_i = int(round(a_start))
    a_end_i = int(round(a_end))

    space_cons = [c for c in pb.constraints if c.type in _CONSTRAINT_TYPES]

    world_mats: dict[int, Matrix] = {}
    pre_pose: tuple[Any, Any, Any, dict[str, float]] | None = None
    post_pose: tuple[Any, Any, Any, dict[str, float]] | None = None

    with _restore_frame(scene):
        # 1. Amostra M_world(f) exato e estados de borda antes de tocar em restricoes
        for f in frames:
            scene.frame_set(f)
            depsgraph = context.evaluated_depsgraph_get()
            ev_arm = arm.evaluated_get(depsgraph)
            world_mats[f] = (ev_arm.matrix_world @ ev_arm.pose.bones[bone_name].matrix).copy()

        if f_start - 1 >= a_start_i and len(list(iter_action_fcurves(active_action, slot))) > 0:
            scene.frame_set(f_start - 1)
            view_layer.update()
            pre_pose = (
                pb.location.copy(),
                getattr(pb, rot_prop).copy(),
                pb.scale.copy(),
                {c.name: float(c.influence) for c in space_cons},
            )

        if f_end + 1 <= a_end_i and len(list(iter_action_fcurves(active_action, slot))) > 0:
            scene.frame_set(f_end + 1)
            view_layer.update()
            post_pose = (
                pb.location.copy(),
                getattr(pb, rot_prop).copy(),
                pb.scale.copy(),
                {c.name: float(c.influence) for c in space_cons},
            )

        # 2. Fixa bordas imediatamente fora da janela para evitar pop de 1 quadro
        if pre_pose is not None:
            loc_p, rot_p, scl_p, infl_p = pre_pose
            scene.frame_set(f_start - 1)
            pb.location = loc_p
            setattr(pb, rot_prop, rot_p)
            pb.scale = scl_p
            pb.keyframe_insert("location", frame=f_start - 1)
            pb.keyframe_insert(rot_prop, frame=f_start - 1)
            pb.keyframe_insert("scale", frame=f_start - 1)
            for con in space_cons:
                _set_influence_key(arm, con, f_start - 1, infl_p[con.name], interp="CONSTANT")

        if post_pose is not None:
            loc_q, rot_q, scl_q, infl_q = post_pose
            scene.frame_set(f_end + 1)
            pb.location = loc_q
            setattr(pb, rot_prop, rot_q)
            pb.scale = scl_q
            pb.keyframe_insert("location", frame=f_end + 1)
            pb.keyframe_insert(rot_prop, frame=f_end + 1)
            pb.keyframe_insert("scale", frame=f_end + 1)
            for con in space_cons:
                _set_influence_key(arm, con, f_end + 1, infl_q[con.name], interp="CONSTANT")

        # 3. Configura influencias e matriz inversa de CHILD_OF dentro de [f_start, f_end]
        scene.frame_set(f_start)
        view_layer.update()
        depsgraph = context.evaluated_depsgraph_get()
        updated_constraints: list[str] = []
        created_constraint: str | None = None
        matched_any = False
        for con in space_cons:
            if _constraint_matches(con, parent_obj, new_parent_bone):
                matched_any = True
                if con.type == "CHILD_OF" and con.target is not None:
                    t_world = _target_world_matrix(depsgraph, con.target, getattr(con, "subtarget", ""))
                    con.inverse_matrix = t_world.inverted_safe()
                _set_influence_key(arm, con, f_start, 1.0, interp="CONSTANT")
                _set_influence_key(arm, con, f_end, 1.0, interp="CONSTANT")
                updated_constraints.append(con.name)
            else:
                _set_influence_key(arm, con, f_start, 0.0, interp="CONSTANT")
                _set_influence_key(arm, con, f_end, 0.0, interp="CONSTANT")
                updated_constraints.append(con.name)

        if create_constraint and parent_obj is not None and not matched_any:
            con = pb.constraints.new(type="CHILD_OF")
            con.name = f"ML_ChildOf_{parent_obj.name}"
            con.target = parent_obj
            if new_parent_bone:
                con.subtarget = new_parent_bone
            t_world = _target_world_matrix(depsgraph, parent_obj, new_parent_bone)
            con.inverse_matrix = t_world.inverted_safe()
            if pre_pose is not None:
                _set_influence_key(arm, con, f_start - 1, 0.0, interp="CONSTANT")
            _set_influence_key(arm, con, f_start, 1.0, interp="CONSTANT")
            _set_influence_key(arm, con, f_end, 1.0, interp="CONSTANT")
            if post_pose is not None:
                _set_influence_key(arm, con, f_end + 1, 0.0, interp="CONSTANT")
            updated_constraints.append(con.name)
            created_constraint = con.name
            space_cons.append(con)

        # 4. Assa matrix_basis quadro a quadro para reproduzir M_world(f) exato
        prev_quat = None
        for f in frames:
            scene.frame_set(f)
            view_layer.update()
            ev_arm = arm.evaluated_get(context.evaluated_depsgraph_get())
            desired_arm = ev_arm.matrix_world.inverted_safe() @ world_mats[f]
            pb.matrix = desired_arm
            view_layer.update()

            if rot_prop == "rotation_quaternion":
                q = pb.rotation_quaternion.copy()
                if prev_quat is not None and q.dot(prev_quat) < 0.0:
                    q = -q
                    pb.rotation_quaternion = q
                prev_quat = q

            pb.keyframe_insert("location", frame=f)
            pb.keyframe_insert(rot_prop, frame=f)
            pb.keyframe_insert("scale", frame=f)

        # 5. Mede erro maximo real em espaco de mundo apos o bake
        max_world_error = 0.0
        for f in frames:
            scene.frame_set(f)
            ev_arm = arm.evaluated_get(context.evaluated_depsgraph_get())
            cur_world = ev_arm.matrix_world @ ev_arm.pose.bones[bone_name].matrix
            ref_world = world_mats[f]
            pos_err = float((cur_world.translation - ref_world.translation).length)
            rot_err = max(abs(float(cur_world[r][c] - ref_world[r][c])) for r in range(3) for c in range(3))
            max_world_error = max(max_world_error, pos_err, rot_err)

    refresh_frame(scene)
    return {
        "active_action": active_action.name,
        "bone": bone_name,
        "window": [f_start, f_end],
        "new_parent": parent_obj.name if parent_obj is not None else None,
        "new_parent_bone": new_parent_bone,
        "updated_constraints": updated_constraints,
        "created_constraint": created_constraint,
        "max_world_error": round(max_world_error, 6),
    }
