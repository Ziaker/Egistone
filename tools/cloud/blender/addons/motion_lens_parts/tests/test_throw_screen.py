"""Leitura na tela (screen.py), trajetória (path.py) e ritmo (spacing.py). Python puro.

    python -X utf8 test_throw_screen.py

A numeração é a dos testes obrigatórios do criador. Os números esperados do Giro antigo são os da tabela dele.
"""
from __future__ import annotations

from dataclasses import replace
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))

from motion_lens_parts.models import SEVERITY_INFO  # noqa: E402
from motion_lens_parts.scoring import compute_scores  # noqa: E402
from motion_lens_parts.throw.analyze import analyze_track  # noqa: E402
from motion_lens_parts.throw.mathx import hull, norm, overlap_area, unit  # noqa: E402
from motion_lens_parts.throw.path import analyze_path  # noqa: E402
from motion_lens_parts.throw.result import PROFILE, Take, for_score  # noqa: E402
from motion_lens_parts.throw.screen import analyze_screen, flight_of, reach, trail_cover  # noqa: E402
from motion_lens_parts.throw.spacing import analyze_spacing  # noqa: E402
from motion_lens_parts.throw.synth import DEFECTS, make_throw, random_gesture  # noqa: E402
from motion_lens_parts.throw.track import load_tracks  # noqa: E402


OLD = load_tracks(os.path.join(HERE, "dados", "giro_antigo.json"))
NOW = load_tracks(os.path.join(HERE, "dados", "giro_jogo.json"))
TRAILS = load_tracks(os.path.join(HERE, "dados", "giro_varios_gestos.json"))
GESTURES = ("calmo", "medio", "rapido")
SIDES = [f"Giro_{g}_{k}" for g in GESTURES for k in (0, 2)]

STRONG, SIDEWAYS = {"gesture": (0.0, -3300.0)}, {"gesture": (1500.0, -1500.0), "release_px": (430.0, 1310.0)}
WEAK = {"gesture": (-500.0, -900.0), "release_px": (600.0, 1250.0)}
RESTING = {"gesture": (0.0, 0.0), "release_px": (520.0, 1180.0)}


def issues(track, *analyzers) -> list:
    """O que passou de limite nos três pilares, ou só nos pedidos. Aviso (INFO) fica de fora."""
    take = Take(track)
    return [i for func in analyzers or (analyze_screen, analyze_path, analyze_spacing) for i in func(take).issues if i.severity != SEVERITY_INFO]


def kinds(track) -> set[str]:
    return {i.kind for i in issues(track)}


def note(track) -> float:
    """O que estes três pilares tiram ou deixam na nota geral, com os outros limpos."""
    return compute_scores(for_score(issues(track)), int(round(track.flight_duration * 24)), PROFILE)[0]


