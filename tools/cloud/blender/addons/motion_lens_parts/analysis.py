"""Orquestrador principal de análise e geração de relatório textual do Motion Lens."""
from __future__ import annotations

from dataclasses import replace
from typing import Any

from mathutils import Quaternion, Vector
import numpy as np

from .analyzers import (
    analyze_arcs_and_overlap,
    analyze_balance_and_collisions,
    analyze_contacts,
    analyze_kinematics,
    analyze_orientation,
    knee_axes,
    treadmill,
)
from .common import Target, _context, _meshes_of, _require_evaluated, _score_text, _severity, _target_text, resolve_target
from .color_analysis import analyze_color_animation
from .contract import check_contract, get_allowed_scale_frames_by_bone, load_contract
from .models import (
    AnalysisResult,
    CATEGORY_ARCS_OVERLAP,
    CATEGORY_CONTACTS_WEIGHT,
    CATEGORY_CONTRACT,
    CATEGORY_RIG_HYGIENE,
    CATEGORY_TIMING,
    CategoryScore,
    Issue,
    ObjectPillars,
    RigMap,
)
from .profiles import fit_thresholds, resolve_thresholds
from .prop_analysis import left_out
from .prop_bridge import measure, prop_issue, verdict
from .prop_source import declared_by
from .rig_resolver import EXTRA_ROLES, parse_mapping, resolve_rig
from .sampler import SampleBuffer, sample_motion
from .scoring import compute_scores, prop_pillars
from .throw.analyze import _target_of
from .throw.blender_io import track_from_object
from .throw.result import PROFILE as OBJECT_PROFILE
from .version import VERSION_TEXT


# Último resultado analisado para consumo rápido pela UI e pelo Viewport Overlay GPU
_LAST_ANALYSIS: AnalysisResult | None = None


def get_last_analysis() -> AnalysisResult | None:
    return _LAST_ANALYSIS


def clear_last_analysis() -> None:
    global _LAST_ANALYSIS
    _LAST_ANALYSIS = None


def _coverage(scores: dict[str, CategoryScore]) -> dict[str, Any]:
    """Pilar por pilar: foi avaliado? Se não, por quê. E o mesmo em duas listas, `avaliado` e `nao_avaliado`."""
    out: dict[str, Any] = {k: {"label": v.label, "status": v.status, "reason": v.reason} for k, v in scores.items()}
    out["avaliado"] = [k for k, v in scores.items() if v.evaluated]
    out["nao_avaliado"] = {k: v.reason for k, v in scores.items() if not v.evaluated}
    return out


