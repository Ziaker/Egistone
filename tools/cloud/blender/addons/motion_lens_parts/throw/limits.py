"""Limites da análise de arremesso: quanto vale cada um, quem decidiu e por quê.

Os de origem "criador" vieram do criador do jogo, como valores iniciais que ele ainda vai confirmar, e nunca mudam calados:
quem quiser outro valor passa por `resolve_limits`, e o relatório mostra que ele foi trocado. Os de origem "ferramenta" são
pontos de partida medidos nas gravações. Quando ele confirmar um, marque aqui `confirmed=True`.
"""
from __future__ import annotations

from dataclasses import dataclass
import math
from typing import Any


CREATOR = "criador"
EXACT_POSE = ("final_position_m", "final_rotation_deg")     # a folga é da ferramenta; terminar na pose exata é pedido dele
TOOL = "ferramenta"


@dataclass(frozen=True)
class Limit:
    value: float
    unit: str
    source: str
    text: str
    confirmed: bool = False        # o criador já disse que é este o valor


LIMITS: dict[str, Limit] = {
    # ------------------------------------------------------------------ passagem do gesto para o voo
    "ref_frame_s": Limit(1.0 / 60.0, "s", CREATOR, "Um quadro: a unidade de tudo que o criador mede 'por quadro'"),
    "handoff_direction_deg": Limit(20.0, "graus", CREATOR, "Quanto a direcao pode mudar logo depois de soltar"),
    "handoff_direction_window_s": Limit(0.050, "s", CREATOR, "Janela em que a direcao e cobrada; e tambem a duracao da passagem"),
    "handoff_speed_min": Limit(0.80, "x o gesto", CREATOR, "Menor velocidade do primeiro quadro do voo"),
    "handoff_speed_max": Limit(1.25, "x o gesto", CREATOR, "Maior velocidade do primeiro quadro do voo"),
    "handoff_shape_per_frame": Limit(0.03, "fracao por quadro", CREATOR, "Mudanca de tamanho ou esticao por quadro, na passagem"),
    "spin_reverse_window_s": Limit(0.080, "s", CREATOR, "Depois de soltar, o giro nao pode trocar de sentido antes disso"),
    "rest_speed_px_s": Limit(450.0, "px/s", TOOL, "Abaixo disso a carta foi solta parada, como no jogo (FLICK): nao existe direcao a cobrar"),
    "lateral_gesture_px_s": Limit(420.0, "px/s", TOOL, "Velocidade lateral que torna claro o lado do gesto (0,12 da forca maxima do jogo)"),
    "full_gesture_px_s": Limit(3500.0, "px/s", TOOL, "Puxao de forca maxima (FULL_FLICK do jogo)"),
    "position_jump_widths": Limit(0.10, "larguras", TOOL, "Pulo de lugar ao soltar que nem o ritmo de antes nem o de depois explicam"),
    "rotation_jump_deg": Limit(6.5, "graus", TOOL, "Pulo de angulo ao soltar que nem o ritmo de antes nem o de depois explicam"),
    "accel_step_px_s2": Limit(250000.0, "px/s2", TOOL, "Mudanca de ritmo em um quadro, logo depois de soltar, que se le como tranco"),
    "rest_first_step_widths": Limit(0.10, "larguras por quadro", TOOL, "Primeiro passo de quem sai do repouso: maior que isso e um arranco"),
    "recoil_widths": Limit(0.05, "larguras", TOOL, "Quanto a carta pode recuar contra o gesto depois de solta"),
    "accel_burst": Limit(3.0, "x o gesto", TOOL, "Maior velocidade durante a passagem, em relacao a do gesto"),
    "spin_rate_jump_deg": Limit(12.0, "graus por quadro", TOOL, "Mudanca da velocidade de giro no instante de soltar"),
    "spin_reverse_deg": Limit(3.0, "graus", TOOL, "Volta contra o sentido do giro que ja se nota"),
    "bend_per_frame": Limit(0.05, "por quadro", TOOL, "Mudanca da curvatura por quadro, na passagem"),
    "finger_lag_s": Limit(0.080, "s", TOOL, "Atraso da carta em relacao ao dedo durante o arraste"),
    "influence_peak_gain": Limit(0.10, "fracao", TOOL, "Quanto o pico do voo deve crescer, no minimo, da carta parada ao puxao forte"),
    # ------------------------------------------------------------------ leitura na tela
    "step_silhouettes": Limit(1.0, "silhuetas", TOOL, "Passo de um quadro em relacao a silhueta no sentido do voo: em 1 as duas poses nao se tocam"),
    "step_widths": Limit(0.90, "larguras", TOOL, "Passo de um quadro em larguras da carta"),
    "corner_deg_per_frame": Limit(60.0, "graus por quadro", TOOL, "Mudanca de direcao em um quadro que o olho le como quina"),
    "corner_alone_deg": Limit(25.0, "graus por quadro", TOOL, "Quina menor: quanto a rota vira em um quadro alem do que vira nos vizinhos, num tranco so"),
    "corner_min_speed_px_s": Limit(600.0, "px/s", TOOL, "Mais devagar que isso, virar nao e quina"),
    "speed_spike": Limit(1.8, "x os vizinhos", TOOL, "Pico isolado de velocidade em um quadro"),
    "speed_step": Limit(2.0, "x o quadro anterior", TOOL, "Mudanca brusca de velocidade de um quadro para o outro, ja em movimento"),
    "peak_over_mean": Limit(3.0, "x a media", TOOL, "Pico de velocidade do voo em relacao a media"),
    # ------------------------------------------------------------------ giro
    "spin_symmetry": Limit(2.0, "voltas iguais", TOOL, "Quantas vezes o desenho se repete em uma volta (carta de baralho: 2)"),
    "alias_fraction": Limit(0.80, "fracao de meia repeticao", TOOL, "Giro por quadro a partir do qual ele parece parado ou ao contrario"),
    "spin_stop_fraction": Limit(0.15, "fracao do pico", TOOL, "Queda da velocidade de giro, no meio do voo, que se le como parada"),
    "axis_change_deg_per_frame": Limit(60.0, "graus por quadro", TOOL, "Mudanca do eixo do giro em um quadro"),
    "spin_spike": Limit(2.0, "x os vizinhos", TOOL, "Tranco isolado na velocidade de giro (o slerp trocando de caminho)"),
    # ------------------------------------------------------------------ pouso
    "final_position_m": Limit(0.001, "m", TOOL, "Erro da posicao final. O criador pediu a pose exata; 1 mm e a folga de medida"),
    "final_rotation_deg": Limit(0.1, "graus", TOOL, "Erro da rotacao final. O criador pediu a pose exata; 0,1 grau e a folga de medida"),
    "contact_slip_m": Limit(0.01, "m", TOOL, "Quanto a carta pode escorregar depois de encostar"),
    "dive_stall_fraction": Limit(0.35, "fracao da media", TOOL, "Freada antes do mergulho que se le como parada no ar"),
}


