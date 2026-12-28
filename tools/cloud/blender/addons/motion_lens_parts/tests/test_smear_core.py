"""O desenho do smear rasgado, sem Blender: o caminho, a silhueta, as lascas, a aba e o espaço entre as partes."""
from __future__ import annotations

import math
import os
import re
import sys
import unittest

import numpy as np

_ADDONS_DIR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

from motion_lens_parts.smear import tear  # noqa: E402
from motion_lens_parts.smear.style import KNOBS, Style, parse_style  # noqa: E402
from motion_lens_parts.smear.sweep import RES, Path, Silhouette, Sweep, as_one, best_poses, outlines, raster, sizes  # noqa: E402

WIDTH = 0.5


def limb(cuts=(0.0, 1.0), width=WIDTH):
    """Membro reto de comprimento 1 a partir da junta, com um material por trecho: vértices, triângulos e material de cada um."""
    verts, tris, mats = [], [], []
    for i, (a, b) in enumerate(zip(cuts, cuts[1:])):
        k = len(verts)
        verts += [(a, -width / 2), (b, -width / 2), (b, width / 2), (a, width / 2)]
        tris += [(k, k + 1, k + 2), (k, k + 2, k + 3)]
        mats += [i, i]
    return np.array(verts, dtype=float), np.array(tris), np.array(mats)


def turned(points, angle):
    c, s = math.cos(angle), math.sin(angle)
    return points @ np.array(((c, s), (-s, c)))


def swing(points, angle, reach=1.25, steps=8):
    """O caminho dos pontos girando na junta; `angle` diz o ângulo em cada instante, em tiques."""
    times = np.arange(-round(reach * steps), round(reach * steps) + 1) / steps
    return Path(times, np.stack([turned(points, angle(t)) for t in times]))


def steady(speed):
    """Giro que faz a ponta andar `speed` comprimentos por tique, com o membro apontando para baixo no instante 0."""
    return lambda t: -math.pi / 2 + t * 2 * math.asin(min(speed / 2, 1.0))


def cut_of(path, tris, mats, depth=0.0):
    return Silhouette(path, np.full(path.xy.shape[1], depth), tris, mats, 0.5, 0.5)


def burst_of(angle=steady(1.0), seed=1, style=Style(), cuts=(0.0, 1.0), move=lambda points: points):
    verts, tris, mats = limb(cuts)
    path = swing(verts, angle)
    cut = cut_of(Path(path.times, move(path.xy)), tris, mats)
    return cut, tear.burst(np.random.default_rng(seed), style, cut)


def box(cuts, across, deep):
    """Caixa comprida, ao longo de x, com um material por trecho: vértices (x, y, z), triângulos e material de cada um."""
    a, b, last = across / 2, deep / 2, 4 * len(cuts) - 4
    verts = np.array([(x, y, z) for x in cuts for y, z in ((-a, -b), (a, -b), (a, b), (-a, b))])
    quads = [((3, 2, 1, 0), 0), ((last, last + 1, last + 2, last + 3), len(cuts) - 2)]
    quads += [((4 * i + j, 4 * i + (j + 1) % 4, 4 * i + 4 + (j + 1) % 4, 4 * i + 4 + j), i) for i in range(len(cuts) - 1) for j in range(4)]
    return verts, np.array([(q[0], q[k], q[k + 1]) for q, _m in quads for k in (1, 2)]), np.repeat([m for _q, m in quads], 2)


def travel(place, reach=1.25, steps=8):
    """O caminho dos pontos que `place` devolve em cada instante, em tiques."""
    times = np.arange(-round(reach * steps), round(reach * steps) + 1) / steps
    return Path(times, np.stack([place(t) for t in times]))


def upright(verts, speed, start):
    """O caminho de pontos (x para o lado, y para cima, z) que giram `speed` graus por tique em volta do eixo em pé."""
    turn = lambda t: math.radians(start + speed * t)
    x, y, z = verts.T
    return travel(lambda t: np.column_stack((x * math.cos(turn(t)) + z * math.sin(turn(t)), y, 10 - x * math.sin(turn(t)) + z * math.cos(turn(t)))))


def hook(drop, side=1, width=0.25, reach=1.25, steps=8, speed=80, start=0):
    """Braço em caixa num gancho: gira na junta de um lado ao outro e, no meio, aponta para a câmera. A ponta passa `drop` abaixo da junta.

    Devolve o caminho com a distância até a câmera, os triângulos e o material de cada um: 0 no braço de cima, 1 no de baixo.
    """
    verts, tris, mats = box((0.0, 0.5, 1.0), width, width)
    times = np.arange(-round(reach * steps), round(reach * steps) + 1) / steps
    seen = []
    for t in times:
        turn = math.radians(start + t * speed)
        x, y = side * math.sin(turn), -drop * math.cos(turn)
        far = math.copysign(math.sqrt(max(0.0, 1 - x * x - y * y)), math.cos(turn))
        long = np.array((x, y, -far))                                       # a terceira coluna é a distância até a câmera: menos é mais perto
        up = np.cross(long, (0, 1.0, 0))                                    # a caixa não rola em volta de si
        up = up / np.linalg.norm(up)
        seen.append(verts @ np.stack((long, up, np.cross(long, up))) + (0, 0, 10))
    return Path(times, np.stack(seen)), tris, mats


