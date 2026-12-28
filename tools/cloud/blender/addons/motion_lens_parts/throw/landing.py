"""Pouso: a carta acelera até o contato, assenta sem escorregar nem girar e termina na pose exata do slot.

O contato é lido na altura sobre a mesa, e não na distância até o slot: a carta que escorrega já encostou. O último passo
antes dele quase sempre é cortado pela mesa no meio do quadro e mede menos do que ela andava: a velocidade de chegada é a
do último quadro inteiro no ar. O achatamento do impacto é desejado e nunca é defeito.
"""
from __future__ import annotations

import numpy as np

from ..models import CATEGORY_CONTACTS_WEIGHT
from .contact import TOUCH, Touch, find_touch, object_width, slot_normal
from .limits import grade
from .mathx import angle_between_quats, norm, quat_from_matrix, split_card, split_polar
from .result import MS, PillarResult, Take
from .track import MotionTrack


ARRIVE = 0.50                 # velocidade no contato em relação à maior dos últimos ARRIVE_S: abaixo disso ela pousa freando
ARRIVE_S = 0.10
HOVER_S = 0.08                # quanto tempo o centro da carta pode ficar quase parado no alto enquanto ela gira
STILL = 0.10                  # abaixo desta fração já é parada completa: menos que isso não piora a nota, e gravação lenta nem mostra
SETTLE_TURN_DEG = 3.0         # giro depois de encostar que já se nota


# ---------------------------------------------------------------------- velocidade no ar

def _points(track: MotionTrack) -> np.ndarray:
    """Quinas da carta (ou o contorno do objeto) em cada amostra, na tela ou, sem câmera, no mundo."""
    if track.outline is not None:
        local = np.asarray(track.outline, dtype=np.float64)
    else:
        local = 0.5 * np.array([[x * track.size_m[0], y * track.size_m[1], 0.0] for x in (-1.0, 1.0) for y in (-1.0, 1.0)])
    local = np.repeat(local[None], len(track), axis=0)
    if track.corpo is not None:
        local[:, :, :2] *= np.asarray(track.corpo, dtype=np.float64)[:, None, :]
    world = np.einsum("nij,nkj->nki", track.base, local) + track.pos[:, None]
    return world if track.camera is None else track.camera.project(world)[0]


class _Fall:
    """Ritmo por quadro de 1/60 s, do instante de soltar ao último quadro inteiro antes do contato."""

    def __init__(self, take: Take, touch: Touch) -> None:
        self.take, tr = take, take.track
        self.t0, self.frame = tr.release_time, take.limits["ref_frame_s"]
        # Gravação lenta: em linha reta entre as amostras, para a curva não inventar uma freada que ninguém gravou
        fine = tr if tr.fps < 0.99 / self.frame and tr.dense is None else take.fine
        part = fine.t >= self.t0 - MS
        self.on_screen = tr.px is not None
        self.unit = "px/s" if self.on_screen else "m/s"
        center = np.asarray(fine.px if self.on_screen else fine.pos)[part]
        points = _points(fine)[part]
        self.at = self.t0 + self.frame * np.arange(int((touch.time - self.t0 + MS) / self.frame) + 1)
        self.center = self._per_frame(fine.t[part], norm(np.diff(center, axis=0)))
        # Ritmo da carta inteira: quanto as quinas andam, por translação, giro ou virada. É isso que o olho vê parar
        self.whole = self._per_frame(fine.t[part], np.sqrt(np.mean(np.sum(np.diff(points, axis=0) ** 2, axis=2), axis=1)))

    def _per_frame(self, t, steps) -> np.ndarray:
        return np.diff(np.interp(self.at, t, np.concatenate(([0.0], np.cumsum(steps))))) / self.frame

    def slowest(self, pace) -> tuple[float, int, float]:
        """Pior freada entre dois trechos mais rápidos: fração do ritmo em volta, quadro do voo (0 = o primeiro) e esse ritmo."""
        first = int((self.take.limits["handoff_direction_window_s"] + MS) / self.frame)      # antes disso é da passagem
        best = (np.inf, 0, 0.0)
        for k in range(first, len(pace) - 1):
            around = min(float(pace.mean()), float(pace[:k].max()), float(pace[k + 1:].max()))
            if pace[k] < best[0] * around:
                best = (float(pace[k]) / around, k, around)
        return best

    def moment(self, step: int) -> float:
        t = self.take.track.t
        return float(t[min(int(np.searchsorted(t, self.at[step + 1] - MS)), len(t) - 1)])

    def label(self, step: int) -> str:
        return f"voo+{self.take.flight_frame(self.moment(step))}"


