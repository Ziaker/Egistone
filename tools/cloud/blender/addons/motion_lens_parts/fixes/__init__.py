"""Registro central de correções automáticas reversíveis (Preview / Accept / Reject / Apply)."""
from __future__ import annotations

from typing import Any

import bpy

from ..analysis import analyze_motion, get_last_analysis
from ..common import _context, rig_to_edit
from ..models import AnalysisResult, FixProposal, Issue
from ..sampler import iter_action_fcurves
from .action_utils import (
    assign_action_with_slot,
    clone_active_action,
    material_actions,
    played_values,
    pose_values,
    refresh_frame,
    restore_material_actions,
    restore_pose,
)
from .arc_smooth import apply_arc_smooth
from .chain_overlap import apply_chain_overlap
from .color_loop import apply_color_loop
from .euler_filter import apply_euler_filter
from .foot_pin import apply_foot_pin
from .hyperextension import apply_hyperextension_fix
from .loop_close import apply_loop_close
from .optimizer import OPTIMIZER_LOG_TEXT, run_closed_loop_optimizer
from .pop_smooth import apply_pop_smooth
from .principles_fixes import (
    apply_add_anticipation,
    apply_arc_kink,
    apply_break_dead_stop,
    apply_moving_hold,
    apply_remove_duplicate_hold,
    apply_stagger_timing,
)
from .scale_cleaner import apply_scale_cleaner
from .spacing_ease import apply_spacing_ease


FIX_HANDLERS: dict[str, dict[str, Any]] = {
    "fix_pop_smooth": {
        "title": "Suavizar Pop / Descontinuidade",
        "description": "Interpola Hermite local preservando as chaves ancoras vizinhas",
        "fn": apply_pop_smooth,
        "safe_auto": True,
    },
    "fix_euler_filter": {
        "title": "Filtrar Flip Euler / Quaternion",
        "description": "Desembrulha saltos de 360 graus de um frame para o outro e trocas de sinal de quaternion",
        "fn": apply_euler_filter,
        "safe_auto": True,
    },
    "fix_foot_pin": {
        "title": "Travar Pe Plantado",
        "description": "Ancora o pe em espaco de mundo durante a fase de contato detectada",
        "fn": apply_foot_pin,
        "safe_auto": True,
    },
    "fix_scale_cleaner": {
        "title": "Limpar Escala Fora da Janela",
        "description": "Restaura escala 1.0 fora das janelas contratuais de smear/stretch",
        "fn": apply_scale_cleaner,
        "safe_auto": True,
    },
    "fix_spacing_ease": {
        "title": "Suavizar Spacing / Ease",
        "description": "Ajusta tangentes Bezier auto-clamped para desacelerar nos extremos",
        "fn": apply_spacing_ease,
        "safe_auto": True,
    },
    "fix_chain_overlap": {
        "title": "Adicionar Overlap na Cadeia",
        "description": "Aplica atraso progressivo de fase (follow-through) nos elos filhos",
        "fn": apply_chain_overlap,
        "safe_auto": True,
    },
    "fix_color_loop": {
        "title": "Fechar Loop de Cor (Shader)",
        "description": "Clona a Action do material e faz blend suave nos frames finais para fechar o loop",
        "fn": apply_color_loop,
        "safe_auto": True,
    },
    "fix_loop_close": {
        "title": "Fechar Loop de Ciclo",
        "description": "Aplica blend suave nos ultimos frames preservando o avanco do corpo no chao",
        "fn": apply_loop_close,
        "safe_auto": True,
    },
    "fix_hyperextension": {
        "title": "Suavizar Hiperextensao",
        "description": "Adiciona leve flexao articular nos frames acima do limite angular",
        "fn": apply_hyperextension_fix,
        "safe_auto": True,
    },
    "fix_arc_smooth": {
        "title": "Suavizar Arco Retilineo",
        "description": "Introduz curvatura organica suave no miolo de trechos quase retos",
        "fn": apply_arc_smooth,
        "safe_auto": True,
    },
    "fix_add_anticipation": {
        "title": "Adicionar Antecipacao",
        "description": "Insere recuo oposto suave antes de acoes subitas sem preparo",
        "fn": apply_add_anticipation,
        "safe_auto": True,
    },
    "fix_break_dead_stop": {
        "title": "Quebrar Parada Morta",
        "description": "Adiciona ultrapassagem amortecida e assentamento apos parada seca",
        "fn": apply_break_dead_stop,
        "safe_auto": True,
    },
    "fix_stagger_timing": {
        "title": "Escalonar Partes / Quebrar Espelhamento",
        "description": "Defasa lados espelhados ou grupos de membros para eliminar sincronia mecanica",
        "fn": apply_stagger_timing,
        "safe_auto": True,
    },
    "fix_remove_duplicate_hold": {
        "title": "Remover Quadro Repetido",
        "description": "Interpola Hermite local no quadro duplicado acidental no meio do movimento",
        "fn": apply_remove_duplicate_hold,
        "safe_auto": True,
    },
    "fix_arc_kink": {
        "title": "Suavizar Quina / Fora do Arco",
        "description": "Suaviza quebras bruscas e desvios de um quadro preservando ancoras vizinhas",
        "fn": apply_arc_kink,
        "safe_auto": True,
    },
    "fix_moving_hold": {
        "title": "Converter Pausa Morta em Moving Hold",
        "description": "Aplica deriva sutil com respiracao e extremos zerados em pausas congeladas",
        "fn": apply_moving_hold,
        "safe_auto": True,
    },
}


