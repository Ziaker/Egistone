"""Operadores do Motion Lens (mantém 100% dos operadores legados + Auto-Fix, Live HUD, Auto-Rig, DTW e gestos)."""
from __future__ import annotations

import json
import os

import bpy

from .analysis import analyze_motion, get_last_analysis
from .color_analysis import analyze_color_animation, clear_color_cache
from .texture_fx import (
    TextureFxNotApplicable,
    analyze_opacity_animation,
    apply_texture_fx_preset,
    fix_opacity_loop,
)
from .common import _armature, _target_object, _target_text, clear_generated
from .comparison import compare_baseline, render_pose_diff_heatmap, render_reference_overlay_sheet, save_baseline
from .contract import load_profile, save_profile
from .exaggeration import (
    analyze_exaggeration,
    build_agent_exaggeration_report,
    clear_exaggeration_generated,
    create_exaggeration_variants,
    create_smear_meshes,
    run_agent_animation_pipeline,
)
from .fixes import (
    accept_preview_fix,
    apply_single_fix,
    get_preview_session,
    preview_fix,
    reject_preview_fix,
    run_closed_loop_optimizer,
)
from .ghosts import create_ghosts, create_trails, write_report
from .graphs import render_graphs
from .profiles import apply_preset_to_scene
from .report import build_html_report
from .rig_resolver import resolve_rig
from .sampler import clear_sample_cache
from .sheets import render_contact_sheet, render_skeleton_sheet
from .strikes import analyze_strike, apply_impact
from .throw.blender_io import import_gesture
from .throw.recipe import Recipe
from .throw.recipe_blender import SLOT_KEY, actions_to_recipe, bake_gesture, recipe_actions, recipe_to_actions
from .video_blender import clear_video_marks
from .viewport_overlay import (
    ensure_overlay_handlers,
    hud_frame_from_mouse,
    tag_redraw_all_view3d,
)


def _rig(context) -> str:
    """Nome do rig em que a ferramenta vai trabalhar, para a mensagem. Sem rig, quem reclama é a própria ferramenta."""
    arm = _armature(context)
    return arm.name if arm else ""


def _measured() -> str:
    """Alvo da última análise, para a mensagem do que foi desenhado ou gravado a partir dela."""
    return _target_text(get_last_analysis().target)


class ML_OT_analyze(bpy.types.Operator):
    bl_idname = "motionlens.analyze"
    bl_label = "Analisar animacao"
    bl_description = "Mede o alvo (personagem, objeto ou osso) do zero e atualiza o Score 0-100 e o Viewport Overlay"

    force_refresh: bpy.props.BoolProperty(name="Medir do zero", default=True)

    def execute(self, context):
        try:
            res = analyze_motion(context, use_cache=not self.force_refresh)
            ensure_overlay_handlers()
            tag_redraw_all_view3d()
            cdata = res.color_analysis or {}
            cor_tag = (
                f" | cor: ΔE {cdata.get('mean_delta_e', 0.0):.3f} ({cdata.get('mode', '-')})"
                if cdata.get("has_animated_color") else ""
            )
            self.report(
                {'INFO'},
                f"{_target_text(res.target)}: Score {res.score_text} | {res.count_text} | "
                f"rig:{res.rig_map.rig_type} ({res.cache_stats.get('mode')}){cor_tag} | alvo: {res.target['chosen_by']}",
            )
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


def _look_through_camera(context) -> None:
    for area in context.window.screen.areas:
        if area.type == 'VIEW_3D':
            area.spaces.active.region_3d.view_perspective = 'CAMERA'


