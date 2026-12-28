"""Arcos: quina, desenho fora do caminho, serrilha e membro em linha reta, de 12 a 120 fps. Só NumPy."""
from __future__ import annotations

import json
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))
sys.path.insert(0, HERE)
sys.modules.setdefault("motion_lens_parts", type(sys)("motion_lens_parts")).__path__ = [os.path.dirname(HERE)]
import boneco  # noqa: E402
from motion_lens_parts.principles import arcs  # noqa: E402
from motion_lens_parts.principles.clip import Clip, View, from_joints, ortho, rigid  # noqa: E402

RATES = (12, 24, 30, 60, 120)
S = 1.7
W = 2 * np.pi


def ease(u):
    u = np.clip(u, 0, 1)
    return u * u * u * (10 - 15 * u + 6 * u * u)


def line(fps, seconds):
    return np.arange(int(round(seconds * fps)) + 1) / fps


def ball(x, y, z, fps, **more) -> Clip:
    x, y, z = np.broadcast_arrays(x, y, z)
    return rigid(np.stack([x, y, z], 1).astype(float), fps, size=S, **more)


def kinds(result, level="alerta"):
    return [a["tipo"] for a in result["alertas"] if a["nivel"] == level]


def corner(fps, at=.7, degrees=90.0, speed=2.0, seconds=1.4, **more):
    t = line(fps, seconds)
    s, a = speed * (t - at), np.radians(degrees)
    return ball(np.where(s < 0, s, s * np.cos(a)), 0 * t, 3 + np.where(s < 0, 0, s * np.sin(a)), fps, **more)


def wave(fps, bump=0.0):
    """Aceno de 90 graus em 0,9 s; `bump` tira um desenho do caminho, para fora."""
    t = line(fps, .9)
    a = np.radians(90) * ease(t / .9)
    x = np.stack([.7 * np.sin(a), 0 * t, 1.4 - .7 * np.cos(a)], 1)
    k = int(round(.42 * fps))
    x[k] += bump * np.array([np.sin(a[k]), 0, -np.cos(a[k])])
    return x, k


def arm(fps, angles, straight, seconds=.5, rest=.3, reach=.6, bend=None):
    """Braço de dois ossos entre poses em graus; a mão vai em linha reta (IK) ou em arco (FK)."""
    t = line(fps, len(angles) * (seconds + rest))
    hand = np.zeros((len(t), 3))
    base = np.array([0, 0, 1.4])
    place = lambda f: base + reach * np.stack([np.sin(np.radians(f)), 0 * f, -np.cos(np.radians(f))], -1)            # noqa: E731
    f = np.full(len(t), float(angles[0]))
    hand[:] = place(f)
    for i, (a, b) in enumerate(zip(angles, angles[1:])):
        u = ease((t - rest - i * (seconds + rest)) / seconds)
        on = u > 0
        path = place(np.array(a, float)) + (place(np.array(b, float)) - place(np.array(a, float))) * u[:, None] if straight else place(a + (b - a) * u)
        hand[on] = path[on]
    return limb(fps, hand, base)


def limb(fps, hand, base):
    """Membro de dois ossos que leva a ponta por `hand`."""
    d = hand - base
    r = np.linalg.norm(d, axis=1)
    side = np.stack([d[:, 2], 0 * r, -d[:, 0]], 1) / r[:, None]
    elbow = base + d / 2 + side * np.sqrt(np.maximum(.33 ** 2 - (r / 2) ** 2, 0))[:, None]
    n = len(hand)
    fixed = lambda *p: np.tile(np.array(p, float), (n, 1))                                                          # noqa: E731
    heads = np.stack([fixed(0, 0, .1), fixed(0, 0, .9), fixed(0, 0, 1.4), elbow], 1)
    tails = np.stack([fixed(0, 0, .9), fixed(0, 0, 1.4), elbow, hand], 1)
    return Clip(fps, ["Hips", "Chest", "LeftArm", "LeftForeArm"], [-1, 0, 1, 2], heads, tails,
                chains={"Spine": ("Hips", "Chest"), "LeftArm": ("LeftArm", "LeftForeArm")}, size=S)


