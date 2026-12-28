"""Testes da base dos arremessos: matemática, câmera, leitura das gravações, reamostragem, nota e o sintético. Python puro."""
from __future__ import annotations

from dataclasses import replace
import json
import math
import os
import sys
import tempfile
import unittest
import warnings

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))

from motion_lens_parts.models import CATEGORY_HANDOFF, CATEGORY_SCREEN, SEVERITY_INFO, SEVERITY_LOW, Issue  # noqa: E402
from motion_lens_parts.scoring import compute_scores  # noqa: E402
from motion_lens_parts.throw import mathx, synth  # noqa: E402
from motion_lens_parts.throw.analyze import analyze_track  # noqa: E402
from motion_lens_parts.throw.camera import Camera, fit_camera, magispelll, reprojection_error  # noqa: E402
from motion_lens_parts.throw.limits import CREATOR, LIMITS, describe_limits, grade, resolve_limits  # noqa: E402
from motion_lens_parts.throw.result import PROFILE, Take, for_score  # noqa: E402
from motion_lens_parts.throw.synth import make_throw  # noqa: E402
from motion_lens_parts.throw.track import MotionTrack, load_tracks, save_tracks, tracks_from_data, tracks_to_data  # noqa: E402

DATA = os.path.join(HERE, "dados")
OLD, NEW = (load_tracks(os.path.join(DATA, name)) for name in ("giro_antigo.json", "giro_jogo.json"))


def random_quats(rng, n: int) -> np.ndarray:
    return mathx.unit(rng.normal(size=(n, 4)))


class Rotations(unittest.TestCase):
    def setUp(self) -> None:
        self.rng = np.random.default_rng(3)

    def test_matrix_and_back(self) -> None:
        q = random_quats(self.rng, 500)
        back = mathx.quat_from_matrix(mathx.quat_to_matrix(q))
        self.assertLess(float(mathx.angle_between_quats(q, back).max()), 1e-6)

    def test_both_signs_are_the_same_rotation(self) -> None:
        """q e -q alternados (item 6 do criador): nem o passo nem a interpolação mudam."""
        t = np.linspace(0.0, 1.0, 30)
        q = mathx.quat_mul(mathx.quat_axis([0.0, 0.0, 1.0], 700.0 * t), mathx.quat_axis([1.0, 0.0, 0.0], 80.0 * t))
        flipped = q * np.where(np.arange(30) % 2, -1.0, 1.0)[:, None]
        np.testing.assert_allclose(mathx.rotation_steps(q), mathx.rotation_steps(flipped), atol=1e-12)
        at = np.linspace(0.0, 1.0, 211)
        self.assertLess(float(mathx.angle_between_quats(mathx.interp_quats(t, q, at), mathx.interp_quats(t, flipped, at)).max()), 1e-6)

    def test_stretched_card_keeps_its_rotation(self) -> None:
        """Esticar no plano da carta em qualquer direção não muda a rotação; só ortogonalizar a matriz muda."""
        rot = mathx.quat_to_matrix(random_quats(self.rng, 400))
        size = self.rng.uniform(0.2, 3.0, 400)
        angle, long = self.rng.uniform(0.0, math.pi, 400), self.rng.uniform(1.0, 1.9, 400)
        c, s = np.cos(angle), np.sin(angle)
        axes = np.stack((np.stack((c, -s), -1), np.stack((s, c), -1)), -2)
        plane = axes @ (np.stack((long, 1.0 / np.sqrt(long)), -1)[:, :, None] * np.swapaxes(axes, 1, 2))
        stretch = np.zeros((400, 3, 3))
        stretch[:, :2, :2], stretch[:, 2, 2] = plane, 1.0
        got, got_size, sym = mathx.split_card(rot @ stretch * size[:, None, None])
        np.testing.assert_allclose(got, rot, atol=1e-9)
        np.testing.assert_allclose(got_size, size, atol=1e-9)
        np.testing.assert_allclose(sym, plane, atol=1e-9)
        # Gram-Schmidt, a conta ingênua: segura o eixo X esticado e erra vários graus
        x = mathx.unit((rot @ stretch)[:, :, 0])
        naive = np.degrees(np.arccos(np.clip(np.sum(x * rot[:, :, 0], axis=1), -1.0, 1.0)))
        self.assertGreater(float(naive.max()), 10.0)

    def test_polar_for_any_object(self) -> None:
        rot = mathx.quat_to_matrix(random_quats(self.rng, 50))
        got, size, _sym = mathx.split_polar(rot * 2.5)
        np.testing.assert_allclose(got, rot, atol=1e-9)
        np.testing.assert_allclose(size, 2.5, atol=1e-9)

    def test_mean_normal_ignores_the_flip(self) -> None:
        """A carta vira de costas no meio do voo e o eixo do giro não troca de lado."""
        t = np.linspace(0.0, 0.35, 40)
        q = mathx.quat_axis([0.0, 1.0, 0.0], 180.0 * mathx.smoothstep(0.1, 0.2, t))
        axis = mathx.mean_normals(mathx.quat_to_matrix(q)[:, :, 2], t, 0.15)
        self.assertTrue(np.all(np.sum(axis[1:] * axis[:-1], axis=1) > 0.9))
        self.assertGreater(abs(float(axis[0, 2])), 0.8)


