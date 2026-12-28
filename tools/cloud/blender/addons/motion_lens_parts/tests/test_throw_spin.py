"""Giro (spin.py), pouso (landing.py), higiene (hygiene.py) e contrato (contract.py). Python puro.

    python -X utf8 test_throw_spin.py

A numeração é a dos testes obrigatórios do criador.
"""
from __future__ import annotations

import copy
from dataclasses import replace
import json
import os
import re
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))

from motion_lens_parts.models import SEVERITY_INFO  # noqa: E402
from motion_lens_parts.scoring import compute_scores  # noqa: E402
from motion_lens_parts.throw.analyze import analyze_track, mark_reflexes  # noqa: E402
from motion_lens_parts.throw.contract import check_throw_contract, load_contract  # noqa: E402
from motion_lens_parts.throw.hygiene import analyze_hygiene  # noqa: E402
from motion_lens_parts.throw.landing import analyze_landing, find_touch  # noqa: E402
from motion_lens_parts.throw.mathx import quat_axis, quat_to_matrix, wrap_deg  # noqa: E402
from motion_lens_parts.throw.result import PROFILE, Take, for_score  # noqa: E402
from motion_lens_parts.throw.spin import analyze_spin, read_turning  # noqa: E402
from motion_lens_parts.throw.synth import make_throw, random_gesture  # noqa: E402
from motion_lens_parts.throw.track import MotionTrack, load_tracks  # noqa: E402


OLD = load_tracks(os.path.join(HERE, "dados", "giro_antigo.json"))
NOW = load_tracks(os.path.join(HERE, "dados", "giro_jogo.json"))
MANY = load_tracks(os.path.join(HERE, "dados", "giro_varios_gestos.json"))      # o Giro de hoje, com a pose do slot declarada
DOCS = os.path.join(os.path.dirname(HERE), "docs")
EXAMPLE = os.path.join(DOCS, "contrato_giro.json")
PILLARS = (analyze_spin, analyze_landing, analyze_hygiene)

STRONG, SIDEWAYS = {"gesture": (0.0, -3300.0)}, {"gesture": (1500.0, -1500.0), "release_px": (430.0, 1310.0)}
AGAINST, WEAK = {"gesture": (1200.0, -1700.0), "slot": 0}, {"gesture": (-500.0, -900.0), "release_px": (600.0, 1250.0)}
RESTING = {"gesture": (0.0, 0.0), "release_px": (520.0, 1180.0)}
ALL = (STRONG, SIDEWAYS, AGAINST, WEAK, RESTING)


def heavy(result) -> list[str]:
    """Os alertas que pesam na nota; aviso fica de fora."""
    return sorted(i.kind for i in result.issues if i.severity != SEVERITY_INFO)


def only(result, kind: str):
    found = [i for i in result.issues if i.kind == kind]
    if len(found) != 1:
        raise AssertionError(f"{len(found)} alertas '{kind}' em vez de 1: {[i.detail for i in result.issues]}")
    return found[0]


def note(track, contract=None) -> float:
    """O que estes pilares deixam na nota geral, com os outros limpos."""
    take = Take(track, contract=contract)
    issues = mark_reflexes([i for func in PILLARS + (check_throw_contract,) for i in func(take).issues])
    return compute_scores(for_score(issues), int(round(track.flight_duration * 24)), PROFILE)[0]


def without(track, keep) -> MotionTrack:
    """A gravação só com as amostras de `keep` (índices)."""
    keep = np.asarray(keep)
    pick = lambda v: None if v is None else np.asarray(v)[keep]  # noqa: E731
    return replace(
        track, t=track.t[keep], pos=track.pos[keep], base=track.base[keep], cut=int(np.sum(keep < track.cut)),
        corpo=pick(track.corpo), bend=pick(track.bend), finger=pick(track.finger), px=pick(track.px),
    )


def changed(track, **channels) -> MotionTrack:
    """Uma cópia com canais trocados; a tela é refeita pela câmera quando o lugar muda."""
    return replace(track, **{"px": None, **channels})


