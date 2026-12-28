"""Alertas e formatos que nenhuma outra suíte cobra: cada caso é um movimento montado à mão, com o defeito em lugar e tamanho sabidos.

    python -X utf8 test_throw_alerts.py
"""
from __future__ import annotations

from dataclasses import replace
import os
import re
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PARTS = os.path.dirname(HERE)
sys.path.insert(0, os.path.dirname(PARTS))

from motion_lens_parts.throw.alerts import ALERTS  # noqa: E402
from motion_lens_parts.throw.contract import check_throw_contract  # noqa: E402
from motion_lens_parts.throw.handoff import analyze_handoff  # noqa: E402
from motion_lens_parts.throw.hygiene import analyze_hygiene  # noqa: E402
from motion_lens_parts.throw.landing import analyze_landing  # noqa: E402
from motion_lens_parts.throw.mathx import quat_axis, quat_mul, quat_to_matrix, smoothstep  # noqa: E402
from motion_lens_parts.throw.result import Take  # noqa: E402
from motion_lens_parts.throw.spacing import analyze_spacing  # noqa: E402
from motion_lens_parts.throw.spin import analyze_spin  # noqa: E402
from motion_lens_parts.throw.sweep import sweep  # noqa: E402
from motion_lens_parts.throw.synth import make_throw  # noqa: E402
from motion_lens_parts.throw.track import MotionTrack, tracks_from_data, tracks_to_data  # noqa: E402

many = np.repeat                                        # many(valor, quantos quadros)


def ease(n: int) -> np.ndarray:
    """Quanto anda em cada um de `n` quadros quem sai do zero, corre e para macio; soma 1."""
    return np.diff(smoothstep(0.0, 1.0, np.linspace(0.0, 1.0, n + 1)))


def flight(steps, spin=None, flip=None, height=None, **more) -> MotionTrack:
    """Só o voo, a 60 por segundo e sem câmera: metros no eixo X e graus de giro e de virada em cada quadro."""
    add = lambda v: np.concatenate(([0.0], np.cumsum(np.zeros(len(steps)) if v is None else v)))  # noqa: E731
    n = len(steps) + 1
    turn = quat_mul(quat_axis([0.0, 0.0, 1.0], add(spin)), quat_axis([0.0, 1.0, 0.0], add(flip)))
    pos = np.stack((add(steps), np.zeros(n), np.linspace(1.0, 0.0, n) if height is None else height), axis=-1)
    return MotionTrack("Teste_x_1", np.arange(n) / 60.0, pos, quat_to_matrix(turn), **more)


def told(result) -> list[tuple[str, int]]:
    return [(i.kind, i.metadata["flight_frame"]) for i in result.issues]


class Rhythm(unittest.TestCase):
    def test_even_pace_is_silent(self) -> None:
        self.assertEqual(told(analyze_spacing(Take(flight(many(0.1, 24))))), [])

    def test_sudden_start_and_sudden_brake(self) -> None:
        """De 6 para 20 cm por quadro, e o contrário, no meio do voo."""
        for slow_first, kind, word in ((True, "arranco", "arranca"), (False, "freada_brusca", "freia de uma vez")):
            steps = np.concatenate((many(0.06, 12), many(0.20, 12)))
            out = analyze_spacing(Take(flight(steps if slow_first else steps[::-1])))
            self.assertEqual([i.kind for i in out.issues], [kind])
            issue = out.issues[0]
            self.assertAlmostEqual(issue.metadata["flight_frame"], 13, delta=1)
            self.assertTrue(2.0 < issue.metadata["measured"] < 0.20 / 0.06, issue.detail)
            self.assertIn(word, issue.detail)

    def test_peak_far_above_the_mean(self) -> None:
        steps = 0.03 + 0.25 * np.exp(-((np.arange(30) - 15) / 3.0) ** 2)
        out = analyze_spacing(Take(flight(steps)))
        self.assertEqual([i.kind for i in out.issues], ["pico_de_velocidade"])
        self.assertAlmostEqual(out.issues[0].metadata["flight_frame"], 16, delta=1)
        self.assertAlmostEqual(out.issues[0].metadata["measured"], steps.max() / steps.mean(), delta=0.6)      # a ferramenta alisa o pico


