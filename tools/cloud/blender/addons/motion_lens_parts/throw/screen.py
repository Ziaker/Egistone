"""Leitura na tela: o olho consegue ligar uma pose à seguinte?

O olho liga duas poses quando as silhuetas delas se tocam. O alcance é o maior passo em que isso ainda acontece, medido no
sentido do movimento com os contornos de verdade. Passou dele, é teletransporte, a menos que um rastro cubra o vão.

Aqui também mora `Flight`, o voo passo a passo que a trajetória (`path.py`) e o ritmo (`spacing.py`) usam.
"""
from __future__ import annotations

from dataclasses import dataclass, replace
from functools import cached_property, lru_cache
import math

import numpy as np

from ..models import CATEGORY_SCREEN
from .mathx import area, nearest_on_segment, norm, overlap_area
from .result import FINE_FPS, MS, RATES, PillarResult, Take
from .track import MotionTrack


OBJECT_PX = 220.0             # sem câmera, uma largura do objeto vale isto: a da carta na tela do jogo
STILL_PX_S = 60.0             # mais devagar que isso, está parado
THIN = 0.35                   # menos área que isso da carta de frente: está quase de perfil
NOTICE = 0.5                  # gravidade de um aviso: aparece, mas não pesa na nota


# ---------------------------------------------------------------------- silhuetas e rastro

def _along(way) -> np.ndarray:
    """Matriz que troca (x, y) da tela por (ao longo, de través) do movimento."""
    return np.array([[way[0], -way[1]], [way[1], way[0]]])


def _edge(poly, y, sign: int) -> np.ndarray:
    """Ponto mais à frente (1) ou mais atrás (-1) do contorno em cada altura `y`. `poly`: (M, 2) = (ao longo, de través).

    No sentido de `hull`, a borda da frente é o trecho do contorno que vai do ponto mais baixo ao mais alto. A de trás é a
    da frente do contorno virado de ponta-cabeça.
    """
    x, across = sign * poly[:, 0], sign * poly[:, 1]
    low, high = int(np.lexsort((-x, across))[0]), int(np.lexsort((x, across))[-1])
    side = np.arange(low, high + 1 if high >= low else high + len(poly) + 1) % len(poly)
    return sign * np.interp(sign * y, across[side], x[side])


def reach(a, b, way) -> tuple[float, float]:
    """Maior passo em que `a` e `b` ainda se tocam, andando para `way`, e onde `a` acaba nessa linha.

    Contornos convexos relativos ao próprio centro. É exato: o passo passa do alcance se, e só se, a área comum é zero.
    """
    a, b = a @ _along(way), b @ _along(way)
    lo, hi = max(a[:, 1].min(), b[:, 1].min()), min(a[:, 1].max(), b[:, 1].max())
    if lo > hi:
        return 0.0, 0.0
    y = np.clip(np.concatenate((a[:, 1], b[:, 1])), lo, hi)
    front = _edge(a, y, 1)
    room = front - _edge(b, y, -1)
    best = int(np.argmax(room))
    return float(room[best]), float(front[best])


def trail_cover(lines, start, way, gap: tuple[float, float], band: tuple[float, float]) -> float:
    """Que fração do vão entre duas poses alguma linha do rastro atravessa.

    `gap` é o trecho vazio ao longo do caminho, contado de `start`; `band`, até onde as duas poses vão de través.
    """
    at = np.linspace(gap[0], gap[1], 33)[:, None]
    seen = np.zeros(33, dtype=bool)
    for line in lines:
        p = (np.asarray(line, dtype=np.float64) - start) @ _along(way)
        a, b = p[:-1], p[1:]
        run = b[:, 0] - a[:, 0]
        k = (at - a[:, 0]) / np.where(np.abs(run) < 1e-9, 1e-9, run)
        side = a[:, 1] + k * (b[:, 1] - a[:, 1])
        seen |= np.any((k >= 0.0) & (k <= 1.0) & (side >= band[0]) & (side <= band[1]), axis=1)
    return float(seen.mean())