# ---------------------------------------------------------------------- alertas

def analyze_landing(take: Take) -> PillarResult:
    tr = take.track
    out = PillarResult(CATEGORY_CONTACTS_WEIGHT)
    touch = find_touch(tr)
    if not touch.landed:
        speed = float(norm(tr.pos[-1] - tr.pos[-2])) / float(tr.t[-1] - tr.t[-2])
        out.reason = f"A gravacao acaba antes do pouso: no ultimo quadro a carta ainda anda a {speed:.1f} m/s" + (
            "" if tr.end_pos is None else f", a {float(norm(tr.pos[-1] - tr.end_pos)):.2f} m do slot")
        return out
    if float(norm(tr.pos[max(tr.cut - 1, 0):] - tr.pos[-1]).max()) <= TOUCH * object_width(tr):
        out.reason = "O objeto nao sai do lugar: nao ha pouso para medir"
        return out
    out.measures.update({"contact_s": touch.time - tr.release_time, "contact_flight_frame": take.flight_frame(tr.t[touch.index])})
    _arrival(take, touch, out)
    _settle(take, touch, out)
    _final_pose(take, out)
    return out


def _arrival(take: Take, touch: Touch, out: PillarResult) -> None:
    fall, lim, m = _Fall(take, touch), take.limits, out.measures
    if len(fall.center) < 3:
        out.notes.append("Pouso: o voo tem menos de 3 quadros antes do contato, e a velocidade de chegada nao foi medida")
        return
    unit_name, digits = fall.unit, ".0f" if fall.on_screen else ".1f"
    # O maior dos dois últimos quadros inteiros: em gravação lenta o último ainda cai no passo que a mesa cortou
    speed, last = float(fall.center[-2:].max()), len(fall.center) - 1
    top = max(0, last - int(round(ARRIVE_S / fall.frame)))
    top += int(np.argmax(fall.center[top:]))
    peak = float(fall.center[top])
    fraction, k, around = fall.slowest(fall.whole)
    m.update({
        "contact_speed": speed,
        "contact_speed_unit": unit_name,
        "contact_speed_m_s": float(norm(_last_step(take.track, touch.index))),
        "approach_peak_speed": peak,
        "contact_over_approach_peak": speed / max(peak, 1e-9),
        "contact_over_mean": speed / max(float(fall.center.mean()), 1e-9),
        "slowest_fraction": min(fraction, 1.0),
        "slowest_at_s": float(fall.at[k + 1]) - fall.t0,
    })
    limit = lim["dive_stall_fraction"]
    stalled = fraction < limit
    if stalled:
        out.issues.append(take.issue(
            CATEGORY_CONTACTS_WEIGHT, "para_no_ar", "velocidade", fall.moment(k), fraction, "dive_stall_fraction",
            f"A carta {'para' if fraction < STILL else 'quase para'} no ar, no {fall.label(k)}: {fall.whole[k]:{digits}} {unit_name}, "
            f"{100.0 * fraction:.0f}% do ritmo em volta "
            f"({around:{digits}}; limite {100.0 * limit:g}%)",
            cause="O voo e a queda sao duas animacoes emendadas: a primeira chega freando, ou a segunda parte do zero",
            change=f"No encontro das duas a velocidade tem de ser a mesma: termine o voo e comece a queda a cerca de {around:{digits}} {unit_name}. "
                   "Uma queda em t*t parte do zero; se o voo ja vem correndo, use a queda em linha reta ou uma curva so ate a mesa",
            score=grade(limit, max(fraction, STILL)),
        ))
    _hover(fall, out, limit, stalled)
    if speed < ARRIVE * peak:
        out.issues.append(take.issue(
            CATEGORY_CONTACTS_WEIGHT, "chega_freando", "velocidade", float(take.track.t[touch.index]), speed / peak, ARRIVE,
            f"A carta freia antes de encostar: de {peak:{digits}} {unit_name} no {fall.label(top)} para {speed:{digits}} no contato, "
            f"{100.0 * speed / peak:.0f}% "
            f"(limite {100.0 * ARRIVE:g}% da maior velocidade dos ultimos {ARRIVE_S * 1000.0:.0f} ms)",
            cause="A curva de tempo desacelera no fim (ease-out), ou a queda final e mais lenta que o voo que a entrega",
            change=f"O ultimo trecho precisa terminar com velocidade, a pelo menos {ARRIVE * peak:{digits}} {unit_name}: troque o "
                   f"ease-out do mergulho por ease-in, "
                   "ou aumente a velocidade da queda",
            score=grade(ARRIVE * peak, max(speed, STILL * peak)), unit="fracao do pico",
        ))


