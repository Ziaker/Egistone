"""Auditor de higiene de exportacao glTF / Godot (somente leitura).

Antes de exportar um `.blend` para a engine, detecta armadilhas comuns que agentes de IA
costumam perder (camadas NLA nao assadas, constraints sem bake, escala nao uniforme,
modos de rotacao misturados, Actions sem fake_user e chaves fora do intervalo da cena).
"""
from __future__ import annotations

from typing import Any


JULGAMENTO_TEXT = "a ferramenta aponta riscos tecnicos de exportacao; quem valida na engine e aprova e o criador"


def check_export_hygiene_records(info: dict[str, Any]) -> dict[str, Any]:
    """Avalia um dicionario puro de metadados do objeto (testavel sem Blender)."""
    alerts: list[dict[str, Any]] = []
    actions: list[str] = []

    ml_layers = [t for t in info.get("nla_tracks", []) if t.get("is_ml_layer") and not t.get("mute")]
    if ml_layers:
        names = ", ".join(t["name"] for t in ml_layers)
        alerts.append({
            "kind": "nla_camadas_pendentes",
            "severity": "ALTO",
            "text": f"Camadas ML ainda ativas ({names}): o exportador glTF pode ignorar ou duplicar a pilha NLA.",
            "fix_command": "layer-bake --clear-ml-layers",
        })
        actions.append("layer-bake --clear-ml-layers")

    if info.get("nla_track_count", 0) > 0 and not info.get("use_nla", True):
        alerts.append({
            "kind": "nla_desligado_com_faixas",
            "severity": "MEDIO",
            "text": "Existem faixas NLA no objeto, mas `use_nla` esta desligado.",
            "fix_command": "layer-clear (ou ligar use_nla antes de layer-bake)",
        })

    if info.get("use_tweak_mode", False):
        alerts.append({
            "kind": "nla_tweak_mode_ativo",
            "severity": "ALTO",
            "text": "Objeto esta em modo de edicao de faixa NLA (tweak mode); saia antes de exportar.",
            "fix_command": "desativar use_tweak_mode",
        })

    constraints = info.get("active_constraints", [])
    if constraints:
        sample = ", ".join(f"{c['owner']}:{c['type']}" for c in constraints[:5])
        alerts.append({
            "kind": "constraints_sem_bake",
            "severity": "MEDIO",
            "text": f"{len(constraints)} constraint(s) ativa(s) ({sample}): glTF exige bake para preservar o movimento final.",
            "fix_command": "space-switch ou layer-bake",
        })
        actions.append("space-switch")

    non_uniform = info.get("non_uniform_scale_bones", [])
    if non_uniform:
        alerts.append({
            "kind": "escala_nao_uniforme",
            "severity": "ALTO",
            "text": f"Escala nao uniforme em {len(non_uniform)} osso(s) ({', '.join(non_uniform[:5])}): pode cisalhar ou deformar no Godot.",
            "fix_command": "auto-fix (fix_scale_cleaner) ou revisar squash como modificador/matriz",
        })

    obj_scale = info.get("object_scale", (1.0, 1.0, 1.0))
    if any(abs(float(s) - 1.0) > 1e-3 for s in obj_scale):
        alerts.append({
            "kind": "escala_objeto_nao_aplicada",
            "severity": "MEDIO",
            "text": f"Escala do objeto diferente de (1,1,1): {tuple(round(float(v), 4) for v in obj_scale)}.",
            "fix_command": "aplicar escala no objeto antes do export",
        })

    rot_modes = sorted(set(info.get("rotation_modes", [])))
    if len(rot_modes) > 1:
        alerts.append({
            "kind": "rotation_modes_mistos",
            "severity": "BAIXO",
            "text": f"Ossos misturam modos de rotacao ({', '.join(rot_modes)}); padronize para QUATERNION em rigs de jogo.",
            "fix_command": "padronizar rotation_mode",
        })

    no_fake = info.get("actions_without_fake_user", [])
    if no_fake:
        alerts.append({
            "kind": "actions_sem_fake_user",
            "severity": "BAIXO",
            "text": f"Actions sem fake_user correm risco de sumir ao salvar: {', '.join(no_fake[:5])}.",
            "fix_command": "ativar use_fake_user nas Actions mantidas",
        })

    oob_keys = info.get("keys_outside_scene", [])
    if oob_keys:
        alerts.append({
            "kind": "chaves_fora_da_cena",
            "severity": "BAIXO",
            "text": f"Ha chaves fora de [{info.get('scene_range', [0, 0])[0]}, {info.get('scene_range', [0, 0])[1]}]: {', '.join(oob_keys[:5])}.",
            "fix_command": "conferir frame_start/frame_end ou aparar chaves extras",
        })

    high = sum(1 for a in alerts if a["severity"] == "ALTO")
    return {
        "schema": "motion-lens.export-hygiene/1",
        "target": info.get("target", ""),
        "status": "alertas" if alerts else "ok",
        "ready_for_review": high == 0,
        "high_count": high,
        "alert_count": len(alerts),
        "alertas": alerts,
        "acoes_sugeridas": list(dict.fromkeys(actions)),
        "julgamento": JULGAMENTO_TEXT,
    }


