"""Giro contínuo: separa o giro da carta da virada e do balanço, e procura parada, volta, pulo e ilusão da roda.

A carta gira no plano dela, vira de costas no meio do voo e ainda se inclina, tudo ao mesmo tempo. Lido em torno da
própria normal, o giro trocaria de sinal a cada virada; lido em torno do eixo da câmera, pararia toda vez que ela fica de
perfil. Aqui cada passo é repartido em três: em torno do plano em que ela gira, em torno da linha em que ela vira e o
resto. O instante de soltar, e o enrolar que começa logo depois dele, são da passagem (`handoff.py`): aqui eles só saem
da conta.
"""
from __future__ import annotations

from dataclasses import dataclass
import math

import numpy as np

from ..models import CATEGORY_SPIN
from .limits import grade
from .mathx import around, mean_normals, nearest_on_segment, norm, outer, quat_exp, quat_mul, quat_to_matrix, rotation_steps, unit
from .result import MS, RATES, SIDES, PillarResult, Take


MAIN_SPIN_DEG = 45.0          # menos que isso no voo inteiro é balanço, não giro
PLANE_S = 0.15                # quanto tempo em volta de cada instante conta para a normal média da carta
LINE_S = 0.08                 # e para o ajuste fino pela linha da virada
SPUN = 0.30                   # só há parada entre dois trechos girando pelo menos a esta fração do pico
SUDDEN = 0.85                 # fração do pico que o ritmo do giro pode ganhar ou perder em dois quadros
BLIND_DEG = 150.0             # rotação entre dois quadros gravados em que o caminho mais curto já pode ser o errado
CLOCK = {1: "anti-horario", -1: "horario"}


# ---------------------------------------------------------------------- giro, virada e balanço

@dataclass
class Turning:
    """Rotação repartida, em graus por passo entre amostras: giro, virada e balanço nas colunas."""

    t: np.ndarray                  # (N,)
    steps: np.ndarray              # (N-1, 3)
    edge_on: np.ndarray            # instantes em que a carta passa de perfil

    def frames(self, at) -> np.ndarray:
        """Quanto cada componente andou entre os instantes `at`."""
        total = np.concatenate((np.zeros((1, 3)), np.cumsum(self.steps, axis=0)))
        return np.diff(np.stack([np.interp(at, self.t, total[:, k]) for k in range(3)], axis=-1), axis=0)


def _edge_on(t, quats, axis) -> tuple[np.ndarray, np.ndarray]:
    """Quando a carta passa de perfil e, em cada passagem, em torno de que linha dela (nos eixos da carta) ela vira."""
    face = np.sum(quat_to_matrix(quats)[:, :, 2] * axis, axis=1)
    i = np.nonzero(np.signbit(face[1:]) != np.signbit(face[:-1]))[0]
    f = (face[i] / (face[i] - face[i + 1]))[:, None]
    turn = quat_to_matrix(quat_mul(quats[i], quat_exp(rotation_steps(quats, local=True)[i] * f)))
    seen = np.einsum("nji,nj->ni", turn, unit(axis[i] * (1.0 - f) + axis[i + 1] * f))
    # De perfil, a normal do plano está deitada na carta: a linha da virada é a que faz ângulo reto com ela
    lines = unit(np.stack((-seen[:, 1], seen[:, 0], np.zeros(len(i))), axis=1))
    lines[1:] *= np.cumprod(np.where(np.sum(lines[1:] * lines[:-1], axis=1) < 0.0, -1.0, 1.0))[:, None]
    return t[i] + f[:, 0] * (t[i + 1] - t[i]), lines


def _closest(at, when) -> np.ndarray:
    return np.argmin(np.abs(at[:, None] - when[None, :]), axis=1)


