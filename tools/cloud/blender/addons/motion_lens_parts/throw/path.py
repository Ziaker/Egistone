"""Trajetória na tela: quinas, desenho da curva e o lado por onde a volta sai.

Quina é a velocidade mudar de rumo de uma vez. Uma volta fechada também muda, mas aos poucos: a carta freia, vira devagar e
acelera, como uma bola no alto de um arremesso. O que separa as duas é quanto a velocidade muda em um só quadro.
"""
from __future__ import annotations

import math

import numpy as np

from ..models import CATEGORY_ARCS_OVERLAP
from .limits import grade
from .mathx import angle_deg, norm, wrap_deg
from .result import SIDES, PillarResult, Take
from .screen import Flight, flight_of


KICK_MEAN = 1.0               # quina: a velocidade muda em um quadro mais do que a média inteira do voo...
KICK_NEAR = 1.5               # ...ou tantas vezes o que muda nos quadros vizinhos
KICK_ALONE = 2.8              # na quina menor, tantas vezes: no alto de uma volta natural os vizinhos mudam quase o mesmo
BEND_DEG = 15.0               # curva menor que isso não conta como troca de lado
SOON_S = 0.100                # o rumo com que a carta sai
SIDE_WIDTHS = 0.35            # menos volta que isso não é lado nenhum
EDGE_WIDTHS = 1.0             # no slot da ponta quase não cabe volta por fora: até aqui, passar por dentro só vira nota


def analyze_path(take: Take) -> PillarResult:
    flight = flight_of(take)
    if len(flight) < 4:
        return PillarResult(CATEGORY_ARCS_OVERLAP, reason="O objeto nao sai do lugar, ou o voo tem menos de 4 quadros: nao ha trajetoria")
    out = PillarResult(CATEGORY_ARCS_OVERLAP)
    if not flight.on_screen:
        out.notes.append("Trajetoria sem camera: medida no plano principal do movimento, e nao no que se ve; o lado da volta nao foi avaliado")
    _corners(take, flight, out)
    _curve(flight, out)
    if flight.on_screen:
        _side(take, flight, out)
    return out


# ---------------------------------------------------------------------- quinas

def _alone(turn: np.ndarray) -> np.ndarray:
    """Quanto cada virada passa da dos dois quadros vizinhos. Na ponta do voo só há um lado: vale a tendência dele."""
    if len(turn) < 3:
        return np.zeros(len(turn))
    before = np.concatenate(([2.0 * turn[1] - turn[2]], turn[:-1]))
    after = np.concatenate((turn[1:], [2.0 * turn[-2] - turn[-3]]))
    return np.maximum(np.maximum(np.minimum(before, after) - turn, turn - np.maximum(before, after)), 0.0)


def _corners(take: Take, flight: Flight, out: PillarResult) -> None:
    lim = take.limits
    v = flight.flow[:-1]                               # o último passo é o do impacto
    speed = norm(v)
    signed = wrap_deg(np.diff(angle_deg(v)))           # vértice j: entre os passos j e j+1, no quadro voo+(j+1)
    turn, alone = np.abs(signed), _alone(signed)
    kick = norm(np.diff(v, axis=0))
    slow = np.minimum(speed[:-1], speed[1:])
    mean = float(speed.mean())
    around = np.array([max([kick[k] for k in (j - 1, j + 1) if 0 <= k < len(kick)], default=0.0) for j in range(len(kick))])
    fast = slow * flight.fps > lim["corner_min_speed_px_s"]
    small = (alone > lim["corner_alone_deg"]) & (kick > KICK_ALONE * around)
    sharp = (turn > lim["corner_deg_per_frame"]) | small
    sudden = (kick > KICK_MEAN * mean) | (kick > KICK_NEAR * around)
    free = np.where(fast, turn, 0.0)
    top = int(np.argmax(free))
    out.measures.update({
        "sharpest_turn_deg": float(free[top]),
        "sharpest_turn_frame": flight.frame(top),
        "sharpest_turn_px_per_frame": float(slow[top]),
        "sharpest_turn_kick": float(kick[top] / mean),
        "corners": 0,
    })
    last = -9
    for j in np.nonzero(sharp & fast & sudden)[0]:
        if j - last == 1:                              # a mesma quina, caída entre dois quadros
            continue
        last = int(j)
        k = j + 1 if j + 1 < len(turn) and sharp[j + 1] and fast[j + 1] and sudden[j + 1] and turn[j + 1] > turn[j] else j
        big = turn[k] > lim["corner_deg_per_frame"]
        frames = max(math.ceil(turn[k] / lim["corner_deg_per_frame"]) + 1, 3)
        x, y = flight.route[k + 1]
        out.measures["corners"] += 1
        out.issues.append(take.issue(
            CATEGORY_ARCS_OVERLAP, "quina", "trajetoria", flight.moment(k), float(turn[k] if big else alone[k]),
            "corner_deg_per_frame" if big else "corner_alone_deg",
            f"A rota faz uma quina de {turn[k]:.0f} graus no {flight.label(k)} "
            + (f"(limite {lim['corner_deg_per_frame']:g} por quadro), " if big else
               f"({alone[k]:.0f} a mais que nos quadros vizinhos, limite {lim['corner_alone_deg']:g}), ") +
            f"entrando a {flight.far(speed[k])} e saindo a {flight.far(speed[k + 1])} por "
            f"quadro" + (f", em ({x:.0f}, {y:.0f})" if flight.on_screen else ""),
            cause="Dois trechos da rota se encontram sem que a velocidade de um continue no outro",
            change=f"Espalhe a virada por pelo menos {frames} quadros, ou faca a carta frear antes e acelerar depois: hoje a velocidade muda "
                   f"{flight.far(kick[k])} por quadro de uma vez, e a media do voo e {flight.far(mean)}",
            # A quina menor pesa como uma que acabou de chegar no limite da maior: nunca mais do que uma maior que ela
            kick_over_mean=float(kick[k] / mean), **({} if big else {"score": grade(1.0 + 1e-9, 1.0)}),
        ))
    if free[top] > lim["corner_deg_per_frame"] and not out.measures["corners"]:
        out.notes.append(
            f"A rota se fecha num bico no {flight.label(top)} ({free[top]:.0f} graus em um quadro), mas a carta freia antes "
            f"({flight.far(slow[top])} por quadro; "
            f"a media e {flight.far(mean)}) e acelera depois, como uma bola no alto: nao e quina"
        )