class OldGiro(unittest.TestCase):
    """1. Os defeitos 3 e 5 do criador, achados no Giro antigo com quadro e valor."""

    def test_3_teleport(self) -> None:
        # "até 327 pixels em um quadro. O olho não liga uma pose à outra"
        expected = {"Giro_calmo_0": (5, 287), "Giro_calmo_2": (5, 327), "Giro_medio_0": (5, 211), "Giro_medio_2": (4, 296),
                    "Giro_rapido_0": (4, 220), "Giro_rapido_2": (3, 274)}
        for name, (frame, px) in expected.items():
            found = [i for i in issues(OLD[name]) if i.kind == "teletransporte"]
            self.assertEqual(len(found), 1, name)                          # quadros seguidos sao um acontecimento so
            meta = found[0].metadata
            self.assertEqual(meta["flight_frame"], frame, name)
            self.assertAlmostEqual(meta["step_px"], px, delta=1.0, msg=name)
            # Conferido no cru: o passo gravado, e as duas silhuetas gravadas sem nenhuma area em comum
            i = OLD[name].cut - 1 + frame
            self.assertAlmostEqual(float(norm(OLD[name].px[i] - OLD[name].px[i - 1])), px, delta=1.0)
            self.assertEqual(overlap_area(OLD[name].silhouette(i - 1), OLD[name].silhouette(i)), 0.0)
        for gesture in GESTURES:                                           # no meio as poses ainda se tocam: aviso, sem peso
            take = Take(OLD[f"Giro_{gesture}_1"])
            self.assertEqual({(i.kind, i.severity) for i in analyze_screen(take).issues},
                             {("passo_grande", SEVERITY_INFO), ("teletransporte_a_30_fps", SEVERITY_INFO)})

    def test_5_wrong_side(self) -> None:
        # "no slot da esquerda a carta sempre sai pela direita, e no da direita sempre pela esquerda, mesmo contra o gesto"
        for name in SIDES:
            found = [i for i in issues(OLD[name], analyze_path) if i.kind == "lado_errado"]
            self.assertEqual([i.severity for i in found], ["ALTO"], name)
            meta, left = found[0].metadata, name.endswith("0")
            self.assertEqual(meta["expected_side"], -1 if left else 1)
            self.assertIn("A volta sai pela " + ("direita" if left else "esquerda"), found[0].detail)
            self.assertTrue(4 <= meta["flight_frame"] <= 7 and 3.3 < meta["measured"] < 4.5, found[0].detail)
            sideways = abs(Take(OLD[name]).gesture[0]) >= 420.0             # sem gesto lateral claro, quem manda e o slot
            self.assertEqual(meta["decided_by"], "gesto" if sideways else "slot", name)
            # Cru: a carta passa bem alem do slot e da mao, para o lado contrario
            x = OLD[name].px[OLD[name].cut - 1:, 0]
            self.assertGreater((x.max() - max(x[0], x[-1])) if left else (min(x[0], x[-1]) - x.min()), 400.0, name)

    def test_every_alert_says_what_to_do(self) -> None:
        for name, track in OLD.items():
            for issue in issues(track):
                self.assertTrue(issue.metadata["cause"] and issue.metadata["change"], issue.detail)
                self.assertTrue((issue.detail + issue.metadata["cause"] + issue.metadata["change"]).isascii(), issue.detail)


class GiroOfToday(unittest.TestCase):
    """O Giro que está no jogo: nenhum alerta nestes três pilares, e os números que dizem por quê."""

    def test_nothing_passes_a_limit(self) -> None:
        for name, track in [*NOW.items(), *TRAILS.items()]:
            take = Take(track)
            self.assertEqual([i.detail for i in issues(track)], [], name)
            self.assertLess(analyze_screen(take).measures["biggest_step_widths"], 0.6, name)
            self.assertLess(analyze_spacing(take).measures["peak_over_mean"], 2.2, name)

    def test_smoothness_tells_old_from_new(self) -> None:
        smooth = {key: [analyze_spacing(Take(tr)).measures["smoothness_ldlj"] for tr in tracks.values()] for key, tracks in (("old", OLD), ("now", NOW))}
        self.assertLess(max(smooth["old"]), min(smooth["now"]))


class CleanThrow(unittest.TestCase):
    """2. Movimento contínuo de propósito: nenhum alerta, em nenhuma taxa de quadros."""

    def test_two_hundred_gestures(self) -> None:
        rng = np.random.default_rng(2027)
        for n in range(200):
            gesture = random_gesture(rng)
            self.assertEqual([i.detail for i in issues(make_throw(fps=(30.0, 60.0, 120.0)[n % 3], **gesture))], [], gesture)