def _plane(t, quats) -> np.ndarray:
    """Normal do plano em que a carta gira, em cada instante; o sinal do conjunto é livre.

    A normal média já serve, mas puxa um pouco para o lado da virada. A linha em torno da qual a carta vira não sai desse
    plano nunca: o ajuste procura o plano que a contém e que, onde a carta está de frente, tem a normal dela.
    """
    rot = quat_to_matrix(quats)
    normal = rot[:, :, 2]
    axis = mean_normals(normal, t, PLANE_S)
    each, blocks = outer(normal), list(around(t, LINE_S))
    for _ in range(4):
        when, lines = _edge_on(t, quats, axis)
        if len(when) == 0:
            break
        line = np.einsum("nij,nj->ni", rot, lines[_closest(t, when)])
        edge = outer(line)
        tensor = np.concatenate([(weight * (axis[own] @ normal[near].T) ** 4) @ each[near] - weight @ edge[near] for own, near, weight in blocks])
        new = np.linalg.eigh(tensor.reshape(-1, 3, 3))[1][:, :, 2]
        axis = new * np.where(np.sum(new * axis, axis=1) < 0.0, -1.0, 1.0)[:, None]
    return axis


def read_turning(t, quats, viewer=None, release: int = 0) -> Turning:
    """Reparte a rotação de cada passo. Giro positivo = anti-horário para quem está em `viewer` (direção).

    Sem `viewer`, a carta é vista de frente na amostra `release`.
    """
    axis = _plane(t, quats)
    toward = quat_to_matrix(quats[release])[:, 2] if viewer is None else viewer
    axis = axis if axis[release] @ toward >= 0.0 else -axis
    turns = np.degrees(rotation_steps(quats))
    middle = quat_to_matrix(quat_mul(quats[:-1], quat_exp(0.5 * rotation_steps(quats, local=True))))
    pole = unit(axis[1:] + axis[:-1])
    when, lines = _edge_on(t, quats, axis)
    if len(when):
        line = np.einsum("nij,nj->ni", middle, lines[_closest(0.5 * (t[1:] + t[:-1]), when)])
        pole = unit(pole - np.sum(pole * line, axis=1)[:, None] * line)
        parts = (np.sum(turns * pole, axis=1), np.sum(turns * line, axis=1), np.sum(turns * np.cross(pole, line), axis=1))
    else:
        # Nunca fica de perfil: o giro é em torno da própria normal e o que sobra é balanço
        normal = middle[:, :, 2]
        pole = normal * np.where(np.sum(normal * pole, axis=1) < 0.0, -1.0, 1.0)[:, None]
        spin = np.sum(turns * pole, axis=1)
        parts = (spin, np.zeros(len(turns)), norm(turns - spin[:, None] * pole))
    return Turning(t, np.stack(parts, axis=-1), when)


def main_axis(quats) -> np.ndarray:
    """Rotação que leva o eixo Z ao eixo do próprio objeto em torno do qual ele mais gira."""
    steps = rotation_steps(quats, local=True)
    x, y, z = np.linalg.eigh(steps.T @ steps)[1][:, 2]
    return unit(np.array([1.0 + z, -y, x, 0.0]) if z >= 0.0 else np.array([1.0 - z, y, -x, 0.0]))


def turning_of(take: Take, track) -> Turning:
    """O voo de `track` (a gravação, `take.ref` ou `take.fine`), com uma sobra de cada lado para a normal média."""
    t0 = take.track.release_time
    part = (track.t >= t0 - PLANE_S - MS) & (track.t <= take.contact_time + PLANE_S + MS)
    release = int(np.argmin(np.abs(track.t - t0)))
    viewer = None if track.camera is None else track.camera.at_sample(release).basis[:, 2]
    quats = track.quats[part]
    if track.stretch_mode == "volume":
        quats = quat_mul(quats, main_axis(quats))         # objeto que não é chato não tem normal: vale o eixo do giro dele
    return read_turning(track.t[part], quats, viewer, release - int(np.argmax(part)))


# ---------------------------------------------------------------------- pulo de rotação

