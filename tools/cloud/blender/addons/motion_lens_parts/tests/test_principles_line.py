"""Linha de ação, contraste entre poses e espelhamento: bonecos em vários fps, sem Blender. Roda sozinho com python -X utf8."""
from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from motion_lens_parts.principles import line                                                                       # noqa: E402
from motion_lens_parts.principles.clip import Clip, View, from_joints, ortho, rigid                                       # noqa: E402
from motion_lens_parts.principles.poses import find_poses                                                           # noqa: E402
from motion_lens_parts.tests import boneco                                                                          # noqa: E402

RATES = (12, 24, 30, 60, 120)
ACTION = {"acao": True}

BACK = {"root": (-.05, 0, -.03), "RightArm": (12, 55, 0), "RightForeArm": (0, -100, 0), "LeftArm": (0, -60, 0), "LeftForeArm": (0, -60, 0),
        "Hips": (0, -8, -12), "Spine": (0, -14, -14), "Chest": (0, -12, -14), "LeftUpLeg": (0, -25, 0), "LeftLeg": (0, 30, 0), "RightLeg": (0, 25, 0)}
HIT = {"root": (.10, 0, -.06), "RightArm": (0, -105, 0), "RightForeArm": (0, 0, 0), "LeftArm": (-10, 40, 0), "LeftForeArm": (0, -90, 0), "Hips": (0, 12, 12),
       "Spine": (0, 16, 14), "Chest": (0, 14, 14), "LeftUpLeg": (0, -55, 0), "LeftLeg": (0, 60, 0), "RightUpLeg": (0, 30, 0)}


def part(pose: dict, k: float) -> dict:
    """Uma fração do caminho entre a pose neutra e esta."""
    rest = lambda b: np.array(boneco.STAND.get(b, (0, 0, 0)), float)                                               # noqa: E731
    return {b: tuple(rest(b) + k * (np.array(v, float) - rest(b))) for b, v in pose.items()}


def clip_of(data: dict, chains: dict | None = None, **contract) -> Clip:
    return from_joints(data, chains=chains or boneco.CHAINS, contract=contract)


def on_threes(data: dict) -> dict:
    """8 desenhos por segundo, segurados."""
    hold = max(1, round(data["fps"] / 8))
    rows = np.arange(len(data["heads"])) // hold * hold
    return {**data, **{k: data[k][rows] for k in ("heads", "tails", "turns")}}


def shaken(data: dict, size: float = .0018) -> dict:
    rng = np.random.default_rng(3)
    return {**data, **{k: data[k] + rng.normal(0, size, data[k].shape) for k in ("heads", "tails")}}


def strike(fps: float, back: dict = BACK, hit: dict = HIT, times=(.1, .25, .35, .43, .65, 1.0, 1.1)) -> dict:
    a, b, c, d, e, f, g = times
    return boneco.act([(0, {}), (a, {}), (b, back), (c, back), (d, hit), (e, hit), (f, {}), (g, {})], fps)


def spun(data: dict, angle: float, a: float, b: float) -> dict:
    """O mesmo movimento com o corpo inteiro girando em torno da vertical entre os instantes a e b."""
    t = np.arange(len(data["heads"])) / data["fps"]
    q = boneco.turn(np.stack([0 * t, 0 * t, angle * boneco.smooth(np.clip((t - a) / (b - a), 0, 1))], 1))
    return {**data, "heads": np.einsum("nij,nbj->nbi", q, data["heads"]), "tails": np.einsum("nij,nbj->nbi", q, data["tails"]),
            "turns": np.einsum("nij,nbjk->nbik", q, data["turns"])}


def upright(fps: float) -> dict:
    """Soco só de um braço: o corpo não participa."""
    arm = {"RightArm": (0, -85, 0), "RightForeArm": (0, -8, 0)}
    return boneco.act([(0, {}), (.2, {}), (.35, arm), (.65, arm), (.9, {}), (1.1, {})], fps)


def cheer(fps: float, late: float = 0.0, gain: float = 1.0) -> dict:
    """Os dois braços sobem pelos lados e descem, duas vezes."""
    up = lambda t: .5 - .5 * np.cos(2 * np.pi * np.clip(t, 0, 2))                                                  # noqa: E731
    side = lambda s, late, k: (lambda t: np.stack([s * (8 + 130 * k * up(t - late)), 0 * t, 0 * t], 1))             # noqa: E731
    bend = lambda s, late: (lambda t: np.stack([s * (10 + 30 * up(t - late)), 0 * t, 0 * t], 1))                    # noqa: E731
    return boneco.from_curves({"LeftArm": side(1, 0, 1), "RightArm": side(-1, late, gain), "LeftForeArm": bend(1, 0), "RightForeArm": bend(-1, late)}, fps, 2.0)


