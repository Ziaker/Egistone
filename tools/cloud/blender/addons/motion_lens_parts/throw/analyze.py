"""Junta os analisadores de arremesso em um relatório por lançamento e em uma leitura do conjunto."""
from __future__ import annotations

from dataclasses import replace
from typing import Any, Iterable

from ..models import (
    CATEGORY_ARCS_OVERLAP, CATEGORY_CONTRACT, CATEGORY_SCREEN, CATEGORY_SPIN, CATEGORY_TIMING, SEVERITY_INFO,
    STATUS_NOT_EVALUATED, Issue,
)
from ..scoring import compute_scores
from .contract import check_throw_contract
from .handoff import analyze_handoff
from .hygiene import analyze_hygiene, mend
from .influence import analyze_influence
from .landing import analyze_landing
from .path import analyze_path
from .result import PROFILE, PillarResult, Take, ThrowReport, as_reflex, for_score
from .screen import analyze_screen
from .spacing import analyze_spacing
from .spin import analyze_spin
from .track import MotionTrack, load_tracks


# Sem nenhum destes não houve voo medido, e o que sobra (passagem, higiene, pouso, contrato) não faz uma nota
MOTION = (CATEGORY_SCREEN, CATEGORY_SPIN, CATEGORY_TIMING, CATEGORY_ARCS_OVERLAP)
RAW = (analyze_hygiene, check_throw_contract)           # leem a gravação crua; os outros, a refeita por `mend`

# Um analisador por pilar. Cada um recebe o Take inteiro e não conhece os outros.
ANALYZERS = (
    analyze_handoff,
    analyze_screen,
    analyze_spin,
    analyze_spacing,
    analyze_path,
    analyze_landing,
    analyze_hygiene,
    check_throw_contract,
)


# O que cada defeito arrasta junto, em outros pilares. Resolver a causa resolve o reflexo, e contar os dois pesaria em dobro
# Aqui a ordem conta: a causa vem antes do que ela explica
REFLEXES: dict[str, tuple[str, ...]] = {
    "tamanho_zero": ("pose_final_errada",),
    "pulo_de_posicao": ("teletransporte", "quina", "pico_isolado", "arranco", "freada_brusca", "tranco_de_aceleracao"),
    "tranco_para_tras": ("quina", "arranco", "freada_brusca", "pico_de_velocidade"),
    "quebra_de_direcao": ("quina", "arranco"),
    "velocidade_solta_do_gesto": ("arranco",),
    "pulo_de_rotacao": ("giro_pula", "giro_sem_curva", "eixo_pula"),
    "teletransporte": ("quina", "pico_isolado", "arranco", "freada_brusca", "pico_de_velocidade", "tranco_de_aceleracao"),
    "pico_isolado": ("quina", "arranco", "freada_brusca", "tranco_de_aceleracao"),
    "quina": ("arranco", "freada_brusca"),
    "para_no_ar": ("arranco", "freada_brusca", "pico_de_velocidade", "giro_para", "giro_sem_curva", "ilusao_da_roda"),
}
NEAR_S = 0.0505                                         # até aqui antes ou depois, é o mesmo acontecimento: 3 quadros, com folga


def mark_reflexes(issues: list[Issue]) -> list[Issue]:
    """O alerta que acontece junto de outro que o explica vira aviso, sem peso, dizendo de quem é reflexo."""
    def span(issue: Issue) -> tuple[float, float]:
        t, end = issue.metadata["t"], issue.metadata["t_end"]
        return t, t if end is None else max(t, end)

    # Na ordem de REFLEXES, que vai da causa para o efeito: quem já é reflexo não explica mais ninguém
    order = {kind: k for k, kind in enumerate(REFLEXES)}
    out = sorted(issues, key=lambda item: (order.get(item.kind, len(order)), -item.score))
    for at in range(len(out)):
        cause = out[at]
        if cause.severity == SEVERITY_INFO or cause.kind not in REFLEXES:
            continue
        heaviest, (start, stop) = cause.score, span(cause)
        for k, issue in enumerate(out):
            a, b = span(issue)
            if issue.kind not in REFLEXES[cause.kind] or issue.severity == SEVERITY_INFO or a > stop + NEAR_S or b < start - NEAR_S:
                continue
            # É um acontecimento só, e pesa pela leitura mais grave: senão um pulo menor custaria mais que um maior.
            # O tranco fica fora: em px/s2 qualquer pulo é enorme, e só a passagem o mede
            if issue.kind != "tranco_de_aceleracao":
                heaviest = max(heaviest, issue.score)
            out[k] = as_reflex(issue, cause.kind)
        if heaviest > cause.score:
            out[at] = replace(cause, score=heaviest, severity="", metadata={**cause.metadata, "own_score": round(cause.score, 3)})
    return out


