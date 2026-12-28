"""Análise de objeto lançado (PROP_THROW) no formato do prop-audit: as medidas daqui, a nota e os alertas de quem julga.

Quem dá a nota, os pilares, os alertas e os defeitos de 1 a 6 é `throw/`, por `prop_bridge.verdict`: há um veredito só, o
mesmo de `ml.py analyze` e da análise pelo painel. Daqui saem as medidas (passagem, voo, giro, tela, pouso) com os nomes de
sempre. O que os detectores daqui apontam e a nota não acusa nunca some calado: vira aviso sem peso quando fala de algo que
ela não olha (`notices`) e, quando ela olhou e discordou, fica em `fora_da_nota`.
"""
from __future__ import annotations

from dataclasses import replace
from typing import Any

import numpy as np

from .analyzers.handoff import analyze_handoff, compare_gestures, unit_digits
from .analyzers.prop_motion import (
    analyze_flight,
    analyze_landing,
    analyze_screen,
    analyze_spin,
    check_final_pose,
    find_contact,
    phases_of,
)
from .models import CATEGORY_RIG_HYGIENE, Issue, NOT_EVALUATED, SEVERITY_INFO, score_text
from .prop_bridge import DEFECT_OF, PROP_CONTRACT_KEYS, THROW_CONTRACT_KEYS, prop_issue, throw_track, verdict
from .prop_limits import PROP_LIMITS, resolve_prop_limits
from .scoring import prop_pillars
from .throw.hygiene import mend
from .throw.influence import analyze_influence
from .throw.limits import describe_limits
from .throw.result import Take
from .trajectory import FINE_RATE, MotionTrack, REFERENCE_FPS, apply_contract, decompose, grid, path_of, resample


PROP_PROFILE = "PROP_THROW"
DEFECTS: dict[int, str] = {
    1: "Tranco para tras",
    2: "Velocidade sem relacao com o gesto",
    3: "Teletransporte",
    4: "Troca de forma",
    5: "Lado errado",
    6: "Giro solto",
}
CONTRACT_CHECKS = ("duration", "phases", "final_pose")     # só estas dão nota ao pilar Contrato; o resto configura
CONTRACT_KEYS = PROP_CONTRACT_KEYS

# O que os detectores daqui acusam e a nota pode não acusar -> (alertas dela que já contam o mesmo, por que é só um aviso)
NOTICE_ONLY: dict[str, tuple[tuple[str, ...], str]] = {
    "tranco_para_tras": (("tranco_para_tras", "quebra_de_direcao", "pulo_de_posicao"), "devagar assim a carta nao tem um rumo que se note"),
    "mudanca_direcao": (("tranco_para_tras", "quebra_de_direcao", "pulo_de_posicao"), "devagar assim a carta nao tem um rumo que se note"),
    "giro_solto": (("giro_solto", "inclinacao_solta", "tranco_no_giro", "pulo_de_rotacao"), "a carta quase nao girava na mao, ou a troca e pequena"),
    "assentamento_cortado": ((), "a nota nao cobra o esticao do ultimo quadro, que pode ainda estar voltando"),
    "fora_do_slot": ((), "quem pesa a pose pedida e o pilar Contrato"),
    "torta_no_slot": ((), "quem pesa a pose pedida e o pilar Contrato"),
    "quadro_faltando": (("buraco_no_tempo",), "fora da passagem e do voo, um quadro que falta nao muda as medidas"),
}


def _hygiene(track: MotionTrack) -> tuple[dict[str, Any], list[Issue]]:
    """Dados estragados: amostra inválida, peça espelhada ou quadros faltando."""
    issues: list[Issue] = []

    def add(index: int, kind: str, value: float, detail: str, recipe: str) -> None:
        issues.append(Issue(
            frame=track.frame_at(float(track.t[index])), kind=kind, bone=track.name, category=CATEGORY_RIG_HYGIENE, score=3.0,
            detail=detail, metadata={"canal": "dados", "valor": value, "t": round(float(track.t[index]), 4), "causa": detail, "receita": recipe}))

    mirrored = np.flatnonzero(np.linalg.det(track.matrix) <= 0.0)
    if len(mirrored):
        add(int(mirrored[0]), "peca_espelhada", float(len(mirrored)), f"{len(mirrored)} amostra(s) com escala negativa ou zero",
            "tirar a escala negativa")
    gaps = np.diff(track.t)
    late = np.flatnonzero(gaps > 1.75 * np.median(gaps))
    if len(late):
        add(int(late[0]) + 1, "quadro_faltando", float(gaps[late[0]]), f"{len(late)} buraco(s) no tempo da trilha",
            "gravar de novo sem quadros perdidos")
    return {"status": "AVALIADO", "amostras": len(track.t), "amostras_por_segundo": round(1.0 / float(np.median(gaps)), 2)}, issues


