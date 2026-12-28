"""O que os analisadores de arremesso recebem (`Take`) e devolvem (`PillarResult`), e o relatório final."""
from __future__ import annotations

from dataclasses import dataclass, field, replace
from functools import cached_property
from typing import Any

import numpy as np

from ..models import CATEGORY_LABELS, PROFILE_LABELS, SEVERITY_INFO, STATUS_EVALUATED, STATUS_NOT_EVALUATED, CategoryScore, Issue
from .contact import Touch, find_touch, slot_normal
from .limits import CREATOR, EXACT_POSE, LIMITS, describe_limits, grade, resolve_limits
from .mathx import norm
from .track import MotionTrack, gesture_velocity


FINE_FPS = 240.0
PROFILE = "PROP_THROW"
MS = 0.001                    # folga ao comparar instantes: as gravações arredondam o tempo
RATES = (30, 60, 120)         # taxas em que os aparelhos mostram o jogo
SIDES = {-1: "esquerda", 1: "direita"}
SLOT_NAMES = {0: "esquerda", 1: "meio", 2: "direita"}


class Take:
    """Um lançamento pronto para medir: a gravação, as versões reamostradas, os limites e as fases.

    `track` traz os quadros como foram gravados; `ref` um quadro do criador por amostra (1/60 s); `fine` 240 por
    segundo. Nas três, `cut - 1` é o instante de soltar. Medida "por quadro" sai de `ref`, para a nota não depender
    da taxa da gravação; o que o jogador vê de fato sai de `track`.
    """

    def __init__(self, track: MotionTrack, limits: dict[str, Any] | None = None, contract: dict[str, Any] | None = None) -> None:
        self.track = track
        self.contract = dict(contract or {})
        # O contrato pode apertar ou afrouxar limites; o que o chamador pede por fora manda mais
        self.limits = resolve_limits({**self.contract.get("limites", {}), **(limits or {})})

    def on(self, track: MotionTrack) -> "Take":
        """O mesmo lançamento, com os mesmos limites e contrato, em outra trilha."""
        return Take(track, self.limits, self.contract)

    @cached_property
    def ref(self) -> MotionTrack:
        return self.track.resampled(1.0 / self.limits["ref_frame_s"])

    @cached_property
    def fine(self) -> MotionTrack:
        return self.track.resampled(FINE_FPS)

    # -------------------------------------------------------------- gesto

    @cached_property
    def gesture(self) -> np.ndarray:
        """Velocidade da carta na tela no fim do arraste, em px/s."""
        return gesture_velocity(self.track, self.limits["handoff_direction_window_s"])

    @property
    def gesture_speed(self) -> float:
        return float(norm(self.gesture))

    @property
    def at_rest(self) -> bool:
        """A carta estava parada na mão ao soltar: não há direção dela a continuar."""
        return self.gesture_speed < self.limits["rest_speed_px_s"]

    # Quanto e para onde o jogador puxou. É o dedo que diz: a carta pode estar presa na mão e ceder só um pouco ao puxão, e aí a
    # velocidade dela é bem menor. O que o voo tem de continuar é a carta (`gesture`); força e lado vêm do dedo, como no jogo.

    @cached_property
    def hand(self) -> np.ndarray:
        """Velocidade do dedo na tela ao soltar, em px/s; sem dedo gravado, a da carta."""
        if self.track.finger is None:
            return self.gesture
        return gesture_velocity(self.track, self.limits["handoff_direction_window_s"], self.track.finger)

    @property
    def hand_speed(self) -> float:
        return float(norm(self.hand))

    @property
    def let_go(self) -> bool:
        """Solta sem puxão."""
        return self.hand_speed < self.limits["rest_speed_px_s"]

    @property
    def force(self) -> float:
        """Força do puxão, de 0 a 1."""
        return min(1.0, self.hand_speed / self.limits["full_gesture_px_s"])

    @cached_property
    def pulled(self) -> int:
        """Lado para onde o gesto puxa claramente: -1 esquerda, 1 direita, 0 nenhum. O jogo corta o puxão na força máxima
        antes de ver se ele é de lado: mais força para cima não vira gesto lateral."""
        x = float(self.hand[0]) * min(1.0, self.limits["full_gesture_px_s"] / max(self.hand_speed, 1e-9))
        return int(np.sign(x)) if abs(x) >= self.limits["lateral_gesture_px_s"] else 0

    @property
    def side(self) -> int:
        """Lado por onde o voo deve sair: o do gesto, se for claro; senão o do slot; 0 = tanto faz. Com o dedo já sem lado claro e a
        carta ainda indo para o lado contrário ao do slot, os dois lados se explicam: não há um a cobrar."""
        if self.pulled:
            return self.pulled
        slot = self.track.slot_side
        return 0 if -slot * float(self.gesture[0]) >= self.limits["lateral_gesture_px_s"] and slot else slot

    # -------------------------------------------------------------- fases

    @cached_property
    def touch(self) -> Touch:
        return find_touch(self.track)

    @property
    def contact(self) -> int:
        """Primeira amostra da gravação em que o objeto já encostou. Sem pouso: a última."""
        return self.touch.index

    @property
    def contact_time(self) -> float:
        """O instante dessa amostra. O do contato, estimado dentro do quadro, é `touch.time`."""
        return float(self.track.t[self.contact])

    @property
    def landed(self) -> bool:
        return self.touch.landed

    @cached_property
    def phases(self) -> dict[str, tuple[float, float]]:
        """Início e fim de cada fase, em segundos da gravação."""
        tr = self.track
        t0, end = tr.release_time, float(tr.t[-1])
        hit = self.contact_time
        out: dict[str, tuple[float, float]] = {}
        if tr.has_gesture:
            out["arraste"] = (float(tr.t[0]), t0)
        soft = min(t0 + self.limits["handoff_direction_window_s"], hit)
        out["passagem"] = (t0, soft)
        # O mergulho é o trecho final em que o objeto só se aproxima do lugar dele, como o jogador vê
        fine = self.fine
        part = (fine.t >= soft - 1e-9) & (fine.t <= hit + 1e-9)
        times = fine.t[part]
        dive = hit
        if len(times) > 2:
            if fine.camera is not None:
                away = norm(fine.px[part] - fine.camera.at_sample(-1).project(tr.goal_pos)[0])
            else:
                away = np.abs((fine.pos[part] - tr.goal_pos) @ slot_normal(tr))
            rising = np.nonzero(np.diff(away) > 1e-3 * max(float(away.max()), 1e-9))[0]
            dive = float(times[rising[-1] + 1]) if len(rising) else soft
        dive = max(dive, soft)
        out["voo"] = (soft, dive)
        out["mergulho"] = (dive, hit)
        out["contato"] = (hit, hit)
        out["assentamento"] = (hit, end)
        return out

    def phase_at(self, t: float) -> str:
        for name in ("arraste", "passagem", "voo", "mergulho"):
            span = self.phases.get(name)
            if span and span[0] - 1e-9 <= t <= span[1] + 1e-9:
                return name
        return "assentamento"

    def in_flight(self, track: MotionTrack) -> np.ndarray:
        """Amostras de `track`, `ref` ou `fine` que vão do instante de soltar até o contato, com as duas pontas."""
        return (track.t >= self.track.release_time - 1e-6) & (track.t <= self.contact_time + 1e-6)

    # -------------------------------------------------------------- alertas

    def frame_at(self, t: float) -> int:
        """Índice do quadro gravado mais perto de `t` (somado ao quadro inicial, quando vem de uma cena)."""
        return int(np.argmin(np.abs(self.track.t - t))) + int(self.track.meta.get("quadro_inicial", 0))

    def flight_frame(self, t: float) -> int:
        """Quadros do voo, contando a partir de 1. Zero ou menos: ainda no arraste."""
        return int(np.argmin(np.abs(self.track.t - t))) - self.track.cut + 1

    def issue(
        self,
        category: str,
        kind: str,
        channel: str,
        t: float,
        measured: float,
        limit: str | float,
        text: str,
        cause: str = "",
        change: str = "",
        t_end: float | None = None,
        score: float | None = None,
        unit: str | None = None,
        broken: list[tuple[str, float]] | None = None,
        **extra: Any,
    ) -> Issue:
        """Alerta com tudo que a IA precisa para agir: canal, quadro, valor, limite, causa e o que mudar.

        `limit` é o nome de um limite de `limits.py` (de preferência) ou um valor avulso. `broken`: os limites do criador
        que o caso quebra, com o valor medido, quando não é só o próprio `limit`. A pose final exata é regra dele; a folga, não.
        """
        named = isinstance(limit, str)
        value = self.limits[limit] if named else float(limit)
        info = LIMITS[limit] if named else None
        frame = self.frame_at(t)
        if broken is None:
            broken = [(limit, measured)] if info and (info.source == CREATOR or limit in EXACT_POSE) else []
        return Issue(
            frame=frame,
            frame_end=None if t_end is None else self.frame_at(t_end),
            kind=kind,
            bone=channel,
            score=grade(measured, value) if score is None else score,
            detail=text,
            category=category,
            metadata={
                "channel": channel,
                "t": round(float(t), 5),
                "t_end": None if t_end is None else round(float(t_end), 5),
                "flight_frame": self.flight_frame(t),
                "phase": self.phase_at(t),
                "measured": round(float(measured), 5),
                "limit": round(float(value), 5),
                "limit_name": limit if named else None,
                "limit_source": info.source if info else None,
                "unit": unit or (info.unit if info else ""),
                "creator_limits": [{"limit_name": k, "measured": round(float(v), 5), "limit": round(self.limits[k], 5)} for k, v in broken],
                "cause": cause,
                "change": change,
                **extra,
            },
        )


