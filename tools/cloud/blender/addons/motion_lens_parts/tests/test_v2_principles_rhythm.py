"""Suíte de testes unitários para `principles_bridge.py` e `rhythm_math.py` (sem bpy)."""
from __future__ import annotations

import math
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))
sys.dont_write_bytecode = True

from motion_lens_parts.models import SEVERITY_INFO, SEVERITY_MEDIUM  # noqa: E402
from motion_lens_parts.principles_bridge import (  # noqa: E402
    CATEGORY_PRINCIPLES,
    PRINCIPLE_FIX_MAP,
    compute_principles_score,
    principles_alerts_to_issues,
)
from motion_lens_parts.rhythm_math import (  # noqa: E402
    arc_breakdown_vector,
    compute_moving_hold_offsets,
    extract_ref_durations,
    quantize_drawings_map,
    remap_keys_to_ref_durations,
    slerp_quat,
)


class PrinciplesBridgeTests(unittest.TestCase):
    def test_fix_map_contains_expected_codes(self):
        expected = {
            "sem_antecipacao": ["fix_add_anticipation"],
            "parada_morta": ["fix_break_dead_stop"],
            "oscila_demais": ["fix_spacing_ease"],
            "tudo_junto": ["fix_stagger_timing"],
            "membros_espelhados": ["fix_stagger_timing"],
            "quadro_repetido": ["fix_remove_duplicate_hold"],
            "quina_no_arco": ["fix_arc_kink"],
            "quadro_fora_do_arco": ["fix_arc_kink"],
            "pausa_morta": ["fix_moving_hold"],
            "cadeia_em_bloco": ["fix_chain_overlap"],
            "ponta_lidera": ["fix_chain_overlap"],
            "membro_em_linha_reta": ["fix_arc_smooth"],
        }
        for code, fix_ids in expected.items():
            self.assertEqual(PRINCIPLE_FIX_MAP[code], fix_ids)
        self.assertIn("linha_rija", PRINCIPLE_FIX_MAP)

    def test_alerts_to_issues_conversion_and_filtering(self):
        result = {
            "quadros": [1, 48],
            "fps": 24.0,
            "alertas": [
                {
                    "tipo": "sem_antecipacao",
                    "nivel": "alerta",
                    "quadro": 10,
                    "ate": 14,
                    "segundo": 0.417,
                    "parte": "LeftArm",
                    "valor": 0.0,
                    "texto": "Sai sem preparo.",
                    "corrigir": "Recue o braço antes.",
                    "principio": "antecipacao",
                },
                {
                    "tipo": "linha_rija",
                    "nivel": "aviso",
                    "quadro": 20,
                    "ate": 25,
                    "segundo": 0.833,
                    "parte": "corpo",
                    "valor": 1.2,
                    "texto": "Corpo reto.",
                    "corrigir": "Incline a partir do quadril.",
                    "principio": "pose",
                },
            ],
        }
        issues_all = principles_alerts_to_issues(result, include_notices=True)
        self.assertEqual(len(issues_all), 2)

        first, second = issues_all
        self.assertEqual(first.category, CATEGORY_PRINCIPLES)
        self.assertEqual(first.severity, SEVERITY_MEDIUM)
        self.assertEqual(first.score, 2.5)
        self.assertEqual(first.bone, "LeftArm")
        self.assertEqual(first.frame, 10)
        self.assertEqual(first.frame_end, 14)
        self.assertEqual(first.fix_ids, ["fix_add_anticipation"])
        self.assertEqual(first.metadata["principio"], "antecipacao")
        self.assertEqual(first.metadata["codigo"], "sem_antecipacao")
        self.assertEqual(first.metadata["corrigir"], "Recue o braço antes.")
        self.assertEqual(first.metadata["raw"]["quadro"], 10)

        self.assertEqual(second.severity, SEVERITY_INFO)
        self.assertEqual(second.score, 0.5)
        self.assertEqual(second.bone, "Body")

        issues_no_notices = principles_alerts_to_issues(result, include_notices=False)
        self.assertEqual(len(issues_no_notices), 1)
        self.assertEqual(issues_no_notices[0].kind, "sem_antecipacao")

    def test_compute_principles_score_clean_alerts_and_unavailable(self):
        clean = {
            "quadros": [1, 48],
            "fps": 24.0,
            "medidas": {"antecipacao": {"acoes": []}, "pausas": {}, "arcos": {}, "pose": {}, "camera": {}},
            "alertas": [],
            "nao_avaliado": {},
        }
        clean_res = compute_principles_score(clean)
        self.assertEqual(clean_res["score"], 100.0)
        self.assertEqual(clean_res["alerta_count"], 0)
        self.assertEqual(clean_res["aviso_count"], 0)

        with_alerts = {
            "quadros": [1, 48],
            "fps": 24.0,
            "medidas": {"antecipacao": {"acoes": [1]}, "arcos": {"ok": 1}},
            "alertas": [
                {
                    "tipo": "quina_no_arco",
                    "nivel": "alerta",
                    "quadro": 12,
                    "ate": 16,
                    "parte": "LeftHand",
                    "texto": "Quina.",
                    "corrigir": "Suavize o arco.",
                    "principio": "arcos",
                },
                {
                    "tipo": "padrao_mecanico",
                    "nivel": "aviso",
                    "quadro": 5,
                    "ate": 20,
                    "parte": "",
                    "texto": "Padrão mecânico.",
                    "corrigir": "Varie.",
                    "principio": "antecipacao",
                },
            ],
            "nao_avaliado": {"camera": {"tudo": "sem câmera"}},
        }
        alert_res = compute_principles_score(with_alerts)
        self.assertIsNotNone(alert_res["score"])
        self.assertLess(alert_res["score"], 100.0)
        self.assertEqual(alert_res["alerta_count"], 1)
        self.assertEqual(alert_res["aviso_count"], 1)
        self.assertLess(alert_res["by_module"]["arcos"]["score"], 100.0)
        self.assertEqual(alert_res["by_module"]["antecipacao"]["score"], 100.0)
        self.assertIsNone(alert_res["by_module"]["camera"]["score"])

        all_unavailable = {
            "quadros": [1, 2],
            "fps": 24.0,
            "medidas": {},
            "alertas": [],
            "nao_avaliado": {
                "antecipacao": {"tudo": "curto"},
                "pausas": {"pausas": "curto"},
                "arcos": {"arcos": "curto"},
                "pose": {"linha_de_acao": "curto"},
                "camera": {"parte_ativa": "curto"},
            },
        }
        unavail_res = compute_principles_score(all_unavailable)
        self.assertIsNone(unavail_res["score"])
        for mod in ("antecipacao", "pausas", "arcos", "pose", "camera"):
            self.assertIsNone(unavail_res["by_module"][mod]["score"])