def _analyze_object(context, target: Target, max_issues: int | None, use_cache: bool) -> AnalysisResult:
    """Objeto, câmera ou osso avulso: o movimento passa pelos pilares de objeto e o shader animado, pelo de cor."""
    scene = context.scene
    obj = target.obj
    contract_spec = load_contract(scene)
    track = track_from_object(context, obj, target.bone, target, declared_by(obj, target.bone, contract_spec))
    n = len(track)
    frames_list = [track.meta["quadro_inicial"] + i for i in range(n)]

    color_data: dict[str, Any] = {"has_animated_color": False, "issues": []}
    if getattr(scene, "motion_lens_analyze_color", True):
        color_data = analyze_color_animation(
            context=context,
            target_obj=obj,
            frames=frames_list if target.bone else None,
            use_cache=use_cache,
            force_analyze=False,
        )
    has_color_anim = bool(color_data.get("has_animated_color", False))
    prop = measure(track, contract_spec)
    prop.pop("still")

    moves = bool(np.ptp(track.pos, axis=0).max() > 1e-5 or np.abs(track.base - track.base[0]).max() > 1e-5)
    still = "" if moves else f"{target.label} nao se mexe entre f{frames_list[0]} e f{frames_list[-1]}"
    color_issues = list(color_data.get("_issue_objects", ())) if has_color_anim else None
    said = verdict(track, contract_spec, prop["contract"]["violations"], still, color=color_issues,
                   color_frames=len(color_data["frames"]) if has_color_anim else 1)
    overall_score, category_scores = said.overall_score, said.category_scores
    throw: dict[str, Any] = {} if said.report is None else replace(
        said.report, overall_score=overall_score, category_scores=category_scores, issues=said.issues, notes=said.notes).to_dict()
    shader = {id(item) for item in color_issues or ()}
    all_issues = [item if id(item) in shader else prop_issue(item, track.release_time) for item in said.issues]
    if has_color_anim and not moves:
        frames_list = [int(f) for f in color_data["frames"]]
        n = len(frames_list)

    all_issues.sort(key=lambda item: (-item.score, item.frame, item.bone))
    violations = said.violations
    coverage = _coverage(category_scores)
    # As medidas do prop-audit ficam em `prop`, com os nomes delas; a nota, os pilares e a cobertura são os de cima
    pillars = prop_pillars(category_scores)
    named = _coverage(pillars)
    prop["overall_score"], prop["category_scores"] = overall_score, pillars
    prop["coverage"].update(avaliado=named["avaliado"], nao_avaliado=named["nao_avaliado"])
    coverage = {**prop["coverage"], **coverage}
    prop["contract"]["violations"], prop["excused"] = violations, said.excused
    # O que os detectores do prop-audit viram e a nota não acusa: avisos sem peso, fora da lista de alertas
    prop["notices"], prop["fora_da_nota"] = left_out(prop.pop("found"), all_issues)
    limit = max_issues if max_issues is not None else getattr(scene, "motion_lens_max_issues", 12)
    ad = obj.animation_data
    if ad and ad.action:
        action = ad.action.name
    else:
        action = next((m["action"] for m in color_data.get("materials", ())), "__object__")

    names = ("positions", "rotations", "scales", "speed", "acceleration", "jerk", "height", "arc_curvature")
    series: dict[str, dict[str, Any]] = {name: {} for name in names}
    energy = [0.0] * n
    if throw:
        # As mesmas medidas por quadro dos ossos de um personagem, em metros
        step = np.diff(track.pos, axis=0, prepend=track.pos[:1])
        change = np.diff(step, axis=0, prepend=step[:1])
        change[:2] = 0.0
        jerk = np.diff(change, axis=0, prepend=change[:1])
        jerk[:3] = 0.0
        length = np.linalg.norm(step, axis=1)
        turn = np.zeros(n)
        both = np.maximum(length[1:] * length[:-1], 1e-14)
        turn[1:] = np.degrees(np.arccos(np.clip(np.sum(step[1:] * step[:-1], axis=1) / both, -1.0, 1.0))) * (both > 1e-14)
        key = target.bone or obj.name
        energy = length.tolist()
        series["positions"][key] = [Vector(p) for p in track.pos]
        series["rotations"][key] = [Quaternion(q) for q in track.quats]
        series["scales"][key] = [Vector(s) for s in np.linalg.norm(track.base, axis=1)]
        series["speed"][key] = energy
        series["acceleration"][key] = np.linalg.norm(change, axis=1).tolist()
        series["jerk"][key] = np.linalg.norm(jerk, axis=1).tolist()
        series["height"][key] = track.pos[:, 2].tolist()
        series["arc_curvature"][key] = turn.tolist()

    return AnalysisResult(
        armature=obj.name,
        action=action,
        profile=OBJECT_PROFILE,
        frames=frames_list,
        fps=float(scene.render.fps) / max(float(scene.render.fps_base), 1e-8),
        rig_map=RigMap(armature_name=obj.name, rig_type="object"),
        overall_score=overall_score,
        category_scores=ObjectPillars(category_scores),
        issues=all_issues[:limit],
        all_issues=all_issues,
        issue_count_total=len(all_issues),
        energy=energy,
        center_of_mass=[],
        support_distance=[None] * n,
        collision_distance=[None] * n,
        chain_lags={},
        angles={},
        mesh_min_z=[None] * n,
        contacts={},
        contract={
            "violations": violations,
            "notes": [n for n in said.notes if n.startswith("Chave de contrato")] if contract_spec else ["Nenhum contrato carregado."],
        },
        extra_bones={},
        color_analysis=color_data,
        cache_stats={"mode": color_data.get("cache_mode", "cold"), "sampled_frames": len(track if track.dense is None else track.dense), "total_frames": n},
        target={**_target_of(track), "how": target.chosen_by, "notes": list(track.meta["notas"])},
        coverage=coverage,
        throw=throw,
        prop=prop,
        **series,
    )