def _unexplained(rate, mid) -> np.ndarray:
    """O que o ritmo de cada passo tem que os vizinhos dele não explicam.

    Um passo está explicado se fica entre o ritmo do anterior e o do seguinte, ou no prolongamento do ritmo de um dos
    lados: velocidade nova, aceleração e curva somem na conta. Sobra menor que metade da mudança natural entre os
    vizinhos é dúvida da medida, não pulo.
    """
    out = np.zeros_like(rate)
    for k in range(1, len(rate) - 1):
        before, here, after = rate[k - 1], rate[k], rate[k + 1]
        left = [here - nearest_on_segment(here, before, after)]
        if k >= 2:
            left.append(here - nearest_on_segment(here, before, before + (before - rate[k - 2]) * (mid[k] - mid[k - 1]) / (mid[k - 1] - mid[k - 2])))
        if k + 2 < len(rate):
            left.append(here - nearest_on_segment(here, after, after + (after - rate[k + 2]) * (mid[k + 1] - mid[k]) / (mid[k + 2] - mid[k + 1])))
        least = min(left, key=norm)
        if norm(least) > 0.5 * min(norm(before - here), norm(after - here)):
            out[k] = least
    return out


# ---------------------------------------------------------------------- o voo na régua dos quadros

def _reversals(turned) -> list[tuple[int, int, float]]:
    """Voltas contra o sentido principal: o instante em que cada uma começa, o em que acaba de voltar e quantos graus."""
    out, top, low = [], 0, 0
    for i in range(len(turned) + 1):
        if i == len(turned) or turned[i] >= turned[top]:
            if low > top:
                out.append((top, low, float(turned[top] - turned[low])))
            top = low = i
        elif turned[i] < turned[low]:
            low = i
    return out


@dataclass(frozen=True)
class _Leap:
    start: float                   # começo do passo gravado que pula
    seen: float                    # quadro em que o pulo aparece
    end: float                     # até onde ele estraga a conta
    degrees: float
    ratio: float                   # vezes o ritmo dos quadros vizinhos
    score: float


