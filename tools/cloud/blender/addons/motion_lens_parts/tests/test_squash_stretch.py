"""Squash & stretch, só NumPy: medir, reconhecer e criar. Os dados do coração vêm do vídeo de referência."""
from __future__ import annotations

import json
import os
import sys
import unittest

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
sys.modules.setdefault("motion_lens_parts", type(sys)("motion_lens_parts")).__path__ = [os.path.dirname(os.path.dirname(os.path.abspath(__file__)))]
from motion_lens_parts import squash_stretch as ss  # noqa: E402

# Largura e altura, em px, do coração que o Billy faz com as mãos: quadros 238 a 286 (60 fps)
HEART_W = [124, 124, 123, 123, 123, 123, 122, 148, 172, 178, 184, 182, 165, 165, 144, 144, 145, 115] + [135] * 31
HEART_H = [79, 77, 77, 77, 78, 78, 77, 70, 58, 49, 45, 43, 56, 56, 144, 145, 146, 111] + [105] * 31


def ball(count: int = 120) -> np.ndarray:
    i = np.arange(count) + 0.5
    z, a = 1 - 2 * i / count, np.pi * (1 + 5 ** 0.5) * i
    r = np.sqrt(1 - z * z)
    return np.stack([r * np.cos(a), r * np.sin(a), z], 1) * 0.5


def jump(fps: float = 60, side: float = 4.0) -> tuple[np.ndarray, int, int]:
    """Bola de tamanho 1: parada 0,5 s, salto de 0,7 s com 2,5 de altura, parada 0,8 s. Devolve caminho, saída e toque."""
    go, land = round(0.5 * fps), round(1.2 * fps)
    t = np.clip((np.arange(round(2.0 * fps) + 1) - go) / (land - go), 0, 1)
    return np.stack([side * t, 0 * t, 0.5 + 10 * t * (1 - t)], 1), go, land


def cloud(path: np.ndarray, shape: np.ndarray | None = None) -> np.ndarray:
    return path[:, None] + (ball() if shape is None else shape)[None]


def deform(points: np.ndarray, stretch: np.ndarray, axis=(0, 0, 1), volume: bool = True, foot: bool = False) -> np.ndarray:
    """Estica por `stretch[i]` no eixo; `volume=False` esquece de compensar dos lados; `foot` mantém o chão."""
    axis = np.array(axis, float) / np.linalg.norm(axis)
    out = points.copy()
    for i, k in enumerate(stretch):
        side = k ** -0.5 if volume else 1.0
        m = side * np.eye(3) + (k - side) * np.outer(axis, axis)
        c = points[i].mean(0) + (axis * ((points[i] - points[i].mean(0)) @ axis).min() if foot else 0)
        out[i] = (points[i] - c) @ m.T + c
    return out


def bump(n: int, start: int, peak: int, end: int, top: float) -> np.ndarray:
    x = np.interp(np.arange(n), [start, peak, end], [0, 1, 0], left=0, right=0)
    return np.exp(np.log(top) * x)


def kinds(result: dict, key: str) -> list[str]:
    return [item["tipo"] for item in result[key]]


