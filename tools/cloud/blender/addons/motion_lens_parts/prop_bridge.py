"""Ponte entre os dois vocabulários do objeto lançado: o de quem dá a nota (`throw/`) e o do prop-audit (`prop_*.py`).

A nota é uma só e sai de `verdict`, com o contrato escrito em qualquer dos dois. As medidas do prop-audit continuam com os
nomes de sempre e saem de `measure`; elas não dão nota. `throw_track` e `prop_track` levam a trilha de um formato ao outro,
e `prop_issue` põe nos alertas de quem julga as chaves que o prop-audit sempre teve.
"""
from __future__ import annotations

from dataclasses import dataclass, replace
import re
from typing import Any, Iterable

import numpy as np

from .models import CATEGORY_COLOR, CATEGORY_CONTRACT, CATEGORY_HANDOFF, CategoryScore, Issue, SEVERITY_INFO, score_text
from .profiles import CATEGORY_WEIGHTS_BY_PROFILE
from .scoring import DEFAULT_COLOR_WEIGHT, compute_scores
from .throw.analyze import MOTION, analyze_track
from .throw.camera import Camera
from .throw.contract import KEYS as THROW_CONTRACT_KEYS
from .throw.result import PROFILE, ThrowReport, for_score
from .throw.track import SHORT_SIDE, MotionTrack as ThrowTrack, at_rest
from .trajectory import GODOT_TO_BLENDER, MotionTrack as PropTrack, ScreenCamera, _longest_line, parts_of, path_of, rest_shape


# Chaves do contrato do prop-audit. As do contrato de arremesso são outras: os dois cabem no mesmo JSON
PROP_CONTRACT_KEYS = ("limits", "release", "duration", "phases", "final_pose", "declared", "piece_size", "min_overall_score")
CHECKED = ("duration", "phases", "final_pose")          # o que o prop-audit confere e vira o pilar Contrato

# Limite do prop-audit -> (limite de quem dá a nota, fator de unidade). O que não está aqui não tem equivalente
LIMIT_NAMES: dict[str, tuple[str, float]] = {
    "handoff_window": ("handoff_direction_window_s", 1.0),
    "handoff_direction": ("handoff_direction_deg", 1.0),
    "handoff_speed_min": ("handoff_speed_min", 1.0),
    "handoff_speed_max": ("handoff_speed_max", 1.0),
    "handoff_shape": ("handoff_shape_per_frame", 1.0),
    "handoff_bend": ("bend_per_frame", 1.0),
    "handoff_position": ("position_jump_widths", 1.0),
    "handoff_spin_window": ("spin_reverse_window_s", 1.0),
    "handoff_spin_jump": ("spin_rate_jump_deg", 1.0 / 60.0),
    "screen_step": ("step_widths", 1.0),
    "peak_ratio": ("peak_over_mean", 1.0),
    "corner_angle": ("corner_deg_per_frame", 1.0),
    "pose_mm": ("final_position_m", 0.001),
    "pose_degrees": ("final_rotation_deg", 1.0),
}
_CHANNELS = {"escala": "tamanho"}                       # canais com outro nome em quem dá a nota

# Pilar -> como o prop-audit chama o canal dele; na passagem e na trajetória o nome já é o mesmo, fora os de `_CHANNELS`
_CANAL = {"timing": "ritmo", "contacts_weight": "pouso", "rig_hygiene": "dados", "screen_reading": "passo_na_tela", "spin": "giro_voo",
          "contract": "contrato"}
# Alerta -> qual dos seis defeitos do criador ele acusa. Pulo de lugar e pulo de ângulo ao soltar não são nenhum dos seis
DEFECT_OF: dict[str, int] = {
    "tranco_para_tras": 1, "quebra_de_direcao": 1,
    "velocidade_solta_do_gesto": 2, "tranco_de_aceleracao": 2,
    "teletransporte": 3,
    "troca_de_forma": 4, "forma_muda_rapido": 4,
    "lado_errado": 5,
    "giro_solto": 6, "inclinacao_solta": 6, "tranco_no_giro": 6,
}
SHAPE_CHANGES = ("troca_de_forma", "forma_muda_rapido", "deformacao_fora_da_janela")


def prop_contract(spec: dict[str, Any] | None) -> dict[str, Any]:
    """Só a parte do contrato escrita com as chaves do prop-audit."""
    return {key: value for key, value in (spec or {}).items() if key in PROP_CONTRACT_KEYS}