def puppets(fps):
    make = {"soco": boneco.punch(fps), "soco com cauda": boneco.punch(fps, tail=True), "soco seco": boneco.punch(fps, windup=False, follow=False),
            "andar": boneco.walk(fps),
            "andar com cauda": boneco.walk(fps, tail=True), "parado": boneco.idle(fps), "morto": boneco.idle(fps, alive=False), "pulo": boneco.jump(fps),
            "pulo sem preparo": boneco.jump(fps, windup=False), "gemeos": boneco.raise_arms(fps), "bracos": boneco.raise_arms(fps, together=False),
            "robo": boneco.robot(fps)}
    tail = {"Tail": ("Tail1", "Tail2", "Tail3", "Tail4")}
    return {name: from_joints(data, chains=boneco.CHAINS | tail) for name, data in make.items()}


def moved(clip: Clip, scale=1.0, degrees=0.0) -> Clip:
    r = boneco.turn(np.array([[0, 0, degrees]]))[0]
    return Clip(clip.fps, clip.names, clip.parents, clip.heads @ r.T * scale, clip.tails @ r.T * scale, None if clip.turns is None else r @ clip.turns,
                clip.chains, clip.roles,
                size=clip.size * scale if clip.rigid else 0.0, contract=clip.contract)


class Quina(unittest.TestCase):
    def test_canto_a_velocidade_constante(self):
        for fps in RATES[1:]:
            for at in (.7, .7 + .5 / fps, .7 + .3 / fps):
                with self.subTest(fps=fps, at=at):
                    out = arcs.analyze(corner(fps, at))
                    self.assertEqual(kinds(out), ["quina_no_arco"])
                    top = out["alertas"][0]
                    self.assertAlmostEqual(top["valor"], 90, delta=1)
                    self.assertLessEqual(abs(top["segundo"] - at), 1 / fps + 1e-3)

    def test_poucos_desenhos_nao_avalia(self):
        out = arcs.analyze(corner(12))
        self.assertFalse(out["alertas"])
        self.assertLessEqual({"quina", "quadro_fora_do_arco", "serrilha"}, set(out["nao_avaliado"]))

    def test_lados_com_velocidades_diferentes(self):
        t = line(60, 1.4)
        s = t - .7
        out = arcs.analyze(ball(np.where(s < 0, 2 * s, 0), 0, 3 + np.where(s < 0, 0, 1.3 * s), 60))
        self.assertEqual(kinds(out), ["quina_no_arco"])
        self.assertIn("sem frear antes", out["alertas"][0]["texto"])           # depois da quina a velocidade cai: não se diz que ela se mantém

    def test_contato_declarado(self):
        for fps in (24, 60, 120):
            out = arcs.analyze(corner(fps, contract={"contatos": [.7]}))
            self.assertFalse(out["alertas"])
            self.assertEqual(out["medidas"]["quina"][0]["motivo"], "contato")
        self.assertTrue(arcs.analyze(corner(60, contract={"contatos": [.4]}))["alertas"])

    def test_quadro_certo_a_120(self):
        for at in (.6, .7, .7 + 1 / 120):
            self.assertAlmostEqual(arcs.analyze(corner(120, at, 99))["alertas"][0]["quadro"], at * 120, delta=.01)

    @staticmethod
    def square(fps, start=0.0, **contract):
        """Volta de 2 s num quadrado, com um canto na emenda quando `start` é 0."""
        go = (line(fps, 2.0) * 2 + start) % 4
        x = np.array([(0, 1), (1, 1), (1, 0), (0, 0), (0, 1)]) * .6 * S
        return ball(np.interp(go, range(5), x[:, 0]), 0, 3 + np.interp(go, range(5), x[:, 1]), fps, contract=contract)

    def test_quina_na_emenda_do_ciclo(self):
        for fps in RATES[1:]:
            with self.subTest(fps=fps):
                at = lambda clip: [a["quadros"] for a in arcs.analyze(clip)["alertas"]]                             # noqa: E731
                side = fps // 2                                             # o canto de baixo, vindo de cima, conta como chão
                self.assertEqual(at(self.square(fps, ciclo=True)), [[0, side, 3 * side]])
                self.assertEqual(at(self.square(fps)), [[side, 3 * side]])
                self.assertEqual(at(self.square(fps, ciclo=True, contatos=[0])), [[side, 3 * side]])
                self.assertEqual(at(self.square(fps, ciclo=True, contatos=[2.0])), [[side, 3 * side]])
                self.assertNotIn(0, at(self.square(fps, .5, ciclo=True))[0])
                opened = arcs.analyze(ball(np.linspace(0, 1, fps), 0, 3, fps, contract={"ciclo": True}))
                self.assertIn("quina_na_emenda", opened["nao_avaliado"])
                for data in (boneco.walk(fps, 2, tail=True), boneco.idle(fps)):
                    self.assertEqual(at(from_joints(data, chains=boneco.CHAINS, contract={"ciclo": True})), [])

    def test_bate_no_meio_de_um_osso(self):
        for fps in RATES[1:]:
            s = 1.8 * (line(fps, 1.6) - .8)
            hand = np.stack([.25 + np.where(s < 0, .3 * s, .95 * s), 0 * s + .09, .72 + np.where(s < 0, -.95 * s, .3 * s)], 1)
            c = limb(fps, hand, np.array([0, .1, 1.4]))
            spots = [np.tile(p, (c.count, 1)) for p in ((.0, .09, .95), (.5, .09, .49), (.5, .09, .04))]
            thigh = Clip(fps, c.names + ["LeftUpLeg", "LeftLeg"], c.parents + [0, 4], np.concatenate([c.heads, np.stack(spots[:2], 1)], 1),
                         np.concatenate([c.tails, np.stack(spots[1:], 1)], 1), chains={**c.chains, "LeftLeg": ("LeftUpLeg", "LeftLeg")})
            out = arcs.analyze(thigh)
            self.assertEqual(([q["motivo"] for q in out["medidas"]["quina"]], out["alertas"]), (["encosta em LeftLeg"], []), fps)
            self.assertEqual(kinds(arcs.analyze(c)), ["quina_no_arco"], fps)

    def test_texto_nao_poe_a_culpa_numa_ponta_so(self):
        t = line(60, 1.4)
        turn = lambda at: np.where(t < at, t - at, 0), lambda at: np.where(t < at, 0, t - at)                       # noqa: E731
        far = lambda at, x: np.stack([2 * turn[0](at) + x, 0 * t, 3 + 2 * turn[1](at)], 1)                          # noqa: E731
        base = np.tile([0., 0, 0], (len(t), 1))
        tips = np.stack([base + (0, 0, 1), far(.5, 0), far(.9, 9)], 1)
        clip = Clip(60, ["Raiz", "PontaA", "PontaB"], [-1, 0, 0], np.stack([base, base, base], 1), tips, chains={"Par": ("PontaA", "PontaB")}, size=S)
        (found,) = arcs.analyze(clip)["alertas"]
        self.assertEqual(found["quadros"], [30, 54])
        self.assertIn("o caminho quebra até 90 graus", found["texto"])

    def test_mecanico_declarado(self):
        self.assertFalse(arcs.analyze(corner(60, contract={"mecanico": True}))["alertas"])

    def test_curvas_e_gestos_sem_quina(self):
        for fps in RATES:
            t = line(fps, 1.2)
            a = np.radians(200) * ease((t - .4) / .13)
            go = np.clip(1 - np.abs(t - .6) / .2, 0, 1)
            walk_foot = np.stack([.3 * np.cos(W * t), 0 * t, .1 * np.maximum(np.sin(W * t), 0)], 1)
            fall = .4
            for name, clip in {"golpe redondo": ball(.7 * np.cos(a), 0, 1 + .7 * np.sin(a), fps), "vai e volta": ball(.6 * go, 0, 1.2, fps),
                               "quique": ball(.5 * t, 0, np.abs(1 - ((t % (2 * fall)) - fall) ** 2 / fall ** 2), fps),
                               "pe": rigid(walk_foot, fps, size=S), "quadril correndo": ball(3 * t, .02 * np.sin(W * 1.5 * t), 1 + .04 * np.sin(W * 3 * t),
                                                                                             fps),
                               "saltita": ball(.9 * t, 0, 1 + .045 * np.sin(W * 4 * t), fps)}.items():
                with self.subTest(fps=fps, name=name):
                    self.assertFalse(arcs.analyze(clip)["alertas"])

    def test_ida_e_volta_e_listada(self):
        t = line(60, 1.2)
        found = arcs.analyze(ball(.6 * np.clip(1 - np.abs(t - .6) / .2, 0, 1), 0, 1.2, 60))["medidas"]["quina"]
        self.assertEqual([q["motivo"] for q in found], ["dobra para trás"])

    def test_defeito_do_corpo_nao_se_repete_nas_partes(self):
        data = boneco.idle(60, 1.4, alive=False)
        s = 1.2 * (np.arange(len(data["heads"])) / 60 - .7)
        go = np.stack([np.where(s < 0, s, 0), 0 * s, 2 + np.where(s < 0, 0, s)], 1)[:, None]
        out = arcs.analyze(from_joints(data | {"heads": data["heads"] + go, "tails": data["tails"] + go}, chains=boneco.CHAINS))
        self.assertEqual([(a["tipo"], a["nivel"], a["parte"]) for a in out["alertas"]], [("quina_no_arco", "aviso", "corpo")])