class Curves(unittest.TestCase):
    def test_interpolation_is_exact_on_parabolas_and_holds_the_ends(self) -> None:
        t = np.sort(np.random.default_rng(1).uniform(0.0, 2.0, 25))
        y = np.stack((3.0 * t * t - t, np.sin(t)), axis=-1)
        at = np.linspace(t[0], t[-1], 300)
        np.testing.assert_allclose(mathx.interp(t, y, at)[:, 0], 3.0 * at * at - at, atol=1e-9)
        np.testing.assert_allclose(mathx.interp(t, y, at, slope=True)[:, 0], 6.0 * at - 1.0, atol=1e-8)
        np.testing.assert_allclose(mathx.interp(t, y, [t[0] - 5.0, t[-1] + 5.0]), y[[0, -1]], atol=1e-12)

    def test_wrap(self) -> None:
        np.testing.assert_allclose(mathx.wrap_deg([190.0, -190.0, 180.0, -180.0, 720.0]), [-170.0, 170.0, 180.0, 180.0, 0.0])


class Silhouettes(unittest.TestCase):
    def test_overlap(self) -> None:
        square = mathx.hull([(0, 0), (2, 0), (2, 2), (0, 2), (1, 1)])
        self.assertAlmostEqual(mathx.area(square), 4.0)
        self.assertAlmostEqual(mathx.overlap_area(square, square + [1.0, 1.0]), 1.0)
        self.assertAlmostEqual(mathx.overlap_area(square, square + [2.5, 0.0]), 0.0)
        self.assertAlmostEqual(mathx.overlap_area(square, square), 4.0)


class Cameras(unittest.TestCase):
    def test_there_and_back(self) -> None:
        cam, rng = magispelll(), np.random.default_rng(2)
        points = cam.origin + (np.concatenate((rng.uniform(-3, 3, (200, 2)), -rng.uniform(1, 12, (200, 1))), axis=1)) @ cam.basis.T
        px, depth = cam.project(points)
        np.testing.assert_allclose(cam.unproject(px, depth), points, atol=1e-9)

    def test_moving_camera_equals_one_by_one(self) -> None:
        cam, n = magispelll(), 12
        origins = cam.origin + np.linspace(0.0, 1.0, n)[:, None] * [0.3, -0.2, 0.1]
        turns = mathx.quat_to_matrix(mathx.quat_axis([0.0, 0.0, 1.0], np.linspace(0.0, 9.0, n))) @ cam.basis
        moving = Camera(origins, turns, cam.half)
        points = np.random.default_rng(4).uniform(-1.0, 1.0, (n, 5, 3))
        px, depth = moving.project(points)
        for i in range(n):
            one_px, one_depth = moving.at_sample(i).project(points[i])
            np.testing.assert_allclose(px[i], one_px, atol=1e-9)
            np.testing.assert_allclose(depth[i], one_depth, atol=1e-9)

    def test_found_from_the_recording(self) -> None:
        """A gravação antiga não diz a câmera: ela sai dos pares mundo e tela, mesmo partindo de uma bem diferente."""
        pos = np.concatenate([tr.pos for tr in NEW.values()])
        px = np.concatenate([tr.px for tr in NEW.values()])
        self.assertLess(reprojection_error(magispelll(), pos, px), 0.01)
        cam, error = fit_camera(pos, px, magispelll(tilt=50.0, away=1.6))
        self.assertLess(error, 0.01)
        np.testing.assert_allclose(cam.origin, magispelll().origin, atol=1e-3)