def _check_contract(result: dict[str, Any], spec: dict[str, Any], track: MotionTrack) -> tuple[list[str], list[str]]:
    violations: list[str] = []
    notes: list[str] = []                               # chave que ninguém daqui conhece: quem dá a nota avisa (`prop_bridge.verdict`)
    violations.extend(item.detail for item in result["pose_issues"])
    length = result["flight"].get("duracao_voo_s")
    for key, sign in (("min", 1.0), ("max", -1.0)):
        limit = (spec.get("duration") or {}).get(key)
        if limit is None:
            continue
        if length is None:
            violations.append("Duracao pedida, mas nao ha voo para medir")
        elif sign * (length - float(limit)) < -1e-4:
            violations.append(f"Voo dura {length:.3f} s; o contrato pede {key} {float(limit):.3f} s")
    origin = float(track.t[0]) if track.release_time is None else track.release_time
    for name, span in (spec.get("phases") or {}).items():
        found = result["phases"].get(name)
        if found is None:
            violations.append(f"Fase '{name}' nao existe nesta trilha")
            continue
        for edge, want, got in zip(("comeca", "termina"), span, found):
            if want is not None and abs(got - origin - float(want)) > 1.0 / REFERENCE_FPS + 1e-4:
                violations.append(f"Fase '{name}' {edge} em {got - origin:.3f} s; o contrato pede {float(want):.3f} s")
    return violations, notes