@dataclass
class PillarResult:
    """O que um analisador devolve. `reason` preenchido = o pilar não tem dados e fica NAO_AVALIADO."""

    category: str
    measures: dict[str, Any] = field(default_factory=dict)
    issues: list[Issue] = field(default_factory=list)
    reason: str = ""
    notes: list[str] = field(default_factory=list)


def _plain(value: Any) -> Any:
    """Números do NumPy viram números comuns, com 6 algarismos: o JSON fica legível e curto."""
    if isinstance(value, dict):
        return {str(k): _plain(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [_plain(v) for v in value]
    if isinstance(value, np.ndarray):
        return _plain(value.tolist())
    if isinstance(value, (np.bool_, bool)):
        return bool(value)
    if isinstance(value, (np.integer, int)):
        return int(value)
    if isinstance(value, (np.floating, float)):
        return float(f"{float(value):.6g}") if np.isfinite(value) else None
    return value


@dataclass
class ThrowReport:
    """Resultado completo de um lançamento. Descreve medidas e alertas; quem julga o visual é o criador."""

    name: str
    target: dict[str, Any]
    overall_score: float | None
    category_scores: dict[str, CategoryScore]
    issues: list[Issue]
    measures: dict[str, dict[str, Any]]
    phases: dict[str, tuple[float, float]]
    notes: list[str]
    limits: dict[str, float]
    fps: float
    duration_s: float
    release_s: float
    contact_s: float
    profile: str = PROFILE
    schema: str = "arenamon.motion-lens-throw/1.1"

    @property
    def coverage(self) -> dict[str, dict[str, str]]:
        """Pilar por pilar: foi avaliado? Se não, por quê."""
        return {k: {"label": v.label, "status": v.status, "reason": v.reason} for k, v in self.category_scores.items()}

    @property
    def score_text(self) -> str:
        return STATUS_NOT_EVALUATED if self.overall_score is None else f"{self.overall_score:.1f}"

    @property
    def alerts(self) -> list[Issue]:
        """O que passou de um limite. O resto de `issues` é aviso (INFO): vale ler, mas não pesa na nota."""
        return [i for i in self.issues if i.severity != SEVERITY_INFO]

    @property
    def notices(self) -> list[Issue]:
        return [i for i in self.issues if i.severity == SEVERITY_INFO]

    def to_dict(self, limits: bool = True) -> dict[str, Any]:
        out = {
            "schema": self.schema,
            "name": self.name,
            "profile": self.profile,
            "target": self.target,
            "coverage": self.coverage,
            "overall_score": self.overall_score,
            "category_scores": {k: v.to_dict() for k, v in self.category_scores.items()},
            "fps": self.fps,
            "duration_s": self.duration_s,
            "release_s": self.release_s,
            "contact_s": self.contact_s,
            "phases": {k: list(v) for k, v in self.phases.items()},
            "issues": [i.to_dict() for i in self.issues],
            "measures": self.measures,
            "notes": self.notes,
        }
        if limits:
            out["limits"] = describe_limits(self.limits)
        return _plain(out)


def as_reflex(issue: Issue, cause: str) -> Issue:
    """O alerta vira aviso, sem peso, dizendo de quem é reflexo. `own_score` guarda a gravidade que ele tinha."""
    known = {**issue.metadata, "reflex_of": cause, "own_score": round(issue.score, 3)}
    return replace(issue, score=0.7, severity="", detail=f"{issue.detail} (reflexo de {cause})", metadata=known)


def label_of(category: str) -> str:
    return PROFILE_LABELS[PROFILE].get(category) or CATEGORY_LABELS.get(category, category)


def for_score(issues: list[Issue]) -> list[Issue]:
    """O que conta na nota. Aviso (INFO) não pesa. O alerta entra leve no limite e cresce até o peso cheio em MEDIO: medir
    3,01% ou 2,99% não pode valer pontos. E pesa por um quadro só: gravar com mais quadros não piora o movimento."""
    return [
        replace(i, frame_end=i.frame, score=min(i.score, 5.0 / 3.0 * i.score - 1.0))
        for i in issues if i.severity != SEVERITY_INFO
    ]


__all__ = [
    "FINE_FPS", "PROFILE", "STATUS_EVALUATED", "STATUS_NOT_EVALUATED", "PillarResult", "Take", "ThrowReport", "for_score", "label_of",
]