class Reading(unittest.TestCase):
    def test_the_creators_table(self) -> None:
        """Os números que o criador mediu nas gravações antigas: px/s e graus ao soltar e no primeiro quadro, e o pico."""
        table = {
            "Giro_rapido_0": (3338, -98, 3056, 138, 15995), "Giro_rapido_1": (3311, -84, 3044, 138, 11657),
            "Giro_rapido_2": (3483, -70, 3029, 41, 16431), "Giro_calmo_0": (0, None, 2907, 138, 17190),
            "Giro_calmo_2": (0, None, 2907, 41, 19628),
        }
        for name, (release, heading, first, turned, peak) in table.items():
            tr = OLD[name]
            v = np.diff(tr.px, axis=0) / np.diff(tr.t)[:, None]
            speed, angle, i = mathx.norm(v), mathx.angle_deg(v), tr.cut - 1
            self.assertAlmostEqual(speed[i - 1], release, delta=6.0, msg=name)
            if heading is not None:
                self.assertAlmostEqual(angle[i - 1], heading, delta=1.0, msg=name)
            self.assertAlmostEqual(speed[i], first, delta=6.0, msg=name)
            self.assertAlmostEqual(angle[i], turned, delta=1.0, msg=name)
            self.assertAlmostEqual(speed[i:].max(), peak, delta=30.0, msg=name)

    def test_round_trip(self) -> None:
        for y_up in (True, False):
            again = tracks_from_data(json.loads(json.dumps(tracks_to_data(NEW, y_up))))
            self.assertEqual(list(again), list(NEW))
            for name, tr in NEW.items():
                back = again[name]
                self.assertEqual(back.cut, tr.cut)
                for key in ("t", "pos", "base", "corpo", "bend", "finger", "px", "goal_pos", "goal_base"):
                    np.testing.assert_allclose(getattr(back, key), getattr(tr, key), atol=1e-9, err_msg=f"{name} {key}")
                np.testing.assert_allclose(back.camera.origin, tr.camera.origin, atol=1e-9)

    def test_moving_camera_round_trip(self) -> None:
        tr = replace(next(iter(NEW.values())), px=None)
        cam = tr.camera
        tr.camera = Camera(cam.origin + np.linspace(0.0, 0.5, len(tr))[:, None] * [1.0, 0.0, 0.0], np.repeat(cam.basis[None], len(tr), 0), cam.half)
        tr.px = tr.camera.project(tr.pos)[0]
        with tempfile.TemporaryDirectory() as folder:
            back = load_tracks(save_tracks(os.path.join(folder, "t.json"), {tr.name: tr}))[tr.name]
        self.assertTrue(back.camera.moving)
        np.testing.assert_allclose(back.camera.origin, tr.camera.origin, atol=1e-9)
        np.testing.assert_allclose(back.px, tr.px, atol=1e-9)

    def test_bad_files_say_what_is_wrong(self) -> None:
        row = {"t": 0.0, "fase": "voo", "pos": [0, 0, 0], "base": [1, 0, 0, 0, 1, 0, 0, 0, 1]}
        cases = (
            ([1, 2], "objeto"),
            ({}, "nenhuma trilha"),
            ({"formato": "motion-lens.lancamento"}, "motion-lens.lancamento"),
            ({"formato": "motion-lens.gesto", "versao": 99, "trilhas": {}}, "99"),
            ({"A": [{"t": 0.0, "fase": "voo"}]}, "pos, base"),
            ({"A": [row]}, "2 amostras"),
            ({"A": [row, {**row, "t": 0.0}]}, "tempo precisa crescer"),
            ({"A": [{**row, "fase": "arraste"}, {**row, "t": 1.0, "fase": "arraste"}]}, "nenhum quadro de voo"),
            ({"A": [row, {**row, "t": 0.1, "fase": "arraste"}, {**row, "t": 0.2}]}, "arraste depois do voo"),
            ({"A": [row, {**row, "t": 0.1, "pos": [0, float("nan"), 0]}]}, "nao e numero"),
        )
        for data, word in cases:
            with self.assertRaisesRegex(ValueError, word):
                tracks_from_data(data)
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "ruim.json")
            with open(path, "w", encoding="utf-8") as handle:
                handle.write("{nao")
            with self.assertRaisesRegex(ValueError, "ruim.json"):
                load_tracks(path)


