"""Contrato de arremesso: o que alguém prometeu para este lançamento, em segundos contados do instante de soltar.

Janelas das fases, deformações declaradas, limites e pose final, em JSON (`docs/CONTRATO_ARREMESSO.md`). Chave
desconhecida é erro, nunca silêncio: um nome digitado errado viraria uma regra que ninguém confere.
"""
from __future__ import annotations

from typing import Any

import numpy as np

from ..models import CATEGORY_CONTRACT
from .camera import Y_TO_Z
from .contact import TOUCH, find_touch, object_width
from .landing import pose_error
from .limits import grade, resolve_limits
from .mathx import angle_between_quats, norm
from .result import PillarResult, Take
from .track import MotionTrack, read_json


CONTRACT_FORMAT = "motion-lens.contrato"
CONTRACT_VERSION = 1
PHASES = ("arraste", "passagem", "voo", "mergulho", "contato", "assentamento")
DEFORMATIONS = ("squash", "stretch", "smear")
KEYS = ("formato", "versao", "nome", "descricao", "eixo_vertical", "fases", "deformacao", "limites", "pose_final")
DEFORMED = 0.03               # esticão menor que esta fração não conta como deformação


# ---------------------------------------------------------------------- leitura

def _known(data: Any, allowed, where: str) -> dict[str, Any]:
    if not isinstance(data, dict):
        raise ValueError(f"Contrato: {where} precisa ser um objeto JSON")
    strange = sorted(set(data) - set(allowed))
    if strange:
        raise ValueError(f"Contrato: chave desconhecida em {where}: {', '.join(strange)}. Existem: {', '.join(allowed)}")
    return data


def _numbers(value: Any, count: int, where: str) -> list[float]:
    good = isinstance(value, (list, tuple)) and len(value) == count and all(
        isinstance(v, (int, float)) and not isinstance(v, bool) and np.isfinite(v) for v in value)
    if not good:
        raise ValueError(f"Contrato: {where} precisa de {count} numeros, e veio {value!r}")
    return [float(v) for v in value]


def _window(value: Any, where: str) -> tuple[float, float]:
    start, end = _numbers(value, 2, where)
    if end < start:
        raise ValueError(f"Contrato: a janela {where} acaba antes de comecar: {value!r}")
    return start, end


def _windows(value: Any, where: str) -> list[tuple[float, float]]:
    """Uma janela [inicio, fim] ou várias."""
    if isinstance(value, (list, tuple)) and value and all(isinstance(v, (list, tuple)) for v in value):
        return [_window(v, where) for v in value]
    return [_window(value, where)]


def _pose(value: Any, turn: np.ndarray, where: str) -> tuple[np.ndarray, np.ndarray]:
    _known(value, ("pos", "base"), where)
    if set(value) != {"pos", "base"}:
        raise ValueError(f"Contrato: {where} precisa de pos e base")
    base = np.array(_numbers(value["base"], 9, f"{where}.base")).reshape(3, 3).T
    if abs(np.linalg.det(base)) < 1e-9:
        raise ValueError(f"Contrato: {where}.base nao e a matriz de um objeto (tem um eixo nulo ou repetido)")
    return turn @ np.array(_numbers(value["pos"], 3, f"{where}.pos")), turn @ base


class Contract:
    """Contrato lido e conferido. Tempos em segundos do instante de soltar; poses no mundo do Blender (Z para cima)."""

    def __init__(self, data: Any) -> None:
        _known(data, KEYS, "o contrato")
        if data.get("formato", CONTRACT_FORMAT) != CONTRACT_FORMAT:
            raise ValueError(f"Contrato: formato {data['formato']!r}; este Motion Lens le {CONTRACT_FORMAT}")
        version = data.get("versao", CONTRACT_VERSION)
        if version != CONTRACT_VERSION:
            raise ValueError(f"Contrato: versao {version!r}; este Motion Lens le a {CONTRACT_VERSION}")
        up = data.get("eixo_vertical", "Z")
        if up not in ("Y", "Z"):
            raise ValueError(f"Contrato: eixo_vertical precisa ser Y (Godot) ou Z (Blender), e veio {up!r}")
        turn = Y_TO_Z if up == "Y" else np.eye(3)
        try:
            resolve_limits(_known(data.get("limites", {}), data.get("limites", {}), "limites"))
        except (KeyError, TypeError, ValueError) as error:
            raise ValueError(f"Contrato: {error.args[0]}") from None
        self.phases = {k: _window(v, f"fases.{k}") for k, v in _known(data.get("fases", {}), PHASES, "fases").items()}
        self.deformations = {k: _windows(v, f"deformacao.{k}") for k, v in _known(data.get("deformacao", {}), DEFORMATIONS, "deformacao").items()}
        poses = data.get("pose_final", {})
        self.poses: dict[int | None, tuple[np.ndarray, np.ndarray]] = {}
        if isinstance(poses, list):
            self.poses = {i: _pose(p, turn, f"pose_final[{i}]") for i, p in enumerate(poses)}
        elif poses:
            self.poses = {None: _pose(poses, turn, "pose_final")}

    def pose_for(self, track: MotionTrack) -> tuple[np.ndarray, np.ndarray] | None:
        return self.poses.get(None) or self.poses.get(track.meta.get("slot"))

    def allows(self, times, slack: float) -> np.ndarray:
        """Em que instantes alguma deformação foi declarada."""
        spans = [span for spans in self.deformations.values() for span in spans]
        return np.any([(times >= a - slack) & (times <= b + slack) for a, b in spans], axis=0) if spans else np.zeros(len(times), dtype=bool)


