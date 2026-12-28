"""Auto-detecção semântica e topológica de papéis de ossos (Rig Resolver)."""
from __future__ import annotations

import json
import re
from typing import Any

import numpy as np

from .models import BoneRoleMatch, RigMap
from .sampler import iter_action_fcurves


CORE_ROLES: tuple[str, ...] = (
    "Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot",
    "LeftArm", "LeftForeArm", "RightArm", "RightForeArm",
    "LeftUpLeg", "LeftLeg", "RightUpLeg", "RightLeg",
)

OPTIONAL_HUMAN_ROLES: tuple[str, ...] = (
    "Spine", "Chest", "Neck",
    "LeftShoulder", "RightShoulder",
    "LeftToe", "RightToe",
)

EXTRA_ROLES: tuple[str, ...] = ("Crest", "Tail1", "Tail2", "Tail3", "Tail4")

ALL_KNOWN_ROLES: tuple[str, ...] = CORE_ROLES + OPTIONAL_HUMAN_ROLES + EXTRA_ROLES


# Presets conhecidos ordenados por prioridade de especificidade.
RIG_PRESETS: dict[str, dict[str, tuple[str, ...]]] = {
    "mixamo": {
        "Hips": ("mixamorig:Hips", "Hips"),
        "Spine": ("mixamorig:Spine", "mixamorig:Spine1", "Spine"),
        "Chest": ("mixamorig:Spine2", "Chest"),
        "Neck": ("mixamorig:Neck", "Neck"),
        "Head": ("mixamorig:Head", "Head"),
        "LeftShoulder": ("mixamorig:LeftShoulder", "LeftShoulder"),
        "LeftArm": ("mixamorig:LeftArm", "LeftArm"),
        "LeftForeArm": ("mixamorig:LeftForeArm", "LeftForeArm"),
        "LeftHand": ("mixamorig:LeftHand", "LeftHand"),
        "RightShoulder": ("mixamorig:RightShoulder", "RightShoulder"),
        "RightArm": ("mixamorig:RightArm", "RightArm"),
        "RightForeArm": ("mixamorig:RightForeArm", "RightForeArm"),
        "RightHand": ("mixamorig:RightHand", "RightHand"),
        "LeftUpLeg": ("mixamorig:LeftUpLeg", "LeftUpLeg"),
        "LeftLeg": ("mixamorig:LeftLeg", "LeftLeg"),
        "LeftFoot": ("mixamorig:LeftFoot", "LeftFoot"),
        "LeftToe": ("mixamorig:LeftToeBase", "LeftToeBase", "LeftToe"),
        "RightUpLeg": ("mixamorig:RightUpLeg", "RightUpLeg"),
        "RightLeg": ("mixamorig:RightLeg", "RightLeg"),
        "RightFoot": ("mixamorig:RightFoot", "RightFoot"),
        "RightToe": ("mixamorig:RightToeBase", "RightToeBase", "RightToe"),
    },
    "rigify": {
        "Hips": ("DEF-spine", "ORG-spine", "hips", "torso"),
        "Spine": ("DEF-spine.001", "DEF-spine.002", "ORG-spine.001", "spine_fk.001"),
        "Chest": ("DEF-spine.003", "ORG-spine.003", "chest", "spine_fk.003"),
        "Neck": ("DEF-spine.004", "ORG-spine.004", "neck"),
        "Head": ("DEF-spine.006", "DEF-spine.005", "ORG-spine.006", "head"),
        "LeftShoulder": ("DEF-shoulder.L", "ORG-shoulder.L", "shoulder.L"),
        "LeftArm": ("DEF-upper_arm.L", "ORG-upper_arm.L", "upper_arm_fk.L", "upper_arm.L"),
        "LeftForeArm": ("DEF-forearm.L", "ORG-forearm.L", "forearm_fk.L", "forearm.L"),
        "LeftHand": ("DEF-hand.L", "ORG-hand.L", "hand_ik.L", "hand_fk.L", "hand.L"),
        "RightShoulder": ("DEF-shoulder.R", "ORG-shoulder.R", "shoulder.R"),
        "RightArm": ("DEF-upper_arm.R", "ORG-upper_arm.R", "upper_arm_fk.R", "upper_arm.R"),
        "RightForeArm": ("DEF-forearm.R", "ORG-forearm.R", "forearm_fk.R", "forearm.R"),
        "RightHand": ("DEF-hand.R", "ORG-hand.R", "hand_ik.R", "hand_fk.R", "hand.R"),
        "LeftUpLeg": ("DEF-thigh.L", "ORG-thigh.L", "thigh_fk.L", "thigh.L"),
        "LeftLeg": ("DEF-shin.L", "ORG-shin.L", "shin_fk.L", "shin.L"),
        "LeftFoot": ("DEF-foot.L", "ORG-foot.L", "foot_ik.L", "foot_fk.L", "foot.L"),
        "LeftToe": ("DEF-toe.L", "ORG-toe.L", "toe.L", "toe_fk.L"),
        "RightUpLeg": ("DEF-thigh.R", "ORG-thigh.R", "thigh_fk.R", "thigh.R"),
        "RightLeg": ("DEF-shin.R", "ORG-shin.R", "shin_fk.R", "shin.R"),
        "RightFoot": ("DEF-foot.R", "ORG-foot.R", "foot_ik.R", "foot_fk.R", "foot.R"),
        "RightToe": ("DEF-toe.R", "ORG-toe.R", "toe.R", "toe_fk.R"),
    },
    "ue_mannequin": {
        "Hips": ("pelvis",),
        "Spine": ("spine_01", "spine_02"),
        "Chest": ("spine_03", "spine_04", "spine_05"),
        "Neck": ("neck_01", "neck_02"),
        "Head": ("head",),
        "LeftShoulder": ("clavicle_l",),
        "LeftArm": ("upperarm_l",),
        "LeftForeArm": ("lowerarm_l",),
        "LeftHand": ("hand_l",),
        "RightShoulder": ("clavicle_r",),
        "RightArm": ("upperarm_r",),
        "RightForeArm": ("lowerarm_r",),
        "RightHand": ("hand_r",),
        "LeftUpLeg": ("thigh_l",),
        "LeftLeg": ("calf_l",),
        "LeftFoot": ("foot_l",),
        "LeftToe": ("ball_l",),
        "RightUpLeg": ("thigh_r",),
        "RightLeg": ("calf_r",),
        "RightFoot": ("foot_r",),
        "RightToe": ("ball_r",),
    },
    "vrm": {
        "Hips": ("J_Bip_C_Hips",),
        "Spine": ("J_Bip_C_Spine",),
        "Chest": ("J_Bip_C_Chest", "J_Bip_C_UpperChest"),
        "Neck": ("J_Bip_C_Neck",),
        "Head": ("J_Bip_C_Head",),
        "LeftShoulder": ("J_Bip_L_Shoulder",),
        "LeftArm": ("J_Bip_L_UpperArm",),
        "LeftForeArm": ("J_Bip_L_LowerArm",),
        "LeftHand": ("J_Bip_L_Hand",),
        "RightShoulder": ("J_Bip_R_Shoulder",),
        "RightArm": ("J_Bip_R_UpperArm",),
        "RightForeArm": ("J_Bip_R_LowerArm",),
        "RightHand": ("J_Bip_R_Hand",),
        "LeftUpLeg": ("J_Bip_L_UpperLeg",),
        "LeftLeg": ("J_Bip_L_LowerLeg",),
        "LeftFoot": ("J_Bip_L_Foot",),
        "LeftToe": ("J_Bip_L_ToeBase",),
        "RightUpLeg": ("J_Bip_R_UpperLeg",),
        "RightLeg": ("J_Bip_R_LowerLeg",),
        "RightFoot": ("J_Bip_R_Foot",),
        "RightToe": ("J_Bip_R_ToeBase",),
    },
    # O osso que deforma antes dos controles (c_): o primeiro que existir é o medido
    "auto_rig_pro": {
        "Hips": ("root.x", "c_root_master.x"),
        "Spine": ("spine_01.x", "c_spine_01.x"),
        "Chest": ("spine_02.x", "c_spine_02.x"),
        "Neck": ("neck.x", "c_neck.x"),
        "Head": ("head.x", "c_head.x"),
        "LeftShoulder": ("shoulder.l", "c_shoulder.l"),
        "LeftArm": ("arm_stretch.l", "arm.l", "c_arm_fk.l"),
        "LeftForeArm": ("forearm_stretch.l", "forearm.l", "c_forearm_fk.l"),
        "LeftHand": ("hand.l", "c_hand_ik.l", "c_hand_fk.l"),
        "RightShoulder": ("shoulder.r", "c_shoulder.r"),
        "RightArm": ("arm_stretch.r", "arm.r", "c_arm_fk.r"),
        "RightForeArm": ("forearm_stretch.r", "forearm.r", "c_forearm_fk.r"),
        "RightHand": ("hand.r", "c_hand_ik.r", "c_hand_fk.r"),
        "LeftUpLeg": ("thigh_stretch.l", "thigh.l", "c_thigh_fk.l"),
        "LeftLeg": ("leg_stretch.l", "leg.l", "c_leg_fk.l"),
        "LeftFoot": ("foot.l", "c_foot_ik.l", "c_foot_fk.l"),
        "RightUpLeg": ("thigh_stretch.r", "thigh.r", "c_thigh_fk.r"),
        "RightLeg": ("leg_stretch.r", "leg.r", "c_leg_fk.r"),
        "RightFoot": ("foot.r", "c_foot_ik.r", "c_foot_fk.r"),
    },
}

