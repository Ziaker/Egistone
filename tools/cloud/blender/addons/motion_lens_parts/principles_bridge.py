"""Ponte entre os alertas dos princípios de animação (`principles/`) e o motor de notas/correções do Motion Lens."""
from __future__ import annotations

import math
from typing import Any

from .models import (
    Issue,
    SEVERITY_HIGH,
    SEVERITY_INFO,
    SEVERITY_MEDIUM,
)


CATEGORY_PRINCIPLES = "principles"

# Ordem oficial dos 5 módulos avaliados em `principles/report.py`
_PRINCIPLES_MODULES: tuple[str, ...] = (
    "antecipacao",
    "pausas",
    "arcos",
    "pose",
    "camera",
)

# Fator de decaimento exponencial calibrado para 24 quadros = 1 segundo (alinhado com `scoring.py`)
_PRINCIPLES_ALPHA = 7.5

PRINCIPLE_FIX_MAP: dict[str, list[str]] = {
    "sem_antecipacao": ["fix_add_anticipation"],
    "parada_morta": ["fix_break_dead_stop"],
    "oscila_demais": ["fix_spacing_ease"],
    "tudo_junto": ["fix_stagger_timing"],
    "membros_espelhados": ["fix_stagger_timing"],
    "quadro_repetido": ["fix_remove_duplicate_hold"],
    "quina_no_arco": ["fix_arc_kink"],
    "quadro_fora_do_arco": ["fix_arc_kink"],
    "pausa_morta": ["fix_moving_hold"],
    "linha_rija": ["fix_arc_smooth"],
    "cadeia_em_bloco": ["fix_chain_overlap"],
    "ponta_lidera": ["fix_chain_overlap"],
    "membro_em_linha_reta": ["fix_arc_smooth"],
}

_HIGH_SEVERITY_CODES: frozenset[str] = frozenset({
    "clipe_parado",
    "parte_ativa_cortada",
})


def _extract_bone(raw: dict[str, Any]) -> str:
    """Extrai o nome do osso ou corrente a partir de `parte`, usando `'Body'` para o corpo inteiro."""
    part = str(raw.get("parte") or raw.get("osso") or raw.get("bone") or "").strip()
    if not part or part.lower() == "corpo":
        return "Body"
    if part.endswith(")"):
        idx = part.rfind(" (")
        if idx > 0:
            part = part[:idx].strip()
    if not part or part.lower() == "corpo":
        return "Body"
    for sep in (" / ", " + ", ","):
        if sep in part:
            first = part.split(sep, 1)[0].strip()
            if first:
                return first
    return part


def _resolve_severity_and_score(level: str, codigo: str) -> tuple[str, float]:
    if level == "aviso":
        return SEVERITY_INFO, 0.5
    if codigo in _HIGH_SEVERITY_CODES:
        return SEVERITY_HIGH, 2.5
    return SEVERITY_MEDIUM, 2.5


def principles_alerts_to_issues(
    principles_result: dict[str, Any],
    include_notices: bool = True,
) -> list[Issue]:
    """Converte `principles_result['alertas']` em uma lista tipada de `Issue` do Motion Lens."""
    if not isinstance(principles_result, dict):
        return []
    alerts = principles_result.get("alertas") or []
    issues: list[Issue] = []

    for raw in alerts:
        if not isinstance(raw, dict):
            continue
        level = str(raw.get("nivel") or "alerta").strip().lower()
        if level == "aviso" and not include_notices:
            continue

        codigo = str(raw.get("tipo") or "desconhecido").strip() or "desconhecido"
        principio = str(raw.get("principio") or "").strip()
        corrigir = str(raw.get("corrigir") or "").strip()
        detail = str(raw.get("texto") or codigo).strip()

        frame = int(raw.get("quadro", 0))
        ate_raw = raw.get("ate")
        frame_end = int(ate_raw) if ate_raw is not None else frame
        bone = _extract_bone(raw)
        severity, score = _resolve_severity_and_score(level, codigo)
        fix_ids = list(PRINCIPLE_FIX_MAP.get(codigo, ()))

        issues.append(
            Issue(
                frame=frame,
                frame_end=frame_end,
                kind=codigo,
                category=CATEGORY_PRINCIPLES,
                bone=bone,
                score=score,
                severity=severity,
                detail=detail,
                fix_ids=fix_ids,
                metadata={
                    "principio": principio,
                    "codigo": codigo,
                    "corrigir": corrigir,
                    "raw": dict(raw),
                },
            )
        )
    return issues