class _Flight:
    """O giro por quadro de 1/60 s, do instante de soltar até dois quadros depois do contato."""

    def __init__(self, take: Take, out: PillarResult) -> None:
        self.take, self.limits, self.out = take, take.limits, out
        tr = take.track
        self.t0, self.frame = tr.release_time, take.limits["ref_frame_s"]
        # Depois do pouso a carta não se mexe mais; sem pouso, não se sabe
        end = take.contact_time + 2.0 * self.frame if take.landed else float(tr.t[-1])
        self.at = self.t0 + self.frame * np.arange(math.ceil((end - self.t0 - MS) / self.frame) + 1)
        if not take.landed:
            self.at = self.at[self.at <= end + MS]
        self.turning = turning_of(take, take.fine)
        self.parts = self._by_frame()
        self.leaps = self._find_leaps()
        self._drop([leap for leap in self.leaps if leap.start <= self.t0 + MS])    # o do instante de soltar é da passagem
        self._read()
        # Enrolar logo ao soltar é da passagem até o giro de verdade ganhar ritmo: daqui em diante é com este pilar
        soon = int((self.limits["spin_reverse_window_s"] + MS) / self.frame)
        self.reversals = _reversals(self.turned)
        self.early = max((r for r in self.reversals if r[0] <= soon), key=lambda r: r[2], default=(0, 0, 0.0))
        self.first = min(self.early[1], len(self.rate) - 1)
        while self.early[2] > self.limits["spin_reverse_deg"] and self.first < len(self.rate) - 1 and np.any(self.rate[self.first + 1: self.first + 3] > self.rate[self.first]):
            self.first += 1
        self.leaps = [leap for leap in self.leaps if leap.start > max(self.t0, self.at[self.first] - self.frame) + MS]
        self._drop(self.leaps)
        self._read()
        self.reversals = [r for r in _reversals(self.turned) if r[0] > soon]
        # Quadros dentro de um passo gravado tão grande que o caminho mais curto já pode ser o errado
        wide = np.degrees(norm(rotation_steps(tr.quats)))
        self.blind, self.widest = np.zeros(len(self.rate), dtype=bool), 0.0
        for k in np.nonzero((wide > BLIND_DEG) & (tr.t[:-1] >= self.t0 - MS) & (tr.t[1:] <= self.at[-1] + MS))[0]:
            self.blind |= (self.at[1:] > tr.t[k] + MS) & (self.at[:-1] < tr.t[k + 1] - MS)
            self.widest = max(self.widest, float(wide[k]))

    def _by_frame(self) -> np.ndarray:
        """Giro, virada e balanço em cada quadro de 1/60 s.

        Gravação mais lenta que isso só diz quanto a carta girou de um quadro ao outro: a curva que passa pelas amostras
        inventaria no meio delas uma parada ou uma volta que ninguém gravou. (Trilha de cena traz as curvas de verdade.)
        """
        tr = self.take.track
        if tr.fps > 0.99 / self.frame or tr.dense is not None:
            return self.turning.frames(self.at)
        seen = tr.t[tr.cut - 1 if tr.has_gesture else 0:]
        total = np.concatenate((np.zeros((1, 3)), np.cumsum(self.turning.frames(seen), axis=0)))
        return np.diff(np.stack([np.interp(self.at, seen, total[:, c]) for c in range(3)], axis=-1), axis=0)

    def _read(self) -> None:
        turned = np.concatenate(([0.0], np.cumsum(self.parts[:, 0])))
        far = turned[-1] if abs(turned[-1]) >= MAIN_SPIN_DEG else turned[int(np.argmax(np.abs(turned)))]
        self.main = 1 if far >= 0.0 else -1
        self.turned, self.rate = self.main * turned, self.main * self.parts[:, 0]
        self.peak = float(self.rate.max())

    def _find_leaps(self) -> list[_Leap]:
        """Pulos do voo, um por passo gravado.

        O pulo aparece com o mesmo tamanho em qualquer taxa de quadros. Só vale o que também sobra no tamanho do passo (a
        virada que troca de lado muda o eixo, e isso não é pulo), ou o que o passo seguinte desfaz: um quadro fora do lugar.
        """
        recorded, limit, out = turning_of(self.take, self.take.track), self.limits["rotation_jump_deg"], []
        t, step = recorded.t, np.diff(recorded.t)
        rate, mid = recorded.steps / step[:, None], 0.5 * (t[1:] + t[:-1])
        size = np.append(norm(rate), 0.0)
        torn = _unexplained(rate, mid) * step[:, None]
        length, leap = norm(torn), np.abs(_unexplained(size[:-1, None], mid)[:, 0]) * step
        for k in np.nonzero((t[:-1] >= self.t0 - MS) & (t[1:] <= self.take.contact_time + MS) & (length > limit))[0]:
            jump, last = min(float(length[k]), float(leap[k])), k
            if k + 1 < len(torn) and length[k + 1] > limit and norm(torn[k] + torn[k + 1]) < 0.5 * length[k]:
                jump, last = float(length[k]), k + 1
            ratio = 1.0 + jump / max(float(max(size[k - 1], size[last + 1])) * self.frame, 1e-3)
            score = min(grade(ratio, self.limits["spin_spike"]), grade(jump, limit))
            if score > 0.0:
                out.append(_Leap(float(t[k]), float(t[k + 1]), float(t[last + 1]), jump, ratio, score))
        return out

    def _drop(self, leaps) -> None:
        """Tira os pulos da conta: um pulo não pode virar também pico, volta e parada."""
        steady = np.ones(len(self.parts), dtype=bool)
        for leap in leaps:
            steady &= (self.at[1:] <= leap.start + MS) | (self.at[:-1] >= leap.end - MS)
        k = np.arange(len(steady))
        if np.any(steady):
            self.parts = np.stack([np.interp(k, k[steady], self.parts[steady, c]) for c in range(3)], axis=-1)

    def since(self, step: int) -> float:
        """Segundos depois de soltar em que o passo `step` (0 = o primeiro) termina."""
        return float(self.at[step + 1]) - self.t0

    def moment(self, step: int) -> float:
        """Instante do quadro gravado que fecha o passo `step`."""
        t = self.take.track.t
        return float(t[min(int(np.searchsorted(t, self.at[step + 1] - MS)), len(t) - 1)])

    def label(self, step: int) -> str:
        return f"voo+{self.take.flight_frame(self.moment(step))}"


