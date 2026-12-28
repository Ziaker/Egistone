"""Interface modular do Motion Lens com sub-painéis colapsáveis, Score 0–100 e lista interativa de alertas."""
from __future__ import annotations

import textwrap

import bpy
from bpy.props import BoolProperty, EnumProperty, FloatProperty, FloatVectorProperty, IntProperty, StringProperty

from . import principles_ui, squash_ui
from .analysis import get_last_analysis
from .common import _target_text
from .fixes import get_preview_session
from .models import CATEGORY_HANDOFF, CATEGORY_LABELS, CATEGORY_SCREEN, CATEGORY_SPIN, SEVERITY_HIGH, SEVERITY_MEDIUM
from .operators import (
    ML_OT_accept_fix,
    ML_OT_ai_improve_animation,
    ML_OT_analyze,
    ML_OT_analyze_color,
    ML_OT_analyze_opacity,
    ML_OT_apply_texture_fx,
    ML_OT_fix_opacity_loop,
    ML_OT_analyze_exaggeration,
    ML_OT_apply_fix,
    ML_OT_apply_impact,
    ML_OT_apply_preset,
    ML_OT_auto_detect_rig,
    ML_OT_bake_recipe,
    ML_OT_check_baseline,
    ML_OT_clear,
    ML_OT_contact_sheet,
    ML_OT_create_exaggeration_variants,
    ML_OT_create_smear,
    ML_OT_dtw_compare,
    ML_OT_exaggeration_report,
    ML_OT_ghosts,
    ML_OT_graphs,
    ML_OT_html_report,
    ML_OT_hud_interact,
    ML_OT_import_gesture,
    ML_OT_jump_to_issue,
    ML_OT_load_profile,
    ML_OT_match_reference_timing,
    ML_OT_optimize_closed_loop,
    ML_OT_pose_diff,
    ML_OT_preview_fix,
    ML_OT_recipe_from_actions,
    ML_OT_recipe_to_actions,
    ML_OT_reference_overlay,
    ML_OT_reject_fix,
    ML_OT_report,
    ML_OT_save_baseline,
    ML_OT_save_profile,
    ML_OT_silhouette_sheet,
    ML_OT_skeleton_sheet,
    ML_OT_strike,
    ML_OT_toggle_overlay,
    ML_OT_trails,
)
from .profiles import PROFILE_ITEMS
from .texture_fx import FX_EASING_ITEMS, TEXTURE_FX_PRESETS
from .version import VERSION_TEXT
from .video_blender import ML_OT_read_video


def _severity_icon(sev: str) -> str:
    if sev == SEVERITY_HIGH:
        return 'ERROR'
    if sev == SEVERITY_MEDIUM:
        return 'INFO'
    return 'DOT'


def _wrapped(layout, context, text: str) -> None:
    """Texto comprido em várias linhas: um `label` só mostra o que cabe na largura do painel e corta o meio."""
    letters = (context.region.width / context.preferences.system.ui_scale - 65.0) / 6.4
    for line in textwrap.wrap(text, max(16, int(letters))):
        layout.label(text=line)


class ML_PT_panel(bpy.types.Panel):
    bl_label = "Motion Lens " + VERSION_TEXT
    bl_idname = "ML_PT_panel"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_category = "Motion Lens"

    def draw(self, context):
        scene = context.scene
        layout = self.layout

        # Barra de perfil e botões principais
        box = layout.box()
        row = box.row(align=True)
        row.prop(scene, "motion_lens_profile_preset", text="Perfil")
        row.operator("motionlens.apply_preset", text="", icon='IMPORT')

        box.prop_search(scene, "motion_lens_target", scene, "objects", text="Alvo")
        ob = scene.objects.get(scene.motion_lens_target) if scene.motion_lens_target else context.active_object
        if ob is not None and ob.type == 'ARMATURE':
            box.prop_search(scene, "motion_lens_target_bone", ob.data, "bones", text="Osso")
        elif scene.motion_lens_target_bone:
            box.prop(scene, "motion_lens_target_bone", text="Osso")
        if not scene.motion_lens_target:
            box.label(text=f"Ativo: {ob.name} ({ob.type})" if ob is not None else "Nada ativo: escolha o alvo", icon='OBJECT_DATA')

        row = box.row(align=True)
        row.operator("motionlens.analyze", text="Analisar", icon='VIEWZOOM').force_refresh = True
        ov_on = scene.motion_lens_overlay_enabled
        row.operator(
            "motionlens.toggle_overlay",
            text="Overlay ON" if ov_on else "Overlay GPU",
            icon='HIDE_OFF' if ov_on else 'HIDE_ON',
            depress=ov_on,
        )
        row.prop(scene, "motion_lens_live_auto", text="", icon='TIME', toggle=True)

        # Banner de Preview de Auto-Fix reversível
        prv = get_preview_session()
        if prv is not None:
            pbox = layout.box()
            r_info = prv["result"]
            pbox.label(
                text=f"Preview: {r_info['score_before']:.1f} -> {r_info['score_after']:.1f} ({r_info['score_delta']:+.1f} pts)",
                icon='SOLO_ON',
            )
            prow = pbox.row(align=True)
            prow.operator("motionlens.accept_fix", text="Aceitar", icon='CHECKMARK')
            prow.operator("motionlens.reject_fix", text="Rejeitar", icon='CANCEL')

        # Resumo executivo do Score 0-100
        analysis = get_last_analysis()
        if analysis is not None:
            sbox = layout.box()
            head = sbox.row()
            score = analysis.overall_score
            # Sem sinal de visto: a nota mede e alerta, quem julga é o criador
            sc_icon = 'QUESTION' if score is None else ('ERROR' if score < 65 else 'INFO')
            head.label(
                text=f"Score: {analysis.score_text}{'' if score is None else ' / 100'}   ({analysis.rig_map.rig_type})",
                icon=sc_icon,
            )
            who = sbox.column(align=True)
            who.scale_y = 0.75
            who.label(text=f"Alvo: {_target_text(analysis.target)}")
            who.label(text=f"Escolhido por: {analysis.target['chosen_by']}")
            for note in analysis.target["notes"]:
                who.label(text=note, icon='INFO')
            grid = sbox.column(align=True)
            grid.scale_y = 0.85
            for cat_score in analysis.category_scores.values():
                row = grid.split(factor=0.54)
                row.label(text=cat_score.label)
                row.label(text=cat_score.score_text)
        else:
            layout.label(text="Clique em 'Analisar' para medir.", icon='INFO')


