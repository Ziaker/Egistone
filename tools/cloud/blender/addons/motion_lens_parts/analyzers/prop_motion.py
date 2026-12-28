"""Timing, arcos, giro, leitura na tela e pouso de um objeto lançado."""
from __future__ import annotations

from typing import Any

import numpy as np

from ..models import CATEGORY_ARCS_OVERLAP, CATEGORY_LANDING, CATEGORY_SCREEN, CATEGORY_SPIN, CATEGORY_TIMING, Issue
from ..trajectory import (
    FINE_RATE,
    GODOT_TO_BLENDER,
    MotionTrack,
    REFERENCE_FPS,
    card_points,
    decompose,
    grid,
    path_of,
    resample,
    rest_shape,
    rotation_steps,
)
from .handoff import angle_between, make_issue, over, unit_digits


def find_contact(ref: MotionTrack) -> int:
    """Quadro em que a peça para: dali em diante não sai mais do lugar."""
    path, width, _unit = path_of(ref)
    away = np.linalg.norm(path - path[-1], axis=1) > 0.005 * width[-1]
    start = ref.release or 0
    if not away.any():
        return len(ref.t) - 1
    return int(min(len(ref.t) - 1, max(start + 1, np.flatnonzero(away)[-1] + 1)))


def _valleys(values: np.ndarray, ratio: float, floor: Any) -> list[tuple[int, float]]:
    """Quedas entre dois picos: (índice, fração do menor pico vizinho). Uma por vale."""
    out: list[tuple[int, float]] = []
    n = len(values)
    floor = np.broadcast_to(floor, n)
    for i in range(1, n - 1):
        if values[i] > values[i - 1] or values[i] > values[i + 1]:
            continue
        left = right = 0.0
        for j in range(i - 1, -1, -1):
            if values[j] < values[i]:
                break
            left = max(left, float(values[j]))
        for j in range(i + 1, n):
            if values[j] < values[i]:
                break
            right = max(right, float(values[j]))
        low = min(left, right)
        if low > floor[i] and values[i] < ratio * low:
            if out and float(values[out[-1][0]:i + 1].max()) < ratio * low:     # a mesma pausa: fica o ponto mais fundo
                if values[i] < values[out[-1][0]]:
                    out[-1] = (i, float(values[i] / low))
                continue
            out.append((i, float(values[i] / low)))
    return out


