"""Boneco de ossos só em NumPy: poses em graus por instante viram juntas no mundo. Serve aos testes e às demonstrações.

X é a frente do boneco, Y a esquerda dele, Z o alto. Ângulo em torno de Y positivo leva o alto para a frente.
"""
from __future__ import annotations

from typing import Any, Callable

import numpy as np

# osso: (pai, cabeça em relação à cabeça do pai, ponta em relação à própria cabeça), em alturas do boneco
BODY: dict[str, tuple[str | None, tuple[float, float, float], tuple[float, float, float]]] = {
    "Hips": (None, (0, 0, .53), (0, 0, .09)),
    "Spine": ("Hips", (0, 0, .09), (0, 0, .11)),
    "Chest": ("Spine", (0, 0, .11), (0, 0, .11)),
    "Head": ("Chest", (0, 0, .11), (0, 0, .16)),
    "LeftArm": ("Chest", (0, .10, .08), (0, 0, -.16)),
    "LeftForeArm": ("LeftArm", (0, 0, -.16), (0, 0, -.14)),
    "LeftHand": ("LeftForeArm", (0, 0, -.14), (0, 0, -.08)),
    "RightArm": ("Chest", (0, -.10, .08), (0, 0, -.16)),
    "RightForeArm": ("RightArm", (0, 0, -.16), (0, 0, -.14)),
    "RightHand": ("RightForeArm", (0, 0, -.14), (0, 0, -.08)),
    "LeftUpLeg": ("Hips", (0, .055, 0), (0, 0, -.25)),
    "LeftLeg": ("LeftUpLeg", (0, 0, -.25), (0, 0, -.24)),
    "LeftFoot": ("LeftLeg", (0, 0, -.24), (.09, 0, -.03)),
    "RightUpLeg": ("Hips", (0, -.055, 0), (0, 0, -.25)),
    "RightLeg": ("RightUpLeg", (0, 0, -.25), (0, 0, -.24)),
    "RightFoot": ("RightLeg", (0, 0, -.24), (.09, 0, -.03)),
}
TAIL = {"Tail1": ("Hips", (-.03, 0, .02), (-.10, 0, 0)), "Tail2": ("Tail1", (-.10, 0, 0), (-.10, 0, 0)),
        "Tail3": ("Tail2", (-.10, 0, 0), (-.10, 0, 0)), "Tail4": ("Tail3", (-.10, 0, 0), (-.10, 0, 0))}
CHAINS = {"Spine": ("Hips", "Spine", "Chest", "Head"), "LeftArm": ("LeftArm", "LeftForeArm", "LeftHand"), "RightArm": ("RightArm", "RightForeArm", "RightHand"),
          "LeftLeg": ("LeftUpLeg", "LeftLeg", "LeftFoot"), "RightLeg": ("RightUpLeg", "RightLeg", "RightFoot")}
STAND = {"LeftArm": (0, -4, 0), "RightArm": (0, -4, 0), "LeftForeArm": (0, -14, 0), "RightForeArm": (0, -14, 0)}
Pose = dict[str, Any]


def smooth(t: np.ndarray) -> np.ndarray:
    return t * t * (3 - 2 * t)


def turn(degrees: np.ndarray) -> np.ndarray:
    """(N, 3) graus em X, Y e Z -> (N, 3, 3), na ordem Z·Y·X."""
    a = np.radians(np.asarray(degrees, float))
    (cx, cy, cz), (sx, sy, sz) = np.cos(a).T, np.sin(a).T
    return np.stack([np.stack([cz * cy, cz * sy * sx - sz * cx, cz * sy * cx + sz * sx], -1),
                     np.stack([sz * cy, sz * sy * sx + cz * cx, sz * sy * cx - cz * sx], -1),
                     np.stack([-sy, cy * sx, cy * cx], -1)], -2)