def flip(turn, travel=1.0, reach=1.25, steps=8):
    """Carta que anda para a direita e vira `turn` graus por tique em volta do eixo em pé, de perfil bem no instante 0."""
    card = np.array(((-0.35, -0.5), (0.35, -0.5), (0.35, 0.5), (-0.35, 0.5)))
    times = np.arange(-round(reach * steps), round(reach * steps) + 1) / steps
    angle = math.pi / 2 + np.radians(turn) * times
    xyz = np.stack([np.column_stack((card[:, 0] * math.cos(a) + travel * t, card[:, 1], 10 + card[:, 0] * math.sin(a))) for a, t in zip(angle, times)])
    return Path(times, xyz), np.array(((0, 1, 2), (0, 2, 3))), np.zeros(2, dtype=int)


def drawn(path, tris, mats, pose, limb):
    return Silhouette(path, path.at(np.full(path.xy.shape[1], pose), np.arange(path.xy.shape[1]))[:, 2], tris, mats, 0.5, 0.5, pose, limb)


def mask_of(shapes, low=-1.6, size=3.2, res=400):
    """Os pixels que estas grades de pontos cobrem, numa tela quadrada."""
    out = np.zeros((res, res), dtype=bool)
    for grid in shapes:
        xy = (grid[..., :2].reshape(-1, 2) - low) / size * res
        out |= raster(xy, np.zeros(len(xy)), tear.grid_tris(*grid.shape[:2]), out.shape) >= 0
    return out


def swept_by(path, tris, span=0.8):
    """Os pixels por onde a parte passa de verdade no borrão, na tela de `mask_of`."""
    n, out = np.arange(path.xy.shape[1]), np.zeros((400, 400), dtype=bool)
    for t in np.linspace(-span, span, 81):
        spot = path.at(np.full(len(n), t), n)
        out |= raster((spot[:, :2] + 1.6) / 3.2 * 400, spot[:, 2] if spot.shape[1] > 2 else np.zeros(len(n)), tris, out.shape) >= 0
    return out


def folded(grid):
    """Que parte da área de uma grade está virada ao contrário do resto."""
    a, b, c, d = (grid[s][..., :2] for s in (np.s_[:-1, :-1], np.s_[:-1, 1:], np.s_[1:, 1:], np.s_[1:, :-1]))
    p, q = c - a, d - b
    area = p[..., 0] * q[..., 1] - p[..., 1] * q[..., 0]
    return min(area.clip(0).sum(), (-area).clip(0).sum()) / np.abs(area).sum()


class Guide(unittest.TestCase):
    """docs/SMEAR.md diz as medidas de hoje, e o exemplo dele roda."""

    with open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "docs", "SMEAR.md"), encoding="utf-8") as handle:
        text = handle.read()

    def test_the_table_has_every_measure_with_its_value(self):
        rows = dict(re.findall(r"^\| `(\w+)` \| ([\d.]+) \|", self.text, re.M))
        self.assertEqual(rows, {name: f"{knob[0]:g}" for name, knob in KNOBS.items()})

    def test_the_example_runs(self):
        code, = re.findall(r"```python\n(.*?)```", self.text, re.S)
        verts, tris, mats = limb()
        path = swing(verts, steady(1.0))
        names = {"numpy": np, "tiques": path.times, "pontos": path.xy, "profundidade": np.zeros(len(verts)), "triangulos": tris, "cor_de_cada_triangulo": mats}
        exec(code, names)
        self.assertEqual(names["contorno"].shape[1], 2)


class Measures(unittest.TestCase):
    def test_each_measure_can_be_changed_alone(self):
        self.assertEqual(parse_style(""), Style())
        self.assertEqual(parse_style(" long=0.5, slits = 3 ; "), Style(long=0.5, slits=3))
        for name, (value, _unit, _what, low, high) in KNOBS.items():
            self.assertTrue(low <= value <= high, name)
            self.assertEqual(getattr(parse_style(f"{name}={high}"), name), high)

    def test_a_wrong_measure_is_explained(self):
        for text, message in (("ponta=1", "desconhecida: 'ponta'"), ("long=muito", "precisa de um numero"), ("long", "precisa de um numero"),
                              ("long=9", "vai de 0 a 1"), ("long=nan", "vai de 0 a 1")):
            with self.assertRaisesRegex(ValueError, message):
                parse_style(text)


class Paths(unittest.TestCase):
    def test_the_path_passes_through_each_pose_and_goes_straight_outside(self):
        times = np.arange(-2, 3) / 2
        path = Path(times, np.stack((times ** 2, times), -1)[:, None])
        zero = np.zeros(5, dtype=int)
        np.testing.assert_allclose(path.at(times, zero), path.xy[:, 0])
        np.testing.assert_allclose(path.at(0.25, 0), (0.0625, 0.25))        # entre as poses, a curva e não a corda
        np.testing.assert_allclose(path.at(1.5, 0), (1.75, 1.5))            # depois da última, o passo dela outra vez

    def test_uneven_times_are_refused(self):
        for times in ((0, 1, 3), (0,), (1, 0)):
            with self.assertRaises(ValueError):
                Path(times, np.zeros((len(times), 1, 2)))

    def test_raster_fills_each_pixel_once_and_the_nearest_wins(self):
        square = np.array(((0, 0), (10, 0), (10, 10), (0, 10)), dtype=float)
        ids = raster(np.concatenate((square, square + 5)), np.repeat((2.0, 1.0), 4), np.array(((0, 1, 2), (0, 2, 3), (4, 5, 6), (4, 6, 7))), (20, 20))
        self.assertEqual((ids >= 0).sum(), 175)
        self.assertTrue((ids[5:10, 5:10] >= 2).all())

    def test_size_does_not_depend_on_the_turn(self):
        verts = limb()[0]
        a, b = sizes(np.stack((verts, turned(verts, math.radians(33)))))
        self.assertAlmostEqual(a, b, delta=0.02 * a)