def throw_contract(spec: dict[str, Any] | None) -> tuple[dict[str, Any], list[str]]:
    """O contrato de quem dá a nota, com os limites do prop-audit traduzidos, e o que ficou sem equivalente."""
    own = {key: value for key, value in (spec or {}).items() if key not in PROP_CONTRACT_KEYS}
    limits, alone = dict(own.get("limites", {})), []
    for key, value in ((spec or {}).get("limits") or {}).items():
        if key in LIMIT_NAMES:
            name, factor = LIMIT_NAMES[key]
            limits.setdefault(name, float(value) * factor)
        else:
            alone.append(key)
    if limits:
        own["limites"] = limits
    return own, [f"Limite '{key}' do contrato so muda as medidas do prop-audit: a nota nao tem um igual" for key in alone]


def contract_issues(violations: Iterable[str], frame: int = 0, t: float = 0.0) -> list[Issue]:
    return [Issue(frame=frame, kind="contrato", bone="contrato", category=CATEGORY_CONTRACT, score=3.0, detail=text,
                  metadata={"channel": "contrato", "canal": "contrato", "t": round(float(t), 5), "t_end": None}) for text in violations]


def _excused(issue: Issue, windows, origin: float) -> dict[str, Any] | None:
    """A mudança de forma foi declarada no contrato para este instante? Devolve o que foi declarado.

    Só mudança de forma: tamanho zero, matriz espelhada e pose final errada usam os mesmos canais e nunca são smear.
    """
    if issue.kind not in SHAPE_CHANGES:
        return None
    for window in windows:
        channels = {_CHANNELS.get(name, name) for name in window.get("canais", ("esticao", "escala", "curvatura"))}
        start, end = window["t"]
        if issue.metadata.get("channel") in channels and start - 1e-4 <= issue.metadata["t"] - origin <= end + 1e-4:
            return {"kind": issue.kind, "frame": issue.frame, "motivo": window.get("motivo", "declarado no contrato")}
    return None


@dataclass
class Verdict:
    """A nota de um objeto e de onde ela veio. `report` é None quando ele não se move: não há voo a julgar."""

    overall_score: float | None
    category_scores: dict[str, CategoryScore]
    issues: list[Issue]
    report: ThrowReport | None
    excused: list[dict[str, Any]]
    violations: list[str]
    notes: list[str]


def with_color(pillars: dict[str, CategoryScore], issues: list[Issue], frames: int) -> tuple[float | None, dict[str, CategoryScore]]:
    """Junta o pilar Cor & Ritmo aos do movimento, com o peso dele, e refaz a média."""
    _alone, only = compute_scores(issues, frame_count=frames, profile_name=PROFILE, has_color_animation=True, missing=dict.fromkeys(pillars, ""))
    out = {k: replace(v, weight=v.weight * (1.0 - DEFAULT_COLOR_WEIGHT)) for k, v in pillars.items()}
    out[CATEGORY_COLOR] = only[CATEGORY_COLOR]
    known = [c for c in out.values() if c.evaluated]
    total = sum(c.weight for c in known)
    return round(sum(c.score * c.weight for c in known) / total, 2), {k: replace(c, weight=c.weight / total) for k, c in out.items()}


