"""Autoteste do medidor: planta um defeito de tamanho conhecido por vez e diz o menor que ele enxerga.

Serve para uma IA saber, sem ninguém olhando, até onde pode confiar nos alertas antes de usá-los.
"""
from __future__ import annotations

from dataclasses import replace
import math
from typing import Any

import numpy as np

from .models import CATEGORY_HANDOFF, SEVERITY_INFO
from .prop_analysis import analyze_track
from .trajectory import CARD_SIZE, MotionTrack, REFERENCE_FPS, ScreenCamera, quats_to_matrices


PLANTS: dict[str, tuple[tuple[float, ...], str]] = {
    "posicao": ((5.0, 10.0, 20.0, 30.0, 40.0, 60.0, 90.0, 140.0), "px"),
    "direcao": ((5.0, 10.0, 15.0, 20.0, 25.0, 30.0, 45.0, 60.0, 90.0, 135.0), "graus"),
    "velocidade": ((1.05, 1.1, 1.2, 1.3, 1.4, 1.6, 2.0), "x"),
    "rotacao": ((1.0, 2.0, 4.0, 6.0, 10.0, 20.0, 45.0), "graus"),
    "giro": ((60.0, 120.0, 240.0, 300.0, 400.0, 600.0), "graus/s ao contrario"),
    "escala": ((1.01, 1.02, 1.03, 1.04, 1.06, 1.1, 1.2), "x"),
    "esticao": ((1.01, 1.02, 1.03, 1.04, 1.06, 1.1, 1.2), "x"),
    "curvatura": ((0.01, 0.02, 0.03, 0.04, 0.06, 0.1, 0.17), "unidades"),
}
STANDARD_PLANT = {"posicao": 90.0, "direcao": 60.0, "velocidade": 1.8, "rotacao": 30.0, "giro": 500.0,
                  "escala": 1.15, "esticao": 1.2, "curvatura": 0.15}


def _quintic(u: np.ndarray, p0, v0, p1, v1) -> np.ndarray:
    """Curva única de 0 a 1 com posição, velocidade e aceleração zero nas duas pontas."""
    u = u[:, None]
    p0, v0, p1, v1 = (np.atleast_1d(np.asarray(x, dtype=np.float64))[None] for x in (p0, v0, p1, v1))
    d = p1 - p0 - v0
    w = v1 - v0
    return p0 + v0 * u + (10 * d - 4 * w) * u ** 3 + (7 * w - 15 * d) * u ** 4 + (6 * d - 3 * w) * u ** 5


