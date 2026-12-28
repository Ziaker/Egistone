"""O que a auditoria dos números achou, travado: dado ruim não cala defeito, sem dado não há nota, e defeito maior nunca vale mais pontos.

Rode com: python -X utf8 test_throw_numbers.py
"""
from __future__ import annotations

from dataclasses import replace
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))

from motion_lens_parts.throw.analyze import analyze_track  # noqa: E402
from motion_lens_parts.throw.contact import find_touch  # noqa: E402
from motion_lens_parts.throw.hygiene import mend  # noqa: E402
from motion_lens_parts.throw.mathx import angle_between_quats, norm  # noqa: E402
from motion_lens_parts.throw.result import Take  # noqa: E402
from motion_lens_parts.throw.synth import make_throw, random_gesture  # noqa: E402
from motion_lens_parts.throw.track import MotionTrack, load_tracks  # noqa: E402

OLD = load_tracks(os.path.join(HERE, "dados", "giro_antigo.json"))
NOW = load_tracks(os.path.join(HERE, "dados", "giro_jogo.json"))
UP = {"gesture": (0.0, -3300.0)}
SIDE = {"gesture": (1900.0, -1700.0), "slot": 2}


def alerts(report) -> set[str]:
    return {i.kind for i in report.alerts}


def repeat(track: MotionTrack, frame: int) -> MotionTrack:
    """O quadro voo+`frame` igual ao anterior."""
    i, out = track.cut - 1 + frame, {}
    for name in ("pos", "base", "corpo", "bend"):
        if getattr(track, name) is not None:
            out[name] = np.array(getattr(track, name), dtype=np.float64)
            out[name][i] = out[name][i - 1]
    return replace(track, px=None, **out)


def flatten(track: MotionTrack, *frames: int) -> MotionTrack:
    """Matriz zero nos quadros voo+n."""
    base = track.base.copy()
    base[[track.cut - 1 + n for n in frames]] = 0.0
    return replace(track, base=base)


class BadFrames(unittest.TestCase):
    """Um quadro estragado é contado uma vez, e não cala o que o criador quer ver."""

    def test_a_bad_frame_hides_nothing(self) -> None:
        for name in ("Giro_calmo_0", "Giro_medio_1", "Giro_rapido_2"):
            track = OLD[name]
            clean = analyze_track(track)
            for bad, kind in ((repeat, "quadro_repetido"), (flatten, "tamanho_zero")):
                # Os quadros do próprio pulo ficam de fora: neles o dado ruim esconde mesmo o que aconteceu
                for frame in (3, 5, 14):
                    report = analyze_track(bad(track, frame))
                    self.assertIn(kind, alerts(report), (name, frame))
                    lost = alerts(clean) - alerts(report)
                    self.assertFalse(lost & {"teletransporte", "troca_de_forma", "tranco_para_tras", "lado_errado"}, (name, kind, frame, lost))
                    self.assertLess(report.overall_score, clean.overall_score + 2.0, (name, kind, frame))

    def test_a_bad_frame_invents_nothing(self) -> None:
        for track in (NOW["Giro_calmo_0"], NOW["Giro_medio_1"], make_throw(**UP), make_throw(**SIDE)):
            clean = analyze_track(track)
            for bad, kind in ((repeat, "quadro_repetido"), (flatten, "tamanho_zero")):
                for frame in (2, 7, 12):
                    report = analyze_track(bad(track, frame))
                    self.assertLessEqual(alerts(report) - alerts(clean), {kind}, (track.name, kind, frame))
                    self.assertGreater(report.overall_score, clean.overall_score - 3.0)

    def test_mending_keeps_time_and_numbering(self) -> None:
        track = make_throw(**UP)
        fixed = mend(Take(repeat(flatten(track, 4), 9))).track
        np.testing.assert_array_equal(fixed.t, track.t)
        self.assertEqual(fixed.cut, track.cut)
        self.assertLess(float(norm(fixed.pos - track.pos).max()), 0.02 * track.size_m[0])
        # Ali a carta gira 58 graus por quadro: refazer erra uma fração disso
        self.assertLess(float(angle_between_quats(fixed.quats, track.quats).max()), 8.0)

    def test_a_long_stop_is_motion_and_stays(self) -> None:
        track = make_throw(**UP)
        for frame in range(8, 14):
            track = repeat(track, frame)
        take = Take(track)
        self.assertIs(mend(take), take)
        self.assertIn("quadro_repetido", alerts(analyze_track(track)))