def verdict(track: ThrowTrack, spec: dict[str, Any] | None = None, violations: Iterable[str] = (), still: str = "",
            color: list[Issue] | None = None, color_frames: int = 1, extra: Iterable[Issue] = ()) -> Verdict:
    """A nota de um objeto lançado, e a única.

    `violations`: o que o prop-audit já conferiu do contrato e não cumpriu. `still`: por que não há movimento a julgar.
    `color`: os alertas do shader, quando a cor é animada (lista vazia também conta). `extra`: alertas de quem chama.
    """
    spec = spec or {}
    foreign = [key for key in spec if key not in PROP_CONTRACT_KEYS and key not in THROW_CONTRACT_KEYS]
    own, notes = throw_contract({key: value for key, value in spec.items() if key not in foreign})
    notes = [f"Chave de contrato sem efeito em objeto lancado: {key}" for key in foreign] + notes
    other, broken, extra = prop_contract(spec), list(violations), list(extra)
    frame, end, origin = int(track.meta.get("quadro_inicial", 0)) + len(track) - 1, float(track.t[-1]), track.release_time
    report, issues, excused = None, extra, []
    if not still:
        report = analyze_track(track, contract=own or None)
        for issue in report.issues:
            why = _excused(issue, other.get("declared") or (), origin)
            if why is None:
                issues.append(issue)
            else:
                excused.append(why)
        if excused:
            notes.append(f"{len(excused)} alerta(s) de forma fora da nota: a mudanca foi declarada no contrato")
        notes = report.notes + notes
    if report is None:
        missing = dict.fromkeys(CATEGORY_WEIGHTS_BY_PROFILE[PROFILE], still)
        blind = True
    else:
        missing = {key: item.reason for key, item in report.category_scores.items() if not item.evaluated}
        blind = all(key in missing for key in MOTION)
    checked = report is not None and any(other.get(key) for key in CHECKED)

    def score() -> tuple[list[Issue], float | None, dict[str, CategoryScore]]:
        found = issues + contract_issues(broken, frame, end)
        absent = {k: v for k, v in missing.items() if k != CATEGORY_CONTRACT or not (checked or broken)}
        overall, pillars = compute_scores(
            for_score(found), frame_count=int(round(max(track.flight_duration, 0.0) * 24.0)), profile_name=PROFILE,
            has_active_contract=True, missing=absent,
        )
        overall = None if blind else overall
        if color is not None:
            overall, pillars = with_color(pillars, color, color_frames)
            found = found + color
        return found, overall, pillars

    found, overall, pillars = score()
    least = other.get("min_overall_score")
    if least is not None and (overall is None or overall < float(least)):
        broken.append(f"Nota {score_text(overall, 1)} abaixo do minimo contratual ({float(least):.1f})")
        found, overall, pillars = score()
    found.sort(key=lambda item: (-item.score, item.frame, item.bone))
    said = [i.detail for i in found if i.category == CATEGORY_CONTRACT and i.severity != SEVERITY_INFO]
    return Verdict(overall, pillars, found, report, excused, said, notes)


def judge(track: ThrowTrack, spec: dict[str, Any] | None = None, violations: Iterable[str] = ()) -> ThrowReport:
    """O mesmo que `verdict`, no relatório de `throw.analyze.analyze_track`."""
    out = verdict(track, spec, violations)
    return replace(out.report, overall_score=out.overall_score, category_scores=out.category_scores, notes=out.notes, issues=out.issues)


# ---------------------------------------------------------------------- alertas no vocabulário do prop-audit

def prop_issue(issue: Issue, release: float | None, bone: str | None = None, shift: float = 0.0) -> Issue:
    """O alerta de quem julga com as chaves do prop-audit somadas às dele: canal, valor, limite, causa, receita, defeito...

    `release` está no tempo de quem julga; `shift` leva `t` para o da trilha do prop-audit, que em uma cena começa em zero.
    """
    known = issue.metadata
    channel = known.get("channel")
    canal = channel if issue.category in (CATEGORY_HANDOFF, "arcs_overlap") or channel == "contrato" else _CANAL.get(issue.category, channel)
    if channel == "tamanho" and issue.category == CATEGORY_HANDOFF:
        canal = "escala"
    if issue.kind == "ilusao_da_roda":
        canal = "giro_na_tela"
    # Um reflexo é o mesmo defeito, contado na causa; um aviso ficou dentro dos limites e não é defeito nenhum
    counts = issue.severity != SEVERITY_INFO or "reflex_of" in known
    return replace(issue, bone=issue.bone if bone is None else bone, metadata={
        **known, "canal": canal, "valor": known.get("measured"), "limite": known.get("limit"), "unidade": known.get("unit", ""),
        "t": round(float(known.get("t", 0.0)) + shift, 4),
        "desde_soltar_s": None if release is None else round(float(known.get("t", 0.0)) - release, 4),
        "causa": known.get("cause", issue.detail), "receita": known.get("change", ""), "defeito": DEFECT_OF.get(issue.kind) if counts else None,
    })


# ---------------------------------------------------------------------- trilhas

def _band(track: PropTrack) -> list[list]:
    """Rastro de que só se sabe o comprimento: linhas do lugar da carta para trás, no sentido do passo, largas como ela."""
    path, width, _unit = path_of(track)
    steps = np.diff(path, axis=0, prepend=path[:1])
    out = []
    for i, long in enumerate(track.trail):
        size = float(np.linalg.norm(steps[i]))
        if long <= 0.0 or size < 1e-6:
            out.append([])
            continue
        way = steps[i] / size
        side = np.array((-way[1], way[0])) * 0.5 * float(width[i])
        out.append([[(path[i] + k * side).tolist(), (path[i] + k * side - way * long).tolist()] for k in (-0.6, 0.0, 0.6)])
    return out