class PlantedDefect(unittest.TestCase):
    """3. Um defeito plantado aparece no pilar certo, no quadro certo."""

    def test_teleport(self) -> None:
        for gesture in (STRONG, SIDEWAYS, WEAK, RESTING):
            for size in (500.0, 650.0):
                track = make_throw(defects={"teleport": size}, **gesture)
                found = [i for i in issues(track) if i.kind == "teletransporte"]
                self.assertEqual([i.metadata["flight_frame"] for i in found], [11], (gesture, size))
                # um pulo contra o rumo tambem e quina, e todo pulo e um pico: no relatorio os dois viram reflexo
                self.assertLessEqual(kinds(track), {"teletransporte", "quina", "pico_isolado"})
                self.assertEqual({i.kind for i in analyze_track(track).alerts} & {"quina", "pico_isolado"}, set())

    def test_smaller_leap_is_an_isolated_peak(self) -> None:
        for gesture in (SIDEWAYS, WEAK, RESTING):                         # as poses ainda se tocam: o ritmo e que quebra
            found = issues(make_throw(defects={"teleport": 160.0}, **gesture))
            self.assertEqual([(i.kind, i.metadata["flight_frame"]) for i in found], [("pico_isolado", 11)], gesture)

    def test_corner(self) -> None:
        for gesture in (STRONG, SIDEWAYS, WEAK, RESTING):
            found = issues(make_throw(defects={"corner": 200.0}, **gesture))
            self.assertEqual({i.kind for i in found}, {"quina"}, gesture)
            self.assertTrue(all(9 <= i.metadata["flight_frame"] <= 15 for i in found), [i.detail for i in found])

    def test_wrong_side(self) -> None:
        for gesture in (SIDEWAYS, WEAK, {"gesture": (-1800.0, -1500.0), "release_px": (650.0, 1310.0)}):
            found = issues(make_throw(defects={"wrong_side": 1.0}, **gesture))
            self.assertEqual([i.kind for i in found], ["lado_errado"], gesture)
            self.assertEqual(found[0].metadata["expected_side"], int(np.sign(gesture["gesture"][0])))


class SameMovement(unittest.TestCase):
    """5. O mesmo movimento a 30, 60 e 120 quadros por segundo varia no máximo 3 pontos."""

    def close(self, tracks, what) -> None:
        notes = [note(track) for track in tracks]
        self.assertLessEqual(max(notes) - min(notes), 3.0, (what, notes))

    def test_synthetic(self) -> None:
        rng = np.random.default_rng(11)
        for _ in range(12):
            gesture = random_gesture(rng)
            for defects in ({}, {"wrong_side": 1.0}, {"corner": 260.0}):
                self.close([make_throw(fps=fps, defects=defects, **gesture) for fps in (30.0, 60.0, 120.0)], (gesture, defects))

    def test_with_any_defect_planted(self) -> None:
        """De 60 para 120 a nota não pode mudar nem com defeito. A 30 um tranco de menos de dois quadros some entre as amostras:
        aí a diferença é da gravação, e fica o maior tamanho dela à vista."""
        sizes = {"direction": 45.0, "speed": 1.7, "position": 60.0, "rotation": 25.0, "spin_rate": 900.0, "spin_reverse": 20.0, "tilt_reverse": 14.0, "size": 0.15, "stretch": 0.2,
                 "bend": 0.12, "recoil": 20.0, "wrong_side": 1.0, "teleport": 300.0, "corner": 260.0, "spin_stop": 1.0, "stall": 0.7, "slip": 0.1, "final": 0.05}
        self.assertEqual(set(sizes), set(DEFECTS))
        hidden = {"spin_rate", "stretch", "stall", "spin_stop"}
        rng = np.random.default_rng(5)
        for _ in range(6):
            gesture = random_gesture(rng)
            for name, size in sizes.items():
                slow, usual, fast = (note(make_throw(fps=fps, defects={name: size}, **gesture)) for fps in (30.0, 60.0, 120.0))
                self.assertLessEqual(abs(usual - fast), 3.0, (gesture, name, usual, fast))
                self.assertLessEqual(abs(usual - slow), 4.6 if name in hidden else 3.0, (gesture, name, usual, slow))

    def test_recordings(self) -> None:
        for name, track in NOW.items():
            self.close([track, track.resampled(30.0), track.resampled(120.0)], name)

    def test_table_by_rate(self) -> None:
        by_rate = analyze_screen(Take(OLD["Giro_calmo_2"])).measures["by_rate"]
        self.assertEqual(sorted(by_rate), ["120", "30", "60"])
        steps = [by_rate[fps]["biggest_step_widths"] for fps in ("120", "60", "30")]
        self.assertTrue(steps[0] < steps[1] < steps[2], steps)             # metade dos quadros, passo maior
        self.assertEqual([by_rate[fps]["teleports"] for fps in ("60", "30")], [True, True])
        # A de 60 e a propria gravacao
        measures = analyze_screen(Take(OLD["Giro_calmo_2"])).measures
        self.assertEqual((by_rate["60"]["worst_link"], by_rate["60"]["worst_link_frame"]), (measures["worst_link"], measures["worst_link_frame"]))


