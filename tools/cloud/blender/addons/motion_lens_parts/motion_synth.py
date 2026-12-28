"""Gerador procedural de blocking inicial (idle, walk, run, jump, strike) em NumPy + bridge Blender.

Objetivo: permitir que uma IA gere uma Action base coerente (com antecipacao, arcos,
overlap, contra-rotacao e parabola fisica no salto) diretamente em um rig sem animacao,
para depois refinar com `ai-run`, `spring-bake`, `squash-create` e enviar ao criador.
"""
from __future__ import annotations

import math
from typing import Any

import numpy as np


SYNTH_PRESETS: dict[str, dict[str, Any]] = {
    "idle": {
        "duration_s": 2.0,
        "loop": True,
        "description": "Respiracao viva em loop fechado com transferencia sutil de peso e atraso de cabeca/bracos",
    },
    "walk": {
        "duration_s": 1.0,
        "loop": True,
        "description": "Ciclo de caminhada com contra-rotacao quadril/peito, arco do quadril e balanco oposto",
    },
    "run": {
        "duration_s": 0.65,
        "loop": True,
        "description": "Ciclo de corrida com fase aerea curta, inclinacao frontal e amplitude maior",
    },
    "jump": {
        "duration_s": 1.25,
        "loop": False,
        "description": "Agachamento de antecipacao, impulso, parabola exata sob gravidade e pouso absorvido",
    },
    "strike": {
        "duration_s": 0.9,
        "loop": False,
        "description": "Preparacao/recuo, bote acelerado, impacto com hit-stop e retorno a guarda",
    },
}

JULGAMENTO_TEXT = "a ferramenta gera o blocking base e mede; quem aprova ou reprova e o criador"


def _euler_xyz_to_quat(rx: float, ry: float, rz: float) -> tuple[float, float, float, float]:
    """Euler XYZ (rad) -> quaternion unitario (w, x, y, z)."""
    cx, sx = math.cos(rx * 0.5), math.sin(rx * 0.5)
    cy, sy = math.cos(ry * 0.5), math.sin(ry * 0.5)
    cz, sz = math.cos(rz * 0.5), math.sin(rz * 0.5)
    w = cx * cy * cz + sx * sy * sz
    x = sx * cy * cz - cx * sy * sz
    y = cx * sy * cz + sx * cy * sz
    z = cx * cy * sz - sx * sy * cz
    n = math.sqrt(w * w + x * x + y * y + z * z) or 1.0
    return (w / n, x / n, y / n, z / n)


