"""Erros que a auditoria de 24/12/2026 achou nos arremessos, um teste para cada. Python puro.

    python -X utf8 test_throw_audit.py
"""
from __future__ import annotations

from dataclasses import replace
import json
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))

from motion_lens_parts.throw.analyze import analyze_set, analyze_track  # noqa: E402
from motion_lens_parts.throw.camera import Camera, magispelll  # noqa: E402
from motion_lens_parts.throw.compare import compare_sets, to_text  # noqa: E402
from motion_lens_parts.throw.selftest import GESTURES  # noqa: E402
from motion_lens_parts.throw.synth import LYING, SLOTS, make_throw  # noqa: E402
from motion_lens_parts.throw.track import MotionTrack, at_rest, tracks_from_data, tracks_to_data  # noqa: E402

FORTE = GESTURES["forte"]
BOX = np.array([[x, y, z] for x in (-.2, .2) for y in (-.35, .35) for z in (-.15, .15)])
NEXT_AXIS = np.array([[0, 0, 1.0], [1, 0, 0], [0, 1, 0]])


def kinds(report) -> list[str]:
    return sorted(f"{i.kind}[{i.bone}]" for i in report.alerts)


def with_rows(track, pick):
    """A trilha com outra escolha de quadros em todas as colunas."""
    return replace(track, **{k: None if getattr(track, k) is None else pick(getattr(track, k)) for k in ("pos", "base", "corpo", "bend", "finger", "px")})