def slow_raise(fps: float, late: float = 0.0) -> dict:
    up = lambda t: .5 - .5 * np.cos(np.pi * np.clip(t / 1.5, 0, 1))                                                # noqa: E731
    side = lambda s, late: (lambda t: np.stack([s * (10 + 85 * up(t - late)), 0 * t, 0 * t], 1))                    # noqa: E731
    return boneco.from_curves({"LeftArm": side(1, 0), "RightArm": side(-1, late)}, fps, 2.0)


def push(fps: float) -> dict:
    """Empurra com as duas mãos separadas, que se abrem no caminho."""
    near = {"LeftArm": (30, 20, 0), "RightArm": (-30, 20, 0), "LeftForeArm": (0, -120, 0), "RightForeArm": (0, -120, 0)}
    far = {"LeftArm": (4, -88, 0), "RightArm": (-4, -88, 0), "LeftForeArm": (0, -5, 0), "RightForeArm": (0, -5, 0), "Hips": (0, 10, 0)}
    return boneco.act([(0, {}), (.25, near), (.35, near), (.45, far), (.7, far), (1.1, {})], fps)


def hammer(fps: float) -> dict:
    """Marreta com as duas mãos no mesmo cabo."""
    high = {"LeftArm": (-32, -165, 0), "RightArm": (32, -165, 0), "Hips": (0, -8, 0), "Spine": (0, -14, 0), "Chest": (0, -12, 0)}
    low = {"LeftArm": (-32, -60, 0), "RightArm": (32, -60, 0), "Hips": (0, 22, 0), "Spine": (0, 24, 0), "Chest": (0, 20, 0),
           "LeftUpLeg": (0, -40, 0), "LeftLeg": (0, 40, 0)}
    rest = {"LeftArm": (-32, -30, 0), "RightArm": (32, -30, 0)}
    return boneco.act([(0, rest), (.3, high), (.45, high), (.55, low), (.8, low), (1.2, rest)], fps)


def run(fps: float) -> dict:
    w = boneco.wave
    knee = lambda s: (lambda t: np.stack([0 * t, 40 + 50 * np.clip(s * np.cos(2 * np.pi * t / .6), 0, None), 0 * t], 1))                 # noqa: E731
    return boneco.from_curves({"LeftUpLeg": w(45, .6, np.pi), "RightUpLeg": w(45, .6), "LeftLeg": knee(1), "RightLeg": knee(-1),
                               "LeftArm": w(50, .6), "RightArm": w(50, .6, np.pi), "LeftForeArm": w(0, 1, 0, -90), "RightForeArm": w(0, 1, 0, -90),
                               "Hips": w(0, 1, 0, 12), "Spine": w(14, .6, 0, 0, 2)}, fps, 1.2)


# ---------------------------------------------------------------- bicho: corpo de três elos, cauda atrás e duas orelhas

HAT = {"Base": (None, (0, 0, .1), (0, 0, .12)), "Meio": ("Base", (0, 0, .12), (0, 0, .12)), "Ponta": ("Meio", (0, 0, .12), (0, 0, .16))}
HAT |= {f"Cauda{k}": ("Base", (0, 0, 0), (-.09, 0, 0)) if k == 0 else (f"Cauda{k - 1}", (-.09, 0, 0), (-.09, 0, 0)) for k in range(5)}
EARS = {f"{side}Orelha{k}": ("Ponta" if k == 0 else f"{side}Orelha{k - 1}", (0, s * .08, .05) if k == 0 else (0, 0, .08), (0, 0, .08))
        for side, s in (("Left", 1), ("Right", -1)) for k in range(3)}
HAT_CHAINS = {"Spine": ("Base", "Meio", "Ponta"), "Tail": tuple(f"Cauda{k}" for k in range(5))}
EAR_CHAINS = {**HAT_CHAINS, **{f"Chain_{side}Orelha": tuple(f"{side}Orelha{k}" for k in range(3)) for side in ("Left", "Right")}}


def hat(keys: list, fps: float, wag: float = 18, ears: bool = False, late: float = 0.0) -> dict:
    bones = {**HAT, **EARS} if ears else HAT
    t = np.arange(int(round(keys[-1][0] * fps)) + 1) / fps
    angles, root = boneco.pose_curves(keys, t, bones, lag={b: late for b in bones if b.startswith("Right")})
    for k in range(5):
        angles[f"Cauda{k}"] = angles[f"Cauda{k}"] + np.stack([0 * t, wag * np.sin(2 * np.pi * t / .9 - .7 * k), 0 * t], 1)
    return {"fps": float(fps), **boneco.joints(angles, root, bones)}


def curl(base: float, bend: float) -> dict:
    return {"Base": (0, base, 0), "Meio": (0, bend / 2, 0), "Ponta": (0, bend / 2, 0)}


def hat_attack(fps: float) -> dict:
    back, whip = curl(-22, -60), curl(35, 70)
    return hat([(0, {}), (.1, {}), (.25, back), (.35, back), (.43, whip), (.6, whip), (.95, {}), (1.05, {})], fps)