class ML_PT_issues(bpy.types.Panel):
    bl_label = "Alertas & Auto-Fix"
    bl_idname = "ML_PT_issues"
    bl_parent_id = "ML_PT_panel"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'

    def draw(self, context):
        scene = context.scene
        layout = self.layout
        analysis = get_last_analysis()

        row = layout.row(align=True)
        row.prop(scene, "motion_lens_issue_filter", text="")
        row.prop(scene, "motion_lens_max_issues", text="Max")

        layout.operator("motionlens.optimize_closed_loop", icon='MOD_SMOOTH')

        if analysis is None or not analysis.issues:
            layout.label(text="Nenhum alerta ativo.", icon='INFO')
            return

        flt = scene.motion_lens_issue_filter
        col = layout.column(align=True)
        shown = 0
        for idx, issue in enumerate(analysis.issues):
            if flt != "ALL" and issue.category != flt and issue.severity != flt:
                continue
            shown += 1
            ibox = col.box()
            top = ibox.row(align=True)
            jmp = top.operator("motionlens.jump_to_issue", text=f"{issue.frame_label} {issue.kind} ({issue.bone})", icon=_severity_icon(issue.severity))
            jmp.issue_index = idx

            if issue.fix_ids and analysis.target.get("type") == 'ARMATURE':     # as correções só editam Armature
                prv_op = top.operator("motionlens.preview_fix", text="", icon='HIDE_OFF')
                prv_op.issue_index = idx
                prv_op.issue_id = issue.id
                prv_op.fix_id = issue.fix_ids[0]

                fix_op = top.operator("motionlens.apply_fix", text="", icon='TOOL_SETTINGS')
                fix_op.issue_index = idx
                fix_op.issue_id = issue.id
                fix_op.fix_id = issue.fix_ids[0]

            sub = ibox.column(align=True)
            sub.scale_y = 0.75
            _wrapped(sub, context, issue.detail)
            if issue.metadata.get("change"):
                _wrapped(sub, context, "Mudar: " + issue.metadata["change"])

        if shown == 0:
            layout.label(text="Nenhum alerta neste filtro.")


class ML_PT_throw(bpy.types.Panel):
    bl_label = "Arremesso: gesto + voo"
    bl_idname = "ML_PT_throw"
    bl_parent_id = "ML_PT_panel"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_options = {'DEFAULT_CLOSED'}

    def draw(self, context):
        col = self.layout.column(align=True)
        col.operator("motionlens.import_gesture", icon='IMPORT')
        col.separator()
        col.operator("motionlens.recipe_to_actions", icon='IMPORT')
        col.operator_menu_enum("motionlens.bake_recipe", "gesture", icon='RENDER_ANIMATION')
        col.operator("motionlens.recipe_from_actions", icon='EXPORT')
        col.separator()
        analysis = get_last_analysis()
        if analysis is None or not analysis.throw:
            col.label(text="Analise um objeto para ver as fases do voo.")
            return
        info = analysis.throw
        if info["target"]["has_gesture"]:
            col.label(text=f"Soltou em f{info['release_s'] * analysis.fps:.0f}, voo ate f{info['contact_s'] * analysis.fps:.0f}")
        else:
            col.label(text="Sem o instante de soltar: marque-o com um marcador 'Soltar'")
        for name, (start, end) in info["phases"].items():
            if end > start:
                col.label(text=f"{name}: {end - start:.3f} s")