class Audit(unittest.TestCase):
    def test_resting_longer_does_not_change_the_score(self) -> None:
        for defects in ({"direction": 60.0}, {"direction": 150.0, "stall": 1.0}):
            track = make_throw(defects=defects, **FORTE)
            scores = set()
            for extra in (0, 60, 600):
                longer = with_rows(track, lambda a: np.concatenate((a, np.repeat(a[-1:], extra, 0))))
                longer = replace(longer, t=np.concatenate((track.t, track.t[-1] + np.arange(1, extra + 1) / 60)))
                scores.add(analyze_track(longer).score_text)
            self.assertEqual(len(scores), 1, scores)

    def test_unmeasured_is_not_solved(self) -> None:
        before = make_throw(name="Giro_forte_1", defects={"slip": 0.15, "final": 0.05}, **FORTE)
        after = replace(with_rows(before, lambda a: a[: before.cut + 18]), t=before.t[: before.cut + 18])
        for a, b in ((before, after), (after, before)):
            found = compare_sets({a.name: a}, {b.name: b})
            states = {alert["state"] for alert in found["tracks"][a.name]["alerts"]}
            self.assertEqual(states, {"nao medido"})
            self.assertEqual((found["count"]["resolvido"], found["count"]["novo"], found["count"]["nao medido"]), (0, 0, 2))
            self.assertIn("Sem dados na gravacao de", to_text(found))

    def test_same_picture_same_verdict_when_only_the_plane_grows(self) -> None:
        for defects in ({}, {"position": 60.0}, {"size": 0.15}):
            whole = replace(make_throw(defects=defects, **FORTE), bend=None)
            base = whole.base.copy()
            base[:, :, 2] /= np.linalg.norm(base[:, :, 2], axis=1)[:, None]
            flat = at_rest(replace(whole, base=base))
            self.assertEqual(kinds(analyze_track(flat)), kinds(analyze_track(whole)))
            self.assertAlmostEqual(flat.width_px[whole.cut - 1], whole.width_px[whole.cut - 1], delta=1.0)

    def test_modelled_size_is_not_stretch_even_if_it_stretches_later(self) -> None:
        for scale in ((3.0, 3.0, 1.0), (0.5, 0.715, 1.0)):
            track = replace(make_throw(defects={"position": 25.0}, **FORTE), bend=None)
            base = track.base.copy()
            base[:, :, :2] *= track.corpo[:, None, :]
            real = replace(track, base=base, corpo=None)
            scaled = at_rest(replace(real, base=base * np.array(scale), size_m=(1 / scale[0], 1.43 / scale[1]), end_base=track.end_base * np.array(scale)))
            self.assertEqual(analyze_track(scaled).score_text, analyze_track(real).score_text)

    def test_names_of_the_local_axes_do_not_matter(self) -> None:
        for defects in ({}, {"spin_reverse": 60.0}, {"spin_rate": 2000.0}):
            track = make_throw(defects=defects, **FORTE)
            solid = replace(track, bend=None, corpo=None, stretch_mode="volume", outline=BOX, size_m=(0.4, 0.7), base=track.rot * track.size[:, None, None])
            seen = set()
            for turn in (np.eye(3), NEXT_AXIS.T, NEXT_AXIS):
                report = analyze_track(replace(solid, base=solid.base @ turn, outline=BOX @ turn, end_base=solid.end_base @ turn))
                seen.add((report.score_text, tuple(kinds(report))))
            self.assertEqual(len(seen), 1, seen)

    def test_axes_do_not_matter_in_the_set_either(self) -> None:
        for turn in (np.eye(3), NEXT_AXIS.T, NEXT_AXIS):
            takes = []
            for gesture in ("forte", "parado"):
                track = make_throw(name=f"Giro_{gesture}_1", turns=2, **GESTURES[gesture])
                takes.append(replace(track, bend=None, corpo=None, stretch_mode="volume", outline=BOX @ turn, size_m=(0.4, 0.7),
                                     base=(track.rot * track.size[:, None, None]) @ turn, end_base=track.end_base @ turn))
            self.assertAlmostEqual(analyze_set(takes)["influence"]["slots"][0]["turns_strong"], 1.95, delta=0.06)

    def test_fast_spin_recorded_finely_keeps_its_side(self) -> None:
        for turns in (7, 10):
            report = analyze_track(make_throw(turns=turns, fps=240.0, **FORTE))
            passage, spin = report.measures["handoff"]["spin_total_deg"], report.measures["spin"]["spin_total_deg"]
            self.assertAlmostEqual(passage / spin, 1.0, delta=0.03)
            self.assertNotIn("giro_solto[giro]", kinds(report))

    def test_card_dropped_on_its_own_slot_does_not_break_the_set(self) -> None:
        for fps in (60.0, 120.0, 240.0):
            n = 60
            still = MotionTrack("Giro_solta_1", np.arange(n) / fps, np.repeat(SLOTS[1][None], n, 0), np.repeat(LYING[None], n, 0), cut=30,
                                camera=magispelll(), finger=np.zeros((n, 2)) + [500, 900], end_pos=SLOTS[1], end_base=LYING)
            found = analyze_set([still, make_throw(name="Giro_forte_1", fps=fps, **FORTE)])
            self.assertEqual(found["reports"]["Giro_forte_1"].score_text, "100.0")

    def test_windows_of_one_frame(self) -> None:
        for limits in ({"ref_frame_s": 1 / 30}, {"ref_frame_s": 1 / 24}, {"handoff_direction_window_s": 0.016}, {"handoff_direction_window_s": 0.03}):
            self.assertIsNotNone(analyze_track(make_throw(**FORTE), limits=limits).score_text)
        for window in (0.12, 0.16):
            self.assertIsNotNone(analyze_track(make_throw(flight_s=0.08, **FORTE), limits={"spin_reverse_window_s": window}).score_text)

    def test_finds_a_still_camera_anywhere(self) -> None:
        track = make_throw(name="Outro_x_1", **GESTURES["diagonal"])
        middle = track.pos.mean(0)
        for screen, half in (((1080, 1920), 0.36), ((1920, 1080), 0.62), ((1280, 720), 0.62)):
            for high, turn, away in ((25, 0, 6.0), (45, 60, 10.0), (65, 180, 16.0), (25, 90, 6.0)):
                a, e = np.radians(turn), np.radians(high)
                back = np.array([np.sin(a) * np.cos(e), -np.cos(a) * np.cos(e), np.sin(e)])
                right = np.array([np.cos(a), np.sin(a), 0.0])
                camera = Camera(middle + away * back, np.stack((right, np.cross(back, right), back), -1), half, screen)
                data = tracks_to_data({track.name: replace(track, camera=camera, px=None, finger=None)})
                del data["camera"]
                got = tracks_from_data(json.loads(json.dumps(data)))[track.name]
                self.assertIsNotNone(got.camera, (screen, high, turn, away, got.meta.get("erro_camera_px")))
                self.assertLess(np.linalg.norm(got.camera.origin - camera.origin), 0.05)

    def test_long_finger_delay_is_seen(self) -> None:
        def finger(t):
            return np.stack((540 + 200 * np.sin(7 * t) + 60 * np.sin(17 * t), 1300 - 900 * np.clip(t + 0.9, 0, None) ** 2), -1)
        for lag in (0.10, 0.30, 0.45):
            track = make_throw(drag_s=0.9, **FORTE)
            t = track.t - track.release_time
            drag, px = t <= 1e-9, track.px.copy()
            px[drag] = finger(t[drag] - lag) + [0, -70]
            px[~drag] += px[drag][-1] - track.px[drag][-1]
            report = analyze_track(replace(track, pos=track.camera.unproject(px, track.depth), px=None, finger=finger(np.minimum(t, 0))))
            self.assertAlmostEqual(report.measures["handoff"]["finger_lag_s"], lag, delta=0.01)
            self.assertIn("atraso_do_dedo[dedo]", kinds(report))

    def test_dive_is_towards_the_slot_not_down(self) -> None:
        track = replace(make_throw(**GESTURES["diagonal"]), camera=None, px=None, finger=None)
        spans = []
        for turn in (np.eye(3), np.array([[1.0, 0, 0], [0, 0, -1], [0, 1, 0]]), np.diag([1.0, -1, -1])):
            moved = replace(track, pos=track.pos @ turn.T, base=turn @ track.base, end_pos=turn @ track.end_pos, end_base=turn @ track.end_base)
            spans.append(analyze_track(moved).phases["voo"])
        for span in spans[1:]:
            self.assertAlmostEqual(span[1], spans[0][1], delta=0.005)


if __name__ == "__main__":
    unittest.main()