# O meta-rig do Rigify, animado direto: os mesmos ossos sem o prefixo. Só valem se nada mais no rig disser que é o quadril
RIGIFY_METARIG: dict[str, str] = {"Hips": "spine", "Spine": "spine.001", "Chest": "spine.003", "Neck": "spine.004", "Head": "spine.006"}
HIPS_TOKENS: tuple[str, ...] = ("hips", "pelvis", "hip", "cog", "torso", "center")

RIGIFY_CONTROL_PREFERENCES: dict[str, tuple[str, ...]] = {
    "Hips": ("torso", "hips", "DEF-spine"),
    "Head": ("head", "DEF-spine.006"),
    "LeftHand": ("hand_ik.L", "hand_fk.L", "DEF-hand.L"),
    "RightHand": ("hand_ik.R", "hand_fk.R", "DEF-hand.R"),
    "LeftFoot": ("foot_ik.L", "foot_fk.L", "DEF-foot.L"),
    "RightFoot": ("foot_ik.R", "foot_fk.R", "DEF-foot.R"),
    "LeftArm": ("upper_arm_fk.L", "DEF-upper_arm.L"),
    "RightArm": ("upper_arm_fk.R", "DEF-upper_arm.R"),
    "LeftForeArm": ("forearm_fk.L", "DEF-forearm.L"),
    "RightForeArm": ("forearm_fk.R", "DEF-forearm.R"),
    "LeftUpLeg": ("thigh_fk.L", "DEF-thigh.L"),
    "RightUpLeg": ("thigh_fk.R", "DEF-thigh.R"),
    "LeftLeg": ("shin_fk.L", "DEF-shin.L"),
    "RightLeg": ("shin_fk.R", "DEF-shin.R"),
}