def analyze_flight(source: MotionTrack, ref: MotionTrack, cfg: dict[str, float],
                   contact: int) -> tuple[dict[str, Any], list[Issue]]:
    """Ritmo e arcos entre soltar e o contato."""
    r = ref.release or 0
    path, width, unit = path_of(ref)
    digits = unit_digits(unit)
    steps = np.diff(path, axis=0)
    size = np.linalg.norm(steps, axis=1)
    if contact - r < 3 or float(size[r:contact].max()) < 1e-3 * float(width[r]):
        return {"status": "NAO_AVALIADO", "motivo": "o objeto nao sai do lugar"}, []
    issues: list[Issue] = []
    flight = size[r:contact]
    mean, top = float(flight.mean()), int(np.argmax(flight))
    fine = resample(source, grid(source, FINE_RATE))
    begin = fine.release or 0
    quick = np.linalg.norm(np.diff(path_of(fine)[0], axis=0), axis=1)[begin:] * FINE_RATE
    # A grade de 1/60 arredonda o fim para um quadro inteiro; quem sabe quando a peça parou são as amostras da própria fonte
    held = source.release_time if source.release is not None else float(ref.t[r])
    landed = float(source.t[find_contact(source)])
    jerk = np.linalg.norm(np.diff(path[r:contact + 1], n=3, axis=0), axis=1)
    out: dict[str, Any] = {
        "status": "AVALIADO", "unidade": unit, "duracao_voo_s": round(landed - held, 4),
        "velocidade_media": round(mean * REFERENCE_FPS, digits + 1), "pico": round(float(flight[top]) * REFERENCE_FPS, digits + 1),
        "pico_t": round(float(ref.t[r + top + 1]), 4), "pico_240": round(float(quick.max()), digits + 1),
        "pico_sobre_media": round(float(flight[top]) / mean, 3),
        "jerk_maximo_larguras_por_quadro3": round(float(jerk.max()) / float(width[r + top]), 3),
    }
    if flight[top] > cfg["peak_ratio"] * mean:
        issues.append(make_issue(
            source, float(ref.t[r + top + 1]), "pico_de_velocidade", "ritmo", float(flight[top]) / mean, cfg["peak_ratio"], "x",
            f"o pico e {flight[top] / mean:.1f} vezes a velocidade media", "quase todo o caminho e feito em poucos quadros",
            "espalhar o caminho pelo tempo do voo", CATEGORY_TIMING))
    lone = [i for i in range(1, len(flight) - 1)
            if flight[i] > 2.0 * max(flight[i - 1], flight[i + 1]) and flight[i] > 0.25 * width[r + i]]
    out["picos_isolados"] = [source.frame_at(float(ref.t[r + i + 1])) for i in lone]
    for i in lone:
        issues.append(make_issue(
            source, float(ref.t[r + i + 1]), "pico_isolado", "ritmo", float(flight[i] / max(flight[i - 1], flight[i + 1])), 2.0, "x",
            f"um quadro anda {flight[i]:.0f} {unit} sozinho", "chave fora da curva", "alisar a chave desse quadro", CATEGORY_TIMING))
    stalls = _valleys(flight, cfg["stall_ratio"], 0.25 * width[r:contact])
    out["quase_paradas"] = [{"quadro": source.frame_at(float(ref.t[r + i + 1])), "fracao": round(v, 3)} for i, v in stalls]
    for i, share in stalls:
        issues.append(make_issue(
            source, float(ref.t[r + i + 1]), "quase_parada", "ritmo", share, cfg["stall_ratio"], "fracao",
            f"a carta cai para {flight[i]:.0f} {unit}/quadro e acelera de novo", "dois movimentos colados",
            "uma curva de tempo so, do gesto ao contato", CATEGORY_TIMING,
            score=over(cfg["stall_ratio"] / max(share, 1e-3), 1.0)))

    # Quinas: a passagem fica com o pilar Continuidade do gesto
    corners = [(angle_between(steps[i - 1], steps[i]), i) for i in range(r + 1, contact)
               if min(size[i - 1] / width[i], size[i] / width[i]) > 0.08]
    world = np.diff(ref.pos, axis=0)
    out["quina_maxima_graus"] = round(max((c for c, _i in corners), default=0.0), 1)
    out["quina_maxima_3d_graus"] = round(max((angle_between(world[i - 1], world[i]) for _c, i in corners), default=0.0), 1)
    previous = -9
    for turn, i in corners:
        if turn > cfg["corner_angle"]:
            if i - previous > 1:
                issues.append(make_issue(
                    source, float(ref.t[i]), "quina", "trajetoria", turn, cfg["corner_angle"], "graus/quadro",
                    f"a trajetoria vira {turn:.0f} graus em um quadro", "trechos de rota emendados",
                    "uma curva unica, com tangente continua", CATEGORY_ARCS_OVERLAP))
            previous = i
    return out, issues