class SmallCorner(unittest.TestCase):
    """Quina de menos de 60 graus, que só se separa de uma curva fechada pelos quadros vizinhos. Tirada do jogo de 23/12."""

    def corners(self, track) -> list:
        return [i for i in analyze_path(Take(track)).issues if i.kind == "quina"]

    def test_real_corner_is_seen(self) -> None:
        """Conferido no px cru: -67 e -68 graus, e no quadro seguinte -126, a 35 px por quadro, sem frear."""
        real = load_tracks(os.path.join(HERE, "dados", "giro_quinas.json"))
        for name, frame, turned in (("Giro_oposto_mao_dir_diag_dir_f100_0", 8, 57), ("Giro_mao_dir_cima_f100_1", 10, 49)):
            found = self.corners(real[name])
            self.assertEqual(len(found), 1, name)
            self.assertEqual(found[0].metadata["flight_frame"], frame, name)
            self.assertIn(f"uma quina de {turned} graus", found[0].detail)
            self.assertIn("a mais que nos quadros vizinhos, limite 25", found[0].detail)

    def test_natural_curves_are_not_corners(self) -> None:
        """O alto da volta do Giro de 22/12 vira 50 a 74 graus em um quadro, mas aos poucos: os vizinhos mudam quase o mesmo."""
        for name, track in NOW.items():
            self.assertEqual(self.corners(track), [], name)
        rng = np.random.default_rng(23)
        for _ in range(30):
            gesture = random_gesture(rng)
            self.assertEqual(self.corners(make_throw(**gesture)), [], gesture)


