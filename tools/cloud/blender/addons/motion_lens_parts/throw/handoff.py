"""Continuidade do gesto: o que muda no instante de soltar, canal por canal.

O arraste e o voo são UM movimento. Cada canal (lugar, rumo, velocidade, aceleração, rotação, giro, tamanho, esticão e
curvatura) é lido dos dois lados do instante de soltar, em janelas em segundos, e vira no máximo um alerta. O pulo, que
acontece de um quadro para o outro, é separado do ritmo antes de julgar o resto: sem isso um pulo de lugar viraria
também "direção errada" e "velocidade errada".
"""
from __future__ import annotations

import math

import numpy as np

from ..models import CATEGORY_HANDOFF
from .limits import grade
from .mathx import angle_deg, interp_quats, mean_normals, nearest_on_segment, norm, quat_exp, quat_mul, quat_to_matrix, rotation_steps, unit, whole_steps
from .result import MS, PillarResult, Take, as_reflex
from .screen import NOTICE, OBJECT_PX
from .spin import BLIND_DEG, CLOCK, MAIN_SPIN_DEG, PLANE_S, main_axis
from .track import TINY


SUB = 8                       # poses por quadro ao ler a rotação: até quatro voltas por quadro sem trocar de lado
FINGER_S = 0.30               # fim do arraste em que o atraso do dedo é medido
FINGER_LATE = 0.50            # maior atraso procurado
FINGER_PACE = 150.0           # px/s: quanto o ritmo do dedo precisa variar nesse trecho para o atraso aparecer


def _angle(a, b) -> float:
    return float(np.degrees(np.arccos(np.clip(unit(a) @ unit(b), -1.0, 1.0))))


