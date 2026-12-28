"""Pilar Continuidade do gesto: compara os instantes antes e depois de soltar."""
from __future__ import annotations

import math
from typing import Any

import numpy as np

from ..models import CATEGORY_HANDOFF, Issue
from ..trajectory import MotionTrack, REFERENCE_FPS, decompose, path_of, rotation_steps


def over(value: float, limit: float) -> float:
    """Gravidade do estouro: 1.5 encostando no limite, até 4.5 em três vezes ou mais."""
    return 1.5 + 1.5 * min(2.0, max(0.0, value / max(limit, 1e-9) - 1.0))


def make_issue(source: MotionTrack, time: float, kind: str, channel: str, value: float, limit: float, unit: str,
               detail: str, cause: str, recipe: str, category: str, score: float | None = None,
               defect: int | None = None) -> Issue:
    return Issue(
        frame=source.frame_at(time), kind=kind, bone=str(source.target.get("bone") or source.name), category=category,
        score=over(value, limit) if score is None else score, detail=detail,
        metadata={
            "canal": channel, "valor": round(float(value), 4), "limite": round(float(limit), 4), "unidade": unit,
            "t": round(float(time), 4),
            "desde_soltar_s": None if source.release_time is None else round(float(time - source.release_time), 4),
            "causa": cause, "receita": recipe, "defeito": defect,
        },
    )


def angle_between(a: np.ndarray, b: np.ndarray) -> float:
    size = float(np.linalg.norm(a) * np.linalg.norm(b))
    return 0.0 if size < 1e-12 else math.degrees(math.acos(max(-1.0, min(1.0, float(a @ b) / size))))


def _heading(v: np.ndarray) -> float | None:
    """0 = direita, -90 = para cima, como o Y da tela."""
    return round(math.degrees(math.atan2(v[1], v[0])), 1) if len(v) == 2 else None


def finger_lag(track: MotionTrack) -> dict[str, Any] | None:
    """Afastamento (px) entre o dedo e a carta no arraste e, quando dá para separar dos dois, o atraso (s).

    Com o dedo a velocidade constante, atraso e afastamento fixo produzem a mesma trilha: aí o atraso fica None.
    """
    if track.finger is None or track.camera is None or track.release is None or track.release < 4:
        return None
    end = track.release + 1
    t, card, finger = track.t[:end], track.camera.project(track.pos[:end]), track.finger[:end]
    gap = np.linalg.norm(card - finger, axis=1)
    out: dict[str, Any] = {
        "distancia_media_px": round(float(gap.mean()), 1), "distancia_maxima_px": round(float(gap.max()), 1),
        "distancia_ao_soltar_px": round(float(gap[-1]), 1), "atraso_s": None,
        "motivo": "o dedo nao muda de velocidade o bastante para separar atraso de afastamento",
    }
    lags = np.arange(0.0, 0.1001, 0.0025)
    use = t - lags[-1] >= t[0]
    if use.sum() < 6 or float(np.ptp(finger, axis=0).max()) < 5.0:
        return out
    spread = []
    for lag in lags:
        offset = card[use] - np.column_stack([np.interp(t[use] - lag, t, finger[:, k]) for k in (0, 1)])
        spread.append(float(np.sqrt(np.mean(np.sum((offset - offset.mean(axis=0)) ** 2, axis=1)))))
    best = int(np.argmin(spread))
    near = lags[np.array(spread) < 1.15 * spread[best] + 0.5]
    out["atraso_faixa_s"] = [round(float(near.min()), 4), round(float(near.max()), 4)]
    if spread[0] > 1.5 * spread[best] + 1.0 and float(np.ptp(near)) <= 0.02:
        out["atraso_s"] = round(float(lags[best]), 4)
        del out["motivo"]
    return out


