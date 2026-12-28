"""Quanto o gesto manda no voo: o que só aparece comparando gravações do mesmo lançamento.

Uma gravação sozinha mostra se o voo continua o arraste. O conjunto mostra se o voo MUDA com ele: a carta solta parada e a
puxada com força não podem dar o mesmo voo, e o lado por onde ela sai tem de ser o do gesto. Compara sempre dentro do mesmo
grupo e do mesmo slot e, quando há gravações bastante, só cartas soltas quase do mesmo lugar: de mais longe a rota é mais
comprida, e o pico cresce sem que a força tenha nada com isso.
"""
from __future__ import annotations

from typing import Any

import numpy as np

from ..models import CATEGORY_HANDOFF
from .handoff import PLANE_S, SUB, _between, _shown
from .mathx import angle_deg, interp_quats, mean_normals, norm, quat_mul, quat_to_matrix, unit, whole_steps, wrap_deg
from .result import SIDES, PillarResult, Take
from .screen import OBJECT_PX
from .spin import main_axis


APART = 0.5                   # diferença de força que já se compara: é meio puxão
NEAR = 0.5                    # larguras: até aqui as duas cartas saíram do mesmo lugar
SAME_FORCE = 0.2              # e até aqui, com a mesma força
TURNED_DEG = 45.0             # rumos de gesto diferentes de verdade
SIDE_OUT = 0.25               # larguras fora do corredor entre a mão e o slot para a carta já ter ido por um lado
SIDE_WRONG = 0.25             # parte dos gestos laterais que sai pelo lado contrário: daqui em diante o lado não vem do gesto


class Flight:
    """O que se compara de um lançamento para outro, na régua dos quadros de 1/60 s."""

    def __init__(self, take: Take) -> None:
        ref, frame, start = take.ref, take.limits["ref_frame_s"], take.track.release_time
        use = take.in_flight(ref)
        px, quats = ref.px[use], ref.quats[use]
        normal = quat_to_matrix(quats if ref.stretch_mode != "volume" else quat_mul(quats, main_axis(quats)))[:, :, 2]
        speed = norm(np.diff(px, axis=0)) / frame
        top = int(np.argmax(speed))
        self.take, self.name, self.force, self.pulled = take, take.track.name, take.force, take.pulled
        self.route, self.length = px, float(np.sum(speed)) * frame
        self.width = OBJECT_PX if ref.width_px is None else float(ref.width_px[use][0])
        self.first, self.peak, self.peak_t = float(speed[0]), float(speed[top]), start + (top + 1) * frame
        self.stretch = float(ref.stretch[use][:-1, 0].max())            # no contato já é a batida, que não vem do gesto
        # Voltas em torno do plano médio da carta, como quem joga as vê: positivo = anti-horário
        axis = mean_normals(normal, ref.t[use], PLANE_S)
        viewer = normal[0] if ref.camera is None else ref.camera.at_sample(ref.cut - 1).basis[:, 2]
        turned = whole_steps(interp_quats(take.track.t, take.track.quats, _between(ref.t[use])), SUB)
        roll = np.sum(turned * unit(axis[1:] + axis[:-1]), axis=1)
        self.turns = float(np.sum(roll)) / (2.0 * np.pi) * (1.0 if axis[0] @ viewer >= 0.0 else -1.0)
        # Por que lado ela foi: a maior saída do corredor entre o ponto de soltar e o slot
        lo, hi = sorted((px[0, 0], px[-1, 0]))
        out = np.maximum(px[:, 0] - hi, 0.0) - np.maximum(lo - px[:, 0], 0.0)
        far = int(np.argmax(np.abs(out)))
        self.off, self.off_t = float(out[far]), start + far * frame
        self.side = int(np.sign(self.off)) if abs(self.off) > SIDE_OUT * self.width else 0

    def away_from(self, other: "Flight") -> float:
        """A maior distância entre as duas rotas no mesmo instante, em larguras da carta."""
        n = min(len(self.route), len(other.route))
        return float(np.max(norm(self.route[:n] - other.route[:n]))) / self.width


