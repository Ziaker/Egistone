"""Utilitários não destrutivos de manipulação de Actions e FCurves (Blender 5.x Layered Actions)."""
from __future__ import annotations

from contextlib import contextmanager
import math
import re
from typing import Any

import bpy
from mathutils import Vector

from ..models import Issue, RigMap
from ..sampler import iter_action_fcurves


def unique_action_name(base: str) -> str:
    if bpy.data.actions.get(base) is None:
        return base
    idx = 1
    while bpy.data.actions.get(f"{base}_{idx:02d}") is not None:
        idx += 1
    return f"{base}_{idx:02d}"


def assign_action_with_slot(arm, action, preferred_slot=None) -> Any:
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = action
    if action is None:
        try:
            arm.animation_data.action_slot = None
        except Exception:
            pass
        return None
    slots = list(getattr(action, "slots", ()))
    chosen = None
    if preferred_slot is not None:
        pref_id = getattr(preferred_slot, "identifier", None)
        chosen = next((s for s in slots if getattr(s, "identifier", None) == pref_id), None)
    if chosen is None:              # ao receber a Action, o Blender já liga o slot que é deste objeto, quando há um
        chosen = arm.animation_data.action_slot
    if chosen is None and slots:
        obj_slots = [s for s in slots if getattr(s, "target_id_type", "OBJECT") in ("OBJECT", "UNSPECIFIED")]
        # Para um rig, o slot que tem ossos: o primeiro pode ser o da câmera
        posing = [s for s in obj_slots if any(fc.data_path.startswith("pose.") for fc in iter_action_fcurves(action, s))] if getattr(arm, "pose", None) else []
        chosen = (posing or obj_slots or slots)[0]
    if chosen is not None:
        try:
            arm.animation_data.action_slot = chosen
        except Exception:
            pass
    return chosen


def clone_active_action(arm, suffix: str = "ML_Fix") -> tuple[Any, Any, Any]:
    """Clona a Action ativa do armature sem alterar a original.
    Retorna (source_action, source_slot, cloned_action).
    """
    if arm is None or arm.animation_data is None or arm.animation_data.action is None:
        raise RuntimeError("Selecione um armature com Action ativa")
    src = arm.animation_data.action
    src_slot = getattr(arm.animation_data, "action_slot", None)
    src.use_fake_user = True                    # sem usuário, o Blender a descartaria ao salvar
    cloned = src.copy()
    cloned.name = unique_action_name(f"{src.name}_{suffix}")
    cloned.use_fake_user = True
    return src, src_slot, cloned


def material_actions(arm) -> list[tuple[str, str, str, str | None]]:
    """(material, grupo de nós, Action, slot) do que está ativo nos shaders do rig: é o que desfazer uma correção de cor precisa
    devolver. O grupo é vazio quando a Action é a do próprio material."""
    from ..color_analysis import discover_color_sources

    out = []
    for info in discover_color_sources(arm).get("animated_materials", ()):
        mat, tree = info["material"], info["tree"]
        ad = tree.animation_data
        out.append((mat.name, "" if tree == mat.node_tree else tree.name, ad.action.name, getattr(ad.action_slot, "identifier", None)))
    return out


def restore_material_actions(saved: list[tuple[str, str, str, str | None]]) -> None:
    """Devolve aos shaders as Actions de `material_actions` e apaga os clones que tinham entrado no lugar delas."""
    for mat_name, group, action_name, slot_id in saved:
        mat, source = bpy.data.materials.get(mat_name), bpy.data.actions.get(action_name)
        tree = bpy.data.node_groups.get(group) if group else getattr(mat, "node_tree", None)
        ad = getattr(tree, "animation_data", None)
        if ad is None or source is None or ad.action == source:
            continue
        clone = ad.action
        assign_action_with_slot(tree, source, next((s for s in source.slots if s.identifier == slot_id), None))
        if clone is not None and clone.users <= int(clone.use_fake_user):
            bpy.data.actions.remove(clone)


_POSE_CHANNELS = ("location", "rotation_quaternion", "rotation_euler", "rotation_axis_angle", "scale")


def pose_values(arm) -> dict[str, tuple[str, str, tuple]]:
    """A pose como está agora, por canal. Osso sem chave só volta a ela se alguém a guardar: a Action original não a tem."""
    return {pb.path_from_id(name): (pb.name, name, tuple(getattr(pb, name))) for pb in arm.pose.bones for name in _POSE_CHANNELS}


