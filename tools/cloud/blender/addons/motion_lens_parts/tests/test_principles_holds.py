"""Pausas e ação secundária, só NumPy: o que tem de avisar, o que não pode avisar e o mesmo resultado em qualquer fps, escala e direção."""
from __future__ import annotations

import json
import os
import sys
import unittest

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
sys.modules.setdefault("motion_lens_parts", type(sys)("motion_lens_parts")).__path__ = [os.path.dirname(os.path.dirname(os.path.abspath(__file__)))]
from motion_lens_parts.principles import holds  # noqa: E402
from motion_lens_parts.principles.clip import View, from_joints, ortho, rigid  # noqa: E402
from motion_lens_parts.tests import boneco  # noqa: E402

RATES = (12, 24, 30, 60, 120)
HAT = {"Root": (None, (0, 0, 0), (0, 0, .1)), "Body": ("Root", (0, 0, .1), (0, 0, .3)), "Crown": ("Body", (0, 0, .3), (0, 0, .3)),
       "Tail1": ("Crown", (0, 0, .3), (.15, 0, .1)), "Tail2": ("Tail1", (.15, 0, .1), (.15, 0, 0)), "Tail3": ("Tail2", (.15, 0, 0), (.15, 0, 0)),
       "Lip": ("Body", (.1, 0, .1), (.05, 0, 0)), "Star": ("Root", (.4, 0, .9), (0, 0, .05)),
       "StarN": ("Star", (0, 0, 0), (0, 0, .1)), "StarE": ("Star", (0, 0, 0), (.1, 0, 0))}
HAT_CHAINS = {"Spine": ("Body", "Crown"), "Tail": ("Tail1", "Tail2", "Tail3")}
REACH = {"RightArm": (0, -100, 0), "RightForeArm": (0, -30, 0), "Chest": (0, 4, 12)}


def puppet(data, chains=None, **contract):
    return from_joints(data, chains=boneco.CHAINS if chains is None else chains, contract=contract)


def act(keys, fps, seconds=None, lag=None, **contract):
    return puppet(boneco.act(keys, fps, seconds, lag=lag), **contract)


def gesture(fps, hold, ease=boneco.smooth, **contract):
    """Braço vai em 0,35 s, tudo parado por `hold`, volta em 0,35 s."""
    return puppet(boneco.act([(0, {}), (.2, {}), (.55, REACH), (.55 + hold, REACH), (.9 + hold, {}), (1.2 + hold, {})], fps, ease=ease), **contract)


def breathe(fps, seconds=8.0, height=.0055, period=4.0, **contract):
    """Respira pela altura do quadril, em alturas do boneco."""
    return puppet(boneco.from_curves({}, fps, seconds, lambda t: np.stack([0 * t, 0 * t, height / 2 * (1 - np.cos(2 * np.pi * t / period))], 1)), **contract)


def hat(fps, seconds, angles=None, root=None, body=None, **contract):
    t = np.arange(int(round(seconds * fps)) + 1) / fps
    turns = {b: np.zeros((len(t), 3)) for b in HAT}
    for bone, run in (angles or {}).items():
        turns[bone] = np.broadcast_to(run(t), (len(t), 3))
    data = boneco.joints(turns, np.zeros((len(t), 3)) if root is None else root(t), HAT)
    if body is not None:                                               # só o corpo anda; a raiz e a estrela ficam
        inside = [i for i, n in enumerate(data["names"]) if n not in ("Root", "Star", "StarN", "StarE")]
        for k in ("heads", "tails"):
            data[k][:, inside] += body(t)[:, None]
    return puppet({"fps": float(fps), **data}, HAT_CHAINS, **contract)


def resample(clip, rows, fps):
    turns = None if clip.turns is None else clip.turns[rows]
    return type(clip)(fps, clip.names, clip.parents, clip.heads[rows], clip.tails[rows], turns, clip.chains, contract=clip.contract)