# ---------------------------------------------------------------------- alertas

def analyze_spin(take: Take) -> PillarResult:
    out = PillarResult(CATEGORY_SPIN)
    end = take.contact_time if take.landed else float(take.track.t[-1])
    if end - take.track.release_time < 3.0 * take.limits["ref_frame_s"] - MS:
        out.reason = "O objeto pousa em menos de 3 quadros, ou nao sai do lugar: nao da para ver o giro acelerar e desacelerar"
        return out
    f = _Flight(take, out)
    flip = float(abs(np.sum(f.parts[:, 1])))
    top = int(np.argmax(f.rate))
    out.measures.update({
        "spin_total_deg": f.main * float(f.turned[-1]),
        "flip_total_deg": flip,
        "edge_on_s": [float(x) - f.t0 for x in f.turning.edge_on if f.t0 <= x <= end],
        "sway_peak_deg_per_frame": float(np.abs(f.parts[:, 2]).max()),
    })
    _leap(f)
    if np.ptp(f.turned) < MAIN_SPIN_DEG:
        if not out.issues:
            out.reason = f"A carta nao gira: {np.ptp(f.turned):.0f} graus no voo inteiro" + (f" (so vira, {flip:.0f} graus)" if flip >= 90.0 else "")
        return out
    if np.any(f.blind):
        out.notes.append(
            f"Giro: a carta roda {f.widest:.0f} graus de um quadro gravado para o outro. Perto de meia volta nao da para saber para que "
            f"lado ela foi: "
            f"grave com mais quadros por segundo (esta gravacao tem {take.track.fps:.0f})"
        )
    out.measures.update({
        "turns": float(abs(f.turned[-1])) / 360.0,
        "sense": CLOCK[f.main],
        "by_frame_deg": f.main * f.rate,
        "peak_deg_per_frame": f.peak,
        "peak_at_s": f.since(top),
        "early_reverse_deg": f.early[2],
    })
    _sense(f)
    taken = _reversal(f)
    taken |= _stop(f, taken)
    _sudden(f, taken)
    _axis(f, taken)
    _wheel(f)
    return out


def _sense(f: _Flight) -> None:
    """Regra do criador: o sentido do giro vem do gesto; sem gesto lateral claro, vem do slot.

    Para a direita, horário: é como uma roda que rola para lá, e como o jogo faz. O criador ainda não disse isso com
    estas palavras, e a rota pelo lado errado já é alerta de outro pilar: aqui é aviso, sem peso.
    """
    take = f.take
    side = take.side
    f.out.measures["sense_follows_side"] = None if side == 0 else f.main == -side
    if side == 0 or f.main == -side:
        return
    f.out.issues.append(take.issue(
        CATEGORY_SPIN, "sentido_errado", "giro", f.moment(int(np.argmax(f.rate))), f.main * float(f.turned[-1]), 0.0,
        f"O giro vai no sentido {CLOCK[f.main]}, mas o {'gesto puxou para a' if take.pulled else 'slot fica na'} {SIDES[side]}: "
        f"para esse lado ele seria {CLOCK[-side]}. Aviso sem peso na nota",
        cause="O sentido do giro e fixo, ou vem de uma regra diferente da que escolhe o lado da rota",
        change="Use o mesmo sinal para os dois: lado = sinal do gesto na horizontal (ou o lado do slot, se o gesto nao for claro); angulo "
               "= -lado * 360 * voltas",
        score=0.7, unit="graus",
    ))