def _label(name: str) -> dict[str, Any]:
    """Grupo, gesto e slot pelo nome da gravação, como na leitura de `throw.track`."""
    found = re.fullmatch(r"(.+?)_(.+)_(\d+)", name) or re.fullmatch(r"(.+?)()_(\d+)", name)
    return {"grupo": found.group(1), "gesto": found.group(2), "slot": int(found.group(3))} if found else {"grupo": name, "gesto": ""}


def throw_track(track: PropTrack) -> ThrowTrack:
    """A trilha do prop-audit no formato de quem dá a nota, sem perder nada do que ela traz.

    O mundo passa a ter Z para cima; os eixos da peça, o tempo e a numeração dos quadros continuam os mesmos. A tela vai
    para a escala em que os limites em px foram medidos. Deslocar a tela inteira não muda passo nem direção: por isso o
    centro da câmera sai da conta, junto com o do dedo e o do rastro.
    """
    raw = track.extra.get("amostras") or {}
    raw = raw if raw.get("pos") is track.pos else {}    # trilha mexida ou reamostrada: o que veio por quadro não vale mais
    if "cena" in raw:
        return raw["cena"]
    if "lida" in raw and all(a is b for a, b in zip(raw["de"], parts_of(track))):
        read = raw["lida"]
        alvo = {"name": track.target.get("name", track.name), "type": track.target.get("type", "GRAVACAO"),
                "bone": track.target.get("bone"), "chosen_by": track.target.get("how", "trilha pedida")}
        return replace(read, cut=0 if track.release is None else track.release + 1,
                       meta={**read.meta, "alvo": alvo, "quadro_inicial": int(round(track.first_frame))})
    turn = np.eye(3) if track.z_up else GODOT_TO_BLENDER
    known = {k: v for k, v in track.extra.items() if k not in ("amostras", "pose_final", "objeto")}
    piece, goal = track.extra.get("objeto") or {}, track.extra.get("pose_final") or {}
    eye, camera, scale, shift = track.camera, raw.get("camera"), 1.0, np.zeros(2)
    if eye is not None:
        scale = SHORT_SIDE / min(eye.size)
        middle = np.array(eye.size, dtype=np.float64) * 0.5
        shift = middle - np.array(eye.center if eye.center is not None else middle)
        size = tuple(int(round(v * scale)) for v in eye.size)
        camera = Camera(turn @ eye.origin, turn @ eye.basis, eye.half_x, size)
        if float(np.abs(shift).max()) > 1.0 and "lado_do_slot" not in known and track.target.get("source") == "blender":
            off = float(eye.project(track.pos[-1:])[0, 0]) - middle[0]
            known["lado_do_slot"] = 0 if abs(off) < 0.06 * eye.size[0] else int(np.sign(off))
    elif camera is not None:
        scale = SHORT_SIDE / min(camera.screen)
        camera = replace(camera, screen=tuple(int(round(v * scale)) for v in camera.screen))

    def seen(points):
        return None if points is None else (np.asarray(points, dtype=np.float64) + shift) * scale

    lines = raw.get("rastro")
    if lines is None and track.trail is not None and eye is not None:
        lines = _band(track)
    if lines is not None and (scale != 1.0 or np.any(shift)):
        lines = [[seen(line).tolist() for line in item if len(line)] for item in lines]
    meta = {
        **_label(track.name), **known,
        "origem": "blender" if track.target.get("source") == "blender" else known.get("origem", "godot"),
        "alvo": {"name": track.target.get("name", track.name), "type": track.target.get("type", "GRAVACAO"),
                 "bone": track.target.get("bone"), "chosen_by": track.target.get("how", "trilha pedida")},
        "quadro_inicial": int(round(track.first_frame)),
    }
    out = ThrowTrack(
        name=track.name, t=track.t, pos=track.pos @ turn.T, base=np.einsum("ij,njk->nik", turn, track.matrix),
        cut=0 if track.release is None else track.release + 1, corpo=track.body, bend=track.bend, finger=seen(track.finger), camera=camera,
        px=seen(raw.get("px")), size_m=tuple(float(v) for v in track.size),
        outline=np.asarray(piece["contorno"], dtype=np.float64) if piece.get("contorno") else None,
        end_pos=turn @ np.asarray(goal["pos"], dtype=np.float64) if goal.get("pos") else None,
        end_base=turn @ np.asarray(goal["base"], dtype=np.float64).reshape(3, 3).T if goal.get("base") else None,
        trails=lines, stretch_mode=str(piece.get("modo", "plano")), meta=meta,
    )
    out = at_rest(out)
    return _on_frames(out, track) if track.target.get("source") == "blender" else out