def parse_mapping(value: Any) -> dict[str, str]:
    if not value:
        return {}
    if isinstance(value, dict):
        return {str(k): str(v) for k, v in value.items()}
    text = str(value).strip()
    if not text:
        return {}
    parsed = json.loads(text)
    if not isinstance(parsed, dict):
        raise ValueError("O mapeamento deve ser um objeto JSON")
    return {str(k): str(v) for k, v in parsed.items()}


def _action_keyed_bone_names(arm) -> dict[str, bool]:
    """Ossos com chave no slot deste rig, e se alguma curva deles muda de valor: gravar o personagem inteiro põe chave até no que está parado."""
    ad = getattr(arm, "animation_data", None)
    keyed: dict[str, bool] = {}
    pattern = re.compile(r'pose\.bones\["([^"]+)"\]')
    for fc in iter_action_fcurves(ad.action, ad.action_slot) if ad else ():
        match = pattern.search(fc.data_path)
        if match and not keyed.get(match.group(1)):
            points = np.empty(len(fc.keyframe_points) * 2, dtype=np.float32)
            fc.keyframe_points.foreach_get("co", points)
            keyed[match.group(1)] = len(points) > 2 and bool(np.ptp(points[1::2]) > 1e-5)
    return keyed


def _control_among(names, keyed: dict[str, bool]) -> str | None:
    """Dos ossos que podem mandar no papel, o que se move por curva; sem nenhum, o que ao menos tem chave."""
    return next((n for n in names if keyed.get(n)), None) or next((n for n in names if n in keyed), None)