def _leap(f: _Flight) -> None:
    worst = max(f.leaps, key=lambda leap: leap.score, default=None)
    f.out.measures["jump_deg"] = 0.0 if worst is None else worst.degrees
    if worst is None:
        return
    others = len(f.leaps) - 1
    f.out.issues.append(f.take.issue(
        CATEGORY_SPIN, "giro_pula", "rotacao", worst.seen, worst.ratio, "spin_spike",
        f"A rotacao pula {worst.degrees:.0f} graus em um quadro, no voo+{f.take.flight_frame(worst.seen)}"
        + (", e volta no quadro seguinte" if worst.end > worst.seen + MS else "")
        + f": {worst.ratio:.1f} vezes o ritmo dos quadros vizinhos (limite {f.limits['spin_spike']:g})"
        + (f"; ha mais {others} no voo" if others else ""),
        cause="O slerp trocou de caminho (q e -q sao a mesma rotacao, mas dao caminhos diferentes), ou duas curvas foram emendadas com "
              "angulos diferentes",
        change="Antes do slerp, troque o sinal de um dos quaternions quando o produto escalar der negativo; escolha a rotacao de chegada uma vez so, "
               "ao soltar; e some as voltas por fora do slerp, em torno da normal da carta",
        score=worst.score, jump_deg=worst.degrees,
    ))


def _reversal(f: _Flight) -> np.ndarray:
    """Volta contra o sentido do voo. Devolve os quadros que ela explica."""
    taken = np.zeros(len(f.rate), dtype=bool)
    start, until, back = max(f.reversals, key=lambda r: r[2], default=(0, 0, 0.0))
    f.out.measures["reverse_deg"] = back
    limit = f.limits["spin_reverse_deg"]
    if back <= limit:
        return taken
    taken[max(start - 2, 0): until + 2] = True
    if np.any(f.blind[start:until]):
        return taken                                   # pode ter sido para a frente: fica só a nota
    f.out.measures["reverse_at_s"] = f.since(start)
    f.out.issues.append(f.take.issue(
        CATEGORY_SPIN, "giro_volta", "giro", f.moment(start), back, "spin_reverse_deg",
        f"O giro volta {back:.0f} graus no sentido {CLOCK[-f.main]}, do {f.label(start)} ao {f.label(until - 1)}, contra o sentido "
        f"{CLOCK[f.main]} do voo (limite {limit:g})",
        cause="A curva do angulo passa do valor final e volta (ease do tipo back ou elastic), ou duas curvas de giro somadas puxam para "
              "lados opostos",
        change=f"O angulo so pode crescer: tire o trecho em que ele diminui e chegue aos {abs(f.turned[-1]):.0f} graus sem passar deles",
        t_end=f.moment(until - 1),
    ))
    return taken


def _smooth_peak(f: _Flight) -> tuple[float, int]:
    """Pico que as mesmas voltas teriam em uma curva só, do soltar ao pouso, e em quantos quadros."""
    frames = max(int(round((f.take.contact_time - f.t0) / f.frame)), 1)
    return 1.5 * float(abs(f.turned[-1])) / frames, frames


def _stop(f: _Flight, taken) -> np.ndarray:
    """Parada no meio do voo: o giro quase some entre dois trechos girando de verdade. Devolve os quadros que ela explica."""
    rate, lim, mine = f.rate, f.limits, np.zeros(len(f.rate), dtype=bool)
    best = None
    for k in range(f.first + 1, len(rate) - 1):
        left, right = f.first + int(np.argmax(rate[f.first:k])), k + 1 + int(np.argmax(rate[k + 1:]))
        around = min(rate[left], rate[right]) / f.peak
        if around >= SPUN and rate[k] < min(rate[left], rate[right]) and (best is None or rate[k] < rate[best[0]]):
            best = k, left, right, around
    f.out.measures["slowest_fraction"] = None if best is None else max(float(rate[best[0]]), 0.0) / f.peak
    if best is None or taken[best[0]]:
        return mine
    k, left, right, around = best
    f.out.measures["slowest_at_s"] = f.since(k)
    low, limit = max(float(rate[k]), 0.0) / f.peak, lim["spin_stop_fraction"]
    if low >= limit:
        return mine
    mine[left + 1: right] = True
    peak, _frames = _smooth_peak(f)
    f.out.issues.append(f.take.issue(
        CATEGORY_SPIN, "giro_para", "giro", f.moment(k), low, "spin_stop_fraction",
        f"O giro {'para' if low < 0.02 else 'quase para'} no meio do voo: cai de {rate[left]:.0f} para {max(rate[k], 0.0):.0f} graus por "
        f"quadro no {f.label(k)} "
        f"({100.0 * low:.0f}% do pico; limite {100.0 * limit:g}%) e volta a {rate[right]:.0f} no {f.label(right)}",
        cause="O giro e feito de dois pedacos, cada um acelerando e freando por conta propria",
        change=f"Faca uma curva so, do soltar ao pouso: angulo = {abs(f.turned[-1]):.0f} * u*u*(3-2u), sem chave no meio; o pico cairia "
               f"para {peak:.0f} graus por quadro",
        t_end=f.moment(right), score=min(grade(limit, low), grade(around, SPUN)),
    ))
    return mine