class ML_PT_color(bpy.types.Panel):
    bl_label = "Cor & Ritmo (Shader)"
    bl_idname = "ML_PT_color"
    bl_parent_id = "ML_PT_panel"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'

    def draw(self, context):
        scene = context.scene
        col = self.layout.column(align=True)
        col.prop(scene, "motion_lens_analyze_color", text="Analisar cor animada")
        row = col.row(align=True)
        row.prop(scene, "motion_lens_color_mode", text="Modo")
        row.prop(scene, "motion_lens_color_resolution", text="Res")
        row = col.row(align=True)
        row.prop(scene, "motion_lens_color_pass_mode", text="Passe")
        row.prop(scene, "motion_lens_color_view_mode", text="Vista")
        col.prop(scene, "motion_lens_color_delta_e_threshold", text="Limiar ΔE (pop)")
        col.prop(scene, "motion_lens_color_palette", text="Paleta ref.")
        op = col.operator("motionlens.analyze_color", text="Analisar cor", icon='COLOR')
        op.force_refresh = False

        fxbox = self.layout.box().column(align=True)
        fxbox.label(text="Textura & Opacidade (Alpha)")
        fxbox.prop(scene, "motion_lens_texfx_preset", text="Efeito")
        row = fxbox.row(align=True)
        row.prop(scene, "motion_lens_texfx_start", text="Inicio")
        row.prop(scene, "motion_lens_texfx_end", text="Fim")
        row = fxbox.row(align=True)
        row.prop(scene, "motion_lens_texfx_alpha_min", text="Alpha Min")
        row.prop(scene, "motion_lens_texfx_alpha_max", text="Alpha Max")
        fxbox.prop(scene, "motion_lens_texfx_easing", text="Curva")
        if scene.motion_lens_texfx_preset == "DISSOLVE":
            fxbox.prop(scene, "motion_lens_texfx_noise_scale", text="Escala Ruido")
        fxbox.operator("motionlens.apply_texture_fx", text="Gerar Efeito / Fade", icon='NODE_MATERIAL')
        row = fxbox.row(align=True)
        row.operator("motionlens.analyze_opacity", text="Analisar Alpha", icon='IMAGE_ALPHA')
        row.operator("motionlens.fix_opacity_loop", text="Fechar Loop", icon='LOOP_FORWARDS')


class ML_PT_overlay(bpy.types.Panel):
    bl_label = "Viewport GPU & Visualizacao"
    bl_idname = "ML_PT_overlay"
    bl_parent_id = "ML_PT_panel"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'

    def draw(self, context):
        scene = context.scene
        col = self.layout.column(align=True)
        row = col.row(align=True)
        row.prop(scene, "motion_lens_overlay_trails", text="Trilhas 3D", toggle=True)
        row.prop(scene, "motion_lens_overlay_ghosts", text="Onion-Skin", toggle=True)
        row = col.row(align=True)
        row.prop(scene, "motion_lens_overlay_pins", text="Pins Alerta", toggle=True)
        row.prop(scene, "motion_lens_overlay_com", text="COM/Apoio", toggle=True)
        row.prop(scene, "motion_lens_overlay_hud", text="HUD 2D", toggle=True)
        row.prop(scene, "motion_lens_overlay_line_of_action", text="Linha Acao", toggle=True)
        row.prop(scene, "motion_lens_overlay_safe_frame", text="EBU R95", toggle=True)

        col.prop(scene, "motion_lens_overlay_color_mode", text="Cor da Trilha")
        row = col.row(align=True)
        row.prop(scene, "motion_lens_ghost_count", text="Ghosts ±")
        row.prop(scene, "motion_lens_ghost_step", text="Passo")
        col.prop(scene, "motion_lens_alpha")
        col.prop(scene, "motion_lens_bones")
        col.prop(scene, "motion_lens_tick_step")
        col.operator("motionlens.hud_interact", icon='HAND')

        box = self.layout.box().column(align=True)
        box.label(text="Auxiliares de Cena (Objetos)")
        box.prop(scene, "motion_lens_use_tail")
        row = box.row(align=True)
        row.operator("motionlens.trails", text="Curvas 3D")
        row.operator("motionlens.ghosts", text="Malhas Ghost")
        box.operator("motionlens.clear", icon='TRASH')


class ML_PT_strike_exag(bpy.types.Panel):
    bl_label = "Golpe, Exagero & Smear"
    bl_idname = "ML_PT_strike_exag"
    bl_parent_id = "ML_PT_panel"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_options = {'DEFAULT_CLOSED'}

    def draw(self, context):
        scene = context.scene
        col = self.layout.box().column(align=True)
        col.label(text="Analisar e derivar golpe")
        col.prop(scene, "motion_lens_strike_effectors")
        col.prop(scene, "motion_lens_strike_target")
        col.prop(scene, "motion_lens_hold_speed")
        row = col.row(align=True)
        row.prop(scene, "motion_lens_strike_frames")
        row.prop(scene, "motion_lens_hold_frames")
        col.operator("motionlens.strike")
        col.operator("motionlens.apply_impact")

        col = self.layout.box().column(align=True)
        col.label(text="Exagero & Smear 3D v2")
        col.operator("motionlens.ai_improve_animation", icon='AUTO')
        col.prop(scene, "motion_lens_smear_shape")
        col.prop(scene, "motion_lens_smear_bones")
        if scene.motion_lens_smear_shape == 'TORN':         # cor, largura e caminho saem do proprio desenho
            col.prop(scene, "motion_lens_smear_torn_frames")
            col.prop(scene, "motion_lens_smear_min_sweep")
            col.prop(scene, "motion_lens_smear_seed")
            col.prop(scene, "motion_lens_smear_style")
            col.label(text="Inicio, Fim, Passo e Velocidade nao valem para o Rasgado", icon='INFO')
        else:
            row = col.row(align=True)
            row.prop(scene, "motion_lens_smear_animated", text="Animar por Burst")
            row.prop(scene, "motion_lens_smear_camera_align", text="Alinhar Camera")
            col.prop(scene, "motion_lens_smear_use_tail")
            col.prop(scene, "motion_lens_smear_guide")
            col.prop(scene, "motion_lens_smear_width")
            col.prop(scene, "motion_lens_smear_color")
            col.prop(scene, "motion_lens_smear_opacity")
            col.prop(scene, "motion_lens_smear_emission")
        row = col.row(align=True)
        row.prop(scene, "motion_lens_smear_frame_start")
        row.prop(scene, "motion_lens_smear_frame_end")
        col.prop(scene, "motion_lens_smear_frame_step")
        col.prop(scene, "motion_lens_smear_min_speed")
        col.prop(scene, "motion_lens_exaggeration_pin_feet", text="Preservar Pes Plantados")
        col.prop(scene, "motion_lens_exaggeration_strength")
        col.operator("motionlens.analyze_exaggeration")
        col.operator("motionlens.create_smear")
        col.operator("motionlens.create_exaggeration_variants")
        col.operator("motionlens.exaggeration_report")