def analyze_spin(source: MotionTrack, ref: MotionTrack, cfg: dict[str, float],
                 contact: int) -> tuple[dict[str, Any], list[Issue]]:
    """Giro da carta (em torno da própria normal) separado do tombo e da inclinação."""
    r = ref.release or 0
    rot, _scale = decompose(ref.matrix)
    spin = rotation_steps(rot)[r:contact]
    angle = np.linalg.norm(spin, axis=1)
    if len(angle) < 3 or float(angle.sum()) < 5.0:
        return {"status": "NAO_AVALIADO", "motivo": "a peca quase nao gira"}, []
    issues: list[Issue] = []
    own = np.einsum("nji,nj->ni", rot[r:contact], spin)
    axis_turn = [(angle_between(spin[i - 1], spin[i]), i) for i in range(1, len(spin)) if min(angle[i - 1], angle[i]) > 3.0]
    out: dict[str, Any] = {
        "status": "AVALIADO", "acumulado_graus": round(float(angle.sum()), 1), "giro_proprio_graus": round(float(own[:, 2].sum()), 1),
        "tombo_graus": round(float(np.linalg.norm(own[:, :2], axis=1).sum()), 1),
        "pico_graus_s": round(float(angle.max()) * REFERENCE_FPS, 0),
        "mudanca_de_eixo_maxima": round(max((a for a, _i in axis_turn), default=0.0), 1),
    }
    for turn, i in axis_turn:
        if turn > 120.0:
            issues.append(make_issue(
                source, float(ref.t[r + i + 1]), "giro_volta", "giro_voo", turn, 120.0, "graus",
                f"o eixo do giro vira {turn:.0f} graus em um quadro", "a interpolacao trocou de caminho (q e -q) ou o giro volta",
                "acumular o angulo em vez de interpolar poses", CATEGORY_SPIN))
    stalls = _valleys(angle, cfg["spin_stall"], 5.0)
    out["quase_paradas"] = [{"quadro": source.frame_at(float(ref.t[r + i + 1])), "fracao": round(v, 3)} for i, v in stalls]
    for i, share in stalls:
        issues.append(make_issue(
            source, float(ref.t[r + i + 1]), "giro_quase_para", "giro_voo", share, cfg["spin_stall"], "fracao",
            f"o giro cai para {angle[i]:.0f} graus/quadro ({share * 100:.0f}% dos picos vizinhos) e acelera de novo",
            "dois giros separados por uma pausa", "um giro unico, que acelera e desacelera uma vez", CATEGORY_SPIN,
            score=over(cfg["spin_stall"] / max(share, 1e-3), 1.0)))
    return out, issues


def _screen_steps(track: MotionTrack, start: float, end: float, cfg: dict[str, float]) -> dict[str, Any]:
    path, width, _unit = path_of(track)
    corners = track.camera.project(card_points(track)).reshape(len(track.t), -1, 2)
    angle = np.linalg.norm(rotation_steps(decompose(track.matrix)[0]), axis=1)
    rows = []
    for i in range(1, len(track.t)):
        if track.t[i] <= start + 1e-6 or track.t[i] > end + 1e-6:
            continue
        move = path[i] - path[i - 1]
        step = float(np.linalg.norm(move))
        gap = 0.0
        if step > 1e-6:
            unit = move / step
            gap = float((corners[i] @ unit).min() - (corners[i - 1] @ unit).max())
        rows.append({"i": i, "t": float(track.t[i]), "passo": step, "largura": float(width[i]),
                     "larguras": step / float(width[i]), "vao": max(0.0, gap), "giro": float(angle[i - 1])})
    return {"linhas": rows,
            "separadas": [x for x in rows if x["larguras"] > cfg["screen_step"] or x["vao"] > 0.0],
            "ambiguas": [x for x in rows if x["giro"] > cfg["alias_angle"]]}


