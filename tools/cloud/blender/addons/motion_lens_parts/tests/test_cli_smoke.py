"""Smoke test automatizado da CLI Headless e Gate JUnit CI do Motion Lens v1.0."""
from __future__ import annotations

import json
import os
import shutil
import sys
import tempfile
import xml.etree.ElementTree as ET

_HERE = os.path.dirname(os.path.abspath(__file__))
_ADDONS_DIR = os.path.dirname(os.path.dirname(_HERE))
if _ADDONS_DIR not in sys.path:
    sys.path.insert(0, _ADDONS_DIR)

from motion_lens_parts.cli import (  # noqa: E402
    EXIT_CONTRACT_VIOLATION,
    EXIT_OK,
    EXIT_REGRESSION_OR_SCORE,
    run_cli,
)
from motion_lens_parts.rig_resolver import resolve_rig  # noqa: E402
from motion_lens_parts.tests import fixtures  # noqa: E402


def main() -> int:
    tmp = tempfile.mkdtemp(prefix="ml_cli_smoke_")
    try:
        fixtures.reset_scene()
        arm = fixtures.make_mixamo_rig(with_mesh=True)
        rm = resolve_rig(arm)
        fixtures.make_clean_motion_action(arm, rm, name="HeroWalk")

        # 1. Auditoria aprovada (exit 0) + Dashboard + JUnit XML
        junit_ok = os.path.join(tmp, "junit_ok.xml")
        code_ok, payload_ok = run_cli([
            "audit", "--all-actions", "--profile", "LOCOMOTION",
            "--min-score", "80", "--out", tmp, "--junit", junit_ok, "--dashboard",
        ])
        assert code_ok == EXIT_OK, f"Esperado EXIT_OK (0), obteve {code_ok}: {payload_ok}"
        assert os.path.isfile(junit_ok), "JUnit XML nao foi gerado"
        assert os.path.isfile(payload_ok["index_html"]), "Index HTML agregador nao foi gerado"
        root = ET.parse(junit_ok).getroot()
        assert int(root.find("testsuite").attrib["failures"]) == 0

        # 2. Salvar baseline, injetar defeito real e testar queda de score / regressão (exit 1)
        base_path = os.path.join(tmp, "baseline.json")
        code_b, _ = run_cli(["save-baseline", "--out", base_path])
        assert code_b == EXIT_OK and os.path.isfile(base_path)

        fixtures.inject_pop(arm, rm.bone_for("LeftArm"), frame=16)
        code_fail_score, payload_fail = run_cli(["audit", "--min-score", "92.0", "--baseline", base_path, "--out", tmp])
        assert code_fail_score == EXIT_REGRESSION_OR_SCORE, f"Esperado exit 1, obteve {code_fail_score}: {payload_fail}"

        # 3. Violação objetiva de contrato (exit 2)
        bad_contract = os.path.join(tmp, "bad_contract.json")
        with open(bad_contract, "w", encoding="utf-8") as handle:
            json.dump({"frame_count": 999}, handle)
        code_contract, _ = run_cli(["audit", "--contract", bad_contract, "--out", tmp])
        assert code_contract == EXIT_CONTRACT_VIOLATION, f"Esperado exit 2, obteve {code_contract}"

        print("CLI_SMOKE_TESTS: ALL PASSED (exit codes 0, 1, 2 + JUnit XML + Batch HTML Index verified)")
        return 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
