"""Análise de fases de golpe (windup, bote, impacto, hit-stop) e derivação não destrutiva de timing."""
from __future__ import annotations

import math

import bpy

from .common import _action_keyed_frames, _armature, _context, _parse_mapping, _resolve_bone, _restore_frame, _world_point, rig_to_edit
from .fixes.action_utils import assign_action_with_slot, handles_of, hold_outside, key_at, split_curve, without_modifiers
from .rig_resolver import resolve_rig
from .sampler import iter_action_fcurves, scene_span


STRIKE_TEXT = "ML_Golpe"


def _action_fcurves(action, slot=None):
    yield from iter_action_fcurves(action, slot)


def _strike_target(arm, name: str):
    """O alvo do golpe, objeto da cena ou osso do rig, como função que diz onde ele está agora."""
    obj, bone = bpy.data.objects.get(name), arm.pose.bones.get(name)
    if obj is None and bone is None:
        raise RuntimeError(f"Nao existe objeto nem osso '{name}', que esta em Objeto alvo opcional: corrija o nome ou limpe o campo")
    return (lambda: obj.matrix_world.translation.copy()) if obj is not None else (lambda: _world_point(arm, bone))


def _strike_samples(context, arm, roles, target=None):
    scene = context.scene
    if arm is None:
        raise RuntimeError("Selecione um armature")
    action = arm.animation_data.action if arm.animation_data else None
    if action is None:
        raise RuntimeError("Armature sem Action ativa")
    mapping = _parse_mapping(scene.motion_lens_bone_map)
    rig_map = resolve_rig(arm, mapping)
    bones = {r: _resolve_bone(arm, r, mapping, rig_map=rig_map) for r in roles}
    missing = [r for r, b in bones.items() if b is None]
    if missing:
        raise RuntimeError("Ossos nao encontrados: " + ", ".join(missing))
    start, end = scene_span(arm.animation_data)
    frames = list(range(math.floor(start), math.ceil(end) + 1))
    data = {r: [] for r in roles}
    aim = []
    with _restore_frame(scene):
        for f in frames:
            scene.frame_set(f)
            context.view_layer.update()
            for r, b in bones.items():
                data[r].append(_world_point(arm, b).copy())
            if target is not None:
                aim.append(target())
    return frames, data, aim


