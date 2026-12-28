"""Testes unitários puros (sem bpy/Blender) para calibration, visual_svg e review_page."""
from __future__ import annotations

import json
import os
import shutil
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET

import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

from motion_lens_parts.calibration import (  # noqa: E402
    SCHEMA_VERSION,
    apply_calibration_to_issues,
    apply_calibration_to_thresholds,
    compute_calibration_suggestions,
    confirm_calibration,
    import_verdict_file,
    load_calibration,
    record_verdict,
    save_calibration,
)
from motion_lens_parts.review_page import build_creator_review_html  # noqa: E402
from motion_lens_parts.visual_svg import (  # noqa: E402
    render_ab_metric_svg,
    render_arc_beads_svg,
    render_silhouette_svg,
)


class CalibrationTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.mkdtemp(prefix="ml_v2_cal_")

    def tearDown(self) -> None:
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_load_missing_and_roundtrip_save(self) -> None:
        cal_path = os.path.join(self.tmp, "sub", "calibracao.json")
        empty = load_calibration(cal_path)
        self.assertEqual(empty["schema"], SCHEMA_VERSION)
        self.assertEqual(empty["vereditos"], [])

        record_verdict(empty, "STUTTER", "bom_ignorar", profile="CUSTOM", metric_name="jerk", metric_value=14.0, frame=8)
        saved_path = save_calibration(cal_path, empty)
        self.assertEqual(saved_path, cal_path)
        self.assertTrue(os.path.exists(cal_path))

        reloaded = load_calibration(cal_path)
        self.assertEqual(len(reloaded["vereditos"]), 1)
        self.assertEqual(reloaded["resumo"]["por_veredito"]["bom_ignorar"], 1)
        self.assertEqual(reloaded["vereditos"][0]["metric_value"], 14.0)

    def test_invalid_verdict_raises_value_error(self) -> None:
        data = load_calibration(os.path.join(self.tmp, "missing.json"))
        with self.assertRaises(ValueError):
            record_verdict(data, "POP", "auto_aprovar")

    def test_suggestions_suppression_and_threshold_modes(self) -> None:
        data = load_calibration(os.path.join(self.tmp, "missing.json"))
        # 3 bom_ignorar vs 1 defeito => ratio 0.75 >= 0.75 -> sugere suprimir
        for val in (10.0, 12.0, 14.0):
            record_verdict(data, "POP_SUAVE", "bom_ignorar", metric_name="pop_dist", metric_value=val)
        record_verdict(data, "POP_SUAVE", "defeito", metric_name="pop_dist", metric_value=20.0)

        # 2 bom_ignorar vs 1 defeito => ratio 0.667 < 0.75 -> NAO sugere suprimir
        for val in (3.0, 4.0):
            record_verdict(data, "TREMOR", "bom_ignorar", metric_name="tremor_rms", metric_value=val)
        record_verdict(data, "TREMOR", "defeito", metric_name="tremor_rms", metric_value=8.0)

        # Apenas bom_ignorar => relaxa +10% acima do maximo observado
        record_verdict(data, "ARCO_ABERTO", "bom_ignorar", metric_name="arc_dev", metric_value=20.0)

        sugg = compute_calibration_suggestions(data, min_samples=2)
        self.assertIn("POP_SUAVE", sugg["suppressed_kinds"])
        self.assertNotIn("TREMOR", sugg["suppressed_kinds"])

        # Midpoint entre max(10,12,14)=14 e min(20)=20 -> 17.0
        self.assertAlmostEqual(sugg["thresholds"]["pop_dist"]["value"], 17.0, places=5)
        self.assertFalse(sugg["thresholds"]["pop_dist"]["confirmed"])

        # Apenas bom_ignorar (20.0) -> 20.0 * 1.10 = 22.0
        self.assertAlmostEqual(sugg["thresholds"]["arc_dev"]["value"], 22.0, places=5)
        self.assertFalse(sugg["thresholds"]["arc_dev"]["confirmed"])

    def test_confirmed_only_thresholds_and_issue_suppression(self) -> None:
        data = load_calibration(os.path.join(self.tmp, "missing.json"))
        record_verdict(data, "POP_SUAVE", "bom_ignorar", profile="PROP_THROW", metric_name="pop_dist", metric_value=10.0)
        record_verdict(data, "POP_SUAVE", "bom_ignorar", profile="PROP_THROW", metric_name="pop_dist", metric_value=20.0)

        base_thresholds = {"pop_dist": 5.0, "outro": 1.0}
        issues = [
            {"id": "1", "kind": "POP_SUAVE", "detail": "x"},
            {"id": "2", "kind": "OUTRO_DEFEITO", "detail": "y"},
        ]

        # Antes de confirmar: nada muda
        unconfirmed_th = apply_calibration_to_thresholds(base_thresholds, data, profile="PROP_THROW")
        self.assertEqual(unconfirmed_th["pop_dist"], 5.0)
        active_before, supp_before = apply_calibration_to_issues(issues, data, profile="PROP_THROW")
        self.assertEqual(len(active_before), 2)
        self.assertEqual(len(supp_before), 0)

        # Apos confirm_calibration: aplica para o perfil correspondente
        confirm_calibration(data, profile="PROP_THROW")
        confirmed_th = apply_calibration_to_thresholds(base_thresholds, data, profile="PROP_THROW")
        self.assertAlmostEqual(confirmed_th["pop_dist"], 22.0, places=5)
        self.assertEqual(confirmed_th["outro"], 1.0)

        # Outro perfil não recebe o override de PROP_THROW
        other_th = apply_calibration_to_thresholds(base_thresholds, data, profile="CHARACTER")
        self.assertEqual(other_th["pop_dist"], 5.0)

        active_after, supp_after = apply_calibration_to_issues(issues, data, profile="PROP_THROW")
        self.assertEqual([i["kind"] for i in active_after], ["OUTRO_DEFEITO"])
        self.assertEqual([i["kind"] for i in supp_after], ["POP_SUAVE"])

    def test_multi_profile_suggestions_and_confirm(self) -> None:
        data = load_calibration(os.path.join(self.tmp, "missing.json"))
        for profile, base in (("CUSTOM", 10.0), ("PROP_THROW", 30.0)):
            for delta in (0.0, 2.0, 3.0):
                record_verdict(data, "POP_SUAVE", "bom_ignorar", profile=profile, metric_name="jerk", metric_value=base + delta)
        sugg = compute_calibration_suggestions(data, min_samples=2)
        profiles = sugg["thresholds"]["jerk"]["profiles"]
        self.assertEqual(set(profiles), {"CUSTOM", "PROP_THROW"})
        self.assertAlmostEqual(profiles["CUSTOM"]["value"], 13.0 * 1.10, places=5)
        self.assertAlmostEqual(profiles["PROP_THROW"]["value"], 33.0 * 1.10, places=5)

        confirm_calibration(data)
        self.assertAlmostEqual(apply_calibration_to_thresholds({"jerk": 0.0}, data, profile="CUSTOM")["jerk"], 14.3, places=5)
        self.assertAlmostEqual(apply_calibration_to_thresholds({"jerk": 0.0}, data, profile="PROP_THROW")["jerk"], 36.3, places=5)
        for profile in ("CUSTOM", "PROP_THROW"):
            active, suppressed = apply_calibration_to_issues(
                [{"id": "1", "kind": "POP_SUAVE"}], data, profile=profile
            )
            self.assertEqual(active, [])
            self.assertEqual([i["kind"] for i in suppressed], ["POP_SUAVE"])

    def test_import_verdict_file(self) -> None:
        cal_path = os.path.join(self.tmp, "cal.json")
        verdict_path = os.path.join(self.tmp, "veredito.json")
        exported = {
            "schema": "motion-lens.veredito/1",
            "profile": "CUSTOM",
            "action": "Ataque_01",
            "candidate_verdict": "aprovar",
            "candidate_note": "Silhueta aprovada",
            "vereditos": [
                {
                    "issue_kind": "CANDIDATA",
                    "verdict": "aprovar",
                    "profile": "CUSTOM",
                    "note": "Silhueta aprovada",
                    "action": "Ataque_01",
                },
                {
                    "issue_kind": "MICRO_TREMOR",
                    "verdict": "bom_ignorar",
                    "profile": "CUSTOM",
                    "frame": 14,
                    "metric_name": "jerk",
                    "metric_value": 15.0,
                    "action": "Ataque_01",
                },
                {
                    "issue_kind": "MICRO_TREMOR",
                    "verdict": "bom_ignorar",
                    "profile": "CUSTOM",
                    "frame": 18,
                    "metric_name": "jerk",
                    "metric_value": 20.0,
                    "action": "Ataque_01",
                },
            ],
        }
        with open(verdict_path, "w", encoding="utf-8") as handle:
            json.dump(exported, handle)

        merged = import_verdict_file(cal_path, verdict_path)
        self.assertEqual(merged["resumo"]["total"], 3)
        self.assertEqual(merged["resumo"]["por_veredito"]["aprovar"], 1)
        self.assertEqual(merged["resumo"]["por_veredito"]["bom_ignorar"], 2)
        self.assertIn("MICRO_TREMOR", merged["ajustes_sugeridos"]["suppressed_kinds"])
        self.assertAlmostEqual(merged["ajustes_sugeridos"]["thresholds"]["jerk"]["value"], 22.0, places=5)
        self.assertTrue(os.path.exists(cal_path))


