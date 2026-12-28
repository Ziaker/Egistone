"""Ritmo do voo: picos, arrancos, freadas e suavidade, do instante de soltar até a carta encostar no slot.

Sair do repouso não é arranco: de 6 para 14 px por quadro a velocidade mais que dobra, e ninguém vê um tranco. Por isso a
comparação só vale para quem já está em movimento, e o que é "em movimento" vem do próprio voo.
"""
from __future__ import annotations

import math

import numpy as np

from ..models import CATEGORY_TIMING
from .mathx import norm
from .result import PillarResult, Take
from .screen import OBJECT_PX, Flight, flight_of


MOVING = 0.6                  # fração da velocidade média do voo a partir da qual a carta já está em movimento


def analyze_spacing(take: Take) -> PillarResult:
    flight = flight_of(take)
    if len(flight) < 5:
        return PillarResult(CATEGORY_TIMING, reason="O objeto nao sai do lugar, ou o voo tem menos de 5 quadros: nao ha ritmo para medir")
    out = PillarResult(CATEGORY_TIMING)
    if not flight.on_screen:
        out.notes.append("Ritmo sem camera: velocidade medida no mundo, no plano principal do movimento, e nao no que se ve. "
                         f"Nos campos em px do JSON, a largura do objeto ao soltar conta como {OBJECT_PX:.0f} px")
    # O último passo é o do impacto: a carta para no meio dele, e isso não é freada
    raw, flow = flight.length[:-1], norm(flight.flow[:-1])
    mean = float(flow.mean())
    floor = MOVING * mean
    top = int(np.argmax(raw))
    out.measures.update({
        "speed_mean_px_s": mean * flight.fps,
        "speed_peak_px_s": float(raw[top]) * flight.fps,
        "speed_peak_frame": flight.frame(top),
        "peak_over_mean": float(raw[top] / raw.mean()),
        "smoothness_ldlj": _ldlj(flight),
        "speed_by_frame_px_s": flight.length * flight.fps,
    })
    _spike(take, flight, raw, floor, out)
    _changes(take, flight, flow, floor, out)
    _peak(take, flight, flow, out)
    return out


def _ldlj(flight: Flight) -> float | None:
    """Suavidade pelo log do tranco adimensional (LDLJ, Balasubramanian 2015): mais perto de zero é mais liso.

    Serve para comparar dois lançamentos gravados a 60 por segundo ou mais. Medido: Giro antigo de -9,9 a -11,5; o de hoje
    de -6,6 a -8,6. Os sintéticos limpos ficam entre os dois, então ela não separa sozinha o bom do ruim e não vira alerta.
    """
    v, dt = flight.steps[:-1] * flight.fps, 1.0 / flight.fps
    tremor = float(np.sum(norm(np.diff(v, n=2, axis=0) / dt ** 2) ** 2) * dt)
    if tremor < 1e-9:
        return None
    return -math.log((len(v) * dt) ** 3 / float(norm(v).max()) ** 2 * tremor)


def _spike(take: Take, flight: Flight, raw, floor: float, out: PillarResult) -> None:
    """Um quadro que dispara sozinho. Se as poses chegam a se separar, ele vira reflexo do teletransporte."""
    alone = raw[1:-1] / np.maximum(np.maximum(raw[:-2], raw[2:]), floor)
    j = int(np.argmax(alone))
    out.measures["isolated_peak"], out.measures["isolated_peak_frame"] = float(alone[j]), flight.frame(j + 1)
    limit = take.limits["speed_spike"]
    for j in np.nonzero(alone > limit)[0] + 1:
        near = max(float(raw[j - 1]), float(raw[j + 1]))
        out.issues.append(take.issue(
            CATEGORY_TIMING, "pico_isolado", "velocidade", flight.moment(j), float(alone[j - 1]), "speed_spike",
            f"A carta da um pulo no {flight.label(j)}: anda {flight.far(raw[j])} em um quadro, e nos vizinhos {flight.far(raw[j - 1])} e "
            f"{flight.far(raw[j + 1])} (limite {limit:g} vezes)",
            cause="Uma chave fora do lugar, ou a rota trocando de trecho sem continuar o anterior",
            change=f"Esse quadro precisa andar no maximo {flight.far(limit * max(near, floor))}; o que passa disso, espalhe pelos vizinhos",
        ))