def resolve_limits(overrides: dict[str, Any] | None = None) -> dict[str, float]:
    """Valores em uso. `overrides` troca limites pelo nome; nome desconhecido é erro, nunca silêncio."""
    out = {name: item.value for name, item in LIMITS.items()}
    for name, value in (overrides or {}).items():
        if name not in LIMITS:
            raise KeyError(f"Limite desconhecido: {name}. Existem: {', '.join(LIMITS)}")
        number = float(value)
        if not math.isfinite(number):
            raise ValueError(f"Limite {name} precisa ser um numero finito")
        if number <= 0.0 and name != "influence_peak_gain":
            raise ValueError(f"Limite {name} precisa ser maior que zero, e veio {number:g}. Para afrouxar ou desligar, use um valor alto")
        out[name] = number
    return out


def changed_limits(used: dict[str, float]) -> list[str]:
    """Os limites que não valem o de sempre, por extenso: quem lê uma nota precisa saber que a régua mudou."""
    return [f"{row['name']} {row['default']:g} -> {row['value']:g} (limite {'do criador' if row['source'] == CREATOR else 'da ferramenta'})"
            for row in describe_limits(used) if row["changed"]]


def describe_limits(used: dict[str, float] | None = None) -> list[dict[str, Any]]:
    """Tabela para o relatório e para a IA: valor em uso, valor original, origem e motivo."""
    used = used or resolve_limits()
    return [
        {
            "name": name,
            "value": used[name],
            "default": item.value,
            "changed": abs(used[name] - item.value) > 1e-12,
            "unit": item.unit,
            "source": item.source,
            "confirmed": item.confirmed,
            "text": item.text,
        }
        for name, item in LIMITS.items()
    ]


def grade(measured: float, limit: float) -> float:
    """Gravidade de um limite estourado: 0,75 no limite (BAIXO), 1,5 em 1,4x (MEDIO), 3 em 2,8x (ALTO), no máximo 8."""
    ratio = abs(float(measured)) / max(abs(float(limit)), 1e-12)
    if ratio <= 1.0:
        return 0.0
    return min(8.0, 0.75 + 1.5 * math.log2(ratio))