class Measure(unittest.TestCase):
    def test_rigid_motion_is_not_deformation(self):
        t = np.linspace(0, 6, 90)
        spin = np.array([[[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]] for a in t])
        pts = np.einsum("nij,mj->nmi", spin, ball() * [1, 2, .4]) + np.stack([t, np.sin(t), t * 0], 1)[:, None]
        shape = ss.measure(pts, 30)
        self.assertLess(shape.amount.max(), 1e-9)
        self.assertLess(np.abs(shape.volume).max(), 1e-9)
        self.assertFalse(ss.recognise(pts, 30)["tem_squash_stretch"])

    def test_known_stretch_axis_and_volume(self):
        pts = cloud(np.zeros((9, 3)))
        axis = np.array([1, 2, 2]) / 3
        pts = deform(pts, bump(9, 2, 4, 6, 1.6), axis)
        shape = ss.measure(pts, 30)
        w, v = np.linalg.eigh(shape.strain[4])
        self.assertAlmostEqual(np.exp(w[-1]), 1.6, places=9)
        self.assertAlmostEqual(abs(v[:, -1] @ axis), 1, places=9)
        self.assertAlmostEqual(shape.volume[4], 0, places=9)

    def test_rest_is_the_common_shape_even_when_the_clip_starts_deformed(self):
        k = np.ones(40); k[:4] = 0.5
        shape = ss.measure(deform(cloud(np.zeros((40, 3))), k), 30)
        self.assertGreaterEqual(shape.rest, 4)

    def test_flat_piece(self):
        card = np.array([[x, 0, z] for x in (-.35, 0, .35) for z in (-.5, 0, .5)], float)
        shape = ss.measure(cloud(np.zeros((10, 3)), card), 30)
        self.assertEqual(shape.dims, 2)
        self.assertAlmostEqual(shape.size, 1.0)

    def test_bend_is_reported(self):
        rod = np.array([[0, y, z] for z in np.linspace(-1, 1, 21) for y in (-.1, .1)])
        pts = cloud(np.zeros((12, 3)), rod)
        pts[5, :, 0] += rod[:, 2] ** 2
        result = ss.recognise(pts, 30)
        self.assertEqual((result["eventos"], result["quadros_de_dobra"]), ([], 1))
        self.assertTrue(result["nota"])

    def test_thin_piece_is_flat_and_its_thickness_is_ignored(self):
        """O chapéu do Mago: quase plano. Antes, um fio de espessura virava "amassa para 0,01"."""
        rng = np.random.default_rng(1)
        disc = ball(80) * [1, 1, .05]
        pts = cloud(np.zeros((40, 3)), disc)
        pts[20] *= [1, 1, .2]
        turn = np.linspace(0, 2, 40)
        spin = np.array([[[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]] for a in turn])
        result = ss.recognise(np.einsum("nij,nmj->nmi", spin, pts) + rng.normal(0, 1e-4, pts.shape), 30)
        self.assertTrue(result["plana"])
        self.assertEqual(result["eventos"], [])
        self.assertEqual(result["quadros_de_dobra"], 0)

    def test_bad_input_says_why(self):
        for bad in (np.zeros((4, 2, 3)), np.zeros((4, 9, 3)), np.full((4, 9, 3), np.nan), np.zeros((4, 9))):
            with self.assertRaises(ValueError):
                ss.measure(bad, 30)
        line = np.linspace(0, 1, 9)[:, None] * [1, 1, 1]
        with self.assertRaisesRegex(ValueError, "linha"):
            ss.measure(np.tile(line, (4, 1, 1)), 30)
        with self.assertRaises(ValueError):
            ss.measure(cloud(np.zeros((4, 3))), 0)


class ReferenceHeart(unittest.TestCase):
    """O coração do vídeo: amassa, salta e assenta, sem sair do lugar."""

    def test_heart(self):
        result = ss.recognise(None, 60, shape=ss.shape_from_boxes(HEART_W, HEART_H, 60))
        squash, pop = result["eventos"][:2]
        self.assertEqual((squash["tipo"], squash["papel"]), ("amassa", "acento"))
        self.assertIn(squash["pico"] + 238, (248, 249))
        self.assertEqual((pop["tipo"], pop["papel"]), ("estica", "rebote"))
        self.assertIn(pop["pico"] + 238, (252, 253, 254))
        self.assertLessEqual(pop["fim"] + 238, 256)
        self.assertIn("volume", kinds(result, "alertas"))       # na tela ele encolhe e cresce de verdade
        self.assertNotIn("borracha", kinds(result, "alertas"))

    def test_style_defaults_come_from_the_heart(self):
        top = np.log(np.array(HEART_W) / np.array(HEART_H)) / 2
        rest = top[-1]
        squash, pop = (top - rest).max(), -(top - rest).min()
        self.assertAlmostEqual(np.exp(-squash / 0.75), ss.Style().amassa_min, delta=0.02)     # 0,75: do lado o sólido cresce a metade
        self.assertAlmostEqual(pop / squash, ss.Style().rebote, delta=0.03)