def _infer_frame_count(principles_result: dict[str, Any], fps: float) -> float:
    quadros = principles_result.get("quadros")
    if isinstance(quadros, (list, tuple)) and len(quadros) >= 2:
        try:
            span = int(quadros[1]) - int(quadros[0]) + 1
            if span > 0:
                return float(span)
        except (TypeError, ValueError):
            pass
    seconds = principles_result.get("segundos")
    if isinstance(seconds, (int, float)) and seconds > 0:
        return max(1.0, float(seconds) * fps)
    return 24.0


def _module_penalty(issues: list[Issue], fps: float) -> float:
    penalty = 0.0
    for item in issues:
        if item.severity == SEVERITY_INFO:
            continue
        span = max(1.0, ((item.frame_end or item.frame) - item.frame + 1) * 24.0 / fps)
        span_factor = 1.0 + 0.30 * math.log1p(span - 1.0)
        penalty += max(0.25, float(item.score)) * span_factor
    return penalty


def _is_module_unavailable(
    mod: str,
    nao_avaliado: dict[str, Any],
    medidas: dict[str, Any],
    mod_issues: list[Issue],
) -> bool:
    if mod not in nao_avaliado or mod_issues:
        return False
    skipped = nao_avaliado[mod]
    if not medidas.get(mod):
        return True
    if isinstance(skipped, str):
        return True
    if isinstance(skipped, dict):
        return "tudo" in skipped or mod in skipped
    return bool(skipped)


def compute_principles_score(
    principles_result: dict[str, Any],
    fps: float = 24.0,
) -> dict[str, Any]:
    """Calcula a nota 0–100 de princípios por decaimento exponencial compatível com `scoring.py`.

    Retorna `score=None` quando todos os 5 módulos constam em `nao_avaliado` (sem avaliação efetiva).
    """
    if not isinstance(principles_result, dict):
        principles_result = {}

    eff_fps = float(principles_result.get("fps") or fps or 24.0)
    if eff_fps <= 0.0:
        eff_fps = 24.0

    issues = principles_alerts_to_issues(principles_result, include_notices=True)
    nao_avaliado = dict(principles_result.get("nao_avaliado") or {})
    medidas = dict(principles_result.get("medidas") or {})

    alerta_count = sum(1 for item in issues if item.severity != SEVERITY_INFO)
    aviso_count = sum(1 for item in issues if item.severity == SEVERITY_INFO)

    frame_count = _infer_frame_count(principles_result, eff_fps)
    duration_norm = max(1.0, frame_count / 24.0)
    denom = max(_PRINCIPLES_ALPHA * duration_norm, 1e-6)

    by_module: dict[str, dict[str, Any]] = {}
    unavailable_count = 0

    for mod in _PRINCIPLES_MODULES:
        mod_issues = [item for item in issues if item.metadata.get("principio") == mod]
        mod_alertas = sum(1 for item in mod_issues if item.severity != SEVERITY_INFO)
        mod_avisos = sum(1 for item in mod_issues if item.severity == SEVERITY_INFO)
        mod_penalty = _module_penalty(mod_issues, eff_fps)
        unavailable = _is_module_unavailable(mod, nao_avaliado, medidas, mod_issues)
        if unavailable:
            unavailable_count += 1
            mod_score: float | None = None
        else:
            mod_score = round(100.0 * math.exp(-mod_penalty / denom), 2)

        by_module[mod] = {
            "score": mod_score,
            "alerta_count": mod_alertas,
            "aviso_count": mod_avisos,
            "penalty": round(mod_penalty, 4),
            "nao_avaliado": nao_avaliado[mod] if mod in nao_avaliado else None,
        }

    all_in_nao_avaliado = all(mod in nao_avaliado for mod in _PRINCIPLES_MODULES) and not issues
    if unavailable_count == len(_PRINCIPLES_MODULES) or all_in_nao_avaliado:
        overall_score: float | None = None
    else:
        total_penalty = _module_penalty(issues, eff_fps)
        overall_score = round(100.0 * math.exp(-total_penalty / denom), 2)

    return {
        "score": overall_score,
        "alerta_count": alerta_count,
        "aviso_count": aviso_count,
        "nao_avaliado": nao_avaliado,
        "by_module": by_module,
    }