def scaled(track, k: float) -> MotionTrack:
    """O mesmo lançamento de um objeto `k` vezes maior, num mundo `k` vezes maior."""
    cam = replace(track.camera, origin=track.camera.origin * k)
    return replace(track, pos=track.pos * k, base=track.base * k, camera=cam, px=None, end_pos=track.end_pos * k, end_base=track.end_base * k)


class Spin(unittest.TestCase):
    def test_1_old_giro(self):
        """O Giro com os 6 defeitos: o giro quase para no meio de todos os 9, no mesmo quadro."""
        for name, tr in OLD.items():
            out = analyze_spin(Take(tr))
            stop = only(out, "giro_para")
            self.assertIn(stop.metadata["flight_frame"], (12, 13, 14), name)
            self.assertTrue(0.05 < stop.metadata["measured"] < 0.15, name)
            self.assertGreater(out.measures["peak_deg_per_frame"], 85.0)
            self.assertIn("ilusao_da_roda", heavy(out))

    def test_todays_giro_has_no_break(self):
        for name, tr in NOW.items():
            out = analyze_spin(Take(tr))
            self.assertEqual(heavy(out), [], name)
            self.assertAlmostEqual(abs(out.measures["turns"]), round(out.measures["turns"]), delta=0.25, msg=name)

    def test_planted_stop(self):
        for gesture in ALL:
            out = analyze_spin(Take(make_throw(defects={"spin_stop": 1.0}, **gesture)))
            # Quem saiu torto da mão se endireita enquanto o giro está parado: aí ele chega a voltar uns graus
            broke = [i for i in out.issues if i.kind in ("giro_para", "giro_volta")]
            self.assertEqual(len(broke), 1, gesture)
            self.assertTrue(8 <= broke[0].metadata["flight_frame"] <= 14, broke[0].detail)

    def test_release_defects_belong_to_the_handoff(self):
        for defect in ({"rotation": 25.0}, {"spin_rate": 1500.0}, {"spin_reverse": 60.0}):
            for gesture in (STRONG, SIDEWAYS, AGAINST):
                self.assertEqual(heavy(analyze_spin(Take(make_throw(defects=defect, **gesture)))), [], (defect, gesture))

    def test_jump_in_flight(self):
        """Um quarto de volta a mais em um quadro: a favor do giro é pulo, contra ele é volta. Um alerta só, no quadro certo."""
        for tr, way in ((make_throw(**STRONG), -1.0), (NOW["Giro_rapido_1"], 1.0)):
            for degrees, kind in ((90.0 * way, "giro_pula"), (-90.0 * way, "giro_volta")):
                base = tr.base.copy()
                base[tr.cut + 11:] = base[tr.cut + 11:] @ quat_to_matrix(quat_axis([0.0, 0.0, 1.0], degrees))
                out = analyze_spin(Take(changed(tr, base=base)))
                self.assertEqual(heavy(out), [kind], degrees)
                self.assertEqual(only(out, kind).metadata["flight_frame"], 12)

    def test_stretch_does_not_fool_it(self):
        """Ortogonalizar a matriz erra o giro quando há esticão; separar o esticão, não."""
        t = np.arange(31) / 60.0
        true = 24.0 * np.arange(31)                                       # 24 graus por quadro, sempre
        pull = np.diag([1.0, 1.6, 1.0])                                   # esticada sempre no mesmo rumo do mundo
        base = pull @ quat_to_matrix(quat_axis([0.0, 0.0, 1.0], true))
        tr = MotionTrack("Esticada_x_1", t, np.linspace([0, 0, 1], [0, 3, 1], 31), base)
        naive = np.abs(wrap_deg(np.diff(np.degrees(np.arctan2(base[:, 1, 0], base[:, 0, 0]))))) - 24.0
        ours = np.abs(read_turning(tr.t, tr.quats).steps[:, 0]) - 24.0
        self.assertGreater(np.abs(naive).max(), 8.0)                      # Gram-Schmidt a partir da largura
        # A rotação polar oscila em volta da verdadeira porque girar e esticar deixam de ser separáveis; bem menos
        self.assertLess(np.abs(ours).max(), 0.6 * np.abs(naive).max())
        # O caso do jogo: o esticão é aplicado à carta, no plano dela. Aí a separação é exata
        inner = quat_to_matrix(quat_axis([0.0, 0.0, 1.0], true)) @ np.array([[1.1, 0.25, 0.0], [0.25, 0.9, 0.0], [0.0, 0.0, 1.0]])
        exact = MotionTrack("Esticada_y_1", t, tr.pos, inner)
        self.assertLess(np.abs(np.abs(read_turning(t, exact.quats).steps[:, 0]) - 24.0).max(), 1e-6)

    def test_6_q_and_minus_q(self):
        for tr in (*NOW.values(), *OLD.values(), make_throw(**SIDEWAYS)):
            flip = tr.quats * np.where(np.arange(len(tr)) % 2, -1.0, 1.0)[:, None]
            np.testing.assert_allclose(read_turning(tr.t, flip).steps, read_turning(tr.t, tr.quats).steps, atol=1e-9)
            twin = replace(tr)
            twin.__dict__["quats"] = flip                                  # como se a gravação alternasse o sinal
            a, b = analyze_spin(Take(tr)), analyze_spin(Take(twin))
            self.assertEqual([i.detail for i in a.issues], [i.detail for i in b.issues], tr.name)

    def test_wheel_only_weighs_at_60(self):
        out = analyze_spin(Take(make_throw(turns=2, **STRONG)))
        self.assertEqual(only(out, "ilusao_da_roda").severity, SEVERITY_INFO)      # só a 30 FPS
        self.assertIn("ilusao_da_roda", heavy(analyze_spin(Take(make_throw(turns=4, **STRONG)))))

    def test_8_no_data_no_score(self):
        t = np.arange(24) / 60.0
        pos, still = np.linspace([0.0, 0.0, 1.0], [1.0, 2.0, 0.0], 24), np.repeat(np.eye(3)[None], 24, axis=0)
        self.assertIn("nao gira", analyze_spin(Take(MotionTrack("Parada_x_1", t, pos, still))).reason)
        self.assertIn("3 quadros", analyze_spin(Take(MotionTrack("Curta_x_1", t[:3], pos[:3], still[:3]))).reason)