def _smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge1 <= edge0:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def synthesize_motion_curves(
    preset: str,
    fps: float = 24.0,
    start_frame: int = 1,
    duration_s: float | None = None,
    amplitude: float = 1.0,
    body_scale: float = 1.0,
    gravity: float = 9.81,
    root_motion_speed: float = 0.0,
) -> dict[str, Any]:
    """Gera curvas locais em NumPy puro por papel de osso (Hips, Spine, Chest, Head, bracos, pernas).

    Retorna:
      - `frames`: lista de inteiros
      - `bones`: dict[role, {"location": (N, 3), "rotation_euler": (N, 3), "rotation_quaternion": (N, 4)}]
      - `contacts`: dict[role, list[int]] (quadros com pe plantado esperados)
      - `hit_frames`: list[int] (quadros de impacto/contato chave)
      - `meta`: resumo de parametros e regras aplicadas
    """
    key = (preset or "").strip().lower()
    if key not in SYNTH_PRESETS:
        raise ValueError(f"Preset desconhecido '{preset}'. Disponiveis: {', '.join(sorted(SYNTH_PRESETS))}")
    fps_f = max(1.0, float(fps))
    dur = float(duration_s) if duration_s is not None else float(SYNTH_PRESETS[key]["duration_s"])
    if dur <= 0.1:
        raise ValueError("duration_s precisa ser maior que 0.1 s")
    amp = max(0.05, float(amplitude))
    scale = max(0.05, float(body_scale))
    grav = max(0.5, float(gravity))

    n = max(4, int(round(dur * fps_f)) + 1)
    frames = [int(start_frame) + i for i in range(n)]
    times = np.linspace(0.0, dur, n, dtype=np.float64)
    u_arr = times / dur

    roles = (
        "Hips", "Spine", "Chest", "Head",
        "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand",
        "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot",
    )
    locs: dict[str, np.ndarray] = {r: np.zeros((n, 3), dtype=np.float64) for r in roles}
    euls: dict[str, np.ndarray] = {r: np.zeros((n, 3), dtype=np.float64) for r in roles}
    contacts: dict[str, list[int]] = {"LeftFoot": [], "RightFoot": []}
    hit_frames: list[int] = []

    if key == "idle":
        for i, u in enumerate(u_arr):
            ph = 2.0 * math.pi * u
            locs["Hips"][i] = (0.015 * amp * scale * math.sin(ph), 0.0, 0.012 * amp * scale * math.sin(2.0 * ph))
            euls["Hips"][i] = (0.015 * amp * math.sin(ph), 0.02 * amp * math.sin(ph), 0.03 * amp * math.cos(ph))
            euls["Spine"][i] = (0.025 * amp * math.sin(ph - 0.35), 0.0, -0.02 * amp * math.cos(ph - 0.35))
            euls["Chest"][i] = (0.03 * amp * math.sin(ph - 0.6), 0.0, -0.02 * amp * math.cos(ph - 0.6))
            euls["Head"][i] = (-0.02 * amp * math.sin(ph - 0.9), 0.0, 0.035 * amp * math.sin(ph - 0.8))
            euls["LeftArm"][i] = (0.05 * amp * math.sin(ph - 0.5), 0.0, 0.03 * amp * math.sin(ph))
            euls["RightArm"][i] = (0.05 * amp * math.sin(ph - 0.5 + 0.25), 0.0, -0.03 * amp * math.sin(ph + 0.25))
            euls["LeftForeArm"][i] = (0.04 * amp * math.sin(ph - 0.9), 0.0, 0.0)
            euls["RightForeArm"][i] = (0.04 * amp * math.sin(ph - 0.65), 0.0, 0.0)
        contacts["LeftFoot"] = list(frames)
        contacts["RightFoot"] = list(frames)

    elif key in ("walk", "run"):
        is_run = key == "run"
        hip_bob = (0.055 if is_run else 0.028) * amp * scale
        hip_sway = (0.025 if is_run else 0.018) * amp * scale
        leg_swing = (0.85 if is_run else 0.52) * amp
        knee_bend = (1.15 if is_run else 0.68) * amp
        arm_swing = (0.90 if is_run else 0.48) * amp
        torso_lean = (0.22 if is_run else 0.06) * amp
        twist = (0.20 if is_run else 0.12) * amp

        for i, u in enumerate(u_arr):
            ph = 2.0 * math.pi * u
            t = times[i]
            fwd_y = -float(root_motion_speed) * t
            bob = hip_bob * (-math.cos(2.0 * ph) if is_run else math.sin(2.0 * ph - math.pi * 0.5))
            locs["Hips"][i] = (hip_sway * math.sin(ph), fwd_y, bob)
            euls["Hips"][i] = (torso_lean * 0.35, 0.04 * amp * math.sin(ph), twist * math.sin(ph))
            euls["Spine"][i] = (torso_lean * 0.45, -0.03 * amp * math.sin(ph), -twist * 0.8 * math.sin(ph - 0.2))
            euls["Chest"][i] = (torso_lean * 0.35, -0.02 * amp * math.sin(ph), -twist * 1.1 * math.sin(ph - 0.3))
            euls["Head"][i] = (-torso_lean * 0.55 + 0.03 * amp * math.sin(2.0 * ph - 0.5), 0.0, 0.04 * amp * math.sin(ph - 0.5))

            left_leg = leg_swing * math.sin(ph)
            right_leg = -left_leg
            left_knee = knee_bend * max(0.0, math.sin(ph + 0.7))
            right_knee = knee_bend * max(0.0, math.sin(ph + math.pi + 0.7))

            euls["LeftUpLeg"][i] = (left_leg, 0.0, 0.0)
            euls["RightUpLeg"][i] = (right_leg, 0.0, 0.0)
            euls["LeftLeg"][i] = (-left_knee, 0.0, 0.0)
            euls["RightLeg"][i] = (-right_knee, 0.0, 0.0)
            euls["LeftFoot"][i] = (0.35 * left_knee - 0.2 * left_leg, 0.0, 0.0)
            euls["RightFoot"][i] = (0.35 * right_knee - 0.2 * right_leg, 0.0, 0.0)

            # Bracos em fase oposta as pernas com atraso leve no antebraco
            euls["LeftArm"][i] = (-arm_swing * math.sin(ph - 0.12), 0.0, 0.06 * amp)
            euls["RightArm"][i] = (arm_swing * math.sin(ph - 0.12), 0.0, -0.06 * amp)
            euls["LeftForeArm"][i] = ((0.65 if is_run else 0.32) * amp + 0.25 * amp * max(0.0, -math.sin(ph - 0.35)), 0.0, 0.0)
            euls["RightForeArm"][i] = ((0.65 if is_run else 0.32) * amp + 0.25 * amp * max(0.0, math.sin(ph - 0.35)), 0.0, 0.0)

            if not is_run:
                if math.sin(ph) <= -0.15:
                    contacts["LeftFoot"].append(frames[i])
                if math.sin(ph) >= 0.15:
                    contacts["RightFoot"].append(frames[i])
            else:
                if math.sin(ph) <= -0.75:
                    contacts["LeftFoot"].append(frames[i])
                if math.sin(ph) >= 0.75:
                    contacts["RightFoot"].append(frames[i])
        if frames:
            hit_frames = [frames[0], frames[n // 2]]

    elif key == "jump":
        # Fases em fracao de duracao:
        # [0.00, 0.22] antecipacao (agacha)
        # [0.22, 0.72] voo parabolico EXATO sob `grav`
        # [0.72, 0.86] pouso absorvido
        # [0.86, 1.00] assentamento
        t_takeoff = 0.22 * dur
        t_land = 0.72 * dur
        t_air = t_land - t_takeoff
        v0 = 0.5 * grav * t_air
        crouch_depth = min(0.28 * scale, 0.18 * scale * amp)
        takeoff_idx = min(n - 1, int(round(0.22 * (n - 1))))
        land_idx = min(n - 1, int(round(0.72 * (n - 1))))
        hit_frames = [frames[takeoff_idx], frames[land_idx]]

        for i, t in enumerate(times):
            u = u_arr[i]
            if t < t_takeoff:
                w = math.sin(math.pi * (t / max(t_takeoff, 1e-6)))
                z = -crouch_depth * w
                knee = 0.85 * amp * w
                lean = 0.35 * amp * w
                arm = -0.65 * amp * w
                contacts["LeftFoot"].append(frames[i])
                contacts["RightFoot"].append(frames[i])
            elif t <= t_land:
                dt_air = t - t_takeoff
                z = v0 * dt_air - 0.5 * grav * dt_air * dt_air
                air_u = dt_air / max(t_air, 1e-6)
                knee = 0.45 * amp * math.sin(math.pi * air_u)
                lean = 0.15 * amp * (1.0 - 2.0 * air_u)
                arm = 1.05 * amp * math.sin(math.pi * min(1.0, air_u * 1.15))
            else:
                dt_post = t - t_land
                post_dur = max(dur - t_land, 1e-6)
                p = dt_post / post_dur
                w = math.exp(-3.2 * p) * math.sin(math.pi * min(1.0, p * 1.5))
                z = -crouch_depth * 0.9 * max(0.0, w)
                knee = 0.80 * amp * max(0.0, w)
                lean = 0.28 * amp * max(0.0, w)
                arm = -0.35 * amp * max(0.0, w)
                contacts["LeftFoot"].append(frames[i])
                contacts["RightFoot"].append(frames[i])

            locs["Hips"][i] = (0.0, -float(root_motion_speed) * t, z)
            euls["Spine"][i] = (lean * 0.5, 0.0, 0.0)
            euls["Chest"][i] = (lean * 0.5, 0.0, 0.0)
            euls["Head"][i] = (-lean * 0.5, 0.0, 0.0)
            euls["LeftUpLeg"][i] = (-knee * 0.6, 0.0, 0.0)
            euls["RightUpLeg"][i] = (-knee * 0.6, 0.0, 0.0)
            euls["LeftLeg"][i] = (-knee, 0.0, 0.0)
            euls["RightLeg"][i] = (-knee, 0.0, 0.0)
            euls["LeftArm"][i] = (arm, 0.0, 0.12 * amp)
            euls["RightArm"][i] = (arm, 0.0, -0.12 * amp)
            euls["LeftForeArm"][i] = (0.35 * amp * _smoothstep(0.0, 0.25, u), 0.0, 0.0)
            euls["RightForeArm"][i] = (0.35 * amp * _smoothstep(0.0, 0.25, u), 0.0, 0.0)

    elif key == "strike":
        # [0.00, 0.34] windup/recuo, [0.34, 0.48] bote acelerado, [0.48, 0.58] hit-stop, [0.58, 1.00] retorno
        impact_idx = min(n - 1, int(round(0.48 * (n - 1))))
        hit_frames = [frames[impact_idx]]
        for i, u in enumerate(u_arr):
            if u < 0.34:
                p = _smoothstep(0.0, 0.34, u)
                twist = -0.65 * amp * p
                punch = -0.55 * amp * p
                shift_y = 0.09 * amp * scale * p
                lunge = -0.05 * amp * scale * p
            elif u < 0.48:
                raw = (u - 0.34) / 0.14
                # Aceleracao exponencial ate o contato (golpe forte!)
                p = 2.0 ** (8.0 * (raw - 1.0)) if raw > 0.0 else 0.0
                twist = (-0.65 + 1.45 * p) * amp
                punch = (-0.55 + 2.05 * p) * amp
                shift_y = (0.09 - 0.28 * p) * amp * scale
                lunge = (-0.05 + 0.10 * p) * amp * scale
            elif u < 0.58:
                # Hit-stop curto com micro-deriva viva
                micro = 0.015 * amp * math.sin((u - 0.48) / 0.10 * math.pi)
                twist = (0.80 + micro) * amp
                punch = (1.50 + micro) * amp
                shift_y = -0.19 * amp * scale
                lunge = 0.05 * amp * scale
            else:
                p = _smoothstep(0.58, 1.0, u)
                twist = 0.80 * amp * (1.0 - p)
                punch = 1.50 * amp * (1.0 - p)
                shift_y = -0.19 * amp * scale * (1.0 - p)
                lunge = 0.05 * amp * scale * (1.0 - p)

            locs["Hips"][i] = (0.0, shift_y, -0.04 * amp * scale * abs(twist))
            euls["Hips"][i] = (lunge * 0.5, 0.0, twist * 0.55)
            euls["Spine"][i] = (lunge * 0.6, 0.0, twist * 0.65)
            euls["Chest"][i] = (lunge * 0.6, 0.0, twist * 0.85)
            # Cabeca inicia o giro um pouco antes do impacto (eye/head-lead)
            euls["Head"][i] = (0.0, 0.0, -twist * 0.45)
            euls["RightArm"][i] = (punch, 0.0, -0.25 * amp * _smoothstep(0.2, 0.48, u) * (1.0 - _smoothstep(0.58, 1.0, u)))
            euls["RightForeArm"][i] = (0.75 * amp * (1.0 - max(0.0, min(1.0, punch / (1.5 * amp)))), 0.0, 0.0)
            euls["LeftArm"][i] = (-0.45 * amp * max(0.0, twist), 0.0, 0.18 * amp)
            euls["LeftForeArm"][i] = (0.55 * amp, 0.0, 0.0)
            euls["LeftUpLeg"][i] = (-0.25 * amp * abs(twist), 0.0, 0.0)
            euls["RightUpLeg"][i] = (0.20 * amp * abs(twist), 0.0, 0.0)
        contacts["LeftFoot"] = list(frames)
        contacts["RightFoot"] = list(frames)

    bones_out: dict[str, dict[str, np.ndarray]] = {}
    for role in roles:
        quats = np.array([_euler_xyz_to_quat(*euls[role][i]) for i in range(n)], dtype=np.float64)
        for i in range(1, n):
            if float(np.dot(quats[i], quats[i - 1])) < 0.0:
                quats[i] = -quats[i]
        bones_out[role] = {
            "location": locs[role],
            "rotation_euler": euls[role],
            "rotation_quaternion": quats,
        }

    return {
        "schema": "motion-lens.synth/1",
        "preset": key,
        "loop": bool(SYNTH_PRESETS[key]["loop"]),
        "fps": fps_f,
        "duration_s": dur,
        "frames": frames,
        "gravity": grav,
        "body_scale": scale,
        "bones": bones_out,
        "contacts": contacts,
        "hit_frames": hit_frames,
        "julgamento": JULGAMENTO_TEXT,
    }


def synthesize_action(
    context,
    obj,
    preset: str = "idle",
    duration_s: float | None = None,
    amplitude: float = 1.0,
    gravity: float = 9.81,
    root_motion_speed: float = 0.0,
    start_frame: int | None = None,
    action_name: str = "",
    activate: bool = True,
) -> dict[str, Any]:
    """Cria uma NOVA Action procedural no Blender (sem tocar na Action anterior)."""
    import bpy
    from .common import _context
    from .fixes.action_utils import assign_action_with_slot, refresh_frame, unique_action_name
    from .rig_resolver import resolve_rig

    context = _context(context)
    scene = context.scene
    if obj is None or obj.type != "ARMATURE":
        raise RuntimeError("synthesize_action requer uma Armature valida")

    fps = float(scene.render.fps) / max(float(scene.render.fps_base), 1e-8)
    f0 = int(scene.frame_start if start_frame is None else start_frame)
    rig_map = resolve_rig(obj)

    # Estima escala do corpo pelo tamanho entre Hips e Head (se existir)
    body_scale = 1.0
    hips_b = rig_map.bone_for("Hips")
    head_b = rig_map.bone_for("Head")
    if hips_b and head_b and hips_b in obj.data.bones and head_b in obj.data.bones:
        dist = (obj.data.bones[head_b].tail_local - obj.data.bones[hips_b].head_local).length
        if dist > 0.05:
            body_scale = float(dist / 0.75)

    data = synthesize_motion_curves(
        preset=preset,
        fps=fps,
        start_frame=f0,
        duration_s=duration_s,
        amplitude=amplitude,
        body_scale=body_scale,
        gravity=gravity,
        root_motion_speed=root_motion_speed,
    )

    if obj.animation_data is None:
        obj.animation_data_create()
    prev_action = obj.animation_data.action
    prev_slot = getattr(obj.animation_data, "action_slot", None)
    if prev_action is not None:
        prev_action.use_fake_user = True

    base_name = (action_name or "").strip() or f"{obj.name}_{preset.lower()}_synth"
    new_action = bpy.data.actions.new(unique_action_name(base_name))
    new_action.use_fake_user = True
    assign_action_with_slot(obj, new_action)

    frames = data["frames"]
    n = len(frames)
    mapped_bones: dict[str, str] = {}
    written_curves = 0

    try:
        for role, channels in data["bones"].items():
            bname = rig_map.control_for(role) or rig_map.bone_for(role)
            if not bname or bname not in obj.pose.bones:
                continue
            pb = obj.pose.bones[bname]
            mapped_bones[role] = bname
            esc = bpy.utils.escape_identifier(bname)

            if role == "Hips":
                loc_arr = channels["location"]
                for ax in range(3):
                    fc = new_action.fcurve_ensure_for_datablock(obj, f'pose.bones["{esc}"].location', index=ax)
                    fc.keyframe_points.add(n)
                    coords: list[float] = []
                    for i, f in enumerate(frames):
                        coords.append(float(f))
                        coords.append(float(loc_arr[i, ax]))
                    fc.keyframe_points.foreach_set("co", coords)
                    for kp in fc.keyframe_points:
                        kp.interpolation = "BEZIER"
                        kp.handle_left_type = "AUTO_CLAMPED"
                        kp.handle_right_type = "AUTO_CLAMPED"
                    fc.update()
                    written_curves += 1

            mode = pb.rotation_mode
            if mode == "QUATERNION":
                rot_arr = channels["rotation_quaternion"]
                prop, dim = "rotation_quaternion", 4
            elif mode == "AXIS_ANGLE":
                rot_arr = channels["rotation_quaternion"]
                prop, dim = "rotation_axis_angle", 4
            else:
                rot_arr = channels["rotation_euler"]
                prop, dim = "rotation_euler", 3

            for ax in range(dim):
                fc = new_action.fcurve_ensure_for_datablock(obj, f'pose.bones["{esc}"].{prop}', index=ax)
                fc.keyframe_points.add(n)
                coords = []
                for i, f in enumerate(frames):
                    if prop == "rotation_axis_angle":
                        w, x, y, z = (float(v) for v in rot_arr[i])
                        ang = 2.0 * math.acos(max(-1.0, min(1.0, w)))
                        s = math.sqrt(max(0.0, 1.0 - w * w))
                        aa = (ang, 0.0, 0.0, 1.0) if s < 1e-6 else (ang, x / s, y / s, z / s)
                        val = aa[ax]
                    else:
                        val = float(rot_arr[i, ax])
                    coords.append(float(f))
                    coords.append(val)
                fc.keyframe_points.foreach_set("co", coords)
                for kp in fc.keyframe_points:
                    kp.interpolation = "BEZIER"
                    kp.handle_left_type = "AUTO_CLAMPED"
                    kp.handle_right_type = "AUTO_CLAMPED"
                fc.update()
                written_curves += 1
    except Exception:
        assign_action_with_slot(obj, prev_action, prev_slot)
        bpy.data.actions.remove(new_action)
        raise

    if not activate:
        assign_action_with_slot(obj, prev_action, prev_slot)
    refresh_frame(scene)

    return {
        "schema": data["schema"],
        "preset": data["preset"],
        "object": obj.name,
        "active_action": obj.animation_data.action.name if obj.animation_data.action else "",
        "created_action": new_action.name,
        "loop": data["loop"],
        "fps": data["fps"],
        "frames": [frames[0], frames[-1]],
        "mapped_bones": mapped_bones,
        "written_curves": written_curves,
        "contacts": data["contacts"],
        "hit_frames": data["hit_frames"],
        "julgamento": JULGAMENTO_TEXT,
    }


__all__ = ["JULGAMENTO_TEXT", "SYNTH_PRESETS", "synthesize_action", "synthesize_motion_curves"]