class Spin(unittest.TestCase):
    GO = many(0.1, 24)

    def test_smooth_spin_is_silent(self) -> None:
        for flip in (None, 180.0 * np.concatenate((np.zeros(4), ease(16), np.zeros(4)))):
            self.assertEqual(told(analyze_spin(Take(flight(self.GO, 360.0 * ease(24), flip)))), [])

    def test_spin_that_starts_or_stops_at_once(self) -> None:
        soft = 20.0 * smoothstep(0.0, 1.0, np.linspace(1.0, 0.1, 10))
        cut = np.concatenate((many(0.0, 6), many(20.0, 8), soft))
        for spin, word, frame in ((cut, "arranca", 8), (cut[::-1], "freia", 20)):
            out = analyze_spin(Take(flight(self.GO, spin)))
            self.assertEqual([i.kind for i in out.issues], ["giro_sem_curva"], word)
            self.assertIn(word, out.issues[0].detail)
            self.assertAlmostEqual(out.issues[0].metadata["flight_frame"], frame, delta=1)
            self.assertAlmostEqual(out.issues[0].metadata["measured"], 1.0, delta=0.05)

    def test_flip_that_starts_at_once_moves_the_axis(self) -> None:
        """A carta gira macio e vira de costas em 3 quadros, sem entrada nem saída: o eixo muda uns 70 graus."""
        flip = np.concatenate((many(0.0, 10), many(60.0, 3), many(0.0, 11)))
        out = analyze_spin(Take(flight(self.GO, 360.0 * ease(24), flip)))
        self.assertEqual(told(out), [("eixo_pula", 12)])
        self.assertAlmostEqual(out.issues[0].metadata["measured"], 70.0, delta=3.0)

    def test_spin_against_the_side_is_only_a_notice(self) -> None:
        """Slot da direita: para lá a carta gira no horário (graus negativos)."""
        for way, kinds in ((1.0, ["sentido_errado"]), (-1.0, [])):
            out = analyze_spin(Take(flight(self.GO, way * 360.0 * ease(24), meta={"lado_do_slot": 1})))
            self.assertEqual([i.kind for i in out.issues], kinds)
            self.assertEqual(out.measures["sense_follows_side"], not kinds)
        for issue in analyze_spin(Take(flight(self.GO, 360.0 * ease(24), meta={"lado_do_slot": 1}))).issues:
            self.assertEqual(issue.severity, "INFO")


class Handoff(unittest.TestCase):
    def test_flight_that_undoes_the_spin_of_the_hand(self) -> None:
        """Na mão a carta gira a 300 graus/s para um lado; solta, gira direto para o outro, sem se enrolar."""
        track = make_throw(gesture=(0.0, -3300.0), spin_rate=-300.0, defects={"spin_rate": 600.0})
        found = [i for i in analyze_handoff(Take(track)).issues if i.kind == "giro_solto"]
        self.assertEqual(len(found), 1)
        self.assertIn("O giro troca de sentido ao soltar: na mao a carta girava no horario", found[0].detail)
        self.assertEqual(found[0].metadata["flight_frame"], 1)
        self.assertAlmostEqual(found[0].metadata["measured"], 20.0, delta=0.5)      # o que ela giraria em 80 ms, menos o fim da janela


class Landing(unittest.TestCase):
    def hover(self, still: int):
        height = np.concatenate((many(1.0, 11 + still), np.linspace(1.0, 0.0, 10)[1:], many(0.0, 6)))
        steps = np.concatenate((many(0.1, 10), many(0.0, still), many(0.05, 9), many(0.0, 6)))
        return analyze_landing(Take(flight(steps, np.concatenate((many(12.0, 19 + still), many(0.0, 6))), height=height)))

    def test_center_that_waits_in_the_air_while_it_spins(self) -> None:
        for still, severity in ((3, "INFO"), (11, "MEDIO")):
            found = self.hover(still).issues
            self.assertEqual([(i.kind, i.severity) for i in found], [("paira_no_ar", severity)])
            self.assertAlmostEqual(found[0].metadata["measured"], still / 60.0, delta=1.0 / 60.0)
            self.assertTrue(11 <= found[0].metadata["flight_frame"] <= 11 + still)

    def test_contact_speed_is_the_one_of_the_last_step(self) -> None:
        """9 quadros de queda reta: 1 m para baixo e 5 cm por quadro para a frente."""
        speed = 60.0 * float(np.hypot(1.0 / 9.0, 0.05))
        self.assertAlmostEqual(self.hover(3).measures["contact_speed_m_s"], speed, places=6)