class _Slot:
    """Os lançamentos de um grupo em um slot, comparados dois a dois."""

    def __init__(self, group: str, slot: Any, flights: list[Flight]) -> None:
        self.flights = flights
        self.where = group if slot is None else f"{group}, slot {slot}"
        self.force = np.array([f.force for f in flights])
        place = np.array([f.route[0] for f in flights])
        self.near = norm(place[:, None] - place[None, :]) <= NEAR * np.array([f.width for f in flights])[:, None]
        self.more = self.force[None, :] - self.force[:, None]            # [i, j]: quanto j é mais forte que i
        self.row = {"group": group, "slot": slot, "throws": len(flights), "force_min": self.force.min(), "force_max": self.force.max()}

    def pairs(self, mask) -> list[tuple[Flight, Flight]]:
        return [(self.flights[i], self.flights[j]) for i, j in np.argwhere(mask)]


def analyze_influence(takes: list[Take]) -> PillarResult:
    """Compara os lançamentos de cada slot. Sem duas gravações comparáveis, `reason` diz o que falta gravar."""
    found: dict[tuple[str, Any], list[Flight]] = {}
    brief = []
    for take in takes:
        if take.track.has_gesture and take.track.px is not None:
            if np.sum(take.in_flight(take.ref)) < 2:                         # solta em cima do próprio lugar: não chega a voar um quadro
                brief.append(take.track.name)
                continue
            meta = take.track.meta
            found.setdefault((str(meta.get("grupo", "")), meta.get("slot")), []).append(Flight(take))
    if not found:
        return PillarResult(CATEGORY_HANDOFF, reason="Nenhuma carta chegou a voar um quadro inteiro: nao ha voo para comparar" if brief else
                            "Nenhuma gravacao traz o arraste e a posicao na tela: nao ha gesto para comparar com o voo")
    slots = [_Slot(*key, flights) for key, flights in found.items()]
    if all(len(s.flights) < 2 for s in slots):
        return PillarResult(CATEGORY_HANDOFF, reason="So ha uma gravacao de cada slot: nao ha com o que comparar")
    out = PillarResult(CATEGORY_HANDOFF)
    if brief:
        out.notes.append(f"Fora da comparacao, porque nao chegam a voar um quadro inteiro: {', '.join(brief)}")
    for s in slots:
        _strength(out, s)
        _heading(out, s)
        _side(out, s)
    if not any(s.row["pairs"] or s.row["lateral_gestures"] for s in slots):
        spread = max(s.row["force_max"] - s.row["force_min"] for s in slots)
        return PillarResult(CATEGORY_HANDOFF, reason=(
            f"Os gestos gravados em cada slot sao parecidos demais (a forca varia {spread:.2f}, precisa de {APART:g}, e nenhum puxa para o lado): "
            "grave o mesmo lancamento solto parado e com puxao forte"
        ))
    out.measures = {"throws": sum(s.row["throws"] for s in slots), "slots": [s.row for s in slots]}
    return out


# ---------------------------------------------------------------------- força