class ML_OT_import_gesture(bpy.types.Operator):
    bl_idname = "motionlens.import_gesture"
    bl_label = "Importar gesto (JSON)"
    bl_description = "Le uma gravacao do jogo e cria uma cena por lancamento: carta, dedo, camera, slots e o instante de soltar"
    bl_options = {'REGISTER', 'UNDO'}

    filepath: bpy.props.StringProperty(name="Arquivo", subtype='FILE_PATH')
    filter_glob: bpy.props.StringProperty(default="*.json", options={'HIDDEN'})
    only: bpy.props.StringProperty(name="So trilhas com", default="", description="Parte do nome da trilha; vazio importa todas")

    def invoke(self, context, event):
        context.window_manager.fileselect_add(self)
        return {'RUNNING_MODAL'}

    def execute(self, context):
        try:
            made = import_gesture(bpy.path.abspath(self.filepath), context, self.only.strip())
            _look_through_camera(context)
            for note in (note for item in made for note in item["notes"]):
                self.report({'WARNING'}, note)
            self.report({'INFO'}, f"{len(made)} cenas: {', '.join(item['scene'] for item in made)}. A carta ja esta ativa: clique em Analisar")
            return {'FINISHED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_recipe_to_actions(bpy.types.Operator):
    bl_idname = "motionlens.recipe_to_actions"
    bl_label = "Abrir receita (JSON)"
    bl_description = "Cria uma Action editavel por slot, cada uma em um Empty novo: um canal por curva da receita, 1 quadro = 1% do voo"
    bl_options = {'REGISTER', 'UNDO'}

    filepath: bpy.props.StringProperty(name="Arquivo", subtype='FILE_PATH')
    filter_glob: bpy.props.StringProperty(default="*.json", options={'HIDDEN'})

    def invoke(self, context, event):
        context.window_manager.fileselect_add(self)
        return {'RUNNING_MODAL'}

    def execute(self, context):
        try:
            made = recipe_to_actions(Recipe.load(bpy.path.abspath(self.filepath)), context)
            owners = [o for o in context.scene.objects if o.animation_data and o.animation_data.action in made]
            context.view_layer.update()                    # sem isto, a seleção dos Empties recém-criados se perde
            for ob in context.view_layer.objects:
                ob.select_set(ob in owners)
            context.view_layer.objects.active = owners[0]
            self.report({'INFO'}, f"{', '.join(a.name for a in made)}: edite as curvas no Graph Editor")
            return {'FINISHED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_bake_recipe(bpy.types.Operator):
    bl_idname = "motionlens.bake_recipe"
    bl_label = "Assar previa"
    bl_description = "Cena nova com o lancamento que as Actions da receita dao agora: o slot do Empty ativo, ou todos se nenhum estiver ativo"
    bl_options = {'REGISTER', 'UNDO'}

    gesture: bpy.props.EnumProperty(
        name="Gesto", default="rapido", description="Como a carta sai da mao na previa",
        items=(("calmo", "Calmo", "Solta parada"), ("medio", "Medio", "Puxao medio"), ("rapido", "Rapido", "Puxao rapido")),
    )

    def execute(self, context):
        try:
            active = context.active_object
            actions = recipe_actions(active)
            if not actions:
                raise ValueError("Nenhum objeto usa uma Action de receita: abra uma receita primeiro")
            recipe, notes = actions_to_recipe(actions)
            own = active.animation_data.action if active is not None and active.animation_data else None
            made = bake_gesture(recipe, [own[SLOT_KEY]] if own in actions else range(len(recipe.data["slots"])), self.gesture, context)
            _look_through_camera(context)
            self.report({'INFO'}, f"Previa em {', '.join(item['scene'] for item in made)}; curvas que mudaram na receita: {len(notes)}")
            return {'FINISHED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_recipe_from_actions(bpy.types.Operator):
    bl_idname = "motionlens.recipe_from_actions"
    bl_label = "Salvar receita (JSON)"
    bl_description = "Le as Actions da receita de volta para um arquivo JSON, sem mexer nelas"
    bl_options = {'REGISTER'}

    filepath: bpy.props.StringProperty(name="Arquivo", subtype='FILE_PATH', default="receita.json")
    filter_glob: bpy.props.StringProperty(default="*.json", options={'HIDDEN'})
    check_existing: bpy.props.BoolProperty(default=True, options={'HIDDEN'})

    def invoke(self, context, event):
        context.window_manager.fileselect_add(self)
        return {'RUNNING_MODAL'}

    def execute(self, context):
        try:
            actions = recipe_actions(context.active_object)
            if not actions:
                raise ValueError("Nenhum objeto usa uma Action de receita: abra uma receita primeiro")
            if os.path.basename(self.filepath.strip()).casefold() in ("", ".json"):
                raise ValueError("Diga o nome do arquivo em que a receita sera salva")
            recipe, notes = actions_to_recipe(actions)
            path = recipe.save(bpy.path.ensure_ext(bpy.path.abspath(self.filepath), ".json"))
            for note in notes:
                self.report({'INFO'}, note)
            self.report({'INFO'}, f"Receita salva em {path}; {'curvas iguais as do arquivo original' if not notes else 'veja acima o que mudou'}")
            return {'FINISHED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_analyze_color(bpy.types.Operator):
    bl_idname = "motionlens.analyze_color"
    bl_label = "Analisar cor animada"
    bl_description = "Amostra materiais com shader animado (pixels ou sockets) e calcula metricas perceptuais OKLab ΔE"

    force_refresh: bpy.props.BoolProperty(name="Ignorar cache", default=False)

    def execute(self, context):
        try:
            if self.force_refresh:
                clear_color_cache()
            ob = _target_object(context)
            res = analyze_color_animation(
                context=context,
                target_obj=ob,
                use_cache=not self.force_refresh,
                force_analyze=True,
            )
            if not res.get("has_animated_color"):
                self.report({'WARNING'}, res.get("reason") or "Nenhuma malha com material encontrada no alvo")
                return {'CANCELLED'}
            n_iss = len(res.get("issues", ()))
            seen = ("cobertura, dominantes e paleta so no modo Preciso" if res.get("mode") == "FAST" else
                    f"cobertura {res.get('coverage_mean', 0.0)*100:.1f}% | {res.get('dominant_count', 0)} dominantes")
            self.report(
                {'INFO'},
                f"{ob.name} | cor ({res.get('mode')}): ΔE medio {res.get('mean_delta_e', 0.0):.4f} | "
                f"{seen} | {n_iss} alertas ({res.get('cache_mode')})",
            )
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_apply_texture_fx(bpy.types.Operator):
    bl_idname = "motionlens.apply_texture_fx"
    bl_label = "Gerar Efeito / Fade de Textura"
    bl_description = "Clona o material e aplica preset nao destrutivo de opacidade (fade/pulso/dissolve/scroll)"
    bl_options = {'REGISTER', 'UNDO'}

    def execute(self, context):
        sc = context.scene
        try:
            ob = _target_object(context)
            res = apply_texture_fx_preset(
                context=context,
                target_obj=ob,
                preset=sc.motion_lens_texfx_preset,
                frame_start=sc.motion_lens_texfx_start,
                frame_end=sc.motion_lens_texfx_end,
                min_alpha=sc.motion_lens_texfx_alpha_min,
                max_alpha=sc.motion_lens_texfx_alpha_max,
                easing=sc.motion_lens_texfx_easing,
                noise_scale=sc.motion_lens_texfx_noise_scale,
            )
            self.report(
                {'INFO'},
                f"{ob.name}: efeito {res['preset']} criado em {len({m['result_material'] for m in res['materials']})} material(is) "
                f"de {len({m['object'] for m in res['materials']})} malha(s) (f{res['frames'][0]}..f{res['frames'][1]})",
            )
            for msg in res["warnings"]:
                self.report({'WARNING'}, msg)
            return {'FINISHED'}
        except TextureFxNotApplicable as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_analyze_opacity(bpy.types.Operator):
    bl_idname = "motionlens.analyze_opacity"
    bl_label = "Analisar Opacidade (Alpha)"
    bl_description = "Audita curvas de Alpha/Dissolve do material ativo (saltos, loop aberto, minimo/maximo)"

    def execute(self, context):
        try:
            ob = _target_object(context)
            res = analyze_opacity_animation(context=context, target_obj=ob)
            if not res.get("has_opacity_data"):
                self.report({'WARNING'}, "Nenhum material com socket Alpha encontrado")
                return {'CANCELLED'}
            self.report(
                {'INFO'},
                f"{ob.name} | alpha ({res['source_mode']}): {res['opacity_min']:.2f}..{res['opacity_max']:.2f} | "
                f"loop Δα={res['loop_delta_alpha']:.3f} | {len(res['issues'])} alertas",
            )
            return {'FINISHED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_fix_opacity_loop(bpy.types.Operator):
    bl_idname = "motionlens.fix_opacity_loop"
    bl_label = "Fechar Loop de Opacidade"
    bl_description = "Clona a Action do material e fecha suavemente o loop das curvas de opacidade/textura"
    bl_options = {'REGISTER', 'UNDO'}

    def execute(self, context):
        try:
            ob = _target_object(context)
            res = fix_opacity_loop(context=context, target_obj=ob)
            if not res["cloned_action"]:
                self.report({'WARNING'}, "Nenhuma curva de material para fechar: ou nao ha, ou o loop ja fecha")
                return {'CANCELLED'}
            self.report(
                {'INFO'},
                f"{ob.name}: loop fechado em {len(res['cloned_actions'])} material(is) ({res['modified_curves']} curvas)",
            )
            return {'FINISHED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_toggle_overlay(bpy.types.Operator):
    bl_idname = "motionlens.toggle_overlay"
    bl_label = "Alternar Live Overlay GPU"
    bl_description = "Ativa ou desativa trilhas 3D, ghosts GPU, pins de alertas, prumo do COM e mini-HUD 2D sem criar objetos"

    def execute(self, context):
        scene = context.scene
        scene.motion_lens_overlay_enabled = not scene.motion_lens_overlay_enabled
        if scene.motion_lens_overlay_enabled:
            if get_last_analysis() is None:
                try:
                    analyze_motion(context)
                except Exception as exc:
                    scene.motion_lens_overlay_enabled = False
                    self.report({'ERROR'}, str(exc))
                    return {'CANCELLED'}
            ensure_overlay_handlers()
        tag_redraw_all_view3d()
        return {'FINISHED'}


class ML_OT_hud_interact(bpy.types.Operator):
    bl_idname = "motionlens.hud_interact"
    bl_label = "Interagir HUD (Scrub / Clicar Alertas)"
    bl_description = "Permite clicar ou arrastar sobre o mini-grafico do HUD 2D para pular aos frames com alerta (ESC encerra)"

    _dragging: bool = False

    def modal(self, context, event):
        if not getattr(context.scene, "motion_lens_overlay_enabled", False):
            return {'FINISHED'}
        if event.type == 'ESC':
            self.report({'INFO'}, "Interacao do HUD encerrada")
            return {'FINISHED'}

        if event.type == 'LEFTMOUSE':
            frame, issue_idx = hud_frame_from_mouse(event.mouse_region_x, event.mouse_region_y)
            if event.value == 'PRESS' and frame is not None:
                self._dragging = True
                context.scene.frame_set(frame)
                if issue_idx is not None:
                    context.scene.motion_lens_issue_index = issue_idx
                    _select_issue_bone(context, issue_idx)
                tag_redraw_all_view3d()
                return {'RUNNING_MODAL'}
            if event.value == 'RELEASE':
                self._dragging = False

        if event.type == 'MOUSEMOVE' and self._dragging:
            frame, _ = hud_frame_from_mouse(event.mouse_region_x, event.mouse_region_y)
            if frame is not None:
                context.scene.frame_set(frame)
                tag_redraw_all_view3d()
                return {'RUNNING_MODAL'}

        return {'PASS_THROUGH'}

    def invoke(self, context, event):
        if context.area.type != 'VIEW_3D':
            self.report({'WARNING'}, "Use em uma View 3D")
            return {'CANCELLED'}
        if not context.scene.motion_lens_overlay_enabled:
            context.scene.motion_lens_overlay_enabled = True
        if get_last_analysis() is None:
            try:
                analyze_motion(context)
            except Exception as exc:
                self.report({'ERROR'}, str(exc))
                return {'CANCELLED'}
        ensure_overlay_handlers()
        context.window_manager.modal_handler_add(self)
        self.report({'INFO'}, "HUD interativo ativo: clique na mini-timeline p/ navegar (ESC p/ sair)")
        return {'RUNNING_MODAL'}


def _select_issue_bone(context, issue_index: int) -> None:
    analysis = get_last_analysis()
    arm = _armature(context, analysis.armature) if analysis else None
    if arm is None or not (0 <= issue_index < len(analysis.issues)):
        return
    issue = analysis.issues[issue_index]
    bname = analysis.rig_map.control_for(issue.bone) or analysis.rig_map.bone_for(issue.bone) or issue.bone
    if bname in arm.pose.bones:
        pb = arm.pose.bones[bname]
        try:
            for other in arm.pose.bones:
                if hasattr(other, "select"):
                    other.select = (other == pb)
                elif hasattr(other.bone, "select"):
                    other.bone.select = (other == pb)
            arm.data.bones.active = pb.bone
        except Exception:
            pass


class ML_OT_jump_to_issue(bpy.types.Operator):
    bl_idname = "motionlens.jump_to_issue"
    bl_label = "Ir ao frame do alerta"
    bl_description = "Salta para o frame exato do alerta e seleciona o osso correspondente"

    issue_index: bpy.props.IntProperty(name="Indice", default=0)

    def execute(self, context):
        try:
            analysis = get_last_analysis() or analyze_motion(context)
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}
        if not (0 <= self.issue_index < len(analysis.issues)):
            self.report({'WARNING'}, "Alerta fora da lista atual")
            return {'CANCELLED'}
        issue = analysis.issues[self.issue_index]
        context.scene.motion_lens_issue_index = self.issue_index
        context.scene.frame_set(issue.frame)
        _select_issue_bone(context, self.issue_index)
        tag_redraw_all_view3d()
        return {'FINISHED'}


class ML_OT_preview_fix(bpy.types.Operator):
    bl_idname = "motionlens.preview_fix"
    bl_label = "Preview Fix"
    bl_description = "Cria preview reversivel da correcao automatica mostrando o ganho de score antes de confirmar"
    bl_options = {'REGISTER', 'UNDO'}

    issue_index: bpy.props.IntProperty(name="Indice", default=-1)
    issue_id: bpy.props.StringProperty(name="ID", default="")
    fix_id: bpy.props.StringProperty(name="Fix ID", default="")

    def execute(self, context):
        try:
            idx = self.issue_index if self.issue_index >= 0 else context.scene.motion_lens_issue_index
            res = preview_fix(
                context,
                issue_id=self.issue_id or None,
                issue_index=idx,
                fix_id=self.fix_id or None,
            )
            tag_redraw_all_view3d()
            self.report(
                {'INFO'},
                f"{res['armature']} | preview {res['fix_id']}: Score {res['score_before']:.1f} -> {res['score_after']:.1f} ({res['score_delta']:+.1f})",
            )
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_accept_fix(bpy.types.Operator):
    bl_idname = "motionlens.accept_fix"
    bl_label = "Aceitar Fix"
    bl_description = "Confirma o preview ativo mantendo a Action derivada corrigida"
    bl_options = {'REGISTER', 'UNDO'}

    def execute(self, context):
        try:
            res = accept_preview_fix(context)
            tag_redraw_all_view3d()
            self.report({'INFO'}, f"{res['armature']}: correcao confirmada em {res['active_action']} ({res['score_delta']:+.1f} pts)")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_reject_fix(bpy.types.Operator):
    bl_idname = "motionlens.reject_fix"
    bl_label = "Rejeitar Fix"
    bl_description = "Descarta o preview ativo e restaura intacta a Action original"
    bl_options = {'REGISTER', 'UNDO'}

    def execute(self, context):
        try:
            session = get_preview_session()
            restored = reject_preview_fix(context)
            tag_redraw_all_view3d()
            self.report({'INFO'}, f"{session['result']['armature']}: preview descartado; Action '{restored}' restaurada" if session else "Nenhum preview ativo")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_apply_fix(bpy.types.Operator):
    bl_idname = "motionlens.apply_fix"
    bl_label = "Aplicar Fix (Derivada)"
    bl_description = "Aplica imediatamente a correcao automatica em uma Action derivada sem alterar a fonte"
    bl_options = {'REGISTER', 'UNDO'}

    issue_index: bpy.props.IntProperty(name="Indice", default=-1)
    issue_id: bpy.props.StringProperty(name="ID", default="")
    fix_id: bpy.props.StringProperty(name="Fix ID", default="")

    def execute(self, context):
        try:
            idx = self.issue_index if self.issue_index >= 0 else context.scene.motion_lens_issue_index
            res = apply_single_fix(
                context,
                issue_id=self.issue_id or None,
                issue_index=idx,
                fix_id=self.fix_id or None,
                create_derived=True,
            )
            tag_redraw_all_view3d()
            self.report(
                {'INFO'},
                f"{res['armature']} | {res['active_action']}: Score {res['score_before']:.1f} -> {res['score_after']:.1f} ({res['score_delta']:+.1f})",
            )
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_optimize_closed_loop(bpy.types.Operator):
    bl_idname = "motionlens.optimize_closed_loop"
    bl_label = "Otimizar Tudo (Closed-Loop)"
    bl_description = "Itera correcoes seguras aceitando apenas passos que aumentam o Score sem violar contratos"
    bl_options = {'REGISTER', 'UNDO'}

    def execute(self, context):
        try:
            summary = run_closed_loop_optimizer(context, max_iterations=6, activate_result=True)
            tag_redraw_all_view3d()
            self.report(
                {'INFO'},
                f"{summary['armature']} | {summary['result_action']}: {summary['accepted_fixes']} fixes aceitos | "
                f"Score {summary['score_before']:.1f} -> {summary['score_after']:.1f}",
            )
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_auto_detect_rig(bpy.types.Operator):
    bl_idname = "motionlens.auto_detect_rig"
    bl_label = "Auto-detectar papeis do Rig"
    bl_description = "Classifica o rig por presets e topologia 3D, salvando o diagnostico completo em ML_RigMap"
    bl_options = {'REGISTER', 'UNDO'}

    write_to_map_prop: bpy.props.BoolProperty(name="Gravar no Mapa JSON", default=False)

    def execute(self, context):
        try:
            arm = _armature(context)
            if arm is None:
                raise RuntimeError("Selecione um armature")
            rig_map = resolve_rig(arm, context.scene.motion_lens_bone_map)
            payload = rig_map.to_dict()
            block = bpy.data.texts.get("ML_RigMap") or bpy.data.texts.new("ML_RigMap")
            block.clear()
            block.write(json.dumps(payload, ensure_ascii=False, indent=2))
            if self.write_to_map_prop:
                context.scene.motion_lens_bone_map = json.dumps(rig_map.legacy_roles_dict(), ensure_ascii=False)
            self.report(
                {'INFO'},
                f"{arm.name}: rig '{rig_map.rig_type}', {len(rig_map.roles)} ossos e {len(rig_map.chains)} cadeias detectadas (ver ML_RigMap)",
            )
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_apply_preset(bpy.types.Operator):
    bl_idname = "motionlens.apply_preset"
    bl_label = "Copiar limiares do perfil para cena"
    bl_description = "Copia os limiares do arquetipo selecionado para os controles editaveis da cena; a altura do chao nao muda"
    bl_options = {'REGISTER', 'UNDO'}

    def execute(self, context):
        preset = context.scene.motion_lens_profile_preset
        apply_preset_to_scene(context.scene, preset)
        self.report({'INFO'}, f"Limiares do perfil '{preset}' aplicados a cena")
        return {'FINISHED'}


class ML_OT_dtw_compare(bpy.types.Operator):
    bl_idname = "motionlens.dtw_compare"
    bl_label = "Comparar com Alinhamento DTW"
    bl_description = "Alinha temporalmente a action atual contra a referencia (Action ou JSON de video) separando pose vs timing"

    def execute(self, context):
        try:
            from .dtw import run_dtw_report
            rig = _rig(context)
            summary = run_dtw_report(context)
            self.report(
                {'INFO'},
                f"{rig}: DTW concluido, erro pose medio {summary['mean_spatial_error']:.3f} m | desvio timing medio {summary['mean_timing_shift_frames']:.1f}f (ML_DTW_Report)",
            )
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_match_reference_timing(bpy.types.Operator):
    bl_idname = "motionlens.match_reference_timing"
    bl_label = "Transferir Timing da Referencia (DTW)"
    bl_description = "Cria uma Action derivada remapeando os keyframes pela curva DTW para casar o ritmo com a referencia"
    bl_options = {'REGISTER', 'UNDO'}

    def execute(self, context):
        try:
            from .dtw import retarget_timing_from_reference
            rig = _rig(context)
            res = retarget_timing_from_reference(context)
            tag_redraw_all_view3d()
            self.report({'INFO'}, f"{rig}: Action retimada criada, {res['action']} (desvio medio ajustado {res['mean_shift_frames']:.1f}f)")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


# --- Operadores legados 100% preservados ---

class ML_OT_ghosts(bpy.types.Operator):
    bl_idname = "motionlens.ghosts"
    bl_label = "Fantasmas de pose (Malha)"
    bl_options = {'REGISTER', 'UNDO'}
    def execute(self, context):
        try:
            rig = _rig(context)
            count = create_ghosts(context)
            self.report({'INFO'}, f"{rig}: {count} fantasmas criados")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_trails(bpy.types.Operator):
    bl_idname = "motionlens.trails"
    bl_label = "Trilhas das juntas (Curvas)"
    bl_options = {'REGISTER', 'UNDO'}
    def execute(self, context):
        try:
            rig = _rig(context)
            count = create_trails(context)
            self.report({'INFO'}, f"{rig}: {count} trilhas criadas")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_report(bpy.types.Operator):
    bl_idname = "motionlens.report"
    bl_label = "Diagnostico priorizado (Texto)"
    def execute(self, context):
        try:
            write_report(context)
            self.report({'INFO'}, f"{_measured()}: relatorio em ML_Report")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_graphs(bpy.types.Operator):
    bl_idname = "motionlens.graphs"
    bl_label = "Graficos PNG"
    def execute(self, context):
        try:
            path = render_graphs(context)
            self.report({'INFO'}, f"{_measured()}, salvo: {path}")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_contact_sheet(bpy.types.Operator):
    bl_idname = "motionlens.contact_sheet"
    bl_label = "Contact sheet PNG"
    def execute(self, context):
        try:
            rig = _rig(context)
            path = render_contact_sheet(context)
            self.report({'INFO'}, f"{rig}, salvo: {path}")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_silhouette_sheet(bpy.types.Operator):
    bl_idname = "motionlens.silhouette_sheet"
    bl_label = "Silhuetas PNG"
    def execute(self, context):
        try:
            rig = _rig(context)
            path = render_contact_sheet(context, silhouette=True)
            self.report({'INFO'}, f"{rig}, salvo: {path}")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_skeleton_sheet(bpy.types.Operator):
    bl_idname = "motionlens.skeleton_sheet"
    bl_label = "Esqueleto PNG"
    def execute(self, context):
        try:
            rig = _rig(context)
            path = render_skeleton_sheet(context)
            self.report({'INFO'}, f"{rig}, salvo: {path}")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_reference_overlay(bpy.types.Operator):
    bl_idname = "motionlens.reference_overlay"
    bl_label = "Sobrepor referencia"
    def execute(self, context):
        try:
            rig = _rig(context)
            path = render_reference_overlay_sheet(context, context.scene.motion_lens_reference_action)
            self.report({'INFO'}, f"{rig}, salvo: {path}")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_pose_diff(bpy.types.Operator):
    bl_idname = "motionlens.pose_diff"
    bl_label = "Mapa de diferencas"
    def execute(self, context):
        try:
            arm = _armature(context)
            current = arm.animation_data.action if arm and arm.animation_data else None
            path = render_pose_diff_heatmap(context, current, context.scene.motion_lens_reference_action)
            self.report({'INFO'}, f"{arm.name}, salvo: {path}")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_html_report(bpy.types.Operator):
    bl_idname = "motionlens.html_report"
    bl_label = "Dashboard HTML5 Interativo"
    def execute(self, context):
        try:
            path = build_html_report(context)
            self.report({'INFO'}, f"{_measured()}, salvo: {path}")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_save_profile(bpy.types.Operator):
    bl_idname = "motionlens.save_profile"
    bl_label = "Salvar perfil"
    def execute(self, context):
        try:
            self.report({'INFO'}, "Salvo: " + save_profile(context))
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_load_profile(bpy.types.Operator):
    bl_idname = "motionlens.load_profile"
    bl_label = "Carregar perfil"
    bl_options = {'REGISTER', 'UNDO'}
    def execute(self, context):
        try:
            self.report({'INFO'}, "Carregado: " + load_profile(context))
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_save_baseline(bpy.types.Operator):
    bl_idname = "motionlens.save_baseline"
    bl_label = "Salvar baseline"
    def execute(self, context):
        try:
            path = save_baseline(context)
            self.report({'INFO'}, f"{_measured()}, salvo: {path}")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_check_baseline(bpy.types.Operator):
    bl_idname = "motionlens.check_baseline"
    bl_label = "Comparar baseline"
    def execute(self, context):
        try:
            result = compare_baseline(context)
            text = "BASELINE: PASSOU" if result["passed"] else "BASELINE: FALHOU\n" + "\n".join(result["regressions"])
            block = bpy.data.texts.get("ML_Regression") or bpy.data.texts.new("ML_Regression")
            block.clear()
            block.write(text)
            self.report({'INFO'} if result["passed"] else {'WARNING'}, f"{_measured()} | {text.splitlines()[0]}")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_clear(bpy.types.Operator):
    bl_idname = "motionlens.clear"
    bl_label = "Limpar auxiliares de cena"
    bl_options = {'REGISTER', 'UNDO'}
    def execute(self, context):
        clear_generated()
        clear_exaggeration_generated()
        clear_video_marks(context.scene)
        clear_sample_cache()
        clear_color_cache()
        return {'FINISHED'}


class ML_OT_strike(bpy.types.Operator):
    bl_idname = "motionlens.strike"
    bl_label = "Analisar golpe"
    bl_description = "Estima um candidato de contato e mede bote, aceleracao e pausa"
    def execute(self, context):
        try:
            rig = _rig(context)
            info = analyze_strike(context)
            self.report({'INFO'}, "%s: candidato f%d, bote %d frames, pausa %d. Detalhes em ML_Golpe" % (rig, info["contact"], info["strike"], info["hold"]))
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_apply_impact(bpy.types.Operator):
    bl_idname = "motionlens.apply_impact"
    bl_label = "Aplicar timing candidato (derivada)"
    bl_description = "Cria uma Action derivada a partir do candidato estimado; a Action original nao muda"
    bl_options = {'REGISTER', 'UNDO'}
    def execute(self, context):
        try:
            rig = _rig(context)
            r = apply_impact(context)
            self.report({'INFO'}, "%s | %s: bote f%d-f%d, segura ate f%d" % (rig, r["action"], r["windup"], r["contact"], r["hold_end"]))
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_analyze_exaggeration(bpy.types.Operator):
    bl_idname = "motionlens.analyze_exaggeration"
    bl_label = "Encontrar oportunidades"
    bl_description = "Mede trajetorias e sugere candidatos de smear ou exagero sem editar a animacao"
    def execute(self, context):
        try:
            rig = _rig(context)
            result = analyze_exaggeration(context)
            self.report({'INFO'}, f"{rig}: {len(result['candidates'])} candidatos medidos")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_create_smear(bpy.types.Operator):
    bl_idname = "motionlens.create_smear"
    bl_label = "Criar malhas de smear"
    bl_description = "Cria malhas auxiliares sincronizadas por frame na colecao ML_Exaggeration"
    bl_options = {'REGISTER', 'UNDO'}
    def execute(self, context):
        try:
            torn = context.scene.motion_lens_smear_shape == 'TORN'          # esta forma tambem vale em objeto sem ossos
            rig = "" if torn else _rig(context)
            result = create_smear_meshes(context)
            lost = f"; sem malha ou sem osso: {', '.join(result['missing_bones'])}" if result["missing_bones"] else ""
            for text, frames in (("sem borrao, a parte quase nao anda ali", result.get("ignored_frames", ())),
                                 ("sem borrao, a parte esta de perfil", sorted({f for part in result.get("parts", ()) for f in part["edge_on"]}))):
                lost += f"; quadro {', '.join(map(str, frames))}: {text}" if frames else ""
            self.report({'WARNING' if lost else 'INFO'}, f"{rig or result['target']['name']}: {len(result['objects'])} malhas {result['shape']} criadas{lost}")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_create_exaggeration_variants(bpy.types.Operator):
    bl_idname = "motionlens.create_exaggeration_variants"
    bl_label = "Criar variantes Sutil / Estilizada / Extrema"
    bl_description = "Cria tres Actions derivadas preservando pes plantados; a Action fonte nao muda"
    bl_options = {'REGISTER', 'UNDO'}
    def execute(self, context):
        try:
            rig = _rig(context)
            result = create_exaggeration_variants(context)
            self.report({'INFO'}, f"{rig}, variantes: " + ", ".join(result["actions"]))
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_exaggeration_report(bpy.types.Operator):
    bl_idname = "motionlens.exaggeration_report"
    bl_label = "Relatorio para agentes"
    bl_description = "Exporta JSON rastreavel com candidatos, controles, limites e propostas"
    def execute(self, context):
        try:
            rig = _rig(context)
            path, _result = build_agent_exaggeration_report(context)
            self.report({'INFO'}, f"{rig}, salvo: {path}")
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}


class ML_OT_ai_improve_animation(bpy.types.Operator):
    bl_idname = "motionlens.ai_improve_animation"
    bl_label = "IA: polir, criar smear e exagerar"
    bl_description = "Executa otimizador em loop fechado + smears animados + variantes avaliadas por Score; fonte intacta"
    bl_options = {'REGISTER', 'UNDO'}
    def execute(self, context):
        try:
            rig = _rig(context)
            result = run_agent_animation_pipeline(context)
            self.report(
                {'INFO'},
                f"{rig}: a IA criou {len(result['smear']['objects'])} smears e recomenda {result['recommended_action']} (Score {result['final_score']:.1f})",
            )
            return {'FINISHED'}
        except InterruptedError as exc:
            self.report({'WARNING'}, str(exc))
            return {'CANCELLED'}
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}