def pose_curves(keys: list[tuple[float, Pose]], times: np.ndarray, bones: dict, ease: Callable = smooth, lag: dict[str, float] | None = None) -> tuple[dict, np.ndarray]:
    """Interpola as poses-chave. `lag`: segundos de atraso de um osso, para as partes não pararem juntas."""
    lag = lag or {}
    when = np.array([k for k, _ in keys], float)

    def channel(values: np.ndarray, late: float) -> np.ndarray:
        t = np.clip(times - late, when[0], when[-1])
        i = np.clip(np.searchsorted(when, t, "right") - 1, 0, len(when) - 2)
        f = ease(np.clip((t - when[i]) / np.maximum(when[i + 1] - when[i], 1e-9), 0, 1))[:, None]
        return values[i] * (1 - f) + values[i + 1] * f

    if len(keys) == 1:
        keys, when = [keys[0], (keys[0][0] + 1.0, keys[0][1])], np.array([when[0], when[0] + 1.0])
    angles = {bone: channel(np.array([p.get(bone, STAND.get(bone, (0, 0, 0))) for _, p in keys], float), lag.get(bone, 0.0)) for bone in bones}
    root = channel(np.array([p.get("root", (0, 0, 0)) for _, p in keys], float), lag.get("root", 0.0))
    return angles, root


def joints(angles: dict[str, np.ndarray], root: np.ndarray, bones: dict, size: float = 1.0) -> dict[str, Any]:
    """Cinemática direta. Devolve cabeças, pontas (N, B, 3) e rotações (N, B, 3, 3) no mundo."""
    names, count = list(bones), len(root)
    heads, tails, turns = np.zeros((count, len(names), 3)), np.zeros((count, len(names), 3)), np.zeros((count, len(names), 3, 3))
    for b, name in enumerate(names):
        parent, offset, reach = bones[name]
        local = turn(angles[name])
        if parent is None:
            heads[:, b], turns[:, b] = np.array(offset) + root, local
        else:
            p = names.index(parent)
            heads[:, b] = heads[:, p] + np.einsum("nij,j->ni", turns[:, p], np.array(offset, float))
            turns[:, b] = turns[:, p] @ local
        tails[:, b] = heads[:, b] + np.einsum("nij,j->ni", turns[:, b], np.array(reach, float))
    parents = [names.index(bones[n][0]) if bones[n][0] else -1 for n in names]
    return {"names": names, "parents": parents, "heads": heads * size, "tails": tails * size, "turns": turns}


def act(keys: list[tuple[float, Pose]], fps: float = 60, seconds: float | None = None, tail: bool = False, size: float = 1.0, **options) -> dict[str, Any]:
    """Um clipe a partir de poses-chave [(segundo, {osso: graus, "root": deslocamento})]."""
    bones = {**BODY, **TAIL} if tail else BODY
    times = np.arange(int(round((seconds or keys[-1][0]) * fps)) + 1) / fps
    return {"fps": float(fps), **joints(*pose_curves(keys, times, bones, **options), bones, size)}


def from_curves(angles: dict[str, Callable[[np.ndarray], Any]], fps: float, seconds: float, root: Callable | None = None, tail: bool = False, size: float = 1.0) -> dict[str, Any]:
    """Um clipe a partir de funções do tempo: `angles[osso](t)` devolve (N, 3) graus."""
    bones = {**BODY, **TAIL} if tail else BODY
    times = np.arange(int(round(seconds * fps)) + 1) / fps
    full = {b: np.broadcast_to(np.asarray(angles[b](times) if b in angles else STAND.get(b, (0, 0, 0)), float), (len(times), 3)) for b in bones}
    return {"fps": float(fps), **joints(full, np.zeros((len(times), 3)) if root is None else np.asarray(root(times), float), bones, size)}


def wave(amplitude: float, period: float, phase: float = 0.0, offset: float = 0.0, axis: int = 1) -> Callable:
    def run(t: np.ndarray) -> np.ndarray:
        out = np.zeros((len(t), 3))
        out[:, axis] = offset + amplitude * np.sin(2 * np.pi * (t / period) - phase)
        return out
    return run


# ---------------------------------------------------------------- movimentos de prova