class Create(unittest.TestCase):
    def test_jump_gets_every_moment_in_order(self):
        for fps in (24, 30, 60, 120):
            with self.subTest(fps=fps):
                path, go, land = jump(fps)
                pts = cloud(path)
                made = ss.build(pts, fps)
                self.assertEqual([b.tipo for b in made.batidas], ["saida", "contato"])
                self.assertLessEqual(abs(made.batidas[0].quadro - go), 1)
                self.assertLessEqual(abs(made.batidas[1].quadro - land), 1)
                out = made.apply(pts)
                result = ss.recognise(out, fps)
                roles = [e["papel"] for e in result["eventos"]]
                self.assertEqual([r for r in roles if r in ("preparacao", "esticao", "impacto", "rebote")][:1], ["preparacao"], roles)
                self.assertIn("impacto", roles); self.assertIn("rebote", roles)
                self.assertGreaterEqual(roles.count("esticao"), 1)
                self.assertLess(roles.index("esticao"), roles.index("impacto"))
                self.assertEqual(result["alertas"], [], result["alertas"])
                self.assertEqual(result["falta"], [], result["falta"])

    def test_volume_floor_and_rest(self):
        path, _, _ = jump(60)
        pts = cloud(path)
        made = ss.build(pts, 60)
        self.assertLess(np.abs(np.linalg.det(made.matriz) - 1).max(), 1e-9)
        out = made.apply(pts)
        self.assertGreater(out[:, :, 2].min(), pts[:, :, 2].min() - 1e-9)     # nunca entra no chão
        self.assertLess(np.abs(out[0] - pts[0]).max(), 1e-9)
        self.assertLess(np.abs(out[-1] - pts[-1]).max(), 1e-9)
        land = made.batidas[1].quadro
        self.assertLess(np.abs(out[land + 1:, :, 2].min(1) - pts[land + 1:, :, 2].min(1)).max(), 1e-6)   # nem sai dele

    def test_same_look_at_any_rate(self):
        top = {fps: ss.recognise(ss.build(cloud(jump(fps)[0]), fps).apply(cloud(jump(fps)[0])), fps) for fps in (24, 30, 60, 120)}
        self.assertLess(np.ptp([r["maior_amasso"] for r in top.values()]), 0.08)
        self.assertLess(np.ptp([r["maior_esticao"] for r in top.values()]), 0.08)

    def test_both_directions_mirror(self):
        right, left = (ss.build(cloud(jump(60, side)[0]), 60) for side in (4.0, -4.0))
        flip = np.diag([-1.0, 1, 1])
        self.assertLess(np.abs(left.matriz - flip @ right.matriz @ flip).max(), 1e-3)

    def test_dash_reads_the_same_both_ways(self):
        """Arrancada rente ao chão, com uma peça plana e torta como o chapéu: esquerda e direita têm os mesmos nomes."""
        hat = np.array([[x, 0, z] for x, z in ((-.5, .1), (-.2, 0), (.2, 0), (.5, .1), (.25, .15), (.1, .5), (.2, .7), (-.1, .65), (-.25, .15))], float)
        t = np.clip((np.arange(80) - 26) / 10, 0, 1)
        names = []
        for side in (1, -1):
            pts = cloud(np.stack([side * 2 * t ** 1.25, 0 * t, 0 * t], 1), hat)
            made = ss.build(pts, 60)
            result = ss.recognise(made.apply(pts), 60, 0)
            names.append([e["papel"] for e in result["eventos"]])
            self.assertEqual((result["alertas"], result["falta"]), ([], []))
            out = made.apply(pts)
            self.assertGreater(out[:, :, 2].min(), -1e-9)
            top, base = 6, [1, 2]                             # recolhe para trás antes de sair, embola para a frente ao parar, com a base plantada
            for row, lean in ((25, -side), (39, side)):
                self.assertGreater(lean * ((out[row, top, 0] - pts[row, top, 0]) - (out[row, base, 0] - pts[row, base, 0]).mean()), 0.1)
                self.assertLess(np.abs(out[row, base, 2]).max(), 1e-9)
        self.assertEqual(names[0], ["preparacao", "esticao", "impacto", "rebote"])
        self.assertEqual(names[0], names[1])

    def test_lean_follows_the_piece_off_the_ground(self):
        """Freia rente ao chão e logo sobe: a inclinação que ainda resta não pode jogar a peça para longe."""
        t = np.arange(70)
        x = np.interp(t, [0, 20, 30], [0, 0, 3])
        z = 0.5 + np.interp(t, [0, 31, 40, 70], [0, 0, 6, 6])
        pts = cloud(np.stack([x, 0 * t, z], 1))
        made = ss.build(pts, 60)
        self.assertTrue(any(b.inclina != (0.0, 0.0) for b in made.batidas))
        self.assertLess(np.linalg.norm(made.apply(pts).mean(1) - pts.mean(1), axis=1).max(), 0.6)

    def test_strength_scales_and_zero_does_nothing(self):
        pts = cloud(jump(60)[0])
        reach = [ss.recognise(ss.build(pts, 60, ss.Style(forca=f)).apply(pts), 60)["maior_amasso"] for f in (0.25, 0.5, 1.0)]
        self.assertTrue(reach[0] > reach[1] > reach[2])
        self.assertLess(np.abs(ss.build(pts, 60, ss.Style(forca=0)).matriz - np.eye(3)).max(), 1e-12)

    def test_slow_motion_stays_rigid(self):
        t = np.linspace(0, 1, 121)
        pts = cloud(np.stack([t * 1.5, 0 * t, 0 * t], 1))
        self.assertLess(np.abs(ss.build(pts, 60).matriz - np.eye(3)).max(), 1e-9)

    def test_flat_card_deforms_like_a_solid_seen_from_the_front(self):
        card = np.array([[x, 0, z] for x in (-.35, 0, .35) for z in (-.5, 0, .5)], float)
        pts = cloud(jump(60)[0], card)
        made = ss.build(pts, 60)
        out = made.apply(pts)
        shape = ss.measure(out, 60, 0)
        values = np.linalg.eigvalsh(shape.strain)
        main = np.where(values[:, 2] > -values[:, 0], values[:, 2], values[:, 0])
        land = made.batidas[1].quadro + 3
        self.assertAlmostEqual(values[land, 2], -main[land] / 2, places=6)
        self.assertEqual(ss.recognise(out, 60, 0)["alertas"], [])
        self.assertLess(np.abs(out[:, :, 1]).max(), 1e-9)
        self.assertGreater(shape.amount.max(), 0.2)

    def test_accent_without_motion(self):
        pts = cloud(np.tile([0, 0, .5], (90, 1)))
        made = ss.build(pts, 60, accents=[40])
        result = ss.recognise(made.apply(pts), 60)
        self.assertEqual([e["papel"] for e in result["eventos"]][:2], ["acento", "rebote"])
        self.assertAlmostEqual(result["maior_amasso"], ss.Style().amassa_min, delta=0.01)
        self.assertGreater(made.apply(pts)[:, :, 2].min(), -1e-9)

    def test_loop_closes(self):
        t = np.arange(61) / 60
        path = np.stack([0 * t, 0 * t, 0.5 + 8 * (t % 1) * (1 - t % 1)], 1)       # quica no quadro 0 = 60
        pts = cloud(path)
        made = ss.build(pts, 60, loop=True)
        self.assertLess(np.abs(made.matriz[0] - made.matriz[-1]).max(), 1e-9)
        self.assertGreater(np.abs(made.matriz[3] - np.eye(3)).max(), 0.1)
        self.assertGreater(made.apply(pts)[:, :, 2].min(), -1e-9)
        with self.assertRaisesRegex(ValueError, "ciclo"):
            ss.build(deform(pts, np.linspace(1, 2, 61)), 60, loop=True)

    def test_bounces_do_not_pass_the_limit(self):
        t = np.arange(181) / 60
        path = np.stack([t, 0 * t, 0.5 + 30 * (t % .5) * (.5 - t % .5)], 1)
        pts = cloud(path)
        made = ss.build(pts, 60)
        s = np.linalg.svd(made.matriz)[1]
        self.assertGreater(s.min(), 0.40)
        self.assertLess(s.max(), 1.75)
        self.assertGreater(made.apply(pts)[:, :, 2].min(), -1e-9)

    def test_edited_beats_come_back(self):
        path, _, land = jump(60)
        pts, style = cloud(path), ss.Style(forca=0.5)
        made = ss.build(pts, 60, style)
        data = json.loads(json.dumps(ss.to_dict(made, 60, 10, style, "Bola")))
        beats, again, loop = ss.beats_from_dict(data, 10)
        self.assertEqual(again, style); self.assertFalse(loop)
        self.assertLess(np.abs(ss.build(pts, 60, again, beats).matriz - made.matriz).max(), 0.01)
        m = np.array(data["blender"]).reshape(-1, 3, 4)
        g = np.array(data["godot"]).reshape(-1, 3, 4)
        p = pts[land + 3, 7]
        want = m[land + 3] @ np.append(p, 1)
        got = g[land + 3] @ np.array([p[0], p[2], -p[1], 1])
        np.testing.assert_allclose(got, [want[0], want[2], -want[1]], atol=1e-4)

    def test_split_rebuilds_without_jumps(self):
        pts = cloud(jump(60)[0])
        matrix = ss.build(pts, 60).matriz
        outer, scale, inner = ss.split(matrix)
        np.testing.assert_allclose(np.einsum("nik,nk,nkj->nij", outer, scale, inner), matrix, atol=1e-9)
        for turn in (outer, inner):
            np.testing.assert_allclose(np.linalg.det(turn), 1, atol=1e-9)
        # entre dois quadros a deformação interpolada não pode virar do avesso nem inchar
        half = np.einsum("nik,nk,nkj->nij", (outer[1:] + outer[:-1]) / 2, (scale[1:] + scale[:-1]) / 2, (inner[1:] + inner[:-1]) / 2)
        self.assertGreater(np.linalg.det(half).min(), 0.6)

    def test_wrong_requests_say_why(self):
        pts = cloud(jump(60)[0])
        with self.assertRaisesRegex(ValueError, "Destaque"):
            ss.build(pts, 60, accents=[999])
        with self.assertRaises(ValueError):
            ss.Beat("pulo", 3, (0, 0, 1), .7)
        with self.assertRaises(ValueError):
            ss.Beat("contato", 3, (0, 0, 0), .7)
        with self.assertRaisesRegex(ValueError, "nao conheco"):
            ss.Style.from_dict({"forsa": 1})
        with self.assertRaises(ValueError):
            ss.Style(forca=-1)
        with self.assertRaisesRegex(ValueError, "inclina"):
            ss.Beat("contato", 3, (0, 0, 1), .7, 0, (9, 0))