def _sudden(f: _Flight, taken) -> None:
    """O giro acelera e desacelera: ir de quase nada ao ritmo cheio, ou o contrário, em dois quadros é um corte seco."""
    rate = np.where(np.arange(len(f.rate)) < f.first, np.nan, np.where(taken, np.nan, f.rate))
    change = np.nan_to_num(rate[2:] - rate[:-2])
    k = int(np.argmax(np.abs(change)))
    size, fraction = float(abs(change[k])), float(abs(change[k])) / f.peak
    f.out.measures["sudden_fraction"], f.out.measures["sudden_at_s"] = fraction, f.since(k + 2)
    score = min(grade(fraction, SUDDEN), grade(size, f.limits["spin_rate_jump_deg"]))
    if score == 0.0:
        return
    starts = change[k] > 0.0
    f.out.issues.append(f.take.issue(
        CATEGORY_SPIN, "giro_sem_curva", "giro", f.moment(k + 2), fraction, SUDDEN,
        f"O giro {'arranca' if starts else 'freia'} de uma vez: de {f.rate[k]:.0f} para {max(f.rate[k + 2], 0.0):.0f} graus por quadro em "
        f"2 quadros, ate o {f.label(k + 2)} "
        f"({100.0 * fraction:.0f}% do pico; limite {100.0 * SUDDEN:g}%)",
        cause=f"A curva do angulo {'comeca' if starts else 'termina'} com velocidade: anda em linha reta no tempo, ou "
              f"{'desacelera' if starts else 'acelera'} sem o outro lado",
        change=f"De inclinacao zero a curva {'no comeco' if starts else 'no fim'}, como em u*u*(3-2u): para mudar {size:.0f} graus por "
               f"quadro sem corte sao precisos uns 5 quadros",
        t_end=f.moment(k + 2), score=score, unit="fracao do pico",
    ))


def _axis(f: _Flight, taken) -> None:
    """Mudança do eixo da rotação inteira de um quadro para o outro, quando os dois giram de verdade."""
    parts, limit = f.parts, f.limits["axis_change_deg_per_frame"]
    size = norm(parts)
    turn = np.degrees(np.arccos(np.clip(np.sum(parts[1:] * parts[:-1], axis=1) / np.maximum(size[1:] * size[:-1], 1e-9), -1.0, 1.0)))
    judged = (np.minimum(size[1:], size[:-1]) >= f.limits["spin_rate_jump_deg"]) & ~taken[1:] & ~taken[:-1]
    judged[: f.first] = False
    judged &= ~f.blind[1:] & ~f.blind[:-1]
    # Com mais de uma virada, a linha de referência troca no meio do caminho entre elas: ali a conta não vale
    for swap in 0.5 * (f.turning.edge_on[1:] + f.turning.edge_on[:-1]):
        judged &= np.abs(f.at[1:-1] - swap) > 1.5 * f.frame
    turn = np.where(judged, turn, 0.0)
    k = int(np.argmax(turn))
    f.out.measures["axis_change_deg_per_frame"], f.out.measures["axis_change_at_s"] = float(turn[k]), f.since(k + 1)
    near = f.moment(k + 1)
    if turn[k] <= limit or any(i.kind == "giro_sem_curva" and abs(i.metadata["t"] - near) < 2.0 * f.frame for i in f.out.issues):
        return                                         # o corte seco no mesmo quadro já é este acontecimento
    f.out.issues.append(f.take.issue(
        CATEGORY_SPIN, "eixo_pula", "rotacao", near, float(turn[k]), "axis_change_deg_per_frame",
        f"O eixo da rotacao muda {turn[k]:.0f} graus em um quadro, no {f.label(k + 1)} (limite {limit:g}): a carta larga o movimento que "
        f"fazia e comeca outro",
        cause="A virada ou a inclinacao comeca, acaba ou troca de lado de uma vez, em cima do giro",
        change="Faca a virada e a inclinacao entrarem e sairem com velocidade zero, com smoothstep, e deixe-as se sobrepor ao giro por "
               "alguns quadros",
    ))