def hat_tail(fps: float, tip: float = 0) -> dict:
    fold = {"Ponta": (0, tip, 0)}
    lash = {**fold, **{f"Cauda{k}": (0, 45, 0) for k in range(5)}}
    return hat([(0, fold), (.1, fold), (.3, lash), (.6, lash), (1.0, fold)], fps, wag=0)


def hat_ears(fps: float, late: float = 0.0) -> dict:
    pose = lambda a: {f"{side}Orelha{k}": (-s * a * (1 if k == 0 else .3), 0, 0)                                   # noqa: E731
                      for side, s in (("Left", 1), ("Right", -1)) for k in range(3)}
    return hat([(0, pose(10)), (.3, pose(80)), (.6, pose(80)), (1.2, pose(10))], fps, ears=True, late=late)


def tube(angles: list[float]):
    """Cilindro dobrado em arco: uma malha sem ossos."""
    z, a = (g.ravel() for g in np.meshgrid(np.linspace(0, 1, 40), np.linspace(0, 2 * np.pi, 24, endpoint=False)))
    x, y = .15 * np.cos(a), .15 * np.sin(a)
    i = np.arange(24 * 40).reshape(24, 40)
    j = np.roll(i, -1, 0)
    tris = np.concatenate([np.stack([p.ravel() for p in q], 1) for q in ((i[:, :-1], j[:, :-1], i[:, 1:]), (j[:, :-1], j[:, 1:], i[:, 1:]))])

    def at(row: int):
        q = np.radians(angles[row])
        verts = np.stack([x, y, z], 1) if q == 0 else np.stack([x, 1 / q - (1 / q - y) * np.cos(z * q), (1 / q - y) * np.sin(z * q)], 1)
        return verts, tris, np.zeros(len(verts), int)
    return at


def moved(clip: Clip, scale: float = 1.0, turn: float = 0.0) -> Clip:
    c, s = np.cos(np.radians(turn)), np.sin(np.radians(turn))
    m = np.array([[c, -s, 0], [s, c, 0], [0, 0, 1.0]])
    return Clip(clip.fps, clip.names, clip.parents, clip.heads @ m.T * scale, clip.tails @ m.T * scale, m @ clip.turns, clip.chains, contract=clip.contract)


def kinds(result: dict) -> list[str]:
    return [a["tipo"] for a in result["alertas"]]


def arms(result: dict) -> dict:
    return next(e for e in result["medidas"]["espelhamento"] if "LeftArm" in e["par"])


class Curve(unittest.TestCase):
    def test_arcs(self):
        for angle, expected in ((0, 0), (20, 19.9), (60, 58.4), (120, 108), (180, 141)):
            q = np.radians(max(angle, 1e-6))
            u = np.linspace(0, q, 60)
            f = line.fit(np.stack([(1 - np.cos(u)) / q, 0 * u, np.sin(u) / q], 1)[None])
            self.assertAlmostEqual(np.linalg.norm(f["C"]), expected, delta=.7, msg=angle)
            self.assertLess(np.linalg.norm(f["S"]), .1)
            self.assertAlmostEqual(f["lean"][0], angle / 2, delta=.2)

    def test_s_curve(self):
        z = np.linspace(0, 1, 60)
        f = line.fit(np.stack([.05 * np.sin(2 * np.pi * z), 0 * z, z], 1)[None])
        self.assertGreater(np.linalg.norm(f["S"]), 20)
        self.assertLess(np.linalg.norm(f["C"]), 1)

    def test_neutral_body_is_straight(self):
        data = boneco.idle(24, 1, alive=False)
        got = line.analyze(clip_of(data))
        self.assertLess(got["medidas"]["linha_de_acao"]["C"]["max"], line.limit("reta"))
        self.assertLess(got["medidas"]["linha_de_acao"]["inclinacao"]["max"], line.limit("vertical"))
        self.assertEqual(got["alertas"], [])

    def test_mesh_without_bones(self):
        bends = [0, 20, 60, 120]
        clip = rigid(np.zeros((4, 3)), 24, mesh=tube(bends))
        found = line.lines(clip, np.tile(np.eye(3), (4, 1, 1)))
        for got, expected in zip(np.linalg.norm(found["shown"]["C"], axis=1), (0, 17.8, 52.5, 99.2)):
            self.assertAlmostEqual(got, expected, delta=1)
        for got, expected in zip(found["shown"]["lean"], (0, 10, 30, 60)):
            self.assertAlmostEqual(got, expected, delta=.5)

    def test_line_runs_through_numbered_siblings_and_tail(self):
        pose = curl(5, 30)
        clip = clip_of(hat([(0, pose), (1, pose)], 24, wag=0), HAT_CHAINS)
        rows = Clip(24, clip.names, [-1 if n == "Base" else 0 for n in clip.names], clip.heads, clip.tails, clip.turns,
                    {"Chain_Copa": ("Base", "Meio", "Ponta")})
        one, two = (line.analyze(c)["medidas"]["linha_de_acao"]["C"]["max"] for c in (clip, rows))
        self.assertEqual(one, two)
        tip = np.array([(-.09 * k, 0, 0) for k in range(6)]) + clip.tail("Ponta")[:, None]
        heads, tails = clip.heads.copy(), clip.tails.copy()
        for k in range(5):
            b = clip.index(f"Cauda{k}")
            heads[:, b], tails[:, b] = tip[:, k], tip[:, k + 1]
        parents = [clip.index("Ponta") if n == "Cauda0" else p for n, p in zip(clip.names, clip.parents)]
        crown = Clip(24, clip.names, parents, heads, tails, clip.turns, HAT_CHAINS)
        self.assertEqual(line.main_chain(crown), HAT_CHAINS["Spine"] + HAT_CHAINS["Tail"])
        self.assertEqual(line.main_chain(clip), HAT_CHAINS["Spine"])