def _hover(fall: _Fall, out: PillarResult, limit: float, stalled: bool) -> None:
    """O centro quase não sai do lugar, mas a carta segue girando: por pouco tempo, no alto da rota, é a pausa natural."""
    fraction, k, around = fall.slowest(fall.center)
    slow, wide = limit * around, fall.center
    left = right = float(k)
    if fraction < limit:
        i = max(j for j in range(k) if wide[j] >= slow)
        left = i + (wide[i] - slow) / (wide[i] - wide[i + 1])
        i = min(j for j in range(k + 1, len(wide)) if wide[j] >= slow)
        right = i - (wide[i] - slow) / (wide[i] - wide[i - 1])
    lasts = (right - left) * fall.frame
    out.measures.update({"hover_fraction": fraction, "hover_at_s": float(fall.at[k + 1]) - fall.t0, "hover_s": lasts})
    if fraction >= limit or stalled:
        return
    digits = ".0f" if fall.on_screen else ".1f"
    out.issues.append(fall.take.issue(
        CATEGORY_CONTACTS_WEIGHT, "paira_no_ar", "velocidade", fall.moment(k), lasts, HOVER_S,
        f"O centro da carta quase nao sai do lugar no {fall.label(k)}: {wide[k]:{digits}} {fall.unit}, {100.0 * fraction:.0f}% do ritmo "
        f"em volta, por {lasts * 1000.0:.0f} ms "
        f"(limite {HOVER_S * 1000.0:.0f}). Ela continua girando"
        + ("" if lasts > HOVER_S else ", e por tao pouco tempo isso se le como a virada da rota: aviso sem peso na nota"),
        cause="A rota vira de direcao quase no mesmo lugar: sobe, freia e desce, como uma bola jogada para cima",
        change=f"Se a pausa nao for desejada, abra a curva no alto: o centro precisa passar por ali a pelo menos {slow:{digits}} {fall.unit}",
        score=grade(lasts, HOVER_S) or 0.5, unit="s", t_end=fall.moment(min(int(np.ceil(right)), len(wide) - 1)),
    ))


def _last_step(track: MotionTrack, index: int) -> np.ndarray:
    """Velocidade do último passo gravado inteiro no ar, em m/s."""
    k = max(index - 1, 1)
    return (track.pos[k] - track.pos[k - 1]) / (track.t[k] - track.t[k - 1])


def _settle(take: Take, touch: Touch, out: PillarResult) -> None:
    """Depois do contato só o corpo achata: lugar e rotação já são os finais."""
    tr, m, k = take.track, out.measures, touch.index
    normal = slot_normal(tr)
    left = tr.pos[k:] - tr.pos[-1]
    slide = norm(left - (left @ normal)[:, None] * normal)
    turn = np.array([float(angle_between_quats(q, tr.quats[-1])) for q in tr.quats[k:]])
    slip, limit = float(slide.max()), take.limits["contact_slip_m"]
    m.update({"slip_m": slip, "turn_after_contact_deg": float(turn.max()), "squash_peak": float(tr.stretch[k:, 0].max())})

    def lasts(values, small: float) -> float:
        return float(tr.t[k + int(np.nonzero(values > small)[0][-1]) + 1] - touch.time) if np.any(values > small) else 0.0

    if slip > limit:
        seconds = lasts(slide, 0.1 * limit)
        out.issues.append(take.issue(
            CATEGORY_CONTACTS_WEIGHT, "escorrega", "pouso", float(tr.t[k]), slip, "contact_slip_m",
            f"A carta escorrega {100.0 * slip:.1f} cm depois de encostar, por {1000.0 * seconds:.0f} ms (limite {100.0 * limit:g} cm)",
            cause="A altura chega ao slot antes do lugar: x e y ainda estao a caminho quando a carta ja encostou",
            change="Faca o lugar e a altura chegarem no mesmo instante, ou trave o lugar no contato. O peso do pouso vem do achatamento, "
                   "nao do deslize",
            t_end=touch.time + seconds,
        ))
    if turn.max() > SETTLE_TURN_DEG:
        seconds = lasts(turn, 0.1 * SETTLE_TURN_DEG)
        out.issues.append(take.issue(
            CATEGORY_CONTACTS_WEIGHT, "gira_no_slot", "giro", float(tr.t[k]), float(turn.max()), SETTLE_TURN_DEG,
            f"A carta ainda gira {turn.max():.0f} graus depois de encostar, por {1000.0 * seconds:.0f} ms (limite {SETTLE_TURN_DEG:g})",
            cause="O giro dura mais que o voo: a rotacao final so chega depois do contato",
            change=f"Termine a rotacao junto com o voo: ela precisa acabar {1000.0 * seconds:.0f} ms mais cedo",
            t_end=touch.time + seconds, unit="graus",
        ))