class Silhouettes(unittest.TestCase):
    """O critério do teletransporte: o maior passo em que as duas silhuetas ainda se tocam, e o rastro que liga."""

    def test_reach_is_exact(self) -> None:
        rng = np.random.default_rng(3)
        for _ in range(200):
            a, b = (hull(rng.normal(size=(7, 2)) * rng.uniform(5.0, 90.0, 2)) for _ in range(2))
            way = unit(rng.normal(size=2))
            far, _front = reach(a, b, way)
            if far > 1.0:
                self.assertGreater(overlap_area(a, b + way * (far - 0.05)), 0.0)
                self.assertEqual(overlap_area(a, b + way * (far + 0.05)), 0.0)

    def test_card_seen_edge_on(self) -> None:
        # A carta de perfil, com o lado fino no rumo do voo: as silhuetas deixam de se tocar com um passo pequeno
        track = make_throw(**STRONG)
        base = np.array(track.base)
        for i in range(track.cut + 4, track.cut + 14):
            view = unit(track.pos[i] - track.camera.origin)
            going = track.pos[i] - track.pos[i - 1]
            normal = unit(going - view * (going @ view))
            base[i] = np.stack((np.cross(view, normal), view, normal), axis=1) * track.size[i]
        take = Take(replace(track, base=base))
        measures = analyze_screen(take).measures
        self.assertGreater(measures["biggest_step_silhouettes"], 1.5)      # sem o piso em larguras, isto seria um alarme falso
        self.assertLess(measures["biggest_step_widths"], 0.6)
        self.assertEqual(analyze_screen(take).issues, [])

    def test_trail_cover(self) -> None:
        way, start = np.array([0.0, -1.0]), np.array([500.0, 1000.0])
        line = [[500.0, 1000.0], [510.0, 700.0]]
        self.assertEqual(trail_cover([line], start, way, (100.0, 200.0), (-50.0, 50.0)), 1.0)
        self.assertEqual(trail_cover([[[500.0, 1000.0], [500.0, 850.0]]], start, way, (100.0, 200.0), (-50.0, 50.0)), 17 / 33)
        self.assertEqual(trail_cover([[[800.0, 1000.0], [800.0, 700.0]]], start, way, (100.0, 200.0), (-50.0, 50.0)), 0.0)    # passa ao lado
        self.assertEqual(trail_cover([], start, way, (100.0, 200.0), (-50.0, 50.0)), 0.0)

    def test_trail_that_covers_and_trail_that_does_not(self) -> None:
        plain = OLD["Giro_calmo_2"]
        bare = analyze_screen(Take(plain))
        self.assertIsNone(bare.measures["trail_covers_gap"])
        self.assertTrue(any("Rastro nao avaliado" in n for n in bare.notes))

        def with_trail(shift: float):
            lines = [[(plain.px[max(i - 6, 0):i + 1] + (shift, 0.0)).tolist()] for i in range(len(plain))]
            return analyze_screen(Take(replace(plain, trails=lines)))

        covered, beside = with_trail(0.0), with_trail(900.0)
        self.assertNotIn("teletransporte", {i.kind for i in covered.issues})
        found = [i for i in beside.issues if i.kind == "teletransporte"]
        self.assertEqual([i.metadata["trail_cover"] for i in found], [0.0])
        self.assertEqual(found[0].score, next(i.score for i in bare.issues if i.kind == "teletransporte"))

    def test_real_trail(self) -> None:
        # Gravado do jogo: a 30 quadros por segundo so este lancamento separa as poses, e o rastro do jogo passa pelo vao
        real = TRAILS["Giro_medio_2"]
        for track, cover in ((real, 1.0), (replace(real, trails=None), None)):
            result = analyze_screen(Take(track))
            self.assertEqual(result.measures["by_rate"]["30"]["trail_covers_gap"], cover)
            self.assertEqual([i.kind for i in result.issues], [] if cover else ["teletransporte_a_30_fps"])


class MissingData(unittest.TestCase):
    """8. Sem dados o pilar fica NAO_AVALIADO, com o motivo."""

    def test_without_camera(self) -> None:
        for source in (OLD, NOW):
            for name, track in source.items():
                take = Take(replace(track, camera=None, px=None))
                self.assertIn("nao traz a camera", analyze_screen(take).reason)
                path, pace = analyze_path(take), analyze_spacing(take)
                self.assertEqual((path.reason, pace.reason), ("", ""))
                self.assertTrue(any("sem camera" in n for n in path.notes) and any("sem camera" in n for n in pace.notes))
                self.assertNotIn("side_measured", path.measures)
                if name in SIDES and source is OLD:
                    self.assertIn("quina", {i.kind for i in path.issues}, name)
                elif source is NOW:
                    self.assertEqual([i.detail for i in path.issues + pace.issues], [], name)

    def test_still_object(self) -> None:
        track = NOW["Giro_medio_1"]
        for camera in (track.camera, None):
            still = replace(track, pos=np.repeat(track.pos[-1:], len(track), axis=0), px=None, camera=camera)
            for func in (analyze_screen, analyze_path, analyze_spacing):
                result = func(Take(still))
                self.assertTrue(result.reason, func.__name__)
                self.assertEqual((result.measures, result.issues), ({}, []))

    def test_one_flight_for_the_three(self) -> None:
        take = Take(NOW["Giro_medio_1"])
        self.assertIs(flight_of(take), flight_of(take))


if __name__ == "__main__":
    unittest.main(verbosity=1)