def synthetic_track(rate: float = 60.0, speed: float = 1800.0, heading: float = -90.0, start=(540.0, 1350.0),
                    slot=(540.0, 900.0), spin: float = 90.0, drag: float = 0.4, flight: float = 0.35, settle: float = 0.2,
                    plant: str | None = None, amount: float = 0.0) -> MotionTrack:
    """Arraste e voo contínuos feitos por fórmula; `plant` quebra um canal só no instante de soltar."""
    n0, n1 = int(round(drag * rate)), int(round((flight + settle) * rate))
    t = np.arange(n0 + n1 + 1) / rate
    rel = t - n0 / rate
    after = rel > 1e-9
    way = np.array((math.cos(math.radians(heading)), math.sin(math.radians(heading))))
    velocity = way * speed
    p0, p1 = np.array(start, dtype=np.float64), np.array(slot, dtype=np.float64)
    out_velocity = velocity.copy()
    if plant == "direcao":
        c, s = math.cos(math.radians(amount)), math.sin(math.radians(amount))
        out_velocity = np.array((c * velocity[0] - s * velocity[1], s * velocity[0] + c * velocity[1]))
    if plant == "velocidade":
        out_velocity = velocity * amount

    # Arraste: acelera do repouso e solta com velocidade constante; o voo fecha no slot
    ease = np.clip((rel + drag) / (0.6 * drag), 0.0, 1.0)
    done = drag * 0.6 * (ease ** 3 - 0.5 * ease ** 4) + np.maximum(rel + 0.4 * drag, 0.0)
    done -= drag * 0.6 * 0.5 + 0.4 * drag
    u = np.clip(rel / flight, 0.0, 1.0)
    enter = (p1 - p0) * 0.6
    px = np.where(after[:, None], _quintic(u, p0, out_velocity * flight, p1, enter), p0 + velocity * done[:, None])
    if plant == "posicao":
        side = np.array((-way[1], way[0]))
        px = px + np.where(after[:, None], (1.0 - u[:, None]) ** 3 * (1.0 + 3.0 * u[:, None]) * side * amount, 0.0)

    turn = 360.0
    spin_out = -(amount - spin) if plant == "giro" else spin
    angle = np.where(after, _quintic(u, 0.0, spin_out * flight, turn, 0.0)[:, 0], spin * np.minimum(rel, 0.0))
    if plant == "giro":
        angle = np.where(after, _quintic(u, 0.0, -abs(amount) * flight, -turn, 0.0)[:, 0], spin * np.minimum(rel, 0.0))
    if plant == "rotacao":
        angle = angle + np.where(after, amount, 0.0)
    half = np.radians(angle) * 0.5
    quats = np.column_stack((np.cos(half), np.zeros((len(t), 2)), np.sin(half)))

    fade = 1.0 - u * u * (3.0 - 2.0 * u)
    strength = min(1.0, speed / 3500.0)
    grown = np.clip((rel + drag) / (0.6 * drag), 0.0, 1.0) ** 2
    keep = np.where(after, fade, grown)
    body = np.column_stack((1.0 - 0.10 * strength * keep, 1.0 + 0.22 * strength * keep))
    bend = 0.22 * strength * keep
    scale = np.ones(len(t))
    if plant == "esticao":
        body = body * np.where(after[:, None], np.array(((amount, 1.0 / amount),)) ** np.maximum(fade, 1e-9)[:, None], 1.0)
    if plant == "curvatura":
        bend = bend + np.where(after, amount * fade, 0.0)
    if plant == "escala":
        scale = np.where(after, amount, 1.0)

    camera = ScreenCamera(np.array((0.0, 0.0, 10.0)), np.eye(3), 0.32492, (1080.0, 1920.0))
    pos = camera.unproject(px, 8.0)
    finger = px - np.array((0.0, -40.0))
    finger[after] = finger[n0]
    return MotionTrack(
        name=f"sintetica_{plant or 'limpa'}", t=t, pos=pos, matrix=quats_to_matrices(quats) * scale[:, None, None], body=body,
        bend=bend, finger=finger, release=n0, camera=camera, size=CARD_SIZE,
        target={"name": f"sintetica_{plant or 'limpa'}", "type": "SINTETICA", "bone": None, "source": "json", "how": "gerada por formula"},
        frame_rate=rate,
    )


def flip_quaternion_signs(track: MotionTrack) -> np.ndarray:
    """Quaternions da trilha com o sinal trocado em um quadro sim, outro não (q e -q são a mesma rotação)."""
    from .trajectory import decompose, to_quats

    quats = to_quats(decompose(track.matrix)[0])
    quats[1::2] *= -1.0
    return quats


def _channels(track: MotionTrack, contract: dict[str, Any] | None) -> list[str]:
    result = analyze_track(track, contract)
    return sorted({i.metadata["canal"] for i in result["all_issues"] if i.category == CATEGORY_HANDOFF and i.severity != SEVERITY_INFO})


def clean_gestures() -> list[dict[str, Any]]:
    """Gestos contínuos de várias forças, direções e slots: nenhum deveria acusar passagem."""
    out = []
    for slot, headings in (((335.0, 900.0), (-105.0, -90.0)), ((540.0, 900.0), (-100.0, -90.0, -80.0)), ((745.0, 900.0), (-90.0, -75.0))):
        for heading in headings:
            for speed in (0.0, 600.0, 1200.0, 1800.0, 2600.0):
                out.append({"slot": slot, "heading": heading, "speed": speed})
    return out


def run_self_test(contract: dict[str, Any] | None = None, rate: float = REFERENCE_FPS) -> dict[str, Any]:
    false_alarms = []
    clean = clean_gestures()
    for item in clean:
        found = _channels(synthetic_track(rate=rate, **item), contract)
        if found:
            false_alarms.append({**item, "canais": found})
    channels = {}
    for plant, (sizes, unit) in PLANTS.items():
        seen, wrong = None, []
        for amount in sizes:
            found = _channels(synthetic_track(rate=rate, plant=plant, amount=amount), contract)
            if plant in found and seen is None:
                seen = amount
            extra = [c for c in found if c != plant]
            if extra:
                wrong.append({"tamanho": amount, "canais": extra})
        channels[plant] = {"menor_defeito_visto": seen, "unidade": unit, "maior_testado": sizes[-1], "canal_errado": wrong}
    return {
        "schema": "arenamon.motion-lens-self-test/1.1", "quadros_por_segundo": rate, "gestos_limpos": len(clean), "alarmes_falsos": false_alarms, "canais": channels,
        "passed": not false_alarms and all(c["menor_defeito_visto"] is not None and not c["canal_errado"] for c in channels.values()),
    }