class Landing(unittest.TestCase):
    def test_final_pose(self):
        good = make_throw(**STRONG)
        out = analyze_landing(Take(good))
        self.assertEqual(out.issues, [])
        self.assertLess(out.measures["final_position_error_m"], 1e-9)
        for error in (0.004, 0.05):
            wrong = only(analyze_landing(Take(make_throw(defects={"final": error}, **STRONG))), "pose_final_errada")
            self.assertAlmostEqual(wrong.metadata["measured"], error, places=5)
        done = np.arange(len(good)) >= find_touch(good).index
        for change, channel in ((quat_to_matrix(quat_axis([0.0, 0.0, 1.0], 2.0)), "rotacao"), (1.05 * np.eye(3), "tamanho")):
            base = good.base.copy()
            base[done] = base[done] @ change
            self.assertEqual(only(analyze_landing(Take(changed(good, base=base))), "pose_final_errada").bone, channel)

    def test_no_declared_slot_proves_nothing(self):
        out = analyze_landing(Take(replace(make_throw(**STRONG), end_pos=None, end_base=None)))
        self.assertIsNone(out.measures["final_position_error_m"])
        self.assertTrue(any("nao declara" in n for n in out.notes))

    def test_10_todays_giro_ends_exact(self):
        self.assertEqual(len(MANY), 15)
        for name, tr in MANY.items():
            out = analyze_landing(Take(tr))
            self.assertEqual(heavy(out), [], name)
            m = out.measures
            self.assertLess(max(m["final_position_error_m"], m["final_edge_error_m"], m["slip_m"]), 1e-4, name)
            self.assertLess(m["final_rotation_error_deg"], 0.01, name)
            self.assertAlmostEqual(m["contact_s"], 0.389, delta=0.005)

    def test_planted_defects(self):
        for gesture in ALL:
            slip = only(analyze_landing(Take(make_throw(defects={"slip": 0.12}, **gesture))), "escorrega")
            self.assertAlmostEqual(slip.metadata["measured"], 0.12, delta=0.02)
            self.assertIn("para_no_ar", heavy(analyze_landing(Take(make_throw(defects={"stall": 1.0}, **gesture)))))

    def test_turning_after_contact(self):
        tr = make_throw(**STRONG)
        late = np.clip(1.0 - (tr.t - tr.t[find_touch(tr).index]) / 0.1, 0.0, 1.0) * (np.arange(len(tr)) >= find_touch(tr).index)
        out = analyze_landing(Take(changed(tr, base=quat_to_matrix(quat_axis([0.0, 0.0, 1.0], 20.0 * late)) @ tr.base)))
        self.assertAlmostEqual(only(out, "gira_no_slot").metadata["measured"], 20.0, delta=1.0)

    def test_old_giro_brakes(self):
        self.assertTrue(all("chega_freando" in heavy(analyze_landing(Take(tr))) for tr in OLD.values()))

    def test_8_cut_before_the_landing(self):
        for tr in (make_throw(**STRONG), NOW["Giro_rapido_1"], replace(make_throw(**STRONG), end_pos=None, end_base=None)):
            short = without(tr, range(tr.cut + 15))
            self.assertIn("antes do pouso", analyze_landing(Take(short)).reason)
            result = analyze_landing(Take(short))
            self.assertIsNone(analyze_track(short).category_scores[result.category].score)

    def test_small_object(self):
        """Uma carta de 1 cm pousa no mesmo instante que uma de 1 m: a régua do contato é o tamanho dela."""
        tr = make_throw(**STRONG)
        for k in (0.01, 100.0):
            small = scaled(tr, k)
            self.assertEqual(find_touch(small).index, find_touch(tr).index)
            self.assertAlmostEqual(find_touch(small).time, find_touch(tr).time, places=6)


