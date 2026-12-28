"""Otimizador em Loop Fechado (Closed-Loop Optimizer): Analisa -> Aplica Fix -> Revalida Score -> Converge."""
from __future__ import annotations

import json
from typing import Any

import bpy

from ..analysis import analyze_motion
from ..common import _context, rig_to_edit
from ..models import FixStepLog, NOT_EVALUATED, SEVERITY_HIGH
from .action_utils import (
    assign_action_with_slot,
    clone_active_action,
    material_actions,
    pose_values,
    refresh_frame,
    restore_material_actions,
    restore_pose,
    unique_action_name,
)


OPTIMIZER_LOG_TEXT = "ML_Optimizer_Log"


def run_closed_loop_optimizer(
    context=None,
    max_iterations: int = 6,
    activate_result: bool = True,
    armature_name: str | None = None,
    include_principles: bool = False,
) -> dict[str, Any]:
    """Polimento automático iterativo verificando ganho real de score e ausência de regressões.

    Quando `include_principles=True`, também tenta corretores reversíveis de `principles/`
    (antecipação, parada morta, sincronia, espelhamento, quadro repetido, quina no arco, pausa morta)
    sem alterar as notas legadas da 1.5.0.
    """
    from . import FIX_HANDLERS, clear_preview_session

    context = _context(context)
    arm = rig_to_edit(context, armature_name)
    if arm.animation_data is None or arm.animation_data.action is None:
        raise RuntimeError("Selecione um armature com Action ativa")

    source_action, source_slot, working_action = clone_active_action(arm, suffix="ML_Polida")
    working_action.use_fake_user = True

    clear_preview_session()                     # polir por cima de um preview é ficar com ele
    shaders = first_shaders = material_actions(arm)
    pose = pose_values(arm)

    steps_log: list[FixStepLog] = []
    attempted_pairs: set[tuple[str, str, int]] = set()

    try:
        assign_action_with_slot(arm, working_action, source_slot)
        current_analysis = analyze_motion(context, arm.name, max_issues=200, use_cache=False)
        if current_analysis.overall_score is None:
            raise RuntimeError(f"{NOT_EVALUATED}: '{arm.name}' nao tem nada avaliado, e sem nota nao ha como saber se uma correcao melhora")
        initial_score = float(current_analysis.overall_score)
        current_score = initial_score
        current_violations = len(current_analysis.contract.get("violations", ()))
        current_high_count = sum(1 for it in current_analysis.all_issues if it.severity == SEVERITY_HIGH)

        for step_num in range(1, max_iterations + 1):
            # Escolhe o alerta de maior severidade ainda não tentado que possua corretor registrado
            candidate_issue = None
            candidate_fix_id = None
            for issue in current_analysis.all_issues:
                for fid in issue.fix_ids:
                    sig = (fid, issue.bone, issue.frame)
                    if fid in FIX_HANDLERS and sig not in attempted_pairs:
                        candidate_issue = issue
                        candidate_fix_id = fid
                        break
                if candidate_issue is not None:
                    break

            if candidate_issue is None or candidate_fix_id is None:
                break

            attempted_pairs.add((candidate_fix_id, candidate_issue.bone, candidate_issue.frame))

            # Clona o estado atual para tentativa transacional (rollback limpo se não melhorar)
            trial_action = working_action.copy()
            trial_action.name = unique_action_name("__ml_trial")
            assign_action_with_slot(arm, trial_action, source_slot)

            try:
                handler = FIX_HANDLERS[candidate_fix_id]["fn"]
                handler(context, arm, trial_action, current_analysis.rig_map, candidate_issue)
                trial_analysis = analyze_motion(context, arm.name, max_issues=200, use_cache=False)
            except Exception as exc:
                assign_action_with_slot(arm, working_action, source_slot)
                bpy.data.actions.remove(trial_action)
                restore_material_actions(shaders)
                restore_pose(arm, pose)
                steps_log.append(FixStepLog(
                    step=step_num,
                    fix_id=candidate_fix_id,
                    issue_id=candidate_issue.id,
                    bone=candidate_issue.bone,
                    frame_range=(candidate_issue.frame, candidate_issue.frame_end or candidate_issue.frame),
                    score_before=current_score,
                    score_after=current_score,
                    accepted=False,
                    reason=f"erro na execucao: {exc}",
                ))
                continue

            new_score = float(trial_analysis.overall_score)
            new_violations = len(trial_analysis.contract.get("violations", ()))
            new_high_count = sum(1 for it in trial_analysis.all_issues if it.severity == SEVERITY_HIGH)

            # Gate estrito de aceitação: score sobe OU violações de contrato caem sem criar novos alertas ALTOS
            improved = (
                (new_score > current_score + 0.05 and new_violations <= current_violations and new_high_count <= current_high_count)
                or (new_violations < current_violations and new_high_count <= current_high_count)
            )

            if improved:
                kept_name = working_action.name
                old_working = working_action
                working_action = trial_action
                working_action.use_fake_user = True
                bpy.data.actions.remove(old_working)
                working_action.name = kept_name
                assign_action_with_slot(arm, working_action, source_slot)
                trial_analysis.action = kept_name
                trial_analysis._legacy_cache = None
                shaders = material_actions(arm)

                steps_log.append(FixStepLog(
                    step=step_num,
                    fix_id=candidate_fix_id,
                    issue_id=candidate_issue.id,
                    bone=candidate_issue.bone,
                    frame_range=(candidate_issue.frame, candidate_issue.frame_end or candidate_issue.frame),
                    score_before=current_score,
                    score_after=new_score,
                    accepted=True,
                    reason=f"score +{new_score - current_score:.2f} pts",
                ))
                current_analysis = trial_analysis
                current_score = new_score
                current_violations = new_violations
                current_high_count = new_high_count
            else:
                assign_action_with_slot(arm, working_action, source_slot)
                bpy.data.actions.remove(trial_action)
                restore_material_actions(shaders)
                restore_pose(arm, pose)
                steps_log.append(FixStepLog(
                    step=step_num,
                    fix_id=candidate_fix_id,
                    issue_id=candidate_issue.id,
                    bone=candidate_issue.bone,
                    frame_range=(candidate_issue.frame, candidate_issue.frame_end or candidate_issue.frame),
                    score_before=current_score,
                    score_after=new_score,
                    accepted=False,
                    reason="rejeitado pelo gate (sem ganho liquido ou introduziu regressao)",
                ))

        principles_before: dict[str, Any] | None = None
        principles_after: dict[str, Any] | None = None
        if include_principles:
            from .. import principles_bridge, principles_cli

            fps = float(current_analysis.fps or 24.0)

            def _measure_pr():
                pr_list = principles_cli.measure(context, arm.name)
                pr_res = pr_list[0] if pr_list else {"alertas": [], "nao_avaliado": {}}
                pr_sc = principles_bridge.compute_principles_score(pr_res, fps=fps)
                pr_issues = principles_bridge.principles_alerts_to_issues(pr_res, include_notices=False)
                return pr_res, pr_sc, pr_issues

            _, pr_sc_now, pr_issues_now = _measure_pr()
            principles_before = pr_sc_now
            principles_after = pr_sc_now

            remaining_budget = max(0, max_iterations - len(steps_log))
            for _ in range(remaining_budget):
                pr_candidate = None
                pr_fix_id = None
                for it in pr_issues_now:
                    for fid in it.fix_ids:
                        sig = (fid, it.bone, it.frame)
                        if fid in FIX_HANDLERS and sig not in attempted_pairs:
                            pr_candidate = it
                            pr_fix_id = fid
                            break
                    if pr_candidate is not None:
                        break
                if pr_candidate is None or pr_fix_id is None:
                    break

                attempted_pairs.add((pr_fix_id, pr_candidate.bone, pr_candidate.frame))
                step_num = len(steps_log) + 1
                trial_action = working_action.copy()
                trial_action.name = unique_action_name("__ml_trial_pr")
                assign_action_with_slot(arm, trial_action, source_slot)

                try:
                    FIX_HANDLERS[pr_fix_id]["fn"](context, arm, trial_action, current_analysis.rig_map, pr_candidate)
                    trial_analysis = analyze_motion(context, arm.name, max_issues=200, use_cache=False)
                    _, trial_pr_sc, trial_pr_issues = _measure_pr()
                except Exception as exc:
                    assign_action_with_slot(arm, working_action, source_slot)
                    bpy.data.actions.remove(trial_action)
                    restore_material_actions(shaders)
                    restore_pose(arm, pose)
                    steps_log.append(FixStepLog(
                        step=step_num,
                        fix_id=pr_fix_id,
                        issue_id=pr_candidate.id,
                        bone=pr_candidate.bone,
                        frame_range=(pr_candidate.frame, pr_candidate.frame_end or pr_candidate.frame),
                        score_before=current_score,
                        score_after=current_score,
                        accepted=False,
                        reason=f"erro principios: {exc}",
                    ))
                    continue

                new_score = float(trial_analysis.overall_score or current_score)
                new_violations = len(trial_analysis.contract.get("violations", ()))
                new_high_count = sum(1 for it in trial_analysis.all_issues if it.severity == SEVERITY_HIGH)
                old_pr_val = float(pr_sc_now["score"]) if pr_sc_now.get("score") is not None else 0.0
                new_pr_val = float(trial_pr_sc["score"]) if trial_pr_sc.get("score") is not None else old_pr_val
                old_pr_alerts = int(pr_sc_now.get("alerta_count", 0))
                new_pr_alerts = int(trial_pr_sc.get("alerta_count", 0))

                pr_improved = (
                    (new_pr_val > old_pr_val + 0.05 or new_pr_alerts < old_pr_alerts)
                    and new_score >= current_score - 0.5
                    and new_violations <= current_violations
                    and new_high_count <= current_high_count
                )
                if pr_improved:
                    kept_name = working_action.name
                    old_working = working_action
                    working_action = trial_action
                    working_action.use_fake_user = True
                    bpy.data.actions.remove(old_working)
                    working_action.name = kept_name
                    assign_action_with_slot(arm, working_action, source_slot)
                    trial_analysis.action = kept_name
                    trial_analysis._legacy_cache = None
                    shaders = material_actions(arm)
                    steps_log.append(FixStepLog(
                        step=step_num,
                        fix_id=pr_fix_id,
                        issue_id=pr_candidate.id,
                        bone=pr_candidate.bone,
                        frame_range=(pr_candidate.frame, pr_candidate.frame_end or pr_candidate.frame),
                        score_before=current_score,
                        score_after=new_score,
                        accepted=True,
                        reason=f"principios +{new_pr_val - old_pr_val:.2f} pts ({old_pr_alerts}->{new_pr_alerts} alertas)",
                    ))
                    current_analysis = trial_analysis
                    current_score = new_score
                    current_violations = new_violations
                    current_high_count = new_high_count
                    pr_sc_now = trial_pr_sc
                    pr_issues_now = trial_pr_issues
                    principles_after = trial_pr_sc
                else:
                    assign_action_with_slot(arm, working_action, source_slot)
                    bpy.data.actions.remove(trial_action)
                    restore_material_actions(shaders)
                    restore_pose(arm, pose)
                    steps_log.append(FixStepLog(
                        step=step_num,
                        fix_id=pr_fix_id,
                        issue_id=pr_candidate.id,
                        bone=pr_candidate.bone,
                        frame_range=(pr_candidate.frame, pr_candidate.frame_end or pr_candidate.frame),
                        score_before=current_score,
                        score_after=new_score,
                        accepted=False,
                        reason="rejeitado pelo gate de principios (sem ganho liquido ou regressao)",
                    ))

        kept = any(s.accepted for s in steps_log)
        if not activate_result or not kept:
            assign_action_with_slot(arm, source_action, source_slot)
            restore_pose(arm, pose)
        refresh_frame(context.scene)
        if not kept:
            # Nada melhorou: um clone igual à original só confundiria
            bpy.data.actions.remove(working_action)
            working_action, current_analysis.action = source_action, source_action.name
        # Garante que _LAST_ANALYSIS reflita a action que ficou ativa (mesmo após último trial rejeitado)
        analyze_motion(context, arm.name, max_issues=200, use_cache=True)

        summary = {
            "schema": "arenamon.motion-lens-optimizer/1.0",
            "armature": arm.name,
            "source_action": source_action.name,
            "result_action": working_action.name,
            "score_before": round(initial_score, 2),
            "score_after": round(current_score, 2),
            "score_delta": round(current_score - initial_score, 2),
            "accepted_fixes": sum(1 for s in steps_log if s.accepted),
            "attempted_fixes": len(steps_log),
            "remaining_issues": current_analysis.issue_count_total,
            "steps": [s.to_dict() for s in steps_log],
        }
        if include_principles:
            summary["principles_before"] = principles_before
            summary["principles_after"] = principles_after
        block = bpy.data.texts.get(OPTIMIZER_LOG_TEXT) or bpy.data.texts.new(OPTIMIZER_LOG_TEXT)
        block.clear()
        block.write(json.dumps(summary, ensure_ascii=False, indent=2))
        return summary

    except Exception:
        assign_action_with_slot(arm, source_action, source_slot)
        restore_material_actions(first_shaders)
        if working_action and working_action != source_action and working_action.name in bpy.data.actions:
            bpy.data.actions.remove(working_action)
        restore_pose(arm, pose)
        refresh_frame(context.scene)
        raise
