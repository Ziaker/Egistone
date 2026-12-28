"""Análise de balística física do centro de massa: gravidade efetiva, simetria de voo, absorção de pouso e batidas de squash & stretch. Só NumPy."""
from __future__ import annotations

from typing import Any

import numpy as np

JULGAMENTO = "a ferramenta mede; quem julga o visual e o criador"


def _contiguous_runs(mask: np.ndarray, min_len: int) -> list[tuple[int, int]]:
    """Retorna pares (inicio, fim) inclusivos de trechos contínuos True com pelo menos `min_len` quadros."""
    runs: list[tuple[int, int]] = []
    n = len(mask)
    i = 0
    while i < n:
        if not mask[i]:
            i += 1
            continue
        j = i
        while j + 1 < n and mask[j + 1]:
            j += 1
        if j - i + 1 >= min_len:
            runs.append((i, j))
        i = j + 1
    return runs


def _detect_airborne_without_foot(
    z: np.ndarray,
    fps: float,
    body_scale: float,
    gravity: float,
    margin: float,
) -> list[tuple[int, int]]:
    """Detecta trechos no ar apenas pela altura do COM quando não há `foot_min_z`."""
    n = len(z)
    min_z = float(np.min(z))
    thresh = margin * body_scale

    # Quadros parados em platô (ex.: em pé antes do salto ou agachado depois) não estão no ar
    vz = np.gradient(z) * fps
    az = np.gradient(vz) * fps
    flat = (np.abs(vz) < 0.05 * body_scale) & (np.abs(az) < 0.15 * gravity)

    # Também marca como parado qualquer quadro igual aos vizinhos imediatos
    if n >= 3:
        still_mid = (np.abs(z[1:-1] - z[:-2]) < 1e-4 * body_scale) & (np.abs(z[2:] - z[1:-1]) < 1e-4 * body_scale)
        flat[1:-1] |= still_mid
    if n >= 2:
        if abs(z[1] - z[0]) < 1e-4 * body_scale:
            flat[0] = True
        if abs(z[-1] - z[-2]) < 1e-4 * body_scale:
            flat[-1] = True

    # Impulso positivo forte (ddz > 0.5*g) indica impulso de decolagem ou impacto de pouso, não voo livre
    impulse = np.zeros(n, dtype=bool)
    if n >= 3:
        ddz = (z[2:] - 2.0 * z[1:-1] + z[:-2]) * (fps * fps)
        impulse[1:-1] = ddz > 0.5 * gravity

    candidate = (z > min_z + thresh) & (~flat) & (~impulse)
    raw_runs = _contiguous_runs(candidate, 4)
    runs: list[tuple[int, int]] = []
    for a, b in raw_runs:
        pre_z = float(z[a - 1]) if a > 0 else float(z[a])
        post_z = float(z[b + 1]) if b + 1 < n else float(z[b])
        while a < b and a > 0 and flat[a - 1] and abs(float(z[a]) - pre_z) < thresh:
            a += 1
        while b > a and b + 1 < n and flat[b + 1] and abs(float(z[b]) - post_z) < thresh:
            b -= 1
        if b - a + 1 < 4:
            continue
        seg = z[a : b + 1]
        peak_z = float(np.max(seg))
        base_local = min(float(seg[0]), float(seg[-1]), pre_z, post_z)
        t_seg = np.arange(len(seg), dtype=float) / fps
        c2 = float(np.polyfit(t_seg, seg, 2)[0])
        has_arc = (0 < int(np.argmax(seg)) < len(seg) - 1) or (c2 < -0.05 * gravity)
        if has_arc and peak_z - base_local > thresh and peak_z > min_z + thresh:
            runs.append((a, b))
    return runs


def _squash_amount(speed: float, body_scale: float) -> float:
    """Converte velocidade de saída ou pouso em fator `amassa` dentro de [0.55, 0.90]."""
    norm = max(0.0, speed) / max(body_scale, 1e-6)
    val = 0.90 - 0.35 * min(1.0, norm / 6.0)
    return round(float(np.clip(val, 0.55, 0.90)), 3)