# ---------------------------------------------------------------------- desenho da curva

def _curve(flight: Flight, out: PillarResult) -> None:
    v = flight.flow
    at = np.concatenate((np.zeros((1, 2)), np.cumsum(v, axis=0)))
    long = float(norm(v).sum())
    chord = at[-1]
    straight = float(norm(chord))
    if straight > 1e-6:
        off = np.abs(at @ np.array([-chord[1], chord[0]])) / straight
    else:
        off = norm(at)
    far = int(np.argmax(off))
    going = v[norm(v) > 0.02 * flight.widths]          # passo pequeno demais não tem rumo
    turns = wrap_deg(np.diff(angle_deg(going))) if len(going) > 1 else np.zeros(1)
    bends: list[float] = []                            # giro acumulado de cada trecho que curva para um lado só
    for t in turns:
        if bends and (t >= 0.0) == (bends[-1] >= 0.0):
            bends[-1] += float(t)
        else:
            bends.append(float(t))
    sides = [np.sign(b) for b in bends if abs(b) > BEND_DEG]
    out.measures.update({
        "path_px": long,
        "path_over_straight": long / straight if straight > 1e-6 else None,
        "farthest_from_straight_px": float(off[far]),
        "farthest_from_straight_widths": float(off[far] / flight.widths[max(far - 1, 0)]),
        "turned_total_deg": float(np.sum(np.abs(turns))),
        "turned_net_deg": float(np.sum(turns)),
        "curve_side_changes": int(np.sum(np.diff(sides) != 0.0)) if len(sides) > 1 else 0,
    })


# ---------------------------------------------------------------------- lado

def _side(take: Take, flight: Flight, out: PillarResult) -> None:
    """A volta é o que passa da faixa entre a mão e o slot. O lado dela é o de quem fica com a maior parte."""
    x = flight.route[:, 0]
    wide = np.concatenate((flight.widths[:1], flight.widths))
    end = float(flight.track.camera.at_sample(-1).project(take.track.goal_pos)[0][0]) if flight.track.camera is not None else float(x[-1])
    left = np.maximum(min(x[0], end) - x, 0.0)
    right = np.maximum(x - max(x[0], end), 0.0)
    swing = {-1: left / wide, 1: right / wide}
    total = float(left.sum() + right.sum())
    soon = min(int(round(SOON_S * flight.fps)), len(x) - 1)
    away = float(x[soon] - x[0])
    want = take.side
    by = "gesto" if take.pulled else "slot" if want else "nenhum"
    share = float((right if want > 0 else left).sum() / total) if want and total > 0.0 else None
    most = 1 if right.sum() >= left.sum() else -1
    out.measures.update({
        "side_expected": want,
        "side_decided_by": by,
        "side_measured": most if swing[most].max() > SIDE_WIDTHS else 0,
        "swing_left_widths": float(swing[-1].max()),
        "swing_right_widths": float(swing[1].max()),
        "swing_share_on_expected_side": share,
        "first_100ms_px": away,
    })
    if not want or share is None or share >= 0.5:
        return
    k = int(np.argmax(swing[-want]))
    far, px = float(swing[-want][k]), float((left if want > 0 else right)[k])
    edge = take.track.slot_side != 0
    limit = EDGE_WIDTHS if edge else SIDE_WIDTHS
    why = f"o gesto vai para a {SIDES[want]}" if by == "gesto" else f"o slot e o da {SIDES[want]}"
    if far <= limit:
        if far > SIDE_WIDTHS:
            out.notes.append(f"A volta passa por dentro: {px:.0f} px ({far:.2f} larguras) para a {SIDES[-want]}, e {why}. No slot da "
                             f"ponta, ate {EDGE_WIDTHS:g} largura nao vira alerta")
        return
    out.issues.append(take.issue(
        CATEGORY_ARCS_OVERLAP, "lado_errado", "lado", flight.moment(max(k - 1, 0)), far, limit,
        f"A volta sai pela {SIDES[-want]}, {px:.0f} px ({far:.1f} larguras) alem da faixa entre a mao e o slot, com o maximo no "
        f"{flight.label(max(k - 1, 0))}; devia sair pela {SIDES[want]}: {why}. Nos primeiros {SOON_S * 1000:.0f} ms a carta anda "
        f"{abs(away):.0f} px para a "
        f"{SIDES[1 if away >= 0.0 else -1]}",
        cause="O lado da volta esta fixo na animacao, sem olhar para o gesto nem para o slot",
        change=f"Multiplique o desvio lateral da rota e o sentido do giro por um lado so: o sinal do gesto, a partir de "
               f"{take.limits['lateral_gesture_px_s']:.0f} px/s de "
               f"lado; sem gesto lateral, o lado do slot. Aqui ele vale {want:+d} ({SIDES[want]})",
        unit="larguras", expected_side=want, decided_by=by, first_100ms_px=away,
    ))