def measure_track(track: MotionTrack, contract: dict[str, Any] | None = None) -> dict[str, Any]:
    """As medidas de uma trilha, sem nota. Em `found`, o que os detectores daqui apontam; em `still`, por que não há movimento."""
    spec = dict(contract or {})
    cfg = resolve_prop_limits(spec.get("limits"))
    track = apply_contract(track, spec)
    for values, label in ((track.t, "tempo"), (track.pos, "posicao"), (track.matrix, "matriz"), (track.body, "esticao"),
                          (track.bend, "curvatura"), (track.finger, "dedo"), (track.trail, "rastro")):
        if values is not None and not np.all(np.isfinite(values)):
            raise ValueError(f"A trilha '{track.name}' tem {label} invalido (NaN ou infinito)")
    ref = resample(track, grid(track, REFERENCE_FPS))
    path, width, unit = path_of(ref)
    shape = decompose(ref.matrix)
    short = len(ref.t) < 4
    static = (short or (float(np.ptp(ref.pos, axis=0).max()) < 1e-3 * float(shape[1][:, 2].max()) * max(track.size)
              and float(np.ptp(path, axis=0).max()) < 1e-3 * float(width.max())
              and float(np.abs(np.diff(ref.matrix, axis=0)).max()) < 1e-6 and float(np.abs(np.diff(ref.body, axis=0)).max()) < 1e-6))
    if static:
        empty = {"status": NOT_EVALUATED, "motivo": "trilha curta demais: menos de 4 quadros a 60 por segundo" if short else "a peca nao se move"}
        handoff, flight, spin, screen, landing, hygiene = (dict(empty) for _ in range(6))
        groups: dict[str, list[Issue]] = {}
        contact, phases = len(ref.t) - 1, {}
    else:
        contact = find_contact(ref)
        handoff, i1 = analyze_handoff(track, ref, cfg, contact)
        flight, i2 = analyze_flight(track, ref, cfg, contact)
        spin, i3 = analyze_spin(track, ref, cfg, contact)
        screen, i4 = analyze_screen(track, ref, cfg, contact)
        landing, i5 = analyze_landing(track, ref, cfg, contact)
        hygiene, i6 = _hygiene(track)
        phases = phases_of(ref, cfg, contact)
        groups = {"handoff": i1, "flight": i2, "spin": i3, "screen": i4, "landing": i5, "hygiene": i6}
    pose_issues: list[Issue] = []
    if spec.get("final_pose"):
        measured, pose_issues = check_final_pose(track, cfg, spec["final_pose"])
        landing.update(measured)
        groups["pose"] = pose_issues
    issues = [item for found in groups.values() for item in found]
    warnings = []
    if track.frame_rate < 0.9 * REFERENCE_FPS:
        what = "gravacao" if track.target.get("source") == "json" else "cena (se tiver uma chave em cada quadro)"
        warnings.append(f"{what} a {track.frame_rate:.0f} quadros por segundo: um salto de um quadro se espalha na analise a 60; "
                        "salto de posicao pode sair como direcao ou velocidade, salto de rotacao como giro, e mudanca pequena de forma pode passar; "
                        "grave a 60 ou mais "
                        "(self-test --rate mostra o que se enxerga nessa taxa)")
    told = [track.target["sem_camera"]] if track.target.get("sem_camera") else []
    warnings += dict.fromkeys(told + list(track.target.get("notas", ())))       # o que a leitura da cena supôs, como no painel
    result: dict[str, Any] = {
        "schema": "arenamon.motion-lens-prop/1.1", "profile": PROP_PROFILE, "target": dict(track.target), "unit": unit,
        "coverage": {
            "avaliado": [], "nao_avaliado": {},
            "amostras_da_fonte": len(track.t), "amostras_finas_por_segundo": FINE_RATE,
            "amostras_finas": "interpoladas" if track.target.get("source") == "json" else "lidas da animacao",
            "tem": {"camera": track.camera is not None, "dedo": track.finger is not None, "curvatura": track.bend is not None,
                    "rastro": track.trail is not None, "instante_de_soltar": track.release is not None},
            "avisos": warnings,
        },
        "pose_issues": pose_issues,
        "handoff": handoff, "flight": flight, "spin": spin, "screen": screen, "landing": landing, "hygiene": hygiene,
        "phases": phases, "excused": [], "contract": {"violations": [], "notes": []},
        "release_frame": None if track.release is None else track.frame_at(track.release_time),
        "contact_t": float(ref.t[contact]), "frames": len(ref.t),
    }
    start = ref.release or 0
    result["shape_curve"] = []
    if not static and contact > start:
        grid_t = np.linspace(0.0, 1.0, 17)
        spots = np.interp(grid_t, np.linspace(0.0, 1.0, contact - start + 1), np.arange(start, contact + 1))
        curve = np.column_stack([np.interp(spots, np.arange(len(path)), path[:, k]) for k in range(path.shape[1])])
        result["shape_curve"] = (curve - path[start] - grid_t[:, None] * (path[contact] - path[start])).round(2 + unit_digits(unit)).tolist()

    violations, notes = _check_contract(result, spec, track) if spec else ([], [])
    result["contract"] = {"violations": violations, "notes": notes}
    del result["pose_issues"]
    result["found"], result["still"] = issues, empty["motivo"] if static else ""
    result["limits"] = {key: {"valor": value, "unidade": PROP_LIMITS[key][1],
                              "origem": "contrato" if key in (spec.get("limits") or {}) else PROP_LIMITS[key][2]}
                        for key, value in cfg.items()}
    return result


def left_out(found: list[Issue], judged: list[Issue]) -> tuple[list[Issue], list[dict[str, Any]]]:
    """O que os detectores daqui apontam e a nota não acusa: (avisos sem peso, o que ela olhou e não considerou alerta)."""
    kinds = {item.kind for item in judged}
    notices, outside = [], []
    for item in found:
        if item.kind in NOTICE_ONLY:
            same, why = NOTICE_ONLY[item.kind]
            if not kinds.intersection(same):
                notices.append(replace(item, score=0.5, severity="", detail=f"{item.detail}. Aviso sem peso na nota: {why}",
                                       metadata={**item.metadata, "defeito": None}))
        elif not any(DEFECT_OF.get(kind) == item.metadata.get("defeito") or kind == item.kind for kind in kinds):
            outside.append({"kind": item.kind, "quadro": item.frame, "canal": item.metadata["canal"], "valor": item.metadata["valor"],
                            "detalhe": item.detail, "motivo": "quem da a nota mede isto e nao viu passar do limite"})
    return notices, outside


