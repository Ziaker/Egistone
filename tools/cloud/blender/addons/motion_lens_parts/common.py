# Motion Lens — parte «common» (utilitários compartilhados e integração com rig_resolver / sampler).
from __future__ import annotations

import bpy
from dataclasses import dataclass
import json
import math
import os
import statistics
import tempfile
from typing import Any
from mathutils import Vector

from .models import score_text, severity_from_score
from .rig_resolver import CORE_ROLES, EXTRA_ROLES, parse_mapping, resolve_rig, resolve_single_bone
from .sampler import _restore_frame, fast_mesh_min_z, iter_action_fcurves


GHOST_COLL = "ML_Ghosts"
TRAIL_COLL = "ML_Trails"
TEMP_COLL = "ML_Temp"
REPORT_TEXT = "ML_Report"
GRAPH_COLORS = {
    "Hips": (0.95, 0.25, 0.20),
    "Head": (0.95, 0.75, 0.15),
    "LeftHand": (0.20, 0.70, 1.00),
    "RightHand": (0.10, 0.95, 0.55),
    "LeftFoot": (0.60, 0.35, 1.00),
    "RightFoot": (1.00, 0.35, 0.75),
    "Energy": (1.00, 1.00, 1.00),
}
DEFAULT_ROLES = CORE_ROLES
SKELETON_EDGES = (
    ("Hips", "Spine"), ("Spine", "Chest"), ("Chest", "Neck"), ("Neck", "Head"),
    ("Hips", "Head"),
    ("Head", "Crest"),
    ("LeftArm", "LeftForeArm"), ("LeftForeArm", "LeftHand"),
    ("RightArm", "RightForeArm"), ("RightForeArm", "RightHand"),
    ("LeftUpLeg", "LeftLeg"), ("LeftLeg", "LeftFoot"),
    ("RightUpLeg", "RightLeg"), ("RightLeg", "RightFoot"),
    ("Hips", "Tail1"), ("Tail1", "Tail2"), ("Tail2", "Tail3"), ("Tail3", "Tail4"),
)
PROFILE_KEYS = (
    "motion_lens_profile_preset",
    "motion_lens_frames", "motion_lens_bones", "motion_lens_bone_map",
    "motion_lens_contact_margin", "motion_lens_locked_speed", "motion_lens_slide_threshold",
    "motion_lens_ground_z", "motion_lens_penetration_tolerance", "motion_lens_pop_min",
    "motion_lens_pop_mad", "motion_lens_direction_min", "motion_lens_direction_dot",
    "motion_lens_rotation_jump", "motion_lens_scale_tolerance", "motion_lens_support_margin",
    "motion_lens_capsule_radius", "motion_lens_hyperextension", "motion_lens_camera_names",
    "motion_lens_pause_speed", "motion_lens_pause_frames",
    "motion_lens_uniform_frames", "motion_lens_uniform_cv",
    "motion_lens_arc_break_angle", "motion_lens_arc_straight_angle",
    "motion_lens_arc_straight_frames", "motion_lens_tangent_break_ratio",
    "motion_lens_extra_motion_min",
    "motion_lens_gimbal_angle", "motion_lens_ease_ratio", "motion_lens_overlap_corr",
    "motion_lens_analyze_color", "motion_lens_color_mode", "motion_lens_color_resolution",
    "motion_lens_color_delta_e_threshold", "motion_lens_color_pause_threshold",
    "motion_lens_color_pause_frames", "motion_lens_color_palette",
    "motion_lens_color_pass_mode", "motion_lens_color_view_mode",
)


def _context(context=None):
    return context or bpy.context


def _armature(context=None, name=None):
    """A Armature em que as ferramentas trabalham: a pedida, a do campo Alvo ou, com ele vazio, a ativa ou a única da cena."""
    context = _context(context)
    if name:
        ob = bpy.data.objects.get(name)
        return ob if ob and ob.type == 'ARMATURE' else None
    if getattr(context.scene, "motion_lens_target", ""):
        target = resolve_target(context)
        if target.type != 'ARMATURE':
            raise RuntimeError(f"Esta ferramenta trabalha em Armature, e o campo Alvo aponta para '{target.name}' ({target.type}): "
                               "troque o Alvo ou limpe o campo")
        return target.obj
    ob = getattr(context, "active_object", None)
    if ob and ob.type == 'ARMATURE':
        return ob
    arms = [o for o in context.scene.objects if o.type == 'ARMATURE']
    return arms[0] if len(arms) == 1 else None


