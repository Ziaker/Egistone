"""Motor de pontuação 0–100 por pilar e nota geral ponderada normalizada por duração."""
from __future__ import annotations

from dataclasses import replace
import math
from typing import Iterable, Mapping

from .models import (
    CATEGORY_ARCS_OVERLAP,
    CATEGORY_COLOR,
    CATEGORY_CONTACTS_WEIGHT,
    CATEGORY_CONTRACT,
    CATEGORY_HANDOFF,
    CATEGORY_LABELS,
    CATEGORY_LANDING,
    CATEGORY_RIG_HYGIENE,
    CATEGORY_SCREEN,
    CATEGORY_SPIN,
    CATEGORY_TIMING,
    PROFILE_LABELS,
    SEVERITY_INFO,
    CategoryScore,
    Issue,
)
from .profiles import CATEGORY_WEIGHTS_BY_PROFILE


ALL_CATEGORIES: tuple[str, ...] = (
    CATEGORY_TIMING,
    CATEGORY_ARCS_OVERLAP,
    CATEGORY_CONTACTS_WEIGHT,
    CATEGORY_RIG_HYGIENE,
    CATEGORY_CONTRACT,
)

# Objeto lançado, com os nomes do prop-audit: sem pé, equilíbrio nem regras de corpo
PROP_CATEGORIES: tuple[str, ...] = (
    CATEGORY_HANDOFF,
    CATEGORY_TIMING,
    CATEGORY_ARCS_OVERLAP,
    CATEGORY_SPIN,
    CATEGORY_SCREEN,
    CATEGORY_LANDING,
    CATEGORY_RIG_HYGIENE,
    CATEGORY_CONTRACT,
)

# Fator de escala de decaimento exponencial por pilar (calibrado para 24 quadros = 1 segundo = 1 unidade de tempo)
_CATEGORY_ALPHA: dict[str, float] = {
    CATEGORY_TIMING: 8.5,
    CATEGORY_ARCS_OVERLAP: 7.5,
    CATEGORY_CONTACTS_WEIGHT: 7.0,
    CATEGORY_RIG_HYGIENE: 7.5,
    CATEGORY_CONTRACT: 3.5,
    CATEGORY_COLOR: 7.5,
    CATEGORY_HANDOFF: 7.0,
    CATEGORY_SCREEN: 7.0,
    CATEGORY_SPIN: 7.0,
}

DEFAULT_COLOR_WEIGHT = 0.22


def _judged_as(category: str) -> str:
    """O Pouso tem dois nomes, `landing` e `contacts_weight`, e uma nota só."""
    return CATEGORY_CONTACTS_WEIGHT if category == CATEGORY_LANDING else category