def analyze_strike(context=None):
    """Mede o golpe: candidato de contato, duração do bote, aceleração até o contato e hit-stop."""
    context = _context(context)
    scene = context.scene
    arm = _armature(context)
    eff = [s.strip() for s in scene.motion_lens_strike_effectors.split(",") if s.strip()]
    if not eff:
        raise RuntimeError("Informe ao menos um efetor do golpe")
    roles = list(dict.fromkeys(eff + ["Hips", "Head"]))
    target_name = getattr(scene, "motion_lens_strike_target", "").strip()
    target = _strike_target(arm, target_name) if target_name and arm is not None else None
    frames, data, aim = _strike_samples(context, arm, roles, target)
    n = len(frames)
    if n < 4:
        raise RuntimeError("Intervalo da cena curto demais")

    speed = [0.0] + [sum((data[r][i] - data[r][i - 1]).length for r in eff) / len(eff) for i in range(1, n)]

    if target is not None:
        gap = [min((data[r][i] - aim[i]).length for r in eff) for i in range(n)]
        contact_i = min(range(n), key=lambda i: gap[i])
        windup_i = max(range(0, max(1, contact_i)), key=lambda i: gap[i])
        contact_status = "ALVO_GEOMETRICO"
        how = f"menor distancia ao alvo '{target_name}' ({gap[contact_i]:.3f} m)"
    elif len(eff) >= 2:
        gap = [(data[eff[0]][i] - data[eff[1]][i]).length for i in range(n)]
        open_i = max(range(n), key=lambda i: gap[i])
        after = range(open_i, n)
        contact_i = min(after, key=lambda i: gap[i]) if open_i < n - 1 else min(range(n), key=lambda i: gap[i])
        windup_i = max(range(0, contact_i + 1), key=lambda i: gap[i])
        contact_status = "CANDIDATO"
        how = f"menor distancia entre {eff[0]} e {eff[1]} ({gap[contact_i]:.3f} m)"
    else:
        peak_i = max(range(n), key=lambda i: speed[i])
        # A velocidade de um quadro é a do passo que chega nele: a mão encosta no último antes da queda, não no já freado
        contact_i = next((i - 1 for i in range(peak_i + 1, n) if speed[i] < speed[peak_i] * 0.35), n - 1)
        windup_i = max((i for i in range(0, peak_i) if speed[i] < speed[peak_i] * 0.15), default=0)
        contact_status = "CANDIDATO"
        how = f"ultimo quadro antes de {eff[0]} frear, depois do pico"

    strike = max(1, contact_i - windup_i)
    peak = max(speed[windup_i:contact_i + 1] or [0.0])
    mean = sum(speed[windup_i + 1:contact_i + 1]) / max(1, contact_i - windup_i)
    last = speed[contact_i]
    accel = last / mean if mean > 1e-6 else 0.0
    hold_speed = scene.motion_lens_hold_speed
    hold = 0
    for i in range(contact_i + 1, n):
        if speed[i] > hold_speed:
            break
        hold += 1

    fwd = [(data["Head"][i] - data["Hips"][i]).y for i in range(n)]
    turns = 0
    prev = 0
    for i in range(1, windup_i + 1):
        d = fwd[i] - fwd[i - 1]
        s = 1 if d > 0.004 else (-1 if d < -0.004 else 0)
        if s and prev and s != prev:
            turns += 1
        if s:
            prev = s

    t_strike, t_hold = scene.motion_lens_strike_frames, scene.motion_lens_hold_frames
    fps = scene.render.fps / max(scene.render.fps_base, 1e-8)
    verdicts = []
    if strike > t_strike:
        verdicts.append(("LENTO", f"o bote dura {strike} frames ({strike / fps:.2f} s); alvo ate {t_strike}. Encurte o trecho f{frames[windup_i]}-f{frames[contact_i]}."))
    else:
        verdicts.append(("OK", f"bote em {strike} frames ({strike / fps:.2f} s; alvo ate {t_strike})."))
    if accel < 1.0:
        verdicts.append(("SEM ACELERACAO", f"a mao chega ao contato mais devagar que a media do bote ({accel:.2f}x). Golpe forte acelera ate o contato."))
    else:
        verdicts.append(("OK", f"acelera ate o contato ({accel:.2f}x a media)."))
    if hold < t_hold:
        verdicts.append(("SEM PAUSA", f"{hold} frame(s) ({hold / fps:.2f} s) abaixo do limiar depois do candidato; alvo {t_hold}. Nao equivale a hit-stop do jogo."))
    else:
        verdicts.append(("OK", f"pausa {hold} frames ({hold / fps:.2f} s) depois do candidato."))
    if turns > 1:
        verdicts.append(("ANTECIPACAO DUPLA", f"o tronco muda de sentido {turns} vezes antes do bote; a preparacao fica diluida."))

    act_name = arm.animation_data.action.name if arm.animation_data and arm.animation_data.action else "-"
    lines = [
        "MOTION LENS - GOLPE",
        f"Action: {act_name} | frames {frames[0]}..{frames[-1]} | {fps:.0f} FPS",
        f"{contact_status} de contato: f{frames[contact_i]} ({how})",
        f"Inicio do bote (pose mais aberta/carregada): f{frames[windup_i]}",
        f"Velocidade dos efetores: pico {peak:.3f} m/frame ({peak * fps:.3f} m/s), media {mean:.3f} m/frame ({mean * fps:.3f} m/s), no candidato {last:.3f} m/frame ({last * fps:.3f} m/s)",
        "",
    ]
    lines += [f"[{v[0]}] {v[1]}" for v in verdicts]
    lines += [
        "",
        "LIMITES: CANDIDATO inferido quando sem alvo geometrico. Mede apenas tempo e velocidade; nao julga pose, silhueta nem estilo.",
    ]
    text = "\n".join(lines)
    block = bpy.data.texts.get(STRIKE_TEXT) or bpy.data.texts.new(STRIKE_TEXT)
    block.clear()
    block.write(text)
    return {
        "contact": frames[contact_i],
        "contact_status": contact_status,
        "windup": frames[windup_i],
        "strike": strike,
        "accel": accel,
        "hold": hold,
        "turns": turns,
        "frames": frames,
        "fps": fps,
        "text": text,
    }