def _without_data(buf: SampleBuffer, rig_map: RigMap, issues: list[Issue], contacts: dict[str, Any], ground_z: float) -> dict[str, str]:
    """Pilares de um personagem em que nenhum detector tinha o que medir, com o motivo.

    Um alerta prova que havia dado: a malha atravessando o chão mantém Contatos avaliado mesmo em um rig sem pés.
    """
    roles = set(buf.positions)
    out: dict[str, str] = {}
    if not roles:
        out = dict.fromkeys((CATEGORY_TIMING, CATEGORY_RIG_HYGIENE), "Nenhum osso com papel conhecido neste rig")
    if not roles & {"Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot", *EXTRA_ROLES}:
        if not any(len(chain) >= 3 for chain in rig_map.chains.values()):
            out[CATEGORY_ARCS_OVERLAP] = "O rig nao tem cabeca, maos, pes, cauda nem cadeia de 3 ossos"
    if not roles & {"LeftFoot", "RightFoot"}:
        out[CATEGORY_CONTACTS_WEIGHT] = "O rig nao tem pes: apoio, deslizamento e equilibrio nao foram medidos"
    elif contacts and not any(foot["frames"] for foot in contacts.values()):
        lowest = min(float(np.min(buf.positions[foot][:, 2])) for foot in contacts) - ground_z
        out[CATEGORY_CONTACTS_WEIGHT] = f"Os pes nunca pisam: ficam a {lowest:.2f} m ou mais do Chao Z. Se ha chao embaixo deles, acerte o Chao Z"
    seen = {issue.category for issue in issues}
    out = {category: reason for category, reason in out.items() if category not in seen}

    samples = [*buf.positions.values(), *buf.bone_positions.values(), *buf.rotations.values(), *buf.scales.values()]
    if samples and all(np.ptp(values, axis=0).max() < 1e-6 for values in samples):
        still = f"Nada se move entre f{buf.frames[0]} e f{buf.frames[-1]}"
        out.update(dict.fromkeys((CATEGORY_TIMING, CATEGORY_ARCS_OVERLAP), still))
    return out