def restore_pose(arm, saved: dict[str, tuple[str, str, tuple]]) -> None:
    for bone, name, value in saved.values():
        if bone in arm.pose.bones:
            setattr(arm.pose.bones[bone], name, value)


def refresh_frame(scene) -> None:
    """Reavalia a cena no quadro em que ela está, sem perder a fração dele."""
    scene.frame_set(scene.frame_current, subframe=scene.frame_subframe)


def played_values(action, slot, first: int, last: int) -> dict[tuple[str, int], list[float]]:
    """O que cada curva vale em cada quadro: duas Actions com os mesmos valores tocam igual, mesmo com chaves diferentes."""
    return {(fc.data_path, fc.array_index): [round(fc.evaluate(f), 5) for f in range(first, last + 1)] for fc in iter_action_fcurves(action, slot)}


@contextmanager
def without_modifiers(curves):
    """Lê só as chaves: gravar nelas o valor que já passou por um modificador da curva o aplicaria duas vezes."""
    active = [m for fc in curves for m in fc.modifiers if not m.mute]
    for m in active:
        m.mute = True
    try:
        yield
    finally:
        for m in active:
            m.mute = False


def key_at(fc, x: float):
    return next((k for k in fc.keyframe_points if abs(k.co.x - x) < 1e-3), None)


def handles_of(fc) -> dict[float, tuple[Vector, Vector]]:
    """Para onde aponta cada alça, contado da própria chave."""
    return {k.co.x: (k.handle_left - k.co, k.handle_right - k.co) for k in fc.keyframe_points}


def hold_outside(fc, before: dict[float, tuple[Vector, Vector]], first: float, last: float, shift: float = 0.0) -> None:
    """Fora de first a last, as alças voltam ao que `handles_of` leu; as chaves de last em diante andaram `shift` quadros.

    O Blender suaviza em cadeia as alças automáticas vizinhas: mexer numa chave muda o desenho de trechos longe dela.
    """
    for _ in range(len(before)):
        moved = []
        for x, (left, right) in before.items():
            k = key_at(fc, x if x < last - 1e-3 else x + shift)
            if k is None or first + 1e-3 < x < last - 1e-3:
                continue
            now = k.handle_left - k.co, k.handle_right - k.co
            wanted = left if x < first + 1e-3 or x > last + 1e-3 else now[0], right if x > last - 1e-3 or x < first - 1e-3 else now[1]
            if max((a - b).length for a, b in zip(now, wanted)) > 1e-5:
                moved.append((k, *wanted))
        if not moved:
            break
        for k, left, right in moved:
            k.handle_left_type = k.handle_right_type = 'FREE'
            k.handle_left, k.handle_right = k.co + left, k.co + right
        fc.update()


def _split_bezier(k0, k1, x: float) -> tuple[Vector, Vector, Vector, Vector]:
    """As alças que cortam em x o trecho entre duas chaves sem mudar o desenho: a de k0, as duas da chave nova e a de k1."""
    p0, p1, p2, p3 = (Vector(v) for v in (k0.co, k0.handle_right, k1.handle_left, k1.co))
    reach = abs(p1.x - p0.x) + abs(p3.x - p2.x)
    if reach > p3.x - p0.x:                     # alças que se cruzam: o Blender as encurta ao avaliar
        fit = (p3.x - p0.x) / reach
        p1, p2 = p0.lerp(p1, fit), p3.lerp(p2, fit)
    low, high = 0.0, 1.0
    for _ in range(40):
        t = (low + high) / 2.0
        a, b, c = p0.lerp(p1, t), p1.lerp(p2, t), p2.lerp(p3, t)
        d, e = a.lerp(b, t), b.lerp(c, t)
        low, high = (t, high) if d.lerp(e, t).x < x else (low, t)
    return a, d, e, c


def _bake_easing(fc, i: int, x: float) -> None:
    """Assa o trecho da chave i, de EXPO, BACK e as outras acelerações prontas: metade de uma delas não é outra do mesmo tipo."""
    keys = fc.keyframe_points
    start, end = keys[i].co.x, keys[i + 1].co.x
    values = {f: fc.evaluate(f) for f in sorted({x, *range(math.floor(start) + 1, math.ceil(end))})}
    keys[i].handle_left_type = keys[i + 1].handle_right_type = 'FREE'       # o lado de fora fica como estava
    for f, value in values.items():
        keys.insert(f, value, options={'FAST'})
    for k in keys[i:i + len(values) + 1]:
        k.interpolation = 'BEZIER'
        k.handle_right_type = 'AUTO_CLAMPED'
    for k in keys[i + 1:i + len(values) + 2]:
        k.handle_left_type = 'AUTO_CLAMPED'
    fc.update()