def punch(fps: float = 60, windup: bool = True, follow: bool = True, tail: bool = False, size: float = 1.0) -> dict[str, Any]:
    """Um soco com o braço direito, para a frente. `windup`: recua antes. `follow`: passa do ponto e assenta, cada parte no seu tempo."""
    guard = {"RightArm": (0, -20, 0), "RightForeArm": (0, -100, 0), "LeftArm": (0, -35, 0), "LeftForeArm": (0, -100, 0), "Spine": (0, 5, 0),
             "RightUpLeg": (0, 12, 0), "LeftUpLeg": (0, -18, 0), "LeftLeg": (0, 14, 0), "RightLeg": (0, 14, 0)}
    back = {**guard, "RightArm": (0, 45, 0), "RightForeArm": (0, -125, 0), "Spine": (0, -8, -14), "Chest": (0, -5, -18), "root": (-.05, 0, -.02)}
    hit = {**guard, "RightArm": (0, -88, 0), "RightForeArm": (0, -4, 0), "Spine": (0, 12, 14), "Chest": (0, 6, 18), "root": (.07, 0, -.03)}
    past = {**hit, "RightArm": (0, -97, 0), "RightForeArm": (0, 0, 0), "Spine": (0, 17, 18), "Chest": (0, 9, 24), "root": (.09, 0, -.035)}
    keys = [(0.0, guard), (.35, guard)]
    at = .35
    if windup:
        keys += [(.60, back), (.68, back)]
        at = .68
    keys += [(at + .10, past), (at + .24, hit)] if follow else [(at + .10, hit)]
    keys += [(at + .60, hit), (at + .95, guard), (at + 1.15, guard)]
    lag = {"Chest": .02, "RightArm": .035, "RightForeArm": .055, "RightHand": .07, "LeftArm": .05, "LeftForeArm": .08, "Head": .04} if follow else {}
    return act(keys, fps, tail=tail, size=size, lag=lag)


def walk(fps: float = 60, cycles: float = 2.0, period: float = 1.0, tail: bool = False, size: float = 1.0) -> dict[str, Any]:
    """Caminhada no lugar, em ciclo."""
    def knee(phase):
        def run(t):
            out = np.zeros((len(t), 3))
            out[:, 1] = 6 + 44 * np.clip(np.sin(2 * np.pi * t / period - phase), 0, None) ** 2
            return out
        return run
    angles = {"LeftUpLeg": wave(24, period, 0), "RightUpLeg": wave(24, period, np.pi), "LeftLeg": knee(np.pi / 2), "RightLeg": knee(-np.pi / 2),
              "LeftArm": wave(20, period, np.pi, -4), "RightArm": wave(20, period, 0, -4), "LeftForeArm": wave(9, period, np.pi + .5, -20),
              "RightForeArm": wave(9, period, .5, -20), "Spine": wave(2.5, period / 2, .4, 3), "Head": wave(1.5, period / 2, 1.0, -2)}
    if tail:
        angles |= {f"Tail{k}": wave(12, period, .5 * k, 0, 2) for k in range(1, 5)}
    return from_curves(angles, fps, cycles * period, lambda t: np.stack([0 * t, 0 * t, .012 * np.cos(4 * np.pi * t / period)], 1), tail, size)


def idle(fps: float = 60, seconds: float = 3.0, alive: bool = True, size: float = 1.0) -> dict[str, Any]:
    """Parado. `alive`: respira; se não, é a mesma pose em todos os quadros."""
    k = 1.0 if alive else 0.0
    angles = {"Spine": wave(1.6 * k, 3.0, 0, 3), "Chest": wave(2.0 * k, 3.0, .4, 2), "Head": wave(1.6 * k, 3.0, 1.0, -3),
              "LeftArm": wave(2.2 * k, 3.0, .8, -6), "RightArm": wave(2.2 * k, 3.0, 1.0, -6), "LeftForeArm": wave(2.5 * k, 3.0, 1.3, -18), "RightForeArm": wave(2.5 * k, 3.0, 1.5, -18)}
    return from_curves(angles, fps, seconds, lambda t: np.stack([0 * t, 0 * t, .004 * k * np.sin(2 * np.pi * t / 3)], 1), size=size)