class Silhouettes(unittest.TestCase):
    def test_the_fast_tip_is_the_last_row(self):
        verts, tris, mats = limb((0, 0.4, 1))
        cut = cut_of(swing(verts, steady(1.0)), tris, mats)
        run, = cut.runs
        self.assertAlmostEqual(run.height, 1.0, delta=0.02)
        np.testing.assert_allclose(run.width, WIDTH, atol=0.02)
        np.testing.assert_allclose(run.edge(run.front, np.array(1.0), np.array(0.0)), (WIDTH / 2, -1.0), atol=0.02)
        self.assertEqual([round(v, 1) for band in run.bands(0.14) for v in band], [0.0, 0.4, 0.4, 1.0])

    def test_fingers_smear_together_and_legs_apart(self):
        verts, tris, mats = limb(width=0.2)
        for gap, count in ((0.05, 1), (0.5, 2)):
            both = np.concatenate((verts - (0, 0.1 + gap / 2), verts + (0, 0.1 + gap / 2)))
            path = Path((-1, 0, 1), np.stack([both + (0, k) for k in (-1, 0, 1)]))
            cut = Silhouette(path, np.zeros(8), np.concatenate((tris, tris + 4)), np.concatenate((mats, mats)), 0.5, 0.5)
            self.assertEqual(len(cut.runs), count)

    def test_what_spins_in_place_goes_to_both_sides(self):
        verts, tris, mats = limb()
        cut = cut_of(swing(verts - (0.5, 0), steady(1.0)), tris, mats)
        self.assertEqual(len(cut.runs), 2)
        ways = [float((run.edge(run.front, np.array(0.1), np.array(0.0)) - run.edge(run.back, np.array(0.1), np.array(0.0))) @ cut.along) for run in cut.runs]
        self.assertLess(ways[0] * ways[1], 0)

    def test_a_part_seen_edge_on_is_refused(self):
        verts, tris, mats = limb()
        with self.assertRaisesRegex(ValueError, "nao aparece"):
            cut_of(Path((-1, 0, 1), np.zeros((3, len(verts), 2))), tris, mats)

    def test_a_round_limb_smears_in_front_of_what_its_front_covers(self):
        # Um cilindro visto de frente: a borda está a 5 da câmera e o meio dele, a 4
        verts = np.array([(x, y) for y in (0, -1) for x in (-0.25, 0, 0.25)], dtype=float)
        depth = np.tile((5.0, 4.0, 5.0), 2)
        tris = np.array(((0, 1, 4), (0, 4, 3), (1, 2, 5), (1, 5, 4)))
        path = Path((-1, 0, 1), np.stack([np.column_stack((verts + (k, 0), depth)) for k in (-1, 0, 1)]))
        run, = Silhouette(path, depth, tris, np.zeros(4, dtype=int), 0.5, 0.5).runs
        self.assertLess(run.edge(run.front, np.array(0.5), np.array(0.0))[2], 4.1)

    def test_the_outline_of_each_piece_is_closed_and_holes_are_left_out(self):
        full = np.zeros((40, 60), dtype=bool)
        full[5:30, 5:30] = full[10:20, 40:55] = True
        full[12:18, 12:18] = False
        self.assertEqual(sorted(len(ring) for ring in outlines(full)), [50, 100])