def _target_object(context=None):
    """O objeto do campo Alvo ou, com ele vazio, o ativo: para cor, textura e opacidade, que valem em qualquer malha."""
    context = _context(context)
    name = getattr(context.scene, "motion_lens_target", "")
    if not name:
        return getattr(context, "active_object", None)
    if name not in context.scene.objects:
        raise RuntimeError(f"A cena '{context.scene.name}' nao tem o objeto '{name}', que esta no campo Alvo")
    return context.scene.objects[name]


def _require_evaluated(context, *objects) -> None:
    """Objeto desligado (monitor ou coleção excluída) não é avaliado: ficaria com a última matriz, como se estivesse parado."""
    depsgraph = context.evaluated_depsgraph_get()
    for ob in objects:
        if ob is not None and not ob.evaluated_get(depsgraph).is_evaluated:
            raise RuntimeError(f"'{ob.name}' esta desligado na cena '{context.scene.name}' (icone de monitor ou colecao excluida) "
                               "e o Blender nao calcula o movimento dele: ligue-o para medir")
        rides_bone = True
        while ob is not None:
            if ob.type == 'ARMATURE' and rides_bone:
                still = ("Edit Mode, onde a pose nao vale: saia com Tab" if ob.data.is_editmode else
                         "Rest Position, parado na pose de repouso: volte para Pose Position, na aba Data do rig," if ob.data.pose_position == 'REST' else "")
                if still:
                    raise RuntimeError(f"'{ob.name}' esta em {still} para medir a animacao")
            rides_bone, ob = ob.parent_type == 'BONE', ob.parent


@dataclass(frozen=True)
class Target:
    """O que será analisado e por que foi ele. `character`: rig de vários ossos, que passa pelas regras de corpo."""

    name: str
    type: str
    bone: str | None
    chosen_by: str
    character: bool = False

    @property
    def obj(self):
        return bpy.data.objects[self.name]

    @property
    def label(self) -> str:
        return f"{self.name}/{self.bone}" if self.bone else self.name

    def to_dict(self) -> dict[str, Any]:
        return {"name": self.name, "type": self.type, "bone": self.bone, "chosen_by": self.chosen_by}

    def __iter__(self):
        """`objeto, osso, como = resolve_target(...)` também vale."""
        return iter((self.obj, self.bone, self.chosen_by))

    def __getitem__(self, index):
        return tuple(self)[index]

    def __len__(self) -> int:
        return 3


def _moves_alone(ob, rig) -> bool:
    """Algo além do rig mexe com a malha: Action ou NLA, restrição ou driver, nela ou em quem a carrega?"""
    from .throw.blender_io import _curves_of        # ela importa este módulo

    paths = ("location", "rotation_", "scale", "delta_", "constraints[")
    above = []
    while rig is not None:                          # o que carrega os dois não separa um do outro
        above.append(rig)
        rig = rig.parent
    while ob is not None and ob not in above:
        ad = ob.animation_data
        if (ob.parent_type == 'BONE' and ob.parent is not None or any(not c.mute for c in ob.constraints)
                or _curves_of(ob, lambda path: path.startswith(paths))
                or any(d.data_path.startswith(paths) for d in (ad.drivers if ad else ()))):
            return True
        ob = ob.parent
    return False


def resolve_target(context=None, name: str | None = None, bone: str | None = None) -> Target:
    """Escolhe o alvo da análise, sempre dizendo como: nunca outro objeto em silêncio.

    Ordem: o nome pedido (ou o campo Alvo do painel); o objeto ativo; e só com nada ativo a única Armature da cena.
    Malha deformada por uma Armature, sem nada mais que a mova, leva à Armature: é lá que está o movimento dela.
    """
    context = _context(context)
    scene = context.scene
    why = "nome pedido"
    if not name:
        name, why = getattr(scene, "motion_lens_target", ""), "campo Alvo da cena"
        bone = bone or getattr(scene, "motion_lens_target_bone", "")
    if name:
        ob = scene.objects.get(name)
        if ob is None:
            raise RuntimeError(f"A cena '{scene.name}' nao tem o objeto '{name}'")
    else:
        ob, why = getattr(context, "active_object", None), "objeto ativo"
        if ob is None:
            arms = [o for o in scene.objects if o.type == 'ARMATURE']
            if len(arms) != 1:
                raise RuntimeError(f"Nada ativo e {len(arms)} Armatures na cena: selecione o alvo ou informe o nome dele")
            ob, why = arms[0], "unica Armature da cena, porque nada estava ativo"

    if ob.type == 'MESH':
        rig = next((m.object for m in ob.modifiers if m.type == 'ARMATURE' and m.object), None)
        if rig is not None and not _moves_alone(ob, rig):
            ob, why = rig, f"Armature que deforma a malha '{ob.name}' ({why})"

    if ob.type != 'ARMATURE':
        if bone:
            raise RuntimeError(f"'{ob.name}' e {ob.type} e nao tem o osso '{bone}': escolha a Armature ou limpe o campo Osso")
        return Target(ob.name, ob.type, None, why)
    bones = ob.data.bones
    if bone:
        if bone not in bones:
            raise RuntimeError(f"A Armature '{ob.name}' nao tem o osso '{bone}'. Ela tem: {', '.join(b.name for b in bones[:12])}")
        return Target(ob.name, ob.type, bone, f"osso pedido; {why}")
    if len(bones) == 1:
        return Target(ob.name, ob.type, bones[0].name, f"{why}; rig de um osso so, medido como objeto")
    return Target(ob.name, ob.type, None, why, character=len(bones) > 1)


