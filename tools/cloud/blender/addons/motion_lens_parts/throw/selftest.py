"""Autoteste de confiança: quanto dá para acreditar na ferramenta hoje, nesta máquina, com estes limites.

Planta defeitos de tamanho conhecido em um movimento limpo e acha o menor que ela enxerga em cada canal; conta quantos
alarmes ela dá onde não há defeito; e confere que a nota não depende da taxa de quadros. A IA roda isto antes de confiar
em um "nenhum alerta" e depois de mudar qualquer limite.
"""
from __future__ import annotations

from typing import Any

import numpy as np

from ..models import CATEGORY_ARCS_OVERLAP, CATEGORY_CONTACTS_WEIGHT, CATEGORY_HANDOFF, CATEGORY_SCREEN, CATEGORY_SPIN
from .analyze import analyze_track
from .result import ThrowReport, _plain
from .sweep import crowd
from .synth import DEFECTS, make_throw, random_gesture


GESTURES = {
    "forte": {"gesture": (0.0, -3300.0)},
    "diagonal": {"gesture": (1500.0, -1500.0), "release_px": (430.0, 1310.0)},
    "fraco": {"gesture": (-500.0, -900.0), "release_px": (600.0, 1250.0)},
    "parado": {"gesture": (0.0, 0.0), "release_px": (520.0, 1180.0)},
}

# defeito -> (pilar que tem de acusar, canais aceitos, maior tamanho plantado, gestos em que ele existe)
EXPECTED: dict[str, tuple[str, tuple[str, ...], float, tuple[str, ...]]] = {
    "direction": (CATEGORY_HANDOFF, ("direcao",), 150.0, ("forte", "diagonal", "fraco")),
    "speed": (CATEGORY_HANDOFF, ("velocidade",), 3.0, ("forte", "diagonal", "fraco")),
    "position": (CATEGORY_HANDOFF, ("posicao",), 150.0, ("forte", "diagonal", "fraco", "parado")),
    "rotation": (CATEGORY_HANDOFF, ("rotacao",), 90.0, ("forte", "diagonal", "fraco", "parado")),
    "spin_rate": (CATEGORY_HANDOFF, ("giro",), 3000.0, ("forte", "diagonal", "fraco", "parado")),
    "spin_reverse": (CATEGORY_HANDOFF, ("giro",), 90.0, ("forte", "diagonal", "fraco", "parado")),
    "tilt_reverse": (CATEGORY_HANDOFF, ("inclinacao",), 60.0, ("forte", "diagonal", "fraco", "parado")),
    "size": (CATEGORY_HANDOFF, ("tamanho",), 0.6, ("forte", "diagonal", "fraco", "parado")),
    "stretch": (CATEGORY_HANDOFF, ("esticao",), 0.6, ("forte", "diagonal", "fraco", "parado")),
    "bend": (CATEGORY_HANDOFF, ("curvatura",), 0.6, ("forte", "diagonal", "fraco", "parado")),
    "recoil": (CATEGORY_HANDOFF, ("direcao",), 200.0, ("forte", "diagonal", "fraco")),
    "teleport": (CATEGORY_SCREEN, (), 600.0, ("forte", "diagonal", "fraco", "parado")),
    "corner": (CATEGORY_ARCS_OVERLAP, (), 400.0, ("forte", "diagonal", "fraco", "parado")),
    "wrong_side": (CATEGORY_ARCS_OVERLAP, ("lado",), 1.0, ("diagonal", "fraco")),
    "spin_stop": (CATEGORY_SPIN, (), 1.0, ("forte", "diagonal", "fraco", "parado")),
    "stall": (CATEGORY_CONTACTS_WEIGHT, (), 1.0, ("forte", "diagonal", "fraco", "parado")),
    "slip": (CATEGORY_CONTACTS_WEIGHT, (), 0.2, ("forte", "parado")),
    "final": (CATEGORY_CONTACTS_WEIGHT, (), 0.1, ("forte", "parado")),
}
SWITCHES = ("wrong_side", "spin_stop")                  # não têm tamanho: ou o defeito está lá, ou não está


def _hits(report: ThrowReport, category: str, channels: tuple[str, ...]) -> list[str]:
    return [i.kind for i in report.alerts if i.category == category and (not channels or i.bone in channels)]


def _smallest(job: tuple[str, str, Any, int]) -> dict[str, Any]:
    """Menor tamanho do defeito que a ferramenta acusa neste gesto, e quem mais reclama."""
    defect, gesture, limits, steps = job
    spec, (category, channels, top, _where) = GESTURES[gesture], EXPECTED[defect]
    zero = 1.0 if defect == "speed" else 0.0            # velocidade 1 = a do gesto

    def report(size: float) -> ThrowReport:
        return analyze_track(make_throw(defects={defect: size}, **spec), limits)

    clean = {(i.kind, i.bone) for i in analyze_track(make_throw(**spec), limits).alerts}
    worst = report(top)
    if not _hits(worst, category, channels):
        return {"found": False, "size": None, "kinds": [], "others": sorted({i.kind for i in worst.alerts})}
    lo, hi = zero, top
    for _ in range(0 if defect in SWITCHES else steps):
        mid = 0.5 * (lo + hi)
        if _hits(report(mid), category, channels):
            hi = mid
        else:
            lo = mid
    # Conversa entre canais: um pouco acima do menor tamanho visível, quem mais reclama?
    just_over = report(hi if defect in SWITCHES else min(top, zero + (hi - zero) * 1.3))
    others = sorted({f"{i.kind} [{i.bone}]" for i in just_over.alerts
                     if not (i.category == category and (not channels or i.bone in channels)) and (i.kind, i.bone) not in clean})
    return {"found": True, "size": hi, "kinds": sorted(set(_hits(just_over, category, channels))), "others": others}