class VisualSvgTests(unittest.TestCase):
    def test_render_silhouette_svg_rle_safe_frame_and_action_line(self) -> None:
        before = np.zeros((16, 20), dtype=np.uint8)
        before[4:12, 5:10] = 255
        after = np.zeros((16, 20), dtype=bool)
        after[3:13, 8:15] = True
        action_line = np.array([[0.2, 0.8], [0.5, 0.45], [0.8, 0.2]], dtype=float)

        svg = render_silhouette_svg(
            before,
            after,
            title="Teste Silhueta <A&B>",
            width=420,
            height=300,
            show_safe_frame=True,
            action_line=action_line,
        )
        root = ET.fromstring(svg)
        self.assertTrue(root.tag.endswith("svg"))
        self.assertIn("EBU R95 3.5%", svg)
        self.assertIn("<polyline", svg)
        self.assertIn("Teste Silhueta &lt;A&amp;B&gt;", svg)
        # RLE: 8 linhas no before + 10 linhas no after + bordas/fundos/safe-frames
        self.assertGreater(svg.count("<rect "), 20)

    def test_render_arc_beads_svg_2d_and_3d_with_issues(self) -> None:
        pts_before_2d = np.array([[0.0, 0.0], [1.0, 1.0], [2.0, 0.5], [3.0, 0.0]])
        pts_after_2d = np.array([[0.0, 0.0], [1.0, 1.5], [2.0, 1.2], [3.0, 0.0]])
        svg_2d = render_arc_beads_svg(pts_after_2d, pts_before_2d, issue_indices=[2])
        ET.fromstring(svg_2d)
        self.assertIn("Plano 2D", svg_2d)
        self.assertIn('stroke-dasharray="5,4"', svg_2d)
        self.assertIn('stroke="#f7524f"', svg_2d)

        # 3D com menor variancia em Y => auto-seleciona plano XZ
        pts_3d = np.array([
            [0.0, 0.01, 0.0],
            [1.0, 0.02, 2.0],
            [2.5, 0.01, 3.0],
            [4.0, 0.00, 0.5],
        ])
        svg_3d = render_arc_beads_svg(pts_3d, issue_indices=[1, 3], title="Arco 3D")
        ET.fromstring(svg_3d)
        self.assertIn("Plano XZ", svg_3d)

    def test_render_ab_metric_svg_with_none(self) -> None:
        before = {"timing": 60.0, "arcs_overlap": 80.0, "contacts_weight": None}
        after = {"timing": 75.5, "arcs_overlap": 77.0, "contacts_weight": 90.0}
        svg = render_ab_metric_svg(before, after)
        ET.fromstring(svg)
        self.assertIn("+15.5", svg)
        self.assertIn("-3.0", svg)
        self.assertIn("N/A", svg)


class ReviewPageTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.mkdtemp(prefix="ml_v2_rev_")

    def tearDown(self) -> None:
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_build_creator_review_html_escaping_content_and_file_write(self) -> None:
        out_html = os.path.join(self.tmp, "out", "review.html")
        before_summary = {
            "action": "Pulo_01",
            "profile": "CHARACTER",
            "armature": "RigHero",
            "overall_score": 68.0,
            "category_scores": {
                "timing": {"label": "Timing & Spacing", "score": 62.0},
                "arcs_overlap": {"label": "Arcos & Overlap", "score": None},
            },
        }
        after_summary = {
            "action": "Pulo_01_cand",
            "profile": "CHARACTER",
            "armature": "RigHero",
            "overall_score": 82.5,
            "category_scores": {
                "timing": {"label": "Timing & Spacing", "score": 84.0},
                "arcs_overlap": {"label": "Arcos & Overlap", "score": 78.0},
            },
        }
        steps = [
            {
                "fix_id": "smooth_arc",
                "title": "Suavizar arco",
                "bone": "RightHand",
                "frame_range": [10, 18],
                "score_before": 62.0,
                "score_after": 84.0,
                "accepted": True,
                "reason": "Removeu quebra de tangente <script>alert(1)</script>",
            }
        ]
        issues = [
            {
                "id": "iss_1",
                "kind": "MICRO_POP",
                "severity": "MEDIO",
                "bone": "LeftFoot",
                "frame": 22,
                "detail": "Pequeno salto </script><img src=x onerror=alert(1)>",
                "metadata": {"canal": "jerk", "valor": 16.2},
            }
        ]
        arc_svg = render_arc_beads_svg(np.array([[0.0, 0.0], [1.0, 1.0], [2.0, 0.2]]))

        html_text = build_creator_review_html(
            title="Candidata </script><script>alert('xss')</script>",
            before_summary=before_summary,
            after_summary=after_summary,
            applied_steps=steps,
            issues_after=issues,
            svg_blocks=[("Arco Mão Direita", arc_svg)],
            images_b64=[("Frame Chave", "AAAA")],
            calibration_info={"resumo": {"total": 4}, "suppressed_kinds": ["X"], "thresholds": {}, "ajustes_sugeridos": {}},
            output_path=out_html,
        )

        self.assertTrue(os.path.exists(out_html))
        with open(out_html, "r", encoding="utf-8") as handle:
            disk_html = handle.read()
        self.assertEqual(disk_html, html_text)

        # Disclaimer obrigatorio sem auto-aprovacao
        self.assertIn("A ferramenta mede e prepara a candidata. Quem aprova ou reprova é o criador.", html_text)

        # XSS bloqueado em HTML e no JSON embutido
        self.assertNotIn("<script>alert", html_text)
        self.assertNotIn("</script><img", html_text)
        self.assertIn("\\u003c/script>", html_text)

        # Deltas, SVGs, PNG base64 e controles de veredito presentes
        self.assertIn("+14.5", html_text)
        self.assertIn("Arco Mão Direita", html_text)
        self.assertIn("data:image/png;base64,AAAA", html_text)
        self.assertIn("Aprovar candidata", html_text)
        self.assertIn("Reprovar candidata", html_text)
        self.assertIn("É defeito", html_text)
        self.assertIn("Ficou bom (ignorar)", html_text)
        self.assertIn("Baixar veredito.json", html_text)
        self.assertIn("Copiar JSON", html_text)

    def test_review_page_sanitizes_invalid_frame_end(self) -> None:
        html_text = build_creator_review_html(
            title="Teste",
            before_summary={"overall_score": 60.0},
            after_summary={"overall_score": 70.0},
            issues_after=[{
                "id": "i1",
                "kind": "POP",
                "severity": "MEDIO",
                "frame": 5,
                "frame_end": "invalido",
                "detail": "x",
            }],
        )
        self.assertIn("f5", html_text)
        self.assertIn("POP", html_text)


if __name__ == "__main__":
    unittest.main()
