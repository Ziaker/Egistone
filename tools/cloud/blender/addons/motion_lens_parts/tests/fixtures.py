"""Geradores procedurais de rigs (Mixamo, Rigify, UE, Alien+Tail), malha deformada e defeitos sintéticos."""
from __future__ import annotations

import math
from typing import Any

import bpy
from mathutils import Euler, Vector


def reset_scene() -> None:
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)
    for arm in list(bpy.data.armatures):
        bpy.data.armatures.remove(arm)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)
    scene = bpy.context.scene
    scene.frame_start = 1
    scene.frame_end = 33
    scene.frame_set(1)
    if hasattr(scene, "motion_lens_contract"):
        scene.motion_lens_contract = ""
    if hasattr(scene, "motion_lens_bone_map"):
        scene.motion_lens_bone_map = "{}"
    if hasattr(scene, "motion_lens_profile_preset"):
        scene.motion_lens_profile_preset = "CUSTOM"
    if hasattr(scene, "motion_lens_color_palette"):
        scene.motion_lens_color_palette = ""
    if hasattr(scene, "motion_lens_color_mode"):
        scene.motion_lens_color_mode = "ACCURATE"


def _create_armature_from_spec(
    name: str,
    bone_specs: list[tuple[str, tuple[float, float, float], tuple[float, float, float], str | None, bool]],
    with_mesh: bool = False,
):
    arm_data = bpy.data.armatures.new(name)
    arm_obj = bpy.data.objects.new(name, arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)

    bpy.ops.object.mode_set(mode='EDIT')
    ebones = arm_data.edit_bones
    created = {}
    for bname, head, tail, parent_name, connected in bone_specs:
        eb = ebones.new(bname)
        eb.head = Vector(head)
        eb.tail = Vector(tail)
        if parent_name and parent_name in created:
            eb.parent = created[parent_name]
            eb.use_connect = connected
        created[bname] = eb
    bpy.ops.object.mode_set(mode='OBJECT')

    for pb in arm_obj.pose.bones:
        pb.rotation_mode = 'XYZ'

    if with_mesh:
        # Cria uma cápsula/caixa simples associada ao osso raiz para testar _mesh_min_z e contact sheets
        me = bpy.data.meshes.new(name + "_Mesh")
        verts = [
            (-0.18, -0.12, 0.02), (0.18, -0.12, 0.02), (0.18, 0.12, 0.02), (-0.18, 0.12, 0.02),
            (-0.22, -0.15, 1.70), (0.22, -0.15, 1.70), (0.22, 0.15, 1.70), (-0.22, 0.15, 1.70),
        ]
        faces = [
            (0, 1, 2, 3), (4, 5, 6, 7),
            (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7),
        ]
        me.from_pydata(verts, [], faces)
        me.update()
        m_obj = bpy.data.objects.new(name + "_Body", me)
        bpy.context.scene.collection.objects.link(m_obj)
        vg = m_obj.vertex_groups.new(name=bone_specs[0][0])
        vg.add(list(range(len(verts))), 1.0, 'REPLACE')
        mod = m_obj.modifiers.new(name="Armature", type='ARMATURE')
        mod.object = arm_obj

    arm_obj.animation_data_create()
    return arm_obj