def split_curve(fc, x: float) -> None:
    """Põe uma chave em x sem mudar o desenho da curva nem a interpolação que o animador escolheu."""
    if key_at(fc, x) is not None:
        return
    keys, before = fc.keyframe_points, handles_of(fc)
    after = sum(k.co.x < x for k in keys)       # posição da chave nova
    if 0 < after < len(keys) and keys[after - 1].interpolation not in ('CONSTANT', 'LINEAR', 'BEZIER'):
        first, last = keys[after - 1].co.x, keys[after].co.x
        _bake_easing(fc, after - 1, x)
        hold_outside(fc, before, first, last)
        return
    value = fc.evaluate(x)
    around = [keys[i] for i in (after - 1, after) if 0 <= i < len(keys)]
    for k in around:                            # alça automática mudaria com a vizinha nova, e o trecho do outro lado também
        k.handle_left_type = k.handle_right_type = 'FREE'
    source = around[0]
    shape = {name: getattr(source, name) for name in ("interpolation", "easing", "amplitude", "back", "period")}
    cut = _split_bezier(*around, x) if len(around) == 2 and shape["interpolation"] == 'BEZIER' else None
    keys.insert(x, value, options={'FAST'})
    new = keys[after]
    for name, value in shape.items():
        setattr(new, name, value)
    if cut:
        new.handle_left_type = new.handle_right_type = 'FREE'
        keys[after - 1].handle_right, new.handle_left, new.handle_right, keys[after + 1].handle_left = cut
    fc.update()
    hold_outside(fc, before, keys[max(after - 1, 0)].co.x, keys[min(after + 1, len(keys) - 1)].co.x)


def rewrite_window(fc, values: dict[int, float]) -> bool:
    """Troca a curva do primeiro ao último quadro de `values`; fora deles ela fica com o desenho e a interpolação de antes.

    Diz se mudou alguma coisa.
    """
    if all(abs(fc.evaluate(f) - v) <= 1e-7 for f, v in values.items()):
        return False
    first, last = min(values), max(values)
    split_curve(fc, first)
    split_curve(fc, last)
    keys, before = fc.keyframe_points, handles_of(fc)
    key_at(fc, first).handle_left_type = key_at(fc, last).handle_right_type = 'FREE'
    for i in reversed(range(len(keys))):
        if first + 1e-3 < keys[i].co.x < last - 1e-3:
            keys.remove(keys[i], fast=True)
    for f, value in values.items():
        if first < f < last:
            keys.insert(f, value, options={'FAST'})
    for f, value in values.items():
        k = key_at(fc, f)
        rise = value - k.co.y
        k.co.y = value
        if f > first:
            k.handle_left_type = 'AUTO_CLAMPED'
        else:
            k.handle_left.y += rise
        if f < last:
            k.interpolation = 'BEZIER'
            k.handle_right_type = 'AUTO_CLAMPED'
        else:
            k.handle_right.y += rise
    fc.update()
    hold_outside(fc, before, first, last)
    return True


def quat_side(curves, path: str, a: float, b: float) -> float:
    """-1 se o quaternion de `path` troca de sinal entre os quadros a e b: q e -q são a mesma pose."""
    dot = sum(fc.evaluate(a) * fc.evaluate(b) for fc in curves if fc.data_path == path)
    return -1.0 if dot < 0.0 else 1.0


def repeated_pose(curves, first: int, last: int) -> list[float]:
    """O valor de cada curva em `last` que repete a pose de `first`, contando que uma volta inteira de Euler e o quaternion
    de sinal trocado são a mesma pose."""
    out = []
    for fc in curves:
        value = fc.evaluate(first)
        if fc.data_path.endswith("rotation_quaternion"):
            value *= quat_side(curves, fc.data_path, first, last)
        elif fc.data_path.endswith("rotation_euler") or fc.data_path.endswith("rotation_axis_angle") and fc.array_index == 0:
            value += round((fc.evaluate(last) - value) / math.tau) * math.tau
        out.append(value)
    return out