class Bursts(unittest.TestCase):
    def test_the_seed_decides_the_drawing(self):
        first, again, other = (np.concatenate([s.points().reshape(-1, 2) for s in burst_of(seed=seed)[1]]) for seed in (1, 1, 2))
        np.testing.assert_array_equal(first, again)
        self.assertFalse(first.shape == other.shape and np.allclose(first, other))

    def test_shards_stay_on_the_arc_with_air_between_them(self):
        style = Style()
        for seed in range(8):
            _cut, shards = burst_of(seed=seed)
            spots = np.concatenate([s.points().reshape(-1, 2) for s in shards])
            self.assertTrue(np.isfinite(spots).all())
            radius = np.hypot(*spots.T)
            self.assertLess(radius.max(), math.hypot(1, WIDTH / 2) + style.flare + style.crescent)
            self.assertLess(spots[:, 1].max(), 0.45)                        # nada volta por cima da junta
            tufts = mask_of([s.points() for s in shards if s.kind == "tufo"])
            y, x = np.mgrid[:400, :400] / 400 * 3.2 - 1.6
            across = np.abs(np.arctan2(x, -y))
            sector = (np.hypot(x, y) < 1) & (np.hypot(x, y) > 0.3) & (across < style.span * 2 * math.asin(0.5))
            share = tufts[sector].mean()
            self.assertTrue(0.3 < share < 0.9, (seed, share))

    def test_each_shard_has_one_color(self):
        cut, shards = burst_of(cuts=(0, 0.45, 1))
        colors = [set(cut.tri_mat[cut.hit(*s.source())].ravel()) for s in shards]
        self.assertTrue(all(len(c) == 1 for c in colors))
        self.assertEqual(set().union(*colors), {0, 1})

    def test_the_wire_has_only_the_color_of_the_tip(self):
        verts = np.array([(x, y) for y in (-0.25, 0.0, 0.25) for x in (0.0, 1.0)])             # a frente de uma cor e as costas de outra
        cut = cut_of(swing(verts, steady(1.0)), np.array([(0, 1, 3), (0, 3, 2), (2, 3, 5), (2, 5, 4)]), np.array([0, 0, 1, 1]))
        colors = {"fio": [], "tufo": []}
        for seed in range(6):
            for shard in tear.burst(np.random.default_rng(seed), Style(), cut):
                colors[shard.kind].append(len(np.unique(cut.tri_mat[cut.hit(*shard.source())])))
        self.assertEqual((set(colors["fio"]), max(colors["tufo"])), ({1}, 2))

    def test_the_wire_never_turns_more_than_a_third(self):
        for speed in (0.6, 1.2, 1.9):
            wires = [s for s in burst_of(steady(speed), style=Style(slits=0))[1] if s.kind == "fio"]
            self.assertTrue(wires)
            way = np.diff(wires[0].points()[1], axis=0) if len(wires) == 1 else None
            for wire in wires:
                way = np.diff(wire.points()[1], axis=0)
                angle = np.unwrap(np.arctan2(way[:, 1], way[:, 0]))
                self.assertLess(np.ptp(angle), tear.TURN + 0.8)              # as pontas ainda abrem para fora
        self.assertFalse([s for s in burst_of(style=Style(crescent=0))[1] if s.kind == "fio"])

    def test_a_short_path_becomes_stacked_bands(self):
        _cut, shards = burst_of(steady(0.45))
        bands = [s for s in shards if s.kind == "tufo"]
        self.assertGreaterEqual(len(bands), 5)
        self.assertLess(max(np.ptp(s.high) for s in bands), 0.3)

    def test_the_drawing_does_not_depend_on_place_size_or_turn(self):
        still = burst_of()[1]
        for scale, angle, away in ((100, 0, (0, 0)), (1, 0, (7, -3)), (0.01, math.radians(40), (2, 5))):
            moved = burst_of(move=lambda points: turned(points, angle) * scale + away)[1]
            self.assertEqual(len(moved), len(still))
            for a, b in zip(still, moved):
                np.testing.assert_allclose(b.points(), turned(a.points(), angle) * scale + away, atol=0.03 * scale)

    def test_more_readings_of_the_same_motion_give_the_same_drawing(self):
        verts, tris, mats = limb()
        drawn = []
        for steps in (6, 24):
            cut = cut_of(swing(verts, steady(1.0), steps=steps), tris, mats)
            drawn.append(mask_of([s.points() for s in tear.burst(np.random.default_rng(3), Style(), cut)]))
        self.assertLess((drawn[0] ^ drawn[1]).sum(), 0.02 * drawn[0].sum())


class Fringes(unittest.TestCase):
    def comb(self, angle, seed=1, style=Style()):
        verts, tris, mats = limb()
        return tear.fringe(np.random.default_rng(seed), style, cut_of(swing(verts, angle), tris, mats))

    def turning(self, before, after):
        """Pose apontando para a direita, com a ponta a `before` por tique até aqui e a `after` daqui em diante."""
        return lambda t: t * 2 * math.asin((before if t < 0 else after) / 2)

    def test_the_flap_measures_what_the_photos_of_the_video_show(self):
        # Perna de perto, fotos 2, 9 e 11: quanto a ponta anda por tique antes e depois, e quanto mede a aba na ponta
        for before, after, flap in ((0.20, 1.0, 0.13), (0.26, 1.0, 0.17), (0.9, 0.75, 0.49)):
            longest = [max(float(f.long.max()) for f in self.comb(self.turning(before, after), seed)) for seed in range(6)]
            self.assertAlmostEqual(float(np.median(longest)), flap, delta=0.35 * flap)

    def test_no_flap_on_what_stopped_or_turned_back(self):
        self.assertEqual(self.comb(self.turning(1.0, 0.10)), [])               # a foto 4: a perna já parou
        self.assertEqual(self.comb(lambda t: -abs(t) * 0.8), [])                # fim da antecipação: vai e volta
        self.assertEqual(self.comb(steady(0.8), style=Style(fringe=0)), [])

    def test_teeth_come_out_of_the_trailing_edge_and_grow_to_the_tip(self):
        for seed in range(4):
            for made in self.comb(self.turning(0.8, 0.8), seed):
                grid = made.points()                                           # o membro aponta para a direita e gira para cima
                self.assertLess(grid[:, 2, 1].max(), -WIDTH / 2 + 0.06)
                teeth = -WIDTH / 2 - grid[:, 2, 1]
                near, far = teeth[grid[:, 1, 0] < 0.55].max(initial=0), teeth[grid[:, 1, 0] > 0.8].max()
                self.assertGreater(far, 2 * near)

    def test_the_flap_has_a_limit(self):
        self.assertLess(max(float(f.long.max()) for f in self.comb(steady(1.9))), 1.35 * Style().fringe_max)

    def test_the_face_of_the_tip_stays_clean(self):
        for before, after in ((0.20, 1.0), (0.26, 1.0), (0.9, 0.75), (0.5, 0.5)):
            for seed in range(6):
                for made in self.comb(self.turning(before, after), seed):
                    self.assertLess(made.points()[:, 2, 1].max(), -WIDTH / 2 + 0.08, (before, after, seed))

    def test_a_part_that_slides_has_the_same_flap_from_end_to_end(self):
        verts, tris, mats = limb()
        path = Path(np.arange(-2, 3) / 2, np.stack([turned(verts, -math.pi / 2) + (k * 0.4, 0) for k in range(-2, 3)]))
        near, far = [], []
        for seed in range(8):
            made, = tear.fringe(np.random.default_rng(seed), Style(), cut_of(path, tris, mats))
            grid = made.points()
            self.assertLess(grid[:, 1, 0].max(), -WIDTH / 2 + 0.06)         # só na borda de trás
            near += list(made.long[(grid[:, 1, 1] > -0.4) & (grid[:, 1, 1] < -0.1)])
            far += list(made.long[(grid[:, 1, 1] > -0.9) & (grid[:, 1, 1] < -0.6)])
        self.assertAlmostEqual(np.mean(near) / np.mean(far), 1, delta=0.2)

    def test_the_flap_ends_where_it_goes_behind_the_body(self):
        """A cabeça de um corpo que sobe: a aba dela não passa por trás do tronco para sair embaixo, e a do tronco sai."""
        verts = np.array([(x, y) for (a, b, c, d) in ((-0.15, 0.7, 0.15, 1.0), (-0.3, 0.4, 0.3, 0.6)) for x, y in ((a, b), (c, b), (c, d), (a, d))])
        tris, times = np.array([(4 * i + a, 4 * i + b, 4 * i + c) for i in (0, 1) for a, b, c in ((0, 1, 2), (0, 2, 3))]), np.arange(-2, 3) / 2
        path = Path(times, np.stack([verts + (0, 0.7 * t) for t in times]))
        lowest = {}
        for seed in range(6):
            for made in tear.fringe(np.random.default_rng(seed), Style(), cut_of(path, tris, np.repeat((0, 1), 2))):
                for edge, tip in made.points()[:, 1:]:
                    piece = "cabeca" if edge[1] > 0.65 else "tronco"
                    if abs(edge[0]) < 0.14:
                        lowest[piece] = min(lowest.get(piece, 9), float(tip[1]))
        self.assertGreater(lowest["cabeca"], 0.5)
        self.assertLess(lowest["tronco"], 0.3)

    def test_the_pace_compares_parts_of_any_size(self):
        verts, tris, mats = limb()
        slow, fast, large = (tear.pace(cut_of(Path(p.times, p.xy * scale), tris, mats)) for p, scale in
                             ((swing(verts, steady(0.3)), 1), (swing(verts, steady(0.9)), 1), (swing(verts, steady(0.3)), 5)))
        self.assertAlmostEqual(fast / slow, 3, delta=0.2)
        self.assertAlmostEqual(large / slow, 5, delta=0.05)