def rig_to_edit(context=None, name: str | None = None):
    """A Armature que as correções podem editar: a mesma que a análise escolheria, nunca outra em silêncio."""
    target = resolve_target(context, name)
    field = "" if name else getattr(_context(context).scene, "motion_lens_target_bone", "")
    if field and not target.character and target.type == 'ARMATURE' and len(target.obj.data.bones) > 1:
        raise RuntimeError(f"As ferramentas que editam trabalham no personagem inteiro, e o campo Osso esta com '{field}': "
                           "limpe o campo para continuar")
    if target.type != 'ARMATURE':
        raise RuntimeError(f"Selecione um armature: o alvo ({target.chosen_by}) e '{target.name}' ({target.type}), e as correcoes "
                           "automaticas so editam Armature")
    if target.obj.animation_data and target.obj.animation_data.use_tweak_mode:
        raise RuntimeError(f"'{target.name}' esta editando uma faixa NLA, e o Blender nao deixa trocar a Action: saia da faixa com Tab na NLA")
    return target.obj


def _target_text(target: dict[str, Any]) -> str:
    """Nome do alvo para mostrar: "Rig/Carta (ARMATURE)"."""
    return f"{target['name']}{'/' + target['bone'] if target['bone'] else ''} ({target['type']})"


def _score_text(value, digits: int = 1) -> str:
    """Nota para mostrar. Sem dados não é 0 nem 100: é NAO_AVALIADO."""
    return score_text(value, digits)


def _meshes_of(arm, context=None):
    """As malhas que o rig deforma. Com `context`, só as que o Blender calcula nessa cena: a desligada fica parada onde estava."""
    depsgraph = context.evaluated_depsgraph_get() if context else None
    return [
        ob for ob in bpy.data.objects
        if ob.type == 'MESH'
        and any(m.type == 'ARMATURE' and m.object == arm for m in ob.modifiers)
        and (depsgraph is None or ob.evaluated_get(depsgraph).is_evaluated)
    ]


def _collection(scene, name):
    coll = bpy.data.collections.get(name)
    if coll is None:
        coll = bpy.data.collections.new(name)
    if coll not in scene.collection.children_recursive:
        scene.collection.children.link(coll)
    return coll


def _remove_object_and_data(ob):
    data = ob.data
    bpy.data.objects.remove(ob, do_unlink=True)
    if data and data.users == 0:
        if isinstance(data, bpy.types.Mesh):
            bpy.data.meshes.remove(data)
        elif isinstance(data, bpy.types.Curve):
            bpy.data.curves.remove(data)
        elif isinstance(data, bpy.types.Camera):
            bpy.data.cameras.remove(data)


def _clear_collection(name):
    coll = bpy.data.collections.get(name)
    if not coll:
        return
    for ob in list(coll.objects):
        _remove_object_and_data(ob)


def clear_generated():
    for name in (GHOST_COLL, TRAIL_COLL, TEMP_COLL):
        _clear_collection(name)


def _parse_frames(text, scene):
    out = []
    for part in (text or "").replace(";", ",").split(","):
        part = part.strip()
        if not part:
            continue
        try:
            if "-" in part[1:]:
                split_at = part[1:].find("-") + 1
                a, b = int(part[:split_at].strip()), int(part[split_at + 1:].strip())
                step = 1 if b >= a else -1
                out.extend(range(a, b + step, step))
            else:
                out.append(int(part))
        except ValueError:
            continue
    valid = [f for f in out if scene.frame_start <= f <= scene.frame_end]
    return list(dict.fromkeys(valid))