class Camera(unittest.TestCase):
    def test_um_braco_sozinho_nao_e_o_corpo_inteiro(self):
        for fps in (24, 30, 60, 120):
            hit = arcs.analyze(from_joints(boneco.trace(fps, corners=True), chains=boneco.CHAINS))["alertas"]
            self.assertEqual({(a["tipo"], a["parte"]) for a in hit}, {("quina_no_arco", "RightArm")}, fps)
            self.assertEqual(arcs.analyze(from_joints(boneco.trace(fps), chains=boneco.CHAINS))["alertas"], [], fps)

    def test_quina_em_profundidade_nao_aparece(self):
        self.assertFalse(arcs.analyze(corner(60, view=ortho((0, 0, 1), span=6, center=(0, 0, 3), fixed=True)))["alertas"])
        self.assertTrue(arcs.analyze(corner(60, view=ortho((0, 1, 0), span=6, center=(0, 0, 3), fixed=True)))["alertas"])

    def test_fora_do_enquadramento(self):
        out = arcs.analyze(corner(60, view=ortho((0, 1, 0), center=(20, 0, 3), span=6, fixed=True)))
        self.assertEqual((kinds(out), kinds(out, "aviso")), ([], ["quina_no_arco"]))

    def test_camera_livre_nao_decide(self):
        self.assertTrue(arcs.analyze(corner(60, view=ortho((0, 0, 1), span=6)))["alertas"])

    def test_corpo_no_plano_da_camera(self):
        out = arcs.analyze(corner(60, view=View(np.zeros((4, 4)), 1000, 1000)))
        json.dumps(out, allow_nan=False)
        self.assertEqual(kinds(out), ["quina_no_arco"])

    def test_corte_de_camera(self):
        clip = corner(60, view=None)
        a, b = ortho((0, 1, 0), span=6).matrix, ortho((1, 0, 0), center=(3, 9, 0), span=6).matrix
        clip.view = View(np.stack([a if i < 60 else b for i in range(clip.count)]), 1000, 1000)
        self.assertEqual(kinds(arcs.analyze(clip)), ["quina_no_arco"])
        t = line(60, 1.4)
        clean = ball(t, 0, 1 + .3 * np.sin(W * .7 * t), 60, view=clip.view)
        self.assertFalse(arcs.analyze(clean)["alertas"])

    def test_desvio_menor_que_um_pixel(self):
        x, _ = wave(60, .022)
        self.assertFalse(arcs.analyze(rigid(x, 60, size=S, view=ortho(span=40, fixed=True)))["alertas"])
        self.assertTrue(arcs.analyze(rigid(x, 60, size=S, view=ortho(center=(.3, 0, 1.2), span=2, fixed=True)))["alertas"])