class Camera(unittest.TestCase):
    def test_long_neck_on_a_body_with_another_name(self):
        """Sem "Spine", a linha também segue pela corrente que nasce na ponta do corpo: quem curva o pescoço não está rijo."""
        neck = [f"Copa{k}" for k in range(5)]
        bones = {"Base": (None, (0, 0, 0), (0, 0, .2)), "Meio": ("Base", (0, 0, .2), (0, 0, .2)),
                 **{n: (neck[k - 1] if k else "Meio", (0, 0, .15 if k else .2), (0, 0, .15)) for k, n in enumerate(neck)}}
        ahead, back = ({n: (0, a, 0) for n in neck} for a in (12, -12))
        for fps in RATES:
            t = np.arange(2 * fps + 1) / fps
            data = {"fps": fps, **boneco.joints(*boneco.pose_curves([(0, {}), (.3, {}), (.6, ahead), (1, ahead), (1.2, back), (1.6, back), (2, {})], t, bones), bones)}
            for body in ("Spine", "Chain_Corpo"):
                clip = clip_of(data, {body: ("Base", "Meio"), "Tail": tuple(neck)}, **ACTION)
                self.assertEqual(line.main_chain(clip), ("Base", "Meio", *neck))
                for poses in (None, find_poses(clip)):
                    got = line.analyze(clip, poses)
                    self.assertEqual(got["alertas"], [], (fps, body))
                    self.assertGreater(got["medidas"]["linha_de_acao"]["C"]["max"], 40)

    def test_curve_seen_and_hidden(self):
        flat = lambda pose: {b: (0, v[1], 0) if b != "root" else v for b, v in pose.items()}                       # noqa: E731
        data = strike(24, flat(BACK), flat(HIT))
        seen, hidden = [], []
        for ahead, out in (((0, 1, 0), seen), ((1, 0, 0), hidden)):
            clip = from_joints(data, chains=boneco.CHAINS, view=ortho(ahead, (0, 0, .5), 2, fixed=True))
            out += [p for p in line.analyze(clip)["medidas"]["linha_de_acao"]["poses"] if p["C"] >= 20]
        self.assertTrue(seen)
        for p, q in zip(seen, hidden):
            self.assertAlmostEqual(p["C_tela"], p["C"], delta=.1 * p["C"])
            self.assertFalse(p["curva_escondida"])
            self.assertLess(q["C_tela"], q["C"])
        self.assertTrue(any(q["curva_escondida"] for q in hidden))

    def test_resolution_and_span_do_not_matter(self):
        got = [line.analyze(from_joints(strike(24), chains=boneco.CHAINS, view=ortho((.3, 1, -.1), (0, 0, .5), span, w, h, True)))["medidas"]
               for span, w, h in ((2, 1000, 1000), (6, 1920, 1080))]
        self.assertAlmostEqual(got[0]["linha_de_acao"]["C_tela"]["max"], got[1]["linha_de_acao"]["C_tela"]["max"], delta=.2)
        self.assertAlmostEqual(got[0]["contraste_de_pose"]["d_silhueta_max"], got[1]["contraste_de_pose"]["d_silhueta_max"], delta=.01)

    def test_perspective(self):
        lens = np.array([[2, 0, 0, 0], [0, 0, 2, -1], [0, 1, 0, 6], [0, 1, 0, 6.0]])                               # 6 corpos atrás, olhando para +Y
        behind = lens @ np.array([[1, 0, 0, 0], [0, 1, 0, -20], [0, 0, 1, 0], [0, 0, 0, 1.0]])
        near, far, lost = (line.analyze(from_joints(strike(24), chains=boneco.CHAINS, view=v))["medidas"]
                           for v in (View(lens, 1000, 1000), ortho((0, 1, 0), (0, 0, .5), 2, fixed=True), View(behind, 1000, 1000)))
        self.assertAlmostEqual(near["linha_de_acao"]["C_tela"]["max"], far["linha_de_acao"]["C_tela"]["max"], delta=4)
        self.assertAlmostEqual(near["contraste_de_pose"]["d_silhueta_max"], far["contraste_de_pose"]["d_silhueta_max"], delta=.05)
        self.assertNotIn("C_tela", lost["linha_de_acao"])

    def test_three_quarter_view_lowers_twinning(self):
        for ahead, level in (((-1, 0, 0), "alerta"), ((-1, .9, 0), "aviso")):
            clip = from_joints(cheer(24), chains=boneco.CHAINS, view=ortho(ahead, (0, 0, .5), 2, fixed=True))
            twin = [a for a in line.analyze(clip)["alertas"] if a["tipo"] == "membros_espelhados"]
            self.assertEqual([a["nivel"] for a in twin], [level])