def pose_error(track: MotionTrack, pos, base) -> tuple[float, float, float, float]:
    """Quanto a última pose da gravação erra esta: metros, graus, metros de borda fora do lugar e razão entre os tamanhos.

    Tamanho e esticão da matriz viram uma medida só, a da borda. O achatamento do impacto (`corpo`) pode ainda estar
    voltando quando a gravação acaba, e não entra.
    """
    split = split_polar if track.stretch_mode == "volume" else split_card
    rot, size, shape = split(np.stack((track.base[-1], np.asarray(base, dtype=np.float64))))
    quats = quat_from_matrix(rot)
    corner = 0.5 * np.array(track.size_m)
    off = size[0] * shape[0] - size[1] * shape[1]
    edge = max(float(norm(off @ (corner * np.array([1.0, side])))) for side in (1.0, -1.0))
    return float(norm(track.pos[-1] - np.asarray(pos, dtype=np.float64))), float(angle_between_quats(quats[0],
                                                                                                     quats[1])), edge, float(size[0] / size[1])


def _final_pose(take: Take, out: PillarResult) -> None:
    tr, m, lim = take.track, out.measures, take.limits
    end = float(tr.t[-1])
    m["final_position_error_m"] = m["final_rotation_error_deg"] = m["final_edge_error_m"] = m["final_size_ratio"] = None
    if tr.end_pos is None or tr.end_base is None:
        out.notes.append("Pose final nao conferida: a gravacao nao declara a pose do slot, e comparar com o ultimo quadro dela nao prova nada")
    if tr.end_pos is not None:
        away = tr.pos[-1] - np.asarray(tr.end_pos, dtype=np.float64)
        error, limit = float(norm(away)), lim["final_position_m"]
        m["final_position_error_m"] = error
        if error > limit:
            out.issues.append(take.issue(
                CATEGORY_CONTACTS_WEIGHT, "pose_final_errada", "posicao", end, error, "final_position_m",
                f"A carta termina a {1000.0 * error:.1f} mm do slot (limite {1000.0 * limit:g} mm)",
                cause="A ultima chave nao e a pose do slot, ou a curva passa dela e nao volta",
                change=f"Some ({', '.join(f'{0.0 - v:+.4f}' for v in np.round(away, 4))}) m ao fim (Z para cima), ou ponha a pose do slot "
                       f"direto na carta quando ela encostar",
            ))
    if tr.end_base is not None:
        _final_shape(take, out, end)


def _final_shape(take: Take, out: PillarResult, end: float) -> None:
    tr, m, lim = take.track, out.measures, take.limits
    _away, turn, edge, ratio = pose_error(tr, tr.goal_pos, tr.end_base)
    limit = lim["final_rotation_deg"]
    m.update({"final_rotation_error_deg": turn, "final_edge_error_m": edge, "final_size_ratio": ratio})
    if turn > limit:
        out.issues.append(take.issue(
            CATEGORY_CONTACTS_WEIGHT, "pose_final_errada", "rotacao", end, turn, "final_rotation_deg",
            f"A carta termina {turn:.{2 if turn < 1.0 else 1}f} graus fora da rotacao do slot (limite {limit:g})",
            cause="O angulo final do giro ou da virada nao e um numero inteiro de voltas mais a pose do slot",
            change="Faca as curvas terminarem na rotacao do slot, e nao em um angulo digitado; no contato, ponha a rotacao exata",
        ))
    if edge > lim["final_position_m"]:
        out.issues.append(take.issue(
            CATEGORY_CONTACTS_WEIGHT, "pose_final_errada", "tamanho", end, edge, "final_position_m",
            f"A carta termina com {ratio:.3f} vez o tamanho do slot: a borda fica {1000.0 * edge:.1f} mm fora do lugar (limite "
            f"{1000.0 * lim['final_position_m']:g} mm)",
            cause="A curva de tamanho ou de esticao nao volta ao valor do slot",
            change="Termine o tamanho no do slot e o esticao em 1 antes do contato",
        ))