def _strip_namespace(name: str) -> str:
    return name.split(":")[-1]


def _detect_side_from_name(name: str) -> str | None:
    clean = _strip_namespace(name)
    lower = clean.lower()
    if re.search(r"(^|[._\-\s])(left|l)([._\-\s0-9]|$)", lower) or clean.startswith("Left"):
        return "Left"
    if re.search(r"(^|[._\-\s])(right|r)([._\-\s0-9]|$)", lower) or clean.startswith("Right"):
        return "Right"
    if "_L_" in clean or clean.endswith(".L") or clean.endswith("_L"):
        return "Left"
    if "_R_" in clean or clean.endswith(".R") or clean.endswith("_R"):
        return "Right"
    return None


def _heuristic_name_match(pose_bones_names: list[str], keyed: dict[str, bool], helpers: set[str]) -> dict[str, BoneRoleMatch]:
    """Casamento flexível por tokens normalizados para rigs humanos fora dos presets exatos. `helpers`: ossos que não deformam malha."""
    by_lower = {name.lower(): name for name in pose_bones_names}
    stripped_map: dict[str, list[str]] = {}
    for name in pose_bones_names:
        s = _strip_namespace(name).lower()
        stripped_map.setdefault(s, []).append(name)

    patterns: dict[str, tuple[str, ...]] = {
        "Hips": HIPS_TOKENS,
        "Spine": ("spine", "spine1", "spine_01", "abdomen", "waist"),
        "Chest": ("chest", "upperchest", "spine2", "spine_02", "spine_03", "thorax"),
        "Neck": ("neck", "neck_01"),
        "Head": ("head",),
        "Crest": ("crest", "horn", "crown", "antenna", "hair_top"),
    }
    limb_tokens: dict[str, tuple[str, ...]] = {
        "Shoulder": ("shoulder", "clavicle", "collar"),
        "Arm": ("upperarm", "upper_arm", "uparm", "arm", "bicep"),
        "ForeArm": ("forearm", "lowerarm", "lower_arm", "lowarm", "elbow"),
        "Hand": ("hand", "wrist", "palm"),
        "UpLeg": ("upleg", "upperleg", "upper_leg", "thigh", "femur"),
        "Leg": ("leg", "lowerleg", "lower_leg", "shin", "calf", "knee", "tibia"),
        "Foot": ("foot", "ankle"),
        "Toe": ("toe", "toebase", "ball"),
    }

    found: dict[str, BoneRoleMatch] = {}
    used: set[str] = set()

    def _add_best(role: str, candidates: list[str], confidence: float) -> None:
        avail = [c for c in candidates if c not in used]
        if not avail:
            return
        avail.sort(key=lambda n: (n in helpers, n not in keyed, n.startswith(("MCH-", "ORG-")), len(n)))
        control = _control_among(avail, keyed) or avail[0]
        used.update((avail[0], control))
        found[role] = BoneRoleMatch(role=role, bone_name=avail[0], confidence=confidence, source="name_token", control_bone=control)

    for role, tokens in patterns.items():
        cands: list[str] = []
        for tok in tokens:
            if tok in by_lower:
                cands.append(by_lower[tok])
            cands.extend(stripped_map.get(tok, ()))
        _add_best(role, cands, 0.82)

    for side in ("Left", "Right"):
        stems: dict[str, tuple[str, str]] = {}
        for name in pose_bones_names:
            if _detect_side_from_name(name) == side:
                norm = re.sub(r"[^a-z0-9]", "", _strip_namespace(name).lower())
                # Remove prefix/suffix de lado para comparar o radical
                stem = re.sub(r"^(def|org|mch|c)?(left|right|jbip[lr])?", "", norm)
                stems[name] = re.sub(r"(left|right|ik|fk|stretch|l|r)[0-9]*$", "", stem), norm.removeprefix(side.lower())

        def _named(tokens) -> list[str]:
            return [name for name, forms in stems.items() if any(form in tokens for form in forms)]

        tokens_here = dict(limb_tokens)
        below = tuple(t for t in limb_tokens["Leg"] if t != "leg")
        if _named(below) and not _named(limb_tokens["UpLeg"]):
            tokens_here.update(UpLeg=("leg",), Leg=below)       # "leg, knee, foot": aqui a perna é a coxa
        for suffix_role, tokens in tokens_here.items():
            _add_best(side + suffix_role, _named(tokens), 0.80)

    # Cauda por nome (Tail1..Tail4, tail.001..tail.004, tail_01..)
    tail_bones = [
        name for name in pose_bones_names
        if name not in used and "tail" in _strip_namespace(name).lower()
    ]
    tail_bones.sort()
    for idx, name in enumerate(tail_bones[:4], start=1):
        role = f"Tail{idx}"
        found[role] = BoneRoleMatch(role=role, bone_name=name, confidence=0.85, source="name_token")

    return found