class Hygiene(unittest.TestCase):
    def test_clean_data(self):
        for tr in (*OLD.values(), *NOW.values(), *MANY.values()):
            out = analyze_hygiene(Take(tr))
            self.assertEqual((out.issues, out.reason), ([], ""), tr.name)
            self.assertLess(out.measures["screen_error_px"], 0.01)

    def test_style_is_not_a_data_problem(self):
        """Achatar 40% no pouso e esticar no voo não são defeito quando ninguém prometeu o contrário."""
        tr = make_throw(**STRONG)
        self.assertGreater(tr.stretch[tr.cut:].max(), 1.3)
        self.assertEqual(analyze_hygiene(Take(tr)).issues, [])

    def _frozen(self, tr, frames) -> MotionTrack:
        again = np.arange(len(tr))
        for f in frames:
            again[tr.cut + f - 1] = again[tr.cut + f - 2]
        pick = lambda v: None if v is None else np.asarray(v)[again]  # noqa: E731
        return changed(tr, pos=tr.pos[again], base=tr.base[again], corpo=pick(tr.corpo), bend=pick(tr.bend))

    def test_repeated_frame(self):
        for gesture in ALL:
            issue = only(analyze_hygiene(Take(self._frozen(make_throw(**gesture), [9]))), "quadro_repetido")
            self.assertEqual((issue.metadata["flight_frame"], issue.metadata["measured"]), (9, 1))
            self.assertNotEqual(issue.severity, SEVERITY_INFO)
        two = only(analyze_hygiene(Take(self._frozen(NOW["Giro_rapido_1"], [9, 10]))), "quadro_repetido")
        self.assertEqual(two.metadata["measured"], 2)
        half = only(analyze_hygiene(Take(self._frozen(make_throw(**STRONG), [4, 6, 8, 10, 12]))), "quadro_repetido")
        self.assertIn("a cada 2", half.metadata["cause"])

    def test_rest_is_not_a_repeated_frame(self):
        """Assentada no slot, ou ainda na mão parada, a carta repete quadros à vontade."""
        tr = make_throw(**RESTING)
        self.assertGreater(np.sum(np.all(np.diff(tr.pos, axis=0) == 0.0, axis=1)), 10)
        self.assertEqual(analyze_hygiene(Take(tr)).measures["repeated_frames"], [])

    def test_time_gap(self):
        tr = make_throw(**STRONG)
        lost = [i for i in range(len(tr)) if i not in (tr.cut + 8, tr.cut + 9)]
        out = analyze_hygiene(Take(without(tr, lost)))
        self.assertAlmostEqual(only(out, "buraco_no_tempo").metadata["measured"], 0.05, places=5)
        self.assertIn("Faltam 2 quadros entre voo+8 e voo+9", out.issues[0].detail)

    def test_mirrored_and_empty_matrix(self):
        tr = make_throw(**STRONG)
        for factor, kind in ((-1.0, "matriz_espelhada"), (0.0, "tamanho_zero")):
            base = tr.base.copy()
            base[tr.cut + 5:tr.cut + 8, :, 0] *= factor
            issue = only(analyze_hygiene(Take(changed(tr, base=base))), kind)
            self.assertEqual((issue.metadata["flight_frame"], issue.metadata["measured"]), (6, 3))

    def test_screen_off_camera(self):
        tr = make_throw(**STRONG)
        there = np.asarray(tr.px)
        off = only(analyze_hygiene(Take(replace(tr, px=there + [12.0, 0.0]))), "tela_nao_bate")
        self.assertAlmostEqual(off.metadata["measured"], 12.0, places=3)
        late = only(analyze_hygiene(Take(replace(tr, px=np.concatenate((there[:1], there[:-1]))))), "tela_nao_bate")
        self.assertIn("um quadro atrasado", late.metadata["cause"])

    def test_deformation_outside_the_windows(self):
        tr = make_throw(**STRONG)
        inside = {"deformacao": {"stretch": [0.0, 0.35], "squash": [0.38, 0.57]}}
        self.assertEqual(analyze_hygiene(Take(tr, contract=inside)).issues, [])
        issue = only(analyze_hygiene(Take(tr, contract={"deformacao": {"stretch": [0.0, 0.35]}})), "deformacao_fora_da_janela")
        self.assertAlmostEqual(issue.metadata["measured"], 0.4, delta=0.1)
        self.assertGreaterEqual(issue.metadata["t"] - tr.release_time, 0.385)