def load_contract(path: str) -> dict[str, Any]:
    """Lê e confere o contrato. O que não fizer sentido vira `ValueError` dizendo onde."""
    data = read_json(path)
    Contract(data)
    return data


# ---------------------------------------------------------------------- conferência

def deformation(track: MotionTrack) -> np.ndarray:
    """Quanto a carta está deformada em cada amostra: o maior desvio, em fração, do tamanho dela sem esticão."""
    return np.abs(track.stretch - 1.0).max(axis=1)


def _still_from(track: MotionTrack, start: int) -> float | None:
    """Instante em que a carta para de mudar depois de encostar; None se a gravação acaba antes disso."""
    moving = (norm(track.pos[start:] - track.pos[-1]) > TOUCH * object_width(track)) | (angle_between_quats(track.quats[start:],
                                                                                                            track.quats[-1]) > 0.5)
    moving |= deformation(track)[start:] > 0.01
    if moving[-1]:
        return None
    return float(track.t[start + (int(np.nonzero(moving)[0][-1]) + 1 if np.any(moving) else 0)])


def check_throw_contract(take: Take) -> PillarResult:
    if not take.contract:
        return PillarResult(CATEGORY_CONTRACT, reason="Nenhum contrato carregado")
    contract, out = Contract(take.contract), PillarResult(CATEGORY_CONTRACT)
    if not (contract.phases or contract.deformations or contract.poses):
        out.reason = "O contrato so troca limites: nao ha janela nem pose a conferir"
        return out
    checked = [_check_phases(take, contract, out), _check_deformations(take, contract, out), _check_pose(take, contract, out)]
    out.measures["checked"] = [name for names in checked for name in names]
    if not out.measures["checked"]:
        out.reason = "Nada do contrato pode ser conferido nesta gravacao: " + "; ".join(out.notes)
    return out


def _measured_phases(take: Take) -> dict[str, tuple[float, float] | None]:
    """Fases da gravação, em segundos do instante de soltar. None: ela acaba antes de a fase acabar."""
    tr, t0 = take.track, take.track.release_time
    touch = find_touch(tr)
    spans: dict[str, tuple[float, float] | None] = {k: (a - t0, b - t0) for k, (a, b) in take.phases.items()}
    if not touch.landed:
        return {**spans, "voo": None, "mergulho": None, "contato": None, "assentamento": None}
    hit, still = touch.time - t0, _still_from(tr, touch.index)
    spans["mergulho"] = (min(spans["mergulho"][0], hit), hit)
    spans["contato"] = (hit, hit)
    spans["assentamento"] = None if still is None else (hit, max(still - t0, hit))
    return spans