class Contrast(unittest.TestCase):
    def test_full_punch_is_clean(self):
        for data in (strike, lambda f: shaken(strike(f)), lambda f: on_threes(strike(f))):
            for fps in RATES:
                got = line.analyze(clip_of(data(fps), acao=True))
                self.assertEqual(got["alertas"], [], fps)
                self.assertGreater(got["medidas"]["contraste_de_pose"]["d_pose_max"], 40)
                self.assertTrue(any(p["inverte"] for p in got["medidas"]["contraste_de_pose"]["pares"]), fps)

    def test_two_frame_windup(self):
        for fps in RATES:
            got = line.analyze(clip_of(strike(fps, times=(0.0001, .033, .034, .083, .25, .5, .6)), acao=True))
            self.assertEqual(got["alertas"], [], fps)

    def test_timid_punch(self):
        weak = lambda f: strike(f, part(BACK, .2), part(HIT, .25))                                                 # noqa: E731
        for fps in RATES:
            got = line.analyze(clip_of(weak(fps), acao=True))
            self.assertEqual(kinds(got).count("poses_timidas"), 1, fps)
            self.assertNotIn("poses_timidas", kinds(line.analyze(clip_of(weak(fps)))))
        self.assertEqual(kinds(line.analyze(clip_of(weak(24), acao=True, ciclo=True))), [])

    def test_timid_without_chains(self):
        weak = strike(24, part(BACK, .2), part(HIT, .25))
        got = line.analyze(from_joints(weak, contract=ACTION))["alertas"]
        self.assertEqual([a["tipo"] for a in got], ["poses_timidas"])
        self.assertNotIn("menos muda", got[0]["corrigir"])
        self.assertIn("menos muda", line.analyze(clip_of(weak, **ACTION))["alertas"][0]["corrigir"])

    def test_turning_body_is_another_drawing(self):
        """Sem câmera, o giro do corpo entre as poses conta na silhueta."""
        for fps in RATES:
            data = strike(fps, part(BACK, .2), part(HIT, .25))
            self.assertEqual(kinds(line.analyze(clip_of(data, **ACTION))), ["poses_timidas"], fps)
            self.assertEqual(line.analyze(clip_of(spun(data, 360, .1, .5), **ACTION))["alertas"], [], fps)

    def test_reason_for_not_judging_timid_poses(self):
        weak = strike(24, part(BACK, .2), part(HIT, .25))
        for contract, reason in (({}, "declarada"), ({"acao": True, "ciclo": True}, "ciclo")):
            self.assertIn(reason, line.analyze(clip_of(weak, **contract))["nao_avaliado"]["poses_timidas"])
        self.assertIn("poses_timidas", line.analyze(clip_of(boneco.idle(24), **ACTION))["nao_avaliado"])

    def test_camera_that_does_not_see_the_body(self):
        blind = View(np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, 1, 0, -20], [0, 1, 0, -20.0]]), 100, 100)
        for view, name in ((blind, "a maior de quatro"), (ortho((0, 1, 0), (0, 0, .5), fixed=True), "câmera")):
            got = line.analyze(from_joints(strike(24), chains=boneco.CHAINS, view=view))["medidas"]["contraste_de_pose"]
            self.assertEqual(got["vista"], name)

    def test_mesh_silhouette_agrees_with_capsules(self):
        data = strike(24)
        clip = clip_of(data)
        ring = np.linspace(0, 2 * np.pi, 8, endpoint=False)

        def mesh(row):
            verts, tris = [], []
            for b, name in enumerate(clip.names):
                a, z = clip.heads[row, b], clip.tails[row, b]
                along = (z - a) / np.linalg.norm(z - a)
                u = np.cross(along, (.3, .5, .8))
                u /= np.linalg.norm(u)
                r = (.07 if name in boneco.CHAINS["Spine"] else .035) * clip.size
                disc = r * (np.cos(ring)[:, None] * u + np.sin(ring)[:, None] * np.cross(along, u))
                i = np.arange(8) + 16 * b
                j = np.roll(i, -1)
                verts += [a + disc - along * r / 2, z + disc + along * r / 2]
                tris += [np.stack([i, j, i + 8], 1), np.stack([j, j + 8, i + 8], 1)]
            return np.concatenate(verts), np.concatenate(tris), np.zeros(16 * len(clip.names), int)
        solid = from_joints(data, chains=boneco.CHAINS, mesh=mesh)
        one, two = (line.analyze(c)["medidas"]["contraste_de_pose"] for c in (clip, solid))
        self.assertEqual((one["por"], two["por"]), ("ossos", "malha"))
        for p, q in zip(one["pares"], two["pares"]):
            self.assertAlmostEqual(p["d_silhueta"], q["d_silhueta"], delta=.07)

    def test_repeated_declared_poses(self):
        data = boneco.act([(0, {}), (.3, HIT), (.5, HIT), (.8, {**HIT, "Head": (0, 0, 20)}), (1, {**HIT, "Head": (0, 0, 20)}), (1.4, {})], 24)
        rows = [0, 9, 22, 33]
        got = [a for a in line.analyze(clip_of(data, poses_chave=rows))["alertas"] if a["tipo"] == "poses_repetidas"]
        self.assertEqual([a["pares"] for a in got], [[[9, 22]]])
        held = [0, 9, {"quadro": 22, "segura": True}, 33]
        self.assertNotIn("poses_repetidas", kinds(line.analyze(clip_of(data, poses_chave=held))))
        self.assertIn("poses_repetidas", line.analyze(clip_of(data))["nao_avaliado"])
        self.assertNotIn("poses_repetidas", kinds(line.analyze(clip_of(data, poses_chave=[9, 9, 33]))))


