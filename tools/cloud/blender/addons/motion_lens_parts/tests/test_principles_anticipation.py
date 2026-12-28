"""Antecipação e continuidade em movimentos de prova, só NumPy: python -X utf8 tests/test_principles_anticipation.py"""
from __future__ import annotations

import json
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(os.path.dirname(HERE)), HERE]
sys.modules.setdefault("motion_lens_parts", type(sys)("motion_lens_parts")).__path__ = [os.path.dirname(HERE)]
import boneco  # noqa: E402
from motion_lens_parts.principles import anticipation as an  # noqa: E402
from motion_lens_parts.principles.clip import Clip, from_joints, rigid  # noqa: E402

RATES = (12, 24, 30, 60, 120)
ROLES = {"recuo", "segurada", "ultrapassagem", "assentamento", "repouso"}


def mj(t, start, length):
    u = np.clip((t - start) / length, 0, 1)
    return u ** 3 * (10 - 15 * u + 6 * u * u)


def times(fps, seconds):
    return np.arange(int(round(seconds * fps)) + 1) / fps


def point(move, fps, seconds, size=1.0, **contract):
    t = times(fps, seconds)
    x = move(t)
    return rigid(x if x.ndim == 2 else np.c_[x, 0 * t, 0 * t], fps, size=size, contract=contract)


def turn_y(a):
    c, s, o, i = np.cos(a), np.sin(a), 0 * a, 0 * a + 1
    return np.stack([np.stack([c, o, s], -1), np.stack([o, i, o], -1), np.stack([-s, o, c], -1)], -2)


# corpo plano de 9 ossos: tronco, braço e cauda; cada junta herda a rotação da anterior
BONES = [("s1", None, .25, 0), ("s2", "s1", .25, 0), ("a1", "s2", .30, 2.2), ("a2", "a1", .27, 0), ("a3", "a2", .15, 0),
         ("t1", None, .25, -1.8), ("t2", "t1", .25, 0), ("t3", "t2", .25, 0), ("t4", "t3", .25, 0)]
CHAINS = {"Spine": ("s1", "s2"), "RightArm": ("a1", "a2", "a3"), "Tail": ("t1", "t2", "t3", "t4")}


