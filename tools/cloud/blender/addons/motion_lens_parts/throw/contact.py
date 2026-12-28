"""O instante em que o objeto encosta no lugar final. Há uma conta só: o pouso, as fases, o contrato e as imagens usam esta."""
from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from .mathx import norm, unit
from .track import MotionTrack


TOUCH = 0.001                 # larguras do objeto: mais perto da mesa que isso, ele encostou


@dataclass(frozen=True)
class Touch:
    index: int                     # primeira amostra gravada em que a carta já encostou
    time: float                    # instante do contato, estimado dentro do quadro
    landed: bool                   # False: a gravação acaba com ela ainda em movimento


def object_width(track: MotionTrack) -> float:
    """Largura do objeto no lugar final, em metros: a régua do que é perto ou longe para ele."""
    return track.size_m[0] * float(norm(track.goal_base[:, 2]))


def slot_normal(track: MotionTrack) -> np.ndarray:
    """Para onde aponta a mesa: a normal da carta deitada nela. Objeto que não é chato não diz isso: vale o chão."""
    return np.array([0.0, 0.0, 1.0]) if track.stretch_mode == "volume" else unit(track.goal_base[:, 2])


def find_touch(track: MotionTrack) -> Touch:
    """Contato: a primeira amostra em que a altura já é a do repouso e não sobe mais. No plano ela ainda pode deslizar.

    Quem voa o tempo todo no plano do lugar final não tem altura que diga quando encostou: aí o contato é onde ele para.
    """
    height = np.abs((track.pos - track.pos[-1]) @ slot_normal(track))                  # de cima ou de baixo, tanto faz
    height[: track.cut] = np.inf
    near = TOUCH * object_width(track)
    if not np.any(height[track.cut:] > near):
        height[track.cut:] = norm(track.pos[track.cut:] - track.pos[-1])
    k = min(int(np.nonzero(height > near)[0][-1]) + 1 if np.any(height > near) else 0, len(track) - 1)
    pace = norm(np.diff(track.pos, axis=0)) / np.diff(track.t)
    flight = pace[max(track.cut - 1, 0): max(k, track.cut)]
    resting = k < len(track) - 1 and pace[-1] < 0.1 * max(float(flight.mean()) if len(flight) else 0.0, 1e-9)
    if not resting and (track.end_pos is None or norm(track.pos[-1] - track.end_pos) > 5.0 * near):
        return Touch(len(track) - 1, float(track.t[-1]), False)
    time = float(track.t[k])
    if k >= max(track.cut, 1) + 1:
        falling = (height[k - 2] - height[k - 1]) / (track.t[k - 1] - track.t[k - 2])
        if np.isfinite(falling) and falling > 0.0:
            time = min(time, float(track.t[k - 1] + height[k - 1] / falling))
    return Touch(k, time, True)