def compute_scores(
    issues: Iterable[Issue],
    frame_count: float,
    profile_name: str = "CUSTOM",
    has_active_contract: bool = False,
    has_color_animation: bool = False,
    unavailable: Iterable[str] = (),
    missing: Mapping[str, str] | None = None,
    fps: float = 24.0,
) -> tuple[float | None, dict[str, CategoryScore]]:
    """Nota geral e por pilar. Pilar sem dados fica NAO_AVALIADO (None) e o peso dele vai para os outros.

    `missing`: pilar -> motivo, quando quem chama já sabe que não há dados.
    `fps`: a taxa dos quadros dos alertas; a duração de cada um também conta em quadros de 24 q/s, como `frame_count`.
    `unavailable`: só os nomes; um alerta no pilar prova que havia o que medir, e aí ele é avaliado.
    """
    base_weights = dict(
        CATEGORY_WEIGHTS_BY_PROFILE.get(profile_name.upper(), CATEGORY_WEIGHTS_BY_PROFILE["CUSTOM"])
    )
    categories = [c for c in (*ALL_CATEGORIES, CATEGORY_HANDOFF, CATEGORY_SCREEN, CATEGORY_SPIN) if c in base_weights]
    labels = {**CATEGORY_LABELS, **PROFILE_LABELS.get(profile_name.upper(), {})}
    issues = list(issues)
    seen = {_judged_as(issue.category) for issue in issues}
    absent = {_judged_as(cat): reason for cat, reason in (missing or {}).items()}
    for cat in map(_judged_as, unavailable):
        if cat in base_weights and cat not in seen:
            absent.setdefault(cat, "Sem dados para medir")
    if not has_active_contract:
        absent.setdefault(CATEGORY_CONTRACT, "Nenhum contrato carregado")
    for cat in absent:
        # Redistribui o peso do pilar sem dados proporcionalmente entre os que têm
        lost = base_weights.get(cat, 0.0)
        base_weights[cat] = 0.0
        rem_sum = sum(base_weights.values())
        if lost and rem_sum:
            for k in list(base_weights.keys()):
                base_weights[k] += lost * (base_weights[k] / rem_sum)

    if has_color_animation:
        # Escala suavemente os pesos existentes para acomodar o pilar Cor & Ritmo sem quebrar a soma = 1.0
        scale = 1.0 - DEFAULT_COLOR_WEIGHT
        for k in list(base_weights.keys()):
            base_weights[k] *= scale
        base_weights[CATEGORY_COLOR] = DEFAULT_COLOR_WEIGHT
        categories.append(CATEGORY_COLOR)

    duration_norm = max(1.0, float(frame_count) / 24.0)
    buckets: dict[str, list[Issue]] = {cat: [] for cat in categories}
    for issue in issues:
        cat = _judged_as(issue.category)
        cat = cat if cat in buckets else CATEGORY_TIMING
        buckets[cat].append(issue)

    cat_scores: dict[str, CategoryScore] = {}
    weighted_sum = 0.0
    active_weight_sum = 0.0

    for cat in categories:
        cat_issues = buckets[cat]
        penalty = 0.0
        for item in cat_issues:
            if item.severity == SEVERITY_INFO:      # aviso informa, e não pesa
                continue
            # Intervalos mais longos pesam levemente mais (crescimento logarítmico suave, sem explodir)
            span = max(1.0, ((item.frame_end or item.frame) - item.frame + 1) * 24.0 / fps)
            span_factor = 1.0 + 0.30 * math.log1p(span - 1)
            penalty += max(0.25, float(item.score)) * span_factor

        alpha = _CATEGORY_ALPHA[cat]
        norm_denominator = alpha if cat == CATEGORY_CONTRACT else (alpha * duration_norm)
        raw_score = 100.0 * math.exp(-penalty / max(norm_denominator, 1e-6))
        if cat in absent:
            cat_scores[cat] = CategoryScore(
                category=cat, label=labels[cat], score=None, weight=0.0,
                issue_count=len(cat_issues), penalty=penalty, reason=absent[cat],
            )
            continue

        weight = base_weights.get(cat, 0.0)
        cat_scores[cat] = CategoryScore(
            category=cat,
            label=labels[cat],
            score=round(raw_score, 2),
            weight=weight,
            issue_count=len(cat_issues),
            penalty=penalty,
        )
        if weight > 0.0:
            weighted_sum += raw_score * weight
            active_weight_sum += weight

    # O contrato sozinho não vira nota: sem nenhum pilar de movimento ou de cor medido, a geral é NAO_AVALIADO
    if active_weight_sum <= 0.0 or not any(c.weight > 0.0 for key, c in cat_scores.items() if key != CATEGORY_CONTRACT):
        return None, cat_scores
    return round(weighted_sum / active_weight_sum, 2), cat_scores


def prop_pillars(scores: Mapping[str, CategoryScore]) -> dict[str, CategoryScore]:
    """As mesmas notas de um objeto lançado com os nomes e a ordem de `PROP_CATEGORIES`: o Pouso sai como `landing`."""
    renamed = {
        key: replace(item, category=key)
        for key in PROP_CATEGORIES
        if (item := scores.get(CATEGORY_CONTACTS_WEIGHT if key == CATEGORY_LANDING else key)) is not None
    }
    if CATEGORY_COLOR in scores:
        renamed[CATEGORY_COLOR] = scores[CATEGORY_COLOR]
    return renamed
