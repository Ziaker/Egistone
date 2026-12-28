"""Limites do perfil PROP_THROW. A origem diz quem definiu: o criador ou um valor inicial ainda sem confirmação."""
from __future__ import annotations

from typing import Any

CREATOR = "criador"
INITIAL = "inicial, a confirmar"

# chave: (valor, unidade, origem, o que mede)
PROP_LIMITS: dict[str, tuple[float, str, str, str]] = {
    "handoff_window": (0.05, "s", CREATOR, "janela antes e depois de soltar"),
    "handoff_direction": (20.0, "graus", CREATOR, "mudanca de direcao na janela depois de soltar"),
    "handoff_speed_min": (0.8, "x", CREATOR, "velocidade do primeiro quadro / velocidade do gesto (minimo)"),
    "handoff_speed_max": (1.25, "x", CREATOR, "velocidade do primeiro quadro / velocidade do gesto (maximo)"),
    "handoff_shape": (0.03, "por quadro", CREATOR, "mudanca de escala ou esticao por quadro na passagem"),
    "handoff_spin_window": (0.08, "s", CREATOR, "tempo sem inverter o sentido do giro"),
    "handoff_bend": (0.03, "por quadro", INITIAL, "mudanca de curvatura por quadro na passagem"),
    "handoff_spin_jump": (240.0, "graus/s", INITIAL, "mudanca da velocidade de giro ao soltar"),
    "handoff_axis": (75.0, "graus", INITIAL, "mudanca do eixo do giro entre a saida e o giro forte"),
    "handoff_position": (0.1, "larguras", INITIAL, "salto isolado de posicao ao soltar"),
    "rest_speed": (0.5, "larguras/s", INITIAL, "abaixo disso o gesto conta como parado"),
    "rest_spin": (30.0, "graus/s", INITIAL, "abaixo disso a carta conta como sem giro"),
    "rest_departure": (0.45, "fracao", INITIAL, "primeiro passo / maior passo da janela, saindo do repouso"),
    "burst_ratio": (2.5, "x", INITIAL, "ganho de velocidade em ate 3 quadros"),
    "burst_step": (0.6, "larguras/quadro", INITIAL, "ganho de passo em ate 3 quadros"),
    "side_angle": (15.0, "graus", INITIAL, "inclinacao do gesto a partir da vertical para contar como lateral"),
    "screen_step": (1.0, "larguras/quadro", INITIAL, "distancia entre duas poses seguidas"),
    "alias_angle": (90.0, "graus/quadro", INITIAL, "giro por quadro que o olho pode ler ao contrario"),
    "peak_ratio": (2.5, "x", INITIAL, "pico de velocidade / media do voo"),
    "stall_ratio": (0.4, "fracao", INITIAL, "queda de velocidade no meio do voo, em relacao aos picos vizinhos"),
    "corner_angle": (45.0, "graus/quadro", INITIAL, "quina da trajetoria"),
    "spin_stall": (0.2, "fracao", INITIAL, "queda do giro no meio do voo, em relacao aos picos vizinhos"),
    "slide": (0.02, "larguras", INITIAL, "deslize depois do contato"),
    "settle": (0.01, "fracao", INITIAL, "esticao que ainda falta desfazer no ultimo quadro"),
    "pose_mm": (1.0, "mm", INITIAL, "erro de posicao da pose final"),
    "pose_degrees": (0.1, "graus", INITIAL, "erro de rotacao da pose final"),
}


def resolve_prop_limits(overrides: dict[str, Any] | None = None) -> dict[str, float]:
    out = {key: spec[0] for key, spec in PROP_LIMITS.items()}
    for key, value in (overrides or {}).items():
        if key not in out:
            raise ValueError(f"Limite desconhecido: '{key}'. Existem: {', '.join(sorted(out))}")
        out[key] = float(value)
    return out