class Resampling(unittest.TestCase):
    def test_same_rate_gives_the_recording_back(self) -> None:
        for tr in list(NEW.values())[::4]:
            again = tr.resampled(240.0).resampled(60.0)
            self.assertEqual(again.cut, tr.cut)
            np.testing.assert_allclose(again.pos, tr.pos, atol=1e-9)
            np.testing.assert_allclose(again.base, tr.base, atol=1e-9)

    def test_the_release_is_never_smoothed(self) -> None:
        """O tranco do Giro antigo continua inteiro nas amostras finas: cada lado do instante de soltar é interpolado sozinho."""
        tr = OLD["Giro_rapido_1"]
        for fps in (60.0, 120.0, 240.0):
            again = tr.resampled(fps)
            self.assertAlmostEqual(again.release_time, tr.release_time, places=9)
            v = np.diff(again.px, axis=0)
            i = again.cut - 1
            turn = abs(float(mathx.wrap_deg(mathx.angle_deg(v[i]) - mathx.angle_deg(v[i - 1]))))
            self.assertGreater(turn, 90.0, f"{fps:.0f} FPS")


class Takes(unittest.TestCase):
    def test_phases_cover_the_recording(self) -> None:
        for tr in [*OLD.values(), *NEW.values(), synth.make_throw()]:
            take = Take(tr)
            spans = list(take.phases.values())
            self.assertEqual(list(take.phases), ["arraste", "passagem", "voo", "mergulho", "contato", "assentamento"])
            for (_a, end), (start, _b) in zip(spans[:-1], spans[1:]):
                self.assertAlmostEqual(end, start, places=9, msg=tr.name)
            self.assertTrue(take.landed)

    def test_contact_does_not_depend_on_the_scale(self) -> None:
        """O mesmo lançamento de um objeto dez vezes maior ou menor encosta no mesmo quadro."""
        tr = NEW["Giro_medio_1"]
        for k in (0.1, 10.0):
            cam = replace(tr.camera, origin=tr.camera.origin * k)
            big = replace(tr, pos=tr.pos * k, size_m=tuple(v * k for v in tr.size_m), camera=cam, px=None)
            self.assertEqual(Take(big).contact, Take(tr).contact)

    def test_side(self) -> None:
        wide = (900.0, -900.0)
        self.assertEqual([Take(synth.make_throw(slot=s, gesture=wide)).side for s in range(3)], [1, 1, 1])
        self.assertEqual([Take(synth.make_throw(slot=s, gesture=(0.0, -2000.0))).side for s in range(3)], [-1, 0, 1])


class Limits(unittest.TestCase):
    def test_the_creators_numbers(self) -> None:
        """Os limites que ele escreveu, ao pé da letra."""
        for name, value in (
            ("handoff_direction_deg", 20.0), ("handoff_direction_window_s", 0.050), ("handoff_speed_min", 0.8), ("handoff_speed_max", 1.25),
            ("handoff_shape_per_frame", 0.03), ("spin_reverse_window_s", 0.080),
        ):
            self.assertEqual((LIMITS[name].value, LIMITS[name].source), (value, CREATOR), name)

    def test_a_changed_limit_is_shown(self) -> None:
        used = resolve_limits({"step_widths": 1.2})
        changed = [item["name"] for item in describe_limits(used) if item["changed"]]
        self.assertEqual(changed, ["step_widths"])
        with self.assertRaisesRegex(KeyError, "inventado"):
            resolve_limits({"inventado": 1.0})
        with self.assertRaises(ValueError):
            resolve_limits({"step_widths": "nan"})