class NoData(unittest.TestCase):
    def test_no_motion_measured_means_no_score(self) -> None:
        camera = make_throw().camera
        still, turn = np.zeros((12, 3)), np.eye(3)[None].repeat(12, axis=0)
        for track in (
            MotionTrack("x_x_0", np.arange(12) / 60.0, still, turn, camera=camera),
            MotionTrack("x_x_0", np.arange(12) / 60.0, still, turn),
            MotionTrack("x_x_0", np.arange(2) / 60.0, np.array([[0.0, 0.0, 0.0], [1.0, 0.0, 0.0]]), turn[:2], camera=camera),
        ):
            report = analyze_track(track)
            self.assertIsNone(report.overall_score)
            self.assertTrue(any("Sem nota geral" in note for note in report.notes))

    def test_a_drag_alone_is_not_a_flight(self) -> None:
        """O objeto que ninguém tirou do lugar tem passagem medida, mas não tem voo: não vale 100."""
        track = MotionTrack("x_x_0", np.arange(20) / 60.0, np.zeros((20, 3)), np.eye(3)[None].repeat(20, axis=0), cut=8, camera=make_throw().camera)
        report = analyze_track(track)
        self.assertIsNone(report.overall_score)
        self.assertTrue(any("nenhum pilar do voo" in note for note in report.notes))

    def test_the_report_says_how_it_was_recorded(self) -> None:
        clean = make_throw(**UP)
        for extra, words in (({"mira_forcada": True, "mira_do_jogo": 2}, "o jogo daria no slot 2"), ({"mira_forcada": True, "mira_do_jogo": -1}, "devolveria a carta a mao"),
                             ({"tempo_mexido": {"parado": 11, "outro_ritmo": 0}}, "parou o tempo por 11 quadros")):
            notes = analyze_track(replace(clean, meta={**clean.meta, **extra})).notes
            self.assertTrue(any(words in note for note in notes), notes)
        self.assertFalse(any("ogo" in note and "slot" in note for note in analyze_track(clean).notes))

    def test_not_a_number_is_refused_everywhere(self) -> None:
        clean = make_throw(**UP)
        n = len(clean)
        for name, value in (("corpo", np.ones((n, 2))), ("bend", np.zeros(n)), ("finger", np.zeros((n, 2))), ("px", np.zeros((n, 2)))):
            value[3] = np.nan
            with self.assertRaisesRegex(ValueError, "nao e numero"):
                replace(clean, **{name: value})
        with self.assertRaisesRegex(ValueError, "pose_final"):
            replace(clean, end_base=np.zeros((3, 3)))


class OneContact(unittest.TestCase):
    """O pouso, as fases, o relatório e as imagens falam do mesmo contato."""

    def test_a_card_that_slides_has_already_landed(self) -> None:
        for slip in (0.02, 0.1):
            track = make_throw(defects={"slip": slip})
            take, report = Take(track), analyze_track(track)
            self.assertEqual(take.contact, find_touch(track).index)
            self.assertAlmostEqual(report.contact_s, find_touch(track).time, 9)
            self.assertAlmostEqual(report.contact_s - track.release_time, report.measures["contacts_weight"]["contact_s"], 6)
            self.assertAlmostEqual(take.phases["contato"][0], Take(make_throw()).phases["contato"][0], 6)
            self.assertIn("escorrega", alerts(report))

    def test_thrown_up_to_a_shelf(self) -> None:
        """Sai de baixo, passa por cima e pousa no meio: a altura do arraste não diz de que lado ele vem."""
        n, cut = 45, 11
        t = np.arange(n) / 60.0
        u = np.clip((np.arange(n) - (cut - 1)) / 30.0, 0.0, 1.0)
        z = np.where(np.arange(n) < cut, 0.2 + 1.17 * np.arange(n) / (cut - 1), 1.37 + 1.6 * u - 1.97 * u ** 2)
        pos = np.stack((np.concatenate((np.zeros(cut - 1), 3.0 * u[cut - 1:])), np.zeros(n), z), axis=1)
        track = MotionTrack("Vaso_x_1", t, pos, np.eye(3)[None].repeat(n, axis=0), cut=cut, stretch_mode="volume", end_pos=pos[-1], end_base=np.eye(3))
        self.assertEqual(find_touch(track).index, cut - 1 + 30)
        self.assertFalse(alerts(analyze_track(track)) & {"gira_no_slot", "escorrega"})