def _changes(take: Take, flight: Flight, flow, floor: float, out: PillarResult) -> None:
    """Arrancos e freadas: a velocidade muda demais de um quadro para o seguinte. Quadros seguidos são um só."""
    base = np.maximum(flow, floor)
    ratio = base[1:] / base[:-1]                       # do passo j para o j+1
    up, down = int(np.argmax(ratio)), int(np.argmin(ratio))
    out.measures.update({
        "speed_up": float(ratio[up]), "speed_up_frame": flight.frame(up + 1),
        "speed_down": float(1.0 / ratio[down]), "speed_down_frame": flight.frame(down + 1),
    })
    limit = take.limits["speed_step"]
    for kind, change in (("arranco", ratio), ("freada_brusca", 1.0 / ratio)):
        runs: list[list[int]] = []
        for j in np.nonzero(change > limit)[0]:
            if runs and j - runs[-1][-1] == 1:
                runs[-1].append(int(j))
            else:
                runs.append([int(j)])
        for run in runs:
            j = max(run, key=lambda q: change[q])
            a, b = flow[run[0]], flow[run[-1] + 1]
            frames = math.ceil(abs(math.log(max(b, floor) / max(a, floor))) / math.log(limit)) + 1
            where = f"no {flight.label(j + 1)}" if len(run) == 1 else f"do {flight.label(run[0] + 1)} ao {flight.label(run[-1] + 1)}"
            verb = "arranca" if kind == "arranco" else "freia de uma vez"
            slowest = " ela ainda mal se movia, e" if min(a, b) < floor and kind == "arranco" else ""
            out.issues.append(take.issue(
                CATEGORY_TIMING, kind, "velocidade", flight.moment(run[0] + 1), float(change[j]), "speed_step",
                f"A carta {verb} {where}: de {flight.far(a * flight.fps)}/s para {flight.far(b * flight.fps)}/s em {len(run)} "
                f"quadro" + ("s" if len(run) > 1 else "")
                + f";{slowest} contando so o que passa de {flight.far(floor * flight.fps)}/s sao {change[j]:.1f} vezes em um quadro "
                  f"(limite {limit:g})",
                cause=("A curva de tempo tem um degrau: a rota ja comeca em velocidade, ou um trecho termina antes de o outro acelerar"
                       if kind == "arranco" else "A curva de tempo chega ao fim de um trecho freando, e o seguinte comeca do zero"),
                change=f"Espalhe essa mudanca por pelo menos {frames} quadros, ou faca a velocidade de um trecho continuar no outro",
                t_end=flight.moment(run[-1] + 1),
            ))


def _peak(take: Take, flight: Flight, flow, out: PillarResult) -> None:
    """Pico em relação à média. Se o quadro do pico já é teletransporte, o alerta é aquele."""
    top, limit = int(np.argmax(flow)), take.limits["peak_over_mean"]
    mean = float(flow.mean())
    if flow[top] <= limit * mean:
        return
    if take.track.camera is not None and flight.links[top].strain > take.limits["step_silhouettes"]:
        return
    out.issues.append(take.issue(
        CATEGORY_TIMING, "pico_de_velocidade", "velocidade", flight.moment(top), float(flow[top] / mean), "peak_over_mean",
        f"O pico, no {flight.label(top)}, e {flow[top] / mean:.1f} vezes a media do voo (limite {limit:g}): "
        f"{flight.far(flow[top] * flight.fps)}/s contra {flight.far(mean * flight.fps)}/s",
        cause="Quase todo o caminho acontece em poucos quadros, e no resto a carta quase para",
        change=f"O quadro mais rapido precisa andar menos de {flight.far(limit * mean)} (hoje {flight.far(flow[top])}): dilua o pico nos "
               f"quadros lentos",
    ))