def _clean(job: tuple[dict[str, Any], Any, tuple[float, ...]]) -> tuple[list[dict[str, Any]], float]:
    """Alarmes em um lançamento sem defeito e quanto a nota dele muda entre as taxas de quadros."""
    spec, limits, rates = job
    alarms, notes = [], []
    for fps in rates:
        report = analyze_track(make_throw(fps=fps, **spec), limits)
        notes.append(report.overall_score)
        if fps == 60.0:
            alarms = [{"gesture": spec, "kind": i.kind, "channel": i.bone, "severity": i.severity, "detail": i.detail} for i in report.alerts]
    return alarms, 0.0 if None in notes else max(notes) - min(notes)


def _drift(job: tuple[str, dict[str, Any], Any]) -> tuple[float, float]:
    """Com um defeito plantado, quanto a nota muda de 60 para 120 e de 60 para 30 quadros por segundo."""
    defect, spec, limits = job
    size = EXPECTED[defect][2] * (1.0 if defect in SWITCHES else 0.5)
    a, b, c = (analyze_track(make_throw(fps=fps, defects={defect: size}, **spec), limits).overall_score for fps in (30.0, 60.0, 120.0))
    return (0.0, 0.0) if None in (a, b, c) else (abs(b - c), abs(b - a))


def run(quick: bool = True, limits: dict[str, Any] | None = None, seed: int = 5, jobs: int = 1) -> dict[str, Any]:
    steps, count = (6, 60) if quick else (10, 400)
    rng = np.random.default_rng(seed)
    pairs = [(defect, gesture) for defect, spec in EXPECTED.items() for gesture in spec[3]]
    with crowd(jobs) as split:
        found = dict(zip(pairs, split(_smallest, [(*pair, limits, steps) for pair in pairs])))
        clean = split(_clean, [(random_gesture(rng), limits, (30.0, 60.0, 120.0) if n < count // 4 else (60.0,)) for n in range(count)])
        some = [random_gesture(rng) for _ in range(3 if quick else 12)]
        drift = split(_drift, [(defect, spec, limits) for defect in EXPECTED for spec in some])
    alarms, spread = [a for some, _spread in clean for a in some], max(s for _some, s in clean)
    detection = {}
    for defect, (category, _channels, top, where) in EXPECTED.items():
        rows = {name: found[defect, name] for name in where}
        sizes = [r["size"] for r in rows.values() if r["found"]]
        detection[defect] = {
            "means": DEFECTS[defect],
            "pillar": category,
            "missed_in": [n for n, r in rows.items() if not r["found"]],
            "smallest": min(sizes) if sizes else None,
            "smallest_everywhere": max(sizes) if len(sizes) == len(rows) else None,
            "largest_planted": top,
            "gestures": rows,
        }

    return _plain({
        "schema": "arenamon.motion-lens-selftest/1.1",
        "detection": detection,
        "missed": [d for d, r in detection.items() if r["missed_in"]],
        "clean_throws": count,
        "false_alarms": alarms,
        "fps_spread": spread,
        "fps_spread_limit": 3.0,
        "fps_spread_with_defects": {"60_120": max(d[0] for d in drift), "60_30": max(d[1] for d in drift)},
        "trustworthy": not alarms and max(spread, *(d[0] for d in drift)) <= 3.0 and not any(r["missed_in"] for r in detection.values()),
    })


def to_text(data: dict[str, Any]) -> str:
    lines = ["Menor defeito que a ferramenta enxerga (o melhor gesto; todos os gestos):"]
    for name, item in data["detection"].items():
        if item["smallest"] is None:
            lines.append(f"  {name:12s} NAO ENXERGA nem com {item['largest_planted']:g} ({item['means']})")
            continue
        everywhere = "nem em todos" if item["smallest_everywhere"] is None else f"{item['smallest_everywhere']:.3g}"
        lines.append(f"  {name:12s} {item['smallest']:.3g}; {everywhere} ({item['means']})")
        if item["missed_in"]:
            lines.append(f"      nao enxerga no gesto: {', '.join(item['missed_in'])}")
        noise = sorted({o for r in item["gestures"].values() for o in r["others"]})
        if noise:
            lines.append(f"      acusa junto: {', '.join(noise)}")
    lines.append(f"Alarmes falsos em {data['clean_throws']} lancamentos limpos: {len(data['false_alarms'])}")
    lines += [f"  {a['severity']} {a['kind']} [{a['channel']}] {a['detail']}" for a in data["false_alarms"][:8]]
    lines.append(f"Mesma animacao a 30, 60 e 120 FPS: a nota varia ate {data['fps_spread']:.2f} ponto (limite {data['fps_spread_limit']:g})")
    fine, slow = (data["fps_spread_with_defects"][key] for key in ("60_120", "60_30"))
    lines.append(f"Com defeito plantado, a nota varia ate {fine:.1f} de 60 para 120 FPS (limite {data['fps_spread_limit']:g}) e ate "
                 f"{slow:.1f} de 60 para 30: "
                 "a 30, um tranco de menos de 2 quadros mal aparece na gravacao. Grave a 60.")
    lines.append("Pode confiar em gravacoes a 60 e 120 FPS; a 30, a nota de um lancamento com defeito passa do limite acima." if data["trustworthy"] else "NAO confie em 'nenhum alerta' antes de resolver o que esta acima.")
    return "\n".join(lines)