class SameEverywhere(unittest.TestCase):
    def test_the_clock_does_not_matter(self) -> None:
        rng = np.random.default_rng(5)
        for _ in range(12):
            track = make_throw(defects={"recoil": 90.0}, **random_gesture(rng))
            scores = [analyze_track(replace(track, t=track.t + start)).overall_score for start in (0.0, 0.37, 1234.5)]
            self.assertLess(max(scores) - min(scores), 0.05)

    def test_a_leap_is_one_frame_at_any_rate(self) -> None:
        for spec in (UP, SIDE):
            for fps in (24.0, 30.0, 60.0, 120.0):
                track = make_throw(fps=fps, defects={"teleport": 650.0}, **spec)
                report = analyze_track(track)
                self.assertIn("teletransporte", alerts(report), (spec, fps))

    def test_slow_recording_does_not_claim_what_it_cannot_see(self) -> None:
        for track in OLD.values():
            for issue in analyze_track(track.resampled(30.0)).issues:
                if issue.kind == "teletransporte_a_30_fps":
                    self.assertNotIn("A 60 elas se ligam", issue.detail)

    def test_without_camera_direction_and_pace_do_not_weigh(self) -> None:
        for name in ("Giro_rapido_0", "Giro_rapido_1"):
            report = analyze_track(replace(NOW[name], camera=None, px=None))
            self.assertFalse(alerts(report) & {"quebra_de_direcao", "velocidade_solta_do_gesto", "tranco_de_aceleracao"})
            found = [i for i in report.issues if i.kind == "quebra_de_direcao"]
            self.assertTrue(found and all("nao pesa" in i.detail for i in found))

    def test_without_camera_nobody_talks_of_pixels(self) -> None:
        """No mundo a medida é em metros: "94612 px/s" de uma tela que não existe não ajuda ninguém."""
        tracks = [*OLD.values(), *NOW.values()] + [make_throw(defects={k: v}) for k, v in (("recoil", 150.0), ("teleport", 500.0), ("corner", 200.0), ("position", 120.0))]
        seen = set()
        for track in tracks:
            for issue in analyze_track(replace(track, camera=None, px=None, finger=None, trails=None)).issues:
                seen.add(issue.kind)
                for text in (issue.detail, issue.metadata["cause"], issue.metadata["change"]):
                    self.assertNotRegex(text, r"\d\)? px", issue.kind)
        self.assertLess({"tranco_para_tras", "velocidade_solta_do_gesto", "troca_de_forma", "pulo_de_posicao", "arranco"}, seen)


class Order(unittest.TestCase):
    """Defeito maior nunca dá nota melhor: um acontecimento pesa uma vez, pela leitura mais grave."""

    def test_the_score_falls_as_the_defect_grows(self) -> None:
        for defect, sizes in (("teleport", (150.0, 300.0, 450.0, 700.0)), ("recoil", (30.0, 60.0, 90.0, 140.0, 200.0)), ("spin_reverse", (5.0, 15.0, 40.0))):
            for spec in (UP, SIDE):
                scores = [analyze_track(make_throw(defects={defect: size}, **spec)).overall_score for size in sizes]
                rise = max(b - a for a, b in zip(scores, scores[1:]))
                self.assertLess(rise, 1.0, (defect, spec, scores))

    def test_the_event_keeps_its_own_measure(self) -> None:
        report = analyze_track(make_throw(defects={"teleport": 420.0}, **UP))
        leap = next(i for i in report.alerts if i.kind == "teletransporte")
        peak = next(i for i in report.issues if i.kind == "pico_isolado")
        self.assertEqual(peak.metadata["reflex_of"], "teletransporte")
        self.assertLess(leap.metadata["own_score"], leap.score)

    def test_first_step_from_rest_is_one_thing(self) -> None:
        """O primeiro passo de uma carta parada passa do limite: tem de haver um alerta com o nome certo, seja pulo ou arranque."""
        clean = make_throw(gesture=(0.0, 0.0))
        i, wide = clean.cut, clean.size_m[0] * float(clean.size[clean.cut])
        for share in (0.0, 0.4, 0.7, 1.0):
            size, fade = 0.17 * wide, np.linspace(1.0, 0.0, len(clean) - i) ** 2
            jump = share * fade + (1.0 - share) * np.minimum(np.arange(1, len(fade) + 1), 3) * fade
            pos = clean.pos.copy()
            pos[i:, 0] += size * jump
            found = alerts(analyze_track(replace(clean, pos=pos, px=None)))
            self.assertTrue(found & {"pulo_de_posicao", "velocidade_solta_do_gesto"}, (share, found))


if __name__ == "__main__":
    unittest.main(verbosity=2)