def analyze_track(track: MotionTrack, contract: dict[str, Any] | None = None, extra_issues: list[Issue] | None = None,
                  has_color: bool = False, color_frames: int | None = None) -> dict[str, Any]:
    """Analisa uma trilha e devolve notas, alertas, medidas e cobertura. Não toca na cena.

    `extra_issues`: alertas de quem chama, que entram na nota; com `has_color`, são os do shader e formam o pilar de cor.
    """
    spec = dict(contract or {})
    track = apply_contract(track, spec)
    result = measure_track(track, spec)
    found, still = result.pop("found"), result.pop("still")
    extra = list(extra_issues or ())
    view = throw_track(track)
    said = verdict(view, spec, result["contract"]["violations"], still, color=extra if has_color else None,
                   color_frames=color_frames or max(1, int(round(track.duration * 24.0))), extra=() if has_color else extra)
    notices, result["fora_da_nota"] = left_out(found, said.issues)
    name, shift = str(track.target.get("bone") or track.name), float(track.t[0] - view.t[0])
    release = None if track.release is None else view.release_time
    theirs = {id(item) for item in extra}
    issues = [item if id(item) in theirs else prop_issue(item, release, name, shift) for item in said.issues]
    result["all_issues"] = sorted(issues + notices, key=lambda item: (-item.score, item.frame, item.kind))
    result["overall_score"], result["category_scores"] = said.overall_score, prop_pillars(said.category_scores)
    result["excused"] = said.excused
    result["contract"]["violations"], result["contract"]["notes"] = said.violations, result["contract"]["notes"] + said.notes
    pillars = result["category_scores"]
    result["coverage"].update(avaliado=[key for key, item in pillars.items() if item.evaluated],
                              nao_avaliado={key: item.reason for key, item in pillars.items() if not item.evaluated})
    result["medidas_da_nota"] = {} if said.report is None else said.report.to_dict(limits=False)["measures"]
    result["limites_da_nota"] = {} if said.report is None else limits_table(said.report.limits)
    return result


def limits_table(used: dict[str, float] | None = None) -> dict[str, Any]:
    """Os limites que valem para a nota, no formato de `limits`."""
    return {row["name"]: {"valor": row["value"], "unidade": row["unit"], "origem": "contrato" if row["changed"] else row["source"],
                          "descricao": row["text"]} for row in describe_limits(used)}


def analyze_tracks(tracks: dict[str, MotionTrack], contract: dict[str, Any] | None = None,
                   color: dict[str, tuple[list[Issue], int]] | None = None) -> dict[str, Any]:
    """Analisa várias gravações e compara a influência do gesto. A pior aparece primeiro.

    `color`: trilha -> (alertas do shader animado, quadros em que ele foi visto), para quem lê de uma cena.
    """
    painted = color or {}
    takes = {name: analyze_track(track, contract, painted[name][0], True, painted[name][1]) if name in painted else analyze_track(track, contract)
             for name, track in tracks.items()}
    influence = compare_gestures(takes)
    together = _judge_together(tracks, takes, influence)
    return {
        "schema": "arenamon.motion-lens-prop-set/1.1", "takes": takes, "influence": influence, "set_issues": together,
        "defects": summarize_defects(takes, influence, together),
        "worst_first": sorted(takes, key=lambda name: (takes[name]["overall_score"] is None, takes[name]["overall_score"] or 0.0)),
    }


def _judge_together(tracks: dict[str, MotionTrack], takes: dict[str, Any], influence: dict[str, Any]) -> list[Issue]:
    """O que só o conjunto mostra, por quem dá a nota (`throw.influence`): a força e o lado do gesto mandam no voo?

    Completa `influence` com as medidas dele e com a leitura dele: `forca_influencia` não pode dizer uma coisa e o alerta, outra.
    """
    moving = {name: track for name, track in tracks.items() if takes[name]["medidas_da_nota"]}
    views = {name: mend(Take(throw_track(track), {key: item["valor"] for key, item in takes[name]["limites_da_nota"].items()}))
             for name, track in moving.items()}
    if not views:
        influence["da_nota"] = {"status": NOT_EVALUATED, "motivo": "nenhuma gravacao tem movimento"}
        return []
    found = analyze_influence(list(views.values()))
    slots = found.measures.get("slots", [])
    influence["da_nota"] = {"status": NOT_EVALUATED, "motivo": found.reason} if found.reason else {
        "status": "AVALIADO", "slots": slots, "leitura": found.notes}
    for group in influence["grupos"]:
        places = {(str(views[name].track.meta.get("grupo", "")), views[name].track.meta.get("slot")) for name in group["gravacoes"] if name in views}
        row = next((row for row in slots if places == {(row["group"], row["slot"])} and "peak_gain" in row), None)
        if row is not None:
            helps = row["peak_gain"] >= takes[group["gravacoes"][0]]["limites_da_nota"]["influence_peak_gain"]["valor"]
            group["forca_influencia"] = bool(helps)
            group["leitura"] = "mais forca da mais velocidade" if helps else "a forca do gesto nao aumenta a velocidade do voo"
    out = []
    for issue in found.issues:
        # O quadro é o da gravação que serve de exemplo: a forte do par, ou a que mais puxou para o lado contrário
        name = issue.metadata["tracks"][-1] if issue.kind == "velocidade_solta_do_gesto" else next(
            name for name in issue.metadata["tracks"] if f"em {name} " in issue.detail)
        out.append(prop_issue(issue, tracks[name].release_time, name))
    return out