class Stiff(unittest.TestCase):
    def test_arm_only_punch(self):
        for fps in RATES:
            for contract, level in ((ACTION, "alerta"), ({}, "aviso")):
                got = line.analyze(clip_of(upright(fps), **contract))
                self.assertEqual([(a["tipo"], a["nivel"], a["sempre_reta"]) for a in got["alertas"]], [("linha_rija", level, True)], fps)
                self.assertTrue(.33 <= got["alertas"][0]["segundo"] <= .52)

    def test_excuses(self):
        arm = {"RightArm": (0, -85, 0)}
        lean = {**arm, "Hips": (0, 15, 0)}
        short = lambda pose, hold: boneco.act([(0, {}), (.2, {}), (.3, pose), (.3 + hold, pose), (.7 + hold, {}), (1.0 + hold, {})], 60)     # noqa: E731
        self.assertEqual(kinds(line.analyze(clip_of(short(arm, .4), acao=True))), ["linha_rija"])
        self.assertEqual(kinds(line.analyze(clip_of(short(arm, .04), acao=True))), [])
        self.assertEqual(kinds(line.analyze(clip_of(short(lean, .4), acao=True))), [])
        self.assertEqual(kinds(line.analyze(clip_of(short(arm, .4), acao=True, mecanico=True))), [])
        self.assertEqual(kinds(line.analyze(clip_of(short(arm, .4), acao=True, ciclo=True))), [])

    def test_rising_and_straightening(self):
        slouch = {"Hips": (0, 14, 0), "Spine": (0, 18, 0), "Chest": (0, 14, 0)}
        tall = {"RightArm": (0, -85, 0)}
        data = boneco.act([(0, slouch), (.2, slouch), (.4, tall), (.8, tall), (1.1, slouch), (1.3, slouch)], 24)
        self.assertEqual(kinds(line.analyze(clip_of(data, acao=True))), [])
        for fps in RATES:
            self.assertNotIn("linha_rija", kinds(line.analyze(clip_of(boneco.jump(fps), acao=True))))

    def test_body_that_stretched_to_get_there(self):
        """Levantar-se de um agachamento ou do chão usa o corpo, mesmo com o tronco reto na chegada."""
        low = {"root": (0, 0, -.14), "LeftUpLeg": (0, -62, 0), "RightUpLeg": (0, -62, 0), "LeftLeg": (0, 92, 0), "RightLeg": (0, 92, 0)}
        lying, point = {"root": (0, 0, -.45), "Hips": (0, -85, 0)}, {"RightArm": (0, -100, 0)}
        for fps in RATES:
            crouch = boneco.act([(0, low), (.3, low), (.6, {}), (1.1, {}), (1.5, low), (1.8, low)], fps)
            rise = boneco.act([(0, lying), (.3, lying), (1.2, {}), (1.8, point), (2.4, point)], fps)
            for data in (crouch, rise):
                self.assertNotIn("linha_rija", kinds(line.analyze(clip_of(data, **ACTION))), fps)

    def test_hat(self):
        for fps in RATES:
            got = line.analyze(clip_of(hat_attack(fps), HAT_CHAINS, acao=True))
            self.assertEqual(got["alertas"], [], fps)
            self.assertTrue(any(p["inverte"] for p in got["medidas"]["contraste_de_pose"]["pares"]))
            self.assertEqual(kinds(line.analyze(clip_of(hat_tail(fps), HAT_CHAINS, acao=True))), ["linha_rija"], fps)
            self.assertEqual(line.analyze(clip_of(hat_tail(fps, 70), HAT_CHAINS, acao=True))["alertas"], [], fps)