@dataclass
class Link:
    """O que liga uma pose à anterior: `strain` acima de 1 é teletransporte."""

    step: int
    px: float
    widths: float
    reach: float              # px: o maior passo em que as silhuetas se tocam
    allowed: float            # px: o maior passo que o olho liga
    gap: float                # px vazios entre as duas silhuetas
    cover: float | None       # fração do vão que o rastro atravessa
    strain: float


# ---------------------------------------------------------------------- o voo passo a passo

class Flight:
    """O voo em uma taxa de quadros, do instante de soltar ao contato. O passo `j` termina no quadro voo+(j+1)."""

    def __init__(self, take: Take, track: MotionTrack, fps: float, every: int = 1, shapes: dict[float, np.ndarray] | None = None) -> None:
        """`track` tem `every` amostras por passo. `shapes`: silhuetas já medidas do mesmo voo em outra taxa, por instante."""
        self.take, self.track, self.fps, self.every = take, track, float(fps), every
        self.start = max(track.cut - 1, 0)
        span = take.contact_time - take.track.release_time
        count = min(math.ceil((span - MS) * fps), (len(track) - 1 - self.start) // every)
        self.on_screen = track.px is not None
        place = np.asarray(track.px) if self.on_screen else self._plane(self.start + count * every)
        route = place[self.start::every][: count + 1]
        steps = np.diff(route, axis=0)
        # Quem para antes do contato (a pose final erra o slot) já pousou quando parou
        moving = np.nonzero(norm(steps) * fps > STILL_PX_S)[0]
        self.steps = steps[: moving[-1] + 1] if len(moving) else steps[:0]
        self.route = route[: len(self.steps) + 1]          # do ponto de soltar ao fim de cada passo
        self.hand = np.diff(place[max(self.start - every, 0):self.start + 1:every], axis=0)    # o último passo da mão, se houver
        self.length = norm(self.steps)
        self.shapes = {} if shapes is None else shapes

    def far(self, length: float) -> str:
        """Uma distância da rota por extenso: em pixels se a gravação traz a tela; senão em metros, que é o que se mediu."""
        if self.on_screen:
            return f"{length:.0f} px"
        return f"{length * self.track.size[self.start] * self.track.size_m[0] / OBJECT_PX:.2f} m"

    def __len__(self) -> int:
        """Passos do voo, com o do contato, que costuma ser um pedaço de passo."""
        return len(self.steps)

    def _plane(self, end: int) -> np.ndarray:
        """Sem tela, o plano principal do movimento, com o alto do mundo para cima e a largura do objeto como régua."""
        if end <= self.start:
            return np.zeros((len(self.track), 2))
        pos = self.track.pos * OBJECT_PX / (self.track.size[self.start] * self.track.size_m[0])
        part = pos[self.start:end + 1] - pos[self.start]
        axes = np.linalg.svd(part - part.mean(axis=0), full_matrices=False)[2][:2]
        if abs(axes[0, 2]) > abs(axes[1, 2]):
            axes = axes[::-1]
        down = -1.0 if axes[1, 2] > 0.0 else 1.0
        return (pos - pos[self.start]) @ np.stack((axes[0], down * axes[1])).T

    def sample(self, step: int) -> int:
        """Amostra de `track` no fim do passo. -1 é a do instante de soltar."""
        return self.start + (step + 1) * self.every

    @cached_property
    def widths(self) -> np.ndarray:
        """Largura da carta na tela no fim de cada passo."""
        at = slice(self.sample(0), self.sample(len(self) - 1) + 1, self.every)
        if self.track.width_px is not None:
            return self.track.width_px[at]
        return OBJECT_PX * self.track.size[at] / self.track.size[self.start]

    @cached_property
    def flow(self) -> np.ndarray:
        """Os passos sem os pulos: onde a carta pula e segue no mesmo ritmo de antes, fica o ritmo que os vizinhos explicam.

        Um pulo já é teletransporte, pico isolado ou assunto da passagem. Sem tirá-lo, viraria também duas quinas e um tranco.
        """
        out = self.steps.copy()
        ring = np.concatenate((self.hand, self.steps))
        for j in range(1, len(ring) - 1):
            a, b = ring[j - 1], ring[j + 1]
            way = b - a
            expected = nearest_on_segment(ring[j], a, b)
            extra = float(norm(ring[j] - expected))
            if extra > 2.0 * float(norm(way)) and extra > 0.5 * float(max(norm(a), norm(b))) and j >= len(self.hand):
                out[j - len(self.hand)] = expected
        return out

    # -------------------------------------------------------------- nomes dos quadros

    def moment(self, step: int) -> float:
        """Instante do quadro gravado que fecha o passo."""
        t = self.take.track.t
        at = self.take.track.release_time + (step + 1) / self.fps
        return float(t[min(int(np.searchsorted(t, at - MS)), len(t) - 1)])

    def frame(self, step: int) -> int:
        return self.take.flight_frame(self.moment(step))

    def label(self, step: int) -> str:
        return f"voo+{self.frame(step)}"

    # -------------------------------------------------------------- poses, com câmera

    def shape(self, step: int) -> np.ndarray:
        """Silhueta no fim do passo. -1 é a do instante de soltar."""
        at = round((step + 1) / self.fps, 6)
        if at not in self.shapes:
            self.shapes[at] = self.track.silhouette(self.sample(step))
        return self.shapes[at]

    def face(self, step: int) -> float:
        """Área da silhueta em relação à da carta vista de frente: perto de zero, ela está de perfil."""
        width, height = self.track.size_m
        return area(self.shape(step)) / (float(self.track.width_px[self.sample(step)]) ** 2 * height / width)

    def link(self, step: int) -> Link:
        px, wide = float(self.length[step]), float(self.widths[step])
        if px < 1e-6:
            return Link(step, 0.0, 0.0, wide, wide, 0.0, None, 0.0)
        way = self.steps[step] / px
        here, there = self.route[step], self.route[step + 1]
        a, b = self.shape(step - 1) - here, self.shape(step) - there
        far, front = reach(a, b, way)
        # A carta de perfil quase some e as silhuetas deixam de se tocar com um passo pequeno, que o olho ainda liga
        allowed = max(far, self.take.limits["step_widths"] * wide)
        gap, cover, bare = max(px - far, 0.0), None, px
        if px > allowed and self.track.trails is not None:
            across = np.concatenate((a, b)) @ _along(way)[:, 1]
            cover = trail_cover(self.track.trails[self.sample(step)], here, way, (front, front + gap), (across.min(), across.max()))
            bare = px - cover * (px - allowed)
        return Link(step, px, px / wide, far, allowed, gap, cover, bare / allowed)

    @cached_property
    def links(self) -> list[Link]:
        return [self.link(j) for j in range(len(self))]

    def worst(self) -> Link:
        """O pior par de poses, sem medir as silhuetas de quem não tem como ser o pior."""
        best = None
        widths = self.length / self.widths
        for step in np.argsort(-widths):
            if best is not None and widths[step] / self.take.limits["step_widths"] <= best.strain:
                break
            here = self.link(int(step))
            best = here if best is None or here.strain > best.strain else best
        return best

    def smear(self, link: Link) -> float:
        """Quantas vezes o esticão alonga o alcance das silhuetas nesse passo."""
        if link.px < 1e-6:
            return 1.0
        plain = replace(self.track, base=self.track.rot * self.track.size[:, None, None], corpo=None)
        a, b = (plain.silhouette(self.sample(k)) - self.route[k + 1] for k in (link.step - 1, link.step))
        return link.reach / max(reach(a, b, self.steps[link.step] / link.px)[0], 1e-9)


@lru_cache(maxsize=2)
def flight_of(take: Take) -> Flight:
    """O voo na régua do criador, um quadro de 1/60 s por passo: é nela que a nota é medida."""
    return Flight(take, take.ref, 1.0 / take.limits["ref_frame_s"])


# ---------------------------------------------------------------------- análise

def analyze_screen(take: Take) -> PillarResult:
    if take.track.camera is None:
        return PillarResult(CATEGORY_SCREEN, reason="A gravacao nao traz a camera: sem ela nao se sabe o tamanho da carta na tela")
    flight = flight_of(take)
    if len(flight) < 2:
        return PillarResult(CATEGORY_SCREEN, reason="O objeto nao sai do lugar na tela depois de solto")
    out = PillarResult(CATEGORY_SCREEN)
    links = flight.links
    top = max(links, key=lambda k: (k.strain, k.px))
    big = max(links, key=lambda k: k.px)
    smear = flight.smear(top)
    out.measures.update({
        "biggest_step_px": big.px,
        "biggest_step_widths": max(k.widths for k in links),
        "biggest_step_silhouettes": max(k.px / max(k.reach, 1e-9) for k in links),
        "biggest_step_frame": flight.frame(big.step),
        "worst_link": top.strain,
        "worst_link_frame": flight.frame(top.step),
        "worst_link_gap_px": top.gap,
        "smear_along_way": smear,
        "smear_shortens_gap_px": top.reach * (1.0 - 1.0 / max(smear, 1e-9)),
        "trail_recorded": take.track.trails is not None,
        "trail_covers_gap": top.cover,
        "step_by_frame_px": [k.px for k in links],
        "step_by_frame_widths": [k.widths for k in links],
        "step_by_frame_silhouettes": [k.px / max(k.reach, 1e-9) for k in links],
        "offscreen_max": _offscreen(flight),
        "by_rate": {},
    })
    if take.track.trails is None:
        out.notes.append("Rastro nao avaliado: a gravacao nao traz as linhas dele. O vao entre as poses pode ou nao estar coberto")
    runs = _teleports(take, flight, out)
    _big_steps(take, flight, runs, out)
    _other_rates(take, runs, out)
    return out


def _offscreen(flight: Flight) -> float:
    """Maior fração da silhueta que fica fora da tela."""
    wide, high = flight.track.camera.screen
    frame = np.array([[0.0, 0.0], [wide, 0.0], [wide, high], [0.0, high]])
    worst = 0.0
    for step in range(-1, len(flight)):
        shape = flight.shape(step)
        full = area(shape)
        if full > 1.0 and (shape.min() < 0.0 or np.any(shape.max(axis=0) > (wide, high))):
            worst = max(worst, 1.0 - overlap_area(shape, frame) / full)
    return worst


def _teleports(take: Take, flight: Flight, out: PillarResult) -> list[list[Link]]:
    """Quadros seguidos em que as poses não se ligam são um acontecimento só, contado no pior."""
    runs: list[list[Link]] = []
    for link in flight.links:
        if link.strain > take.limits["step_silhouettes"]:
            if runs and link.step - runs[-1][-1].step == 1:
                runs[-1].append(link)
            else:
                runs.append([link])
    for run in runs:
        k = max(run, key=lambda q: q.strain)
        seen = min(flight.face(k.step - 1), flight.face(k.step))
        smear = flight.smear(k)
        steps = f" ({', '.join(f'{q.px:.0f}' for q in run)} px)"
        ways = [f"o passo precisa cair para menos de {k.allowed:.0f} px"]
        if seen >= THIN and smear * k.strain <= 2.5:
            ways.append(f"o esticao no sentido do voo precisa subir de {smear:.2f} para {smear * k.strain:.2f}")
        ways.append(f"um rastro precisa cobrir os {k.gap:.0f} px do vao")
        out.issues.append(take.issue(
            CATEGORY_SCREEN, "teletransporte", "posicao", flight.moment(k.step), k.strain, "step_silhouettes",
            f"A carta salta {k.px:.0f} px ({k.widths:.2f} larguras) em um quadro, no {flight.label(k.step)}: as duas poses ficam separadas por "
            f"{k.gap:.0f} px " + (f"e o rastro so cobre {100.0 * k.cover:.0f}% disso" if k.cover else "e nada as liga")
            + (f". Sao {len(run)} quadros seguidos assim{steps}" if len(run) > 1 else ""),
            cause=(f"A carta esta quase de perfil ({100.0 * seen:.0f}% da area) bem no quadro mais rapido: nao sobra silhueta para ligar as poses"
                   if seen < THIN else "Quase todo o caminho acontece em poucos quadros, e o passo fica maior que a carta"),
            change="Para o olho ligar as poses, " + ", ou ".join(ways),
            t_end=flight.moment(run[-1].step), step_px=k.px, step_widths=k.widths, gap_px=k.gap, trail_cover=k.cover,
        ))
    return runs


def _big_steps(take: Take, flight: Flight, runs: list[list[Link]], out: PillarResult) -> None:
    """Passo grande com as poses ainda ligadas: aviso sem peso, e só longe dos teletransportes, que já o contam."""
    taken = {k.step + d for run in runs for k in run for d in (-1, 0, 1)}
    rest = [k for k in flight.links if k.widths > take.limits["step_widths"] and k.step not in taken]
    if not rest:
        return
    k = max(rest, key=lambda q: q.widths)
    linked = "so o rastro liga as poses" if k.gap > 0.0 else f"mas as poses ainda se tocam (usa {100.0 * k.px / k.reach:.0f}% do alcance delas)"
    out.issues.append(take.issue(
        CATEGORY_SCREEN, "passo_grande", "posicao", flight.moment(k.step), k.widths, "step_widths",
        f"Passo de {k.px:.0f} px ({k.widths:.2f} larguras) no {flight.label(k.step)}: e grande, {linked}",
        cause="A velocidade se concentra em poucos quadros",
        change=f"Se quiser folga, espalhe a velocidade: abaixo de {take.limits['step_widths'] * k.px / k.widths:.0f} px por quadro as "
               f"poses se cobrem bem",
        score=NOTICE,
    ))


def _other_rates(take: Take, runs: list[list[Link]], out: PillarResult) -> None:
    """O mesmo voo nas taxas de verdade dos aparelhos. Só a de referência pesa: a nota não pode depender da gravação."""
    limit, ref = take.limits["step_silhouettes"], 1.0 / take.limits["ref_frame_s"]
    slow = take.track.fps < 0.99 * ref
    for fps in RATES:
        same = flight_of(take)
        flight = same if abs(fps - ref) < 1e-6 else Flight(take, take.fine, fps, round(FINE_FPS / fps), same.shapes)
        if len(flight) == 0:
            continue
        k = max(same.links, key=lambda q: q.strain) if flight is same else flight.worst()
        out.measures["by_rate"][str(fps)] = {
            "biggest_step_widths": float(np.max(flight.length / flight.widths)),
            "worst_link": k.strain,
            "worst_link_px": k.px,
            "worst_link_frame": flight.frame(k.step),
            "trail_covers_gap": k.cover,
            "teleports": k.strain > limit,
        }
        if fps < ref - 1.0 and k.strain > limit and not runs:
            out.issues.append(take.issue(
                CATEGORY_SCREEN, f"teletransporte_a_{fps}_fps", "posicao", flight.moment(k.step), k.strain, "step_silhouettes",
                f"So em aparelho que roda a {fps} quadros por segundo: a carta salta {k.px:.0f} px ({k.widths:.2f} larguras) no "
                f"{flight.label(k.step)} e as poses se separam por {k.gap:.0f} px. "
                + (f"A gravacao e de {take.track.fps:.0f} FPS e nao mostra como fica a {ref:.0f}" if slow else f"A {ref:.0f} elas se ligam"),
                cause="Com metade dos quadros, cada passo dobra",
                change=f"So mexa se o jogo tiver de rodar a {fps}: ai o passo desse trecho precisa cair {100.0 * (1.0 - 1.0 / k.strain):.0f}%",
                score=NOTICE,
            ))