def jump(fps: float = 60, windup: bool = True, size: float = 1.0) -> dict[str, Any]:
    """Pulo no lugar, com os dois braços iguais: simétrico por natureza."""
    low = {"root": (-.02, 0, -.14), "LeftUpLeg": (0, -62, 0), "RightUpLeg": (0, -62, 0), "LeftLeg": (0, 92, 0), "RightLeg": (0, 92, 0), "LeftFoot": (0, -30, 0),
           "RightFoot": (0, -30, 0), "Spine": (0, 22, 0), "LeftArm": (0, 50, 0), "RightArm": (0, 50, 0)}
    up = {"root": (0, 0, .36), "LeftArm": (0, -160, 0), "RightArm": (0, -160, 0), "Spine": (0, -8, 0), "LeftFoot": (0, 40, 0), "RightFoot": (0, 40, 0)}
    land = {**low, "root": (-.01, 0, -.10), "LeftArm": (0, 10, 0), "RightArm": (0, 10, 0)}
    keys: list[tuple[float, Pose]] = [(0, {}), (.3, {})]
    at = .3
    if windup:
        keys += [(.62, low), (.72, low)]
        at = .72
    keys += [(at + .34, up), (at + .66, land), (at + 1.1, {}), (at + 1.5, {})]
    return act(keys, fps, size=size)


def raise_arms(fps: float = 60, together: bool = True, size: float = 1.0) -> dict[str, Any]:
    """Fala com os braços. `together`: os dois fazem o mesmo, no mesmo instante, várias vezes."""
    def side(arm, out, late):
        s = 1 if arm == "Left" else -1
        return {f"{arm}Arm": (s * out, -30, 0), f"{arm}ForeArm": (0, -70, 0)} if not late else {f"{arm}Arm": (s * 4, -8, 0), f"{arm}ForeArm": (0, -24, 0)}
    keys: list[tuple[float, Pose]] = [(0, {})]
    for k in range(3):
        a, z = .3 + k * .9, .3 + k * .9 + .45
        same = {**side("Left", 45, False), **side("Right", 45, False), "Spine": (0, -4, 0)}
        apart = {**side("Left", 45, k % 2 == 1), **side("Right", 45, k % 2 == 0), "Spine": (0, -4, 12 - 24 * (k % 2)), "Chest": (6 - 12 * (k % 2), 0, 0)}
        keys += [(a, {}), (a + .2, same if together else apart), (z, same if together else apart)]
    keys += [(3.1, {})]
    return act(keys, fps, size=size, lag={} if together else {"LeftArm": .05, "RightForeArm": .06, "Head": .08})


def robot(fps: float = 60, size: float = 1.0) -> dict[str, Any]:
    """Mecânico de propósito: gira uma junta por vez, em velocidade constante, e para em seco."""
    a, b = {"RightArm": (0, -90, 0)}, {"RightArm": (0, -90, 0), "RightForeArm": (0, -90, 0)}
    return act([(0, {}), (.4, {}), (1.0, a), (1.5, a), (2.0, b), (2.6, b)], fps, size=size, ease=lambda t: t)


def trace(fps: float = 60, corners: bool = False) -> dict[str, Any]:
    """O punho direito desenha um círculo no ar; `corners`: um quadrado no mesmo lugar e no mesmo tempo, reto de canto a canto."""
    t, a, b = np.arange(int(round(2 * fps)) + 1) / fps, .16, .14                                       # a e b: braço e antebraço
    go = 4 * np.clip((t - .3) / 1.1, 0, 1)
    if corners:
        spots = np.array([(-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1)]) * .08
        p = np.stack([np.interp(go, range(5), spots[:, k]) for k in (0, 1)], 1)
    else:
        around = np.pi * go / 2 - .75 * np.pi
        p = np.stack([np.cos(around), np.sin(around)], 1) * .113
    p = p + (.17, -.02)                                                                                # à frente do ombro
    d = np.hypot(*p.T)
    near, bend = np.arccos((a * a + d * d - b * b) / (2 * a * d)), np.pi - np.arccos((a * a + b * b - d * d) / (2 * a * b))
    first, second = -np.degrees(np.arctan2(p[:, 0], -p[:, 1]) - near), -np.degrees(bend)
    turns = lambda v: (lambda _t: np.stack([0 * t, v, 0 * t], 1))                                       # noqa: E731
    return from_curves({"RightArm": turns(first), "RightForeArm": turns(second)}, fps, 2.0)