def _infer_topology(arm, existing: dict[str, BoneRoleMatch]) -> tuple[dict[str, BoneRoleMatch], dict[str, list[str]]]:
    """Inferência topológica por grafo de parentesco e geometria de rest-pose."""
    data_bones = list(getattr(arm.data, "bones", ()))
    if not data_bones:
        return {}, {}

    # Filtra ossos auxiliares mecânicos quando há ossos de deformação disponíveis
    deform_bones = [b for b in data_bones if getattr(b, "use_deform", True) and not b.name.startswith(("MCH-", "WGT-"))]
    pool = deform_bones if len(deform_bones) >= 6 else data_bones
    pool_set = {b.name for b in pool}

    xs = [b.head_local.x for b in pool] + [b.tail_local.x for b in pool]
    zs = [b.head_local.z for b in pool] + [b.tail_local.z for b in pool]
    span_x = max(max(xs) - min(xs), 1e-4)
    span_z = max(max(zs) - min(zs), 1e-4)
    center_tol = max(0.06 * span_x, 0.025)

    # Calibra qual sinal de X corresponde a Left (padrão Blender: +X = Left)
    left_sign = 1.0
    votes = []
    for b in pool:
        side = _detect_side_from_name(b.name)
        mid_x = 0.5 * (b.head_local.x + b.tail_local.x)
        if side == "Left" and abs(mid_x) > center_tol:
            votes.append(1.0 if mid_x > 0 else -1.0)
        elif side == "Right" and abs(mid_x) > center_tol:
            votes.append(-1.0 if mid_x > 0 else 1.0)
    if votes:
        left_sign = 1.0 if sum(votes) >= 0 else -1.0

    def _children_in_pool(b):
        return [c for c in b.children if c.name in pool_set]

    def _walk_linear_chain(start_bone) -> list:
        chain = [start_bone]
        cur = start_bone
        while True:
            ch = _children_in_pool(cur)
            if len(ch) != 1:
                break
            cur = ch[0]
            chain.append(cur)
        return chain

    def _longest_central_up_chain(start_bone) -> list:
        best = [start_bone]
        for ch in _children_in_pool(start_bone):
            if abs(ch.head_local.x) <= center_tol * 1.5 and ch.tail_local.z >= start_bone.head_local.z - 0.02 * span_z:
                sub = [start_bone] + _longest_central_up_chain(ch)
                if sub[-1].tail_local.z > best[-1].tail_local.z:
                    best = sub
        return best

    inferred: dict[str, BoneRoleMatch] = {}
    used_bones = {m.bone_name for m in existing.values()}

    # 1. Localiza Hips (hub central intermediário ou raiz com ramificações)
    hips_name = existing["Hips"].bone_name if "Hips" in existing else None
    hips_bone = arm.data.bones.get(hips_name) if hips_name else None
    if hips_bone is None:
        central_hubs = [
            b for b in pool
            if abs(b.head_local.x) <= center_tol
            and (len(_children_in_pool(b)) >= 2 or b.parent is None)
        ]
        if central_hubs:
            # Prefere o hub central com mais filhos ou próximo a 40-60% da altura
            mid_z = min(zs) + 0.48 * span_z
            central_hubs.sort(key=lambda b: (-len(_children_in_pool(b)), abs(b.head_local.z - mid_z)))
            hips_bone = central_hubs[0]
            inferred["Hips"] = BoneRoleMatch("Hips", hips_bone.name, 0.72, "topology")
            used_bones.add(hips_bone.name)

    chains: dict[str, list[str]] = {}
    if hips_bone is None:
        return inferred, chains

    # 2. Cadeia central ascendente (Spine -> Chest -> Neck -> Head -> Crest)
    up_chain = _longest_central_up_chain(hips_bone)
    if len(up_chain) >= 2:
        chains["Spine"] = [b.name for b in up_chain]
        upper_only = up_chain[1:]
        # Verifica se o último segmento é um apêndice acima da cabeça (Crest) ou a própria Head
        head_candidate = upper_only[-1]
        if "Head" not in existing and head_candidate.name not in used_bones:
            inferred["Head"] = BoneRoleMatch("Head", head_candidate.name, 0.70, "topology")
            used_bones.add(head_candidate.name)
        if len(upper_only) >= 2 and "Spine" not in existing and upper_only[0].name not in used_bones:
            inferred["Spine"] = BoneRoleMatch("Spine", upper_only[0].name, 0.68, "topology")
            used_bones.add(upper_only[0].name)
        if len(upper_only) >= 3 and "Chest" not in existing and upper_only[1].name not in used_bones:
            inferred["Chest"] = BoneRoleMatch("Chest", upper_only[1].name, 0.68, "topology")
            used_bones.add(upper_only[1].name)

    spine_set = {b.name for b in up_chain}

    # 3. Ramos laterais e secundários partindo de Hips ou da Spine
    lateral_roots = []
    secondary_roots = []
    for anchor in up_chain:
        for ch in _children_in_pool(anchor):
            if ch.name in spine_set:
                continue
            mid_x = 0.5 * (ch.head_local.x + ch.tail_local.x)
            if abs(mid_x) > center_tol * 0.75:
                lateral_roots.append((anchor, ch, mid_x))
            else:
                secondary_roots.append((anchor, ch))

    # Também captura ramos pernas/cauda que sejam irmãos diretos de Hips sob um osso Root
    if hips_bone.parent and hips_bone.parent.name in pool_set:
        for sib in _children_in_pool(hips_bone.parent):
            if sib == hips_bone or sib.name in spine_set:
                continue
            mid_x = 0.5 * (sib.head_local.x + sib.tail_local.x)
            if abs(mid_x) > center_tol * 0.75:
                lateral_roots.append((hips_bone, sib, mid_x))
            else:
                secondary_roots.append((hips_bone, sib))

    # Separa ramos laterais em inferiores (pernas) e superiores (braços)
    hips_z = hips_bone.head_local.z
    for side, sign in (("Left", left_sign), ("Right", -left_sign)):
        side_branches = [
            (anchor, ch) for anchor, ch, mid_x in lateral_roots
            if mid_x * sign > 0
        ]
        lower_branches = []
        upper_branches = []
        for anchor, ch in side_branches:
            chain = _walk_linear_chain(ch)
            end_z = chain[-1].tail_local.z
            if anchor == hips_bone and end_z < hips_z + 0.05 * span_z:
                lower_branches.append(chain)
            elif anchor != hips_bone or end_z >= hips_z:
                upper_branches.append(chain)
            else:
                lower_branches.append(chain)

        if lower_branches:
            lower_branches.sort(key=lambda c: (-len(c), c[-1].tail_local.z))
            leg_chain = lower_branches[0]
            if len(leg_chain) >= 3:
                chains[f"{side}Leg"] = [b.name for b in leg_chain[:4]]
                for role_sfx, bone_obj in zip(("UpLeg", "Leg", "Foot", "Toe"), leg_chain[:4]):
                    role = side + role_sfx
                    if role not in existing and bone_obj.name not in used_bones:
                        inferred[role] = BoneRoleMatch(role, bone_obj.name, 0.72, "topology")
                        used_bones.add(bone_obj.name)

        if upper_branches:
            upper_branches.sort(key=lambda c: (-len(c), -c[0].head_local.z))
            arm_chain = upper_branches[0]
            if len(arm_chain) >= 4:
                chains[f"{side}Arm"] = [b.name for b in arm_chain[:4]]
                roles_seq = ("Shoulder", "Arm", "ForeArm", "Hand")
                bones_seq = arm_chain[:4]
            elif len(arm_chain) == 3:
                chains[f"{side}Arm"] = [b.name for b in arm_chain]
                roles_seq = ("Arm", "ForeArm", "Hand")
                bones_seq = arm_chain
            else:
                roles_seq, bones_seq = (), ()
            for role_sfx, bone_obj in zip(roles_seq, bones_seq):
                role = side + role_sfx
                if role not in existing and bone_obj.name not in used_bones:
                    inferred[role] = BoneRoleMatch(role, bone_obj.name, 0.70, "topology")
                    used_bones.add(bone_obj.name)

    # 4. Auto-descoberta de cadeias secundárias (Tail, Crest, Cape, etc.)
    sec_index = 1
    for anchor, ch in secondary_roots:
        sec_chain = _walk_linear_chain(ch)
        if not sec_chain:
            continue
        if anchor == hips_bone and len(sec_chain) >= 2:
            chains["Tail"] = [b.name for b in sec_chain]
            for idx, b in enumerate(sec_chain[:4], start=1):
                t_role = f"Tail{idx}"
                if t_role not in existing and b.name not in used_bones:
                    inferred[t_role] = BoneRoleMatch(t_role, b.name, 0.74, "topology")
                    used_bones.add(b.name)
        elif len(sec_chain) >= 2:
            chains[f"Secondary_{sec_index}"] = [b.name for b in sec_chain]
            sec_index += 1

    return inferred, chains