def _target_of(track: MotionTrack) -> dict[str, Any]:
    known = track.meta.get("alvo") or {}
    return {
        "name": known.get("name", track.name),
        "type": known.get("type", "GRAVACAO"),
        "bone": known.get("bone"),
        "chosen_by": known.get("chosen_by", "trilha pedida"),
        "source": track.meta.get("origem", "desconhecida"),
        "frames": len(track),
        "has_gesture": track.has_gesture,
        "has_camera": track.camera is not None,
        "has_trails": track.trails is not None,
        "slot": track.meta.get("slot"),
        "group": track.meta.get("grupo"),
    }


def _how_recorded(track: MotionTrack) -> list[str]:
    """O que a gravação conta de si mesma e muda o sentido das medidas."""
    notes, time = [], track.meta.get("tempo_mexido")
    if track.meta.get("mira_forcada"):
        aimed = track.meta.get("mira_do_jogo", -1)
        notes.append(f"Mira forcada: com este gesto o jogo "
                     f"{f'daria no slot {aimed}' if aimed in (0, 1, 2) else 'devolveria a carta a mao'}, e este voo nao acontece")
    if time:
        notes.append(f"O jogo parou o tempo por {time['parado']} quadros e mudou a velocidade dele em {time['outro_ritmo']}. As medidas "
                     f"contam o tempo do jogo: "
                     "o jogador viu este trecho em outro ritmo")
    return notes


def analyze_track(
    track: MotionTrack,
    limits: dict[str, Any] | None = None,
    contract: dict[str, Any] | None = None,
) -> ThrowReport:
    """Analisa um lançamento. Pilar sem dados aparece como NAO_AVALIADO e sai da média."""
    raw = Take(track, limits, contract)
    take = mend(raw)
    results: list[PillarResult] = [func(raw if func in RAW else take) for func in ANALYZERS]
    issues = mark_reflexes([i for r in results for i in r.issues])
    missing = {r.category: r.reason for r in results if r.reason}
    overall, scores = compute_scores(
        for_score(issues),
        frame_count=int(round(max((raw.contact_time if raw.landed else float(track.t[-1])) - track.release_time, 0.0) * 24.0)),     # parada no lugar final, não é voo
        profile_name=PROFILE,
        has_active_contract=bool(take.contract),
        missing=missing,
    )
    notes = _how_recorded(track) + [n for r in results for n in r.notes]
    if all(category in missing for category in MOTION):
        overall = None
        notes.append("Sem nota geral: nenhum pilar do voo tem dados")
    issues.sort(key=lambda item: (-item.score, item.frame, item.bone))
    return ThrowReport(
        name=track.name,
        target=_target_of(track),
        overall_score=overall,
        category_scores=scores,
        issues=issues,
        measures={r.category: r.measures for r in results if r.measures},
        phases=take.phases,
        notes=notes,
        limits=take.limits,
        fps=track.fps,
        duration_s=track.flight_duration,
        release_s=track.release_time,
        contact_s=take.touch.time,
    )


def analyze_set(
    tracks: dict[str, MotionTrack] | Iterable[MotionTrack],
    limits: dict[str, Any] | None = None,
    contract: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Analisa várias gravações e o que só o conjunto mostra: quanto o gesto manda no voo.

    Devolve {"reports": {nome: ThrowReport}, "influence": {...}, "issues": [Issue do conjunto], "worst": [...]}.
    """
    items = list(tracks.values()) if isinstance(tracks, dict) else list(tracks)
    reports = {tr.name: analyze_track(tr, limits, contract) for tr in items}
    group = analyze_influence([mend(Take(tr, limits, contract)) for tr in items])
    worst = sorted(
        ((name, i) for name, rep in reports.items() for i in rep.alerts), key=lambda pair: -pair[1].score
    )
    return {
        "reports": reports,
        "influence": group.measures,
        "influence_status": STATUS_NOT_EVALUATED if group.reason else "AVALIADO",
        "influence_reason": group.reason,
        "issues": group.issues,
        "notes": group.notes,
        "worst": [{"track": name, **issue.to_dict()} for name, issue in worst[:20]],
    }


def analyze_file(path: str, limits: dict[str, Any] | None = None, contract: dict[str, Any] | None = None, only: str = "") -> dict[str, Any]:
    """Atalho: lê a gravação e analisa todas as trilhas, ou só as que contêm `only` no nome."""
    tracks = load_tracks(path)
    if only:
        tracks = {k: v for k, v in tracks.items() if only in k}
        if not tracks:
            raise ValueError(f"Nenhuma trilha com '{only}' no nome")
    return analyze_set(tracks, limits, contract)


__all__ = ["ANALYZERS", "CATEGORY_CONTRACT", "analyze_file", "analyze_set", "analyze_track"]