def analyze_motion(
    context=None,
    armature_name: str | None = None,
    bone_map: Any = None,
    max_issues: int | None = None,
    profile: str | None = None,
    use_cache: bool = True,
    bone: str | None = None,
) -> AnalysisResult:
    """Analisa a action ativa sem editar rig, malha, pesos ou keyframes.

    Sem nome, vale o campo Alvo da cena e depois o objeto ativo; `armature_name` aceita o nome de qualquer objeto, e `bone`
    o de um osso de nome livre, medido como peça solta (veja `common.resolve_target`). O alvo escolhido e o porquê ficam em
    `target`; o que foi avaliado, em `coverage`. Personagem passa pelos detectores de corpo com o perfil pedido; objeto e
    osso avulso, pelos de objeto (PROP_THROW).
    Retorna um `AnalysisResult` tipado que também é 100% compatível com dict (`data['issues']`).
    """
    global _LAST_ANALYSIS
    context = _context(context)
    scene = context.scene
    active_profile, cfg = resolve_thresholds(scene, profile)
    target = resolve_target(context, armature_name, bone)
    if not target.character:
        _LAST_ANALYSIS = _analyze_object(context, target, max_issues, use_cache)
        return _LAST_ANALYSIS
    arm = target.obj
    if active_profile == OBJECT_PROFILE:
        raise RuntimeError(
            f"O perfil {OBJECT_PROFILE} mede um objeto por vez e '{arm.name}' tem {len(arm.data.bones)} ossos: "
            "informe o osso no campo Osso ou troque o perfil"
        )

    _require_evaluated(context, arm)
    raw_map = bone_map if bone_map is not None else getattr(scene, "motion_lens_bone_map", "{}")
    rig_map = resolve_rig(arm, raw_map)
    notes = [f"O Mapa JSON pede '{name}' para {role}, e o rig nao tem esse osso: ficou a escolha automatica"
             for role, name in parse_mapping(raw_map).items() if name not in arm.pose.bones]
    meshes = _meshes_of(arm, context)
    if not meshes and (off := _meshes_of(arm)):
        notes.append(f"Nenhuma malha foi medida contra o chao: {', '.join(m.name for m in off)} desligada ou fora da cena")
    contract_spec = load_contract(scene)
    allowed_scales = get_allowed_scale_frames_by_bone(contract_spec)

    buf = sample_motion(context, arm, rig_map, meshes, use_cache=use_cache)
    frames_list = [int(f) for f in buf.frames]

    # Análise de cor em movimento (ativa apenas quando checkbox estiver ligado e houver shader animado)
    color_data: dict[str, Any] = {"has_animated_color": False, "issues": []}
    if getattr(scene, "motion_lens_analyze_color", True):
        color_data = analyze_color_animation(
            context=context,
            target_obj=arm,
            frames=frames_list,
            use_cache=use_cache,
            force_analyze=False,
        )
    has_color_anim = bool(color_data.get("has_animated_color", False))
    color_active_motion = has_color_anim and float(color_data.get("mean_delta_e", 0.0)) > float(
        getattr(scene, "motion_lens_color_pause_threshold", 0.004)
    ) * 24.0 / buf.fps

    # Verifica se algum osso possui rotação ativa significativa (evita falso alerta de "pausa" quando só gira)
    has_active_rot = False
    for quats in buf.rotations.values():
        if len(quats) >= 2:
            dots = np.clip(np.abs(np.einsum("ij,ij->i", quats[:-1], quats[1:])), 0.0, 1.0)
            max_deg = float(np.max(np.degrees(2.0 * np.arccos(dots))))
            if max_deg > 0.35:
                has_active_rot = True
                break

    rest = {role: np.array(arm.matrix_world @ arm.data.bones[name].head_local) for role, name in buf.roles.items()}
    cfg = fit_thresholds(cfg, buf.fps, rest)

    def detect(seen: SampleBuffer):
        kin = analyze_kinematics(
            seen,
            cfg,
            allowed_scale_frames=allowed_scales,
            suppress_translation_pause=(color_active_motion or (has_color_anim and has_active_rot)),
        )
        feet = analyze_contacts(seen, kin[0], cfg)
        arcs = analyze_arcs_and_overlap(seen, rig_map, kin[0], cfg)
        body = analyze_balance_and_collisions(seen, feet[0], cfg, knee_axes(rest, rig_map))
        return kin, feet, arcs, body, [*kin[-1], *analyze_orientation(seen, cfg), *feet[-1], *arcs[-1], *body[-1]]

    kin, feet, arcs, body, body_issues = detect(buf)
    speed_np, acc_np, jrk_np, height_np, energy_np = kin[:5]
    arc_curvature, chain_lags, extra_status = arcs[:3]
    com_list, support_dist, collision_dist, angles = body[:4]
    ground = treadmill(buf, feet[0], cfg)
    if ground is not None:
        # Ciclo no lugar: o jogo anda com o personagem, então os alertas são os do corpo andando sobre um chão parado
        ride = -ground * np.arange(len(frames_list))[:, None]
        move = lambda tracks: {name: points + ride for name, points in tracks.items()}  # noqa: E731
        _, feet, _, _, body_issues = detect(replace(
            buf, positions=move(buf.positions), tails=move(buf.tails), bone_positions=move(buf.bone_positions), _legacy_vecs_cache=None))
        notes.append(f"Ciclo no lugar: os alertas contam o chao passando a {float(np.linalg.norm(ground)) * buf.fps:.2f} m/s sob os pes")
    contacts = feet[0]

    pos_vecs, rot_quats, scl_vecs, mesh_min_z_list = buf.legacy_vectors()
    speed_dict = {r: [float(v) for v in arr] for r, arr in speed_np.items()}
    acc_dict = {r: [float(v) for v in arr] for r, arr in acc_np.items()}
    jrk_dict = {r: [float(v) for v in arr] for r, arr in jrk_np.items()}
    height_dict = {r: [float(v) for v in arr] for r, arr in height_np.items()}
    energy_list = [float(v) for v in energy_np]

    pre_contract = {
        "frames": frames_list,
        "contacts": contacts,
        "positions": pos_vecs,
        "scales": scl_vecs,
        "speed": speed_dict,
    }
    contract_result = check_contract(pre_contract, contract_spec)

    all_issues: list[Issue] = list(body_issues)
    if has_color_anim:
        all_issues.extend(color_data.get("_issue_objects", ()))

    for message in contract_result["violations"]:
        fix_list = ["fix_scale_cleaner"] if "permanece escalado fora da janela" in message else []
        all_issues.append(Issue(
            frame=frames_list[0],
            kind="contrato",
            category=CATEGORY_CONTRACT,
            bone="Action",
            score=3.0,
            detail=message,
            fix_ids=fix_list,
        ))

    missing = _without_data(buf, rig_map, all_issues, contacts, float(cfg["ground_z"]))

    def scores(with_contract: bool):
        return compute_scores(
            all_issues,
            frame_count=len(frames_list) * 24.0 / buf.fps,      # a conta é por segundo: 24 quadros a 24 por segundo
            profile_name=active_profile,
            has_active_contract=with_contract,
            has_color_animation=has_color_anim,
            missing=missing,
            fps=buf.fps,
        )

    # A nota mínima vale para o movimento: somar antes o pilar Contrato deixaria o próprio contrato levantar a nota
    min_contract_score = contract_spec.get("min_overall_score")
    if min_contract_score is not None and ((motion := scores(False)[0]) is None or motion < float(min_contract_score)):
        msg = f"Nota do movimento, sem o pilar Contrato, {_score_text(motion)}: abaixo do minimo contratual ({float(min_contract_score):.1f})"
        contract_result["violations"].append(msg)
        all_issues.append(Issue(
            frame=frames_list[0],
            kind="contrato",
            category=CATEGORY_CONTRACT,
            bone="Action",
            score=3.2,
            detail=msg,
        ))
    overall_score, category_scores = scores(bool(contract_result["checked"] or contract_result["violations"]))
    if min_contract_score is not None:
        contract_result["checked"].append("min_overall_score")

    all_issues.sort(key=lambda item: (-item.score, item.frame, item.bone))
    limit = max_issues if max_issues is not None else getattr(scene, "motion_lens_max_issues", 12)

    result = AnalysisResult(
        armature=arm.name,
        action=buf.action_name,
        profile=active_profile,
        frames=frames_list,
        fps=buf.fps,
        rig_map=rig_map,
        overall_score=overall_score,
        category_scores=category_scores,
        issues=all_issues[:limit],
        all_issues=all_issues,
        issue_count_total=len(all_issues),
        positions=pos_vecs,
        rotations=rot_quats,
        scales=scl_vecs,
        speed=speed_dict,
        acceleration=acc_dict,
        jerk=jrk_dict,
        height=height_dict,
        energy=energy_list,
        center_of_mass=com_list,
        support_distance=support_dist,
        collision_distance=collision_dist,
        arc_curvature=arc_curvature,
        chain_lags=chain_lags,
        angles=angles,
        mesh_min_z=mesh_min_z_list,
        contacts=contacts,
        contract=contract_result,
        extra_bones=extra_status,
        color_analysis=color_data,
        cache_stats=buf.cache_stats,
        target={
            **target.to_dict(), "how": target.chosen_by, "source": "blender", "frames": len(frames_list), "roles": sorted(rig_map.roles),
            "notes": notes,
        },
        coverage={**_coverage(category_scores), "juntas": sorted(speed_dict)},
    )
    _LAST_ANALYSIS = result
    return result