class ML_PT_compare(bpy.types.Panel):
    bl_label = "Comparacao DTW, Video & Baseline"
    bl_idname = "ML_PT_compare"
    bl_parent_id = "ML_PT_panel"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_options = {'DEFAULT_CLOSED'}

    def draw(self, context):
        scene = context.scene
        col = self.layout.box().column(align=True)
        col.label(text="Ritmo de um video")
        col.operator("motionlens.read_video", icon='FILE_MOVIE')

        col = self.layout.box().column(align=True)
        col.label(text="Alinhamento DTW & Referencia")
        col.prop(scene, "motion_lens_reference_action")
        col.prop(scene, "motion_lens_reference_pose_path")
        col.prop(scene, "motion_lens_compare_align_mode")
        col.operator("motionlens.dtw_compare", icon='MOD_TIME')
        col.operator("motionlens.match_reference_timing", icon='ACTION')
        col.operator("motionlens.reference_overlay")
        col.operator("motionlens.pose_diff")

        col = self.layout.box().column(align=True)
        col.label(text="Gate de Regressao (Baseline)")
        col.prop(scene, "motion_lens_baseline_path")
        row = col.row(align=True)
        row.operator("motionlens.save_baseline")
        row.operator("motionlens.check_baseline")


class ML_PT_export(bpy.types.Panel):
    bl_label = "Dashboard HTML5 & Contact Sheets"
    bl_idname = "ML_PT_export"
    bl_parent_id = "ML_PT_panel"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_options = {'DEFAULT_CLOSED'}

    def draw(self, context):
        scene = context.scene
        col = self.layout.column(align=True)
        col.prop(scene, "motion_lens_frames")
        col.prop(scene, "motion_lens_output_dir")
        col.prop(scene, "motion_lens_camera_names")
        col.operator("motionlens.html_report", icon='URL')
        col.operator("motionlens.contact_sheet")
        col.operator("motionlens.silhouette_sheet")
        col.operator("motionlens.skeleton_sheet")
        col.operator("motionlens.graphs")
        col.operator("motionlens.report")


class ML_PT_settings(bpy.types.Panel):
    bl_label = "Rig Auto-Map, Contrato & Limiares"
    bl_idname = "ML_PT_settings"
    bl_parent_id = "ML_PT_panel"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_options = {'DEFAULT_CLOSED'}

    def draw(self, context):
        scene = context.scene
        col = self.layout.box().column(align=True)
        col.label(text="Mapeamento de Rig & Contrato")
        row = col.row(align=True)
        op_r1 = row.operator("motionlens.auto_detect_rig", text="Diagnosticar Rig", icon='ARMATURE_DATA')
        op_r1.write_to_map_prop = False
        op_r2 = row.operator("motionlens.auto_detect_rig", text="Gravar Mapa", icon='FILE_TICK')
        op_r2.write_to_map_prop = True
        col.prop(scene, "motion_lens_bone_map")
        col.prop(scene, "motion_lens_contract")

        col = self.layout.box().column(align=True)
        col.label(text="Arquivos de Perfil")
        col.prop(scene, "motion_lens_profile_path")
        row = col.row(align=True)
        row.operator("motionlens.save_profile")
        row.operator("motionlens.load_profile")

        col = self.layout.box().column(align=True)
        col.label(text="Limiares Tecnicos")
        col.label(text="Para um corpo de 1,72 m a 24 q/s; ajustados ao rig e ao FPS", icon='INFO')
        col.prop(scene, "motion_lens_contact_margin")
        col.prop(scene, "motion_lens_locked_speed")
        col.prop(scene, "motion_lens_slide_threshold")
        col.prop(scene, "motion_lens_ground_z")
        col.prop(scene, "motion_lens_penetration_tolerance")
        col.prop(scene, "motion_lens_pop_min")
        col.prop(scene, "motion_lens_pop_mad")
        col.prop(scene, "motion_lens_direction_min")
        col.prop(scene, "motion_lens_direction_dot")
        col.prop(scene, "motion_lens_rotation_jump")
        col.prop(scene, "motion_lens_gimbal_angle")
        col.prop(scene, "motion_lens_scale_tolerance")
        col.prop(scene, "motion_lens_support_margin")
        col.prop(scene, "motion_lens_capsule_radius")
        col.prop(scene, "motion_lens_hyperextension")
        col.prop(scene, "motion_lens_pause_speed")
        col.prop(scene, "motion_lens_pause_frames")
        col.prop(scene, "motion_lens_uniform_frames")
        col.prop(scene, "motion_lens_uniform_cv")
        col.prop(scene, "motion_lens_arc_break_angle")
        col.prop(scene, "motion_lens_arc_straight_angle")
        col.prop(scene, "motion_lens_arc_straight_frames")
        col.prop(scene, "motion_lens_tangent_break_ratio")
        col.prop(scene, "motion_lens_ease_ratio")
        col.prop(scene, "motion_lens_overlap_corr")
        col.prop(scene, "motion_lens_extra_motion_min")


