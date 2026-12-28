"""Silhueta e encenação, só NumPy: a máscara, quem age, o que cada câmera mostra e o que não pode virar alarme falso."""
from __future__ import annotations

import json
import math
import os
import sys
import tracemalloc
import unittest
from dataclasses import replace

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
sys.modules.setdefault("motion_lens_parts", type(sys)("motion_lens_parts")).__path__ = [os.path.dirname(os.path.dirname(os.path.abspath(__file__)))]
from motion_lens_parts.principles import staging  # noqa: E402
from motion_lens_parts.principles.clip import Clip, View, from_joints, ortho, rigid, unit  # noqa: E402
from motion_lens_parts.tests import boneco  # noqa: E402

RATES = (12, 24, 30, 60, 120)
MIDDLE = (0, 0, .55)
BELLY = {"RightArm": (-47, 22, 68), "RightForeArm": (0, -110, 0)}
BACK = {"RightArm": (-55, -22, -70), "RightForeArm": (0, 106, 0)}
OPEN = {"RightArm": (-85, 0, 0), "RightForeArm": (0, 0, 0)}
CLAP = {"RightArm": (0, -35, 25), "RightForeArm": (0, -60, 0), "LeftArm": (0, -35, -25), "LeftForeArm": (0, -60, 0)}
WINDUP = {"RightArm": (0, -190, 0), "RightForeArm": (0, -80, 0), "Chest": (0, -8, 0)}
RELEASE = {"RightArm": (0, -80, 0), "RightForeArm": (0, -5, 0), "Chest": (0, 10, 0)}
FORWARD = {"RightArm": (0, -90, 0), "RightForeArm": (0, 0, 0)}
GUARD = {"RightArm": (0, -30, 10), "RightForeArm": (0, -120, 0)}


def persp(eye, look=MIDDLE, lens: float = 36, width: float = 1080, height: float = 1920) -> View:
    eye = np.asarray(eye, float)
    ahead = unit(np.asarray(look, float) - eye)
    side = unit(np.cross(ahead, (0, 0, 1.0)))
    see = np.eye(4)
    see[:3, :3] = np.stack([side, np.cross(side, ahead), -ahead])
    see[:3, 3] = -see[:3, :3] @ eye
    t, far = 1 / math.tan(math.radians(lens) / 2), 1000.0
    p = np.zeros((4, 4))
    p[0, 0], p[1, 1], p[2, 2], p[2, 3], p[3, 2] = t, t * width / height, -(far + .001) / (far - .001), -2 * far * .001 / (far - .001), -1
    return View(p @ see, width, height)


FRONT, SIDE, FAR_SIDE, GAME = persp((3.5, 0, .7)), persp((0, -3.5, .7)), persp((0, 3.5, .7)), persp((2.8, 0, 2.65))


def solid(clip: Clip, thick: float = 1.1) -> Clip:
    """O boneco com malha: um tubo por osso, com ombros e quadris."""
    ray = {"Hips": .085, "Spine": .08, "Chest": .085, "Head": .057}
    radius = np.array([ray.get(n, .041 if "UpLeg" in n else .028 if "Leg" in n else .024) for n in clip.names]) * clip.size * thick
    kids = [clip.names.index(n) for n in ("LeftArm", "RightArm", "LeftUpLeg", "RightUpLeg")]
    home = [clip.parents[k] for k in kids]

    def mesh(row):
        heads, tails = clip.heads[row], clip.tails[row]
        verts, tris = staging._tubes(np.r_[heads, heads[kids]], np.r_[tails, tails[home]], np.r_[radius, np.full(4, .04 * clip.size)])
        each = len(verts) // (len(heads) + 4)
        return verts, tris, np.repeat(np.r_[np.arange(len(heads)), home], each)
    clip.mesh = mesh
    return clip


def puppet(data: dict, view: View | None = FRONT, mesh: bool = True, extra: dict | None = None, **more) -> Clip:
    clip = from_joints(data, chains={**boneco.CHAINS, **({"Tail": tuple(boneco.TAIL)} if "Tail1" in data["names"] else {}), **(extra or {})}, view=view, **more)
    return solid(clip) if mesh else clip


def gesture(pose: dict, fps: float = 24, go: float = .2, hold: float = .6) -> dict:
    return boneco.act([(0, {}), (.25, {}), (.25 + go, pose), (.25 + go + hold, pose), (.25 + 2 * go + hold, {}), (.55 + 2 * go + hold, {})], fps)


def throw(fps: float = 24) -> dict:
    return boneco.act([(0, {}), (.2, {}), (.55, WINDUP), (.62, WINDUP), (.72, RELEASE), (1.0, RELEASE), (1.35, {}), (1.5, {})], fps)


def thrust(fps: float = 24) -> dict:
    """Soco reto, da guarda para a frente, sem torcer o tronco."""
    return boneco.act([(0, {}), (.05, {}), (.4, GUARD), (.45, GUARD), (.53, FORWARD), (.8, FORWARD), (1.1, {}), (1.3, {})], fps)


def hang(data: dict, name: str, points: np.ndarray, parent: str = "Chest") -> tuple[dict, dict]:
    """Prende ao boneco uma corrente cujos pontos no mundo são dados: (N, k + 1, 3)."""
    k, first = points.shape[1] - 1, len(data["names"])
    names = [f"{name}{i}" for i in range(k)]
    out = {**data, "names": data["names"] + names, "parents": data["parents"] + [data["names"].index(parent), *range(first, first + k - 1)],
           "heads": np.concatenate([data["heads"], points[:, :-1]], 1), "tails": np.concatenate([data["tails"], points[:, 1:]], 1),
           "turns": np.concatenate([data["turns"], np.tile(np.eye(3), (len(points), k, 1, 1))], 1)}
    return out, {f"Secondary_{name}": tuple(names)}