def audit_export_hygiene(context, target_name: str = "") -> dict[str, Any]:
    """Coleta metadados de exportacao no Blender (somente leitura) e avalia higiene glTF/Godot."""
    import bpy
    from .common import _context, resolve_target
    from .sampler import iter_action_fcurves

    context = _context(context)
    scene = context.scene
    target = resolve_target(context, target_name)
    obj = target.obj
    ad = obj.animation_data

    nla_tracks = []
    if ad is not None:
        for t in ad.nla_tracks:
            nla_tracks.append({
                "name": t.name,
                "mute": bool(t.mute),
                "is_ml_layer": t.name.startswith("ML_Layer_"),
                "strip_count": len(t.strips),
            })

    active_constraints = []
    for c in getattr(obj, "constraints", ()):
        if not c.mute and getattr(c, "influence", 1.0) > 1e-3:
            active_constraints.append({"owner": obj.name, "type": c.type, "name": c.name})
    if obj.type == "ARMATURE" and obj.pose is not None:
        for pb in obj.pose.bones:
            for c in pb.constraints:
                if not c.mute and getattr(c, "influence", 1.0) > 1e-3:
                    active_constraints.append({"owner": pb.name, "type": c.type, "name": c.name})

    non_uniform_bones: list[str] = []
    rot_modes: list[str] = []
    if obj.type == "ARMATURE" and obj.pose is not None:
        for pb in obj.pose.bones:
            rot_modes.append(pb.rotation_mode)
            sx, sy, sz = (float(v) for v in pb.scale)
            if max(abs(sx - sy), abs(sy - sz), abs(sx - sz)) > 1e-3:
                non_uniform_bones.append(pb.name)

    no_fake: list[str] = []
    oob_keys: list[str] = []
    s0, s1 = int(scene.frame_start), int(scene.frame_end)
    active_act = ad.action if ad is not None else None
    if active_act is not None:
        if not active_act.use_fake_user:
            no_fake.append(active_act.name)
        for fc in iter_action_fcurves(active_act, getattr(ad, "action_slot", None)):
            if any(kp.co.x < s0 - 0.5 or kp.co.x > s1 + 0.5 for kp in fc.keyframe_points):
                oob_keys.append(fc.data_path)
                if len(oob_keys) >= 12:
                    break

    info = {
        "target": obj.name,
        "nla_tracks": nla_tracks,
        "nla_track_count": len(nla_tracks),
        "use_nla": bool(ad.use_nla) if ad is not None else False,
        "use_tweak_mode": bool(ad.use_tweak_mode) if ad is not None else False,
        "active_constraints": active_constraints,
        "non_uniform_scale_bones": non_uniform_bones,
        "object_scale": tuple(float(v) for v in obj.scale),
        "rotation_modes": rot_modes,
        "actions_without_fake_user": no_fake,
        "keys_outside_scene": sorted(set(oob_keys)),
        "scene_range": [s0, s1],
    }
    return check_export_hygiene_records(info)


__all__ = ["JULGAMENTO_TEXT", "audit_export_hygiene", "check_export_hygiene_records"]