class Depth(unittest.TestCase):
    """O que gira na profundidade quase não aparece no meio do borrão: o desenho vem da pose em que ele aparece."""

    def test_what_faces_the_camera_is_drawn_from_the_middle(self):
        verts, tris, _mats = limb()
        path = swing(verts, steady(1.0))
        flat = np.concatenate((path.xy * np.linspace(0.8, 1.3, len(path.times))[:, None, None], np.full((*path.xy.shape[:2], 1), 10.0)), 2)
        self.assertEqual(best_poses(Path(path.times, flat), tris, 0.8, False), [(0.0, False)])
        self.assertEqual(best_poses(flip(0)[0], flip(0)[1], 0.8, False), [(0.0, False)])          # sempre de perfil: não há pose melhor

    def arm(self, drop, side=1):
        """(silhueta do borrão do braço, o que ele varre de verdade na tela). A de membro vale, se o leque dele abre; senão, a outra."""
        path, tris, mats = hook(drop, side)
        for pose, as_limb in best_poses(path, tris, 0.8, False):
            cut = drawn(path, tris, mats, pose, as_limb)
            if cut.fan is not None or not as_limb:
                break
        return cut, swept_by(path, tris)

    def test_an_arm_that_points_at_the_camera_tears_in_a_fan(self):
        for side in (1, -1):                                                # nos dois sentidos
            cut, swept = self.arm(0.3, side)
            run, = cut.runs
            self.assertIsNotNone(cut.fan)
            self.assertGreater(abs(cut.pose), 0.3)                          # o desenho vem de quando ele aparece, e não de quando aponta para a câmera
            self.assertEqual(len(run.bands(0.14)), 2)                       # o braço de cima e o de baixo, um depois do outro
            sweep, wire, rows = Sweep(run, 0.8), Sweep(run, 0.8, wire=True), np.linspace(run.root, run.height, 9)
            for q in np.linspace(0, 1, 11):                                 # as linhas saem da junta em ordem, sem se cruzar
                spot = sweep.at(rows, np.full(9, q))[:, :2]
                self.assertTrue((np.diff(spot, axis=0) @ (spot[-1] - spot[0]) > 0).all())
            inside = lambda spot: bool(swept[tuple(((spot + 1.6) / 3.2 * 400).astype(int)[::-1])])
            for q in np.linspace(0.1, 0.9, 9):                              # e o fio corre bem no limite do que o braço varre
                tip = wire.at(run.height, q)[:2]
                away = 0.05 * tip / np.linalg.norm(tip)
                self.assertTrue(inside(tip - away) and not inside(tip + away), (side, q))
            for seed in range(6):
                shards = tear.burst(np.random.default_rng(seed), Style(), cut)
                tufts = [s for s in shards if s.kind == "tufo"]
                self.assertTrue(all(np.isfinite(s.points()).all() for s in shards))
                drawing = mask_of([s.points() for s in tufts])
                self.assertGreater((drawing & swept).sum(), 0.85 * drawing.sum())            # fora dele, só a ponta dos dentes
                across = np.flatnonzero(drawing.any(0)) / 400 * 3.2 - 1.6
                self.assertTrue(across.min() < -0.6 and across.max() > 0.6)                   # do começo ao fim do arco
                colors = [np.bincount(cut.tri_mat[cut.hit(*s.source())].ravel(), minlength=2) for s in tufts]
                self.assertEqual({int(c.argmax()) for c in colors}, {0, 1})
                self.assertTrue(all(c.max() > 0.8 * c.sum() for c in colors))                 # no desenho, a divisa das cores é inclinada
                tall = [np.linalg.norm(np.diff(s.points()[:, 0, :2], axis=0), axis=1).sum() for s in tufts]
                self.assertGreater(min(tall), 0.03)                         # nenhum fiapo

    def test_a_blow_at_the_height_of_the_camera_tears_in_a_straight_band(self):
        for drop in (0.0, 0.08):                                            # a ponta cruza a junta na tela: não há leque
            for side in (1, -1):
                cut, swept = self.arm(drop, side)
                self.assertIsNone(cut.fan)
                high = np.flatnonzero(swept.any(1)) / 400 * 3.2 - 1.6
                for seed in range(6):
                    shards = tear.burst(np.random.default_rng(seed), Style(), cut)
                    drawing = mask_of([s.points() for s in shards if s.kind == "tufo"])
                    down, across = (np.flatnonzero(drawing.any(k)) / 400 * 3.2 - 1.6 for k in (1, 0))
                    self.assertTrue(down.min() > high.min() - 0.08 and down.max() < high.max() + 0.08)
                    self.assertTrue(across.min() < -0.6 and across.max() > 0.6)

    def test_a_card_that_passes_edge_on_smears_its_whole_way(self):
        for turn, travel in ((40, 1.0), (40, -1.0), (-40, 1.0), (-70, -1.0)):
            path, tris, mats = flip(turn, travel)
            self.assertFalse(drawn(path, tris, mats, 0.0, False).runs)      # no meio não há silhueta nenhuma
            pose, limb_ = best_poses(path, tris, 0.8, False)[-1]
            self.assertFalse(limb_)
            self.assertNotEqual(pose, 0.0)
            cut = drawn(path, tris, mats, pose, False)
            run, = cut.runs
            sweep = Sweep(run, 0.8)
            wide = [path.at(np.full(4, t), np.arange(4))[:, 0] for t in (-0.8, 0.8)]
            first, last = (wide[0].min(), wide[1].max()) if travel > 0 else (wide[0].max(), wide[1].min())
            self.assertAlmostEqual(float(sweep.at(run.height / 2, 0.0)[0]), first, delta=0.05)
            self.assertAlmostEqual(float(sweep.at(run.height / 2, 1.0)[0]), last, delta=0.05)
            self.assertAlmostEqual(float(sweep.moved(run.height / 2)), abs(last - first), delta=0.1)
            self.assertTrue(tear.burst(np.random.default_rng(1), Style(), cut))