def analyze_screen(source: MotionTrack, ref: MotionTrack, cfg: dict[str, float],
                   contact: int) -> tuple[dict[str, Any], list[Issue]]:
    """O que o olho consegue ligar de um quadro para o outro."""
    if ref.camera is None:
        return {"status": "NAO_AVALIADO", "motivo": source.target.get("sem_camera", "sem camera")}, []
    start = float(ref.t[ref.release or 0])
    end = float(ref.t[contact])
    main = _screen_steps(ref, start, end, cfg)
    lines = main["linhas"]
    if not lines or max(x["passo"] for x in lines) < 1e-3:
        return {"status": "NAO_AVALIADO", "motivo": "nada se move na tela"}, []
    out: dict[str, Any] = {
        "status": "AVALIADO", "passo_maximo_px": round(max(x["passo"] for x in lines), 1),
        "passo_maximo_larguras": round(max(x["larguras"] for x in lines), 2),
        "vao_maximo_px": round(max(x["vao"] for x in lines), 1),
        "giro_maximo_por_quadro": round(max(x["giro"] for x in lines), 1),
        "rastro": "informado" if ref.trail is not None else "nao informado pela gravacao", "por_fps": {},
    }
    for fps in (30, 60, 120):
        view = main if fps == 60 else _screen_steps(resample(source, grid(source, fps)), start, end, cfg)
        out["por_fps"][str(fps)] = {
            "passo_maximo_px": round(max((x["passo"] for x in view["linhas"]), default=0.0), 1),
            "poses_separadas": len(view["separadas"]), "giro_ambiguo": len(view["ambiguas"])}
    issues: list[Issue] = []
    linked = []
    for item in main["separadas"]:
        if ref.trail is not None and ref.trail[item["i"]] >= max(item["vao"], item["passo"] - item["largura"]):
            linked.append(source.frame_at(item["t"]))
            continue
        tail = "nada liga as duas poses" if item["vao"] > 0.0 else "as poses mal se encostam"
        if ref.trail is None:
            tail += "; a gravacao nao informa rastro"
        value = max(item["larguras"], cfg["screen_step"])
        issues.append(make_issue(
            source, item["t"], "teletransporte", "passo_na_tela", value, cfg["screen_step"], "larguras/quadro",
            f"anda {item['passo']:.0f} px ({item['larguras']:.1f} larguras) em um quadro, vao de {item['vao']:.0f} px: {tail}",
            "o caminho e longo demais para os quadros que ele tem", "distribuir o caminho ou cobrir o vao com rastro ou esticao",
            CATEGORY_SCREEN, defect=3))
    out["cobertos_por_rastro"] = linked
    for item in main["ambiguas"]:
        issues.append(make_issue(
            source, item["t"], "giro_ambiguo", "giro_na_tela", item["giro"], cfg["alias_angle"], "graus/quadro",
            f"gira {item['giro']:.0f} graus em um quadro: pode parecer parado ou ao contrario",
            "giro rapido demais para a taxa de quadros", "limitar o giro por quadro ou borrar na direcao dele", CATEGORY_SCREEN))
    return out, issues


def check_final_pose(source: MotionTrack, cfg: dict[str, float], final_pose: dict[str, Any]) -> tuple[dict[str, Any], list[Issue]]:
    """Compara a última amostra da fonte com a pose pedida, haja pouso ou não."""
    out: dict[str, Any] = {}
    issues: list[Issue] = []
    last = float(source.t[-1])
    # O contrato fala a língua do arquivo que ele descreve; a trilha de uma gravação está sempre com Y para cima
    axis = str(final_pose.get("eixo_vertical") or source.extra.get("eixo_gravado") or ("Z" if source.z_up else "Y")).upper()
    turn = np.eye(3) if (axis == "Z") == source.z_up else GODOT_TO_BLENDER if source.z_up else GODOT_TO_BLENDER.T
    if "pos" in final_pose:
        place = float(np.linalg.norm(source.pos[-1] - turn @ np.array(final_pose["pos"], dtype=np.float64))) * 1000.0
        out["erro_posicao_mm"] = round(place, 4)
        if place > cfg["pose_mm"]:
            issues.append(make_issue(
                source, last, "fora_do_slot", "pouso", place, cfg["pose_mm"], "mm", f"termina a {place:.1f} mm do slot",
                "a curva nao fecha na pose final", "terminar exatamente na pose do slot", CATEGORY_LANDING))
    if "base" in final_pose:
        goal = decompose(turn @ np.array(final_pose["base"], dtype=np.float64).reshape(3, 3).T)[0]
        tilt = float(np.linalg.norm(rotation_steps(np.stack((goal, decompose(source.matrix[-1])[0])))[0]))
        out["erro_rotacao_graus"] = round(tilt, 4)
        if tilt > cfg["pose_degrees"]:
            issues.append(make_issue(
                source, last, "torta_no_slot", "pouso", tilt, cfg["pose_degrees"], "graus",
                f"termina {tilt:.2f} graus fora do slot", "a rotacao nao fecha na pose final",
                "terminar exatamente na pose do slot", CATEGORY_LANDING))
    if not out:
        raise ValueError("final_pose precisa de 'pos', de 'base' ou das duas")
    return out, issues