def _parse_mapping(text):
    return parse_mapping(text)


def _resolve_bone(arm, role, mapping=None, rig_map=None):
    return resolve_single_bone(arm, role, mapping=mapping, rig_map=rig_map)


def _color(t):
    t = min(1.0, max(0.0, float(t)))
    r = min(1.0, max(0.0, 2.0 * t))
    b = min(1.0, max(0.0, 1.0 - 2.0 * t))
    g = 1.0 - abs(2.0 * t - 1.0)
    return (r, g, b)


def _material(name, rgb, alpha=1.0):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = (*rgb, alpha)
    node = next((n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if node:
        if "Base Color" in node.inputs:
            node.inputs["Base Color"].default_value = (*rgb, 1.0)
        if "Alpha" in node.inputs:
            node.inputs["Alpha"].default_value = alpha
    return mat


def _world_point(arm, pb, use_tail=False):
    return arm.matrix_world @ (pb.tail if use_tail else pb.head)


def _safe_angle(a, b, c):
    va, vb = a - b, c - b
    if va.length < 1e-8 or vb.length < 1e-8:
        return None
    return math.degrees(va.angle(vb))


def _mesh_min_z(meshes, depsgraph):
    val = fast_mesh_min_z(meshes, depsgraph)
    return None if math.isnan(val) else val


def _median_mad(values):
    if not values:
        return 0.0, 0.0
    med = statistics.median(values)
    mad = statistics.median(abs(v - med) for v in values)
    return med, mad


def _severity(score):
    return severity_from_score(score)


def _point_segment_distance_2d(point, a, b):
    p = Vector((point.x, point.y))
    v0 = Vector((a.x, a.y))
    v1 = Vector((b.x, b.y))
    edge = v1 - v0
    if edge.length_squared < 1e-12:
        return (p - v0).length
    t = max(0.0, min(1.0, (p - v0).dot(edge) / edge.length_squared))
    return (p - (v0 + edge * t)).length


def _segment_distance(a0, a1, b0, b1):
    """Distância mínima entre dois segmentos 3D (trata segmentos degenerados de comprimento zero)."""
    u, v, w = a1 - a0, b1 - b0, a0 - b0
    aa, bb, cc = u.dot(u), u.dot(v), v.dot(v)
    dd, ee = u.dot(w), v.dot(w)
    small = 1e-10
    if aa < small and cc < small:
        return w.length
    if aa < small:
        tc = max(0.0, min(1.0, ee / cc))
        return (w - tc * v).length
    if cc < small:
        sc = max(0.0, min(1.0, -dd / aa))
        return (w + sc * u).length

    den = aa * cc - bb * bb
    if den < small:
        s_num, s_den, t_num, t_den = 0.0, 1.0, ee, cc
    else:
        s_num, s_den = bb * ee - cc * dd, den
        t_num, t_den = aa * ee - bb * dd, den
        if s_num < 0.0:
            s_num, t_num, t_den = 0.0, ee, cc
        elif s_num > s_den:
            s_num, t_num, t_den = s_den, ee + bb, cc
    if t_num < 0.0:
        t_num = 0.0
        if -dd < 0.0:
            s_num = 0.0
        elif -dd > aa:
            s_num, s_den = s_den, s_den
        else:
            s_num, s_den = -dd, aa
    elif t_num > t_den:
        t_num = t_den
        if -dd + bb < 0.0:
            s_num = 0.0
        elif -dd + bb > aa:
            s_num, s_den = s_den, s_den
        else:
            s_num, s_den = -dd + bb, aa
    sc = 0.0 if abs(s_num) < small else s_num / s_den
    tc = 0.0 if abs(t_num) < small else t_num / t_den
    return (w + sc * u - tc * v).length


def _action_keyed_frames(action, slot=None):
    """Extrai frames de keyframes nas Actions em camadas do Blender 5.x."""
    result = set()
    if action is None:
        return result
    for curve in iter_action_fcurves(action, slot):
        for point in curve.keyframe_points:
            result.add(int(round(point.co.x)))
    return result


def _ensure_output_dir(scene):
    raw = (getattr(scene, "motion_lens_output_dir", "") or "//motion_lens_output").strip()
    if raw.startswith("//") and not bpy.data.filepath:
        rel = raw[2:].lstrip("/\\") or "motion_lens_output"
        base_tmp = getattr(bpy.app, "tempdir", "") or tempfile.gettempdir()
        path = os.path.join(base_tmp, rel)
    else:
        path = bpy.path.abspath(raw)
    os.makedirs(path, exist_ok=True)
    return path