# Sessão de preview reversível em memória
_PREVIEW_SESSION: dict[str, Any] | None = None


def _by_uid(blocks, uid: int):
    """O bloco de dados que a sessão guardou, mesmo renomeado depois."""
    return next((block for block in blocks if block.session_uid == uid), None)


def get_preview_session() -> dict[str, Any] | None:
    """O preview que está valendo. Ctrl+Z ou outra Action no rig o encerram, e aí não há o que aceitar."""
    sess = _PREVIEW_SESSION
    arm = _by_uid(bpy.data.objects, sess["armature_uid"]) if sess else None
    ad = arm.animation_data if arm is not None else None
    return sess if ad is not None and ad.action is not None and ad.action.session_uid == sess["preview_uid"] else None


def clear_preview_session() -> None:
    global _PREVIEW_SESSION
    _PREVIEW_SESSION = None


def list_fix_proposals(analysis: AnalysisResult | None = None) -> list[FixProposal]:
    analysis = analysis or get_last_analysis()
    if analysis is None:
        return []
    proposals: list[FixProposal] = []
    for issue in analysis.all_issues:
        for fid in issue.fix_ids:
            meta = FIX_HANDLERS.get(fid)
            if not meta:
                continue
            proposals.append(FixProposal(
                fix_id=fid,
                title=meta["title"],
                description=meta["description"],
                issue_id=issue.id,
                kind=issue.kind,
                bone=issue.bone,
                frame_start=issue.frame,
                frame_end=issue.frame_end or issue.frame,
                safe_auto=bool(meta.get("safe_auto", True)),
            ))
    return proposals


def _locate_issue(
    analysis: AnalysisResult,
    issue_id: str | None = None,
    issue_index: int | None = None,
    extra_issues: list[Issue] | None = None,
) -> Issue:
    candidates = [*analysis.all_issues, *(extra_issues or [])]
    if issue_id:
        for it in candidates:
            if it.id == issue_id:
                return it
        raise RuntimeError(f"O alerta escolhido nao existe em '{analysis.armature}': analise de novo antes de corrigir")
    if issue_index is not None and 0 <= issue_index < len(analysis.issues):
        return analysis.issues[issue_index]
    for it in candidates:
        if it.fix_ids:
            return it
    raise RuntimeError("Nenhum alerta corrigivel encontrado")


def _principles_issues(context, arm) -> list[Issue]:
    """Alertas dos princípios convertidos para Issue, para `apply_single_fix` aceitar os ids deles."""
    try:
        from .. import principles_bridge, principles_cli

        results = principles_cli.measure(context, arm.name)
        if not results or not isinstance(results[0], dict):
            return []
        return principles_bridge.principles_alerts_to_issues(results[0], include_notices=True)
    except Exception:
        return []


def apply_single_fix(
    context=None,
    issue_id: str | None = None,
    issue_index: int | None = None,
    fix_id: str | None = None,
    create_derived: bool = True,
    issue: Issue | None = None,
) -> dict[str, Any]:
    """Aplica uma correção específica em Action derivada (ou na própria Action quando create_derived=False)."""
    context = _context(context)
    arm = rig_to_edit(context)
    if arm is None or arm.animation_data is None or arm.animation_data.action is None:
        raise RuntimeError("Selecione um armature com Action ativa")
    clear_preview_session()                     # corrigir por cima de um preview é ficar com ele

    before_analysis = analyze_motion(context, arm.name, max_issues=200)
    resolved_issue = issue
    if resolved_issue is None:
        try:
            resolved_issue = _locate_issue(before_analysis, issue_id=issue_id, issue_index=issue_index)
        except RuntimeError:
            if not issue_id:
                raise
            resolved_issue = _locate_issue(
                before_analysis,
                issue_id=issue_id,
                extra_issues=_principles_issues(context, arm),
            )
    issue = resolved_issue
    chosen_fix = fix_id or (issue.fix_ids[0] if issue.fix_ids else None)
    if not chosen_fix or chosen_fix not in FIX_HANDLERS:
        raise RuntimeError(f"Alerta '{issue.kind}' nao possui corretor automatico disponivel")

    src_action = arm.animation_data.action
    src_slot = getattr(arm.animation_data, "action_slot", None)

    shaders, pose = material_actions(arm), pose_values(arm)
    first, last = before_analysis.frames[0], before_analysis.frames[-1]
    played = played_values(src_action, src_slot, first, last)
    if create_derived:
        _, _, target_action = clone_active_action(arm, suffix=chosen_fix.replace("fix_", ""))
        assign_action_with_slot(arm, target_action, src_slot)
    else:
        target_action = src_action

    try:
        details = FIX_HANDLERS[chosen_fix]["fn"](context, arm, target_action, before_analysis.rig_map, issue)
        recolored = chosen_fix == "fix_color_loop" and details["modified_curves"]
        if not recolored and played_values(target_action, src_slot, first, last) == played:
            raise RuntimeError(f"'{FIX_HANDLERS[chosen_fix]['title']}' nao achou o que mudar em {issue.bone} ({issue.frame_label}): "
                               "nenhuma copia foi criada e a Action ficou como estava")
        after_analysis = analyze_motion(context, arm.name, max_issues=200, use_cache=False)
    except Exception:
        restore_material_actions(shaders)
        if create_derived and target_action != src_action:
            assign_action_with_slot(arm, src_action, src_slot)
            if target_action.name in bpy.data.actions:
                bpy.data.actions.remove(target_action)
        restore_pose(arm, pose)
        refresh_frame(context.scene)
        raise

    return {
        "fix_id": chosen_fix,
        "issue_id": issue.id,
        "bone": issue.bone,
        "frame": issue.frame,
        "armature": arm.name,
        "source_action": src_action.name,
        "active_action": target_action.name,
        "score_before": before_analysis.overall_score,
        "score_after": after_analysis.overall_score,
        "score_delta": round(after_analysis.overall_score - before_analysis.overall_score, 2),
        "details": details,
    }