class Scores(unittest.TestCase):
    @staticmethod
    def score(value: float) -> float:
        issues = for_score([Issue(0, "x", "c", value, "", category=CATEGORY_HANDOFF)] if value else [])
        return compute_scores(issues, 10, PROFILE)[1][CATEGORY_HANDOFF].score

    def test_crossing_a_limit_does_not_jump(self) -> None:
        """Encostar no limite não pode valer pontos: a nota cai aos poucos, e nunca sobe quando o defeito piora."""
        self.assertEqual(grade(1.0, 1.0), 0.0)
        self.assertGreaterEqual(self.score(grade(1.0001, 1.0)), 96.0)
        notes = [self.score(grade(1.0 + 0.01 * k, 1.0)) for k in range(1, 400)]
        self.assertTrue(all(b <= a + 1e-9 for a, b in zip(notes[:-1], notes[1:])))
        self.assertLess(max(a - b for a, b in zip(notes[:-1], notes[1:])), 1.0)

    def test_a_notice_weighs_nothing(self) -> None:
        light, low = Issue(0, "x", "c", 0.74, ""), Issue(0, "x", "c", 0.75, "")
        self.assertEqual((light.severity, low.severity), (SEVERITY_INFO, SEVERITY_LOW))
        self.assertEqual(for_score([light]), [])
        self.assertEqual(len(for_score([low])), 1)

    def test_missing_pillar_is_never_100(self) -> None:
        """Item 8 do criador: pilar sem dados sai da média e não vale 100."""
        track = replace(synth.make_throw(), camera=None, px=None, finger=None)
        flight = MotionTrack(name="so_voo", t=track.t[track.cut:], pos=track.pos[track.cut:], base=track.base[track.cut:])
        report = analyze_track(flight)
        handoff, screen = report.category_scores[CATEGORY_HANDOFF], report.category_scores[CATEGORY_SCREEN]
        for pillar in (handoff, screen):
            self.assertIsNone(pillar.score)
            self.assertEqual((pillar.weight, pillar.score_text), (0.0, "NAO_AVALIADO"))
            self.assertTrue(pillar.reason)
        weights = [c.weight for c in report.category_scores.values()]
        self.assertAlmostEqual(sum(weights), 1.0, places=9)


class Synthetic(unittest.TestCase):
    def test_clean_throws_respect_the_creator(self) -> None:
        """O movimento usado como régua não pode, ele mesmo, passar dos limites do criador."""
        rng = np.random.default_rng(11)
        for _ in range(60):
            spec = synth.random_gesture(rng)
            tr = synth.make_throw(**spec)
            i, dt = tr.cut - 1, 1.0 / 60.0
            v = np.diff(tr.px, axis=0) / dt
            if mathx.norm(v[i - 1]) >= 450.0:
                turns = np.abs(mathx.wrap_deg(mathx.angle_deg(v[i:i + 3]) - mathx.angle_deg(v[i - 1])))
                self.assertLess(float(turns.max()), 20.0, spec)
                self.assertTrue(0.8 <= mathx.norm(v[i]) / mathx.norm(v[i - 1]) <= 1.25, spec)
            np.testing.assert_allclose(tr.pos[-1], tr.goal_pos, atol=1e-12)
            self.assertTrue(np.all((tr.px[i:] > 0.0) & (tr.px[i:] < [1080.0, 1920.0])), spec)

    def test_every_defect_changes_the_motion(self) -> None:
        clean = synth.make_throw()
        for name in synth.DEFECTS:
            bad = synth.make_throw(defects={name: 2.0 if name == "speed" else 0.5 if name in ("size", "stretch", "bend", "slip", "final") else 60.0})
            differs = any(not np.allclose(getattr(bad, k), getattr(clean, k)) for k in ("pos", "base", "corpo", "bend"))
            self.assertTrue(differs or name == "wrong_side", name)
        with self.assertRaisesRegex(KeyError, "inventado"):
            synth.make_throw(defects={"inventado": 1.0})


class Mirrored(unittest.TestCase):
    def test_a_mirrored_object_has_the_same_motion(self) -> None:
        """Escala negativa em um eixo é problema de dado: nenhum alerta de giro a mais, e o esticão sai igual."""
        clean = make_throw()
        for mode in ("plano", "volume"):
            straight = analyze_track(replace(clean, stretch_mode=mode))
            for axis in range(2):
                flip = np.eye(3)
                flip[axis, axis] = -1.0
                track = replace(clean, base=clean.base @ flip, stretch_mode=mode)
                self.assertEqual({i.kind for i in analyze_track(track).alerts} - {i.kind for i in straight.alerts} - {"pose_final_errada"}, {"matriz_espelhada"})
                self.assertTrue(np.allclose(track.shape, replace(clean, stretch_mode=mode).shape))