def build_report(
    context=None,
    armature_name: str | None = None,
    bone_map: Any = None,
    max_issues: int | None = None,
    analysis: AnalysisResult | dict[str, Any] | None = None,
    bone: str | None = None,
) -> str:
    data = analysis if analysis is not None else analyze_motion(context, armature_name, bone_map, max_issues, bone=bone)
    frames = data["frames"]
    rig_info = data.get("rig_map", {})
    rig_type = rig_info.get("rig_type", "custom") if isinstance(rig_info, dict) else getattr(rig_info, "rig_type", "custom")
    cache_mode = data.get("cache_stats", {}).get("mode", "n/a")

    rig_info = data.get("rig_map", {})
    rig_type = rig_info.get("rig_type", "custom") if isinstance(rig_info, dict) else getattr(rig_info, "rig_type", "custom")
    cache_mode = data.get("cache_stats", {}).get("mode", "n/a")
    target = data.get("target") or {}

    lines = [f"MOTION LENS {VERSION_TEXT} - diagnostico priorizado"]
    if rig_type == "object":
        lines = [f"MOTION LENS {VERSION_TEXT} - objeto lancado | ALVO: {target.get('name', data['armature'])}"]
    if target:
        lines.append(f"Alvo: {_target_text(target)} | escolhido por: {target['chosen_by']}")
    kind = "Objeto" if rig_type == "object" else "Armature"
    overall = data.get("overall_score")
    lines += [
        f"{kind}: {data['armature']} (rig: {rig_type}) | Action: {data.get('action', '-')} | Perfil: {data.get('profile', 'CUSTOM')}",
        f"Frames: {frames[0]}..{frames[-1]} ({len(frames)}) | {data['fps']:.3f} FPS | {len(frames) / data['fps']:.3f} s | Cache: {cache_mode}",
        f"SCORE GERAL: {_score_text(overall)}" + ("" if overall is None else " / 100.0"),
    ]

    pillars = list(data.get("category_scores", {}).values())
    if pillars:
        lines.append("Pilares: " + " | ".join(f"{p['label']}: {_score_text(p['score'], 0)}" for p in pillars))
        reasons: dict[str, list[str]] = {}
        for p in pillars:
            if p["score"] is None:
                reasons.setdefault(p.get("reason") or "sem dados", []).append(p["label"])
        lines += [f"  Sem dados: {', '.join(labels)} ({reason})" for reason, labels in reasons.items()]
    lines += [f"  Aviso: {note}" for note in target.get("notes", ())]

    if data["missing_roles"]:
        lines.append("Ossos nao resolvidos: " + ", ".join(data["missing_roles"]))
    if data["extra_bones"]:
        lines.append("Ossos extras: " + ", ".join(f"{k}={v}" for k, v in data["extra_bones"].items()))
    if data.get("chain_lags"):
        lags_txt = [
            f"{cname}: lag={info['avg_lag_frames']:+.1f}f ({info['status']})"
            for cname, info in data["chain_lags"].items()
        ]
        lines.append("Overlap de cadeias: " + ", ".join(lags_txt))

    lines.append("")
    lines.append("FRAMES SUSPEITOS (ordenados por relevancia; sao alertas, nao julgamento artistico)")
    if not data["issues"]:
        lines.append("  Nenhum alerta pelos limiares atuais.")
    for issue in data["issues"]:
        f_start = issue["frame"]
        f_end = issue.get("frame_end", f_start)
        f_str = f"f{f_start}..{f_end}" if f_end and f_end > f_start else f"f{f_start}"
        fixes = issue.get("fix_ids", [])
        fix_tag = f" [fix:{','.join(fixes)}]" if fixes else ""
        lines.append("  [%s] %-9s %-15s %-12s %s%s" % (
            _severity(issue["score"]), f_str, issue["kind"], issue["bone"], issue["detail"], fix_tag
        ))
        lines += [f"      {word}: {issue['metadata'][key]}" for key, word in (("cause", "causa"), ("change", "mudar")) if issue["metadata"].get(key)]
    omitted = data["issue_count_total"] - len(data["issues"])
    if omitted > 0:
        lines.append(f"  ... {omitted} alertas de menor prioridade omitidos")

    throw = data.get("throw") or {}
    if throw:
        spans = [f"{name} {end - start:.3f} s" for name, (start, end) in throw["phases"].items() if end > start]
        lines.extend(["", "FASES", "  " + " | ".join(spans)])
        lines.extend("  Nota: " + note for note in throw["notes"])

    lines.extend(["", "RESUMO DO MOVIMENTO" if rig_type == "object" else "RESUMO POR JUNTA"])
    for role in (data["speed"] if rig_type == "object" else ("Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot")):
        values = data["speed"].get(role)
        if not values:
            continue
        peak_i = max(range(len(values)), key=values.__getitem__)
        mean_v = sum(values[1:]) / max(1, len(values) - 1)
        lines.append(f"  {role:<10} pico {values[peak_i]:.3f} m/frame em f{frames[peak_i]} | media {mean_v:.3f}")

    if rig_type != "object":
        lines.extend(["", "CONTATO (histerese com rastreio de drift por apoio)"])
    for foot, info in data["contacts"].items():
        drift_val = info.get("max_drift", info["max_step_slide"])
        lines.append(
            f"  {foot}: {len(info['frames'])} baixos, {len(info['locked_frames'])} travados, "
            f"slide max {info['max_step_slide']:.3f} m/f, drift max {drift_val:.3f} m, z<={info['height_threshold']:.3f}"
        )
    valid_z = [z for z in data["mesh_min_z"] if z is not None]
    if valid_z:
        lines.append(f"  Malha: z minimo {min(valid_z):.4f} m")

    cdata = data.get("color_analysis", {})
    if cdata and cdata.get("has_animated_color"):
        lines.extend([
            "",
            f"COR & RITMO (SHADER) | modo: {cdata.get('mode', '-')} | res: {cdata.get('resolution', 0)}px | cache: {cdata.get('cache_mode', '-')}",
            f"  ΔE OKLab medio: {cdata.get('mean_delta_e', 0.0):.4f} | pico: {cdata.get('peak_delta_e', 0.0):.4f} | loop (f{frames[0]} vs f{frames[-1]}): {cdata.get('loop_delta_e', 0.0):.4f}",
            "  Cobertura, cores dominantes e paleta: so no modo Preciso" if cdata.get("mode") == "FAST" else
            f"  Cobertura tinta: min {cdata.get('coverage_min', 0.0) * 100:.1f}% | media {cdata.get('coverage_mean', 0.0) * 100:.1f}% | max {cdata.get('coverage_max', 0.0) * 100:.1f}%"
            f"\n  Cores dominantes: {cdata.get('dominant_count', 0)}"
            + (
                f" | paleta ref: {cdata.get('palette_matched_count', 0)}/{cdata.get('palette_expected_count', 0)}"
                if cdata.get("palette_expected_count", 0) > 0 else ""
            ),
            f"  Periodicidade: periodo={cdata.get('period_frames') or 'nenhum'} (autocorr {cdata.get('periodicity_score', 0.0):.2f}) | flashes/s max: {cdata.get('max_flashes_per_sec', 0.0):.1f}",
        ])

    lines.extend(["", "CONTRATO"])
    if data["contract"]["violations"]:
        lines.extend("  VIOLACAO: " + item for item in data["contract"]["violations"])
    else:
        lines.append("  Nenhuma violacao objetiva detectada.")
    lines.extend("  Nota: " + item for item in data["contract"]["notes"])
    lines.extend([
        "",
        "LIMITES: estes dados detectam descontinuidades e riscos mensuraveis; nao avaliam peso percebido, ritmo, intencao, silhueta subjetiva ou gosto.",
    ])
    return "\n".join(lines)