class Fora(unittest.TestCase):
    def test_um_quadro_deslocado(self):
        for fps in (30, 60, 120):
            with self.subTest(fps=fps):
                x, k = wave(fps, .022)
                out = arcs.analyze(rigid(x, fps, size=S, first=10))
                self.assertEqual(kinds(out), ["quadro_fora_do_arco"])
                top = out["alertas"][0]
                self.assertEqual(top["quadro"], k + 10)
                clean, _ = wave(fps)
                self.assertLess(np.linalg.norm(x[k] + top["mover"] - clean[k]), .003)
                self.assertFalse(arcs.analyze(rigid(clean, fps, size=S))["alertas"])

    def test_24_so_mede(self):
        out = arcs.analyze(rigid(wave(24, .022)[0], 24, size=S))
        self.assertFalse(out["alertas"])
        self.assertIn("quadro_fora_do_arco", out["nao_avaliado"])

    def test_adiantado_no_caminho_e_espacamento(self):
        t = line(60, .9)
        x = np.stack([1.5 * t, 0 * t, 1 + 0 * t], 1)
        x[25, 0] += .02
        self.assertFalse(arcs.analyze(rigid(x, 60, size=S))["alertas"])

    def test_tranco_no_extremo_de_um_gesto_rapido(self):
        x = np.array([.7, .6, .45, .24, 0, -.3, -.02, -.25, .2, .36, .56, .63, .66, .67, .67])
        out = arcs.analyze(ball(x, 0, 1, 30))
        self.assertEqual([(a["tipo"], a["quadro"]) for a in out["alertas"]], [("quadro_fora_do_arco", 6)])
        x[6] = -.31
        self.assertFalse(arcs.analyze(ball(x, 0, 1, 30))["alertas"])

    def test_tremor_alternado_e_preparo_curto(self):
        shake = np.r_[np.zeros(8), .05 * (-1.0) ** np.arange(8), np.zeros(8)]
        windup = np.r_[np.zeros(8), -.06, -.06, .2, .5, .7, .75, np.full(8, .76)]
        for fps in (30, 60):
            for x in (shake, windup):
                self.assertFalse(arcs.analyze(ball(x, 0, 1, fps))["alertas"])

    def test_osso_que_causou(self):
        angles = {b: np.zeros((121, 3)) for b in boneco.BODY}
        t = np.arange(121) / 60
        angles["RightArm"][:, 1] = -60 * np.sin(W * .5 * t)
        angles["RightForeArm"][:, 1] = -20
        angles["RightForeArm"][55, 0] += 12
        data = {"fps": 60.0, **boneco.joints(angles, np.zeros((121, 3)), boneco.BODY)}
        out = arcs.analyze(from_joints(data, chains=boneco.CHAINS))
        self.assertEqual([(a["tipo"], a["parte"], a["osso"], a["quadro"]) for a in out["alertas"]], [("quadro_fora_do_arco", "RightArm", "RightForeArm", 55)])