def on(clip, count):
    """Segura cada desenho por `count` quadros."""
    return resample(clip, np.arange(clip.count) // count * count, clip.fps)


def study(clip, **options):
    out = holds.analyze(clip, **options)
    json.dumps(out, allow_nan=False)
    return out


def kinds(out):
    return [a["tipo"] for a in out["alertas"]]


def classes(out):
    return [p["classe"] for p in out["medidas"]["pausas"]]


def phrases(fps, late=0.0):
    """Quatro poses diferentes em tempos desiguais; `late`: atraso de cada elo em relação ao anterior."""
    poses = [{"Hips": (0, 6, 0), "Chest": (0, 8, 14), "LeftArm": (0, -70, 0), "RightArm": (0, 50, 0), "LeftUpLeg": (0, -30, 0), "RightUpLeg": (0, 25, 0)},
             {"Hips": (0, -8, 0), "Chest": (0, 12, -12), "LeftArm": (0, 20, 0), "RightArm": (0, -40, 0), "LeftUpLeg": (0, 28, 0), "RightUpLeg": (0, -35, 0)},
             {"Hips": (0, 14, 0), "Chest": (0, 25, 0), "LeftArm": (0, -50, 0), "RightArm": (0, -120, 0), "LeftUpLeg": (0, -5, 0), "RightUpLeg": (0, -10, 0)}]
    times = ((.3, .65), (.95, 1.4), (1.8, 2.1))
    keys, last = [(0, {})], {}
    for (a, b), pose in zip(times, poses):
        keys += [(a, last), (b, pose)]
        last = pose
    order = ("LeftUpLeg", "RightUpLeg", "LeftArm", "RightArm")
    lag = {} if not late else {bone: late * (k + 1) for k, bone in enumerate(order)}
    return act([*keys, (2.7, last)], fps, lag=lag, vivo=True)


class Pausas(unittest.TestCase):
    def test_respiracao_nao_avisa(self):
        for fps in RATES:
            with self.subTest(fps):
                out = study(breathe(fps))
                self.assertEqual(kinds(out), [])
                live = out["medidas"]["pausas_vivas"]
                self.assertEqual(len(live), 1)
                self.assertGreater(live[0]["duracao"], 7.9)
                self.assertAlmostEqual(live[0]["excursao"], .0055 / breathe(fps).size, delta=.0004)
                self.assertEqual(live[0]["tipo"], "respiracao")
                self.assertAlmostEqual(live[0]["periodo"], 4, delta=.2)

    def test_extremo_de_respiracao_lenta_nao_e_pausa(self):
        for fps in RATES:
            for height, period in ((.002, 5.0), (.0055, 9.0), (.0018, 4.0)):
                with self.subTest((fps, height)):
                    out = study(breathe(fps, 2 * period, height, period))
                    self.assertEqual(kinds(out), [])
                    self.assertNotIn("morta", classes(out))

    def test_pausa_morta(self):
        for fps in RATES:
            with self.subTest(fps):
                out = study(gesture(fps, 1.0))
                self.assertEqual(kinds(out), ["pausa_morta"])
                span = next(p for p in out["medidas"]["pausas"] if p["classe"] == "morta")
                self.assertTrue(.9 <= span["duracao"] <= 1.1, span)
                self.assertAlmostEqual(out["alertas"][0]["segundo"], .55, delta=.09)
                self.assertEqual(out["medidas"]["pausas_vivas"], [])

    def test_varias_pausas_um_alerta(self):
        keys = [(0, {}), (.2, {})] + [(.2 + k * 1.2 + d, {**REACH, "Spine": (0, 5 * k, 0)}) for k in range(4) for d in (.4, 1.1)]
        out = study(act([*keys, (5.6, {})], 30))
        self.assertEqual(kinds(out), ["pausa_morta"])
        self.assertEqual(len(out["alertas"][0]["trechos"]), 4)

    def test_pausa_curta(self):
        for fps in RATES:
            with self.subTest(fps):
                out = study(gesture(fps, .3))
                self.assertEqual(kinds(out), [])
                self.assertIn("curta", classes(out))

    def test_pausa_com_deriva(self):
        for fps in RATES:
            t = np.arange(int(round(2.2 * fps)) + 1) / fps
            arm = lambda s: -100 * boneco.smooth(np.clip((s - .2) / .35, 0, 1)) - 1.2 * boneco.smooth(np.clip((s - .3) / 2.4, 0, 1))      # noqa: E731
            clip = puppet(boneco.from_curves({"RightArm": lambda s: np.stack([0 * s, arm(s), 0 * s], 1)}, fps, t[-1]))
            with self.subTest(fps):
                out = study(clip)
                self.assertEqual(kinds(out), [])
                self.assertNotIn("morta", classes(out))
                live = out["medidas"]["pausas_vivas"][-1]
                self.assertEqual((live["tipo"], live["partes_vivas"]), ("deriva", ["RightArm"]))
                self.assertGreater(live["continua_direcao"], .8)

    def test_golpe_congelado(self):
        a, b, c = {"RightArm": (0, 60, 0)}, {"RightArm": (0, -60, 0)}, {"RightArm": (0, -110, 0)}
        for stop in (.1333, .4):
            for fps in (24, 30, 60, 120):
                keys = [(0, {}), (.3, a), (.4, b), (.4 + stop, b), (.45 + stop, c), (.9 + stop, c), (1.2 + stop, {})]
                clip = act(keys, fps)
                straight = puppet(boneco.act(keys, fps, ease=lambda t: t), mecanico=False)
                with self.subTest((stop, fps)):
                    self.assertEqual(kinds(study(clip)), [])
                    out = study(straight)
                    self.assertEqual(kinds(out), [])
                    if fps >= 30:
                        self.assertIn("hit_stop", classes(out))
                        self.assertEqual(out["intencionais"][0][2], "golpe congelado")

    def test_desenho_segurado(self):
        for fps, count in ((24, 3), (60, 8), (120, 15)):
            with self.subTest(fps):
                out = study(on(gesture(fps, 1.0), count))
                self.assertEqual(kinds(out), [])
                self.assertTrue(out["medidas"]["segurado"])
                self.assertIn("desenho_segurado", classes(out))
        for fps, count in ((24, 2), (60, 5)):
            self.assertEqual(kinds(study(on(breathe(fps), count))), [])

    def test_blocking(self):
        for fps in (24, 60):
            clip = gesture(60, 1.0)
            rows = np.repeat(np.round(np.linspace(20, 100, 8)).astype(int), fps // 2)
            out = study(resample(clip, rows, float(fps)))
            self.assertEqual(kinds(out), [])
            self.assertTrue(out["medidas"]["segurado"])

    def test_objeto_e_clipe_parado(self):
        for fps in RATES:
            t = np.arange(int(2 * fps) + 1) / fps
            ball = rigid(np.stack([0 * t, 0 * t, np.maximum(0, 1 - 4.9 * t * t)], 1), fps, size=.3)
            out = study(ball)
            self.assertEqual((kinds(out), classes(out)), ([], ["borda"]))
            self.assertEqual(kinds(study(puppet(boneco.idle(fps, alive=False)))), ["clipe_parado"])
        rest = rigid(np.zeros((61, 3)), 30)
        self.assertEqual([(a["tipo"], a["nivel"]) for a in study(rest)["alertas"]], [("clipe_parado", "aviso")])
        self.assertEqual(kinds(study(puppet(boneco.idle(30, alive=False), pose=True))), [])
        self.assertEqual(kinds(study(puppet(boneco.idle(30, .4, alive=False)))), [])

    def test_pausa_nas_pontas(self):
        out = study(act([(0, {}), (1.5, {}), (1.9, REACH), (4.5, REACH)], 30))
        self.assertEqual((kinds(out), classes(out)), ([], ["borda", "borda"]))

    def test_pausa_na_emenda_do_ciclo(self):
        keys = [(0, {}), (.4, {}), (.9, REACH), (1.4, {}), (1.8, {})]
        out = study(act(keys, 30, ciclo=True))
        self.assertEqual(kinds(out), ["pausa_morta"])
        self.assertTrue(out["medidas"]["pausas"][0]["emenda_do_ciclo"])
        self.assertEqual(kinds(study(act(keys, 30))), [])

    def test_mecanico(self):
        for fps in RATES:
            with self.subTest(fps):
                out = study(puppet(boneco.robot(fps)))
                self.assertEqual(kinds(out), [])
                self.assertTrue(out["medidas"]["mecanico"]["vale"])
                self.assertFalse(study(gesture(fps, 1.0))["medidas"]["mecanico"]["vale"])
                self.assertFalse(study(puppet(boneco.walk(fps)))["medidas"]["mecanico"]["vale"])
        self.assertEqual(kinds(study(gesture(30, 1.0, mecanico=True))), [])
        self.assertEqual(kinds(study(puppet(boneco.robot(30), mecanico=False))), ["pausa_morta"])

    def test_pausa_declarada(self):
        out = study(gesture(30, 1.0, pausas=[[.5, 1.6]]))
        self.assertEqual(kinds(out), [])
        self.assertEqual(out["intencionais"][0][2], "pausa declarada")
        self.assertEqual(kinds(study(gesture(30, 1.0, pausas=[[.1, .3]]))), ["pausa_morta"])

    def test_pausa_invisivel(self):
        for fps in RATES:
            with self.subTest(fps):
                out = study(breathe(fps, height=.0008))
                self.assertEqual([(a["tipo"], a["nivel"]) for a in out["alertas"]], [("pausa_invisivel", "aviso")])
        far = breathe(30, height=.0008)
        far.view = ortho(span=.2, center=(0, 0, .6), fixed=True)       # bem de perto passa de 1 px
        self.assertEqual(kinds(study(far)), [])

    def test_pausa_longa_nao_vira_invisivel(self):
        self.assertEqual(kinds(study(gesture(30, 3.0))), ["pausa_morta"])

    def test_malha_viva(self):
        clip, tris = gesture(30, 1.0), np.zeros((0, 3), int)

        def mesh(row, blink=True):
            v = np.zeros((40, 3))
            v[3, 2] = .01 * np.sin(row * .7) * blink
            return v, tris, np.zeros(40, int)
        clip.mesh = mesh
        out = study(clip)
        self.assertEqual(kinds(out), [])
        self.assertIn("malha_viva", classes(out))
        clip.mesh = lambda row: mesh(row, False)
        self.assertEqual(kinds(study(clip)), ["pausa_morta"])

    def test_detalhe_vivo_nao_esconde_o_corpo_congelado(self):
        spin = {"Star": lambda t: np.stack([0 * t, 200 * t, 0 * t], 1)}
        dash = lambda t: np.stack([.5 * boneco.smooth(np.clip((t - .3) / .4, 0, 1)), 0 * t, 0 * t], 1)       # noqa: E731
        for fps in RATES:
            with self.subTest(fps):
                out = study(hat(fps, 2.5, spin, body=dash))
                self.assertEqual(kinds(out), [])
                span = out["medidas"]["corpo_congelado"][-1]
                self.assertEqual(span["partes_vivas"], ["Star"])
                self.assertAlmostEqual(span["duracao"], 1.8, delta=.15)
                self.assertIn("congelado", out["medidas"]["corpo_congelado_texto"])
        wave = {**spin, **{f"Tail{k}": boneco.wave(14, .83, .6 * k) for k in (1, 2, 3)}}
        self.assertEqual(study(hat(30, 2.5, wave, body=dash))["medidas"]["corpo_congelado"], [])


    def test_cada_pausa_com_a_parte_que_se_move_nela(self):
        spin = {"Star": lambda t: np.stack([0 * t, 200 * np.minimum(t, 1.3), 0 * t], 1),
                "Lip": lambda t: np.stack([0 * t, 20 * np.sin(9 * t) * ((t > 1.7) & (t < 3.2)), 0 * t], 1)}
        dash = lambda t: np.stack([.5 * (boneco.smooth(np.clip((t - 1.3) / .4, 0, 1)) + boneco.smooth(np.clip((t - 3.2) / .4, 0, 1))), 0 * t, 0 * t], 1)  # noqa: E731
        text = study(hat(30, 5, spin, body=dash))["medidas"]["corpo_congelado_texto"]
        self.assertIn("Em 0,00 a 1,30 s, só Star se move", text)
        self.assertIn("em 1,70 a 3,20 s, só Lip se move", text)

    def test_contrato_torto_nao_derruba(self):
        out = study(gesture(30, 1.0, corrente_principal="Colunna"))
        self.assertEqual(kinds(out), ["pausa_morta"])
        self.assertIn("corrente_principal", out["nao_avaliado"])
        self.assertEqual(kinds(study(gesture(30, 1.0, pausas=[.5, 1.6]))), [])

    def test_corpo_no_plano_da_camera(self):
        clip = gesture(30, 1.0)
        clip.view = View(np.zeros((4, 4)), 1000, 1000)
        self.assertEqual(kinds(study(clip)), ["pausa_morta"])


class QuadroRepetido(unittest.TestCase):
    def test_conversao_de_fps(self):
        base = phrases(24)
        rows = (np.arange(int(2.7 * 30)) * .8 + 1e-6).astype(int)
        out = study(resample(base, rows, 30.0))
        self.assertEqual(kinds(out).count("quadro_repetido"), 1)
        self.assertGreaterEqual(out["medidas"]["quadros_repetidos"], 3)
        up = study(resample(base, (np.arange(int(2.7 * 60)) * .4 + 1e-6).astype(int), 60.0))
        self.assertNotIn("quadro_repetido", kinds(up))
        self.assertAlmostEqual(up["medidas"]["desenhos_por_s"], 24, delta=6.1)

    def test_clipes_limpos(self):
        for fps in RATES:
            for clip in (phrases(fps), puppet(boneco.punch(fps)), puppet(boneco.walk(fps))):
                self.assertEqual(study(clip)["medidas"]["quadros_repetidos"], 0)

    def test_parte_em_2s_nao_e_repeticao(self):
        clip = puppet(boneco.walk(24, cycles=4))
        rows = np.arange(clip.count)
        rows[40:70] = rows[40:70] // 2 * 2
        self.assertNotIn("quadro_repetido", kinds(study(resample(clip, rows, 24.0))))


class Secundaria(unittest.TestCase):
    def test_partes(self):
        groups = holds.body_parts(hat(30, 1))
        self.assertEqual(set(groups), {"tronco", "Tail", "Lip", "Star"})
        self.assertEqual(len(groups["Star"]), 3)
        clip = hat(30, 1)
        self.assertEqual(sorted(clip.names[i] for i in groups["tronco"]), ["Body", "Crown", "Root"])
        whole = holds.body_parts(puppet(boneco.walk(30, tail=True)))
        self.assertEqual(set(whole), {"tronco", "LeftArm", "RightArm", "LeftLeg", "RightLeg", "Tail1"})

    def test_tudo_junto(self):
        for fps in (24, 30, 60, 120):
            with self.subTest(fps):
                out = study(phrases(fps))
                self.assertIn("tudo_junto", kinds(out))
                self.assertLessEqual(max(b["abertura"] for b in out["medidas"]["batidas"] if b["abertura"] is not None), .009)
                for late in (.02, .05):
                    other = study(phrases(fps, late))
                    self.assertNotIn("tudo_junto", kinds(other))
                    self.assertGreater(min(b["abertura"] for b in other["medidas"]["batidas"] if b["abertura"] is not None), .017)
        self.assertNotIn("tudo_junto", kinds(study(phrases(12))))

    def test_corpo_segurado_com_raiz_solta_nao_e_tudo_junto(self):
        for fps, hold, build in ((24, 6, lambda f: puppet(boneco.jump(f))), (60, 20, phrases)):
            clip = on(build(fps), hold)
            go = np.stack([.02 * clip.times, 0 * clip.times, 0 * clip.times], 1)[:, None]
            clip.heads, clip.tails = clip.heads + go, clip.tails + go
            out = study(clip)
            self.assertEqual(kinds(out), [], fps)
            self.assertIn("tudo_junto", out["nao_avaliado"])

    def test_nao_avisa_junto(self):
        clip = phrases(30)
        clip.contract = {"mecanico": True}
        self.assertEqual(kinds(study(clip)), [])
        for build in (boneco.punch, boneco.jump, boneco.walk, boneco.robot, boneco.idle):
            self.assertEqual(kinds(study(puppet(build(30)))), [], build.__name__)

    def test_caminhada(self):
        for fps in RATES:
            out = study(puppet(boneco.walk(fps, cycles=3)))
            self.assertEqual(kinds(out), [])
            self.assertTrue(out["medidas"]["ciclo"])
            power = out["medidas"]["energia"]
            self.assertLess(power["LeftArm"]["media"], power["LeftLeg"]["media"])

    def test_soco(self):
        for fps in RATES:
            out = study(puppet(boneco.punch(fps)))
            self.assertEqual(kinds(out), [])
            hit = min(out["medidas"]["batidas"], key=lambda b: abs(b["segundo"] - .76))
            size = {k: p["tamanho"] for k, p in hit["partes"].items()}
            self.assertGreater(size["RightArm"], .85)
            self.assertLess(max(size.get(k, 0) for k in ("LeftArm", "LeftLeg", "RightLeg")), .3)

    def test_corpo_em_bloco(self):
        go = lambda t: np.stack([boneco.smooth(np.clip((t - .3) / .6, 0, 1)), 0 * t, 0 * t], 1)               # noqa: E731
        for bones in (None, {"Hips": lambda t: np.stack([0 * t, 0 * t, 80 * boneco.smooth(np.clip((t - .3) / .6, 0, 1))], 1)}):
            out = study(puppet(boneco.from_curves(bones or {}, 30, 1.5, go)))
            self.assertEqual([list(b["partes"]) for b in out["medidas"]["batidas"]], [["tronco"]])

    def test_estrela_parada_nao_ganha_energia(self):
        dash = lambda t: np.stack([.5 * boneco.smooth(np.clip((t - .3) / .4, 0, 1)), 0 * t, 0 * t], 1)       # noqa: E731
        self.assertLess(study(hat(30, 1.5, body=dash))["medidas"]["energia"]["Star"]["pico"], 1e-6)

    def dash_hat(self, fps, swing, start=.3, **contract):
        """O corpo avança de 0,3 a 0,7 s; a cauda dá um golpe de `swing` graus a partir de `start`."""
        push = lambda t: boneco.smooth(np.clip((t - .3) / .4, 0, 1))                                         # noqa: E731
        whip = lambda t: np.stack([0 * t, swing * boneco.smooth(np.clip((t - start) / .4, 0, 1)), 0 * t], 1)  # noqa: E731
        return hat(fps, 2.4, {"Tail1": whip}, body=lambda t: np.stack([.35 * push(t), 0 * t, 0 * t], 1), **contract)

    def test_secundaria_declarada(self):
        for fps in RATES:
            with self.subTest(fps):
                self.assertEqual(kinds(study(self.dash_hat(fps, 140))), [])
                said = {"principal": "tronco", "secundaria": "Tail"}
                out = study(self.dash_hat(fps, 140, **said))
                self.assertEqual([(a["tipo"], a["nivel"], a["parte"]) for a in out["alertas"]], [("secundaria_domina", "alerta", "Tail")])
                self.assertEqual(kinds(study(self.dash_hat(fps, 25, **said))), [])
                self.assertNotIn("secundaria_domina", kinds(study(self.dash_hat(fps, 140, 1.3, **said))))
        self.assertEqual(study(self.dash_hat(30, 87, principal="tronco", secundaria="Tail"))["alertas"][0]["nivel"], "aviso")
        self.assertIn("secundaria", study(self.dash_hat(30, 87, principal="tronco", secundaria="Asa"))["nao_avaliado"])

    def pulse(self, fps, at, **contract):
        """O corpo avança por 0,8 s; a boca dá um pulso de 0,12 s em `at`."""
        push = lambda t: np.stack([.8 * boneco.smooth(np.clip((t - .6) / .8, 0, 1)), 0 * t, 0 * t], 1)       # noqa: E731
        lip = lambda t: np.stack([0 * t, 25 * np.sin(np.pi * np.clip((t - at) / .12, 0, 1)) ** 2, 0 * t], 1)  # noqa: E731
        return hat(fps, 2.0, {"Lip": lip}, body=push, **contract)

    def test_acento_escondido(self):
        for fps in (24, 30, 60, 120):
            with self.subTest(fps):
                said = {"principal": "tronco", "acento": "Lip"}
                self.assertEqual(kinds(study(self.pulse(fps, .94, **said))), ["acento_escondido"])
                self.assertEqual(kinds(study(self.pulse(fps, .2, **said))), [])
                self.assertEqual(kinds(study(self.pulse(fps, .94, principal="tronco"))), [])


class Invariancia(unittest.TestCase):
    def test_escala_e_direcao(self):
        turn = boneco.turn(np.array([[0, 0, 90.0]]))[0]
        for build in (lambda: gesture(30, 1.0), lambda: phrases(30), lambda: puppet(boneco.punch(30)), lambda: breathe(30)):
            first = study(build())
            for size, rot in ((.01, np.eye(3)), (100, np.eye(3)), (1, turn)):
                clip = build()
                other = puppet({"fps": clip.fps, "names": clip.names, "parents": clip.parents, "heads": clip.heads @ rot.T * size,
                                "tails": clip.tails @ rot.T * size, "turns": rot @ clip.turns}, **clip.contract)
                out = study(other)
                self.assertEqual(kinds(out), kinds(first))
                self.assertEqual(classes(out), classes(first))
                self.assertEqual([b["principal"] for b in out["medidas"]["batidas"]], [b["principal"] for b in first["medidas"]["batidas"]])
                for a, b in zip(out["medidas"]["pausas_vivas"], first["medidas"]["pausas_vivas"]):
                    self.assertAlmostEqual(a["excursao"], b["excursao"], places=4)

    def test_tudo_vira_json(self):
        clips = [puppet(build(fps)) for build in (boneco.punch, boneco.walk, boneco.idle, boneco.jump, boneco.raise_arms, boneco.robot) for fps in RATES]
        clips += [puppet(boneco.raise_arms(30, False)), puppet(boneco.punch(30, tail=True)), from_joints(boneco.walk(30)),
                  clips[0].slice(0, 1), clips[0].slice(0, 0), clips[0].slice(30, 45)]
        spin = boneco.turn(np.stack([np.zeros(60), np.zeros(60), np.arange(60) * 9.0], 1))
        clips += [rigid(np.zeros((60, 3)), 30, spin), rigid(np.cumsum(np.ones((60, 3)) * .01, 0), 60)]
        for clip in clips:
            out = study(clip)
            self.assertEqual(set(out), {"medidas", "alertas", "nao_avaliado", "intencionais"})
            self.assertEqual([k for k in kinds(out) if k != "tudo_junto"], [], clip.fps)
        self.assertTrue(all(len(v) == 3 for v in holds.LIMITS.values()))

    def test_com_camera_e_sem_rotacoes(self):
        clip = puppet(boneco.punch(30))
        clip.view = ortho(fixed=True)
        self.assertAlmostEqual(sum(study(clip)["medidas"]["energia_na_tela"].values()), 1, delta=.01)
        data = boneco.punch(30)
        data["turns"] = None
        self.assertEqual(study(puppet(data))["medidas"]["batidas"][0]["principal"], study(puppet(boneco.punch(30)))["medidas"]["batidas"][0]["principal"])


if __name__ == "__main__":
    unittest.main()