def body(angles, fps, seconds, root=None, scale=1.0, turns=True, every=1, **contract):
    """`angles`: junta -> função do tempo, em rad. `every`: segura cada desenho por tantos quadros."""
    t = times(fps, seconds)
    t = t[np.arange(len(t)) // every * every]
    names, at, spin = [b[0] for b in BONES], {}, {}
    base = np.c_[0 * t, 0 * t, 0 * t + 1] if root is None else root(t)
    for name, parent, length, rest in BONES:
        spin[name] = (spin[parent] if parent else 0 * t) + rest + (angles[name](t) if name in angles else 0)
        head = at[parent][1] if parent else base
        at[name] = (head, head + length * np.c_[np.sin(spin[name]), 0 * t, np.cos(spin[name])])
    heads, tails = (np.stack([at[n][k] for n in names], 1) * scale for k in (0, 1))
    return Clip(fps, names, [names.index(b[1]) if b[1] else -1 for b in BONES], heads, tails, np.stack([turn_y(spin[n]) for n in names], 1) if turns else None,
                dict(CHAINS), {"Hips": "s1"}, contract=contract)


def all_joints(move, lag=0.0):
    return {b[0]: (lambda t, k=k: move(t - k)) for b, k in zip(BONES, np.array([0, 1, 2, 3, 4, 1, 2, 3, 4]) * lag)}


def strike(t):
    return .5 * mj(t, .8, .25)


def kinds(result):
    return [a["tipo"] for a in result["alertas"]]


def main(result):
    return max(result["medidas"]["acoes"], key=lambda a: a["tamanho"])


class Case(unittest.TestCase):
    def run_clip(self, clip, poses=None):
        r = an.analyze(clip, poses)
        json.dumps(r, allow_nan=False)
        self.assertEqual(set(r), {"medidas", "alertas", "nao_avaliado", "intencionais"})
        for a, b, role in r["intencionais"]:
            self.assertTrue(0 <= a < b < clip.count and role in ROLES, (a, b, role))
        return r


class Measures(Case):
    def test_move_without_windup(self):
        for fps in RATES:
            a = main(self.run_clip(point(lambda t: mj(t, .8, .3), fps, 2)))
            self.assertEqual((a["antecipacao_razao"], a["ultrapassagem"]), (0, 0), fps)
            self.assertAlmostEqual(a["inicio_s"], .81, delta=.03)
            self.assertAlmostEqual(a["fim_s"], 1.09, delta=.03)

    def test_windup_ratio_and_hold(self):
        for fps in RATES:
            a = main(self.run_clip(point(lambda t: -.2 * mj(t, .4, .25) + 1.2 * mj(t, .75, .2), fps, 2)))
            self.assertAlmostEqual(a["antecipacao_razao"], .167, delta=.012, msg=fps)
            self.assertAlmostEqual(a["antecipacao_s"], .18, delta=.04)
            self.assertAlmostEqual(a["segurada_s"], .135, delta=.035)

    def test_overshoot(self):
        for fps in RATES:
            a = main(self.run_clip(point(lambda t: 1.1 * mj(t, .5, .2) - .1 * mj(t, .7, .2), fps, 2)))
            self.assertAlmostEqual(a["ultrapassagem"], .1, delta=.045 if fps < 24 else .013, msg=fps)
            self.assertAlmostEqual(a["assentamento_s"], .19, delta=.065 if fps < 24 else .05)

    def test_slow_return_still_counts(self):
        for back in (.2, .35, .5):
            for fps in (24, 60, 120):
                go = lambda t: .5 * (-.15 * mj(t, .3, .25) + 1.27 * mj(t, .65, .1) - .12 * mj(t, .75, back))    # noqa: E731, B023
                r = self.run_clip(body(all_joints(go), fps, 2.5, ativas=["Tail"]))
                self.assertEqual(kinds(r), [], (back, fps))
                self.assertGreater(main(r)["ultrapassagem"], .05, (back, fps))

    def test_spring(self):
        def spring(t, z=.35, w=20.0):
            s, d = np.maximum(t - .6, 0), w * np.sqrt(1 - z * z)
            return np.where(t < .6, 0, 1 - np.exp(-z * w * s) * (np.cos(d * s) + z * w / d * np.sin(d * s)))
        for fps in RATES:
            r = self.run_clip(point(spring, fps, 3))
            a = main(r)
            self.assertAlmostEqual(a["ultrapassagem"], .30, delta=.07 if fps < 24 else .03, msg=fps)
            self.assertNotIn("oscila_demais", kinds(r))
        self.assertAlmostEqual(a["amortecimento"], .35, delta=.05)
        for fps in (24, 60, 120):
            r = self.run_clip(point(lambda t: spring(t, .08, 25), fps, 4))
            self.assertEqual(kinds(r).count("oscila_demais"), 1, fps)

    def test_wave_is_not_a_spring(self):
        """Braço que sobe e acena sempre igual: gesto, não mola."""
        for fps in (24, 60):
            r = self.run_clip(point(lambda t: .8 * mj(t, .3, .4) + .15 * np.sin(2 * np.pi * 2 * np.clip(t - .7, 0, 2)), fps, 4))
            self.assertNotIn("oscila_demais", kinds(r))


class Blame(Case):
    """Quem só é levado pelo corpo não leva a culpa."""
    def wobble(self, bone, fps):
        def go(t):
            s, d = np.maximum(t - .6, 0), 22 * np.sqrt(1 - .08 ** 2)
            return np.stack([0 * t, 45 * (1 - np.exp(-.08 * 22 * s) * (np.cos(d * s) + .08 * 22 / d * np.sin(d * s))), 0 * t], 1)
        return self.run_clip(from_joints(boneco.from_curves({bone: go}, fps, 4), chains=boneco.CHAINS))

    def test_one_wobble_is_one_alert(self):
        for fps in RATES:
            for bone, part in (("Hips", "corpo (giro)"), ("Spine", "Spine"), ("RightForeArm", "RightArm")):
                found = [a["parte"] for a in self.wobble(bone, fps)["alertas"] if a["tipo"] == "oscila_demais"]
                self.assertEqual(found, [part], (fps, bone))

    def test_body_that_drags_the_arms(self):
        hurt = [(0, {}), (.4, {}), (.5, {"Hips": (0, -14, 0), "Spine": (0, -20, 0), "Head": (0, 20, 0), "root": (-.1, 0, 0)}), (1.1, {}), (1.8, {})]
        for fps in RATES[1:]:
            r = self.run_clip(from_joints(boneco.act(hurt, fps), chains=boneco.CHAINS))
            self.assertEqual({(a["tipo"], a["parte"]) for a in r["alertas"]}, {("sem_antecipacao", "Spine"), ("parada_morta", "Spine")}, fps)
            self.assertFalse(any("Arm" in a["texto"] for a in r["alertas"]), fps)
            self.assertEqual(main(r)["parte"], "Spine", fps)

    def test_long_chain_that_bends_evenly(self):
        """Numa corrente de muitos elos cada um faz pouco, e a corrente inteira é que age."""
        for links in (3, 12):
            crown = [f"C{k}" for k in range(links)]
            bones = {"Hips": (None, (0, 0, 0), (0, 0, .3)),
                     **{n: (crown[k - 1] if k else "Hips", (0, 0, .7 / links if k else .3), (0, 0, .7 / links)) for k, n in enumerate(crown)}}
            for body, bend, part in ((0, 70, "Chain_Copa"), (50, 0, "corpo (giro)"), (40, 15, "corpo (giro)"), (15, 60, "Chain_Copa")):
                end = {"Hips": (0, body, 0), **{n: (0, bend / links, 0) for n in crown}}
                for fps in (24, 60):
                    move = boneco.pose_curves([(0, {}), (.5, {}), (.65, end), (1.6, end)], times(fps, 1.6), bones)
                    clip = from_joints({"fps": fps, **boneco.joints(*move, bones)}, chains={"Spine": ("Hips",), "Chain_Copa": tuple(crown)})
                    self.assertEqual([a["parte"] for a in self.run_clip(clip)["alertas"] if a["tipo"] == "sem_antecipacao"], [part], (links, body, bend, fps))

    def test_the_arm_that_acts_is_named(self):
        for fps in RATES[1:]:
            r = self.run_clip(from_joints(boneco.punch(fps, windup=False, follow=False), chains=boneco.CHAINS))
            self.assertEqual([a["parte"] for a in r["alertas"] if a["tipo"] == "sem_antecipacao"], ["RightArm"], fps)

    def test_turn_in_place(self):
        turn = {"Hips": lambda t: np.stack([0 * t, 0 * t, 90 * mj(t, .6, .15)], 1)}
        for fps in RATES:
            found = self.run_clip(from_joints(boneco.from_curves(turn, fps, 2), chains=boneco.CHAINS))["alertas"]
            self.assertEqual([a["tipo"] for a in found], ["sem_antecipacao"], fps)
            self.assertIn("girar o corpo para o lado contrário", found[0]["corrigir"])


class StopAndStart(Case):
    def test_everything_together(self):
        for fps in RATES:
            r = self.run_clip(body(all_joints(strike), fps, 2, passivas=[], ativas=["Tail"]))
            self.assertEqual(sorted(kinds(r)), ["sem_antecipacao"] if fps == 12 else ["parada_morta", "sem_antecipacao"], fps)
        r = self.run_clip(body(all_joints(strike), 24, 2, every=3, ativas=["Tail"]))
        self.assertEqual(kinds(r), ["sem_antecipacao"])
        self.assertIn("parada_morta", r["nao_avaliado"])

    def test_positions_only(self):
        for turns in (True, False):
            r = self.run_clip(body(all_joints(strike), 60, 2, turns=turns, ativas=["Tail"]))
            self.assertEqual(sorted(kinds(r)), ["parada_morta", "sem_antecipacao"])
            self.assertAlmostEqual(main(r)["espalhamento_s"], 0, delta=.01)

    def test_links_in_sequence(self):
        for fps in RATES:
            r = self.run_clip(body(all_joints(strike, .04), fps, 2.2, ativas=["Tail"]))
            self.assertNotIn("parada_morta", kinds(r), fps)
            if fps >= 24:
                self.assertAlmostEqual(main(r)["espalhamento_s"], .16, delta=.04, msg=fps)
                self.assertAlmostEqual(r["medidas"]["cadeias"]["Tail"]["trechos"][0]["atraso_por_elo_s"], .04, delta=.004)

    def test_advice_in_seconds_clears_the_alert(self):
        """O conselho é 0,04 s entre a primeira e a última parte: tem de bastar em qualquer fps."""
        windup = lambda t: .5 * (-.15 * mj(t, .4, .25) + 1.15 * mj(t, .75, .2))                       # noqa: E731
        for fps in (24, 30, 60, 120):
            self.assertIn("parada_morta", kinds(self.run_clip(body(all_joints(windup), fps, 2.5, ativas=["Tail"]))), fps)
            self.assertNotIn("parada_morta", kinds(self.run_clip(body(all_joints(windup, .0105), fps, 2.5, ativas=["Tail"]))), fps)

    def test_overshoot_together_is_enough(self):
        go = lambda over: lambda t: .5 * (-.15 * mj(t, .3, .25) + (1.15 + over) * mj(t, .65, .2) - over * mj(t, .85, .2))    # noqa: E731
        for fps in (24, 30, 60, 120):
            self.assertEqual(kinds(self.run_clip(body(all_joints(go(.1)), fps, 2.5, ativas=["Tail"]))), [], fps)
            self.assertEqual(kinds(self.run_clip(body(all_joints(go(0)), fps, 2.5, ativas=["Tail"]))), ["parada_morta"], fps)

    def test_soft_and_slow_moves(self):
        for length in (1.0, 1.5):
            for fps in RATES:
                self.assertEqual(kinds(self.run_clip(body(all_joints(lambda t: .8 * mj(t, .5, length)), fps, 3, ativas=["Tail"]))), [], (length, fps))

    def test_snappy_attack(self):
        for fps in RATES:
            for every in (1, 3):
                r = self.run_clip(body({n: (lambda t: .8 * (-.1 * mj(t, .5, .066) + 1.1 * mj(t, .566, .1))) for n in ("s1", "a1", "a2")}, fps, 2, every=every))
                self.assertNotIn("sem_antecipacao", kinds(r), (fps, every))

    def test_fast_retreat_is_not_an_action(self):
        r = self.run_clip(point(lambda t: -.3 * mj(t, .4, .1) + 1.3 * mj(t, .5, .3), 60, 2, vivo=True))
        self.assertEqual((kinds(r), len(r["medidas"]["acoes"])), ([], 1))

    def test_small_move_that_runs_into_the_fall(self):
        """O tronco cede e a queda começa no mesmo instante em que ele para: é o preparo dela, em qualquer fps."""
        down = {"root": (-.2, 0, -.45), "Hips": (0, -88, 0), "LeftArm": (60, 0, 0), "RightArm": (-50, 0, 0)}
        keys = [(0, {}), (.4, {}), (.55, {"Spine": (0, -15, 0), "root": (-.03, 0, 0)}), (1.1, down), (1.9, down)]
        for fps in RATES:
            r = self.run_clip(from_joints(boneco.act(keys, fps, ease=lambda u: u * u), chains=boneco.CHAINS))
            self.assertNotIn("sem_antecipacao", kinds(r), fps)
            self.assertTrue(r["medidas"]["acoes"][0]["prepara_outra"], fps)

    def test_charged_strike(self):
        for fps in RATES:
            r = self.run_clip(point(lambda t: -.2 * mj(t, .4, .15) + 1.2 * mj(t, 2.75, .2), fps, 4, vivo=True))
            self.assertEqual(kinds(r), [], fps)

    def test_hit_stop_and_recovery(self):
        go = lambda t: .6 * (mj(t, .6, .1) - mj(t, .8, .4))                                           # noqa: E731
        for fps in (24, 60, 120):
            self.assertNotIn("parada_morta", kinds(self.run_clip(body(all_joints(go), fps, 1.25, ativas=["Tail"]))), fps)
        self.assertEqual(kinds(self.run_clip(body(all_joints(go), 60, 1.25, ativas=["Tail"]))), ["sem_antecipacao"])

    def test_clip_cut_at_both_ends(self):
        for fps in RATES:
            r = self.run_clip(body(all_joints(lambda t: mj(t, -.15, .3)), fps, 1, ativas=["Tail"]))
            self.assertNotIn("sem_antecipacao", kinds(r), fps)
            r = self.run_clip(body(all_joints(strike), fps, 1.05, ativas=["Tail"]))
            self.assertNotIn("parada_morta", kinds(r), fps)

    def test_contact_explains_the_stop(self):
        self.assertNotIn("parada_morta", kinds(self.run_clip(body(all_joints(strike), 60, 2, contatos=[1.05], ativas=["Tail"]))))


class Mechanical(Case):
    def machine(self, fps, **contract):
        def go(t):
            return .5 * sum(s * np.clip((t - 1.5 * k - .8) / .2, 0, 1) for k, s in enumerate((1, -1, 1, -1)))
        return body({n: go for n in ("s1", "a1", "a2", "a3")}, fps, 7, **contract)

    def test_one_note_per_kind(self):
        for fps in (24, 60, 120):
            r = self.run_clip(self.machine(fps))
            self.assertTrue(set(kinds(r)) == {"padrao_mecanico"} and len(kinds(r)) <= 2, (fps, kinds(r)))
            self.assertTrue(all(a["nivel"] == "aviso" for a in r["alertas"]))

    def test_declared(self):
        self.assertEqual(kinds(self.run_clip(self.machine(60, mecanico=True))), [])


class Chains(Case):
    def hop(self, tail, fps=60, **contract):
        jump = lambda t: np.c_[0 * t, 0 * t, 1 - .1 * mj(t, .4, .2) + .6 * mj(t, .6, .2) - .5 * mj(t, .8, .2)]    # noqa: E731
        return self.run_clip(body(tail, fps, 2.2, root=jump, **contract))

    def test_rigid_tail(self):
        for fps in RATES:
            self.assertEqual(kinds(self.hop({}, fps)).count("cadeia_em_bloco"), 1, fps)
        self.assertNotIn("cadeia_em_bloco", kinds(self.hop({}, rigidas=["Tail"])))

    def bend(self, lag):
        curl = lambda t: .45 * (mj(t, .65, .2) - 1.3 * mj(t, .9, .25) + .3 * mj(t, 1.2, .25))         # noqa: E731
        return {f"t{k + 1}": (lambda t, k=k: curl(t - k * lag)) for k in range(4)}

    def test_order_of_links(self):
        for fps in (24, 30, 60, 120):
            found = {lag: [k for k in kinds(self.hop(self.bend(lag), fps)) if k in ("cadeia_em_bloco", "ponta_lidera")] for lag in (.04, 0, -.04)}
            self.assertEqual(found, {.04: [], 0: ["cadeia_em_bloco"], -.04: ["ponta_lidera"]}, fps)

    def test_active_tail_is_free(self):
        self.assertNotIn("ponta_lidera", kinds(self.hop(self.bend(-.04), ativas=["Tail"])))

    def test_numbered_siblings(self):
        """Elos que são irmãos na árvore dão o mesmo resultado que elos pai e filho."""
        clip = body(self.bend(.04), 60, 2.2)
        parents = [clip.index("t1") if n in ("t2", "t3", "t4") else p for n, p in zip(clip.names, clip.parents)]
        flat = Clip(clip.fps, clip.names, parents, clip.heads, clip.tails, clip.turns, clip.chains, clip.roles, size=clip.size)
        a, b = (self.run_clip(c)["medidas"]["cadeias"]["Tail"] for c in (clip, flat))
        self.assertEqual(a, b)
        self.assertAlmostEqual(a["trechos"][0]["atraso_por_elo_s"], .04, delta=.004)


class Quiet(Case):
    def test_walk_and_idle(self):
        for fps in RATES:
            for make in (lambda: boneco.walk(fps, tail=True), lambda: boneco.idle(fps), lambda: boneco.idle(fps, alive=False)):
                r = self.run_clip(from_joints(make(), chains=boneco.CHAINS | {"Tail": ("Tail1", "Tail2", "Tail3", "Tail4")}))
                self.assertEqual(kinds(r), [], fps)

    def test_walk_that_travels(self):
        for fps in RATES:
            data = boneco.walk(fps, tail=True)
            go = np.arange(len(data["heads"]))[:, None, None] / fps * np.array([.8, 0, 0])
            data["heads"], data["tails"] = data["heads"] + go, data["tails"] + go
            for contract in ({}, {"ciclo": True}):
                r = self.run_clip(from_joints(data, chains=boneco.CHAINS | {"Tail": ("Tail1", "Tail2", "Tail3", "Tail4")}, contract=contract))
                self.assertEqual(kinds(r), [], (fps, contract))

    def test_strike_in_a_declared_cycle(self):
        for windup, expected in ((.15, []), (0, ["sem_antecipacao"])):
            go = lambda t: .5 * (-windup * mj(t, 1.7, .25) + (1 + windup) * mj(t, 2, .2) - mj(t, 2.6, .8))    # noqa: E731, B023
            r = self.run_clip(body(all_joints(go), 60, 4, ciclo=True, ativas=["Tail"]))
            self.assertEqual(kinds(r), expected)
            self.assertTrue(all(abs(a["segundo"] - 2) < .1 for a in r["alertas"]))

    def test_noise_does_not_invent(self):
        rng = np.random.default_rng(1)
        for fps in (24, 60, 120):
            for make in (boneco.punch, boneco.idle, boneco.walk, boneco.jump):
                data = make(fps)
                shake = rng.normal(0, .002, data["heads"].shape)
                r = self.run_clip(from_joints(data | {"heads": data["heads"] + shake, "tails": data["tails"] + shake}, chains=boneco.CHAINS))
                self.assertEqual(kinds(r), [], (make.__name__, fps))

    def test_good_acting(self):
        for fps in RATES:
            for make in (boneco.punch, boneco.jump, boneco.robot):
                self.assertEqual(kinds(self.run_clip(from_joints(make(fps), chains=boneco.CHAINS))), [], (make.__name__, fps))
            found = kinds(self.run_clip(from_joints(boneco.raise_arms(fps, together=False), chains=boneco.CHAINS)))
            self.assertTrue(set(found) <= {"sem_antecipacao"} and len(found) <= 1, (fps, found))      # o primeiro gesto sai mesmo do nada, em 0,25 s

    def test_punch_without_windup(self):
        for fps in RATES:
            r = self.run_clip(from_joints(boneco.punch(fps, windup=False, follow=False), chains=boneco.CHAINS))
            if fps >= 24:                                       # a 12 fps o soco inteiro cabe em um quadro: salto de pose, não se julga
                self.assertIn("sem_antecipacao", kinds(r), fps)
            self.assertLessEqual(len(r["alertas"]), 3, fps)

    def test_rigid_objects(self):
        fall = lambda t: 1 - np.minimum(4.905 * np.maximum(t - .4, 0) ** 2, 1.0)                      # noqa: E731
        for fps in RATES:
            for move, size in ((strike, .1), (fall, .2), (lambda t: .6 * mj(t, .5, 1.0), .088), (lambda t: 0 * t, 1.0)):
                self.assertEqual(kinds(self.run_clip(point(move, fps, 2, size))), [], fps)
            for move, size in ((fall, .2), (lambda t: .6 * mj(t, .5, 1.0), .088)):        # a queda e o deslize macio não pedem preparo nem de quem é vivo
                self.assertEqual(kinds(self.run_clip(point(move, fps, 2, size, vivo=True))), [], fps)

    def test_short_clips(self):
        for n in (1, 2, 3, 4, 6):
            self.run_clip(rigid(np.c_[np.arange(n), np.zeros(n), np.zeros(n)], 24))


class Invariance(Case):
    def test_scale_and_heading(self):
        z = np.array([[0, -1, 0], [1, 0, 0], [0, 0, 1.0]])
        for data in (boneco.punch(60, windup=False, follow=False, tail=True), boneco.punch(60, tail=True)):
            chains = boneco.CHAINS | {"Tail": ("Tail1", "Tail2", "Tail3", "Tail4")}
            base = self.run_clip(from_joints(data, chains=chains))
            for scale, spin in ((.01, np.eye(3)), (100, np.eye(3)), (1, z)):
                moved = {"heads": data["heads"] @ spin.T * scale, "tails": data["tails"] @ spin.T * scale, "turns": spin @ data["turns"]}
                other = self.run_clip(from_joints(data | moved, chains=chains))
                self.assertEqual(kinds(base), kinds(other))
                self.assertEqual(base["intencionais"], other["intencionais"])
                for a, b in zip(base["medidas"]["acoes"], other["medidas"]["acoes"], strict=True):
                    for key in ("inicio_s", "fim_s", "tamanho", "antecipacao_razao", "ultrapassagem", "espalhamento_s"):
                        self.assertTrue(a[key] == b[key] or abs(a[key] - b[key]) < .003, (key, a[key], b[key]))

    def test_equal_arms_in_any_heading(self):
        """Dois lados iguais empatam: o rumo do corpo não pode escolher quem é citado."""
        up = {"LeftArm": (35, -10, 0), "RightArm": (-35, -10, 0), "LeftForeArm": (0, -80, 0), "RightForeArm": (0, -80, 0)}
        for fps in (24, 60):
            data, seen = boneco.act([(0, {}), (.3, {}), (.5, up), (.9, up), (1.2, {}), (1.5, {})], fps), []
            for angle in (0, 63, 90, 143, 200, 311):
                spin = boneco.turn(np.array([[0, 0, angle]]))[0]
                r = self.run_clip(from_joints(data | {"heads": data["heads"] @ spin.T, "tails": data["tails"] @ spin.T, "turns": spin @ data["turns"]}, chains=boneco.CHAINS))
                seen.append([(a["tipo"], a["parte"], a["quadro"], a["ate"]) for a in r["alertas"]])
            self.assertTrue(seen[0] and all(s == seen[0] for s in seen), (fps, seen))

    def test_intentional_intervals(self):
        r = self.run_clip(from_joints(boneco.punch(60), chains=boneco.CHAINS))
        self.assertTrue({"recuo", "segurada", "ultrapassagem"} <= {x[2] for x in r["intencionais"]}, r["intencionais"])


if __name__ == "__main__":
    unittest.main()