class Twins(unittest.TestCase):
    def twin(self, data: dict, chains: dict | None = None, **contract) -> list[dict]:
        return [a for a in line.analyze(clip_of(data, chains, **contract))["alertas"] if a["tipo"] == "membros_espelhados"]

    def test_cheer(self):
        for data in (cheer, lambda f: shaken(cheer(f)), lambda f: on_threes(cheer(f))):
            for fps in RATES:
                result = line.analyze(clip_of(data(fps)))
                got = arms(result)
                self.assertGreaterEqual(got["razao"], .85, fps)
                self.assertAlmostEqual(got["atraso_s"], 0, delta=.01)
                self.assertEqual([a["nivel"] for a in result["alertas"] if a["tipo"] == "membros_espelhados"], ["alerta"], fps)

    def test_one_frame_late_is_clean(self):
        for fps in RATES:
            data = cheer(fps, .042)
            self.assertAlmostEqual(arms(line.analyze(clip_of(data)))["atraso_s"], .042, delta=.004, msg=fps)
            self.assertEqual(self.twin(data), [], fps)

    def test_only_the_lag_clears_a_slow_raise(self):
        for fps in RATES:
            got = arms(line.analyze(clip_of(slow_raise(fps, .083))))
            self.assertAlmostEqual(got["atraso_s"], .083, delta=.01, msg=fps)
            self.assertEqual(self.twin(slow_raise(fps, .083)), [], fps)
            self.assertEqual(len(self.twin(slow_raise(fps))), 1, fps)

    def test_less_amplitude_on_one_side(self):
        for fps in RATES:
            self.assertLess(arms(line.analyze(clip_of(cheer(fps, gain=.78))))["razao"], .6, fps)
            self.assertEqual(self.twin(cheer(fps, gain=.78)), [], fps)

    def test_push_with_separate_hands(self):
        for fps in RATES:
            self.assertEqual(len(self.twin(push(fps))), 1, fps)

    def test_reasons_to_be_equal(self):
        for fps in RATES:
            for data in (boneco.jump(fps), on_threes(boneco.jump(fps)), boneco.jump(fps, windup=False), hammer(fps)):
                result = line.analyze(clip_of(data))
                got = arms(result)
                self.assertNotIn("membros_espelhados", kinds(result), fps)
                self.assertTrue(got["trechos"] and {t["dispensa"] for t in got["trechos"]} <= {"voo", "maos_ligadas"}, (fps, got))

    def test_trembling_is_not_a_gesture(self):
        """Tremer, ofegar e rir somam caminho, mas os braços quase não saem do lugar."""
        for fps in RATES:
            for size, period in ((2.5, .12), (4, .4), (5, .5), (6, .3)):
                data = boneco.from_curves({"LeftArm": boneco.wave(size, period, 0, 25, 0), "RightArm": boneco.wave(-size, period, 0, -25, 0)}, fps, 3)
                self.assertEqual(self.twin(data), [], (fps, size))

    def test_run_starts_when_the_drawing_changes(self):
        """Em desenhos segurados o trecho não começa no primeiro quadro de um desenho que ainda está parado."""
        up = {"LeftArm": (70, 0, 0), "RightArm": (-70, 0, 0)}
        for fps in RATES[1:]:
            got = self.twin(on_threes(boneco.act([(0, {}), (.3, {}), (.7, up), (1.4, up)], fps)))
            self.assertEqual(len(got), 1)
            self.assertGreaterEqual(got[0]["segundo"], .3, fps)
            self.assertLessEqual(got[0]["segundo"], .4 + 1 / 8, fps)          # no máximo um desenho segurado depois

    def test_planted_hands(self):
        clip = clip_of(cheer(24))
        up = np.tile((0, 0, 1.0), (clip.count, 1))
        chain = [clip.index(b) for b in ("LeftHand", "RightHand")]
        clip.tails[:, chain] = clip.tails[0, chain]
        got = line.twins(clip, ("LeftArm", "RightArm"), find_poses(clip).frame, up, clip.head("Hips"))
        self.assertTrue(all(t["dispensa"] in ("apoiadas", "maos_ligadas") for t in got["trechos"]))

    def test_declared(self):
        data = cheer(24)
        for said in (True, ["LeftArm"], [["LeftArm", "RightArm"]], [{"inicio": 0, "fim": 48}], [{"inicio": None, "fim": None}], [{"inicio": 0, "fim": 48, "pares": [["LeftArm", "RightArm"]]}]):
            self.assertEqual(self.twin(data, simetrico=said), [], said)
        self.assertEqual(len(self.twin(data, simetrico=[["LeftLeg", "RightLeg"]])), 1)
        self.assertEqual(self.twin(data, mecanico=True), [])

    def test_ears_are_a_notice(self):
        for fps in RATES:
            self.assertEqual([a["nivel"] for a in self.twin(hat_ears(fps), EAR_CHAINS)], ["aviso"], fps)
        for fps in RATES[1:]:
            self.assertEqual(self.twin(hat_ears(fps, .05), EAR_CHAINS), [], fps)
        wings = {k.replace("Orelha", "Asa"): v for k, v in EAR_CHAINS.items()}
        self.assertEqual(self.twin(hat_ears(24), wings), [])