def preview_fix(
    context=None,
    issue_id: str | None = None,
    issue_index: int | None = None,
    fix_id: str | None = None,
) -> dict[str, Any]:
    """Cria uma sessão de preview reversível ativando temporariamente a Action corrigida."""
    global _PREVIEW_SESSION
    context = _context(context)
    if get_preview_session() is not None:
        reject_preview_fix(context)

    arm = rig_to_edit(context)
    if arm is None or arm.animation_data is None or arm.animation_data.action is None:
        raise RuntimeError("Selecione um armature com Action ativa")

    src_action = arm.animation_data.action
    src_slot = getattr(arm.animation_data, "action_slot", None)
    shaders, pose = material_actions(arm), pose_values(arm)

    res = apply_single_fix(
        context,
        issue_id=issue_id,
        issue_index=issue_index,
        fix_id=fix_id,
        create_derived=True,
    )
    preview = arm.animation_data.action
    # Só o que o preview passou a animar volta à pose guardada: o resto pode ter sido posado à mão enquanto ele estava ativo
    added = {fc.data_path for fc in iter_action_fcurves(preview)} - {fc.data_path for fc in iter_action_fcurves(src_action)}
    _PREVIEW_SESSION = {
        "armature_uid": arm.session_uid,
        "source_uid": src_action.session_uid,
        "source_slot_id": getattr(src_slot, "identifier", None) if src_slot else None,
        "preview_uid": preview.session_uid,
        "shaders": shaders,
        "pose": {path: value for path, value in pose.items() if path in added},
        "result": res,
    }
    return res


def accept_preview_fix(context=None) -> dict[str, Any]:
    """Confirma o preview atual mantendo a Action derivada ativa."""
    global _PREVIEW_SESSION
    if _PREVIEW_SESSION is None:
        raise RuntimeError("Nenhum preview de correcao ativo")
    if get_preview_session() is None:
        gone = _PREVIEW_SESSION["result"]["active_action"]
        _PREVIEW_SESSION = None
        raise RuntimeError(f"O preview '{gone}' nao esta mais ativo no rig, e nada foi confirmado")
    arm = _by_uid(bpy.data.objects, _PREVIEW_SESSION["armature_uid"])
    res = {**_PREVIEW_SESSION["result"], "armature": arm.name, "active_action": arm.animation_data.action.name}
    _PREVIEW_SESSION = None
    analyze_motion(_context(context), arm.name, use_cache=False)
    return res


def reject_preview_fix(context=None) -> str:
    """Descarta o preview atual e restaura imediatamente a Action original."""
    global _PREVIEW_SESSION
    context = _context(context)
    sess = get_preview_session()
    _PREVIEW_SESSION = None
    if sess is None:
        return ""

    arm = _by_uid(bpy.data.objects, sess["armature_uid"])
    prv_act = arm.animation_data.action
    src_act = _by_uid(bpy.data.actions, sess["source_uid"])
    if src_act is None:
        raise RuntimeError("A Action original foi apagada durante o preview: a corrigida continua no rig")

    slot_id = sess["source_slot_id"]
    assign_action_with_slot(arm, src_act, next((s for s in src_act.slots if s.identifier == slot_id), None) if slot_id else None)
    restore_material_actions(sess["shaders"])
    if prv_act != src_act:
        bpy.data.actions.remove(prv_act)
    restore_pose(arm, sess["pose"])
    refresh_frame(context.scene)
    analyze_motion(context, armature_name=arm.name, use_cache=False)
    return src_act.name


__all__ = [
    "FIX_HANDLERS",
    "OPTIMIZER_LOG_TEXT",
    "accept_preview_fix",
    "apply_single_fix",
    "clear_preview_session",
    "get_preview_session",
    "list_fix_proposals",
    "preview_fix",
    "reject_preview_fix",
    "run_closed_loop_optimizer",
]