class Recognise(unittest.TestCase):
    def setUp(self):
        self.path, self.go, self.land = jump(60)
        self.rigid = cloud(self.path)
        self.good = ss.build(self.rigid, 60).apply(self.rigid)

    def test_stiff_jump_lists_what_is_missing(self):
        result = ss.recognise(self.rigid, 60)
        self.assertEqual(sorted(kinds(result, "falta")), ["impacto_seco", "saida_sem_preparo", "voo_duro"])
        self.assertEqual(result["alertas"], [])

    def test_quiet_motion_has_nothing_missing(self):
        t = np.linspace(0, 1, 181)
        pts = cloud(np.stack([3 * t * t * (3 - 2 * t), 0 * t, 0 * t], 1))
        self.assertEqual(ss.recognise(pts, 60)["falta"], [])

    def test_planted_defects(self):
        n, land = len(self.path), self.land
        late = deform(self.rigid, bump(n, land + 1, land + 10, land + 18, .6), foot=True)
        fat = deform(self.rigid, bump(n, land, land + 2, land + 9, .6), volume=False, foot=True)
        stays = deform(self.rigid, np.interp(np.arange(n), [land, land + 3], [1, .7]), foot=True)
        fly = bump(n, self.go + 2, self.go + 8, self.go + 16, 1.4)
        side = deform(self.rigid, fly, (1, 0, -.2))
        early = deform(self.rigid, bump(n, land - 14, land - 5, land + 1, .6))
        wobble = np.ones(n); k = np.arange(n - land)
        wobble[land:] = np.exp(-.35 * np.sin(k * 2 * np.pi / 8) * np.exp(-k / 60))
        rubber = deform(self.rigid, wobble, foot=True)
        for name, pts, kind in (("tarde", late, "amassa_tarde"), ("volume", fat, "volume"), ("fica", stays, "nao_volta"), ("torto", side, "eixo_torto"),
                                ("cedo", early, "amassa_cedo"), ("borracha", rubber, "borracha")):
            with self.subTest(name):
                self.assertIn(kind, kinds(ss.recognise(pts, 60, rest=0), "alertas"))
                self.assertNotIn(kind, kinds(ss.recognise(self.good, 60), "alertas"))

    def test_contact_row_is_found_with_the_shape_deformed(self):
        hit = [e for e in ss.recognise(self.good, 60)["eventos"] if e["papel"] == "impacto"][0]
        self.assertLessEqual(abs(hit["contato"] - self.land), 1)
        self.assertGreater(hit["pico"], self.land)

    def test_bone_scale_run(self):
        squash = np.exp(np.outer(np.sin(np.linspace(0, np.pi, 8)), [-.3, .15, .15]))
        self.assertTrue(ss.is_squash_run(squash, True, True, 30))
        self.assertFalse(ss.is_squash_run(squash, True, False, 30))                      # não volta
        self.assertFalse(ss.is_squash_run(np.full((4, 3), 1.3), True, True, 30))         # só cresce
        self.assertFalse(ss.is_squash_run(np.tile(squash[3], (40, 1)), True, True, 30))  # longo demais
        self.assertFalse(ss.is_squash_run(np.full((4, 3), (1.22, 0.88, 1.0)), True, True, 30))  # eixos desencontrados
        for peak in ((1.25, 0.64, 1.25), (1.5, 0.444, 1.5), (0.7, 0.7, 2.04), (1.4, 0.714, 1.0)):
            with self.subTest(peak):                                                     # chaves certas, meio do caminho linear
                run = 1 + np.linspace(0.1, 1, 6)[:, None] * (np.array(peak) - 1)
                self.assertTrue(ss.is_squash_run(run, True, True, 30))


if __name__ == "__main__":
    unittest.main(verbosity=1)