def _check_phases(take: Take, contract: Contract, out: PillarResult) -> list[str]:
    """Cada fase precisa caber na janela dela. A folga é um quadro da gravação: antes disso não se vê diferença."""
    if not contract.phases:
        return []
    t0, slack = take.track.release_time, 1.0 / take.track.fps
    measured, checked = _measured_phases(take), []
    out.measures["phases_s"] = {k: None if measured.get(k) is None else list(measured[k]) for k in contract.phases}
    for name, (first, last) in contract.phases.items():
        span = measured.get(name)
        if span is None:
            out.notes.append(f"Contrato: a fase {name} nao foi conferida, porque " + (
                "a gravacao nao traz o arraste" if name == "arraste" else "a gravacao acaba antes dela terminar"))
            continue
        checked.append(name)
        early, late = first - span[0], span[1] - last
        off = max(early, late)
        if off <= slack:
            continue
        at, edge = (span[0], first) if early >= late else (span[1], last)
        moment = "acontece" if name == "contato" else "comeca" if early >= late else "termina"
        out.issues.append(take.issue(
            CATEGORY_CONTRACT, "contrato_janela", name, min(max(t0 + at, float(take.track.t[0])), float(take.track.t[-1])), at, edge,
            f"Contrato: {name} {moment} aos {1000.0 * at:.0f} ms, e a janela {'comeca' if early >= late else 'acaba'} aos {1000.0 * edge:.0f} ms "
            f"(folga de um quadro, {1000.0 * slack:.0f} ms)",
            cause="A animacao mudou de duracao ou de ritmo depois que o contrato foi escrito, ou a janela foi escrita para outro lancamento",
            change=f"{'Atrase' if early >= late else 'Adiante'} esse instante {1000.0 * off:.0f} ms, ou peca ao criador para mudar a janela",
            score=grade(off, slack), unit="s",
        ))
    return checked


def _check_deformations(take: Take, contract: Contract, out: PillarResult) -> list[str]:
    """Deformação prometida precisa aparecer. A que aparece fora das janelas é da higiene (`hygiene.py`)."""
    tr, checked = take.track, []
    times, amount, slack = tr.t - tr.release_time, deformation(tr), 1.0 / tr.fps
    for name, spans in contract.deformations.items():
        for first, last in spans:
            inside = (times >= first - slack) & (times <= last + slack)
            if times[-1] < last - slack and not np.any(amount[inside] > DEFORMED):
                out.notes.append(f"Contrato: {name} de {1000.0 * first:.0f} a {1000.0 * last:.0f} ms nao foi conferido, porque a gravacao "
                                 f"acaba antes")
                continue
            checked.append(name)
            most = float(amount[inside].max(initial=0.0))
            out.measures[f"{name}_peak"] = max(most, out.measures.get(f"{name}_peak", 0.0))
            if most > DEFORMED:
                continue
            out.issues.append(take.issue(
                CATEGORY_CONTRACT, "contrato_deformacao", "esticao", float(np.clip(tr.release_time + first, tr.t[0], tr.t[-1])), most, DEFORMED,
                f"Contrato: o {name} prometido entre {1000.0 * first:.0f} e {1000.0 * last:.0f} ms nao aparece: a carta deforma no maximo "
                f"{100.0 * most:.1f}% (minimo {100.0 * DEFORMED:g}%)",
                cause="A curva de esticao foi tirada ou mudou de lugar, ou a gravacao nao traz o canal corpo",
                change=f"Devolva o {name} a essa janela, ou tire a promessa do contrato",
                score=1.5, unit="fracao",
            ))
    return checked


def _check_pose(take: Take, contract: Contract, out: PillarResult) -> list[str]:
    if not contract.poses:
        return []
    tr, lim, goal = take.track, take.limits, contract.pose_for(take.track)
    if goal is None:
        out.notes.append(f"Contrato: a pose final nao foi conferida, porque a gravacao e do slot {tr.meta.get('slot')} e o contrato "
                         f"declara {len(contract.poses)} slots")
        return []
    if not find_touch(tr).landed:
        out.notes.append("Contrato: a pose final nao foi conferida, porque a gravacao acaba antes do pouso")
        return []
    away, turn, edge, _ratio = pose_error(tr, *goal)
    out.measures.update({"pose_error_m": away, "pose_error_deg": turn, "pose_error_edge_m": edge})
    score = max(grade(away, lim["final_position_m"]), grade(turn, lim["final_rotation_deg"]), grade(edge, lim["final_position_m"]))
    if score > 0.0:
        out.issues.append(take.issue(
            CATEGORY_CONTRACT, "contrato_pose", "pouso", float(tr.t[-1]), away, "final_position_m",
            f"Contrato: a carta termina fora da pose prometida, a {1000.0 * away:.1f} mm, {turn:.2f} graus e com a borda {1000.0 * edge:.1f} mm fora "
            f"(limites {1000.0 * lim['final_position_m']:g} mm e {lim['final_rotation_deg']:g} grau)",
            cause="O slot mudou de lugar no jogo e o contrato nao, ou a animacao termina fora do slot",
            change="Confira qual dos dois esta certo: a pose do slot na gravacao ou a do contrato",
            score=score,
        ))
    return ["pose_final"]
