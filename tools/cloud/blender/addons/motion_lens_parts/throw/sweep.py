"""Varredura: o mesmo lançamento a partir de muitos gestos. Uma média boa não esconde um caso ruim: aqui manda o pior."""
from __future__ import annotations

from concurrent.futures import ProcessPoolExecutor
from contextlib import contextmanager
from typing import Any, Callable, Iterable, Iterator

import numpy as np

from ..models import SEVERITY_INFO, STATUS_NOT_EVALUATED, Issue
from .analyze import analyze_track
from .landing import pose_error
from .mathx import angle_deg
from .result import SLOT_NAMES, Take, _plain
from .track import MotionTrack


WORTH_IT = 60                                           # com menos lançamentos, abrir processos demora mais do que medir


@contextmanager
def crowd(jobs: int) -> Iterator[Callable[[Callable, list[Any]], list[Any]]]:
    """Dá uma função `run(func, itens)` que reparte os itens entre `jobs` processos e devolve os resultados em ordem."""
    if jobs < 2:
        yield lambda func, items: [func(item) for item in items]
        return
    with ProcessPoolExecutor(jobs) as pool:
        yield lambda func, items: list(pool.map(func, items, chunksize=max(1, len(items) // (4 * jobs))))


def throws_from_recipe(recipe, gestures: Iterable[Any], fps: float = 60.0) -> dict[str, MotionTrack]:
    """Lança a receita com cada gesto, em Python puro: arraste imitado do jogo e voo da receita na mesma trilha."""
    from .gestures import drag_track
    from .recipe import Start, play

    out, slots = {}, len(recipe.data["slots"])
    for g in gestures:
        if g.slot >= slots:
            raise ValueError(f"{g.name}: o gesto pede o slot {g.slot}, e a receita so tem os slots: {', '.join(map(str, range(slots)))}. Filtre com --slot")
        drag = drag_track(g, fps)
        out[g.name] = play(recipe, g.slot, Start.from_track(drag), fps=fps, drag=drag, name=g.name)
        out[g.name].meta.update({k: v for k, v in drag.meta.items() if k not in out[g.name].meta})
    return out


def _force_band(take: Take) -> str:
    if take.let_go:
        return "parado"
    return "fraco" if take.force < 0.34 else "medio" if take.force < 0.67 else "forte"


def _heading_band(take: Take) -> str:
    if take.let_go:
        return "parado"
    a = float(angle_deg(take.hand))
    if a > 0.0:
        return "para baixo"
    side = "" if -110.0 <= a <= -70.0 else (" direita" if a > -90.0 else " esquerda")
    return "para cima" if not side else ("lateral" if a > -30.0 or a < -150.0 else "diagonal") + side


def _row(job: tuple[MotionTrack, Any, Any]) -> tuple[dict[str, Any], list[Issue]]:
    track, limits, contract = job
    take = Take(track, limits, contract)
    report = analyze_track(track, limits, contract)
    away_m, away_deg, *_size = pose_error(track, track.goal_pos, track.goal_base)
    alerts = report.alerts
    worst = alerts[0] if alerts else None
    return {
        "name": track.name,
        "slot": track.meta.get("slot"),
        "family": track.meta.get("familia") or track.meta.get("gesto") or "",
        "force": take.force,
        "force_band": _force_band(take),
        "heading_deg": None if take.let_go else float(angle_deg(take.hand)),
        "heading_band": _heading_band(take),
        "release_px": None if track.px is None else track.px[max(track.cut - 1, 0)],
        "score": report.overall_score,
        "alerts": len(alerts),
        "worst": None if worst is None else {"kind": worst.kind, "severity": worst.severity, "score": worst.score, "detail": worst.detail},
        "creator_limits_broken": [
            {"kind": i.kind, "channel": i.bone, **broken, "flight_frame": i.metadata["flight_frame"], "detail": i.detail}
            for i in report.issues if i.severity != SEVERITY_INFO or "reflex_of" in i.metadata   # o reflexo não pesa, mas quebra o limite
            for broken in i.metadata["creator_limits"]
        ],
        "final_error_m": away_m if track.end_pos is not None else None,
        "final_error_deg": away_deg if track.end_base is not None else None,
    }, alerts


def _group(rows: list[dict[str, Any]], key: str) -> dict[str, Any]:
    out: dict[str, Any] = {}
    for value in sorted({str(r[key]) for r in rows}):
        part = [r for r in rows if str(r[key]) == value]
        scores = [r["score"] for r in part if r["score"] is not None]
        out[value] = {
            "throws": len(part),
            "with_alerts": sum(1 for r in part if r["alerts"]),
            "worst_score": min(scores) if scores else None,
            "mean_score": float(np.mean(scores)) if scores else None,
        }
    return out


def sweep(tracks: dict[str, MotionTrack] | Iterable[MotionTrack], limits=None, contract=None, keep: int = 15, jobs: int = 1) -> dict[str, Any]:
    """Analisa todos os lançamentos e ordena pelo pior. `exceptions` traz TODOS os que quebram um limite do criador."""
    items = list(tracks.values()) if isinstance(tracks, dict) else list(tracks)
    if not items:
        raise ValueError("A varredura precisa de pelo menos um lancamento")
    rows, kinds = [], {}
    with crowd(jobs if len(items) >= WORTH_IT else 1) as run:
        measured = run(_row, [(track, limits, contract) for track in items])
    for track, (row, alerts) in zip(items, measured):
        rows.append(row)
        seen = set()
        for issue in alerts:
            entry = kinds.setdefault(issue.kind, {"throws": 0, "worst": None})
            if issue.kind not in seen:
                entry["throws"] += 1
                seen.add(issue.kind)
            if entry["worst"] is None or issue.score > entry["worst"]["score"]:
                entry["worst"] = {"name": track.name, "score": issue.score, "severity": issue.severity, "measured": issue.metadata["measured"],
                                  "limit": issue.metadata["limit"], "unit": issue.metadata["unit"], "detail": issue.detail}
    rows.sort(key=lambda r: (-(r["worst"] or {"score": 0.0})["score"], -r["alerts"], r["name"]))
    scores = [r["score"] for r in rows if r["score"] is not None]
    final_m = [r["final_error_m"] for r in rows if r["final_error_m"] is not None]
    final_deg = [r["final_error_deg"] for r in rows if r["final_error_deg"] is not None]
    return _plain({
        "schema": "arenamon.motion-lens-throw-sweep/1.1",
        "throws": len(rows),
        "with_alerts": sum(1 for r in rows if r["alerts"]),
        "worst_score": min(scores) if scores else None,
        "median_score": float(np.median(scores)) if scores else None,
        "kinds": dict(sorted(kinds.items(), key=lambda kv: -kv[1]["throws"])),
        "by_slot": _group(rows, "slot"),
        "by_force": _group(rows, "force_band"),
        "by_heading": _group(rows, "heading_band"),
        "by_family": _group(rows, "family"),
        "worst": rows[:keep],
        "exceptions": [r for r in rows if r["creator_limits_broken"]],
        "final_pose": {
            "declared": max(len(final_m), len(final_deg)), "max_error_m": max(final_m) if final_m else None, "max_error_deg": max(final_deg) if final_deg else None,
        },
        "rows": rows,
    })


def _score(value: float | None) -> str:
    return STATUS_NOT_EVALUATED if value is None else f"{value:.0f}"


def to_text(data: dict[str, Any], show: int = 10) -> str:
    lines = [f"{data['throws']} lancamentos, {data['with_alerts']} com alerta. Pior nota {_score(data['worst_score'])}, mediana "
             f"{_score(data['median_score'])}."]
    if data["kinds"]:
        lines.append("O que aparece (em quantos lancamentos; o pior):")
        for kind, item in data["kinds"].items():
            w = item["worst"]
            lines.append(f"  {kind}: {item['throws']}; {w['measured']:g} {w['unit']} (limite {w['limit']:g}) em {w['name']}")
    for key, label in (("by_slot", "Slot"), ("by_force", "Forca"), ("by_heading", "Direcao"), ("by_family", "Familia")):
        parts = [f"{SLOT_NAMES.get(int(k), k) if key == 'by_slot' and k.isdigit() else k or '-'} {v['with_alerts']}/{v['throws']} (pior "
                 f"{_score(v['worst_score'])})"
                 for k, v in data[key].items()]
        lines.append(f"{label}, com alerta/total: {', '.join(parts)}")
    if data["with_alerts"]:
        lines.append("Piores combinacoes e o motivo:")
        for r in data["worst"][:show]:
            if r["worst"]:
                where = "parado" if r["heading_deg"] is None else f"forca {r['force']:.2f} a {r['heading_deg']:.0f} graus"
                lines.append(f"  {r['name']} (nota {_score(r['score'])}, {where}): {r['worst']['severity']} {r['worst']['detail']}")
    final = data["final_pose"]
    if final["declared"]:
        errors = [f"{final[key]:.2g} {unit}" for key, unit in (("max_error_m", "m"), ("max_error_deg", "graus")) if final[key] is not None]
        lines.append(f"Pose final: erro maximo {' e '.join(errors)} em {final['declared']} lancamentos.")
    lines.append(f"Limites do criador quebrados em {len(data['exceptions'])} de {data['throws']} "
                 f"lancamentos" + (" (lista completa em exceptions)." if data["exceptions"] else "."))
    return "\n".join(lines)