class RhythmMathTests(unittest.TestCase):
    def test_quantize_drawings_map_1s_2s_3s_and_protected(self):
        frames = list(range(1, 10))
        on_1s = quantize_drawings_map(frames, step=1)
        self.assertEqual(on_1s, {f: f for f in frames})

        on_2s = quantize_drawings_map(frames, step=2)
        self.assertEqual(on_2s, {1: 1, 2: 1, 3: 3, 4: 3, 5: 5, 6: 5, 7: 7, 8: 7, 9: 9})

        on_3s = quantize_drawings_map(frames, step=3)
        self.assertEqual(on_3s, {1: 1, 2: 1, 3: 1, 4: 4, 5: 4, 6: 4, 7: 7, 8: 7, 9: 7})

        protected_map = quantize_drawings_map(frames, step=2, protected={4, 7})
        self.assertEqual(protected_map[4], 4)
        self.assertEqual(protected_map[5], 4)
        self.assertEqual(protected_map[6], 6)
        self.assertEqual(protected_map[7], 7)
        self.assertEqual(protected_map[8], 7)

    def test_extract_ref_durations_and_remap_keys(self):
        video_json = {
            "schema": "motion-lens.video",
            "version": 1,
            "shots": [
                {"drawings": [{"frame": 0, "hold": 2}]},
                {
                    "drawings": [
                        {"frame": 10, "hold": 1},
                        {"frame": 11, "hold": 2},
                        {"frame": 13, "hold": 4},
                        {"frame": 17, "hold": 2},
                    ]
                },
            ],
        }
        durations = extract_ref_durations(video_json)
        self.assertEqual(durations, [1, 2, 4, 2])
        self.assertEqual(extract_ref_durations({}), [])
        # Shot principal sem desenhos: cai para os desenhos do topo em vez de ignorá-los
        self.assertEqual(
            extract_ref_durations({"shots": [{"drawings": []}], "drawings": [{"hold": 2}, {"hold": 3}]}),
            [2, 3],
        )

        keys = [1, 10, 20, 30, 40]
        remapped = remap_keys_to_ref_durations(keys, durations, target_start=1, total_target_frames=10)
        self.assertEqual(remapped[0], 1)
        self.assertEqual(remapped[-1], 10)
        self.assertEqual(len(remapped), len(keys))
        self.assertTrue(all(a < b for a, b in zip(remapped, remapped[1:])))
        self.assertEqual(remapped, [1, 2, 4, 8, 10])

        # Mantém âncoras originais quando target_start e total_target_frames são omitidos
        same_span = remap_keys_to_ref_durations([5, 12, 20, 29], [1, 3, 1])
        self.assertEqual(same_span[0], 5)
        self.assertEqual(same_span[-1], 29)
        self.assertTrue(all(a < b for a, b in zip(same_span, same_span[1:])))

    def test_compute_moving_hold_offsets_zero_endpoints_and_interior(self):
        offsets = compute_moving_hold_offsets(16, np.array([0.0, 2.0, 0.0]), amplitude=0.04, breath_cycles=1.0)
        self.assertEqual(offsets.shape, (16, 3))
        np.testing.assert_allclose(offsets[0], np.zeros(3), atol=1e-12)
        np.testing.assert_allclose(offsets[-1], np.zeros(3), atol=1e-12)
        interior_norms = np.linalg.norm(offsets[1:-1], axis=1)
        self.assertTrue(np.all(interior_norms > 0.0))
        self.assertLessEqual(float(interior_norms.max()), 0.04 + 1e-12)
        # Direção alinhada ao eixo Y positivo
        np.testing.assert_allclose(offsets[:, 0], 0.0, atol=1e-12)
        np.testing.assert_allclose(offsets[:, 2], 0.0, atol=1e-12)

    def test_arc_breakdown_vector_pivot_and_perpendicular_bulge(self):
        pivot = np.array([0.0, 0.0, 0.0])
        a = np.array([1.0, 0.0, 0.0])
        b = np.array([0.0, 1.0, 0.0])
        mid = arc_breakdown_vector(a, b, bias=0.5, pivot=pivot)
        self.assertAlmostEqual(float(np.linalg.norm(mid - pivot)), 1.0, places=6)
        np.testing.assert_allclose(mid, np.array([math.sqrt(0.5), math.sqrt(0.5), 0.0]), atol=1e-6)

        # Sem pivô: elevação perpendicular ao longo de arc_normal (ou +Z por padrão)
        p0 = np.array([0.0, 0.0, 0.0])
        p1 = np.array([2.0, 0.0, 0.0])
        lift_mid = arc_breakdown_vector(p0, p1, bias=0.5, arc_height=0.25)
        np.testing.assert_allclose(lift_mid, np.array([1.0, 0.0, 0.25]), atol=1e-6)

        custom_lift = arc_breakdown_vector(p0, p1, bias=0.5, arc_height=0.2, arc_normal=np.array([0.0, 1.0, 0.0]))
        np.testing.assert_allclose(custom_lift, np.array([1.0, 0.2, 0.0]), atol=1e-6)

    def test_slerp_quat_midpoint_overshoot_and_antipodal(self):
        q0 = np.array([1.0, 0.0, 0.0, 0.0])
        half_45 = math.radians(45.0)
        q1 = np.array([math.cos(half_45), 0.0, 0.0, math.sin(half_45)])  # 90 deg em Z

        mid = slerp_quat(q0, q1, 0.5)
        self.assertAlmostEqual(float(np.linalg.norm(mid)), 1.0, places=6)
        expected_mid = np.array([math.cos(math.radians(22.5)), 0.0, 0.0, math.sin(math.radians(22.5))])
        np.testing.assert_allclose(mid, expected_mid, atol=1e-6)

        # Overshoot t = 1.5 -> 135 deg (meio-ângulo = 67.5 deg)
        over = slerp_quat(q0, q1, 1.5)
        self.assertAlmostEqual(float(np.linalg.norm(over)), 1.0, places=6)
        expected_over = np.array([math.cos(math.radians(67.5)), 0.0, 0.0, math.sin(math.radians(67.5))])
        np.testing.assert_allclose(over, expected_over, atol=1e-6)

        # Antípoda (-q1) ainda percorre o caminho mais curto (45 deg em t=0.5)
        anti_mid = slerp_quat(q0, -q1, 0.5)
        self.assertGreater(float(np.dot(anti_mid, expected_mid)), 0.999999)


if __name__ == "__main__":
    unittest.main(verbosity=2)