class Quiet(unittest.TestCase):
    def test_no_alert(self):
        cases = {"idle": boneco.idle, "parado": lambda f: boneco.idle(f, alive=False), "caminhada": boneco.walk,
                 "caminhada_3s": lambda f: on_threes(boneco.walk(f)),
                 "cauda": lambda f: boneco.walk(f, tail=True), "corrida": run, "soco": boneco.punch,
                 "soco_seco": lambda f: boneco.punch(f, windup=False, follow=False), "pulo": boneco.jump}
        for name, make in cases.items():
            for fps in RATES:
                clip = clip_of(make(fps), acao=name in ("soco", "soco_seco", "pulo"))
                self.assertEqual(line.analyze(clip)["alertas"], [], (name, fps))
        self.assertIn("contraste_de_pose", line.analyze(clip_of(boneco.idle()))["nao_avaliado"])

    def test_clip_cut_in_the_middle(self):
        whole = clip_of(strike(60), acao=True)
        for a, b in ((10, 40), (18, 50), (24, 60), (28, 66)):
            self.assertEqual(line.analyze(whole.slice(a, b))["alertas"], [], (a, b))

    def test_robot(self):
        for fps in RATES:
            got = line.analyze(clip_of(boneco.robot(fps)))["alertas"]
            self.assertLessEqual(len(got), 1, fps)
            self.assertTrue(all(a["nivel"] == "aviso" for a in got))
            self.assertEqual(line.analyze(clip_of(boneco.robot(fps), mecanico=True))["alertas"], [])


class Shape(unittest.TestCase):
    def test_scale_and_turn(self):
        for data in (strike(24), cheer(24), upright(24), strike(24, part(BACK, .2), part(HIT, .25))):
            clip = clip_of(data, acao=True)
            base = line.analyze(clip)
            for other in (moved(clip, .01), moved(clip, 100), moved(clip, 1, 90)):
                got = line.analyze(other)
                self.assertEqual(kinds(got), kinds(base))
                for key in ("linha_de_acao", "contraste_de_pose", "espelhamento"):
                    self.near(got["medidas"][key], base["medidas"][key], key)

    def near(self, a, b, where):
        if isinstance(b, dict):
            self.assertEqual(a.keys(), b.keys())
            for k in b:
                self.near(a[k], b[k], f"{where}.{k}")
        elif isinstance(b, list):
            self.assertEqual(len(a), len(b), where)
            for x, y in zip(a, b):
                self.near(x, y, where)
        elif isinstance(b, float):
            self.assertAlmostEqual(a, b, delta=.11 if abs(b) > 1.5 else .02 if "silhueta" in where else .11, msg=where)
        else:
            self.assertEqual(a, b, where)

    def test_json_safe(self):
        path = np.stack([np.linspace(0, 3, 20), np.zeros(20), np.abs(np.sin(np.linspace(0, 6, 20)))], 1)
        a = np.linspace(0, 3, 20)
        spin = np.stack([np.stack([np.cos(a), 0 * a, np.sin(a)], 1), np.tile((0, 1.0, 0), (20, 1)), np.stack([-np.sin(a), 0 * a, np.cos(a)], 1)], 1)
        clips = [clip_of(f(24)) for f in (boneco.punch, boneco.walk, boneco.idle, boneco.jump, boneco.raise_arms, boneco.robot, strike, hammer)]
        clips += [from_joints(boneco.punch(24)), rigid(path, 24), rigid(path, 24, spin), rigid(path, 24, spin, mesh=tube([4 * k for k in range(20)])),
                  *(rigid(path, 24, spin, mesh=lambda i, k=k: (np.zeros((k, 3)), np.zeros((0, 3), int), np.zeros(k, int))) for k in (0, 1)),
                  *(clip_of(strike(12), **ACTION).slice(3, 3 + k) for k in range(1, 9)), clip_of(boneco.punch(24)).slice(0, 0), clip_of(boneco.punch(24)).slice(0, 2),
                  from_joints(cheer(24), chains=boneco.CHAINS, view=ortho((1, .2, 0), fixed=True))]
        for clip in clips:
            got = line.analyze(clip, find_poses(clip)) if clip.count > 3 else line.analyze(clip)
            json.dumps(got, allow_nan=False)
            self.assertEqual(set(got), {"medidas", "alertas", "nao_avaliado", "intencionais"})
            if clip.rigid:
                self.assertEqual(got["alertas"], [])
        json.dumps(line.LIMITS)


if __name__ == "__main__":
    unittest.main()