class SlowRecordings(unittest.TestCase):
    """24 é a taxa padrão do Blender: poucas amostras não podem inventar giro nem esconder um de verdade."""

    def test_a_spin_from_rest_never_goes_backwards_between_samples(self) -> None:
        t = np.arange(8) / 24.0
        fine = np.linspace(0.0, t[-1], 400)
        for angle in (300.0 * (t / t[-1]) ** 4, np.array([0.0, 0.0, 40.0, 90.0, 150.0, 210.0, 270.0, 330.0]), np.array([0.0, 1.0, 50.0, 100.0, 150.0, 200.0, 250.0, 300.0])):
            quats = mathx.interp_quats(t, mathx.quat_axis([0.0, 0.0, 1.0], angle), fine)
            self.assertGreaterEqual(float(mathx.rotation_steps(quats)[:, 2].min()), -1e-9, angle)
            back = mathx.interp_quats(t, mathx.quat_axis([0.0, 0.0, 1.0], angle[::-1]), fine)
            self.assertLessEqual(float(mathx.rotation_steps(back)[:, 2].max()), 1e-9, angle)

    def test_clean_throws_have_no_alert_and_the_same_score(self) -> None:
        rng = np.random.default_rng(3)
        for _ in range(20):
            spec = synth.random_gesture(rng)
            want = analyze_track(make_throw(fps=60.0, **spec)).overall_score
            for fps in (24.0, 25.0):
                report = analyze_track(make_throw(fps=fps, **spec))
                self.assertEqual([i.kind for i in report.alerts], [], (fps, spec))
                self.assertLess(abs(report.overall_score - want), 3.0, (fps, spec))

    def test_a_real_windup_is_still_seen(self) -> None:
        rng = np.random.default_rng(3)
        for _ in range(8):
            spec = synth.random_gesture(rng)
            report = analyze_track(make_throw(fps=24.0, defects={"spin_reverse": 10.0}, **spec))
            self.assertIn("giro_solto", {i.kind for i in report.alerts}, spec)


class BadFiles(unittest.TestCase):
    def test_wrong_shapes_say_what_is_wrong(self) -> None:
        rows = tracks_to_data({"A_x_1": make_throw()})["trilhas"]["A_x_1"]["quadros"]
        head = {"formato": "motion-lens.gesto", "versao": 2}
        for data in (
            [], {}, {"trilhas": [1]}, {**head, "trilhas": {}}, {**head, "trilhas": {"a": 1}}, {**head, "trilhas": {"a": {}}},
            {**head, "trilhas": {"a": {"quadros": [1, 2]}}}, {"a": 3}, {"a": [{"t": 0, "pos": None, "base": 1}]},
            {**head, "trilhas": {"a": {"quadros": [{**rows[0], "pos": [0.0, 1.0]}, *rows[1:]]}}},
            {**head, "trilhas": {"a": {"quadros": rows, "pose_final": {"pos": "x"}}}},
        ):
            with self.assertRaises(ValueError, msg=str(data)[:80]):
                tracks_from_data(data)


class ZeroSize(unittest.TestCase):
    def test_a_frame_without_size_is_told_and_nothing_breaks(self) -> None:
        for frame in (-1, 0, 5):                        # na mão, ao soltar e no ar
            with warnings.catch_warnings():
                warnings.simplefilter("error")
                clean = make_throw()
                base = clean.base.copy()
                base[clean.cut + frame] = 0.0
                report = analyze_track(replace(clean, base=base))
            self.assertIn("tamanho_zero", {i.kind for i in report.alerts})
            self.assertIsNotNone(report.overall_score)

    def test_only_the_declared_pose_is_written(self) -> None:
        clean = make_throw()
        for track, keys in ((clean, {"pos", "base"}), (replace(clean, end_base=None), {"pos"}), (replace(clean, end_pos=None, end_base=None), None)):
            item = tracks_to_data({"A_x_1": track})["trilhas"]["A_x_1"]
            self.assertEqual(set(item["pose_final"]) if keys else item.get("pose_final"), keys)

    def test_each_track_keeps_its_own_object(self) -> None:
        a = make_throw(name="A_x_1")
        b = replace(make_throw(name="B_x_1"), size_m=(2.0, 0.5), stretch_mode="volume")
        back = tracks_from_data(tracks_to_data({"A_x_1": a, "B_x_1": b}))
        self.assertEqual((back["A_x_1"].size_m, back["A_x_1"].stretch_mode), ((1.0, 1.43), "plano"))
        self.assertEqual((back["B_x_1"].size_m, back["B_x_1"].stretch_mode), ((2.0, 0.5), "volume"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