def _humanoid_bone_geometry(names_map: dict[str, str], free_ik_feet: bool = False) -> list:
    n = names_map
    specs = [
        (n["Hips"], (0.0, 0.0, 0.95), (0.0, 0.0, 1.12), None, False),
        (n["Spine"], (0.0, 0.0, 1.12), (0.0, 0.0, 1.32), n["Hips"], True),
        (n["Chest"], (0.0, 0.0, 1.32), (0.0, 0.0, 1.50), n["Spine"], True),
        (n["Head"], (0.0, 0.0, 1.50), (0.0, 0.0, 1.72), n["Chest"], True),
        # Braço esquerdo (+X)
        (n["LeftArm"], (0.18, 0.0, 1.46), (0.44, 0.0, 1.44), n["Chest"], False),
        (n["LeftForeArm"], (0.44, 0.0, 1.44), (0.68, -0.03, 1.42), n["LeftArm"], True),
        (n["LeftHand"], (0.68, -0.03, 1.42), (0.80, -0.04, 1.41), n["LeftForeArm"], True),
        # Braço direito (-X)
        (n["RightArm"], (-0.18, 0.0, 1.46), (-0.44, 0.0, 1.44), n["Chest"], False),
        (n["RightForeArm"], (-0.44, 0.0, 1.44), (-0.68, -0.03, 1.42), n["RightArm"], True),
        (n["RightHand"], (-0.68, -0.03, 1.42), (-0.80, -0.04, 1.41), n["RightForeArm"], True),
        # Perna esquerda (+X)
        (n["LeftUpLeg"], (0.11, 0.0, 0.95), (0.11, -0.03, 0.52), n["Hips"], False),
        (n["LeftLeg"], (0.11, -0.03, 0.52), (0.11, 0.0, 0.09), n["LeftUpLeg"], True),
        (n["LeftFoot"], (0.11, 0.0, 0.09), (0.11, -0.14, 0.03), None if free_ik_feet else n["LeftLeg"], not free_ik_feet),
        # Perna direita (-X)
        (n["RightUpLeg"], (-0.11, 0.0, 0.95), (-0.11, -0.03, 0.52), n["Hips"], False),
        (n["RightLeg"], (-0.11, -0.03, 0.52), (-0.11, 0.0, 0.09), n["RightUpLeg"], True),
        (n["RightFoot"], (-0.11, 0.0, 0.09), (-0.11, -0.14, 0.03), None if free_ik_feet else n["RightLeg"], not free_ik_feet),
    ]
    return specs


def make_mixamo_rig(with_mesh: bool = True, free_ik_feet: bool = False):
    roles = (
        "Hips", "Spine", "Chest", "Head",
        "LeftArm", "LeftForeArm", "LeftHand",
        "RightArm", "RightForeArm", "RightHand",
        "LeftUpLeg", "LeftLeg", "LeftFoot",
        "RightUpLeg", "RightLeg", "RightFoot",
    )
    nmap = {r: f"mixamorig:{r}" for r in roles}
    return _create_armature_from_spec("MixamoArm", _humanoid_bone_geometry(nmap, free_ik_feet=free_ik_feet), with_mesh=with_mesh)


def make_rigify_rig():
    nmap = {
        "Hips": "DEF-spine",
        "Spine": "DEF-spine.001",
        "Chest": "DEF-spine.003",
        "Head": "DEF-spine.006",
        "LeftArm": "DEF-upper_arm.L",
        "LeftForeArm": "DEF-forearm.L",
        "LeftHand": "DEF-hand.L",
        "RightArm": "DEF-upper_arm.R",
        "RightForeArm": "DEF-forearm.R",
        "RightHand": "DEF-hand.R",
        "LeftUpLeg": "DEF-thigh.L",
        "LeftLeg": "DEF-shin.L",
        "LeftFoot": "DEF-foot.L",
        "RightUpLeg": "DEF-thigh.R",
        "RightLeg": "DEF-shin.R",
        "RightFoot": "DEF-foot.R",
    }
    return _create_armature_from_spec("RigifyArm", _humanoid_bone_geometry(nmap), with_mesh=False)


def make_ue_mannequin_rig():
    nmap = {
        "Hips": "pelvis",
        "Spine": "spine_01",
        "Chest": "spine_03",
        "Head": "head",
        "LeftArm": "upperarm_l",
        "LeftForeArm": "lowerarm_l",
        "LeftHand": "hand_l",
        "RightArm": "upperarm_r",
        "RightForeArm": "lowerarm_r",
        "RightHand": "hand_r",
        "LeftUpLeg": "thigh_l",
        "LeftLeg": "calf_l",
        "LeftFoot": "foot_l",
        "RightUpLeg": "thigh_r",
        "RightLeg": "calf_r",
        "RightFoot": "foot_r",
    }
    return _create_armature_from_spec("UEMannequin", _humanoid_bone_geometry(nmap), with_mesh=False)