def _strength(out: PillarResult, s: _Slot) -> None:
    """A força do gesto muda o pico, o primeiro quadro, as voltas, o esticão e a rota?"""
    use = s.more >= APART
    same = bool(np.any(use & s.near))
    if same:
        use &= s.near
    if np.any(use):
        use &= s.more >= 0.8 * s.more[use].max()                         # as mais diferentes: parada contra puxão forte
    pairs = s.pairs(use)
    s.row["pairs"] = len(pairs)
    if not pairs:
        return
    gains = np.array([strong.peak / weak.peak - 1.0 for weak, strong in pairs])
    gain = float(np.median(gains))
    follows = float(np.median([_follows(a, b) for a, b in pairs]))
    weak, strong = pairs[int(np.argmin(np.abs(gains - gain)))]
    s.row.update({
        "same_place": same,
        "example": [weak.name, strong.name],
        "peak_gain": gain,
        "peak_grows_in_share": float(np.mean(gains > 0.0)),
        "first_frame_follows_hand": follows,
        "route_change_by_force_widths": float(np.median([a.away_from(b) for a, b in pairs])) if same else None,
        "turns_step_force": _turns_step(s),
    })
    for key, value in (("force", lambda f: f.force), ("peak_px_s", lambda f: f.peak), ("first_frame_px_s", lambda f: f.first),
                       ("turns", lambda f: abs(f.turns)), ("stretch", lambda f: f.stretch), ("route_px", lambda f: f.length)):
        for k, name in enumerate(("weak", "strong")):
            s.row[f"{key}_{name}"] = float(np.median([value(pair[k]) for pair in pairs]))
    row = s.row
    out.notes.append(
        f"{s.where}: da forca {row['force_weak']:.2f} para a {row['force_strong']:.2f}, "
        + (f"em {len(pairs)} pares soltos do mesmo lugar, " if same else "com cartas soltas de lugares diferentes (parte da diferenca e do lugar), ")
        + f"o primeiro quadro vai de {row['first_frame_px_s_weak']:.0f} para {row['first_frame_px_s_strong']:.0f} px/s, o pico muda "
          f"{100.0 * gain:+.0f}%, "
        f"as voltas vao de {row['turns_weak']:.1f} para {row['turns_strong']:.1f}"
        + (f" (de uma vez, na forca {row['turns_step_force']:.2f})" if row["turns_step_force"] else "")
        + f" e o maior esticao de {row['stretch_weak']:.2f} para {row['stretch_strong']:.2f}"
        + (f"; a rota chega a se afastar {row['route_change_by_force_widths']:.1f} largura" if same else "")
    )
    limit = strong.take.limits["influence_peak_gain"]
    if gain >= limit:
        return

    def percent(value: float) -> str:
        return ("+" if value >= 0.0 else "") + _shown(100.0 * value, 100.0 * limit) + "%"

    own, released = strong.peak / weak.peak - 1.0, "parada" if weak.take.let_go else "devagar"
    many = f"; em {len(pairs)} pares soltos do mesmo lugar a mediana e {percent(gain)}" if same and len(pairs) > 1 else ""
    # Falta o pico crescer; se nem o primeiro quadro segue a mão, a mesma falta pesa até três vezes mais
    missing = (limit - gain) / max(abs(limit), 1e-6) * (3.0 - 2.0 * min(max(follows, 0.0), 1.0))
    out.issues.append(strong.take.issue(
        CATEGORY_HANDOFF, "velocidade_solta_do_gesto", "velocidade", strong.peak_t, gain, "influence_peak_gain",
        f"{s.where}: soltar {released} ou com forca da quase o mesmo pico, {weak.peak:.0f} px/s com forca {weak.force:.2f} ({weak.name}) e "
        f"{strong.peak:.0f} com forca {strong.force:.2f} ({strong.name}), {percent(own)}{many} (minimo {100.0 * limit:+.0f}%)",
        cause="O pico sai do comprimento da rota dividido pela duracao fixa do voo: " + (
            "a forca do gesto so aparece nos primeiros quadros" if follows > 0.5
            else f"a mao nao entra na conta nem no primeiro quadro ({weak.first:.0f} px/s na fraca, {strong.first:.0f} na forte)"),
        change=f"Faca a rota crescer com a forca: na mesma duracao, a do puxao forte precisa de uns "
               f"{strong.length * (1.0 + limit) / (1.0 + own):.0f} px "
               f"(hoje {strong.length:.0f}; a da carta fraca tem {weak.length:.0f})",
        score=min(8.0, 0.75 * (1.0 + missing)),
        tracks=[weak.name, strong.name],
    ))


def _follows(weak: Flight, strong: Flight) -> float:
    """Quanto da velocidade a mais que a carta tinha na mão aparece no primeiro quadro do voo. Se na mão ela mal se mexia nas duas,
    a conta é com a do dedo."""
    held = strong.take.gesture_speed - weak.take.gesture_speed
    if held < strong.take.limits["rest_speed_px_s"]:
        held = strong.take.hand_speed - weak.take.hand_speed
    return (strong.first - weak.first) / max(held, 1.0)