def _on_frames(full: ThrowTrack, track: PropTrack) -> ThrowTrack:
    """Lida da cena em amostras finas, a trilha mostra os quadros dela e guarda as finas por baixo, como em `throw.blender_io`."""
    if full.fps < 1.5 * track.frame_rate:
        return full
    from .throw.blender_io import SceneTrack

    shown = full.resampled(track.frame_rate)
    keys = ("name", "t", "pos", "base", "cut", "corpo", "bend", "finger", "camera", "px", "size_m", "outline", "end_pos", "end_base", "trails",
            "stretch_mode")
    first = track.first_frame + float(shown.t[0] - full.t[0]) * track.frame_rate
    full.meta["quadro_inicial"] = int(round(first))
    return SceneTrack(**{key: getattr(shown, key) for key in keys}, meta=full.meta, dense=full)


def prop_track(track: ThrowTrack) -> PropTrack:
    """A mesma trilha no formato do prop-audit, com todas as amostras que a cena deu."""
    full = track if track.dense is None else track.dense
    known = track.meta.get("alvo") or {}
    target = {
        "name": known.get("name", track.name), "type": "OSSO" if known.get("bone") else known.get("type", "GRAVACAO"),
        "bone": known.get("bone"), "source": "blender" if track.meta.get("origem") == "blender" else "json",
        "how": known.get("chosen_by", "trilha pedida"), "eixo_vertical": "Z", "notas": list(track.meta.get("notas") or ()),
    }
    camera = None
    if full.camera is not None and full.camera.moving:
        target["sem_camera"] = "a camera se move ou troca durante a animacao: esta medida so vale com camera parada"
    elif full.camera is not None:
        camera = ScreenCamera(full.camera.origin, full.camera.basis, full.camera.half, tuple(map(float, full.camera.screen)))
    elif track.meta.get("sem_camera"):
        target["sem_camera"] = track.meta["sem_camera"]
    out = PropTrack(
        name=track.name, t=full.t - full.t[0], pos=full.pos, matrix=full.base,
        body=np.ones((len(full), 2)) if full.corpo is None else np.asarray(full.corpo, dtype=np.float64),
        bend=full.bend, finger=full.finger, release=full.cut - 1 if full.cut > 1 else None, camera=camera, size=tuple(full.size_m),
        target=target, first_frame=float(track.meta.get("quadro_inicial", 0)), frame_rate=track.fps,
        trail=None if full.trails is None else np.array([_longest_line(item) for item in full.trails]),
        extra={"amostras": {"pos": full.pos, "cena": track}},
    )
    if full.corpo is None:
        # Escala que nunca muda é o tamanho da peça, não esticão
        rest = rest_shape(out, None)
        if float(np.abs(rest - 1.0).max()) > 1e-4:
            out.matrix = out.matrix / np.array((rest[0], rest[1], 1.0))
            out.size = (out.size[0] * float(rest[0]), out.size[1] * float(rest[1]))
    return out


def measure(track: ThrowTrack, spec: dict[str, Any] | None = None) -> dict[str, Any]:
    """As medidas do prop-audit para esta trilha (`prop_analysis.measure_track`). Quem dá a nota é `verdict`."""
    from .prop_analysis import measure_track

    wanted = {key: value for key, value in prop_contract(spec).items() if key not in ("release", "piece_size", "min_overall_score")}
    return measure_track(prop_track(track), wanted)


__all__ = [
    "CHECKED", "DEFECT_OF", "LIMIT_NAMES", "PROP_CONTRACT_KEYS", "THROW_CONTRACT_KEYS", "Verdict", "contract_issues", "judge", "measure",
    "prop_contract", "prop_issue", "prop_track", "throw_contract", "throw_track", "verdict", "with_color",
]
