"""Painel das medidas de princípios de animação."""
from __future__ import annotations

import textwrap

import bpy
from bpy.props import BoolProperty, IntProperty, StringProperty

from . import principles_cli
from .principles import report

_ROWS = 12


class ML_OT_principles_audit(bpy.types.Operator):
    bl_idname = "motionlens.principles_audit"
    bl_label = "Medir princípios"
    bl_description = "Antecipação, continuidade, pausas, arcos, linha de ação, contraste, espelhamento, silhueta e ação secundária, na animação do alvo"

    def execute(self, context):
        scene = context.scene
        declared = {k: True for k, on in (("ciclo", scene.motion_lens_principles_loop), ("mecanico", scene.motion_lens_principles_robot), ("acao", scene.motion_lens_principles_action)) if on}
        skip = tuple(x.strip() for x in scene.motion_lens_principles_skip.split(",") if x.strip())
        try:
            result = principles_cli.measure(context, scene.motion_lens_target, skip=skip, declared=declared)[0]
        except Exception as exc:  # noqa: BLE001  o painel mostra o motivo, como os outros botões
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}
        scene.motion_lens_principles_report = "\n".join(report.lines(result))
        found = [a["nivel"] for a in result["alertas"]]
        self.report({'INFO'}, f"{result['clipe']}: {found.count('alerta')} alertas, {found.count('aviso')} avisos")
        return {'FINISHED'}


class ML_OT_principles_go(bpy.types.Operator):
    bl_idname = "motionlens.principles_go"
    bl_label = "Ir ao quadro"
    bl_description = "Leva a linha do tempo ao quadro deste alerta"

    frame: IntProperty()

    def execute(self, context):
        context.scene.frame_set(self.frame)
        return {'FINISHED'}


class ML_PT_principles(bpy.types.Panel):
    bl_label = "Princípios de animação"
    bl_idname = "ML_PT_principles"
    bl_parent_id = "ML_PT_panel"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_options = {'DEFAULT_CLOSED'}

    def draw(self, context):
        scene = context.scene
        col = self.layout.column(align=True)
        col.operator("motionlens.principles_audit", icon='VIEWZOOM')
        row = col.row(align=True)
        row.prop(scene, "motion_lens_principles_action", toggle=True)
        row.prop(scene, "motion_lens_principles_loop", toggle=True)
        row.prop(scene, "motion_lens_principles_robot", toggle=True)
        col.prop(scene, "motion_lens_principles_skip")
        rows = [line for line in scene.motion_lens_principles_report.split("\n") if line]
        wide = max(24, int((context.region.width if context.region else 300) / 7.5) - 8)
        for line in rows[:_ROWS]:
            frame, _, text = line.partition("  ")
            box = self.layout.box().row()
            if frame.lstrip("-").isdigit():
                box.operator("motionlens.principles_go", text=frame, icon='TIME').frame = int(frame)
            words = box.column(align=True)
            for piece in textwrap.wrap(text or line, wide):
                words.label(text=piece)
        if len(rows) > _ROWS:
            self.layout.label(text=f"e mais {len(rows) - _ROWS}, no comando principles-audit")


CLASSES = (ML_OT_principles_audit, ML_OT_principles_go, ML_PT_principles)
PROPERTIES = {
    "motion_lens_principles_action": BoolProperty(name="Ação", default=False, description="É um golpe, lançamento ou pulo: cobra contraste e linha de ação"),
    "motion_lens_principles_loop": BoolProperty(name="Ciclo", default=False, description="O último quadro emenda no primeiro"),
    "motion_lens_principles_robot": BoolProperty(name="Mecânico", default=False, description="Paradas secas e retas são de propósito"),
    "motion_lens_principles_skip": StringProperty(name="Fora do corpo", default="", description="Ossos que não são do corpo, separados por vírgula: a carta na mão, por exemplo"),
    "motion_lens_principles_report": StringProperty(default="", options={'SKIP_SAVE'}),
}