def make_custom_alien_tail_rig():
    """Rig com nomes totalmente arbitrários (sem tokens humanos) + cauda de 4 elos para testar topologia pura."""
    nmap = {
        "Hips": "z_hub_0",
        "Spine": "z_col_1",
        "Chest": "z_col_2",
        "Head": "z_dome_3",
        "LeftArm": "z_wingA_pos",
        "LeftForeArm": "z_wingB_pos",
        "LeftHand": "z_claw_pos",
        "RightArm": "z_wingA_neg",
        "RightForeArm": "z_wingB_neg",
        "RightHand": "z_claw_neg",
        "LeftUpLeg": "z_pillarA_pos",
        "LeftLeg": "z_pillarB_pos",
        "LeftFoot": "z_hoof_pos",
        "RightUpLeg": "z_pillarA_neg",
        "RightLeg": "z_pillarB_neg",
        "RightFoot": "z_hoof_neg",
    }
    specs = _humanoid_bone_geometry(nmap)
    # Cauda central posterior de 4 ossos saindo de z_hub_0
    specs.extend([
        ("z_appendage_1", (0.0, 0.04, 0.94), (0.0, 0.24, 0.88), "z_hub_0", False),
        ("z_appendage_2", (0.0, 0.24, 0.88), (0.0, 0.44, 0.84), "z_appendage_1", True),
        ("z_appendage_3", (0.0, 0.44, 0.84), (0.0, 0.64, 0.82), "z_appendage_2", True),
        ("z_appendage_4", (0.0, 0.64, 0.82), (0.0, 0.84, 0.83), "z_appendage_3", True),
    ])
    return _create_armature_from_spec("AlienTailRig", specs, with_mesh=True)


def make_clean_motion_action(
    arm,
    rig_map,
    name: str = "CleanMotion",
    frame_start: int = 1,
    frame_end: int = 33,
):
    """Cria uma animação limpa com pés travados, arcos suaves nos braços, balanço de peso e overlap na cauda."""
    act = bpy.data.actions.new(name)
    arm.animation_data.action = act
    n = frame_end - frame_start + 1

    b_hips = rig_map.bone_for("Hips")
    b_larm = rig_map.bone_for("LeftArm")
    b_lfore = rig_map.bone_for("LeftForeArm")
    b_rarm = rig_map.bone_for("RightArm")
    b_rfore = rig_map.bone_for("RightForeArm")
    tail_bones = rig_map.chains.get("Tail", [])[1:]  # exclui Hips

    for i in range(n):
        f = frame_start + i
        phase = math.tau * (i / float(max(1, n - 1)))

        if b_hips and b_hips in arm.pose.bones:
            pb = arm.pose.bones[b_hips]
            # Para um osso vertical no Blender (+Y local = +Z mundo), move verticalmente mantendo pés no lugar em XY
            pb.location = (0.008 * math.sin(phase), 0.022 * (1.0 - math.cos(2.0 * phase)), 0.0)
            pb.keyframe_insert("location", frame=f)

        if b_larm and b_larm in arm.pose.bones:
            pb = arm.pose.bones[b_larm]
            pb.rotation_euler = (0.42 * math.cos(phase), 0.18 * math.sin(phase), 0.12 * math.cos(phase))
            pb.keyframe_insert("rotation_euler", frame=f)
        if b_lfore and b_lfore in arm.pose.bones:
            pb = arm.pose.bones[b_lfore]
            pb.rotation_euler = (0.28 * math.cos(phase - 0.35), 0.12 * math.sin(phase - 0.35), 0.0)
            pb.keyframe_insert("rotation_euler", frame=f)

        if b_rarm and b_rarm in arm.pose.bones:
            pb = arm.pose.bones[b_rarm]
            pb.rotation_euler = (-0.42 * math.cos(phase), -0.18 * math.sin(phase), -0.12 * math.cos(phase))
            pb.keyframe_insert("rotation_euler", frame=f)
        if b_rfore and b_rfore in arm.pose.bones:
            pb = arm.pose.bones[b_rfore]
            pb.rotation_euler = (-0.28 * math.cos(phase - 0.35), -0.12 * math.sin(phase - 0.35), 0.0)
            pb.keyframe_insert("rotation_euler", frame=f)

        # Cauda com follow-through saudável (+2 frames de lag por elo)
        for k, tb in enumerate(tail_bones, start=1):
            if tb in arm.pose.bones:
                pb = arm.pose.bones[tb]
                lag_rad = math.tau * ((2.0 * k) / float(max(1, n - 1)))
                pb.rotation_euler = (0.18 * math.sin(phase - lag_rad), 0.0, 0.24 * math.cos(phase - lag_rad))
                pb.keyframe_insert("rotation_euler", frame=f)

    bpy.context.scene.frame_set(frame_start)
    return act