def get_bone_fcurves(action, bone_name: str, prop_filter: str | None = None, slot=None) -> list[Any]:
    prefix = f'pose.bones["{bone_name}"].'
    result = []
    for fc in iter_action_fcurves(action, slot):
        dp = getattr(fc, "data_path", "")
        if not dp.startswith(prefix):
            continue
        prop = dp[len(prefix):]
        if prop_filter is None or prop == prop_filter:
            result.append(fc)
    return result


def _expand_with_limb_ancestors(arm, action, slot, seed_bones: list[str], expand_ancestors: bool, rig_map: RigMap) -> list[str]:
    """Para pops/arcos na extremidade de um membro FK (ex.: LeftHand), inclui ancestrais não-hub animados (ForeArm, Arm)."""
    if not expand_ancestors or action is None:
        return seed_bones
    known = {name for m in rig_map.roles.values() for name in (m.bone_name, m.control_bone) if name}
    trunk = {name for role in ("Hips", "Chest") for name in (rig_map.bone_for(role), rig_map.control_for(role))}
    out: list[str] = []
    for bname in seed_bones:
        if bname not in out:
            out.append(bname)
        pb = arm.pose.bones.get(bname)
        cur = pb.parent if pb else None
        steps = 0
        while cur is not None and steps < 3:
            # Para antes de hubs ramificados do tronco (Hips, Chest) que afetam múltiplos membros. Osso de torção ou de roupa
            # não é ramo: sem papel no rig, só conta quando nenhum outro filho tem
            limbs = [c for c in cur.children if known & {c.name, *(d.name for d in c.children_recursive)}]
            if cur.name in trunk or len(limbs or cur.children) >= 2:
                break
            if get_bone_fcurves(action, cur.name, slot=slot) and cur.name not in out:
                out.append(cur.name)
            cur = cur.parent
            steps += 1
    return out


def resolve_issue_bone_names(arm, rig_map: RigMap, issue: Issue) -> list[str]:
    """Mapeia o rótulo do issue (ex.: 'RightHand', 'LeftElbow', 'Tail') para nomes reais de PoseBones."""
    label = issue.bone
    ctrl = rig_map.control_for(label)
    deform = rig_map.bone_for(label)
    action = arm.animation_data.action if arm.animation_data else None
    slot = getattr(arm.animation_data, "action_slot", None) if arm.animation_data else None
    kinematic_kinds = {"pop", "reversao", "arco", "tangente", "falta_ease", "rotacao", "pole_flip"}
    expand = issue.kind in kinematic_kinds

    if ctrl and ctrl in arm.pose.bones:
        if action and get_bone_fcurves(action, ctrl, slot=slot):
            return _expand_with_limb_ancestors(arm, action, slot, [ctrl], expand, rig_map)
    if deform and deform in arm.pose.bones:
        return _expand_with_limb_ancestors(arm, action, slot, [deform], expand, rig_map)
    if ctrl and ctrl in arm.pose.bones:
        return _expand_with_limb_ancestors(arm, action, slot, [ctrl], expand, rig_map)

    # 2. Articulações compostas
    joint_map = {
        "LeftElbow": ("LeftForeArm", "LeftArm"),
        "RightElbow": ("RightForeArm", "RightArm"),
        "LeftKnee": ("LeftLeg", "LeftUpLeg"),
        "RightKnee": ("RightLeg", "RightUpLeg"),
    }
    if label in joint_map:
        out = []
        for r in joint_map[label]:
            b = rig_map.control_for(r) or rig_map.bone_for(r)
            if b and b in arm.pose.bones:
                out.append(b)
        if out:
            return out

    # 3. Cadeia cinemática inteira (ex.: 'Tail', 'Chain_*')
    if label in rig_map.chains:
        return [b for b in rig_map.chains[label] if b in arm.pose.bones]
    meta_chain = issue.metadata.get("chain")
    if isinstance(meta_chain, (list, tuple)):
        return [str(b) for b in meta_chain if str(b) in arm.pose.bones]

    # 4. Nome literal de osso
    if label in arm.pose.bones:
        return [label]

    # 5. Extrai papel citado dentro de mensagem de contrato (ex.: "smear: RightArm permanece escalado...")
    m = re.search(r":\s*([A-Za-z0-9_.:-]+)\s+permanece escalado", issue.detail)
    if m:
        role_cand = m.group(1)
        b = rig_map.control_for(role_cand) or rig_map.bone_for(role_cand) or role_cand
        if b in arm.pose.bones:
            return [b]

    return []