class ThrowContract(unittest.TestCase):
    def setUp(self):
        self.data = load_contract(EXAMPLE)

    def test_document_shows_the_real_file(self):
        with open(os.path.join(DOCS, "CONTRATO_ARREMESSO.md"), encoding="utf-8") as handle:
            block = re.search(r"```json\n(\{.*?\n\})\n```", handle.read(), re.S)
        self.assertEqual(json.loads(block.group(1)), self.data)

    def test_todays_giro_keeps_it(self):
        for name, tr in NOW.items():
            take = Take(tr, contract=self.data)
            out = check_throw_contract(take)
            self.assertEqual((out.issues, out.reason), ([], ""), name)
            self.assertEqual(set(out.measures["checked"]), {"passagem", "voo", "mergulho", "contato", "smear", "squash", "pose_final"})
            self.assertEqual(analyze_hygiene(take).issues, [], name)

    def test_broken_promises(self):
        tr = NOW["Giro_rapido_1"]

        def kinds(**parts):
            return [(i.kind, i.bone) for i in check_throw_contract(Take(tr, contract={**self.data, **parts})).issues]

        self.assertEqual(kinds(fases={"contato": [0.30, 0.30]}), [("contrato_janela", "contato")])
        self.assertEqual(kinds(deformacao={"stretch": [0.355, 0.36]}), [("contrato_deformacao", "esticao")])
        poses = copy.deepcopy(self.data["pose_final"])
        poses[1]["pos"][0] += 0.02
        self.assertEqual(kinds(pose_final=poses), [("contrato_pose", "pouso")])
        turned = {"pos": [0.0, 0.04, 0.94], "base": [1, 0, 0, 0, 0, 1, 0, -1, 0]}
        self.assertEqual(kinds(pose_final=turned), [("contrato_pose", "pouso")])

    def test_slower_throw_breaks_the_windows(self):
        out = check_throw_contract(Take(make_throw(flight_s=0.55, **STRONG), contract={**self.data, "pose_final": []}))
        self.assertIn(("contrato_janela", "contato"), [(i.kind, i.bone) for i in out.issues])

    def test_limits_come_from_it(self):
        self.assertEqual(Take(NOW["Giro_calmo_0"], contract={"limites": {"contact_slip_m": 0.02}}).limits["contact_slip_m"], 0.02)

    def test_8_nothing_to_check(self):
        tr = NOW["Giro_calmo_0"]
        self.assertIn("Nenhum contrato", check_throw_contract(Take(tr)).reason)
        self.assertIn("so troca limites", check_throw_contract(Take(tr, contract={"limites": {"contact_slip_m": 0.02}})).reason)
        short = without(tr, range(tr.cut + 15))
        self.assertIn("Nada do contrato", check_throw_contract(Take(short, contract={"pose_final": self.data["pose_final"]})).reason)

    def test_badly_written(self):
        wrong = (
            ({"fase": {}}, "fase"), ({"fases": {"voos": [0, 1]}}, "voos"), ({"fases": {"voo": [0.3, 0.1]}}, "acaba antes"),
            ({"fases": {"voo": [0.3]}}, "2 numeros"), ({"fases": {"voo": ["0", 1]}}, "2 numeros"), ({"fases": []}, "objeto JSON"),
            ({"deformacao": {"derretida": [0, 1]}}, "derretida"), ({"limites": {"velocidade": 1}}, "velocidade"),
            ({"limites": {"contact_slip_m": "muito"}}, "muito"), ({"pose_final": {"pos": [0, 0, 0]}}, "pos e base"),
            ({"pose_final": {"pos": [0, 0, 0], "base": [0] * 9}}, "nao e a matriz"), ({"eixo_vertical": "X"}, "eixo_vertical"),
            ({"formato": "motion-lens.gesto"}, "formato"), ({"versao": 9}, "versao"), ([], "objeto JSON"),
        )
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "contrato.json")
            for data, clue in wrong:
                with open(path, "w", encoding="utf-8") as handle:
                    json.dump(data, handle)
                with self.assertRaises(ValueError, msg=data) as caught:
                    load_contract(path)
                self.assertIn(clue, str(caught.exception))
            with open(path, "w", encoding="utf-8") as handle:
                handle.write('{"fases": ')
            self.assertRaises(ValueError, load_contract, path)


