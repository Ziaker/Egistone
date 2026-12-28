"""Painel e botões de squash & stretch."""
from __future__ import annotations

import bpy
from bpy.props import BoolProperty, FloatProperty, StringProperty

from . import squash_blender
from .squash_stretch import ROLES, Style


def _target(context) -> tuple[str, str]:
    """O campo Alvo do painel; vazio, a peça ativa, e não a Armature que a move."""
    scene, active = context.scene, context.active_object
    if scene.motion_lens_target or active is None:
        return scene.motion_lens_target, scene.motion_lens_target_bone
    return active.name, ""


def _run(operator, action):
    try:
        text = action()
    except Exception as exc:  # noqa: BLE001  o painel mostra o motivo, como os outros botões
        operator.report({'ERROR'}, str(exc))
        return {'CANCELLED'}
    operator.report({'INFO'}, text)
    return {'FINISHED'}


def _lines(result) -> str:
    rows = [f"{e['inicio']}-{e['fim']}  {e['papel']}: {e['tipo']} {e['quanto']:.2f}" for e in result["eventos"]]
    rows += [f"{a['quadro']}  ALERTA {a['texto']}" for a in result["alertas"]]
    rows += [f"{a['quadro']}  FALTA {a['texto']}" for a in result["falta"]]
    if result["nota"]:
        rows.append(result["nota"])
    return "\n".join(rows or ["Nenhum squash & stretch, e o movimento nao pede"])


class ML_OT_squash_audit(bpy.types.Operator):
    bl_idname = "motionlens.squash_audit"
    bl_label = "Reconhecer"
    bl_description = "Mostra onde a peca estica e amassa, o que esta errado e o que falta. " + "; ".join(f"{k}: {v}" for k, v in ROLES.items())

    def execute(self, context):
        def go():
            result = squash_blender.audit(context, *_target(context))
            context.scene.motion_lens_squash_report = _lines(result)
            return f"{result['alvo']}: {len(result['eventos'])} momentos, {len(result['alertas'])} alertas, {len(result['falta'])} faltas"
        return _run(self, go)


class ML_OT_squash_create(bpy.types.Operator):
    bl_idname = "motionlens.squash_create"
    bl_label = "Criar"
    bl_description = "Cria a deformacao a partir do movimento. A malha e as chaves nao mudam; criar de novo troca a anterior"
    bl_options = {'REGISTER', 'UNDO'}

    def execute(self, context):
        def go():
            scene = context.scene
            accents = [scene.frame_current] if scene.motion_lens_squash_accent else None
            result = squash_blender.create(context, *_target(context), Style(forca=scene.motion_lens_squash_strength), None, accents, scene.motion_lens_squash_loop)
            scene.motion_lens_squash_report = _lines(result["depois"])
            return f"{result['alvo']}: {len(result['batidas'])} batidas em {len(result['malhas'])} malhas. " + " ".join(result["notas"])
        return _run(self, go)


class ML_OT_squash_clear(bpy.types.Operator):
    bl_idname = "motionlens.squash_clear"
    bl_label = "Tirar"
    bl_description = "Tira da cena toda a deformacao criada aqui"
    bl_options = {'REGISTER', 'UNDO'}

    def execute(self, context):
        def go():
            context.scene.motion_lens_squash_report = ""
            return f"Retirado de {len(squash_blender.clear(context)['malhas'])} malhas"
        return _run(self, go)


class ML_PT_squash(bpy.types.Panel):
    bl_label = "Squash & Stretch"
    bl_idname = "ML_PT_squash"
    bl_parent_id = "ML_PT_panel"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_options = {'DEFAULT_CLOSED'}

    def draw(self, context):
        scene = context.scene
        col = self.layout.column(align=True)
        col.operator("motionlens.squash_audit", icon='VIEWZOOM')
        col.separator()
        col.prop(scene, "motion_lens_squash_strength")
        col.prop(scene, "motion_lens_squash_accent")
        col.prop(scene, "motion_lens_squash_loop")
        row = col.row(align=True)
        row.operator("motionlens.squash_create", icon='MOD_SIMPLEDEFORM')
        row.operator("motionlens.squash_clear", icon='X')
        if scene.motion_lens_squash_report:
            box = self.layout.box().column(align=True)
            for line in scene.motion_lens_squash_report.split("\n")[:14]:
                box.label(text=line)


CLASSES = (ML_OT_squash_audit, ML_OT_squash_create, ML_OT_squash_clear, ML_PT_squash)
PROPERTIES = {
    "motion_lens_squash_strength": FloatProperty(name="Forca", default=1.0, min=0.0, max=3.0, soft_max=1.5,
                                                 description="0 nada, 1 como no video de referencia"),
    "motion_lens_squash_accent": BoolProperty(name="Destaque no quadro atual", default=False,
                                              description="Amassa antes e salta neste quadro, mesmo sem deslocamento"),
    "motion_lens_squash_loop": BoolProperty(name="Ciclo", default=False, description="O ultimo quadro emenda no primeiro"),
    "motion_lens_squash_report": StringProperty(default="", options={'SKIP_SAVE'}),
}