class Everyday(unittest.TestCase):
    """O que não é um membro que gira na junta de frente para a câmera: quem gira no lugar, vira na profundidade, cresce, voa em arco, é fino."""

    def drawn(self, path, tris, mats, seeds=6):
        """(silhueta, para cada semente as lascas dela, o que a parte varre)."""
        pose, _limb = best_poses(path, tris, 0.8, False)[-1] if path.xy.shape[2] > 2 else (0.0, False)
        n = np.arange(path.xy.shape[1])
        deep = path.at(np.full(len(n), pose), n)[:, 2] if path.xy.shape[2] > 2 else np.zeros(len(n))
        cut = Silhouette(path, deep, tris, mats, 0.5, 0.5, pose)
        return cut, [tear.burst(np.random.default_rng(seed), Style(), cut) for seed in range(seeds)], swept_by(path, tris)

    def sides(self, mask):
        """(esquerda, direita, baixo, cima) do que está pintado."""
        x, y = (np.flatnonzero(mask.any(k)) / 400 * 3.2 - 1.6 for k in (0, 1))
        return np.array((x.min(), x.max(), y.min(), y.max()))

    def test_a_flap_does_not_fold_when_the_part_turns_in_depth(self):
        # A quina da caixa vira na profundidade: a face da frente vai para um lado e a do lado, um fiapo na tela, para o outro
        for start in (-70, -60, 70):
            for side in (1, -1):
                path, tris, mats = hook(0.2, side, speed=60, start=start)
                cut = drawn(path, tris, mats, 0.0, False)
                for seed in range(4):
                    for made in tear.fringe(np.random.default_rng(seed), Style(), cut):
                        self.assertLess(folded(made.points()), 0.1, (start, side, seed))

    def test_what_spins_fast_and_flies_keeps_its_flap_on_both_sides_of_the_smear(self):
        """Bastão lançado a 150 graus por tique: os caminhos dos pontos se cruzam, e a folha para antes do nó em vez de sumir."""
        verts, tris, mats = limb((0, 0.5, 1), 0.12)
        for way in (1, -1):
            for start in (45, 45 + 150):                                    # o quadro do borrão começa em 45 graus; este é o de depois
                path = travel(lambda t: turned(verts - (0.5, 0), way * math.radians(start + 150 * t)) + (way * 0.8 * t, 0))
                cut = cut_of(path, tris, mats)
                for seed in range(5):
                    flaps = tear.fringe(np.random.default_rng(seed), Style(), cut)
                    self.assertTrue(flaps, (way, start, seed))
                    self.assertLess(max(folded(f.points()) for f in flaps), 0.1)

    def test_a_staff_that_spins_in_place_tears_from_the_middle_to_both_tips(self):
        verts, tris, mats = limb((0, 0.5, 1), 0.08)
        for way in (1, -1):
            path = travel(lambda t: turned(verts - (0.5, 0), way * math.radians(80) * t))
            cut, every, swept = self.drawn(path, tris, mats)
            self.assertEqual(len(cut.runs), 2)
            for run in cut.runs:
                sweep = Sweep(run, 0.8)
                self.assertLess(float(sweep.moved(0.0)), 0.2 * float(sweep.moved(run.height)))      # a linha 0 é o meio dele
            for shards in every:
                self.assertTrue(all(-1e-6 <= s.high.min() and s.high.max() <= 0.51 for s in shards))
                self.assertGreater((mask_of([s.points() for s in shards]) & swept).sum(), 0.3 * swept.sum())

    def test_a_body_that_turns_in_place_tears_as_wide_as_it_gets(self):
        verts, tris, mats = box((-0.5, 0.05, 0.5), 0.44, 0.2)
        for speed in (100, -100):
            _cut, every, swept = self.drawn(upright(verts[:, (1, 0, 2)], speed, 35), tris, mats)
            for shards in every:
                self.assertFalse([s for s in shards if s.kind == "fio"])    # nenhuma ponta corre por fora
                self.assertLess(max(folded(s.points()) for s in shards), 0.1)
                drawing = mask_of([s.points() for s in shards])
                self.assertGreater((drawing & swept).sum(), 0.6 * swept.sum())
                self.assertTrue((np.abs(self.sides(drawing)[:2]) > 0.2).all())

    def test_a_door_tears_over_its_whole_way(self):
        verts, tris, mats = box((0.0, 0.5, 1.0), 0.7, 0.06)
        for speed, start in ((110, 20), (-110, 160)):
            _cut, every, swept = self.drawn(upright(verts, speed, start), tris, mats)
            for shards in every:
                drawing = mask_of([s.points() for s in shards])
                np.testing.assert_allclose(self.sides(drawing)[:2], self.sides(swept)[:2], atol=0.2)
                self.assertGreater((drawing & swept).sum(), 0.35 * swept.sum())
                self.assertLess(max(folded(s.points()) for s in shards), 0.1)

    def test_what_grows_or_shrinks_in_place_opens_to_all_sides(self):
        verts, tris, mats = limb((-0.5, 0.2, 0.5), 0.7)
        for rate in (0.5, -0.5):
            cut, every, swept = self.drawn(travel(lambda t: turned(verts, math.pi / 2) * math.exp(rate * t)), tris, mats)
            run, = cut.runs
            self.assertTrue(run.rays)
            for shards in every:
                self.assertFalse([s for s in shards if s.kind == "fio"])
                drawing = mask_of([s.points() for s in shards])
                np.testing.assert_allclose(self.sides(drawing), self.sides(swept), atol=0.15)
                self.assertGreater((drawing & swept).sum(), 0.6 * swept.sum())
                for part in (np.s_[:, :200], np.s_[:, 200:], np.s_[:200], np.s_[200:]):                   # e não só para os lados
                    self.assertGreater((drawing & swept)[part].sum(), 0.5 * swept[part].sum())
        for move in (lambda t: verts * math.exp(0.5 * t) + (0.7 * t, 0), lambda t: turned(verts, t), lambda t: verts * (1 + 0.5 * t, 1)):
            self.assertFalse(any(run.rays for run in self.drawn(travel(move), tris, mats, 1)[0].runs))    # anda, gira ou só alarga

    def test_an_arrow_tears_in_tufts_and_leaves_no_wire(self):
        verts, tris, mats = limb((0, 0.8, 1), 0.05)
        for way in (1, -1):
            _cut, every, swept = self.drawn(travel(lambda t: (verts - (0.5, 0)) * (way, 1) + (way * 1.1 * t, 0)), tris, mats)
            for shards in every:
                self.assertEqual({s.kind for s in shards}, {"tufo"})
                self.assertGreater(len(shards), 3)
                np.testing.assert_allclose(self.sides(mask_of([s.points() for s in shards]))[:2], self.sides(swept)[:2], atol=0.35)

    def test_the_wire_runs_outside_the_curve(self):
        card, tris, mats = limb(width=0.7)
        for way in (1, -1):
            for roll in (0.0, 0.34, -0.34):                                 # tombando um pouco, um lado corre 8% mais que o outro: quase não se vê
                for bend, up in ((-0.3, 1), (0.3, -1), (0.0, -way * roll or 1)):               # em arco, do lado de fora dele; reto, o mais rápido ou o de cima
                    _cut, every, _swept = self.drawn(travel(lambda t: turned(card - (0.5, 0), roll * t) + (way * t, bend * t * t)), tris, mats, 3)
                    for shards in every:
                        wire, tufts = (np.concatenate([s.points().reshape(-1, 2) for s in shards if s.kind == kind]) for kind in ("fio", "tufo"))
                        middle = lambda spots: float(np.median(spots[np.abs(spots[:, 0]) < 0.4, 1]))
                        self.assertGreater((middle(wire) - middle(tufts)) * np.sign(up), 0.2, (way, roll, bend))