class All(unittest.TestCase):
    def test_200_clean_gestures(self):
        rng = np.random.default_rng(23)
        for k in range(200):
            gesture = random_gesture(rng)
            take = Take(make_throw(name=f"Limpo_x_{k}", **gesture))
            for func in PILLARS:
                self.assertEqual(heavy(func(take)), [], (func.__name__, gesture))

    def test_5_same_note_at_any_rate(self):
        cases = [{}, {"spin_stop": 1.0}, {"slip": 0.05}, {"final": 0.004}, {"stall": 1.0}]
        for gesture in ALL:
            for defects in cases:
                notes = [note(make_throw(fps=fps, defects=defects, **gesture)) for fps in (30.0, 60.0, 120.0)]
                # Uma parada que cabe entre dois quadros a 30 FPS aparece mais rasa do que foi: isso a gravação não tem como dizer
                self.assertLessEqual(max(notes) - min(notes), 4.0 if "stall" in defects else 3.0, (gesture, defects, notes))
                self.assertLessEqual(abs(notes[1] - notes[2]), 1.0, (gesture, defects, notes))
        for tr in (*OLD.values(), *NOW.values()):
            notes = [note(tr), note(tr.resampled(120.0))]
            self.assertLessEqual(abs(notes[0] - notes[1]), 3.0, (tr.name, notes))

    def test_every_alert_teaches(self):
        takes = [Take(tr) for tr in OLD.values()] + [Take(make_throw(defects={d: v}, **STRONG)) for d, v in (("slip", 0.1), ("final", 0.02), ("stall", 1.0))]
        for take in takes:
            for issue in (i for func in PILLARS for i in func(take).issues):
                self.assertTrue(issue.metadata["cause"] and issue.metadata["change"], issue.kind)
                self.assertTrue((issue.detail + issue.metadata["cause"] + issue.metadata["change"]).isascii(), issue.kind)


if __name__ == "__main__":
    unittest.main(verbosity=2)
