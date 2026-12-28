"""Lançamentos sintéticos: um movimento contínuo de propósito, e o mesmo com UM defeito plantado por vez.

Servem para provar que o detector acusa o que existe, no canal certo, e se cala quando não há nada. Não são a
animação do jogo: para isso existem as gravações e a receita (`recipe.py`).
"""
from __future__ import annotations

from typing import Any

import numpy as np

from .camera import Camera, magispelll
from .mathx import quat_axis, quat_conj, quat_exp, quat_from_matrix, quat_log, quat_mul, quat_to_matrix, smoothstep, unit
from .track import MotionTrack


FLIGHT_S = 0.52 / 1.5
DROP_S = 0.055 / 1.3
SETTLE_S = 0.17
HOLD = 0.12               # fração do voo em que a carta só segue o gesto
ROUND, LOOP, STEP = 190.0, 220.0, 2.0   # px: quanto cada canto da rota é arredondado, largura da volta e passo do desenho
SLOTS = (np.array([-1.42, -0.94, 0.04]), np.array([0.0, -0.94, 0.04]), np.array([1.42, -0.94, 0.04]))
LYING = np.array([[-1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, -1.0]])   # de costas, topo para longe do jogador

# nome -> o que faz e a unidade do valor
DEFECTS: dict[str, str] = {
    "direction": "a rota sai girada, em graus, em relacao ao gesto",
    "speed": "a rota sai com outra velocidade, em vezes a do gesto",
    "position": "a carta pula de lugar ao soltar, em pixels",
    "rotation": "a carta pula de angulo ao soltar, em graus",
    "spin_rate": "a velocidade de giro muda ao soltar, em graus por segundo",
    "spin_reverse": "a carta se enrola ao contrario antes de girar, em graus",
    "tilt_reverse": "a carta inclinava na mao e volta ao contrario ao soltar, em graus",
    "size": "o tamanho pula ao soltar, em fracao",
    "stretch": "o esticao pula ao soltar, em fracao",
    "bend": "a curvatura pula ao soltar",
    "recoil": "a carta recua contra o gesto antes de ir, em pixels",
    "wrong_side": "a volta sai pelo lado contrario ao do gesto (1 = sim)",
    "teleport": "a carta pula no meio do voo, em pixels",
    "corner": "a rota faz uma quina no meio do voo, em pixels",
    "spin_stop": "o giro para no meio do voo (1 = sim)",
    "stall": "a carta freia no ar antes de mergulhar (1 = para)",
    "slip": "a carta escorrega depois do contato, em metros",
    "final": "a pose final erra o slot, em metros",
}


def _soft(x):
    """De 0 a 1 com velocidade e aceleração nulas nas pontas."""
    x = np.clip(x, 0.0, 1.0)
    return x ** 3 * (10.0 - 15.0 * x + 6.0 * x * x)


def _soft_area(x):
    """Integral de `_soft`."""
    x = np.clip(x, 0.0, 1.0)
    return x ** 4 * (2.5 - 3.0 * x + x * x)


def _after(u):
    """O trecho do voo depois da passagem, de 0 a 1: até lá quem manda é o gesto."""
    return np.clip((u - HOLD) / (1.0 - HOLD), 0.0, 1.0)


def _route(p0, v0, p1, v1, way: int, flight_s: float, u, against: bool) -> np.ndarray:
    """Rota na tela. A forma são retas com os cantos bem arredondados: segue o gesto, sobe por um lado, passa por cima e
    desce no slot. O ritmo vai por fora: a velocidade do gesto se dissolve, a da queda entra no fim e o que falta para
    chegar na hora se espalha no meio."""
    fast, falling = float(np.linalg.norm(v0)), float(np.linalg.norm(v1))
    out = v0 / fast if fast >= 1.0 else unit([0.25 * way, -1.0])
    ahead = p0 + out * (0.055 * fast + ROUND)
    leg = p1[0] + (-LOOP if against else LOOP) * way
    if not 150.0 <= leg <= 930.0:
        leg = 2.0 * p1[0] - leg                        # sem espaço desse lado, passa por dentro
    if (ahead[0] - p1[0]) * np.sign(leg - p1[0]) > LOOP:
        leg = ahead[0]                                 # já está longe o bastante do slot: sobe reto
    top = min(p1[1] - 230.0, ahead[1] - 300.0)
    over = p1 - v1 / falling * (p1[1] - top)
    knots = [p0, ahead, np.array([leg, 0.5 * (ahead[1] + top)]), np.array([leg, over[1]]), over, p1]
    line = []
    for a, b in zip(knots[:-1], knots[1:]):
        w = np.arange(0.0, 1.0, STEP / max(float(np.linalg.norm(b - a)), STEP))[:, None]
        line.append(a + (b - a) * w)
    m = int(ROUND / STEP)
    tail = np.arange(1, m)[:, None] * STEP
    line = np.concatenate([p0 - out * tail[::-1], *line, p1[None], p1 + v1 / falling * tail])
    kernel = np.convolve(np.ones(m), np.ones(m)) / m ** 2
    curve = np.stack([np.convolve(line[:, k], kernel, mode="valid") for k in range(2)], axis=-1)
    along = np.concatenate(([0.0], np.cumsum(np.linalg.norm(np.diff(curve, axis=0), axis=1))))
    gone = 0.8 * (np.clip(u / 0.8, 0.0, 1.0) - _soft_area(u / 0.8))
    come = 0.6 * _soft_area((u - 0.4) / 0.6)
    rest = along[-1] - flight_s * (0.4 * fast + 0.3 * falling)
    gone = flight_s * (fast * gone + falling * come) + rest * _soft(u)
    return np.stack([np.interp(gone, along, curve[:, k]) for k in range(2)], axis=-1)


