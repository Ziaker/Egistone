"""Empacotador unico de metadados Blender -> Godot/engine (`motion-lens.gamepack/1`).

Reune em um so JSON validado: contatos de pe (som/poeira), janelas de golpe e hit-stop,
batidas/matrizes de squash & stretch, contornos de smear rasgado, batidas de audio,
metricas de qualidade e status de calibracao do criador.
"""
from __future__ import annotations

import json
import os
from typing import Any


PACK_SCHEMA = "motion-lens.gamepack/1"
JULGAMENTO_TEXT = "a ferramenta empacota e verifica paridade; quem aprova o visual e o criador"


def _ranges_from_frames(frames: list[int]) -> list[list[int]]:
    if not frames:
        return []
    ordered = sorted({int(f) for f in frames})
    spans: list[list[int]] = []
    start = end = ordered[0]
    for f in ordered[1:]:
        if f == end + 1:
            end = f
        else:
            spans.append([start, end])
            start = end = f
    spans.append([start, end])
    return spans


def build_game_pack(
    target_name: str,
    action_name: str,
    fps: float,
    frame_start: int,
    frame_end: int,
    *,
    loop: bool = False,
    axis_convention: str = "godot_y_up",
    foot_contacts: dict[str, list[int]] | None = None,
    hit_frames: list[int] | None = None,
    hitstop_windows: list[list[int]] | None = None,
    squash_plan: dict[str, Any] | None = None,
    smear_data: dict[str, Any] | None = None,
    audio_beats: dict[str, Any] | None = None,
    scores: dict[str, Any] | None = None,
    calibration_summary: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Monta o manifest `.mlpack.json` em memoria (Python puro, sem depender de `bpy`)."""
    f0, f1 = int(frame_start), int(frame_end)
    fps_f = max(1e-6, float(fps))
    duration_s = round(max(0, f1 - f0) / fps_f, 4)

    contact_spans = {
        bone: {
            "frames": sorted({int(f) for f in flist}),
            "spans": _ranges_from_frames(flist),
            "events_s": [round((span[0] - f0) / fps_f, 4) for span in _ranges_from_frames(flist)],
        }
        for bone, flist in (foot_contacts or {}).items()
    }

    hits = sorted({int(f) for f in (hit_frames or [])})
    pack: dict[str, Any] = {
        "schema": PACK_SCHEMA,
        "target": str(target_name),
        "action": str(action_name),
        "fps": fps_f,
        "frame_range": [f0, f1],
        "duration_s": duration_s,
        "loop": bool(loop),
        "axis_convention": str(axis_convention),
        "events": {
            "foot_contacts": contact_spans,
            "hit_frames": hits,
            "hit_times_s": [round((f - f0) / fps_f, 4) for f in hits],
            "hitstop_windows": [[int(a), int(b)] for a, b in (hitstop_windows or [])],
        },
        "squash": squash_plan or {"batidas": []},
        "smear": smear_data or {"polygons": [], "hide": {}},
        "audio": audio_beats or {"beats": []},
        "audit": {
            "scores": scores or {},
            "calibration": calibration_summary or {},
        },
        "julgamento": JULGAMENTO_TEXT,
    }
    pack["parity"] = verify_pack_parity(pack)
    return pack


def verify_pack_parity(pack: dict[str, Any]) -> dict[str, Any]:
    """Confere coerencia interna do pacote antes de importar no jogo."""
    errors: list[str] = []
    warnings: list[str] = []

    if pack.get("schema") != PACK_SCHEMA:
        errors.append(f"schema invalido: {pack.get('schema')!r} (esperado {PACK_SCHEMA!r})")
    fr = pack.get("frame_range", [])
    if not isinstance(fr, (list, tuple)) or len(fr) != 2 or int(fr[1]) < int(fr[0]):
        errors.append(f"frame_range invalido: {fr!r}")
        return {"ok": False, "errors": errors, "warnings": warnings}
    f0, f1 = int(fr[0]), int(fr[1])
    fps = float(pack.get("fps") or 0.0)
    if fps <= 0.0:
        errors.append(f"fps invalido: {fps}")

    events = pack.get("events", {})
    for bone, info in (events.get("foot_contacts") or {}).items():
        oob = [f for f in info.get("frames", []) if f < f0 or f > f1]
        if oob:
            warnings.append(f"contato de {bone} fora do intervalo [{f0}, {f1}]: {oob[:5]}")
    for f in events.get("hit_frames", []):
        if f < f0 or f > f1:
            warnings.append(f"hit_frame {f} fora do intervalo [{f0}, {f1}]")
    for span in events.get("hitstop_windows", []):
        if len(span) != 2 or span[1] < span[0]:
            errors.append(f"hitstop_window invalida: {span!r}")
        elif span[0] < f0 or span[1] > f1:
            warnings.append(f"hitstop_window {span} fora do intervalo [{f0}, {f1}]")

    for beat in (pack.get("squash") or {}).get("batidas", []):
        q = beat.get("quadro")
        if q is not None and (int(q) < f0 or int(q) > f1):
            warnings.append(f"batida squash no quadro {q} fora de [{f0}, {f1}]")

    audio_beats = (pack.get("audio") or {}).get("beats", [])
    if audio_beats:
        a_fps = (pack.get("audio") or {}).get("fps")
        if a_fps is not None and abs(float(a_fps) - fps) > 0.01:
            errors.append(f"fps do audio ({a_fps}) difere do clipe ({fps})")

    return {"ok": len(errors) == 0, "errors": errors, "warnings": warnings}


def save_game_pack(pack: dict[str, Any], out_path: str) -> str:
    full = os.path.abspath(out_path)
    os.makedirs(os.path.dirname(full) or ".", exist_ok=True)
    with open(full, "w", encoding="utf-8") as handle:
        json.dump(pack, handle, ensure_ascii=False, indent=2)
    return full


def _load_optional_json(path: str) -> dict[str, Any] | None:
    if not path:
        return None
    full = os.path.abspath(path)
    if not os.path.isfile(full):
        raise FileNotFoundError(f"Arquivo nao encontrado: {full}")
    with open(full, encoding="utf-8") as handle:
        return json.load(handle)


def export_game_pack_blender(
    context,
    target_name: str = "",
    out_path: str = "",
    *,
    loop: bool = False,
    squash_plan_path: str = "",
    smear_json_path: str = "",
    audio_wav_path: str = "",
    calibration_path: str = "",
) -> dict[str, Any]:
    """Coleta dados do alvo no Blender e grava um unico `.mlpack.json`."""
    from .analysis import analyze_motion
    from .common import _context, resolve_target
    from . import audio_beats as ab, calibration

    context = _context(context)
    target = resolve_target(context, target_name)
    res = analyze_motion(context, target.obj.name, use_cache=False, bone=target.bone)
    frames = list(res.frames) or [int(context.scene.frame_start), int(context.scene.frame_end)]
    f0, f1 = int(frames[0]), int(frames[-1])

    foot_contacts = {
        bone: list(info.get("frames", []))
        for bone, info in (res.contacts or {}).items()
        if isinstance(info, dict) and info.get("frames")
    }
    squash_plan = _load_optional_json(squash_plan_path)
    if squash_plan is None and target.obj.type == "ARMATURE":
        from . import v2_blender

        try:
            bal = v2_blender.audit_ballistics_blender(context, target_name=target.obj.name)
            squash_plan = {"alvo": target.obj.name, "batidas": bal.get("squash_beats", [])}
        except Exception:
            squash_plan = {"batidas": []}

    smear_data = _load_optional_json(smear_json_path)
    audio_data = ab.detect_wav_beats(audio_wav_path, fps=res.fps, start_frame=f0) if audio_wav_path else None
    cal_summary = None
    if calibration_path:
        cal_data = calibration.load_calibration(calibration_path)
        cal_summary = {
            "resumo": cal_data.get("resumo", {}),
            "suppressed_kinds": cal_data.get("suppressed_kinds", []),
            "thresholds": cal_data.get("thresholds", {}),
        }

    pack = build_game_pack(
        target_name=target.obj.name,
        action_name=res.action,
        fps=res.fps,
        frame_start=f0,
        frame_end=f1,
        loop=loop,
        foot_contacts=foot_contacts,
        squash_plan=squash_plan,
        smear_data=smear_data,
        audio_beats=audio_data,
        scores={
            "overall": res.overall_score,
            "categories": {k: v.to_dict() for k, v in res.category_scores.items()},
        },
        calibration_summary=cal_summary,
    )
    if out_path:
        pack["out"] = save_game_pack(pack, out_path)
    return pack


__all__ = [
    "JULGAMENTO_TEXT",
    "PACK_SCHEMA",
    "build_game_pack",
    "export_game_pack_blender",
    "save_game_pack",
    "verify_pack_parity",
]