def analyze_ballistics(
    com_pos: np.ndarray,
    fps: float,
    ground_z: float = 0.0,
    foot_min_z: np.ndarray | None = None,
    body_scale: float = 1.0,
    gravity: float = 9.81,
    margin: float = 0.04,
    start_frame: int = 1,
) -> dict[str, Any]:
    """Analisa parábolas balísticas do centro de massa, detecta desvios de gravidade/pouso e gera batidas de squash & stretch."""
    pos = np.asarray(com_pos, dtype=float)
    if pos.ndim != 2 or pos.shape[1] != 3:
        raise ValueError("com_pos precisa ter formato (N, 3)")
    if not np.isfinite(pos).all():
        raise ValueError("com_pos contem valores NaN ou infinitos")
    if fps <= 0:
        raise ValueError("fps precisa ser maior que zero")
    if body_scale <= 0:
        raise ValueError("body_scale precisa ser maior que zero")
    if gravity <= 0:
        raise ValueError("gravity precisa ser maior que zero")

    n = len(pos)
    nao_avaliado: list[str] = []
    if n < 4:
        nao_avaliado.append("Clipe com menos de 4 quadros: nao e possivel ajustar parabola balistica.")
        return {
            "julgamento": JULGAMENTO,
            "fps": float(fps),
            "gravity_expected": float(gravity),
            "intervals": [],
            "alertas": [],
            "squash_beats": [],
            "nao_avaliado": nao_avaliado,
        }

    if foot_min_z is not None:
        foot_z = np.asarray(foot_min_z, dtype=float)
        if foot_z.shape != (n,) or not np.isfinite(foot_z).all():
            raise ValueError("foot_min_z precisa ter formato (N,) sem NaN ou infinito")
        airborne_mask = foot_z > (float(ground_z) + float(margin) * float(body_scale))
        spans = _contiguous_runs(airborne_mask, 4)
    else:
        spans = _detect_airborne_without_foot(pos[:, 2], float(fps), float(body_scale), float(gravity), float(margin))

    if not spans:
        nao_avaliado.append("Nenhum trecho no ar com pelo menos 4 quadros foi detectado para analise balistica.")

    intervals: list[dict[str, Any]] = []
    alertas: list[dict[str, Any]] = []
    squash_beats: list[dict[str, Any]] = []

    post_window = max(1, int(round(0.15 * fps)))
    high_landing_speed = 1.5 * body_scale
    min_absorption_drop = 0.03 * body_scale

    for a, b in spans:
        m = b - a + 1
        t = np.arange(m, dtype=float) / float(fps)
        z_seg = pos[a : b + 1, 2]
        coeffs = np.polyfit(t, z_seg, 2)
        g_eff = float(-2.0 * coeffs[0])
        z_pred = np.polyval(coeffs, t)
        rmse = float(np.sqrt(np.mean((z_seg - z_pred) ** 2)))

        apex_local = int(np.argmax(z_seg))
        apex_frame = int(start_frame + a + apex_local)
        apex_height = float(z_seg[apex_local])

        v_takeoff = float(max(0.0, 2.0 * coeffs[0] * t[0] + coeffs[1], (z_seg[1] - z_seg[0]) * fps))
        v_land = float(max(0.0, -(2.0 * coeffs[0] * t[-1] + coeffs[1]), -(z_seg[-1] - z_seg[-2]) * fps))

        g_ascent: float | None = None
        g_descent: float | None = None
        asymmetry_ratio: float | None = None
        if 2 <= apex_local <= m - 3:
            c_up = np.polyfit(t[: apex_local + 1], z_seg[: apex_local + 1], 2)
            c_dn = np.polyfit(t[apex_local:], z_seg[apex_local:], 2)
            g_ascent = float(-2.0 * c_up[0])
            g_descent = float(-2.0 * c_dn[0])
            if g_ascent > 1e-6 and g_descent > 1e-6:
                asymmetry_ratio = float(g_ascent / g_descent)
            elif g_ascent > 1e-6 or g_descent > 1e-6:
                asymmetry_ratio = float("inf") if g_ascent > g_descent else 0.0
            else:
                asymmetry_ratio = 1.0
        else:
            nao_avaliado.append(
                f"Trecho {start_frame + a}..{start_frame + b}: apice proximo demais das bordas para medir assimetria subida/descida."
            )

        frame_a = int(start_frame + a)
        frame_b = int(start_frame + b)
        g_ratio = g_eff / float(gravity)

        if g_eff < 0.65 * gravity:
            sev = "ALTO" if g_eff < 0.40 * gravity else "MEDIO"
            alertas.append({
                "kind": "flutuacao_acidental",
                "severity": sev,
                "frame": frame_a,
                "frame_end": frame_b,
                "text": (
                    f"Flutuacao acidental entre os quadros {frame_a} e {frame_b}: "
                    f"gravidade efetiva {g_eff:.2f} m/s^2 ({g_ratio * 100:.0f}% dos {gravity:.2f} m/s^2 esperados)."
                ),
                "change": "Encurtar o tempo no ar ou acentuar a aceleracao vertical perto do apice e da queda.",
                "metrics": {
                    "g_efetiva": round(g_eff, 4),
                    "g_esperada": round(float(gravity), 4),
                    "razao": round(g_ratio, 4),
                },
            })
        elif g_eff > 1.55 * gravity:
            sev = "ALTO" if g_eff > 2.20 * gravity else "MEDIO"
            alertas.append({
                "kind": "queda_sem_peso",
                "severity": sev,
                "frame": frame_a,
                "frame_end": frame_b,
                "text": (
                    f"Queda excessivamente pesada ou brusca entre os quadros {frame_a} e {frame_b}: "
                    f"gravidade efetiva {g_eff:.2f} m/s^2 ({g_ratio:.2f}x dos {gravity:.2f} m/s^2 esperados)."
                ),
                "change": "Dar mais quadros para o arco no ar ou suavizar a desaceleracao perto do impacto.",
                "metrics": {
                    "g_efetiva": round(g_eff, 4),
                    "g_esperada": round(float(gravity), 4),
                    "razao": round(g_ratio, 4),
                },
            })

        if asymmetry_ratio is not None and (asymmetry_ratio > 1.6 or asymmetry_ratio < 0.625):
            sev = "ALTO" if (asymmetry_ratio > 2.2 or asymmetry_ratio < 0.45) else "MEDIO"
            alertas.append({
                "kind": "assimetria_subida_descida",
                "severity": sev,
                "frame": frame_a,
                "frame_end": frame_b,
                "text": (
                    f"Assimetria entre subida e descida nos quadros {frame_a}..{frame_b}: "
                    f"g_subida={g_ascent:.2f} vs g_descida={g_descent:.2f} m/s^2 (razao {asymmetry_ratio:.2f})."
                ),
                "change": "Equilibrar o ritmo entre subida e queda para manter a sensacao de gravidade consistente.",
                "metrics": {
                    "g_subida": round(float(g_ascent), 4) if g_ascent is not None else None,
                    "g_descida": round(float(g_descent), 4) if g_descent is not None else None,
                    "razao_subida_descida": round(float(asymmetry_ratio), 4) if np.isfinite(asymmetry_ratio) else None,
                },
            })

        # Verifica absorção do pouso nos próximos 0.15 s após tocar o chão
        land_idx = b + 1 if b + 1 < n else b
        com_drop: float | None = None
        if b + 1 < n:
            post_end = min(n, land_idx + post_window + 1)
            if post_end - land_idx >= 2:
                z_land_ref = float(pos[land_idx, 2])
                com_drop = float(z_land_ref - np.min(pos[land_idx:post_end, 2]))
                if v_land >= high_landing_speed and com_drop < min_absorption_drop:
                    sev = "ALTO" if (v_land >= 3.0 * body_scale and com_drop < 0.5 * min_absorption_drop) else "MEDIO"
                    alertas.append({
                        "kind": "aterrissagem_sem_absorcao",
                        "severity": sev,
                        "frame": int(start_frame + land_idx),
                        "frame_end": int(start_frame + post_end - 1),
                        "text": (
                            f"Aterrissagem rigida no quadro {start_frame + land_idx}: "
                            f"velocidade vertical de {v_land:.2f} m/s seguida de queda de COM de apenas {com_drop:.3f} m em 0,15 s."
                        ),
                        "change": "Adicionar amortecimento (descida do quadril/COM e flexao de joelhos) nos 3 a 5 quadros apos o toque.",
                        "metrics": {
                            "velocidade_pouso": round(v_land, 4),
                            "queda_com": round(com_drop, 4),
                            "minimo_esperado": round(min_absorption_drop, 4),
                        },
                    })
            else:
                nao_avaliado.append(
                    f"Pouso no quadro {start_frame + land_idx}: poucos quadros restantes para avaliar absorcao em 0,15 s."
                )
        else:
            nao_avaliado.append(
                f"Trecho {frame_a}..{frame_b}: clipe termina no ar; absorcao do pouso nao avaliada."
            )

        takeoff_quadro = int(start_frame + max(0, a - 1))
        landing_quadro = int(start_frame + land_idx)
        squash_beats.append({
            "tipo": "saida",
            "quadro": takeoff_quadro,
            "eixo": [0, 0, 1],
            "amassa": _squash_amount(v_takeoff, body_scale),
            "inclina": [0, 0],
        })
        squash_beats.append({
            "tipo": "contato",
            "quadro": landing_quadro,
            "eixo": [0, 0, 1],
            "amassa": _squash_amount(v_land, body_scale),
            "inclina": [0, 0],
        })

        intervals.append({
            "start_frame": frame_a,
            "end_frame": frame_b,
            "duration_s": round(float(m / fps), 4),
            "apex_frame": apex_frame,
            "apex_height": round(apex_height, 4),
            "g_effective": round(g_eff, 4),
            "g_ratio": round(g_ratio, 4),
            "g_ascent": round(g_ascent, 4) if g_ascent is not None else None,
            "g_descent": round(g_descent, 4) if g_descent is not None else None,
            "asymmetry_ratio": round(asymmetry_ratio, 4) if (asymmetry_ratio is not None and np.isfinite(asymmetry_ratio)) else None,
            "takeoff_speed": round(v_takeoff, 4),
            "landing_speed": round(v_land, 4),
            "com_drop_after_landing": round(com_drop, 4) if com_drop is not None else None,
            "fit_rmse": round(rmse, 5),
        })

    return {
        "julgamento": JULGAMENTO,
        "fps": float(fps),
        "gravity_expected": float(gravity),
        "intervals": intervals,
        "alertas": alertas,
        "squash_beats": squash_beats,
        "nao_avaliado": nao_avaliado,
    }