def _turns_step(s: _Slot) -> float | None:
    """Força em que a carta passa a dar uma volta a mais, se for de uma vez: não existe meia volta quando a pose final é exata."""
    whole = np.rint([abs(f.turns) for f in s.flights])
    if len(s.flights) < 8 or len(np.unique(whole)) != 2:
        return None
    many = whole == whole.max()
    wrong = [(int(np.sum((s.force >= cut) != many)), float(cut)) for cut in np.unique(s.force)]
    misses, cut = min(wrong)
    return cut if misses <= 0.1 * len(many) else None


# ---------------------------------------------------------------------- rumo e lado

def _heading(out: PillarResult, s: _Slot) -> None:
    """Com a mesma força e do mesmo lugar, quanto a rota muda quando muda o rumo do gesto."""
    angle = angle_deg(np.array([f.take.hand for f in s.flights]))
    moving = np.array([not f.take.let_go for f in s.flights])
    use = s.near & (np.abs(s.more) <= SAME_FORCE) & (wrap_deg(angle[None, :] - angle[:, None]) >= TURNED_DEG) & moving[:, None] & moving[None, :]
    apart = [a.away_from(b) for a, b in s.pairs(use)]
    s.row["heading_pairs"] = len(apart)
    s.row["route_change_by_heading_widths"] = float(np.median(apart)) if apart else None
    if apart:
        out.notes.append(f"{s.where}: trocar o rumo do gesto com a mesma forca afasta a rota ate {np.median(apart):.1f} larguras "
                         f"({len(apart)} pares)")


def _side(out: PillarResult, s: _Slot) -> None:
    """O lado por onde a carta sai é o do gesto?"""
    lateral = [f for f in s.flights if f.pulled]
    s.row["lateral_gestures"] = len(lateral)
    if not lateral:
        return
    wrong = [f for f in lateral if f.side == -f.pulled]
    share = len(wrong) / len(lateral)
    s.row["against_gesture"], s.row["against_gesture_share"] = len(wrong), share
    for side, name in ((-1, "left"), (1, "right")):
        turned = [f.turns < 0.0 for f in lateral if f.pulled == side]
        s.row[f"clockwise_share_{name}"] = float(np.mean(turned)) if turned else None
    out.notes.append(f"{s.where}: em {len(lateral) - len(wrong)} de {len(lateral)} gestos laterais a carta nao sai pelo lado contrario ao do gesto")
    if share < SIDE_WRONG:
        return
    worst = max(wrong, key=lambda f: abs(f.take.hand[0]))
    gone = {f.side for f in s.flights} - {0}
    always = f", e as {len(s.flights)} gravacoes do slot saem todas pela {SIDES[worst.side]}" if len(gone) == 1 and len(s.flights) > 1 else ""
    out.issues.append(worst.take.issue(
        CATEGORY_HANDOFF, "lado_errado", "lado", worst.off_t, share, SIDE_WRONG,
        f"{s.where}: o lado da rota ignora o gesto. Em {len(wrong)} de {len(lateral)} gestos laterais a carta saiu pelo lado contrario{always}; em "
        f"{worst.name} o gesto ia para a {SIDES[worst.pulled]} e ela foi {abs(worst.off):.0f} px para a {SIDES[worst.side]}",
        cause="O lado da volta esta preso ao slot, e nao ao gesto",
        change=f"Escolha o lado pelo sinal da velocidade horizontal do gesto quando ela passar de "
               f"{worst.take.limits['lateral_gesture_px_s']:.0f} px/s; "
               "abaixo disso, use o lado do slot",
        score=0.75 + 2.25 * (share - SIDE_WRONG) / (1.0 - SIDE_WRONG),
        unit="fracao dos gestos laterais",
        tracks=[f.name for f in wrong],
    ))