def inject_pop(arm, bone_name: str, frame: int = 16) -> None:
    pb = arm.pose.bones[bone_name]
    bpy.context.scene.frame_set(frame)
    pb.rotation_euler = Euler((1.45, -0.95, 0.80), 'XYZ')
    pb.keyframe_insert("rotation_euler", frame=frame)


def inject_euler_flip(arm, bone_name: str, frame_from: int = 18) -> None:
    from ..fixes.action_utils import get_bone_fcurves
    act = arm.animation_data.action
    fcs = get_bone_fcurves(act, bone_name, prop_filter="rotation_euler")
    if not fcs:
        return
    fc = fcs[0]
    for kp in fc.keyframe_points:
        if kp.co.x >= frame_from:
            kp.co.y += math.tau
            kp.handle_left.y += math.tau
            kp.handle_right.y += math.tau
    fc.update()


def inject_foot_slide(arm, foot_bone_name: str, f_start: int = 4, f_end: int = 16, drift_y: float = 0.45) -> None:
    """Injeta deslizamento horizontal puro no plano XY do mundo mantendo Z constante no chão."""
    pb = arm.pose.bones[foot_bone_name]
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    base_mw = (arm.matrix_world @ pb.matrix).copy()
    mw_inv = arm.matrix_world.inverted()
    a_end = int(round(arm.animation_data.action.frame_range[1]))
    span = max(1, f_end - f_start)
    for f in range(1, a_end + 1):
        bpy.context.scene.frame_set(f)
        if f < f_start:
            dy = 0.0
        elif f <= f_end:
            dy = drift_y * ((f - f_start) / float(span))
        else:
            dy = drift_y
        m = base_mw.copy()
        m.translation.y += dy
        pb.matrix = mw_inv @ m
        pb.keyframe_insert("location", frame=f)


def inject_scale_leak(arm, bone_name: str, window: tuple[int, int] = (10, 13), leak_frame: int = 24) -> None:
    pb = arm.pose.bones[bone_name]
    a_start, a_end = int(round(arm.animation_data.action.frame_range[0])), int(round(arm.animation_data.action.frame_range[1]))
    for f in (a_start, window[0] - 1, window[1] + 1, a_end):
        pb.scale = (1.0, 1.0, 1.0)
        pb.keyframe_insert("scale", frame=f)
    for f in range(window[0], window[1] + 1):
        pb.scale = (1.22, 0.88, 1.0)
        pb.keyframe_insert("scale", frame=f)
    pb.scale = (1.35, 1.35, 1.0)
    pb.keyframe_insert("scale", frame=leak_frame)


def inject_stiff_synchronous_tail(arm, tail_bones: list[str], frame_start: int = 1, frame_end: int = 33) -> None:
    n = frame_end - frame_start + 1
    for i in range(n):
        f = frame_start + i
        phase = math.tau * (i / float(max(1, n - 1)))
        for tb in tail_bones:
            pb = arm.pose.bones[tb]
            # Todos os elos oscilam com 0 frames de defasagem entre si (lag = 0, corr = 1.0)
            pb.rotation_euler = (0.22 * math.sin(phase), 0.0, 0.28 * math.cos(phase))
            pb.keyframe_insert("rotation_euler", frame=f)


def make_time_warped_copy(src_action, name: str = "WarpedCopy") -> Any:
    """Cria uma cópia da Action onde a primeira metade é comprimida em 30% do tempo e a segunda esticada."""
    from ..sampler import iter_action_fcurves
    warped = src_action.copy()
    warped.name = name
    f0, f1 = float(src_action.frame_range[0]), float(src_action.frame_range[1])
    span = max(1.0, f1 - f0)

    def warp_t(x: float) -> float:
        u = max(0.0, min(1.0, (x - f0) / span))
        # Curva côncava forte: u^1.85 desloca o meio de u=0.5 para u=0.28 (~7 frames de defasagem!)
        u_w = u ** 1.85
        return f0 + u_w * span

    for fc in iter_action_fcurves(warped):
        for kp in fc.keyframe_points:
            nx = warp_t(float(kp.co.x))
            dx = nx - float(kp.co.x)
            kp.co.x = nx
            kp.handle_left.x += dx
            kp.handle_right.x += dx
        fc.update()
    return warped