class Serrilha(unittest.TestCase):
    @staticmethod
    def path(fps, hz, side, fade=0.0, speed=1.0):
        t = line(fps, 1.5)
        return ball(speed * t, 0, 1 + .2 * np.sin(1.5 * t) + side * np.exp(-fade * t) * np.sin(W * hz * t), fps)

    def test_serrilha(self):
        for fps in RATES[1:]:
            for hz, side in ((6, .004), (8, .006)):
                with self.subTest(fps=fps, hz=hz):
                    out = arcs.analyze(self.path(fps, hz, side))
                    self.assertEqual(kinds(out), ["serrilha_na_rota"])
                    self.assertAlmostEqual(out["medidas"]["serrilha"][0]["hz"], hz, delta=.35)

    def test_o_que_nao_e_serrilha(self):
        noise = np.random.default_rng(4).normal(size=(181, 3)) * .0005
        for fps in RATES:
            t = line(fps, 1.5)
            for name, clip in {"corrida": self.path(fps, 3, .02), "cauda": self.path(fps, 2, .15), "gelatina": self.path(fps, 6, .02, fade=4),
                               "tremor no lugar": self.path(fps, 8, .006, speed=.02),
                               "captura": rigid(np.stack([t, 0 * t, 1 + 0 * t], 1) + noise[:len(t)], fps, size=S)}.items():
                with self.subTest(fps=fps, name=name):
                    self.assertFalse(arcs.analyze(clip)["alertas"])

    def test_frequencia_minima(self):
        rate, tops = 120, [5, 15, 25, 33, 45, 55, 63]                     # 25 -> 33 -> 45 no mesmo lado: o topo que fica está a mais de 0,1 s
        rest = np.zeros((90, 3))
        for i, side in zip(tops, (4, -4, 4, -4, -5, 4, -4)):
            rest[i - 2:i + 3, 1] = side * 1e-3 * np.array([.4, .8, 1, .8, .4])
        rest[37:42, 1] = -2e-3
        calm = np.stack([np.arange(90) / rate, np.zeros(90), np.zeros(90)], 1)
        self.assertIsNone(arcs.wobble(rest, calm, rate, 1.0))

    def test_corpo_em_2s_com_a_raiz_em_todos_os_quadros(self):
        for fps, hold in ((24, 2), (30, 2), (60, 3), (60, 5), (120, 5)):
            for data in (boneco.walk(fps, 3), boneco.punch(fps), boneco.jump(fps), boneco.raise_arms(fps, False)):
                rows = np.arange(len(data["heads"])) // hold * hold
                t = np.arange(len(rows)) / fps
                go = np.stack([.8 * t, .1 * np.sin(np.pi * t), 0 * t], 1)[:, None]
                out = arcs.analyze(from_joints(data | {"heads": data["heads"][rows] + go, "tails": data["tails"][rows] + go, "turns": data["turns"][rows]},
                                               chains=boneco.CHAINS))
                self.assertEqual(out["alertas"], [], (fps, hold))
                self.assertIn("serrilha", out["nao_avaliado"])

    def test_depois_do_contato(self):
        clip = self.path(60, 8, .006)
        clip.contract["contatos"] = [-.02 + arcs.analyze(clip)["medidas"]["serrilha"][0]["segundo"]]
        self.assertFalse(arcs.analyze(clip)["alertas"])


