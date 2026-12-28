"""Notas dos personagens de teste: rigs x defeitos plantados x perfis de corpo.

A referência em `dados/notas_1.0.0.json` foi gravada com o add-on 1.0.0; `test_throw_blender.py` cobra que as notas
continuem iguais. Para gravar com qualquer versão:
    blender --background --factory-startup --python notas_personagens.py -- <pasta addons> <saida.json>
"""
from __future__ import annotations

import json
import sys
from typing import Any


PROFILES = ("CUSTOM", "LOCOMOTION", "STRIKE_COMBAT", "JUMP_AERIAL", "IDLE_BREATHING", "STYLIZED_CARTOON")
CONTRACT = {
    "frame_start": 1,
    "frame_end": 33,
    "windows": {"smear": {"start": 10, "end": 13, "bones": ["LeftArm"], "min_deviation": 0.05, "scale_tolerance": 0.02}},
}


def measure(motion_lens, fixtures) -> dict[str, dict[str, Any]]:
    """Analisa cada combinação e devolve nota geral, nota por pilar e alertas, sem depender da versão do add-on."""
    import bpy

    rigs = {
        "mixamo": lambda: fixtures.make_mixamo_rig(with_mesh=True),
        "mixamo_pes_livres": lambda: fixtures.make_mixamo_rig(with_mesh=False, free_ik_feet=True),
        "rigify": fixtures.make_rigify_rig,
        "ue": fixtures.make_ue_mannequin_rig,
        "alien": fixtures.make_custom_alien_tail_rig,
    }

    def warp(arm, rm):
        arm.animation_data.action = fixtures.make_time_warped_copy(arm.animation_data.action)

    def leak(arm, rm):
        fixtures.inject_scale_leak(arm, rm.bone_for("LeftArm"), window=(10, 13), leak_frame=24)
        bpy.context.scene.motion_lens_contract = json.dumps(CONTRACT)

    defects = {
        "limpo": lambda arm, rm: None,
        "pop": lambda arm, rm: fixtures.inject_pop(arm, rm.bone_for("LeftArm"), frame=16),
        "euler": lambda arm, rm: fixtures.inject_euler_flip(arm, rm.bone_for("RightArm"), frame_from=18),
        "escala": lambda arm, rm: fixtures.inject_scale_leak(arm, rm.bone_for("RightArm")),
        "pe": lambda arm, rm: fixtures.inject_foot_slide(arm, rm.bone_for("LeftFoot")),
        "tempo": warp,
        "contrato": leak,
        "cauda": lambda arm, rm: fixtures.inject_stiff_synchronous_tail(arm, rm.chains["Tail"][1:]),
    }
    out: dict[str, dict[str, Any]] = {}
    for rig, make in rigs.items():
        for defect, plant in defects.items():
            if defect == "cauda" and rig != "alien":
                continue
            fixtures.reset_scene()
            motion_lens.clear_sample_cache()
            arm = make()
            rm = motion_lens.resolve_rig(arm)
            fixtures.make_clean_motion_action(arm, rm)
            plant(arm, rm)
            for profile in PROFILES:
                res = motion_lens.analyze_motion(profile=profile)
                out[f"{rig} | {defect} | {profile}"] = {
                    "geral": res.overall_score,
                    "pilares": {k: v.score for k, v in res.category_scores.items()},
                    "alertas": [[i.kind, i.bone, i.frame, i.frame_end, round(i.score, 6)] for i in res.all_issues],
                }
    fixtures.reset_scene()
    return out


if __name__ == "__main__":
    addons, output = sys.argv[sys.argv.index("--") + 1:][:2]
    sys.dont_write_bytecode = True
    sys.path.insert(0, addons)
    import motion_lens
    from motion_lens_parts.tests import fixtures

    motion_lens.register()
    notes = measure(motion_lens, fixtures)
    with open(output, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("{\n" + ",\n".join(f"{json.dumps(k)}: {json.dumps(v)}" for k, v in notes.items()) + "\n}\n")
    print("VERSAO", motion_lens.VERSION_TEXT, "| combinacoes", len(notes), "|", output)