def lonely_jump(steps: np.ndarray, before: np.ndarray, r: int) -> float:
    """Tamanho do pulo quando só o passo do quadro em que solta destoa: o seguinte já segue como antes. Senão, zero."""
    extra = float(np.linalg.norm(steps[r] - 0.5 * (before + steps[r + 1])))
    after = [steps[r + 1]] + ([2.0 * steps[r + 1] - steps[r + 2]] if r + 2 < len(steps) else [])  # com e sem aceleração
    drift = min(float(np.linalg.norm(item - before)) for item in after)
    return extra if drift < 0.35 * extra else 0.0


def exit_side(path: np.ndarray, width: np.ndarray, start: int, contact: int) -> tuple[int, int, float]:
    """Lado por onde a carta sai: o maior desvio lateral da primeira metade do voo (um recuo pequeno não engana)."""
    lo, hi = sorted((float(path[start, 0]), float(path[contact, 0])))
    half = path[start + 1:start + 1 + max(1, (contact - start) // 2), 0]
    right, left = float(half.max()) - hi, lo - float(half.min())
    sign, reach = (1, right) if right >= left else (-1, left)
    at = start + 1 + int(np.argmax(sign * half))
    return (sign, at, reach) if reach > 0.35 * width[at] else (0, start + 1, max(0.0, reach))


def analyze_handoff(source: MotionTrack, ref: MotionTrack, cfg: dict[str, float],
                    contact: int) -> tuple[dict[str, Any], list[Issue]]:
    """`ref` é a trilha nos quadros de 1/60 s; `source` só serve para nomear o quadro da fonte."""
    r = ref.release
    if r is None or r < 1 or r + 2 >= len(ref.t):
        return {"status": "NAO_AVALIADO", "motivo": "sem instante de soltar com quadros antes e depois"}, []
    window = max(1, int(round(cfg["handoff_window"] * REFERENCE_FPS)))
    path, width, unit = path_of(ref)
    digits = unit_digits(unit)
    steps = np.diff(path, axis=0)
    size = np.linalg.norm(steps, axis=1)
    before = np.median(steps[max(0, r - window):r], axis=0)
    speed = float(np.linalg.norm(before))
    after = range(r, min(r + window, len(steps)))
    moving = speed * REFERENCE_FPS > cfg["rest_speed"] * width[r]
    issues: list[Issue] = []

    def add(index: int, *args, **kwargs):
        issues.append(make_issue(source, float(ref.t[index + 1]), *args, category=CATEGORY_HANDOFF, **kwargs))

    out: dict[str, Any] = {
        "status": "AVALIADO", "soltar_s": round(float(ref.t[r]), 4), "gesto": "em movimento" if moving else "parado",
        "unidade": unit, "velocidade_gesto": round(speed * REFERENCE_FPS, digits + 1),
        "direcao_gesto": _heading(before) if moving else None,
        "velocidade_primeiro_quadro": round(float(size[r]) * REFERENCE_FPS, digits + 1), "direcao_primeiro_quadro": _heading(steps[r]),
        "salto_aceleracao": round(float(np.linalg.norm(steps[r] - before)) * REFERENCE_FPS ** 2, digits),
        "arraste": finger_lag(source),
    }

    # Posição: só o passo da passagem destoa dos vizinhos
    extra = lonely_jump(steps, before, r)
    out["salto_posicao"] = round(extra, digits + 2)
    out["salto_posicao_mundo_m"] = round(float(np.linalg.norm(ref.pos[r + 1] - ref.pos[r])), 4)
    jumped = extra > cfg["handoff_position"] * width[r]
    if jumped:
        add(r, "salto_posicao", "posicao", extra / width[r], cfg["handoff_position"], "larguras",
            f"a carta pula {extra:.0f} {unit} no quadro em que solta",
            "o voo comeca de um ponto que nao e o da mao", "comecar o voo na posicao atual da carta")
    # Um pulo dentro do limite também não é mudança de direção nem de velocidade
    first = r + 1 if extra > 0.02 * width[r] else r

    # Direção e velocidade
    if moving:
        turns = [(angle_between(steps[i], before), i) for i in after
                 if i >= first and size[i] * REFERENCE_FPS > cfg["rest_speed"] * width[i]]
        worst, at = max(turns, default=(0.0, r))
        out["mudanca_direcao_graus"] = round(worst, 1)
        out["mudanca_direcao_primeiro_quadro"] = round(angle_between(steps[r], before), 1)
        if worst > cfg["handoff_direction"]:
            back = worst > 90.0
            add(at, "tranco_para_tras" if back else "mudanca_direcao", "direcao", worst, cfg["handoff_direction"], "graus",
                f"a direcao muda {worst:.0f} graus" + (": a carta recua contra o gesto" if back else " logo depois de soltar"),
                "a antecipacao do voo ignora para onde a mao ia",
                "sair com a velocidade do gesto e curvar aos poucos ate o slot", defect=1)
        ratio = float(size[first]) / speed
        out["razao_velocidade"] = round(ratio, 3)
        if not cfg["handoff_speed_min"] <= ratio <= cfg["handoff_speed_max"]:
            limit = cfg["handoff_speed_max"] if ratio > 1.0 else cfg["handoff_speed_min"]
            add(first, "velocidade_quebrada", "velocidade", ratio, limit, "x",
                f"o primeiro quadro anda {ratio:.2f} vez a velocidade do gesto", "o voo tem velocidade inicial fixa",
                "usar a velocidade do gesto como velocidade inicial da curva",
                score=over(ratio / limit if ratio > 1.0 else limit / max(ratio, 1e-6), 1.0), defect=2)
    else:
        out["mudanca_direcao_graus"] = None
        out["razao_velocidade"] = None
        top = max(float(size[i]) for i in after)
        share = float(size[r]) / max(top, 1e-9)
        out["saida_do_repouso"] = round(share, 3)
        if share > cfg["rest_departure"] and size[r] > 0.05 * width[r] and not jumped:
            add(r, "saida_seca", "velocidade", share, cfg["rest_departure"], "fracao",
                f"solta parada, ja anda {size[r]:.0f} {unit} no primeiro quadro, sem acelerar",
                "a velocidade inicial do voo nao parte do zero", "acelerar a partir do repouso", defect=2)
        toward = path[min(r + 9, contact)] - path[r]
        reach = float(np.linalg.norm(toward))
        if reach > 1e-6:
            behind = -(path[r:contact + 1] - path[r]) @ (toward / reach)
            out["antecipacao"] = round(max(0.0, float(behind.max())), digits + 1)

    # Aceleração brusca depois de soltar
    line = np.concatenate(([speed], size[r:min(r + 9, contact)]))
    burst = (0.0, 0, 0)
    for i in range(len(line)):
        for j in range(i + 1, min(i + 4, len(line))):
            gain = float(line[j] - line[i]) / float(width[r + j])
            if gain > cfg["burst_step"] and line[j] > cfg["burst_ratio"] * line[i] and gain > burst[0]:
                burst = (gain, i, j)
    peak = r + int(np.argmax(size[r:max(contact, r + 1)]))
    out["pico_voo"] = round(float(size[peak]) * REFERENCE_FPS, digits)
    out["pico_sobre_gesto"] = round(float(size[peak]) / speed, 2) if moving else None
    if burst[0]:
        _gain, i, j = burst
        add(r + j - 1, "aceleracao_brusca", "velocidade", burst[0], cfg["burst_step"], "larguras/quadro",
            f"de {line[i] * 60:.0f} para {line[j] * 60:.0f} {unit}/s em {j - i} quadro(s)",
            "a curva de tempo do voo e fixa e nao conhece a forca do gesto",
            "tirar a curva de tempo da velocidade ao soltar", defect=2)

    # Rotação e giro
    spin = rotation_steps(decompose(ref.matrix)[0])
    turning = np.linalg.norm(spin, axis=1)
    spin_before = np.median(spin[max(0, r - window):r], axis=0)
    rate = float(np.linalg.norm(spin_before))
    jump = float(np.linalg.norm(spin[r] - spin_before)) * REFERENCE_FPS
    out["giro_gesto_graus_s"] = round(rate * REFERENCE_FPS, 1)
    out["giro_primeiro_quadro_graus_s"] = round(float(turning[r]) * REFERENCE_FPS, 1)
    out["salto_giro_graus_s"] = round(jump, 1)
    twist = lonely_jump(spin, spin_before, r)
    out["salto_rotacao_graus"] = round(twist, 2)
    if twist * REFERENCE_FPS > cfg["handoff_spin_jump"]:
        add(r, "salto_rotacao", "rotacao", twist, cfg["handoff_spin_jump"] / REFERENCE_FPS, "graus",
            f"a carta vira {twist:.1f} graus de uma vez ao soltar", "o voo comeca de uma rotacao que nao e a da mao",
            "comecar o voo na rotacao atual da carta")
    elif twist < 0.5:
        spinning = rate * REFERENCE_FPS > cfg["rest_spin"]
        reverse = 0.0
        if spinning:
            count = max(1, int(math.ceil(cfg["handoff_spin_window"] * REFERENCE_FPS - 1e-6)))
            along = np.cumsum(spin[r:r + count] @ (spin_before / rate))
            reverse = max(0.0, -float(along.min()))
        out["giro_ao_contrario_graus"] = round(reverse, 1)
        top = float(turning[r:r + window].max())
        dry = not spinning and turning[r] > 2.0 and turning[r] > cfg["rest_departure"] * top
        strong = r + int(np.argmax(turning[r:max(min(r + 9, contact), r + 1)]))
        swing = angle_between(spin[r:r + 2].sum(axis=0), spin[strong]) if turning[r] > 2.0 else 0.0
        out["mudanca_eixo_giro_graus"] = round(swing, 1)
        found = []
        if reverse > 1.0:
            found.append((f"o giro anda {reverse:.0f} graus ao contrario do arraste", over(reverse, 1.0), reverse, 1.0, "graus"))
        if (spinning and jump > cfg["handoff_spin_jump"]) or dry:
            found.append((f"o giro vai de {rate * 60:.0f} para {turning[r] * 60:.0f} graus/s em um quadro",
                          over(jump, cfg["handoff_spin_jump"]), jump, cfg["handoff_spin_jump"], "graus/s"))
        if swing > cfg["handoff_axis"]:
            found.append((f"a carta se enrola e {(strong - r) / 60:.2f} s depois gira em outro eixo ({swing:.0f} graus)",
                          over(swing, cfg["handoff_axis"]), swing, cfg["handoff_axis"], "graus"))
        if found:
            lead = max(found, key=lambda item: item[1])
            add(r, "giro_solto", "giro", lead[2], lead[3], lead[4], "; ".join(item[0] for item in found),
                "o voo tem um giro proprio que nao herda o da mao", "somar o giro do voo a velocidade angular do gesto",
                score=lead[1], defect=6)

    # Tamanho, esticão e curvatura
    _rot, scale = decompose(ref.matrix)
    shape = scale[:, :2] / scale[:, 2:] * ref.body
    channels = {
        "escala": (np.expm1(np.abs(np.diff(np.log(scale[:, 2])))), cfg["handoff_shape"], scale[:, 2]),
        "esticao": (np.expm1(np.abs(np.diff(np.log(shape), axis=0)).max(axis=1)), cfg["handoff_shape"], shape),
    }
    if ref.bend is not None:
        channels["curvatura"] = (np.abs(np.diff(ref.bend)), cfg["handoff_bend"], ref.bend)
    changes: dict[str, float | None] = {"escala": None, "esticao": None, "curvatura": None}
    for channel, (delta, limit, values) in channels.items():
        at = max(after, key=lambda i: delta[i])
        value = float(delta[at])
        changes[channel] = round(value, 4)
        if value > limit:
            old, new = ("/".join(f"{x + 0.0:.2f}" for x in np.atleast_1d(np.round(values[i], 2))) for i in (at, at + 1))
            add(at, f"salto_{channel}", channel, value, limit, "por quadro",
                f"{channel} vai de {old} para {new} em um quadro",
                "o voo zera a forma que a carta tinha na mao", "dissolver a forma do arraste ao longo do voo", defect=4)
    out["mudanca_por_quadro"] = changes

    # Lado da saída
    out["lado"] = {"status": "NAO_AVALIADO", "motivo": "sem camera ou sem pouso"}
    if ref.camera is not None and contact > r + 2:
        middle = ref.camera.size[0] * 0.5
        lateral = moving and math.degrees(math.atan2(abs(before[0]), abs(before[1]) + 1e-9)) > cfg["side_angle"]
        slot = float(path[contact, 0]) - middle
        if lateral:
            want, why = int(np.sign(before[0])), "gesto"
        elif abs(slot) > 0.1 * ref.camera.size[0]:
            want, why = int(np.sign(slot)), "slot"
        else:
            want, why = 0, "gesto sem lado e slot do meio"
        side, at, reach = exit_side(path, width, r, contact)
        names = {-1: "esquerda", 0: "nenhum", 1: "direita"}
        out["lado"] = {"status": "AVALIADO" if want else "NAO_AVALIADO", "esperado": names[want], "criterio": why,
                       "medido": names[side], "desvio_px": round(reach, 0)}
        if want and side == -want:
            add(at - 1, "lado_errado", "lado", reach / width[at], 0.35, "larguras",
                f"sai pela {names[side]} ({reach:.0f} px alem da rota) e o {why} pede {names[want]}",
                "a rota do slot e fixa", "tirar o lado do gesto e, sem gesto lateral, do slot", defect=5)
    return out, issues


def unit_digits(unit: str) -> int:
    """Casas decimais a mais quando a medida está em metros: arredondar como pixel apagaria a diferença."""
    return 0 if unit == "px" else 3


def compare_gestures(results: dict[str, Any]) -> dict[str, Any]:
    """Quanto a direção e a força do gesto mudam o voo, comparando gravações que pousam no mesmo lugar."""
    groups: list[tuple[np.ndarray, list[tuple[str, dict[str, Any]]]]] = []
    for name, item in results.items():
        if item["handoff"].get("status") == "AVALIADO" and item["landing"].get("status") == "AVALIADO" and item["shape_curve"]:
            place = np.array(item["landing"]["ponto_final"])
            near = 0.5 * item["landing"]["largura"]
            members = next((m for spot, m in groups if len(spot) == len(place) and np.linalg.norm(spot - place) < near), None)
            if members is None:
                groups.append((place, [(name, item)]))
            else:
                members.append((name, item))
    out = []
    for _spot, members in groups:
        if len(members) < 2:
            continue
        unit = members[0][1]["unit"]
        digits = unit_digits(unit)
        members.sort(key=lambda pair: pair[1]["handoff"]["velocidade_gesto"])
        force = np.array([m["handoff"]["velocidade_gesto"] for _n, m in members])
        peak = np.array([m["handoff"]["pico_voo"] for _n, m in members])
        span = float(peak.max() / max(peak.min(), 1e-6) - 1.0)
        moving = float(np.ptp(force)) > 1e-6 and float(np.ptp(peak)) > 1e-6
        agree = float(np.corrcoef(force, peak)[0, 1]) if moving else 0.0
        curves = [np.array(m["shape_curve"]) for _n, m in members]
        path_gap = max(float(np.linalg.norm(a - b, axis=1).max()) for a in curves for b in curves)
        helps = agree > 0.5 and span > 0.15
        out.append({
            "gravacoes": [n for n, _m in members], "forca": force.round(digits).tolist(), "pico": peak.round(digits).tolist(),
            "variacao_do_pico": round(span, 3), "correlacao_forca_pico": round(agree, 3),
            "diferenca_de_caminho": round(path_gap, digits), "unidade": unit,
            "direcao_do_gesto": [m["handoff"]["direcao_gesto"] for _n, m in members],
            "direcao_primeiro_quadro": [m["handoff"]["direcao_primeiro_quadro"] for _n, m in members],
            "forca_influencia": bool(helps),
            "leitura": "mais forca da mais velocidade" if helps else "a forca do gesto nao aumenta a velocidade do voo",
        })
    return {"status": "AVALIADO" if out else "NAO_AVALIADO", "grupos": out}