def apply_impact(context=None):
    """Cria '<action>_impacto' com o bote reduzido ao alvo, aceleração até o contato e hit-stop."""
    context = _context(context)
    scene = context.scene
    arm = rig_to_edit(context)
    src = arm.animation_data.action if arm.animation_data else None
    if src is None:
        raise RuntimeError("Armature sem action")
    original_action = src
    original_slot = getattr(arm.animation_data, "action_slot", None)
    original_frame = scene.frame_current
    original_subframe = scene.frame_subframe
    original_range = (scene.frame_start, scene.frame_end)
    info = analyze_strike(context)
    keys = sorted(_action_keyed_frames(src, original_slot))
    if len(keys) < 2:
        raise RuntimeError("A action precisa de pelo menos 2 keyframes")
    contact = min(keys, key=lambda k: abs(k - info["contact"]))
    before = [k for k in keys if k < contact]
    if not before:
        raise RuntimeError(f"Nao ha keyframe antes do contato f{contact}")
    windup = min(before, key=lambda k: abs(k - info["windup"]))
    strike, hold = scene.motion_lens_strike_frames, scene.motion_lens_hold_frames
    new_contact = windup + strike
    delta = new_contact - contact
    dst = None

    def source_frame(i):
        """De que quadro da fonte sai o quadro i do bote novo. Quem já chega acelerando só é encurtado; os outros ganham a aceleração."""
        u = i / strike
        return windup + (contact - windup) * (u if info["accel"] >= 1.0 or i in (0, strike) else 2.0 ** (10.0 * (u - 1.0)))

    try:
        src.use_fake_user = True                # sem usuário, o Blender a descartaria ao salvar
        dst = src.copy()
        base = src.name + "_impacto"
        suffix = 1
        name = base
        while bpy.data.actions.get(name) not in (None, dst):
            name = f"{base}_{suffix:02d}"
            suffix += 1
        dst.name = name
        dst.use_fake_user = True
        curves = [fc for fc in _action_fcurves(dst, original_slot) if len(fc.keyframe_points) > 1]      # com uma chave só, está parada
        with without_modifiers(curves):
            for fc in curves:
                # Todo canal ganha chave no início e no contato: sem ela, o que desliza de ponta a ponta não pararia na segurada
                split_curve(fc, windup)
                split_curve(fc, contact)
                keys, before = fc.keyframe_points, handles_of(fc)
                key_at(fc, windup).handle_left_type = key_at(fc, contact).handle_right_type = 'FREE'
                hold_val = fc.evaluate(contact)
                between = [i for i, k in enumerate(keys) if windup + 1e-3 < k.co.x < contact - 1e-3]
                # Chaves no meio do bote (animação assada): ele é refeito quadro a quadro, para nenhuma cair em quadro quebrado
                rush = {windup + i: fc.evaluate(source_frame(i)) for i in range(1, strike)} if between else {}
                for i in reversed(between):
                    keys.remove(keys[i], fast=True)
                for k in keys:
                    if k.co.x > windup + 1e-3:
                        k.co.x += delta + hold
                        k.handle_left.x += delta + hold
                        k.handle_right.x += delta + hold
                if hold:
                    keys.insert(new_contact, hold_val, options={'FAST'})
                    key_at(fc, new_contact).interpolation = 'CONSTANT'
                for f, value in rush.items():
                    keys.insert(f, value, options={'FAST'})
                for f in (windup, *rush):
                    k = key_at(fc, f)
                    if f != windup or k.interpolation != 'CONSTANT':        # pose segurada até o contato continua segurada
                        k.interpolation = 'BEZIER' if between else 'EXPO'
                        k.easing = 'AUTO' if between else 'EASE_IN'
                    k.handle_right_type = 'AUTO_CLAMPED'
                    if f != windup:
                        k.handle_left_type = 'AUTO_CLAMPED'
                fc.update()
                hold_outside(fc, before, windup, contact, delta + hold)
        assign_action_with_slot(arm, dst, original_slot)
        return {
            "action": dst.name,
            "windup": windup,
            "contact": new_contact,
            "hold_end": new_contact + hold,
            "old_contact": contact,
            "contact_status": info["contact_status"],
        }
    except Exception:
        assign_action_with_slot(arm, original_action, original_slot)
        if dst is not None and dst.name in bpy.data.actions:
            bpy.data.actions.remove(dst)
        raise
    finally:
        scene.frame_start, scene.frame_end = original_range
        scene.frame_set(original_frame, subframe=original_subframe)