classes = (
    ML_OT_analyze,
    ML_OT_import_gesture,
    ML_OT_recipe_to_actions,
    ML_OT_bake_recipe,
    ML_OT_recipe_from_actions,
    ML_OT_analyze_color,
    ML_OT_analyze_opacity,
    ML_OT_apply_texture_fx,
    ML_OT_fix_opacity_loop,
    ML_OT_toggle_overlay,
    ML_OT_hud_interact,
    ML_OT_jump_to_issue,
    ML_OT_preview_fix,
    ML_OT_accept_fix,
    ML_OT_reject_fix,
    ML_OT_apply_fix,
    ML_OT_optimize_closed_loop,
    ML_OT_auto_detect_rig,
    ML_OT_apply_preset,
    ML_OT_dtw_compare,
    ML_OT_match_reference_timing,
    ML_OT_read_video,
    ML_OT_ghosts,
    ML_OT_trails,
    ML_OT_report,
    ML_OT_graphs,
    ML_OT_contact_sheet,
    ML_OT_silhouette_sheet,
    ML_OT_skeleton_sheet,
    ML_OT_reference_overlay,
    ML_OT_pose_diff,
    ML_OT_html_report,
    ML_OT_save_profile,
    ML_OT_load_profile,
    ML_OT_save_baseline,
    ML_OT_check_baseline,
    ML_OT_clear,
    ML_OT_strike,
    ML_OT_apply_impact,
    ML_OT_analyze_exaggeration,
    ML_OT_create_smear,
    ML_OT_create_exaggeration_variants,
    ML_OT_exaggeration_report,
    ML_OT_ai_improve_animation,
    ML_PT_panel,
    ML_PT_issues,
    ML_PT_throw,
    ML_PT_color,
    ML_PT_overlay,
    ML_PT_strike_exag,
    ML_PT_compare,
    ML_PT_export,
    ML_PT_settings,
)


# Sem isto, o Blender pinta de vermelho um caminho "//" que o add-on aceita
BLEND_PATH = {'ANIMATABLE', 'PATH_SUPPORTS_BLEND_RELATIVE'}