def _build_standard_chains(arm, roles: dict[str, BoneRoleMatch], extra_chains: dict[str, list[str]]) -> dict[str, list[str]]:
    chains: dict[str, list[str]] = {}
    spine = [roles[r].bone_name for r in ("Hips", "Spine", "Chest", "Neck", "Head", "Crest") if r in roles]
    if len(spine) >= 2:
        chains["Spine"] = list(dict.fromkeys(spine))

    for side in ("Left", "Right"):
        arm_c = [roles[side + s].bone_name for s in ("Shoulder", "Arm", "ForeArm", "Hand") if (side + s) in roles]
        if len(arm_c) >= 2:
            chains[f"{side}Arm"] = list(dict.fromkeys(arm_c))
        leg_c = [roles[side + s].bone_name for s in ("UpLeg", "Leg", "Foot", "Toe") if (side + s) in roles]
        if len(leg_c) >= 2:
            chains[f"{side}Leg"] = list(dict.fromkeys(leg_c))

    tail_c = [roles[f"Tail{i}"].bone_name for i in range(1, 5) if f"Tail{i}" in roles]
    if len(tail_c) >= 2:
        prefix = [roles["Hips"].bone_name] if "Hips" in roles else []
        chains["Tail"] = list(dict.fromkeys(prefix + tail_c))

    for k, v in extra_chains.items():
        if k not in chains and len(v) >= 2:
            chains[k] = list(dict.fromkeys(v))

    # Também descobre qualquer cadeia linear >= 3 ossos ainda não coberta (ex.: capa, orelhas, tentáculos)
    covered = {b for seq in chains.values() for b in seq}
    if getattr(arm, "data", None) and getattr(arm.data, "bones", None):
        dyn_idx = 1
        for b in arm.data.bones:
            if b.name in covered or b.name.startswith(("MCH-", "ORG-", "WGT-")):
                continue
            if b.parent and b.parent.name not in covered and len(b.parent.children) == 1:
                continue
            cur = b
            seq = [cur.name]
            while len(cur.children) == 1 and cur.children[0].name not in covered:
                cur = cur.children[0]
                if cur.name.startswith(("MCH-", "ORG-", "WGT-")):
                    break
                seq.append(cur.name)
            if len(seq) >= 3:
                chains[f"Chain_{b.name}"] = seq
                covered.update(seq)
                dyn_idx += 1

    return chains