class Settling(unittest.TestCase):
    def two(self, away):
        return [burst_of(seed=seed, move=lambda points, k=k: points + (k * away, 0))[1] for k, seed in enumerate((1, 2))]

    def test_the_nearest_part_stays_whole_and_the_rear_makes_room(self):
        front, rear = self.two(0.3)
        kept_front, kept_rear = tear.settle([front, rear])
        self.assertEqual(kept_front, front)
        a, b = (mask_of([s.points() for s in shards if s.kind == "tufo"]) for shards in (kept_front, kept_rear))
        before = mask_of([s.points() for s in rear if s.kind == "tufo"])
        self.assertLess((a & b).sum(), 0.5 * (a & before).sum())
        self.assertLess(b.sum(), before.sum())

    def test_a_part_hidden_by_another_leaves_no_crumbs(self):
        front, rear = self.two(0.0)
        self.assertEqual(tear.settle([front, rear]), [front, []])

    def test_of_two_wires_side_by_side_only_the_nearest_stays(self):
        front, rear = burst_of(seed=1)[1], burst_of(seed=2, move=lambda points: points * 1.02)[1]
        tufts = burst_of(seed=3, move=lambda points: points + (4, 0))[1]
        wires = [s for s in rear if s.kind == "fio"]
        kept = tear.settle([front, [s for s in tufts if s.kind == "tufo"] + wires])[1]
        self.assertTrue(kept)
        self.assertFalse([s for s in kept if s.kind == "fio"])

    def test_a_small_part_does_not_erase_a_big_one(self):
        """O braço que passa na frente do tronco: o tronco, bem maior, abre espaço para ele e continua lá. Um do mesmo tamanho some."""
        rear = burst_of(seed=2)[1]
        for scale, stays in ((0.6, True), (0.95, False)):
            front = burst_of(seed=1, move=lambda points: points * scale)[1]
            kept = tear.settle([front, rear])
            self.assertEqual(len(kept[0]), len(front))
            self.assertEqual(bool(kept[1]), stays)

    def test_parts_that_move_together_are_one_body(self):
        box = np.array([(x, y) for x in np.linspace(-0.5, 0.5, 6) for y in np.linspace(-0.5, 0.5, 6)])
        def moves(*steps):
            """Caixas empilhadas; cada uma: o meio dela, o passo e o giro do começo ao fim, em volta do meio de tudo ou dela mesma."""
            return [np.stack([turned(box + middle - pivot, spin * t) + pivot + np.array(step) * t for t in (-0.5, 0.0, 0.5)])
                    for middle, step, spin, pivot in ((np.array(m, dtype=float), s, r, np.array(p, dtype=float)) for m, s, r, p in steps)]
        up, down, far, o = (0, 0.5), (0, -0.5), (0, 4), (0, 0)
        for what, steps, groups in (
                ("o corpo que pula", ((up, (2, 0), 0, o), (down, (2, 0), 0, o)), [[0, 1]]),
                ("o corpo que gira inteiro", ((up, (0, 0), 1, o), (down, (0, 0), 1, o)), [[0, 1]]),
                ("pernas que se cruzam", ((down, (2, 0), 0, o), (down, (-2, 0), 0, o)), [[0], [1]]),
                ("o braço que bate num corpo que anda", ((up, (2, 0), 0, o), (down, (0.5, 0), 0, o)), [[0], [1]]),
                ("duas mãos longe uma da outra", ((far, (2, 0), 0, o), (down, (2, 0), 0, o)), [[0], [1]]),
                ("três vizinhas em fila", ((far, (2, 0), 0, o), (o, (2, 0), 0, o), ((0, 3), (2, 0), 0, o), ((0, 2), (2, 0), 0, o), ((0, 1), (2, 0), 0, o)),
                 [[0, 1, 2, 3, 4]])):
            self.assertEqual(as_one(moves(*steps)), groups, what)
        self.assertEqual(as_one([]), [])

    def test_parts_far_apart_do_not_change(self):
        groups = self.two(5)
        self.assertEqual(tear.settle(groups), groups)
        self.assertEqual(tear.settle([groups[0], []]), [groups[0], []])


class Sweeps(unittest.TestCase):
    def test_the_sweep_goes_from_the_back_edge_to_the_front_edge(self):
        verts, tris, mats = limb()
        path = Path(np.arange(-2, 3), np.stack([turned(verts, -math.pi / 2) + (k, 0) for k in range(-2, 3)]))      # desliza 1 por tique
        run, = cut_of(path, tris, mats).runs
        sweep = Sweep(run, 0.8)
        for q, x in ((0, -0.8 - WIDTH / 2), (0.5, 0), (1, 0.8 + WIDTH / 2), (1.2, 0.8 + WIDTH / 2 + 0.2 * 2.1)):
            self.assertAlmostEqual(float(sweep.at(0.5, q)[0]), x, delta=0.02)
        self.assertAlmostEqual(float(sweep.far(0.5)), 1.6 + WIDTH, delta=0.02)
        self.assertAlmostEqual(float(sweep.moved(0.5)), 1.6, delta=0.02)
        row, col = sweep.source(np.array(0.5), np.array(1.0))
        self.assertAlmostEqual(float(row) / RES, 0.5, delta=0.02)


if __name__ == "__main__":
    unittest.main(verbosity=2)