# ---------------------------------------------------------------------- ilusão da roda

def _wheel(f: _Flight) -> None:
    """O olho liga cada pose à mais parecida da seguinte: girando meia repetição do desenho por quadro, ela parece voltar."""
    lim, frames = f.limits, np.arange(len(f.turned)) * f.frame
    half = 180.0 / lim["spin_symmetry"]
    own = int(round(1.0 / f.frame))
    table = {}
    for fps in sorted({*RATES, own}):
        at = np.arange(int(frames[-1] * fps + MS) + 1) / fps
        steps = np.abs(np.diff(np.interp(at, frames, f.turned)))
        k = int(np.argmax(steps))
        step = float(steps[k])
        seen = (step + half) % (2.0 * half) - half
        looks = "certo" if step <= lim["alias_fraction"] * half else "duvidoso" if step < half else "parado" if abs(seen) < 0.2 * half else "ao contrario" if seen < 0.0 else "mais devagar"
        table[str(fps)] = {"step_deg": step, "fraction": step / half, "seen_deg": seen, "looks": looks, "at_s": float(at[k + 1])}
    f.out.measures["wheel"] = table
    wrong = [fps for fps, row in table.items() if row["looks"] != "certo"]
    if not wrong:
        return
    # Pesa a taxa do jogo; as outras são aviso
    fps = str(own) if str(own) in wrong else wrong[0]
    row = table[fps]
    step, seen, t = row["step_deg"], row["seen_deg"], f.t0 + row["at_s"]
    eye = (f"pode ver a carta {'voltar' if seen < 0.0 else 'andar so'} {abs(seen):.0f}" if step >= half
           else f"mal distingue isso de voltar {2.0 * half - step:.0f}")
    peak, count = _smooth_peak(f)
    room = lim["alias_fraction"] * half
    fits = room * count / 1.5 / 360.0
    others = [f"{o} ({table[o]['step_deg']:.0f} graus por quadro)" for o in wrong if o != fps]
    f.out.issues.append(f.take.issue(
        CATEGORY_SPIN, "ilusao_da_roda", "giro", t, row["fraction"], "alias_fraction",
        f"A {fps} FPS o giro anda {step:.0f} graus em um quadro, no voo+{f.take.flight_frame(t)}, e o olho {eye}: "
        f"o desenho se repete a cada {2.0 * half:g} graus (limite {room:.0f})"
        + (f"; o mesmo a {', '.join(others)} FPS" if others else "") + ("" if fps == str(own) else f". A {own} FPS le-se certo: aviso sem "
                                                                                                   f"peso na nota"),
        cause="Quase todo o giro cabe em poucos quadros" if peak <= room and fps == str(own) else "Sao voltas demais para o tempo do voo "
                                                                                                  "nessa taxa de quadros",
        change=(f"Espalhe o giro pelo voo inteiro: as mesmas {abs(f.turned[-1]) / 360.0:.1f} voltas em u*u*(3-2u) teriam pico de "
                f"{peak:.0f} graus por quadro a {own} FPS"
                if peak <= room and fps == str(own) else
                f"Em {count} quadros a {own} FPS cabem ate {fits * int(fps) / own:.1f} voltas a {fps} FPS sem essa ilusao; ou de a carta "
                f"um lado com desenho que nao se repete, ou um rastro nas quinas"),
        score=None if fps == str(own) else min(0.7, 0.5 * grade(row["fraction"], lim["alias_fraction"])),
    ))