def analyze_landing(source: MotionTrack, ref: MotionTrack, cfg: dict[str, float],
                    contact: int) -> tuple[dict[str, Any], list[Issue]]:
    """Contato, deslize depois dele e forma em que a peça termina. O fim é a última amostra da fonte, não a da grade."""
    r = ref.release or 0
    path, width, unit = path_of(ref)
    digits = unit_digits(unit)
    ending = path_of(source)[0][-1]
    size = np.linalg.norm(np.diff(path, axis=0), axis=1)
    if len(ref.t) - 1 - contact < 1 or contact - r < 3:
        return {"status": "NAO_AVALIADO", "motivo": "nao ha voo com pouso e assentamento nesta trilha",
                "ponto_final": ending.round(digits + 2).tolist()}, []
    issues: list[Issue] = []
    recent = float(size[max(r, contact - 6):contact].max())
    touch = contact
    while touch - 1 > r and size[touch - 1] < 0.1 * recent:
        touch -= 1
    slide = float(np.linalg.norm(ending - path[touch]))
    scale = decompose(source.matrix[-1])[1]
    end = scale[:2] / scale[2] * source.body[-1] / rest_shape(source)
    left = float(np.abs(end - 1.0).max())
    last = float(source.t[-1])
    out: dict[str, Any] = {
        "status": "AVALIADO", "contato_t": round(float(ref.t[touch]), 4), "contato_quadro": source.frame_at(float(ref.t[touch])),
        "velocidade_no_contato": round(float(size[touch - 1]) * REFERENCE_FPS, digits + 1), "deslize": round(slide, digits + 2), "unidade": unit,
        "assentamento_s": round(last - float(ref.t[touch]), 4), "esticao_final": end.round(4).tolist(),
        "ponto_final": ending.round(digits + 2).tolist(), "largura": round(float(width[-1]), 4),
    }
    if slide > cfg["slide"] * width[-1]:
        issues.append(make_issue(
            source, float(ref.t[touch]), "escorrega", "pouso", slide / width[-1], cfg["slide"], "larguras",
            f"escorrega {slide:.2f} {unit} depois do contato", "a posicao so chega ao slot depois de encostar",
            "terminar o deslocamento no quadro do contato", CATEGORY_LANDING))
    if left > cfg["settle"]:
        issues.append(make_issue(
            source, last, "assentamento_cortado", "pouso", left, cfg["settle"], "fracao",
            f"no ultimo quadro a carta ainda esta {left * 100:.1f}% fora do tamanho",
            "o assentamento nao terminou quando a trilha acaba", "terminar o esticao em 1,00", CATEGORY_LANDING, score=1.0))
    return out, issues


def phases_of(ref: MotionTrack, cfg: dict[str, float], contact: int) -> dict[str, list[float]]:
    """Fases em segundos: arraste, passagem, voo, mergulho, contato e assentamento."""
    r = ref.release
    t = ref.t
    out: dict[str, list[float]] = {}
    if r is not None:
        out["arraste"] = [float(t[0]), float(t[r])]
        out["passagem"] = [max(float(t[0]), float(t[r]) - cfg["handoff_window"]), float(t[r]) + cfg["handoff_window"]]
    begin = r or 0
    path, _w, unit = path_of(ref)
    up = -path[:, 1] if unit == "px" else path[:, 2 if ref.z_up else 1]
    top = begin + int(np.argmax(up[begin:contact + 1]))
    out["voo"] = [float(t[begin]), float(t[top])]
    out["mergulho"] = [float(t[top]), float(t[contact])]
    out["contato"] = [float(t[contact]), float(t[contact])]
    out["assentamento"] = [float(t[contact]), float(t[-1])]
    return {key: [round(v, 4) for v in span] for key, span in out.items()}