class Trechos(unittest.TestCase):
    def test_razao_do_arco(self):
        for fps in (12, 24, 60, 120):
            for degrees in (30, 60, 90, 120):
                with self.subTest(fps=fps, degrees=degrees):
                    line_, arc = (arcs.analyze(arm(fps, [-degrees / 2, degrees / 2], s))["medidas"]["flecha_do_trecho"] for s in (True, False))
                    ratio = lambda strokes: [s["razao_arco"] for s in strokes if s["parte"] == "LeftArm"]                  # noqa: E731
                    self.assertAlmostEqual(ratio(line_)[0], 0, delta=.02)
                    self.assertAlmostEqual(ratio(arc)[0], 1, delta=.08 if fps == 12 else .04)

    def test_so_avisa_com_dois_trechos_retos(self):
        for fps in (12, 24, 60):
            self.assertFalse(arcs.analyze(arm(fps, [-45, 45], True))["alertas"])
            self.assertFalse(arcs.analyze(arm(fps, [-45, 45, -45], False))["alertas"])
            out = arcs.analyze(arm(fps, [-45, 45, -45], True))
            self.assertEqual([(a["tipo"], a["nivel"], a["parte"]) for a in out["alertas"]], [("membro_em_linha_reta", "aviso", "LeftArm")])

    def test_soco_reto_e_pe_no_chao(self):
        t = line(24, 2.4)
        go = ease((t % 1.2) / .3) - ease((t % 1.2 - .6) / .3)
        near, far = np.array([.2, 0, 1.55]), np.array([.62, 0, 1.45])
        slide = np.stack([.4 * np.cos(W * t / 1.2), 0 * t, .92 + 0 * t], 1)
        for hand in (near + (far - near) * go[:, None], slide):
            out = arcs.analyze(limb(24, hand, np.array([0, 0, 1.4])) if hand is not slide else Clip(
                24, ["Hips", "Chest", "LeftUpLeg", "LeftLeg"], [-1, 0, 0, 2],
                np.stack([0 * hand + (0, 0, 1.5), 0 * hand + (0, 0, 1.9), 0 * hand + (0, 0, 1.5), hand / 2 + (0, 0, .75)], 1),
                np.stack([0 * hand + (0, 0, 1.9), 0 * hand + (0, 0, 2.4), hand / 2 + (0, 0, .75), hand], 1),
                chains={"Spine": ("Hips", "Chest"), "LeftLeg": ("LeftUpLeg", "LeftLeg")}, size=S))
            self.assertGreaterEqual(sum(s["giro"] is not None for s in out["medidas"]["flecha_do_trecho"]), 2)
            self.assertFalse(out["alertas"])

    def test_trilho_e_mecanico(self):
        for contract in ({"trilhos": ["LeftArm"]}, {"trilhos": "LeftArm"}, {"mecanico": True}):
            clip = arm(24, [-45, 45, -45], True)
            clip.contract = contract
            self.assertFalse(arcs.analyze(clip)["alertas"])

    def test_objeto(self):
        t = line(60, .8)
        a = np.radians(60) * ease((t - .1) / .5)
        out = arcs.analyze(ball(1.5 * np.cos(a), 0, 1.5 * np.sin(a), 60))["medidas"]["flecha_do_trecho"]
        self.assertEqual(len(out), 1)
        self.assertAlmostEqual(out[0]["flecha"], .134, delta=.004)