def resolve_rig(arm, mapping: Any = None) -> RigMap:
    """Resolve automaticamente todos os papéis semânticos e cadeias cinemáticas do armature."""
    user_map = parse_mapping(mapping)
    pb_dict = arm.pose.bones
    pb_names = [pb.name for pb in pb_dict]
    keyed = _action_keyed_bone_names(arm)
    metarig = RIGIFY_METARIG if "spine.001" in pb_dict and not any(_strip_namespace(n).lower() in HIPS_TOKENS for n in pb_names) else {}

    roles: dict[str, BoneRoleMatch] = {}

    # 1. Override explícito do usuário
    for role, requested in user_map.items():
        if requested in pb_dict:
            roles[role] = BoneRoleMatch(role=role, bone_name=requested, confidence=1.0, source="override")

    # 2. Detecção de Preset conhecido (Mixamo, Rigify, UE Mannequin, VRM, Auto-Rig Pro)
    best_preset = "custom"
    best_hits = 0
    best_matches: dict[str, str] = {}
    for preset_name, table in RIG_PRESETS.items():
        hits: dict[str, str] = {}
        for role, aliases in table.items():
            if preset_name == "rigify" and role in metarig:
                aliases += (metarig[role],)
            # O primeiro que existir, com ou sem chave: é o que a malha segue, e quem o anima fica em control_bone
            present = next((alias for alias in aliases if alias in pb_dict), None)
            if present:
                hits[role] = present
        if len(hits) > best_hits:
            best_hits = len(hits)
            best_preset = preset_name
            best_matches = hits

    if best_hits >= 6:
        rig_type = best_preset
        for role, bone_name in best_matches.items():
            if role not in roles:
                candidates = RIG_PRESETS[rig_type][role]
                if rig_type == "rigify":
                    candidates = RIGIFY_CONTROL_PREFERENCES.get(role, candidates)
                ctrl_bone = _control_among(candidates, keyed) or bone_name
                if rig_type == "rigify" and not keyed:
                    ctrl_bone = next((name for name in candidates if name in pb_dict), bone_name)
                roles[role] = BoneRoleMatch(
                    role=role,
                    bone_name=bone_name,
                    confidence=0.96,
                    source=f"preset:{rig_type}",
                    control_bone=ctrl_bone,
                )
    else:
        rig_type = "custom"

    # 3. Compatibilidade direta / sufixo ':' + tokens heurísticos por nome
    for role in ALL_KNOWN_ROLES:
        if role in roles:
            continue
        if role in pb_dict:
            roles[role] = BoneRoleMatch(role=role, bone_name=role, confidence=0.95, source="direct")
            continue
        if ("mixamorig:" + role) in pb_dict:
            roles[role] = BoneRoleMatch(role=role, bone_name="mixamorig:" + role, confidence=0.95, source="preset:mixamo")
            if rig_type == "custom":
                rig_type = "mixamo"
            continue
        suffix_hits = [b.name for b in pb_dict if _strip_namespace(b.name) == role]
        if len(suffix_hits) == 1:
            roles[role] = BoneRoleMatch(role=role, bone_name=suffix_hits[0], confidence=0.90, source="namespace")

    token_matches = _heuristic_name_match(pb_names, keyed, {b.name for b in arm.data.bones if not b.use_deform})
    used_now = {m.bone_name for m in roles.values()}
    for role, match in token_matches.items():
        if role not in roles and match.bone_name not in used_now:
            roles[role] = match
            used_now.add(match.bone_name)

    # 4. Inferência topológica para completar ossos sem nomes convencionais + descobrir cadeias
    topo_roles, topo_chains = _infer_topology(arm, roles)
    for role, match in topo_roles.items():
        if role not in roles and match.bone_name not in used_now:
            roles[role] = match
            used_now.add(match.bone_name)

    chains = _build_standard_chains(arm, roles, topo_chains)
    missing = [role for role in CORE_ROLES if role not in roles]

    return RigMap(
        armature_name=arm.name,
        rig_type=rig_type,
        roles=roles,
        chains=chains,
        missing_roles=missing,
    )


def resolve_single_bone(arm, role_or_name: str, mapping: Any = None, rig_map: RigMap | None = None):
    """Resolve um único papel ou nome literal de osso para PoseBone."""
    user_map = parse_mapping(mapping)
    requested = user_map.get(role_or_name, role_or_name)
    pb = arm.pose.bones.get(requested)
    if pb is not None:
        return pb
    pb = arm.pose.bones.get("mixamorig:" + requested)
    if pb is not None:
        return pb
    if rig_map is None:
        rig_map = resolve_rig(arm, user_map)
    mapped = rig_map.bone_for(role_or_name)
    if mapped:
        return arm.pose.bones.get(mapped)
    matches = [b for b in arm.pose.bones if _strip_namespace(b.name) == requested]
    return matches[0] if len(matches) == 1 else None