PROPERTIES = {
    "motion_lens_profile_preset": EnumProperty(
        name="Perfil",
        items=PROFILE_ITEMS,
        default="CUSTOM",
        description="Arquetipo de movimento que ajusta pesos e tolerancias de diagnostico",
    ),
    "motion_lens_target": StringProperty(
        name="Alvo",
        default="",
        description="Objeto a analisar. Vazio: o objeto ativo; e so sem nada ativo, a unica Armature da cena",
    ),
    "motion_lens_target_bone": StringProperty(
        name="Osso",
        default="",
        description="Osso de nome livre, medido como objeto. Vazio em um rig de varios ossos: personagem inteiro",
    ),
    "motion_lens_overlay_enabled": BoolProperty(name="Live Overlay GPU", default=False),
    "motion_lens_live_auto": BoolProperty(
        name="Auto-Live Update",
        default=False,
        description="Reanalisa o personagem incrementalmente (debounce 150ms) ao editar keyframes",
    ),
    "motion_lens_overlay_trails": BoolProperty(name="Trilhas 3D GPU", default=True),
    "motion_lens_overlay_ghosts": BoolProperty(name="Onion-Skin GPU", default=True),
    "motion_lens_overlay_pins": BoolProperty(name="Pins 3D de Alertas", default=True),
    "motion_lens_overlay_com": BoolProperty(name="COM & Suporte", default=True),
    "motion_lens_overlay_hud": BoolProperty(name="Mini-HUD 2D", default=True),
    "motion_lens_overlay_line_of_action": BoolProperty(
        name="Linha de Acao",
        default=False,
        description="Desenha a linha de acao (quadril -> coluna -> cabeca) no Viewport",
    ),
    "motion_lens_overlay_safe_frame": BoolProperty(
        name="Area Segura EBU R95",
        default=False,
        description="Desenha a margem de seguranca EBU R95 (3,5%) tracejada no Viewport 2D",
    ),
    "motion_lens_overlay_color_mode": EnumProperty(
        name="Cor da Trilha",
        items=[
            ("SPEED", "Mapa de Velocidade", "Azul (lento) -> Amarelo -> Vermelho (pico)"),
            ("CURVATURE", "Curvatura de Arco", "Destaca quebras bruscas de direcao na trilha"),
            ("TIME", "Gradiente Temporal", "Inicio ao fim da animacao"),
            ("BONE", "Cor do Osso", "Mesma paleta dos graficos"),
        ],
        default="SPEED",
    ),
    "motion_lens_ghost_count": IntProperty(name="Fantasmas antes/depois", default=2, min=1, max=6),
    "motion_lens_ghost_step": IntProperty(name="Passo dos fantasmas", default=3, min=1, max=20),
    "motion_lens_issue_index": IntProperty(name="Alerta selecionado", default=0, min=0),
    "motion_lens_issue_filter": EnumProperty(
        name="Filtro de Alertas",
        items=[
            ("ALL", "Todos os alertas", "Mostra todos os alertas priorizados"),
            ("ALTO", "Severidade ALTA", "Apenas alertas criticos"),
            ("timing", "Timing & Spacing", "Pops, falta de ease, reversoes, pausas"),
            ("arcs_overlap", "Arcos & Overlap", "Arcos, tangentes e follow-through"),
            ("contacts_weight", "Contatos & Peso", "Foot slide, penetracao e COM"),
            ("rig_hygiene", "Higiene do Rig", "Gimbal, Euler flip, escala, intersecao"),
            ("contract", "Contrato", "Violacoes contratuais"),
            # No fim: o .blend guarda o número do item, e os da 1.0.0 precisam continuar valendo
            *((key, CATEGORY_LABELS[key], "Pilar de arremesso") for key in (CATEGORY_HANDOFF, CATEGORY_SCREEN, CATEGORY_SPIN)),
        ],
        default="ALL",
    ),
    "motion_lens_frames": StringProperty(
        name="Frames", default="1,5,9,13,17,21,25,29,33,37,41",
        description="Quadros das folhas, dos fantasmas e da sobreposicao. Os que a animacao nao tem saem; se nenhum cai nela, ate 11 espalhados",
    ),
    "motion_lens_alpha": FloatProperty(name="Opacidade", default=0.35, min=0.05, max=1.0),
    "motion_lens_bones": StringProperty(name="Ossos", default="RightHand,LeftHand,RightFoot,LeftFoot,Head,Hips"),
    "motion_lens_use_tail": BoolProperty(name="Usar ponta do osso", default=False),
    "motion_lens_bone_map": StringProperty(name="Mapa JSON", default="{}", description='Ex.: {"Hips":"root"}'),
    "motion_lens_output_dir": StringProperty(name="Saida", subtype='DIR_PATH', options=BLEND_PATH, default="//motion_lens_output"),
    "motion_lens_max_issues": IntProperty(name="Max. alertas", default=12, min=1, max=100),
    "motion_lens_tick_step": IntProperty(name="Passo das marcas", default=5, min=1, max=100),
    "motion_lens_contact_margin": FloatProperty(name="Margem contato", default=0.035, min=0.001, max=1.0, unit='LENGTH'),
    "motion_lens_locked_speed": FloatProperty(name="Velocidade travado", default=0.015, min=0.0001, max=1.0),
    "motion_lens_slide_threshold": FloatProperty(name="Limiar slide", default=0.025, min=0.001, max=1.0, unit='LENGTH'),
    "motion_lens_ground_z": FloatProperty(name="Chao Z", default=0.0, unit='LENGTH'),
    "motion_lens_penetration_tolerance": FloatProperty(name="Tolerancia penetracao", default=0.02, min=0.001, max=1.0, unit='LENGTH'),
    "motion_lens_pop_min": FloatProperty(name="Pop minimo", default=0.08, min=0.001, max=10.0),
    "motion_lens_pop_mad": FloatProperty(name="Pop MAD", default=6.0, min=1.0, max=30.0),
    "motion_lens_direction_min": FloatProperty(name="Movimento minimo", default=0.015, min=0.001, max=1.0),
    "motion_lens_direction_dot": FloatProperty(name="Dot inversao", default=-0.75, min=-1.0, max=0.0),
    "motion_lens_rotation_jump": FloatProperty(name="Salto rotacao (graus)", default=75.0, min=1.0, max=180.0),
    "motion_lens_gimbal_angle": FloatProperty(name="Limiar Gimbal (graus)", default=83.0, min=60.0, max=89.9),
    "motion_lens_scale_tolerance": FloatProperty(name="Tolerancia escala", default=0.02, min=0.001, max=1.0),
    "motion_lens_contract": StringProperty(name="Contrato JSON", default="", subtype='FILE_PATH', options=BLEND_PATH),
    "motion_lens_profile_path": StringProperty(name="Perfil", default="", subtype='FILE_PATH', options=BLEND_PATH),
    "motion_lens_baseline_path": StringProperty(name="Baseline", default="", subtype='FILE_PATH', options=BLEND_PATH),
    "motion_lens_reference_action": StringProperty(name="Action referencia", default=""),
    "motion_lens_reference_pose_path": StringProperty(
        name="Pose Externa (Video JSON/CSV)",
        default="",
        subtype='FILE_PATH', options=BLEND_PATH,
        description="Arquivo pose_track JSON/CSV extraido de video de referencia (ex.: MediaPipe)",
    ),
    "motion_lens_compare_align_mode": EnumProperty(
        name="Alinhamento",
        items=[
            ("DTW", "DTW (Alinhar por Pose)", "Alinha ritmos diferentes usando Dynamic Time Warping"),
            ("LINEAR", "Linear (Tempo 0-100%)", "Comparacao proporcional simples por duracao"),
        ],
        default="DTW",
    ),
    "motion_lens_camera_names": StringProperty(name="Cameras", default="", description="Nomes separados por virgula; vazio usa frontal/lateral/topo"),
    "motion_lens_support_margin": FloatProperty(name="Margem apoio", default=0.12, min=0.001, max=2.0, unit='LENGTH'),
    "motion_lens_capsule_radius": FloatProperty(name="Raio capsula", default=0.07, min=0.001, max=1.0, unit='LENGTH'),
    "motion_lens_hyperextension": FloatProperty(name="Hiperextensao", default=175.0, min=90.0, max=180.0),
    "motion_lens_pause_speed": FloatProperty(name="Velocidade pausa", default=0.006, min=0.0001, max=1.0),
    "motion_lens_pause_frames": IntProperty(name="Frames pausa", default=3, min=2, max=30),
    "motion_lens_uniform_frames": IntProperty(name="Janela uniforme", default=5, min=3, max=60),
    "motion_lens_uniform_cv": FloatProperty(name="CV uniforme", default=0.08, min=0.001, max=1.0),
    "motion_lens_arc_break_angle": FloatProperty(name="Quebra de arco", default=65.0, min=1.0, max=180.0),
    "motion_lens_arc_straight_angle": FloatProperty(name="Arco quase reto", default=2.0, min=0.0, max=45.0),
    "motion_lens_arc_straight_frames": IntProperty(name="Frames arco reto", default=5, min=2, max=60),
    "motion_lens_tangent_break_ratio": FloatProperty(name="Quebra tangente", default=0.65, min=0.01, max=1.0),
    "motion_lens_ease_ratio": FloatProperty(name="Razao falta de ease", default=0.92, min=0.5, max=1.5),
    "motion_lens_overlap_corr": FloatProperty(name="Correlacao sem overlap", default=0.94, min=0.6, max=1.0),
    "motion_lens_extra_motion_min": FloatProperty(name="Movimento extra minimo", default=0.02, min=0.0001, max=2.0),
    "motion_lens_strike_effectors": StringProperty(
        name="Efetores do golpe",
        default="RightHand",
        description="Papeis de ossos separados por virgula",
    ),
    "motion_lens_strike_target": StringProperty(
        name="Objeto alvo opcional",
        default="",
        description="Nome de um objeto/osso alvo na cena para confirmar contato geometrico",
    ),
    "motion_lens_hold_speed": FloatProperty(
        name="Limiar segurada (m/frame)", default=0.01, min=0.0, max=10.0, precision=4,
    ),
    "motion_lens_strike_frames": IntProperty(name="Bote alvo (frames)", default=4, min=1, max=120),
    "motion_lens_hold_frames": IntProperty(name="Segurada alvo (frames)", default=2, min=0, max=120),
    "motion_lens_smear_bones": StringProperty(name="Ossos do smear", default="RightHand,LeftHand"),
    "motion_lens_smear_animated": BoolProperty(name="Animar visibilidade por burst", default=True),
    "motion_lens_smear_camera_align": BoolProperty(name="Alinhar fita a camera", default=True),
    "motion_lens_exaggeration_pin_feet": BoolProperty(name="Preservar pes plantados", default=True),
    "motion_lens_smear_use_tail": BoolProperty(name="Usar ponta dos ossos", default=True),
    "motion_lens_smear_guide": StringProperty(name="Curva guia opcional", default=""),
    "motion_lens_smear_shape": EnumProperty(name="Forma", items=[
        ('RIBBON', "Fita", "Faixa plana ao longo da trajetoria"),
        ('TUBE', "Tubo", "Volume tubular fechado"),
        ('CONE', "Cone", "Volume que afunila"),
        ('DROP', "Gota", "Volume largo no centro"),
        ('BLADE', "Lamina", "Fita afiada nas pontas"),
        ('ARC', "Arco", "Fita de largura suave para golpes curvos"),
        ('ECHO', "Ecos", "Volumes sucessivos ao longo do movimento"),
        ('HULL', "Silhueta inteira", "Casca convexa envolvendo a trajetoria"),
        ('TORN', "Rasgado", "A parte some no instante mais rapido e vira lascas rasgadas no arco dela, com uma aba de dentes antes e depois"),
    ], default='RIBBON'),
    "motion_lens_smear_torn_frames": StringProperty(
        name="Quadros do borrao", default="", description="So no Rasgado: quadros em que o borrao comeca, como 12, 19. Vazio: os picos de velocidade",
    ),
    "motion_lens_smear_min_sweep": FloatProperty(
        name="Varredura minima", default=0.4, min=0.01, max=10.0,
        description="So no Rasgado: quanto a parte precisa andar em 1/30 s para borrar, em tamanhos dela (0,4 = 40%)",
    ),
    "motion_lens_smear_seed": IntProperty(name="Sorteio do rasgo", default=1, min=0, description="So no Rasgado: outro numero, outro desenho de lascas e dentes"),
    "motion_lens_smear_style": StringProperty(
        name="Medidas do rasgo", default="", description="So no Rasgado: medidas trocadas, como long=0.5, slits=3. Vazio: as do video de referencia",
    ),
    "motion_lens_smear_frame_start": IntProperty(name="Inicio", default=1, min=-100000, max=100000),
    "motion_lens_smear_frame_end": IntProperty(name="Fim", default=41, min=-100000, max=100000),
    "motion_lens_smear_frame_step": IntProperty(
        name="Passo (frames)", default=1, min=1, max=30,
        description="De quantos em quantos frames o caminho das malhas de smear e lido. As variantes exageram todos os frames",
    ),
    "motion_lens_smear_width": FloatProperty(name="Espessura (m)", default=0.12, min=0.001, max=5.0, unit='LENGTH'),
    "motion_lens_smear_min_speed": FloatProperty(name="Velocidade minima (m/frame)", default=0.01, min=0.0, max=100.0, precision=4),
    "motion_lens_smear_color": FloatVectorProperty(name="Cor", subtype='COLOR', size=4, default=(0.15, 0.65, 1.0, 1.0), min=0.0, max=1.0),
    "motion_lens_smear_opacity": FloatProperty(name="Opacidade", subtype='FACTOR', default=0.65, min=0.0, max=1.0),
    "motion_lens_smear_emission": FloatProperty(name="Emissao", default=1.5, min=0.0, max=50.0),
    "motion_lens_exaggeration_strength": FloatProperty(name="Intensidade do exagero", subtype='FACTOR', default=0.25, min=0.0, max=1.0),
    "motion_lens_analyze_color": BoolProperty(
        name="Analisar cor animada",
        default=True,
        description="Detecta e pontua animacoes de shader nos materiais do objeto ou armature",
    ),
    "motion_lens_color_mode": EnumProperty(
        name="Modo de leitura de cor",
        items=[
            ("ACCURATE", "Preciso (Pixels)", "Renderiza quadros pequenos EEVEE emission para medir cor real, cobertura e paleta"),
            ("FAST", "Rapido (Sockets)", "Avalia diretamente as FCurves dos nos de shader (muito rapido)"),
        ],
        default="ACCURATE",
    ),
    "motion_lens_color_resolution": IntProperty(
        name="Resolucao da amostra",
        default=64,
        min=16,
        max=256,
        description="Largura e altura (px) usadas no modo preciso",
    ),
    "motion_lens_color_pass_mode": EnumProperty(
        name="Passe de cor",
        items=[
            ("ALBEDO", "Albedo (Emission)", "Avalia Base Color e emissao, sem depender de iluminacao"),
            ("SHADED", "Sombreado (Cena)", "Renderiza com luzes/coat reais para detectar specular flicker"),
        ],
        default="ALBEDO",
    ),
    "motion_lens_color_view_mode": EnumProperty(
        name="Vistas da amostra",
        items=[
            ("SINGLE", "Frontal", "Uma vista (camera ativa ou frontal ortografica)"),
            ("QUAD", "4 Vistas (360°)", "Combina frente, direita, costas e esquerda quando sem camera fixa"),
            ("UV_BAKE", "Bake UV (EMIT)", "Assa textura UV pequena via Cycles CPU para cobrir 100% da superficie"),
        ],
        default="SINGLE",
    ),
    "motion_lens_color_delta_e_threshold": FloatProperty(
        name="Limiar ΔE (pop)",
        default=0.14,
        min=0.01,
        max=1.0,
        precision=3,
        description="Variacao perceptual OKLab entre frames adjacentes acima da qual dispara cor_pop",
    ),
    "motion_lens_color_pause_threshold": FloatProperty(
        name="Limiar ΔE (parada)",
        default=0.004,
        min=0.0001,
        max=0.2,
        precision=4,
    ),
    "motion_lens_color_pause_frames": IntProperty(
        name="Frames cor parada",
        default=6,
        min=2,
        max=120,
    ),
    "motion_lens_color_palette": StringProperty(
        name="Paleta de referencia",
        default="",
        description="JSON inline ou caminho de arquivo com lista de cores RGB ou hex '#rrggbb'",
    ),
    "motion_lens_texfx_preset": EnumProperty(
        name="Preset de Textura/Fade",
        items=TEXTURE_FX_PRESETS,
        default="FADE_OUT",
    ),
    "motion_lens_texfx_start": IntProperty(name="Inicio do efeito", default=1, min=-100000, max=100000),
    "motion_lens_texfx_end": IntProperty(name="Fim do efeito", default=48, min=-100000, max=100000),
    "motion_lens_texfx_alpha_min": FloatProperty(name="Alpha Min", default=0.0, min=0.0, max=1.0, subtype='FACTOR'),
    "motion_lens_texfx_alpha_max": FloatProperty(name="Alpha Max", default=1.0, min=0.0, max=1.0, subtype='FACTOR'),
    "motion_lens_texfx_easing": EnumProperty(name="Curva do efeito", items=FX_EASING_ITEMS, default="SMOOTH"),
    "motion_lens_texfx_noise_scale": FloatProperty(name="Escala do ruido", default=6.0, min=0.5, max=100.0),
}
classes += squash_ui.CLASSES + principles_ui.CLASSES
PROPERTIES.update({**squash_ui.PROPERTIES, **principles_ui.PROPERTIES})