class Clipes(unittest.TestCase):
    def test_boneco_sem_alarme_e_json(self):
        for fps in RATES:
            for name, clip in puppets(fps).items():
                with self.subTest(fps=fps, name=name):
                    out = arcs.analyze(clip)
                    json.dumps(out, allow_nan=False)
                    self.assertEqual([a["texto"] for a in out["alertas"]], [])

    def test_robo_reconhecido(self):
        for fps in (24, 60, 120):
            self.assertTrue(arcs.seems_mechanical(puppets(fps)["robo"]))
            self.assertFalse(any(arcs.seems_mechanical(c) for n, c in puppets(fps).items() if n != "robo"))

    def test_desenho_segurado(self):
        for fps, hold in ((24, 2), (30, 2), (60, 3), (120, 5)):
            for name, clip in puppets(fps).items():
                rows = np.arange(clip.count) // hold * hold
                held = Clip(clip.fps, clip.names, clip.parents, clip.heads[rows], clip.tails[rows], clip.turns[rows], clip.chains)
                with self.subTest(fps=fps, hold=hold, name=name):
                    self.assertFalse(arcs.analyze(held)["alertas"])

    def test_conversao_de_24_para_60(self):
        clip = corner(24)
        rows = (np.arange(int(clip.count * 2.5) - 2) / 2.5 + 1e-9).astype(int)
        out = arcs.analyze(rigid(clip.heads[rows, 0], 60, size=S))
        self.assertAlmostEqual(out["medidas"]["desenhos_por_segundo"], 24, delta=.5)
        self.assertEqual(kinds(out), ["quina_no_arco"])
        slash = line(24, 1.2)
        a = np.radians(200) * ease((slash - .3) / .4)
        round_ = np.stack([.7 * np.cos(a), 0 * a, .7 * np.sin(a)], 1)
        self.assertFalse(arcs.analyze(rigid(round_[rows[rows < len(round_)]], 60, size=S))["alertas"])

    def test_escala_e_direcao(self):
        cases = [corner(60), rigid(wave(60, .022)[0], 60, size=S), Serrilha.path(60, 8, .006), arm(60, [-45, 45, -45], True), puppets(60)["soco"],
                 puppets(30)["andar com cauda"]]
        for i, clip in enumerate(cases):
            plain = arcs.analyze(moved(clip))
            for scale, degrees in ((.01, 0), (100, 0), (1, 90)):
                with self.subTest(case=i, scale=scale, degrees=degrees):
                    other = arcs.analyze(moved(clip, scale, degrees))
                    self.assertEqual([(a["tipo"], a["quadro"], a["parte"]) for a in plain["alertas"]],
                                     [(a["tipo"], a["quadro"], a["parte"]) for a in other["alertas"]])
                    for a, b in zip(plain["alertas"], other["alertas"]):
                        self.assertAlmostEqual(a["valor"], b["valor"], delta=.01 * abs(a["valor"]) + 1e-3)

    def test_objeto_rigido_e_json(self):
        for fps in RATES:
            t = line(fps, 1.5)
            spin = boneco.turn(np.stack([0 * t, 720 * t, 0 * t], 1))
            out = arcs.analyze(rigid(np.stack([2 * t, 0 * t, 1 + 4 * t * (1.5 - t)], 1), fps, spin, .3))
            json.dumps(out, allow_nan=False)
            self.assertFalse(out["alertas"])

    def test_pontos_dados(self):
        clip = puppets(60)["parado"]
        t = clip.times
        s = 1.5 * clip.size * (t - 1.5)
        out = arcs.analyze(clip, points={"Ponta da espada": np.stack([np.where(s < 0, s, 0), 0 * t + 3, 3 + np.where(s < 0, 0, s)], 1)})
        self.assertEqual([a["parte"] for a in out["alertas"]], ["Ponta da espada"])
        json.dumps(out, allow_nan=False)
        with self.assertRaises(ValueError):
            arcs.analyze(clip, points={"torto": np.zeros((3, 3))})

    def test_clipe_curto_ou_parado(self):
        for n in (1, 2, 5, 6, 8):
            out = arcs.analyze(ball(np.arange(n) * .1, 0, 1, 30))
            json.dumps(out, allow_nan=False)
            self.assertFalse(out["alertas"])
        self.assertFalse(arcs.analyze(ball(np.zeros(40), 0, 1, 30))["alertas"])

    def test_limites_explicados(self):
        for name, (value, unit_, why) in arcs.LIMITS.items():
            self.assertTrue(value > 0 and unit_ and len(why) > 10, name)


if __name__ == "__main__":
    unittest.main()