class Contract(unittest.TestCase):
    TRACK = make_throw(gesture=(0.0, -3300.0))

    def check(self, **parts):
        return check_throw_contract(Take(self.TRACK, contract={"formato": "motion-lens.contrato", "versao": 1, **parts}))

    def test_each_edge_has_one_frame_of_slack(self) -> None:
        """Contato medido no meio da janela, um pouco fora dela e longe dela, dos dois lados."""
        at = self.check(fases={"contato": [0.0, 9.0]}).measures["phases_s"]["contato"][0]
        for start, end, breaks in ((-0.1, 0.1, 0), (0.012, 0.1, 0), (-0.1, -0.012, 0), (0.022, 0.1, 1), (-0.1, -0.022, 1)):
            out = self.check(fases={"contato": [at + start, at + end]})
            self.assertEqual(len(out.issues), breaks, (start, end))

    def test_promised_shape_may_be_a_frame_late(self) -> None:
        """A janela do esticão começa e acaba com um quadro de folga: a carta só deforma ali por perto."""
        base = quat_to_matrix(np.tile([1.0, 0.0, 0.0, 0.0], (30, 1)))
        corpo = np.ones((30, 2))
        corpo[10] = (0.8, 1.25)                         # um quadro só, aos 167 ms
        track = MotionTrack("Teste_x_1", np.arange(30) / 60.0, np.linspace([0, 0, 1], [1, 0, 0], 30), base, corpo=corpo)
        for window, breaks in (([0.16, 0.18], 0), ([0.18, 0.20], 0), ([0.13, 0.155], 0), ([0.19, 0.20], 1), ([0.10, 0.14], 1)):
            out = check_throw_contract(Take(track, contract={"deformacao": {"stretch": window}}))
            self.assertEqual(len(out.issues), breaks, window)

    def test_several_windows_for_one_shape(self) -> None:
        out = self.check(deformacao={"stretch": [[0.0, 0.1], [0.15, 0.30]]})
        self.assertEqual((out.issues, out.measures["checked"].count("stretch")), ([], 2))

    def test_slot_the_contract_does_not_know(self) -> None:
        pose = {"pos": [0.0, 0.04, 0.94], "base": [-1, 0, 0, 0, 0, -1, 0, -1, 0]}
        take = Take(replace(self.TRACK, meta={**self.TRACK.meta, "slot": 7}), contract={"pose_final": [pose, pose], "fases": {"voo": [0.0, 9.0]}})
        out = check_throw_contract(take)
        self.assertTrue(any("slot 7" in n for n in out.notes), out.notes)


class Format(unittest.TestCase):
    def test_trail_and_outline_survive_the_file(self) -> None:
        clean = make_throw()
        trails = [[[[float(i), 1.5], [2.0, float(i)]]] for i in range(len(clean))]
        outline = np.array([[-0.5, -0.7, 0.0], [0.5, -0.7, 0.0], [0.5, 0.7, 0.1], [-0.5, 0.7, 0.1]])
        for y_up in (False, True):
            back = tracks_from_data(tracks_to_data({"A_x_1": replace(clean, trails=trails, outline=outline)}, y_up))["A_x_1"]
            self.assertEqual(back.trails, trails)
            np.testing.assert_allclose(back.outline, outline, atol=1e-12)

    def test_old_file_with_pixels_no_camera_explains(self) -> None:
        """Sem câmera que sirva, ela fica de fora e a higiene diz por quê; um pilar sem dado nunca vale 100."""
        track, rng = make_throw(), np.random.default_rng(6)
        rows = tracks_to_data({"A_x_1": track}, y_up=True)["trilhas"]["A_x_1"]["quadros"]
        for row in rows:
            row["px"] = [float(v) for v in rng.uniform(0.0, 1000.0, 2)]
        back = tracks_from_data({"A_x_1": rows})["A_x_1"]
        self.assertIsNone(back.camera)
        self.assertTrue(any("nao achei uma camera parada" in n for n in analyze_hygiene(Take(back)).notes))


class Many(unittest.TestCase):
    def test_more_processes_give_the_same_answer(self) -> None:
        """Com 60 lançamentos ou mais a varredura reparte o trabalho: a resposta tem de ser a mesma."""
        tracks = {f"A_{n}_{n % 3}": make_throw(name=f"A_{n}_{n % 3}", slot=n % 3, defects={"rotation": 45.0} if n % 9 == 0 else {}) for n in range(60)}
        one, two = sweep(tracks, jobs=1), sweep(tracks, jobs=2)
        self.assertEqual(one, two)
        self.assertEqual(one["with_alerts"], 7)


class Named(unittest.TestCase):
    def test_every_alert_has_a_test(self) -> None:
        """Alerta novo sem teste que o cite pelo nome aparece aqui. (atraso_do_dedo é cobrado pelo canal, em test_throw_handoff.)"""
        text = ""
        for name in os.listdir(HERE):
            if name.startswith("test_throw_") and name.endswith(".py"):
                with open(os.path.join(HERE, name), encoding="utf-8") as handle:
                    text += handle.read()
        self.assertEqual([k for k in ALERTS if not re.search(rf"\b{k}\b", text)], [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