def _swell(u, a, width):
    """Integral de sin(pi * (u - a) / width) ** 2 a partir de `a`."""
    x = np.clip(u - a, 0.0, width)
    return 0.5 * x - width / (4.0 * np.pi) * np.sin(2.0 * np.pi * x / width)


def _way(gesture, slot: int, x: float) -> int:
    """Lado da volta: o do gesto, se for claro; senão o do slot; no do meio, o lado em que a carta já está."""
    if abs(gesture[0]) >= 420.0:
        return int(np.sign(gesture[0]))
    return (slot - 1) or (1 if x >= 540.0 else -1)


def _slerp(a, b, k):
    b = b if np.dot(a, b) >= 0.0 else -b
    return quat_mul(a, quat_exp(quat_log(quat_mul(quat_conj(a), b)) * np.asarray(k)[..., None]))


def make_throw(
    name: str = "Sintetico_x_1",
    fps: float = 60.0,
    slot: int = 1,
    release_px: tuple[float, float] = (520.0, 1310.0),
    gesture: tuple[float, float] = (0.0, -3300.0),
    spin_rate: float = 0.0,
    flight_s: float = FLIGHT_S,
    drag_s: float | None = None,
    turns: int | None = None,
    defects: dict[str, float] | None = None,
    camera: Camera | None = None,
) -> MotionTrack:
    """`gesture`: velocidade do dedo ao soltar, em px/s. `spin_rate`: giro da carta na mão, em graus por segundo."""
    bad = dict(defects or {})
    unknown = set(bad) - set(DEFECTS)
    if unknown:
        raise KeyError(f"Defeito desconhecido: {', '.join(sorted(unknown))}. Existem: {', '.join(DEFECTS)}")
    cam = camera or magispelll()
    v0 = np.array(gesture, dtype=np.float64)
    speed = float(np.linalg.norm(v0))
    force = min(speed / 3500.0, 1.0)
    p0 = np.array(release_px, dtype=np.float64)
    drag_s = drag_s if drag_s is not None else (0.70 if speed < 1.0 else 0.15)

    slot_side = slot - 1
    way = _way(gesture, slot, release_px[0])
    turns = turns if turns is not None else (2 if force > 0.55 else 1)

    lo = int(np.ceil(-drag_s * fps - 1e-6))
    hi = int(np.floor((flight_s + DROP_S + SETTLE_S) * fps + 1e-6))
    t = np.arange(lo, hi + 1) / float(fps)
    n = len(t)
    drag = t <= 1e-9
    fly = (t > 1e-9) & (t <= flight_s + 1e-9)
    fall = (t > flight_s + 1e-9) & (t < flight_s + DROP_S - 1e-9)
    done = t >= flight_s + DROP_S - 1e-9

    size0, depth0 = 0.36, 2.55
    lean = quat_axis([1.0, 0.0, 0.0], -29.0)
    roll0 = float(np.degrees(np.clip(-v0[0] * 0.0003, -1.3, 1.3)))
    eye = quat_from_matrix(cam.basis)
    q_hand = quat_mul(eye, lean)
    end = SLOTS[slot].copy()
    enter = end + np.array([0.0, 0.0, 1.0])
    fall_v = np.array([0.0, 0.0, -1.0 / DROP_S])

    px = np.zeros((n, 2))
    depth = np.full(n, depth0)
    quats = np.empty((n, 4))
    size = np.full(n, size0)
    corpo = np.ones((n, 2))
    bend = np.zeros(n)
    base_smear = np.ones(n)

    # ---- na mão
    td = t[drag]
    if speed < 1.0:
        start = p0 + np.array([-60.0, 330.0])
        s = np.clip((td + drag_s) / (drag_s - 0.20), 0.0, 1.0)
        px[drag] = start + (p0 - start) * (s ** 3 * (10.0 - 15.0 * s + 6.0 * s * s))[:, None]
    else:
        px[drag] = p0 + v0 * td[:, None]
    roll = roll0 + spin_rate * np.maximum(td, -0.12)
    quats[drag] = quat_mul(q_hand, quat_axis([0.0, 0.0, 1.0], roll))
    hand_corpo = np.array([1.0 - 0.10 * force, 1.0 + 0.22 * force])
    hand_bend = float(np.clip(-v0[1] / 3500.0, -1.0, 1.0) * 0.22)
    corpo[drag] = hand_corpo
    bend[drag] = hand_bend

    # ---- no ar
    p1, d1 = cam.project(enter)
    ahead, ahead_d = cam.project(enter + fall_v * 1e-3)
    v1, w1 = (ahead - p1) * 1e3, (ahead_d - d1) * 1e3
    u = t[fly] / flight_s
    warp = u
    if bad.get("stall"):
        # A carta quase para em 70% do voo e recupera o tempo perdido mergulhando no fim
        warp = u + float(bad["stall"]) * (2.0 * _swell(u, 0.80, 0.20) - _swell(u, 0.50, 0.40))
    s = np.sin(np.pi * _after(warp))
    ease = _soft(_after(warp))
    keep = 1.0 - ease
    turn = np.radians(float(bad.get("direction", 0.0)))
    v_out = np.array([[np.cos(turn), -np.sin(turn)], [np.sin(turn), np.cos(turn)]]) @ v0 * float(bad.get("speed", 1.0))
    route = _route(p0, v_out, p1, v1, way, flight_s, warp, bool(bad.get("wrong_side")))
    side_dir = np.array([1.0, 0.0]) if speed < 1.0 else np.array([-v0[1], v0[0]]) / speed
    if "position" in bad:
        route += side_dir * float(bad["position"]) * keep[:, None]
    if "recoil" in bad:
        back = -v0 / speed if speed >= 1.0 else np.array([0.0, 1.0])
        route += back * float(bad["recoil"]) * (np.sin(np.pi * np.clip(u / 0.25, 0.0, 1.0)) ** 2)[:, None]
    if "teleport" in bad:
        route += np.array([float(bad["teleport"]) * way, 0.0]) * np.where(u >= 0.5, 1.0 - smoothstep(0.5, 1.0, u), 0.0)[:, None]
    if "corner" in bad:
        route += np.array([-float(bad["corner"]) * way, 0.0]) * np.clip(1.0 - np.abs(u - 0.5) / 0.14, 0.0, None)[:, None]
    px[fly] = route
    depth[fly] = depth0 * keep + d1 * ease + w1 * flight_s * warp ** 4 * (warp - 1.0)

    turned = smoothstep(HOLD, 1.0, warp)
    if bad.get("spin_stop"):
        turned = 0.5 * (smoothstep(HOLD, 0.45, u) + smoothstep(0.62, 1.0, u))
    rate = float(spin_rate) + float(bad.get("spin_rate", 0.0))
    spin = roll0 * keep - way * 360.0 * turns * turned + rate * flight_s * (warp - 3.0 * warp ** 3 + 2.0 * warp ** 4)
    if "rotation" in bad:
        spin = spin + float(bad["rotation"]) * keep
    if "spin_reverse" in bad:
        spin = spin + way * float(bad["spin_reverse"]) * np.sin(np.pi * np.clip(u / 0.36, 0.0, 1.0)) ** 2
    goal = quat_from_matrix(LYING)
    face = quat_mul(goal, quat_axis([0.0, 1.0, 0.0], -180.0 * way))
    over = 180.0 * way * smoothstep(0.12, 0.55, warp)
    quats[fly] = quat_mul(quat_mul(_slerp(q_hand, face, ease), quat_axis([0.0, 0.0, 1.0], spin)), quat_axis([0.0, 1.0, 0.0], over))
    if "tilt_reverse" in bad:
        # Inclina na mao por 120 ms, no ritmo que daria esses graus em 80 ms; solta, desfaz o mesmo tanto em 80 ms
        back = float(bad["tilt_reverse"])
        sway = np.where(drag, back * np.maximum(t, -0.12) / 0.08, 0.0)
        sway[fly] = -back * np.sin(np.pi * np.clip(0.5 * t[fly] / 0.08, 0.0, 1.0)) ** 2
        quats = quat_mul(quat_axis(cam.basis[:, 0], sway), quats)
    seen = (size0 / depth0) * keep + (1.0 / d1) * ease
    seen = seen * (1.0 + 0.22 * s * s) * (1.0 + float(bad.get("size", 0.0)) * keep)
    size[fly] = seen * depth[fly]
    kept = 1.0 - smoothstep(0.0, 0.45, u)
    corpo[fly] = 1.0 + (hand_corpo - 1.0) * kept[:, None]
    if "stretch" in bad:
        corpo[fly] += np.array([-0.6, 1.0]) * float(bad["stretch"]) * keep[:, None]
    bend[fly] = hand_bend * kept + 0.22 * s ** 3 * np.cos(2.0 * np.pi * warp) + float(bad.get("bend", 0.0)) * keep
    base_smear[fly] = 1.0 + (0.22 + 0.20 * force) * smoothstep(0.10, 0.50, u) * (1.0 - smoothstep(0.80, 1.0, u))

    pos = cam.unproject(px, depth)

    # ---- queda e pouso
    pos[fall] = enter + fall_v * (t[fall] - flight_s)[:, None]
    pos[done] = end
    if "slip" in bad:
        gone = np.clip((t[done] - flight_s - DROP_S) / 0.10, 0.0, 1.0)
        pos[done] += np.array([1.0, 0.0, 0.0]) * float(bad["slip"]) * (1.0 - smoothstep(0.0, 1.0, gone))[:, None]
    if "final" in bad:
        pos[done] += np.array([float(bad["final"]), 0.0, 0.0])
    rest = fall | done
    quats[rest] = goal
    size[rest] = 1.0
    if np.any(done):
        td = np.clip((t[done] - flight_s - DROP_S) / SETTLE_S, 0.0, 1.0)
        corpo[done] = 1.0 + np.array([0.40, 0.28]) * ((1.0 - td) ** 3)[:, None]

    base = quat_to_matrix(quats) * size[:, None, None]
    # Esticão no sentido do voo, como o jogo faz: a normal da carta não muda
    vel = unit(np.gradient(pos, t, axis=0))
    thin = 1.0 / np.sqrt(base_smear)
    for k in range(2):
        col = base[:, :, k]
        base[:, :, k] = col * thin[:, None] + vel * (np.sum(vel * col, axis=1) * (base_smear - thin))[:, None]

    lag = 0.015
    finger = np.where((t <= 0.0)[:, None], px + v0 * lag + np.array([0.0, 70.0]), p0 + v0 * lag + np.array([0.0, 70.0]))
    return MotionTrack(
        name=name,
        t=t - t[0],
        pos=pos,
        base=base,
        cut=int(np.sum(drag)),
        corpo=corpo,
        bend=bend,
        finger=finger,
        camera=cam,
        end_pos=end,
        end_base=LYING.copy(),
        meta={
            "origem": "sintetico", "grupo": "Sintetico", "slot": slot, "lado_do_slot": slot_side,
            "defeitos": {k: float(v) for k, v in bad.items()},
        },
    )


def random_gesture(rng: np.random.Generator) -> dict[str, Any]:
    """Um gesto qualquer que um jogador faria: de parado a puxão forte, para cima e para os lados."""
    force = float(rng.uniform(0.0, 1.0)) if rng.random() > 0.2 else 0.0
    force = 0.0 if force < 0.15 else force
    heading = np.radians(float(rng.uniform(-140.0, -40.0)))
    slot = int(rng.integers(0, 3))
    gesture = (3500.0 * force * float(np.cos(heading)), 3500.0 * force * float(np.sin(heading)))
    drift = 0.09 * gesture[0]                           # sala para a carta frear de lado sem sair da tela
    x = float(rng.uniform(max(330.0, 330.0 - drift), min(750.0, 750.0 - drift)))
    # Na mão a carta já gira para o lado em que vai girar no ar
    return {
        "slot": slot,
        "release_px": (x, float(rng.uniform(1120.0, 1480.0))),
        "gesture": gesture,
        "spin_rate": -_way(gesture, slot, x) * float(rng.uniform(0.0, 90.0)) if force > 0.0 else 0.0,
    }