def summarize_defects(takes: dict[str, Any], influence: dict[str, Any] | None = None, together: list[Issue] = ()) -> list[dict[str, Any]]:
    """Os seis defeitos do criador: em que gravações cada um aparece, em cada uma e no conjunto (`together`)."""
    everything = [(name, [name], issue) for name, item in takes.items() for issue in item["all_issues"]]
    everything += [(issue.bone, issue.metadata["tracks"], issue) for issue in together]
    out = []
    for number, title in DEFECTS.items():
        found, where = [], set()
        for name, names, issue in everything:
            if issue.metadata.get("defeito") == number:
                where.update(names)
                found.append({
                    "gravacao": name, "quadro": issue.frame, "canal": issue.metadata["canal"], "valor": issue.metadata["valor"],
                    "limite": issue.metadata["limite"], "unidade": issue.metadata["unidade"],
                    "desde_soltar_s": issue.metadata["desde_soltar_s"], "detalhe": issue.detail,
                })
        entry: dict[str, Any] = {"defeito": number, "nome": title, "gravacoes": sorted(where), "ocorrencias": found}
        if number == 2 and influence:
            entry["influencia_da_forca"] = [{"gravacoes": g["gravacoes"], "forca": g["forca"], "pico": g["pico"], "leitura": g["leitura"]}
                                            for g in influence["grupos"]]
        out.append(entry)
    return out


def jsonable(value: Any) -> Any:
    if hasattr(value, "to_dict"):
        return jsonable(value.to_dict())
    if isinstance(value, dict):
        return {str(k): jsonable(v) for k, v in value.items()}
    if isinstance(value, (list, tuple, set)):
        return [jsonable(v) for v in value]
    if isinstance(value, np.ndarray):
        return jsonable(value.tolist())
    if isinstance(value, np.generic):
        return value.item()
    return value


def build_prop_report(result: dict[str, Any]) -> str:
    """Texto de uma trilha. Nunca diz que o visual está bom: isso é julgamento do criador."""
    target = result["target"]
    lines = [
        f"ALVO: {target.get('name')} ({target.get('type')}{', osso ' + target['bone'] if target.get('bone') else ''}) | escolhido por: {target.get('how')}",
        f"NOTA: {score_text(result['overall_score'], 1)}",
        "PILARES: " + " | ".join(f"{c.label}: {score_text(c.score)}" for c in result["category_scores"].values()),
    ]
    missing = result["coverage"]["nao_avaliado"]
    if missing:
        lines.append("NAO AVALIADO: " + "; ".join(f"{key} ({why})" for key, why in missing.items()))
    lines.extend("AVISO: " + text for text in result["coverage"]["avisos"])
    lines.extend("NOTA DE MEDIDA: " + text for text in result["contract"]["notes"])
    lines.append("ALERTAS (o que quebrou, quadro, quanto, causa e receita)")
    if all(issue.severity == SEVERITY_INFO for issue in result["all_issues"]):
        lines.append("  Nenhum alerta pelos limites atuais.")
    told = False
    for issue in sorted(result["all_issues"], key=lambda item: item.severity == SEVERITY_INFO):
        if issue.severity == SEVERITY_INFO and not told:
            lines.append("AVISOS (sem peso na nota)")
            told = True
        meta = issue.metadata
        since = meta.get("desde_soltar_s")
        when = f"q{issue.frame}" + (f" ({since:+.3f} s)" if since is not None else "")
        lines.append(f"  [{issue.severity}] {when} {meta.get('canal', '-')}: {issue.detail}")
        if meta.get("receita"):
            lines.append(f"      causa provavel: {meta['causa']} | receita: {meta['receita']}")
    lines.extend("  VIOLACAO: " + text for text in result["contract"]["violations"])
    lines.append("LIMITES: a nota mede continuidade e leitura; quem julga o visual e o criador.")
    return "\n".join(lines)