def cape(data: dict, flare) -> tuple[dict, dict]:
    t = np.arange(len(data["heads"])) / data["fps"]
    f, neck, one = flare(t), data["heads"][:, data["names"].index("Head")], np.ones_like(t)
    return hang(data, "Capa", np.stack([neck + np.stack([-.06 * one - a * f, 0 * t, -.2 * i * one + .5 * a * f], 1) for i, a in enumerate((0, .3, .7, 1.0))], 1))


def hat(tip, fps: float = 24, seconds: float = 2.0, view: View | None = None, sway: bool = False) -> Clip:
    """Chapéu vivo: cone, e uma cauda de 6 ossos com uma estrela na ponta. `tip(t)` = onde a ponta está."""
    t = np.arange(int(round(seconds * fps)) + 1) / fps
    end, base, u = np.stack([np.asarray(tip(x), float) for x in t]), np.array((-.3, 0, .05)), np.linspace(0, 1, 7)[None, :, None]
    middle = np.stack([-.9 + 0 * t, .3 * end[:, 1], 0 * t], 1)
    line = (1 - u) ** 2 * base + 2 * u * (1 - u) * middle[:, None] + u * u * end[:, None]
    fixed = lambda p: np.tile(np.asarray(p, float), (len(t), 1, 1))                                     # noqa: E731
    heads = np.concatenate([fixed([(0, 0, 0), (0, 0, .45)]), line[:, :-1], line[:, -1:]], 1)
    tails = np.concatenate([fixed([(0, 0, .45), (-.1, 0, .85)]), line[:, 1:], line[:, -1:] + (0, 0, .05)], 1)
    names = ["Body", "Crown", *(f"Tail{i}" for i in range(1, 7)), "Star"]
    clip = Clip(fps, names, [-1, 0, 0, 2, 3, 4, 5, 6, 7], heads, tails, None, {"Spine": ("Body", "Crown"), "Tail": tuple(names[2:8])}, {"Hips": "Body", "Head": "Crown"},
                view=view or persp((3, 0, .9), (0, 0, .35)))
    radius = np.array([.32, .15, .05, .05, .05, .05, .045, .04, .09])

    def mesh(row):
        verts, tris = staging._tubes(clip.heads[row], clip.tails[row], radius)
        return verts, tris, np.repeat(np.arange(9), len(verts) // 9)
    clip.mesh = mesh
    return clip


def ease(t, a, b):
    return boneco.smooth(np.clip((t - a) / (b - a), 0, 1))


def kinds(result: dict) -> list[str]:
    return [a["tipo"] for a in result["alertas"]]


def turned(view: View, degrees: float) -> View:
    """A câmera para o mundo girado em torno de Z."""
    m = np.eye(4)
    m[:3, :3] = boneco.turn([[0, 0, degrees]])[0]
    return View(view.matrix @ m.T, view.width, view.height, view.fixed)


class Raster(unittest.TestCase):
    def test_disc_and_square(self):
        y, x = np.mgrid[:120, :120] + .5
        disc = (x - 60) ** 2 + (y - 60) ** 2 <= 50 ** 2
        self.assertAlmostEqual(staging.outline_length(disc), 314, delta=5)
        self.assertAlmostEqual(staging.solidity(disc), .986, delta=.01)
        square = np.zeros((100, 100), bool)
        square[20:80, 20:80] = True
        self.assertAlmostEqual(staging.solidity(square), 1, places=9)
        self.assertAlmostEqual(staging.outline_length(square), 226, delta=2)

    def test_wall_has_no_seam_and_depth_ignores_order(self):
        wall = np.array([(0, 0), (64, 0), (64, 48), (0, 48.0)])
        full, near = staging.raster(wall, np.zeros(4), np.array([(0, 1, 2), (0, 2, 3)]), np.zeros(2, int), 1, 64, 48)
        self.assertTrue(full.all() and (near == 0).all())
        clip = puppet(thrust())
        stage = staging.Stage(clip)
        verts, tris, part = stage.shape(13)
        xy, depth, _ = FRONT.project(verts, 13)
        spots, mix = (xy - xy.min(0)) / 4, np.random.default_rng(1).permutation(len(tris))
        a = staging.raster(spots, depth, tris, part, stage.parts.count, 200, 300)
        b = staging.raster(spots, depth, tris[mix], part[mix], stage.parts.count, 200, 300)
        self.assertTrue((a[0] == b[0]).all())
        self.assertLess((a[1] != b[1]).mean(), 1e-3)

    def test_heavy_mesh_stays_small_in_memory(self):
        clip = puppet(thrust())
        ends, radius = (clip.heads[13], clip.tails[13]), np.full(len(clip.names), .04)
        verts, tris = staging._tubes(*ends, radius, 360)
        self.assertGreater(len(tris), 75_000)
        xy, depth, _ = FRONT.project(verts, 0)
        tracemalloc.start()
        full, _ = staging.raster((xy - xy.min(0)) / 4, depth, tris, np.zeros(len(tris), int), 1, 200, 300)
        peak = tracemalloc.get_traced_memory()[1]
        tracemalloc.stop()
        self.assertLess(peak, 50e6)
        few, some = staging._tubes(*ends, radius, 10)
        coarse, _ = staging.raster((FRONT.project(few, 0)[0] - xy.min(0)) / 4, FRONT.project(few, 0)[1], some, np.zeros(len(some), int), 1, 200, 300)
        self.assertLess((full ^ coarse).sum(), .08 * full.sum())

    def test_orbit_and_height_move_the_camera_the_said_way(self):
        center = np.array(MIDDLE)
        eye = lambda v: -np.linalg.solve(v.matrix[[0, 1, 3], :3], v.matrix[[0, 1, 3], 3])                 # noqa: E731
        self.assertTrue(np.allclose(eye(staging.orbit(FRONT, 0, center, 90)), (0, 3.5, .7), atol=1e-6))    # anti-horário visto de cima
        self.assertGreater(eye(staging.raised(FRONT, 0, center, 30))[2], 2)
        self.assertAlmostEqual(staging.elevation(staging.raised(FRONT, 0, center, 30), 0) - staging.elevation(FRONT, 0), 30, places=6)


class Gestures(unittest.TestCase):
    def only(self, result: dict, parts: list[str]) -> dict:
        self.assertEqual([a["partes"] for a in result["medidas"]["atores"]], [parts], result["nao_avaliado"])
        return result["medidas"]["atores"][0]

    def test_punch_to_the_camera(self):
        for fps in RATES:
            with self.subTest(fps=fps):
                result = staging.analyze(puppet(thrust(fps)))
                found = self.only(result, ["RightArm"])
                self.assertAlmostEqual(found["segundo"], .53, delta=1 / fps + .04)
                self.assertEqual(kinds(result), ["outro_angulo_mais_claro"])
                self.assertLess(found["clareza"]["agora"], .35)
                self.assertGreater(found["clareza"]["melhor"], .75)
                self.assertIn(abs(found["clareza"]["giro_minimo"]), (30, 60, 90))
                self.assertIn("graus", result["alertas"][0]["corrigir"])

    def test_same_punch_from_the_side_and_from_above(self):
        for fps in (12, 60):
            for view in (SIDE, FAR_SIDE, GAME):
                result = staging.analyze(puppet(thrust(fps), view))
                self.assertEqual(kinds(result), [], (fps, result["alertas"]))
        read = staging.analyze(puppet(thrust(24), SIDE))["medidas"]["atores"][0]
        self.assertGreater(read["leitura"]["fora_fim"], .95)
        self.assertGreater(read["clareza"]["agora"], .8)

    def test_turning_as_told_makes_the_action_clear(self):
        clip = puppet(thrust(24))
        turn = staging.analyze(clip)["medidas"]["atores"][0]["clareza"]["giro_minimo"]
        moved = replace(clip, view=turned(FRONT, turn))
        self.assertEqual(kinds(staging.analyze(moved)), [])

    def test_held_drawings(self):
        for data in (thrust(24), gesture(OPEN, 24), boneco.walk(24), boneco.idle(24)):
            keep = np.arange(len(data["heads"])) // 3 * 3
            held = {**data, **{k: data[k][keep] for k in ("heads", "tails", "turns")}}
            result = staging.analyze(puppet(held, SIDE if data["heads"].shape[0] == len(thrust(24)["heads"]) else FRONT))
            self.assertEqual(kinds(result), [])

    def test_defects_are_found_on_held_drawings(self):
        for fps, hold in ((12, 2), (24, 2), (24, 3), (24, 4), (30, 3), (60, 5)):
            for shift in range(hold):
                for pose, kind in ((BACK, "parte_ativa_oculta"), (BELLY, "parte_ativa_na_massa")):
                    data = gesture(pose, fps)
                    keep = np.maximum((np.arange(len(data["heads"])) + shift) // hold * hold - shift, 0)
                    result = staging.analyze(puppet({**data, **{k: data[k][keep] for k in ("heads", "tails", "turns")}}))
                    self.assertEqual(kinds(result), [kind], (fps, hold, shift))
                    self.assertAlmostEqual(self.only(result, ["RightArm"])["segundo"], .45, delta=hold / fps + .02)

    def test_hand_on_the_belly(self):
        for fps in (12, 60):
            result = staging.analyze(puppet(gesture(BELLY, fps)))
            found = self.only(result, ["RightArm"])
            self.assertLess(found["leitura"]["fora_fim"], .1)
            self.assertEqual(found["leitura"]["visivel"], 1)
            self.assertEqual([(a["tipo"], a["nivel"]) for a in result["alertas"]], [("parte_ativa_na_massa", "aviso")])
            alarm = result["alertas"][0]
            self.assertIn("mão direita", alarm["texto"])
            self.assertLess(alarm["mover"][1], 0, "a mão direita sai para a direita do corpo")
            self.assertTrue(.02 < alarm["mover_corpos"] < .35)

    def test_opening_as_told_takes_the_hand_out(self):
        clip = puppet(gesture(BELLY, 24))
        found = staging.analyze(clip)
        row, move = found["medidas"]["atores"][0]["linha"], np.array(found["alertas"][0]["mover"])
        stage = staging.Stage(clip)
        verts, tris, owner = clip.mesh(row)
        verts = verts.copy()
        verts[owner == clip.index("RightHand")] += move
        stage._shapes[row, 1.0] = verts, tris, stage.parts.of_bone[owner[tris[:, 0]]]
        hand = [p for p in stage.parts.pieces if p.name == "RightArm"]
        self.assertGreater(stage.look(FRONT, row, hand).read(hand)["fora_fim"], .75)

    def test_hand_behind_the_back(self):
        for fps in (12, 60):
            result = staging.analyze(puppet(gesture(BACK, fps)))
            self.assertEqual(kinds(result), ["parte_ativa_oculta"])
            self.assertLess(result["medidas"]["atores"][0]["leitura"]["visivel"], .1)

    def test_arm_opens_to_the_side(self):
        for fps in (12, 60):
            result = staging.analyze(puppet(gesture(OPEN, fps)))
            self.assertEqual(kinds(result), [])
            self.assertGreater(self.only(result, ["RightArm"])["clareza"]["agora"], .9)
            self.assertEqual(kinds(staging.analyze(puppet(gesture(OPEN, fps), SIDE))), ["outro_angulo_mais_claro"])
            self.assertEqual(kinds(staging.analyze(puppet(gesture(OPEN, fps), FAR_SIDE))), ["parte_ativa_oculta"])

    def test_clap_is_one_actor(self):
        for fps in (12, 60):
            result = staging.analyze(puppet(gesture(CLAP, fps)))
            self.only(result, ["LeftArm", "RightArm"])
            self.assertEqual(len(result["alertas"]), 1, result["alertas"])
            self.assertIn("das duas mãos", result["alertas"][0]["texto"])

    def test_strike_wins_over_a_big_windup(self):
        for fps in RATES:
            found = self.only(staging.analyze(puppet(throw(fps), SIDE)), ["RightArm"])
            self.assertAlmostEqual(found["segundo"], .72, delta=.04 + 1 / fps, msg=str(fps))

    def test_quick_jab_is_found(self):
        for fps in (24, 25, 60, 120):
            data = boneco.act([(0, {}), (.25, {}), (.25 + 1 / 12, FORWARD), (.25 + 1 / 3, {}), (1, {})], fps)
            found = self.only(staging.analyze(puppet(data, SIDE)), ["RightArm"])
            self.assertAlmostEqual(found["segundo"], .333, delta=1 / fps + .02)

    def test_trembling_hold_does_not_change_the_path(self):
        clean = puppet(thrust(60))
        noisy = puppet(thrust(60))
        shake = np.random.default_rng(3).normal(0, .003, (clean.count, 1, 3)) * (np.arange(clean.count) > 32)[:, None, None]
        hand = clean.index("RightHand")
        noisy.heads[:, [hand]] += shake
        noisy.tails[:, [hand]] += shake
        a, b = (staging.analyze(c)["medidas"]["atores"][0]["clareza"]["lateral"] for c in (clean, noisy))
        self.assertAlmostEqual(a, b, delta=.06)

    def test_bones_only(self):
        for pose, kind in ((BELLY, "parte_ativa_na_massa"), (BACK, "parte_ativa_oculta")):
            result = staging.analyze(puppet(gesture(pose), mesh=False))
            self.assertEqual(kinds(result), [kind])
            self.assertIn("aproximado", result["medidas"])
        self.assertNotIn("parte_ativa_na_massa", kinds(staging.analyze(puppet(thrust(), mesh=False))))

    def test_focus_chooses_the_actor(self):
        for named in ("LeftArm", ["LeftHand"]):
            found = staging.analyze(puppet(thrust()), foco=named)["medidas"]["atores"]
            self.assertEqual([a["partes"] for a in found], [["LeftArm"]])
        clip = puppet(boneco.idle(24), contract={"foco": "RightArm"})
        json.dumps(staging.analyze(clip), allow_nan=False)
        self.assertEqual(kinds(staging.analyze(clip)), [])


    def test_focus_on_the_body_or_on_a_wrong_name(self):
        for clip, focus in ((puppet(thrust()), "Spine"), (puppet(thrust()), "Head"), (puppet(thrust(), contract={"principal": "Spine"}), None)):
            result = staging.analyze(clip, foco=focus)
            self.assertEqual((result["medidas"]["atores"], kinds(result)), ([], []))
            self.assertIn("massa do corpo", result["nao_avaliado"]["parte_ativa"])
        result = staging.analyze(puppet(thrust()), foco="Xyz")
        self.assertIn("Xyz", result["nao_avaliado"]["foco"])
        self.assertEqual(result["medidas"]["atores"][0]["partes"], ["RightArm"])
        self.assertNotIn("foco", staging.analyze(puppet(thrust()), foco="RightArm")["nao_avaliado"])

    def test_the_text_blames_what_really_covers(self):
        data = gesture(OPEN)
        plate = np.tile(np.array([(.45, -.62, .56), (.45, -.45, .62), (.45, -.28, .68)]), (len(data["heads"]), 1, 1))
        data, chain = hang(data, "Escudo", plate)
        clip = from_joints(data, chains={**boneco.CHAINS, **chain}, view=FRONT)
        radius = np.r_[np.full(16, .05), .2, .2]

        def mesh(row):
            verts, tris = staging._tubes(clip.heads[row], clip.tails[row], radius)
            return verts, tris, np.repeat(np.arange(18), len(verts) // 18)
        clip.mesh = mesh
        found = staging.analyze(clip)["alertas"]
        self.assertEqual([a["tipo"] for a in found], ["parte_ativa_oculta"])
        self.assertIn("a parte Escudo cobre a mão direita", found[0]["texto"])
        self.assertIn("o corpo cobre", staging.analyze(puppet(gesture(BACK)))["alertas"][0]["texto"])
        self.assertIn("o braço esquerdo cobre", staging.analyze(puppet(gesture(OPEN), FAR_SIDE))["alertas"][0]["texto"])

    def test_pairs_with_their_own_names(self):
        new = {"LeftArm": "Arm_L", "RightArm": "Arm_R"}
        clip = solid(from_joints(gesture(BACK), chains={new.get(k, k): v for k, v in boneco.CHAINS.items()}, view=FRONT, contract={"pares": [["Arm_L", "Arm_R"]]}))
        self.assertIn("a mão (Arm_R):", staging.analyze(clip)["alertas"][0]["texto"])

    def test_empty_broken_or_growing_mesh(self):
        clip = puppet(gesture(BACK))
        whole = clip.mesh
        clip.mesh = lambda i: (np.zeros((0, 3)), np.zeros((0, 3), int), np.zeros(0, int))
        result = staging.analyze(clip)
        self.assertEqual(kinds(result), [])
        self.assertIn("vazia", result["nao_avaliado"]["contorno"])
        clip.mesh = lambda i: (np.r_[whole(i)[0], [[np.nan] * 3]], whole(i)[1], np.r_[whole(i)[2], 0])
        self.assertEqual(kinds(staging.analyze(clip)), ["parte_ativa_oculta"])
        for start in (0, .02):                                          # nasce do nada: não é papel
            clip.mesh = lambda i, z=start: (whole(i)[0] * min(1, max(z, i / 5)), *whole(i)[1:])
            self.assertNotIn("outro_angulo", staging.analyze(clip)["nao_avaliado"])


class NoFalseAlarm(unittest.TestCase):
    def quiet(self, clip: Clip, note: str = "") -> dict:
        result = staging.analyze(clip)
        self.assertEqual(kinds(result), [], (note, [a["texto"] for a in result["alertas"]]))
        return result

    def test_walk_and_idle(self):
        for fps in RATES:
            for view in (FRONT, SIDE, GAME):
                for mesh in (True, False) if fps == 24 else (True,):
                    self.assertEqual(self.quiet(puppet(boneco.walk(fps, cycles=1), view, mesh))["medidas"]["atores"], [])
        crossed = {"RightArm": (0, -35, 40), "RightForeArm": (0, -80, 0), "LeftArm": (0, -35, -40), "LeftForeArm": (0, -80, 0)}
        for data in (boneco.idle(24), boneco.idle(60, alive=False), boneco.act([(0, crossed), (2, crossed)], 24), boneco.walk(24, tail=True)):
            result = self.quiet(puppet(data))
            self.assertEqual(result["medidas"]["atores"], [])
            self.assertTrue(result["medidas"]["contorno"][0]["solidez"] > 0)

    def test_walk_that_starts_stops_or_swings_one_arm(self):
        for fps in (12, 30):
            data = boneco.walk(fps, cycles=2.3)
            self.quiet(puppet(data, SIDE), "para no meio")
            still = boneco.from_curves({"LeftUpLeg": boneco.wave(24, 1), "RightUpLeg": boneco.wave(24, 1, np.pi), "RightArm": boneco.wave(22, 1, 0, -4)}, fps, 2.3)
            for view in (FRONT, SIDE, FAR_SIDE):
                self.quiet(puppet(still, view), "um braço só")

    def test_walking_through_a_fixed_camera(self):
        for way in ((1, 0, 0), (-1, 0, 0), (0, 1, 0)):
            for fps in (24, 60) if way[0] < 0 else (24,):
                data = boneco.walk(fps)
                step = (np.arange(len(data["heads"])) / fps * .7)[:, None, None] * np.array(way, float)
                data["heads"], data["tails"] = data["heads"] + step, data["tails"] + step
                self.quiet(puppet(data, persp((6, 0, .8), lens=40)), str(way))
                self.quiet(puppet({**data, "heads": data["heads"][5:], "tails": data["tails"][5:], "turns": data["turns"][5:]}, persp((6, 0, .8), lens=40)), "do meio")

    def test_clip_from_the_middle_of_a_swing(self):
        for fps in (12, 30):
            data = throw(fps)
            a = int(.66 * fps)
            cut = {**data, **{k: data[k][a:] for k in ("heads", "tails", "turns")}}
            self.quiet(puppet(cut, SIDE))
            back = boneco.act([(0, FORWARD), (.4, GUARD), (.8, GUARD)], fps)
            for view in (FRONT, SIDE, GAME):
                self.quiet(puppet(back, view), "volta à guarda")

    def test_reference_pose_on_the_first_frame(self):
        for fps in (24, 60):
            data = boneco.idle(fps, 2)
            spread = boneco.act([(0, {"RightArm": (-90, 0, 0), "LeftArm": (90, 0, 0)}), (1, {})], fps)
            for k in ("heads", "tails", "turns"):
                data[k][0] = spread[k][0]
            for view in (FRONT, SIDE):
                self.quiet(puppet(data, view))

    def test_turning_in_place(self):
        for angle in (90, 180, 360):
            for view in (FRONT, SIDE):
                data = boneco.from_curves({"Hips": lambda t: np.stack([0 * t, 0 * t, angle * ease(t, .1, .7)], 1)}, 24, 1.0)
                self.quiet(puppet(data, view), str(angle))

    def test_wind_in_the_cape_and_waving_tail(self):
        for fps in (12, 60):
            data, chain = cape(boneco.idle(fps, 2), lambda t: .15 * (1 + np.sin(2 * np.pi * t)))
            self.assertEqual(self.quiet(puppet(data, mesh=False, extra=chain))["medidas"]["atores"], [])
            data, chain = cape(gesture(OPEN, fps), lambda t: .45 * np.exp(-((t - .4) / .12) ** 2))
            self.assertEqual(self.quiet(puppet(data, mesh=False, extra=chain))["medidas"]["atores"][0]["partes"], ["RightArm"])
            for phase in (0, math.pi / 2):
                swing = hat(lambda t: (-.6, .35 * math.sin(math.pi * t + phase), .35), fps)
                self.assertEqual(self.quiet(swing)["medidas"]["atores"], [])

    def test_mechanical_and_symmetric(self):
        for fps in (12, 30):
            self.quiet(puppet(boneco.robot(fps), SIDE))
            for view in (FRONT, SIDE):
                self.quiet(puppet(boneco.jump(fps), view))
            for together in (True, False):
                self.quiet(puppet(boneco.raise_arms(fps, together)))

    def test_free_or_missing_camera_only_measures(self):
        for view in (None, replace(FRONT, fixed=False)):
            result = self.quiet(puppet(thrust(), view))
            self.assertIn("alertas_de_camera", result["nao_avaliado"])
            self.assertEqual(result["medidas"]["atores"][0]["partes"], ["RightArm"])
            self.assertIn("pior_giro", result["medidas"]["atores"][0]["clareza"])


class Hat(unittest.TestCase):
    def go(self, end) -> Clip:
        """A cauda sai do lado, vai até `end`, espera e volta."""
        start, end = np.array((-.5, .7, .1)), np.array(end, float)
        return hat(lambda t: start + (end - start) * (ease(t, .5, .7) - ease(t, 1.4, 1.6)))

    def test_tail_behind_beside_and_above(self):
        behind = staging.analyze(self.go((-.6, 0, .25)))
        self.assertEqual(kinds(behind), ["parte_ativa_oculta"])
        self.assertIn("ponta da cauda", behind["alertas"][0]["texto"])
        for end in ((-.1, -.9, .4), (-.4, .1, 1.3)):
            result = staging.analyze(self.go(end))
            self.assertEqual(kinds(result), [], result["alertas"])
            self.assertEqual(result["medidas"]["atores"][0]["partes"], ["Tail"])
            self.assertGreater(result["medidas"]["atores"][0]["leitura"]["fora_fim"], .85)

    def test_the_star_on_the_tip_belongs_to_the_tail(self):
        parts = staging.find_parts(self.go((-.1, -.9, .4)))
        self.assertEqual([p.name for p in parts.pieces], ["Tail"])

    def test_loose_star_is_an_actor(self):
        clip = hat(lambda t: (-.5, .7, .1))
        t = clip.times
        path = np.stack([.3 + 0 * t, 1.0 - 1.0 * (ease(t, .5, .7) - ease(t, 1.4, 1.6)), .4 + 0 * t], 1)[:, None]
        clip.heads[:, -1:], clip.tails[:, -1:] = path, path + (0, 0, .05)
        clip.parents[-1] = 0
        result = staging.analyze(clip)
        self.assertEqual(result["medidas"]["atores"][0]["partes"], ["Star"])
        self.assertEqual([(a["tipo"], a["nivel"]) for a in result["alertas"]], [("parte_ativa_na_massa", "aviso")])


def paper(clip: Clip) -> Clip:
    """O mesmo chapéu como desenho de papel, de frente para X, com a cauda atrás."""
    flat, whole = (.01, 1, 1), clip.mesh
    clip.heads, clip.tails = clip.heads * flat, clip.tails * flat

    def mesh(row):
        verts, tris, owner = whole(row)
        return verts * flat - np.outer(np.repeat(np.arange(9) >= 2, len(verts) // 9), (.01, 0, 0)), tris, owner
    clip.mesh = mesh
    return clip


class Paper(unittest.TestCase):
    def test_never_told_to_turn(self):
        start, end = np.array((0, .7, .1)), np.array((0, 0, .25))
        for fps in (12, 30, 60):
            result = staging.analyze(paper(hat(lambda t: start + (end - start) * (ease(t, .5, .7) - ease(t, 1.4, 1.6)), fps)))
            self.assertEqual(kinds(result), ["parte_ativa_oculta"])
            self.assertIn("plano", result["nao_avaliado"]["outro_angulo"])
            self.assertNotIn("graus", result["alertas"][0]["corrigir"])
            self.assertNotIn("câmera", result["alertas"][0]["corrigir"])

    def test_when_opening_does_not_fit(self):
        start, end, real = np.array((0, .7, .1)), np.array((0, 0, .25)), staging.open_gesture
        staging.open_gesture = lambda *_: None
        try:
            made = lambda: hat(lambda t: start + (end - start) * (ease(t, .5, .7) - ease(t, 1.4, 1.6)))   # noqa: E731
            self.assertTrue(staging.analyze(paper(made()))["alertas"][0]["corrigir"].endswith("mude a pose."))
            self.assertTrue(staging.analyze(puppet(gesture(BACK)))["alertas"][0]["corrigir"].endswith("mude a pose ou a câmera."))
        finally:
            staging.open_gesture = real

    def test_going_away_in_depth(self):
        clip = paper(hat(lambda t: (0, .7, .1), view=ortho((-1, 0, 0), (0, 0, .3), 4, fixed=True)))
        still, go = clip.mesh, np.clip(clip.times - .5, 0, 1)[:, None] * (-2.0, 0, 0)
        clip.heads, clip.tails, clip.mesh = clip.heads + go[:, None], clip.tails + go[:, None], lambda i: (still(i)[0] + go[i], *still(i)[1:])
        result = staging.analyze(clip)
        self.assertEqual(kinds(result), ["acao_na_profundidade"])
        self.assertIn("para longe da câmera", result["alertas"][0]["texto"])
        self.assertNotIn("graus", result["alertas"][0]["corrigir"])
        self.assertNotIn("lente", result["alertas"][0]["corrigir"])


class Framing(unittest.TestCase):
    def test_fist_leaves_the_picture(self):
        narrow = persp((0, -3.5, .7), (-.25, 0, .7), 12, 1000, 1000)
        for fps in (12, 60):
            result = staging.analyze(puppet(thrust(fps), narrow))
            self.assertEqual(kinds(result), ["parte_ativa_cortada"])
            self.assertIn("direita", result["alertas"][0]["corrigir"])
            self.assertGreater(result["alertas"][0]["px"], 50)

    def test_close_to_the_edge_is_only_a_note(self):
        clip = puppet(thrust(24), SIDE)
        row = staging.analyze(clip)["medidas"]["atores"][0]["linha"]
        tip = clip.tail("RightHand")[row]
        view = persp((tip[0] - .28, -3.5, .7), (tip[0] - .28, 0, .7), 10, 1000, 1000)
        result = staging.analyze(replace(clip, view=view))
        self.assertEqual([(a["tipo"], a["nivel"]) for a in result["alertas"]], [("parte_ativa_na_borda", "aviso")])

    def test_waist_shot_and_exit(self):
        waist = persp((0, -3.5, .95), (.15, 0, .95), 16, 1000, 1000)
        self.assertEqual(kinds(staging.analyze(puppet(thrust(24), waist))), [])
        data = thrust(24)
        away = (np.arange(len(data["heads"])) / 24 * 2.0)[:, None, None] * np.array((1.0, 0, 0))
        leaving = puppet({**data, "heads": data["heads"] + away, "tails": data["tails"] + away}, persp((0, -3.5, .7), lens=16, width=1000, height=1000))
        self.assertEqual(kinds(staging.analyze(leaving)), [])

    def test_too_small_to_be_seen(self):
        view = persp((0, -3.5, .7))
        small = View(view.matrix, 27, 48)
        self.assertEqual(kinds(staging.analyze(puppet(thrust(24), small))), ["pequena_na_tela"])

    def test_moving_or_shrinking_as_told_brings_it_back(self):
        view = persp((3.5, .12, .62), (0, .12, .62), 9, 1000, 1000)
        up = gesture({"RightArm": (-135, 0, 0), "RightForeArm": (0, 0, 0)})
        clip = puppet(up, view)
        result = staging.analyze(clip)
        self.assertEqual(kinds(result), ["parte_ativa_cortada"])
        frame, fix = result["medidas"]["atores"][0]["quadro_da_camera"], result["alertas"][0]["corrigir"]
        self.assertEqual(set(frame["mover"]), {"da esquerda", "de cima"})
        self.assertIn("da esquerda e", fix)
        shift, shrink = np.eye(4), np.diag((frame["escala"] - .01, frame["escala"] - .01, 1, 1))
        shift[0, 3], shift[1, 3] = (frame["mover"]["da esquerda"] + 1) / 500, -(frame["mover"]["de cima"] + 1) / 500
        for m in (shift, shrink):
            self.assertEqual(kinds(staging.analyze(replace(clip, view=View(m @ view.matrix, 1000, 1000)))), [])

    def test_other_moments_are_said_once(self):
        up = {"RightArm": (-135, 0, 0), "RightForeArm": (0, 0, 0)}
        poses = [(0, {}), (.3, {}), (.5, up), (.9, up), (1.1, {}), (1.4, {}), (1.6, up), (2.0, up), (2.2, {}), (2.5, {})]
        found = staging.analyze(puppet(boneco.act(poses, 24), persp((3.5, .12, .62), (0, .12, .62), 9, 1000, 1000)))["alertas"]
        self.assertEqual([a["tipo"] for a in found], ["parte_ativa_cortada"])
        self.assertEqual(len(found[0]["tambem"]), 1)
        alarm = {"tipo": "parte_ativa_cortada", "nivel": "alerta", "parte": "RightArm", "valor": 1.0, "px": 9, "quadro": 5, "texto": "x"}
        once = staging._once([alarm | {"segundo": s} for s in (.5, .5, 1.6, 1.6)])
        self.assertEqual([a["tambem"] for a in once], [[1.6]])

    def test_time_outside_is_zero_when_it_is_inside(self):
        frame = staging.analyze(puppet(thrust(24), SIDE))["medidas"]["atores"][0]["quadro_da_camera"]
        self.assertEqual((frame["fora_s"], frame["borda_s"], frame["mover_px"]), (0, 0, 0))

    def test_dot_in_a_bone_name_survives(self):
        clip = hat(lambda t: (-.5, .7, .1), view=View(persp((3, 0, .9), (0, 0, .35)).matrix, 14, 24))
        path = np.stack([0 * clip.times, 1.0 - .8 * (ease(clip.times, .5, .7) - ease(clip.times, 1.4, 1.6)), .9 + 0 * clip.times], 1)[:, None]
        clip.heads[:, -1:], clip.tails[:, -1:], clip.parents[-1], clip.names[-1] = path, path + (0, 0, .05), 0, "Star.001"
        found = [a for a in staging.analyze(clip)["alertas"] if a["tipo"] == "pequena_na_tela"]
        self.assertEqual(len(found), 1)
        self.assertRegex(found[0]["texto"], r"Star\.001 é de \d,\d px")

    def test_piece_still_flying_has_no_peak(self):
        data = throw(24)
        t, hand = np.arange(len(data["heads"])) / 24, data["tails"][:, data["names"].index("RightHand")]
        spot = np.where(t[:, None] > .72, hand[17], hand) + np.clip(t - .72, 0, None)[:, None] * np.array((9.0, 0, .2))
        data, _ = hang(data, "Carta", np.stack([spot, spot + (0, 0, .03)], 1), "RightHand")
        for view in (FRONT, SIDE, persp((-3.5, 0, .7))):
            result = staging.analyze(puppet(data, view, mesh=False), foco="Carta0")
            self.assertEqual(kinds(result), [])
            self.assertIn("ainda se afasta", result["nao_avaliado"]["parte_ativa"])

    def test_far_prop_is_not_read_as_hidden(self):
        data = throw(24)
        t, hand = np.arange(len(data["heads"])) / 24, data["tails"][:, data["names"].index("RightHand")]
        go = np.clip(t - .72, 0, None)[:, None] * np.array((6.0, 0, .4))
        spot = np.where(t[:, None] > .72, hand[int(.72 * 24)], hand) + go
        data, _ = hang(data, "Carta", np.stack([spot, spot + (0, 0, .03)], 1), "RightHand")
        for view in (FRONT, SIDE, GAME):
            clip = puppet(data, view, mesh=False)
            clip.chains = {k: v for k, v in clip.chains.items() if "Carta" not in k}
            self.assertFalse({"parte_ativa_oculta", "parte_ativa_cortada"} & set(kinds(staging.analyze(clip))))
            self.assertNotIn("parte_ativa_oculta", kinds(staging.analyze(clip, foco="Carta0")))


class Depth(unittest.TestCase):
    def go(self, way, distance: float, fps: float = 24, **more) -> dict:
        t = np.arange(fps + 1) / fps
        return staging.analyze(rigid(2 * t[:, None] * np.array(way, float), fps, view=persp((distance, 0, 0), (0, 0, 0), 5 if distance > 10 else 40), **more))

    def test_straight_to_a_far_camera(self):
        for fps in RATES:
            result = self.go((1, 0, 0), 40, fps)
            self.assertEqual(kinds(result), ["acao_na_profundidade"])
            self.assertAlmostEqual(result["medidas"]["corpo"]["cresce"], .05, delta=.01)
            self.assertEqual(kinds(self.go((1, 0, 0), 5, fps)), [])
            self.assertEqual(kinds(self.go((0, 1, 0), 40, fps)), [])

    def test_says_where_it_goes_and_when(self):
        t = np.arange(73) / 24
        path = 2 * np.clip(t - 2, 0, 1)[:, None]
        flat = ortho((-1, 0, 0), (0, 0, 0), 6, fixed=True)
        for view in (persp((40, 0, 0), (0, 0, 0), 5), flat):
            for way, text in ((1, "na direção da câmera"), (-1, "para longe da câmera")):
                found = staging.analyze(rigid(path * (way, 0, 0), 24, view=view, first=10))["alertas"]
                self.assertEqual([(a["tipo"], a["quadro"], a["ate"]) for a in found], [("acao_na_profundidade", 58, 82)])
                self.assertIn(text, found[0]["texto"])
                self.assertEqual("perspectiva" in found[0]["corrigir"], view is flat)

    def test_going_through_the_camera_is_not_judged(self):
        for shift in (0, .01):
            for start in (-2, 0):
                path = np.linspace(start, 2.1, 30)[:, None] * np.array((1.0, 0, 0)) + (0, shift, 0)
                with np.errstate(all="raise"):
                    result = staging.analyze(rigid(path, 24, view=persp((0, 0, 0), (1, 0, 0))))
                json.dumps(result, allow_nan=False)
                self.assertEqual(kinds(result), [])
                self.assertIn("câmera", result["nao_avaliado"]["profundidade"])

    def test_noise_does_not_hide_it(self):
        for fps in RATES:
            t = np.arange(fps + 1) / fps
            path = 2 * t[:, None] * np.array((1.0, 0, 0)) + np.random.default_rng(1).normal(0, .003, (len(t), 3))
            self.assertEqual(kinds(staging.analyze(rigid(path, fps, view=persp((40, 0, 0), (0, 0, 0), 5)))), ["acao_na_profundidade"], fps)

    def test_camera_that_travels_along(self):
        t = np.arange(25) / 24
        cameras = np.stack([persp((40 + 2 * x, 0, 0), (0, 0, 0), 5).matrix for x in t])
        clip = rigid(2 * t[:, None] * np.array((1.0, 0, 0)), 24, view=View(cameras, 1080, 1920))
        self.assertEqual(kinds(staging.analyze(clip)), [])


class Invariance(unittest.TestCase):
    def same(self, a: dict, b: dict, note: str) -> None:
        self.assertEqual(kinds(a), kinds(b), note)
        for x, y in zip(a["medidas"]["atores"], b["medidas"]["atores"]):
            self.assertEqual((x["partes"], x["linha"]), (y["partes"], y["linha"]))
            for key in ("fora_fim", "fora_ponta", "visivel"):
                self.assertAlmostEqual(x["leitura"][key], y["leitura"][key], delta=.03, msg=note)
            for key in ("agora", "melhor", "lateral"):
                self.assertAlmostEqual(x["clareza"][key], y["clareza"][key], delta=.03, msg=note)

    def test_scale(self):
        for data, view in ((thrust(), FRONT), (gesture(BELLY), FRONT), (gesture(BACK), GAME)):
            base = staging.analyze(puppet(data, view))
            for k in (.01, 100):
                big = {**data, "heads": data["heads"] * k, "tails": data["tails"] * k}
                self.same(base, staging.analyze(puppet(big, View(view.matrix @ np.diag((1 / k, 1 / k, 1 / k, 1)), view.width, view.height))), str(k))

    def test_quarter_turn(self):
        m = boneco.turn([[0, 0, 90]])[0]
        for data, view in ((thrust(), FRONT), (gesture(BELLY), FRONT), (gesture(OPEN), SIDE)):
            spun = {**data, "heads": data["heads"] @ m.T, "tails": data["tails"] @ m.T, "turns": m @ data["turns"]}
            self.same(staging.analyze(puppet(data, view)), staging.analyze(puppet(spun, turned(view, 90))), "90 graus")


class Doubt(unittest.TestCase):
    def test_silence_is_explained(self):
        """Soco para a câmera, em toda taxa: ou acusa, ou diz que não dá para afirmar sem malha. Calado, nunca."""
        doubts = 0
        for angle in (0, 5, 10, 20):
            a = np.radians(angle)
            for fps in (24, 30, 60):
                with self.subTest(angle=angle, fps=fps):
                    result = staging.analyze(puppet(boneco.punch(fps), ortho((-np.cos(a), -np.sin(a), 0), (0, 0, .5), fixed=True), False))
                    why = result["nao_avaliado"].get("silhueta RightArm")
                    self.assertNotEqual(bool(kinds(result)), bool(why), (kinds(result), why))
                    doubts += bool(why)
        self.assertTrue(doubts)

    def test_clear_pose_has_no_doubt(self):
        for fps in (24, 30, 60):
            result = staging.analyze(puppet(boneco.punch(fps), ortho((0, 1, 0), (0, 0, .5), fixed=True), False))
            self.assertEqual([k for k in result["nao_avaliado"] if k.startswith("silhueta")], [])


class Output(unittest.TestCase):
    def test_every_clip_is_json_safe(self):
        made = [boneco.punch(24), boneco.punch(12, False, False), boneco.walk(24), boneco.idle(24), boneco.jump(24), boneco.raise_arms(24), boneco.robot(24)]
        clips = [puppet(d, v, m) for d in made for v, m in ((GAME, True), (None, False))]
        path = np.stack([np.linspace(0, 2, 20), np.zeros(20), np.zeros(20)], 1)
        clips += [rigid(path, 24), rigid(path, 24, view=FRONT), rigid(path[:2], 24), rigid(path * 0, 24, view=SIDE), hat(lambda t: (-.5, .7, .1)),
                  puppet({k: v[:2] if k in ("heads", "tails", "turns") else v for k, v in thrust().items()})]
        for clip in clips:
            result = staging.analyze(clip)
            json.dumps(result, allow_nan=False)
            self.assertEqual(set(result), {"medidas", "alertas", "nao_avaliado", "intencionais"})

    def test_camera_inside_the_body(self):
        result = staging.analyze(puppet(thrust(), persp((.02, 0, .6), (1, 0, .6))))
        json.dumps(result, allow_nan=False)
        self.assertEqual(kinds(result), [])
        self.assertTrue(any("câmera" in v for v in result["nao_avaliado"].values()))

    def test_limits_and_picture(self):
        for value, unit_name, reason in staging.LIMITS.values():
            self.assertTrue(value > 0 and unit_name and reason)
        image = staging.mask_png(puppet(thrust(), SIDE), height=240)
        self.assertEqual((image.dtype, image.ndim, image.shape[2]), (np.uint8, 3, 3))
        green = (image == (60, 170, 80)).all(-1).sum()
        self.assertGreater(green, 20)
        for clip in (puppet(boneco.idle(24)), puppet(boneco.idle(24), None, False), rigid(np.zeros((5, 3)), 24, view=FRONT)):
            self.assertEqual(staging.mask_png(clip, height=120).shape[2], 3)
        self.assertEqual(staging.default_view(puppet(thrust(), None), staging.find_poses(puppet(thrust()))).fixed, False)
        self.assertFalse(ortho().fixed)


if __name__ == "__main__":
    unittest.main(verbosity=1)