def _curve(t, y, at) -> np.ndarray:
    """Cúbica pelas 4 amostras em volta de cada instante.

    A 30 FPS o primeiro quadro do voo cai no meio de duas amostras, e a parábola que `mathx.interp` usa na ponta erra
    5% ali: a nota dependeria da taxa. Esta erra metade disso, e é exata quando o instante é uma amostra.
    """
    m = min(4, len(t))
    first = np.clip(np.searchsorted(t, at, side="right") - m // 2, 0, len(t) - m)
    idx = first[:, None] + np.arange(m)
    near, itself = t[idx], np.eye(m)
    apart = near[:, :, None] - near[:, None, :] + itself
    weight = np.prod(np.where(itself > 0.0, 1.0, (at[:, None] - near)[:, None, :] / apart), axis=2)
    return np.einsum("qm,qmk->qk", weight, y[idx])


def _between(times) -> np.ndarray:
    """Os mesmos instantes, com `SUB` passos entre cada dois."""
    return np.interp(np.arange((len(times) - 1) * SUB + 1) / SUB, np.arange(len(times)), times)


def _leap(rates, t) -> np.ndarray:
    """Pulo ao soltar: o que sobra do primeiro passo do voo depois de descontar todo ritmo que o explique.

    `rates` são os ritmos do último passo da mão e dos três primeiros do voo; `t`, os cinco instantes entre eles. O passo
    está explicado se fica entre o ritmo da mão e o do voo, ou no prolongamento do ritmo do voo para trás. Velocidade
    nova, aceleração e curva somem na conta; um pulo aparece com o mesmo tamanho em qualquer taxa de quadros. Sobra
    menor que a mudança natural entre os passos seguintes é dúvida da medida, não pulo: só acontece a 30 FPS.
    """
    hand, first, second, third = rates
    mid = 0.5 * (t[1:] + t[:-1])
    back = second + (second - third) * (mid[2] - mid[1]) / (mid[3] - mid[2])
    left = min((first - nearest_on_segment(first, a, b) for a, b in ((hand, second), (second, back))), key=norm)
    doubt = max(0.5 * norm(second - first), 0.25 * norm(third - second))
    return left * (t[2] - t[1]) if norm(left) > doubt else np.zeros_like(left)


def _shown(value: float, limit: float, digits: int = 0) -> str:
    """O número com as casas que bastam para ele não aparecer igual ao limite que estourou."""
    while digits < 4 and round(value, digits) == round(limit, digits):
        digits += 1
    return f"{value:.{digits}f}"


class _Release:
    """A gravação em volta do instante de soltar, na régua dos quadros de 1/60 s."""

    def __init__(self, take: Take, out: PillarResult) -> None:
        tr = take.track
        self.take, self.limits, self.out = take, take.limits, out
        self.i, self.t, self.t0 = tr.cut - 1, tr.t, tr.release_time
        self.frame = self.limits["ref_frame_s"]
        self.window = self.limits["handoff_direction_window_s"]
        self.n = self.frames(self.window)
        # Um quadro além da passagem: quem julga o último precisa ver o seguinte
        self.fly_t = self.t0 + self.frame * np.arange(self.n + 2)
        self.hand_t = self.hand_times(self.n)
        # Sem tela, mede no mundo: a régua é a largura do próprio objeto
        size = tr.size / tr.size[self.i]
        self.on_screen = tr.px is not None
        self.place = np.asarray(tr.px) if self.on_screen else tr.pos * OBJECT_PX / (tr.size[self.i] * tr.size_m[0])
        self.widths = OBJECT_PX * size if tr.width_px is None else tr.width_px
        self.width = float(self.widths[self.i])
        # Nos textos, o que foi medido no mundo sai em metros: um pixel que ninguém viu só confunde
        self.metre = float(tr.size[self.i]) * tr.size_m[0] / OBJECT_PX
        self.unit = "px" if self.on_screen else "m"
        # Passo gravado maior que o quadro de referência: o primeiro quadro do voo é estimado, não lido
        self.coarse = float(self.t[self.i + 1] - self.t[self.i]) > self.frame * 1.05 if self.i + 1 < len(self.t) else False
        self.sparse = float(np.max(np.diff(self.t[self.i:self.i + 4]), initial=0.0)) > 1.0 / 30.0 + MS

    def say(self, value, sign: str = "") -> str:
        """Um comprimento, uma velocidade ou um vetor da rota, na unidade em que foi medido (`unit`)."""
        form = f"{sign}.0f" if self.on_screen else f"{sign}.2f"
        return ", ".join(f"{v if self.on_screen else v * self.metre:{form}}" for v in np.atleast_1d(value))

    def frames(self, seconds: float) -> int:
        """Quantos quadros de referência inteiros cabem em `seconds`."""
        return int((seconds + MS) / self.frame)

    def hand_times(self, n: int) -> np.ndarray:
        """Os últimos `n` quadros do arraste, ou os que a gravação tiver."""
        return self.t0 - self.frame * np.arange(min(n, self.frames(self.t0 - self.t[0])), -1, -1)

    def moment(self, step: int) -> float:
        """Instante do quadro gravado que fecha o passo `step` do voo (0 = o primeiro)."""
        at = self.t0 + self.frame * (step + 1)
        return float(self.t[min(int(np.searchsorted(self.t, at - MS)), len(self.t) - 1)])

    def label(self, step: int) -> str:
        return f"voo+{self.take.flight_frame(self.moment(step))}"

    def leap(self, steps) -> np.ndarray:
        """Pulo ao soltar, dada a mudança do valor a cada passo gravado."""
        near = slice(self.i - 1, self.i + 3)
        return _leap(steps[near] / np.diff(self.t)[near, None], self.t[self.i - 1:self.i + 4])

    def around(self, values, smooth: bool = False) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        """Pulo ao soltar, passos por quadro na mão e passos por quadro do voo já sem o pulo.

        Tirado o pulo, a curva do voo pode começar no último passo da mão, o que acerta mais entre amostras a 30 FPS. Só não
        pode quando a mão e o voo talvez tenham ritmos diferentes, que é o que se quer medir: aí o voo é lido sozinho.
        """
        i = self.i
        jump = self.leap(np.diff(values, axis=0))
        hand = np.diff(_curve(self.t[: i + 1], values[: i + 1], self.hand_t), axis=0)
        return jump, hand, self.fly_steps(values, jump, i - 1 if smooth or np.any(jump) else i)

    def fly_steps(self, values, jump, start: int) -> np.ndarray:
        """Passos por quadro do voo sem o pulo, com a curva começando na amostra `start`."""
        stop = len(self.t) if start == self.i else int(np.searchsorted(self.t, self.fly_t[-1] - MS)) + 1
        fly = np.array(values[start:stop], dtype=np.float64)
        fly[self.i + 1 - start:] -= jump
        return np.diff(_curve(self.t[start:stop], fly, self.fly_t), axis=0)

    def warn(self, kind: str, channel: str, step: int, measured: float, limit: str | float, text: str, cause: str, change: str, **extra) -> None:
        # O limite de rumo e o de ritmo são do que o jogador vê. No mundo entra a profundidade, que a tela quase não mostra
        if not self.on_screen and kind in ("quebra_de_direcao", "velocidade_solta_do_gesto", "tranco_de_aceleracao"):
            extra["score"], text = NOTICE, f"{text}. Medido no mundo, sem camera: nao pesa na nota"
        self.out.issues.append(self.take.issue(
            CATEGORY_HANDOFF, kind, channel, self.moment(step), measured, limit, text, cause=cause, change=change, **extra,
        ))


def analyze_handoff(take: Take) -> PillarResult:
    tr = take.track
    if not tr.has_gesture:
        return PillarResult(CATEGORY_HANDOFF, reason="A gravacao nao traz o arraste: nao ha passagem para comparar")
    out = PillarResult(CATEGORY_HANDOFF)
    r = _Release(take, out)
    if len(r.hand_t) < 2:
        return PillarResult(CATEGORY_HANDOFF, reason="O arraste gravado dura menos de um quadro: nao da para saber o ritmo da mao")
    if len(tr) - tr.cut < 3 or r.t[-1] < r.fly_t[-1] - MS:
        return PillarResult(CATEGORY_HANDOFF, reason=f"O voo gravado acaba antes dos {r.window * 1000:.0f} ms da passagem")
    if r.coarse:
        out.notes.append(f"Gravado a {tr.fps:.0f} FPS: entre dois quadros a passagem e estimada, e um tranco mais curto que "
                         f"{1000.0 / tr.fps:.0f} ms pode sumir ou "
                         "parecer outro. Para julgar a passagem, grave a 60 FPS")
    if tr.camera is None:
        out.notes.append(
            "Passagem sem camera: " + ("o tamanho e o do mundo, nao o que se ve" if r.on_screen
                                       else f"medida no mundo, contando 1 largura do objeto como {OBJECT_PX:.0f} px")
        )
    _path(r)
    _rotation(r)
    _shape(r)
    _finger(r)
    return out


# ---------------------------------------------------------------------- lugar, rumo, velocidade e aceleração

def _path(r: _Release) -> None:
    lim, m, n = r.limits, r.out.measures, r.n
    jump, hand, fly = r.around(r.place)
    raw = r.fly_steps(r.place, 0.0, r.i)
    # Velocidade do gesto: reta ajustada à janela, para um quadro ruim não mandar. Mas a mão pode mudar de ritmo no fim
    # (parar, virar): vale qualquer um entre essa média e o último quadro
    held = np.concatenate((np.zeros_like(hand[:1]), np.cumsum(hand, axis=0)))
    center = r.hand_t - r.hand_t.mean()
    gesture, last = center @ held / (center @ center), hand[-1] / r.frame
    ref = nearest_on_segment(raw[0] / r.frame, gesture, last)
    slow = lim["rest_speed_px_s"]
    resting = float(norm(nearest_on_segment(np.zeros_like(last), gesture, last))) < slow
    if resting and min(norm(gesture), norm(last)) >= slow:
        r.out.notes.append("A mao vira de rumo no ultimo quadro do arraste: nao ha uma direcao so a cobrar, e o voo foi medido como o de "
                           "uma carta parada")
    recoil, turns_back = 0.0, 0
    if not resting:
        along = np.concatenate(([0.0], np.cumsum(raw[:n] @ unit(ref)))) / r.width
        drop = np.maximum.accumulate(along) - along
        recoil, turns_back = float(drop.max()), int(np.argmax(along[: int(np.argmax(drop)) + 1]))
        if r.coarse:
            # Entre duas amostras a curva passa do ponto e volta: recuo que nenhuma amostra mostra não está provado
            seen = np.concatenate(([0.0], (r.place[r.i + 1:][r.t[r.i + 1:] <= r.fly_t[n] + MS] - r.place[r.i]) @ unit(ref))) / r.width
            recoil = min(recoil, float((np.maximum.accumulate(seen) - seen).max()))
    if recoil > lim["recoil_widths"]:
        jump, fly = np.zeros_like(jump), raw           # é o recuo que explica o primeiro passo
    leap = float(norm(jump))
    m.update({
        "at_rest": resting,
        "gesture_speed_px_s": float(norm(gesture)),
        "reference_speed_px_s": None if resting else float(norm(ref)),
        "reference_direction_deg": float(angle_deg(ref)) if r.on_screen and not resting else None,
        "gesture_direction_deg": float(angle_deg(gesture)) if r.on_screen and not resting else None,
        "hand_last_speed_px_s": float(norm(last)),
        "first_frame_direction_deg": float(angle_deg(raw[0])) if r.on_screen else None,
        "position_jump_px": leap,
        "position_jump_widths": leap / r.width,
        "position_jump_m": float(norm(r.leap(np.diff(r.take.track.pos, axis=0)))),
        "recoil_px": recoil * r.width,
        "recoil_widths": recoil,
        "speed_by_frame_px_s": norm(fly[:n]) / r.frame,
    })
    limit = lim["position_jump_widths"]
    if leap / r.width > limit:
        r.warn(
            "pulo_de_posicao", "posicao", 0, leap / r.width, "position_jump_widths",
            f"A carta pula {r.say(leap)} {r.unit} ({_shown(leap / r.width, limit, 2)} largura) ao soltar, no {r.label(0)} (limite {limit:g})",
            "O voo comeca de um ponto calculado, e nao de onde a carta estava na mao",
            f"Comece a rota no ultimo ponto do arraste, ({r.say(r.place[r.i])}) {r.unit}: hoje ela comeca ({r.say(jump, '+')}) {r.unit} ao lado",
        )
    elif resting:
        fly = raw                                      # pulo pequeno demais para um alerta é parte do arranque: os dois são o mesmo primeiro passo
    first = float(norm(fly[0])) / r.frame
    if r.coarse:
        # O ritmo do primeiro passo gravado é certo, só que é a média de mais de um quadro; a curva adivinha dentro dele.
        # Vale o dos dois que ficar mais perto do gesto: não se acusa o que a gravação não mostra
        whole = float(norm(r.place[r.i + 1] - (0.0 if fly is raw else jump) - r.place[r.i]) / (r.t[r.i + 1] - r.t[r.i]))
        first = min(first, whole, key=lambda pace: pace if resting else abs(math.log(max(pace, 1e-6) / float(norm(ref)))))
    before = len(r.out.issues)
    turned = _heading(r, ref, fly, resting, recoil, turns_back)
    paced = _speed(r, ref, fly[:n], first, resting, recoil)
    if turned is not None and paced == 0 and (m["speed_ratio"] < 0.5 or m["speed_ratio"] < 1.0
                                              and m["direction_by_frame_deg"][0] > lim["handoff_direction_deg"]):
        # Frear e virar no mesmo quadro, ou quase parar para virar, é uma mudança só da velocidade: pesa a maior das leituras
        less, more = sorted(range(before, before + 2), key=lambda k: r.out.issues[k].score)
        r.out.issues[less] = as_reflex(r.out.issues[less], r.out.issues[more].kind)
    _acceleration(r, hand, fly[:n], max((-1 if turned is None else turned, -1 if paced is None else paced)))


def _heading(r: _Release, ref, fly, resting: bool, recoil: float, turns_back: int) -> int | None:
    """Devolve o passo do alerta, se houve um. `turns_back`: quantos quadros o voo ainda seguiu o gesto antes de recuar."""
    lim, m, n = r.limits, r.out.measures, r.n
    m["direction_change_deg"] = m["direction_by_frame_deg"] = m["direction_change_at_end_deg"] = None
    if resting:
        return None
    # Passo pequeno demais não tem rumo
    turns = [_angle(s, ref) if norm(s) / r.frame >= lim["rest_speed_px_s"] else 0.0 for s in fly[:n]]
    if r.sparse:
        # Com menos de 30 quadros por segundo a curva entre duas amostras é palpite: o rumo não muda mais do que o passo gravado mostra
        t, chords = r.t[r.i:], np.diff(r.place[r.i:], axis=0)
        ends = np.clip(np.searchsorted(t, r.fly_t[1:n + 1] - MS), 1, len(chords))
        begins = np.clip(np.searchsorted(t, r.fly_t[:n] + MS), 1, len(chords))
        turns = [min(turn, max(_angle(chords[k - 1], ref) for k in range(a, b + 1))) for turn, a, b in zip(turns, begins, ends)]
    worst = int(np.argmax(turns))
    turn, limit, ms = turns[worst], lim["handoff_direction_deg"], r.window * 1000.0
    m["direction_change_deg"], m["direction_by_frame_deg"] = turn, turns
    m["direction_change_at_end_deg"] = _angle(fly[n - 1] + fly[n], ref)    # o rumo no próprio fim da janela
    keep = f"Comece a rota com a velocidade da mao, v0 = ({r.say(ref)}) {r.unit}/s: some v0*T*u*(1-u)^2 a curva (T = duracao do voo em s, u de 0 a 1)"
    if recoil > lim["recoil_widths"]:
        r.warn(
            "tranco_para_tras", "direcao", worst, turn, "handoff_direction_deg",
            f"Direcao muda {_shown(turn, limit)} graus no {r.label(worst)} (limite {limit:g}): a carta volta contra o gesto, "
            f"{r.say(recoil * r.width)} {r.unit} ({recoil:.2f} largura)",
            *((f"O voo sai no rumo do gesto, mas a rota ja vira de volta no {r.label(turns_back)}: a curva para o slot e mais forte que o "
               f"embalo da mao",
               f"Deixe a carta seguir o gesto pelos primeiros {ms:.0f} ms e so entao virar aos poucos para o slot") if turns_back
              else ("A antecipacao do voo puxa a carta para tras, mas a antecipacao o jogador ja fez com a "
                    "mao", f"Tire o recuo quando ha gesto. {keep}")),
            score=max(grade(turn, limit), grade(recoil, lim["recoil_widths"])), recoil_px=recoil * r.width, recoil_widths=recoil,
            broken=[("handoff_direction_deg", turn)] * (turn > limit),
        )
        return n                                       # o recuo é da passagem inteira
    if turn > limit:
        r.warn(
            "quebra_de_direcao", "direcao", worst, turn, "handoff_direction_deg",
            f"Direcao muda {_shown(turn, limit)} graus ate o {r.label(worst)} (limite {limit:g} em {ms:.0f} ms): o voo larga o rumo do gesto",
            "A rota tem o proprio rumo de saida, ou curva cedo demais",
            f"{keep}, e deixe a curva para depois dos {ms:.0f} ms",
        )
        return worst
    return None


def _off_pace(r: _Release, ratio: float) -> list[tuple[str, float]]:
    """O limite do criador que o ritmo do primeiro quadro quebra, se algum."""
    if ratio > r.limits["handoff_speed_max"]:
        return [("handoff_speed_max", ratio)]
    return [("handoff_speed_min", ratio)] if ratio < r.limits["handoff_speed_min"] else []


def _speed(r: _Release, ref, fly, first: float, resting: bool, recoil: float) -> int | None:
    """Devolve o passo do alerta, se houve um. `first`: velocidade do primeiro quadro do voo."""
    lim, m = r.limits, r.out.measures
    speeds = norm(fly) / r.frame
    hand, top = float(norm(ref)), int(np.argmax(speeds))
    peak = float(speeds[top])
    # A saída do repouso: quanto o ritmo pode mudar no primeiro quadro, em larguras por quadro
    kick, allowed = min(float(norm(fly[0] - ref * r.frame)), (first + hand) * r.frame) / r.width, lim["rest_first_step_widths"]
    m.update({
        "first_frame_speed_px_s": first,
        "first_frame_widths": first * r.frame / r.width,
        "speed_ratio": None if resting else first / hand,
        "speed_burst": None if resting else peak / hand,
    })
    smooth = "faca a aceleracao crescer do zero: curva de tempo com segunda derivada nula no comeco, 10u^3-15u^4+6u^5 em vez de 3u^2-2u^3"
    if resting:
        if kick > allowed:
            r.warn(
                "velocidade_solta_do_gesto", "velocidade", 0, kick, "rest_first_step_widths",
                f"Solta parada, a carta arranca em vez de acelerar: no {r.label(0)} ela ja vai a {r.say(first)} {r.unit}/s, "
                f"{_shown(kick, allowed, 2)} largura por quadro (limite {allowed:g})",
                "O voo comeca ja na velocidade da animacao, sem olhar para a mao, que estava parada",
                f"O primeiro quadro pode andar ate {r.say(allowed * r.width)} {r.unit} (hoje {r.say(first * r.frame)}). Parta de velocidade zero e {smooth}",
            )
        return 0 if kick > allowed else None

    ratio, burst = first / hand, peak / hand
    low, high, most = lim["handoff_speed_min"], lim["handoff_speed_max"], lim["accel_burst"]
    found = []
    if ratio > high:
        found.append((grade(ratio, high), 0, ratio, "handoff_speed_max",
                      f"o primeiro quadro do voo anda a {_shown(ratio, high, 2)} vez a velocidade do gesto (limite {high:g}), de "
                      f"{r.say(hand)} para {r.say(first)} {r.unit}/s"))
    elif ratio < low:
        # Parar de vez não pode custar mais do que voltar contra o gesto
        found.append((min(grade(low, ratio), grade(180.0, lim["handoff_direction_deg"])), 0, ratio, "handoff_speed_min",
                      f"a carta freia ao sair da mao: o primeiro quadro anda a {_shown(ratio, low, 2)} vez a velocidade do gesto (limite {low:g}), "
                      f"de {r.say(hand)} para {r.say(first)} {r.unit}/s"))
    change = (f"O primeiro quadro precisa andar de {r.say(low * hand * r.frame)} a {r.say(high * hand * r.frame)} {r.unit} (hoje {r.say(first * r.frame)}). "
              f"Parta da velocidade da mao e {smooth}")
    cause = "Quem manda na velocidade e a duracao fixa da rota, e nao a forca com que o jogador soltou"
    # Gesto fraco: triplicar é pouco. Só é disparo se passar do que uma carta parada faria com aceleração constante,
    # em que os passos crescem 1, 3, 5... vezes o primeiro
    if burst > most and peak > (2 * top + 1) * allowed * r.width / r.frame:
        found.append((grade(burst, most), top, burst, "accel_burst",
                      f"a carta dispara de {r.say(hand)} para {r.say(peak)} {r.unit}/s ate o {r.label(top)}, {_shown(burst, most, 1)} vezes a "
                      f"velocidade do gesto (limite {most:g})"))
    if not found:
        return None
    # Frear e voltar são um acontecimento só: com recuo, quem pesa é o alerta dele, e o ritmo do primeiro quadro é reflexo
    recoiled = recoil > lim["recoil_widths"]
    found.sort(key=lambda item: (recoiled and item[3] != "accel_burst", -item[0]))
    score, step, measured, name, _text = found[0]
    text = "; ".join(item[-1] for item in found)
    r.warn(
        "velocidade_solta_do_gesto", "velocidade", step, measured, name, text[0].upper() + text[1:],
        cause, change, score=score, broken=_off_pace(r, ratio),
    )
    if recoiled and name != "accel_burst":
        r.out.issues[-1] = as_reflex(r.out.issues[-1], "tranco_para_tras")
        return None
    return step


def _acceleration(r: _Release, hand, fly, judged: int) -> None:
    """Mudança de ritmo dentro do voo. A do próprio instante de soltar já é julgada como direção e velocidade.

    `judged`: último passo que elas acusaram (-1 = nenhum). O que muda até o quadro seguinte ainda é o mesmo acontecimento.
    """
    m, limit = r.out.measures, r.limits["accel_step_px_s2"]
    square = r.frame ** 2
    if len(fly) < 2:                                   # um passo só não tem mudança de ritmo dentro dele
        m.update(dict.fromkeys(("acceleration_before_px_s2", "acceleration_after_px_s2", "acceleration_jump_px_s2", "acceleration_peak_px_s2")))
        return
    before = (hand[-1] - hand[0]) / max(len(hand) - 1, 1) / square
    after = (fly[-1] - fly[0]) / (len(fly) - 1) / square
    each = norm(np.diff(fly, axis=0)) / square
    k = int(np.argmax(each))
    m.update({
        "acceleration_before_px_s2": float(norm(before)),
        "acceleration_after_px_s2": float(norm(after)),
        "acceleration_jump_px_s2": float(norm(after - before)),
        "acceleration_peak_px_s2": float(each[k]),
    })
    if each[k] > limit and (judged < 0 or k > judged):
        a, b = (float(norm(fly[j])) / r.frame for j in (k, k + 1))
        r.warn(
            "tranco_de_aceleracao", "aceleracao", k + 1, float(each[k]), "accel_step_px_s2",
            f"O ritmo da carta da um tranco no {r.label(k + 1)}: de {r.say(a)} para {r.say(b)} {r.unit}/s em um quadro ({r.say(each[k])} {r.unit}/s2; limite {r.say(limit)})",
            "A curva de tempo do voo tem um degrau logo depois de soltar",
            f"Espalhe essa mudanca de velocidade por pelo menos {math.ceil(each[k] / limit)} quadros",
        )


# ---------------------------------------------------------------------- rotação e giro

def _spin_plane(r: _Release, quats, release: int) -> np.ndarray:
    """Normal da carta em cada amostra, virada para quem vê: a própria na mão, e no voo a média em volta de cada instante."""
    normal = quat_to_matrix(quats)[:, :, 2]
    axis = mean_normals(normal, r.frame * np.arange(len(quats)), PLANE_S)
    axis[: release + 1] = normal[: release + 1]
    camera = r.take.track.camera
    viewer = normal[release] if camera is None else camera.at_sample(r.i).basis[:, 2]
    axis[: release + 1] *= np.where(axis[: release + 1] @ viewer < 0.0, -1.0, 1.0)[:, None]
    axis[release + 1:] *= 1.0 if axis[release + 1] @ axis[release] >= 0.0 else -1.0
    return axis


def _tilt(hand, fly, axis) -> tuple[np.ndarray, float, float, int]:
    """A parte da rotação que inclina a carta, sem o giro no plano dela: eixo em que ela inclinava na mão, graus por quadro no
    último quadro, quantos graus o voo desfaz e em que quadro dele a troca começa. `hand` e `fly` são os passos da rotação, em
    graus; `axis`, a normal da carta.

    Só conta o que ela ainda inclinaria no mesmo prazo: balanço que já morria na mão pode voltar.
    """
    normal = unit(axis[1:] + axis[:-1])
    steps = np.concatenate((hand, fly))
    steps = steps - np.sum(steps * normal, axis=1)[:, None] * normal
    hand, fly = steps[:len(hand)], steps[len(hand):]
    last = float(norm(hand[-1]))
    if last < 1e-6:
        return np.zeros(3), 0.0, 0.0, 0
    way = hand[-1] / last
    held = len(fly) * min(last, max(0.0, float(hand.mean(axis=0) @ way)))
    gone = np.concatenate(([0.0], np.cumsum(fly @ way)))
    lowest = int(np.argmin(gone))
    return way, last, min(held, -float(gone[lowest])), int(np.argmax(gone[:lowest + 1]))


def _edge(r: _Release, way) -> str:
    """A borda da carta, como ela esta na tela, que a rotacao em volta de `way` traz para quem ve."""
    camera = r.take.track.camera
    if camera is None:
        return "um lado"
    right, up, back = camera.at_sample(r.i).basis.T
    side, top = (float(np.cross(way, edge) @ back) for edge in (right, up))
    if abs(side) > abs(top):
        return "a borda direita" if side > 0.0 else "a borda esquerda"
    return "a borda de cima" if top > 0.0 else "a borda de baixo"


def _rotation(r: _Release) -> None:
    lim, m, tr, i = r.limits, r.out.measures, r.take.track, r.i
    jump = r.leap(np.degrees(rotation_steps(tr.quats)))
    leap = float(norm(jump))
    start = i - 1 if leap > 0.0 else i                 # tirado o pulo, a curva do voo pode vir da mão, como em `around`
    fly = tr.quats[start:].copy()
    fly[i + 1 - start:] = quat_mul(quat_exp(-np.radians(jump)), fly[i + 1 - start:])
    soon = r.frames(lim["spin_reverse_window_s"])
    hand_t = r.hand_times(max(soon, r.n))
    fly_t = r.t0 + r.frame * np.arange(max(r.frames(r.take.contact_time - r.t0), r.n + 1) + 1)
    dense = np.concatenate((interp_quats(r.t[: i + 1], tr.quats[: i + 1], _between(hand_t)), interp_quats(r.t[start:], fly, _between(fly_t))[1:]))
    c = len(hand_t) - 1                                # o passo c é o primeiro do voo
    turns = np.degrees(whole_steps(dense, SUB))        # vetores, em graus por quadro
    quats = dense[::SUB]
    axis = _spin_plane(r, quats if tr.stretch_mode != "volume" else quat_mul(quats, main_axis(quats[c:])), c)
    roll = np.sum(turns * unit(axis[1:] + axis[:-1]), axis=1)
    turned = np.concatenate(([0.0], np.cumsum(roll[c:])))
    change = float(norm(turns[c] - nearest_on_segment(turns[c], turns[max(c - r.n, 0):c].mean(axis=0), turns[c - 1])))
    limit, ms = lim["spin_reverse_deg"], lim["spin_reverse_window_s"] * 1000.0

    # Enrolar: girar contra o giro principal do voo, começando dentro da janela
    main, windup, begins, until = float(np.sign(turned[-1])), 0.0, 0, 0
    if abs(turned[-1]) >= MAIN_SPIN_DEG:
        against = -main * turned
        low = np.minimum.accumulate(against)
        low[soon:] = low[min(soon, len(low) - 1)]
        until = int(np.argmax(against - low))
        windup, begins = float(against[until] - low[until]), int(np.argmin(against[: min(until, soon) + 1]))
        if float(np.degrees(norm(rotation_steps(tr.quats[i:]))).max(initial=0.0)) > BLIND_DEG:
            windup, begins, until = 0.0, 0, 0          # entre dois quadros gravados cabe mais de um caminho: não há como dizer o lado
    # O que a carta ainda giraria na mão em 80 ms, e quanto disso o voo desfaz. Balanço que já morria não conta
    before = float(roll[c - 1])
    held = soon * float(np.clip(0.0, *sorted((float(np.mean(roll[:c][-soon:])), before))))
    contrary = max(0.0, float(np.max(-np.sign(held) * turned[: soon + 1])))
    undone = min(abs(held), contrary)
    way, tilting, tilted_back, turning = _tilt(turns[:c][-soon:], turns[c:c + soon], axis[c - len(turns[:c][-soon:]):c + soon + 1])
    # Pulo e giro para o mesmo lado são um acontecimento só: fica com o maior
    rolled = float(jump @ axis[c])
    if begins == 0 and min(windup, -main * rolled) > 0.0:
        windup, leap = (windup - main * rolled, 0.0) if windup >= -main * rolled else (0.0, leap)
    if held * rolled < 0.0 and leap > undone:
        undone = 0.0
    spun = max(windup, undone) > limit or change > lim["spin_rate_jump_deg"]
    jumped = leap > lim["rotation_jump_deg"] and not (spun and leap < change)
    m.update({
        "rotation_jump_deg": leap,
        "spin_before_deg_s": before / r.frame,
        "spin_after_deg_s": float(roll[c]) / r.frame,
        "turn_rate_change_deg_per_frame": change,
        "spin_total_deg": float(turned[-1]),
        "windup_deg": windup,
        "windup_until_s": until * r.frame if windup > 0.0 else None,
        "hand_spin_deg": held,
        "against_hand_deg": undone,
        "tilt_before_deg_s": tilting / r.frame,
        "tilt_against_hand_deg": tilted_back,
    })
    pace = abs(before) / r.frame
    from_hand = "a carta nao girava na mao" if pace < 10.0 else f"o giro da mao, {pace:.0f} graus/s no sentido {CLOCK[int(np.sign(before))]}"
    # A regra do criador: até quando, depois de soltar, o giro não pode trocar de sentido. Aqui, quando ele troca
    turns_at = [0.0] * (undone > limit) + [(begins or until) * r.frame] * (windup > limit)
    broken = [("spin_reverse_window_s", min(turns_at))] if turns_at and min(turns_at) < lim["spin_reverse_window_s"] else []
    if windup > limit:
        r.warn(
            "giro_solto", "giro", begins, windup, "spin_reverse_deg",
            f"A carta se enrola {_shown(windup, limit)} graus no sentido {CLOCK[int(-main)]} ate o {r.label(until - 1)} e so entao gira "
            f"no {CLOCK[int(main)]} (limite {limit:g})",
            "A antecipacao enrola a carta para um lado fixo antes do giro de verdade",
            f"Tire o enrolar e acelere direto no sentido {CLOCK[int(main)]}, a partir do que ela fazia na mao ({from_hand})",
            t_end=r.moment(until - 1), broken=broken,
        )
    elif undone > limit:
        side = int(np.sign(held))
        r.warn(
            "giro_solto", "giro", 0, undone, "spin_reverse_deg",
            f"O giro troca de sentido ao soltar: na mao a carta girava no {CLOCK[side]}, {_shown(abs(held), limit, 1)} graus em {ms:.0f} "
            f"ms, e solta gira "
            f"{contrary:.0f} no {CLOCK[-side]} (limite {limit:g})",
            "O lado do giro do voo nao vem do giro que a carta ja tinha na mao",
            f"Continue o que ela fazia na mao ({from_hand}) e deixe a troca de sentido para depois dos {ms:.0f} ms",
            t_end=r.moment(soon - 1), broken=broken,
        )
    elif change > lim["spin_rate_jump_deg"] and not jumped and tilted_back <= limit:
        most = lim["spin_rate_jump_deg"]
        r.warn(
            "tranco_no_giro", "giro", 0, change, "spin_rate_jump_deg",
            f"O ritmo do giro muda {_shown(change, most)} graus por quadro ao soltar, no {r.label(0)} (limite {most:g})",
            "O voo comeca com o giro dele ja em velocidade",
            f"Parta do que a carta fazia na mao ({from_hand}): some w0*T*u*(1-u)^2 ao angulo, e faca o giro do voo crescer do zero",
        )
    elif abs(held) > limit / 3.0 and contrary > limit and tilted_back <= limit and leap <= lim["rotation_jump_deg"]:
        # A mao quase nao girava: troca de sentido no papel, e pouca coisa no olho. Fica dito, sem pesar
        side = int(np.sign(held))
        r.warn(
            "giro_solto", "giro", 0, contrary, "spin_reverse_deg",
            f"O giro sai no {CLOCK[-side]}, {contrary:.0f} graus em {ms:.0f} ms, e na mao a carta ia no {CLOCK[side]} bem devagar, "
            f"{abs(held):.1f} graus em {ms:.0f} ms. Pouco para se notar: nao pesa na nota",
            "O lado do giro do voo nao vem do pouco que a carta girava na mao",
            f"Nada a mudar se a troca nao se ve. Se ver, continue o que ela fazia na mao ({from_hand}) pelos primeiros {ms:.0f} ms",
            score=NOTICE, t_end=r.moment(soon - 1),
        )
    if tilted_back > limit:
        r.warn(
            "inclinacao_solta", "inclinacao", turning, tilted_back, "spin_reverse_deg",
            f"A inclinacao troca de sentido no {r.label(turning)}: na mao {_edge(r, way)} da carta vinha para perto de quem ve, a {tilting:.1f} graus por "
            f"quadro, e solta ela desfaz {_shown(tilted_back, limit, 1)} graus em {ms:.0f} ms (limite {limit:g})",
            "O voo comeca a virar a carta para a pose dele sem olhar para que lado ela ja vinha inclinando na mao",
            f"Parta da inclinacao que ela fazia na mao ({tilting / r.frame:.0f} graus/s): some w0*T*u*(1-u)^2 a inclinacao do voo, e deixe a troca "
            f"de sentido para depois dos {ms:.0f} ms",
            t_end=r.moment(soon - 1), broken=[("spin_reverse_window_s", turning * r.frame)],
        )
        # A carta gira no espaco uma vez so: se o giro no plano tambem quebrou aqui, e o mesmo acontecimento, e pesa o maior
        same = [k for k, issue in enumerate(r.out.issues) if issue.kind == "giro_solto" and begins == 0]
        if same:
            less, more = sorted((same[0], len(r.out.issues) - 1), key=lambda k: r.out.issues[k].score)
            r.out.issues[less] = as_reflex(r.out.issues[less], r.out.issues[more].kind)
    if jumped:
        most = lim["rotation_jump_deg"]
        r.warn(
            "pulo_de_rotacao", "rotacao", 0, leap, "rotation_jump_deg",
            f"A carta pula {_shown(leap, most)} graus de rotacao ao soltar, no {r.label(0)} (limite {most:g})",
            "O voo comeca de uma pose pronta, e nao da rotacao em que a carta estava na mao",
            "Parta da rotacao da carta no ultimo quadro do arraste e chegue a do voo aos poucos: slerp(mao, voo, u*u*(3-2u))",
        )


# ---------------------------------------------------------------------- tamanho, esticão e curvatura

def _log(tensor) -> np.ndarray:
    """Logaritmo de matrizes simétricas positivas: esticar duas vezes vira uma soma."""
    values, axes = np.linalg.eigh(tensor)
    return np.einsum("...ij,...j,...kj->...ik", axes, np.log(np.maximum(values, TINY ** 2)), axes)


def _shape(r: _Release) -> None:
    tr = r.take.track
    size = np.log(r.widths)[:, None]
    _channel(r, "tamanho", "size", "Tamanho na tela" if tr.camera is not None else "Tamanho", size, [size[:, :, None]],
             (lambda a, b: f"vai de {a[0]:.0f} para {b[0]:.0f} px de largura") if tr.width_px is not None else
             (lambda a, b: f"vai de {a[0] * r.metre:.2f} para {b[0] * r.metre:.2f} m de largura"))
    # O esticão pode estar preso à carta (comprida, como na mão) ou ao voo (borrada no sentido em que vai). Quando ela gira,
    # cada um só fica parado nos próprios eixos: conta a mudança que nem uma leitura nem a outra explica
    plane, axes = tr.plane_stretch, tr.rot[:, :, :2]
    on_card = 0.5 * _log(np.swapaxes(plane, 1, 2) @ plane)
    on_flight = 0.5 * axes @ _log(plane @ np.swapaxes(plane, 1, 2)) @ np.swapaxes(axes, 1, 2)
    _channel(r, "esticao", "stretch", "Esticao", np.log(tr.shape), [on_card, on_flight],
             lambda a, b: f"da altura vai de {a[1]:.2f} para {b[1]:.2f} e o da largura de {a[0]:.2f} para {b[0]:.2f}")
    if tr.bend is not None:
        bend = np.asarray(tr.bend, dtype=np.float64)[:, None]
        _channel(r, "curvatura", "bend", "Curvatura", bend, [bend[:, :, None]], lambda a, b: f"vai de {a[0]:.2f} para {b[0]:.2f}")
    _jump, _hand, world = r.around(np.log(tr.size)[:, None], smooth=True)
    most = r.out.measures["size_in_world_change_per_frame"] = float(np.abs(np.expm1(world[: r.n])).max())
    limit = r.limits["handoff_shape_per_frame"]
    if tr.camera is not None and most > limit >= r.out.measures["size_change_per_frame"]:
        r.out.notes.append(f"No mundo a carta muda {100.0 * most:.1f}% de tamanho por quadro ao soltar, mas a distancia da camera compensa: na "
                           f"tela sao {100.0 * r.out.measures['size_change_per_frame']:.1f}% (limite {100.0 * limit:g}%), e e a tela que conta")


def _channel(r: _Release, channel: str, key: str, name: str, values, views, said) -> None:
    """Mudança por quadro de um canal de forma durante a passagem. Tamanho e esticão chegam em logaritmo: ali ela é relativa.

    `values` são os números que o texto mostra, por `said(antes, depois)`. `views`, as leituras em que a mudança é medida, uma
    matriz simétrica por amostra: em cada uma vale a maior mudança em qualquer direção, e entre elas vale a menor.
    """
    relative, n = key != "bend", r.n
    limit_name = "handoff_shape_per_frame" if relative else "bend_per_frame"
    limit, m = r.limits[limit_name], r.out.measures

    def steps_of(series) -> np.ndarray:
        """O último passo da mão e os do voo. O pulo cabe inteiro no primeiro quadro, seja qual for a taxa."""
        jump, hand, fly = r.around(series, smooth=True)
        fly[0] += jump
        return np.concatenate((hand[-1:], fly))

    def size(view) -> np.ndarray:
        side = view.shape[1]
        most = np.linalg.eigvalsh(steps_of(view.reshape(len(view), -1)).reshape(-1, side, side))
        return np.abs(np.expm1(most) if relative else most).max(axis=1)

    def show(value: float) -> str:
        return f"{_shown(100.0 * value, 100.0 * limit, 1 if value < 0.095 else 0)}%" if relative else _shown(value, limit, 2)

    every = np.min([size(view) for view in views], axis=0)
    change = every[1:n + 1]
    alone = change - np.maximum(every[:n], every[2:n + 2])                # quanto este quadro muda a mais que os vizinhos
    level = values[r.i] + np.concatenate((np.zeros((1, values.shape[1])), np.cumsum(steps_of(values)[1:], axis=0)))
    level = np.exp(level) if relative else level
    m[f"{key}_before"], m[f"{key}_after_first_frame"] = (row if len(row) > 1 else float(row[0]) for row in level[:2])
    m[f"{key}_change_first_frame"], m[f"{key}_change_per_frame"] = float(change[0]), float(change.max())
    if change.max() <= limit:
        return
    # O instante de soltar vem antes: se ele passou do limite e se destaca, é ali que a forma troca
    k = 0 if change[0] > limit and alone[0] > 0.0 else int(np.argmax(change))
    here, most = float(change[k]), f"{100.0 * limit:g}%" if relative else f"{limit:g}"
    # O que muda de uma vez pesa inteiro; o que vem crescendo o olho acompanha, e pesa metade
    full, steady = grade(here, limit), 1.0 - float(np.clip(alone[k] / here, 0.0, 1.0))
    score = full - 0.5 * steady * (full - 0.75)
    if alone[k] <= (limit if k else 0.0):
        r.warn(
            "forma_muda_rapido", channel, k, here, limit_name,
            f"{name} muda {show(here)} por quadro no {r.label(k)} (limite {most}). Nao e um pulo de um quadro so: a mudanca vem "
            f"crescendo, {', '.join(show(v) for v in change[:k + 1])}",
            "A forma da mao se desfaz e a do voo entra em poucos quadros, junto com a velocidade",
            f"Para caber no limite, a mesma mudanca precisa durar {here / limit:.1f} vezes mais",
            score=score,
        )
        return
    a, b = level[k], level[k + 1]
    frames = math.ceil(float(np.max(np.abs(np.log(b / a)) / math.log1p(limit) if relative else np.abs(b - a) / limit)) - 1e-6)
    r.warn(
        "troca_de_forma", channel, k, here, limit_name,
        f"{name} {said(a, b)} no {r.label(k)} ({show(here)} em um quadro; limite {most})",
        "A curva deste canal tem um degrau logo depois de soltar" if k else "O voo comeca com a forma dele, e nao com a que a carta tinha na mao",
        f"{'Tire o degrau' if k else 'Comece o voo com a forma da mao e mude aos poucos'}: dentro do limite, essa mudanca leva pelo menos "
        f"{frames} quadros",
        score=score,
    )


# ---------------------------------------------------------------------- dedo

def _finger(r: _Release) -> None:
    """Atraso da carta em relação ao dedo: o deslocamento no tempo que melhor sobrepõe os dois caminhos.

    A carta anda sempre um pouco acima do dedo, e esse deslocamento fixo é descontado. Com o dedo em ritmo constante,
    atraso e deslocamento fixo dão o mesmo desenho: aí não há o que medir, e o relatório diz isso.
    """
    tr, m, i, limit = r.take.track, r.out.measures, r.i, r.limits["finger_lag_s"]
    m["finger_speed_px_s"] = m["finger_lag_s"] = m["finger_lag_error_s"] = m["finger_gap_px"] = None
    if tr.finger is None or not r.on_screen:
        r.out.notes.append("Atraso do dedo nao medido: a gravacao nao traz o caminho do dedo na tela")
        return
    t, px, finger = r.t[: i + 1], r.place[: i + 1], np.asarray(tr.finger, dtype=np.float64)[: i + 1]
    moved = _curve(t, finger, r.hand_t[[0, -1]])
    m["finger_speed_px_s"] = float(norm(moved[1] - moved[0])) / float(r.hand_t[-1] - r.hand_t[0])

    def best(lags) -> tuple[float, float, float, np.ndarray] | None:
        """O que sobra entre os caminhos no melhor desses atrasos, ele, quanto o ritmo do dedo varia ali e o deslocamento fixo."""
        use = t >= np.maximum(r.t0 - FINGER_S, t[0] + lags)[:, None] - 1e-9     # (atrasos, amostras): cada linha é um fim do arraste
        lags, use = lags[np.sum(use, axis=1) >= 5], use[np.sum(use, axis=1) >= 5]
        if not len(lags):
            return None
        late = np.stack([np.interp(t - lags[:, None], t, finger[:, k]) for k in range(2)], axis=-1)
        away, count = px - late, np.sum(use, axis=1)[:, None]
        offset = np.sum(away * use[:, :, None], axis=1) / count
        left = np.sqrt(np.sum((away - offset[:, None]) ** 2 * use[:, :, None], axis=(1, 2)) / count[:, 0])
        k = int(np.argmin(left))
        pace = np.diff(late[k][use[k]], axis=0) / np.diff(t[use[k]])[:, None]
        return float(left[k]), float(lags[k]), float(np.sqrt(np.sum(np.var(pace, axis=0)))), offset[k]

    found = best(np.arange(0.0, FINGER_LATE + 0.0005, 0.008))        # primeiro de 8 em 8 ms, depois de 1 em 1 em volta do melhor
    if found is None:
        r.out.notes.append("Atraso do dedo nao medido: o arraste gravado e curto demais")
        return
    left, lag, varies, offset = best(np.arange(max(found[1] - 0.007, 0.0), found[1] + 0.0075, 0.001)) or found
    if varies < FINGER_PACE:
        r.out.notes.append("Atraso do dedo nao medido: o dedo anda em ritmo constante, e ai atraso e deslocamento fixo dao o mesmo desenho")
        return
    error = left / varies
    m["finger_lag_s"], m["finger_lag_error_s"] = lag, error
    m["finger_gap_px"] = float(norm(px[i] - finger[i] - offset))
    if lag - error <= limit < lag:
        r.out.notes.append(f"Atraso do dedo incerto: {lag * 1000:.0f} ms, com erro de {error * 1000:.0f}; nao da para afirmar que passa do limite de {limit * 1000:.0f}")
    if lag - error > limit:
        r.warn(
            "atraso_do_dedo", "dedo", -1, lag, "finger_lag_s",
            f"A carta segue o dedo com {_shown(lag * 1000.0, limit * 1000.0)} ms de atraso (limite {limit * 1000:.0f}); ao soltar, esta "
            f"{m['finger_gap_px']:.0f} px atras dele",
            "O filtro que alisa o arraste e lento demais",
            f"Acelere o filtro do arraste cerca de {lag / limit:.1f} vezes, ou preveja a posicao do dedo pela velocidade dele",
        )
