"""Perfis arquétipos de movimento e resolução de limiares efetivos."""
from __future__ import annotations

from typing import Any, Mapping

import numpy as np


PROFILE_ITEMS: tuple[tuple[str, str, str], ...] = (
    ("CUSTOM", "Personalizado (Cena)", "Usa diretamente os limiares ajustados no painel da cena"),
    ("LOCOMOTION", "Locomoção (Walk / Run)", "Estrito em deslizamento de pé, equilíbrio de COM, arcos e continuidade de ciclo"),
    ("STRIKE_COMBAT", "Golpe / Combate", "Tolera alta aceleração e squash/stretch no impacto; prioriza snap e hit-stop"),
    ("JUMP_AERIAL", "Salto / Aéreo", "Relaxa suporte de chão durante fase de voo; avalia trajetória do COM e pouso"),
    ("IDLE_BREATHING", "Idle / Respiração", "Estrito em micro-pops, pés plantados e fluidez contínua sem travamentos"),
    ("STYLIZED_CARTOON", "Estilizado / Cartoon", "Permite deformação de escala e extremos amplos; foca em silhueta e overlap"),
    ("PROP_THROW", "Arremesso de Objeto", "Do gesto do jogador ao pouso: passagem, leitura na tela, giro e pose final. Regras de corpo humano desligadas"),
)


DEFAULT_THRESHOLDS: dict[str, Any] = {
    "contact_margin": 0.035,
    "locked_speed": 0.015,
    "slide_threshold": 0.025,
    "ground_z": 0.0,
    "penetration_tolerance": 0.02,
    "pop_min": 0.08,
    "pop_mad": 6.0,
    "direction_min": 0.015,
    "direction_dot": -0.75,
    "rotation_jump": 75.0,
    "scale_tolerance": 0.02,
    "support_margin": 0.12,
    "capsule_radius": 0.07,
    "hyperextension": 175.0,
    "pause_speed": 0.006,
    "pause_frames": 3,
    "uniform_frames": 5,
    "uniform_cv": 0.08,
    "arc_break_angle": 65.0,
    "arc_straight_angle": 2.0,
    "arc_straight_frames": 5,
    "tangent_break_ratio": 0.65,
    "extra_motion_min": 0.02,
    "gimbal_angle": 83.0,
    "ease_ratio": 0.92,
    "overlap_corr": 0.94,
    "allow_aerial_flight": False,
    "check_loop": False,
}


ARCHETYPE_OVERRIDES: dict[str, dict[str, Any]] = {
    "CUSTOM": {},
    "LOCOMOTION": {
        "slide_threshold": 0.018,
        "pop_mad": 5.5,
        "support_margin": 0.14,
        "uniform_cv": 0.06,
        "check_loop": True,
    },
    "STRIKE_COMBAT": {
        "pop_min": 0.16,
        "pop_mad": 8.5,
        "rotation_jump": 110.0,
        "scale_tolerance": 0.08,
        "support_margin": 0.24,
        "arc_break_angle": 85.0,
        "tangent_break_ratio": 0.82,
        "pause_frames": 5,
    },
    "JUMP_AERIAL": {
        "pop_min": 0.12,
        "pop_mad": 7.0,
        "support_margin": 0.20,
        "allow_aerial_flight": True,
    },
    "IDLE_BREATHING": {
        "slide_threshold": 0.010,
        "locked_speed": 0.008,
        "pop_min": 0.035,
        "pop_mad": 4.8,
        "rotation_jump": 45.0,
        "pause_speed": 0.002,
        "pause_frames": 6,
    },
    "STYLIZED_CARTOON": {
        "pop_min": 0.18,
        "pop_mad": 9.0,
        "rotation_jump": 120.0,
        "scale_tolerance": 0.25,
        "hyperextension": 179.0,
        "support_margin": 0.26,
        "tangent_break_ratio": 0.85,
    },
    # Os limites do arremesso estão em throw/limits.py, em segundos, pixels e larguras do objeto
    "PROP_THROW": {},
}


CATEGORY_WEIGHTS_BY_PROFILE: dict[str, dict[str, float]] = {
    "CUSTOM": {"timing": 0.25, "arcs_overlap": 0.20, "contacts_weight": 0.25, "rig_hygiene": 0.15, "contract": 0.15},
    "LOCOMOTION": {"timing": 0.22, "arcs_overlap": 0.20, "contacts_weight": 0.33, "rig_hygiene": 0.15, "contract": 0.10},
    "STRIKE_COMBAT": {"timing": 0.30, "arcs_overlap": 0.22, "contacts_weight": 0.18, "rig_hygiene": 0.15, "contract": 0.15},
    "JUMP_AERIAL": {"timing": 0.26, "arcs_overlap": 0.24, "contacts_weight": 0.22, "rig_hygiene": 0.16, "contract": 0.12},
    "IDLE_BREATHING": {"timing": 0.24, "arcs_overlap": 0.18, "contacts_weight": 0.30, "rig_hygiene": 0.18, "contract": 0.10},
    "STYLIZED_CARTOON": {"timing": 0.28, "arcs_overlap": 0.28, "contacts_weight": 0.16, "rig_hygiene": 0.13, "contract": 0.15},
    "PROP_THROW": {
        "handoff": 0.30, "screen_reading": 0.20, "spin": 0.14, "timing": 0.10,
        "arcs_overlap": 0.08, "contacts_weight": 0.10, "rig_hygiene": 0.03, "contract": 0.05,
    },
}


def resolve_thresholds(scene=None, profile_name: str | None = None) -> tuple[str, dict[str, Any]]:
    """Combina defaults, propriedades da cena e overrides do arquétipo selecionado."""
    cfg = dict(DEFAULT_THRESHOLDS)
    active_profile = profile_name
    if scene is not None:
        if active_profile is None:
            active_profile = getattr(scene, "motion_lens_profile_preset", "CUSTOM") or "CUSTOM"
        for key in DEFAULT_THRESHOLDS:
            prop_name = f"motion_lens_{key}"
            if hasattr(scene, prop_name):
                cfg[key] = getattr(scene, prop_name)
    active_profile = (active_profile or "CUSTOM").upper()
    if active_profile not in ARCHETYPE_OVERRIDES:
        active_profile = "CUSTOM"
    if active_profile != "CUSTOM":
        cfg.update(ARCHETYPE_OVERRIDES[active_profile])
    return active_profile, cfg


# Em que os limiares foram calibrados: 24 q/s e o corpo dos rigs de teste, com 1,72 m. Do quadril à cabeça mais uma perna: 1,412 m
_REFERENCE_FPS = 24.0
_REFERENCE_BODY = 0.55 + 2.0 * float(np.hypot(0.43, 0.03))
_LENGTHS = ("contact_margin", "slide_threshold", "penetration_tolerance", "support_margin", "capsule_radius", "extra_motion_min")
_SPEEDS = ("locked_speed", "pop_min", "direction_min", "pause_speed")
_FRAME_COUNTS = ("pause_frames", "uniform_frames", "arc_straight_frames")


def fit_thresholds(cfg: dict[str, Any], fps: float, rest: Mapping[str, np.ndarray]) -> dict[str, Any]:
    """Os mesmos limiares para outra taxa de quadros e outro tamanho de corpo: o veredito é do movimento, não do rig nem do FPS.

    `rest`: papel -> cabeça do osso em repouso, no mundo. Sem quadril, cabeça e uma perna inteira não há corpo para medir, e vale o de referência.
    """
    step = _REFERENCE_FPS / max(float(fps), 1e-6)
    size = 1.0
    side = next((s for s in ("Left", "Right") if {s + "UpLeg", s + "Leg", s + "Foot", "Hips", "Head"} <= set(rest)), None)
    if side:
        joints = [(rest["Hips"], rest["Head"]), (rest[side + "UpLeg"], rest[side + "Leg"]), (rest[side + "Leg"], rest[side + "Foot"])]
        # Três algarismos: o arredondamento do float32 do Blender não pode mexer na nota
        size = float(f"{sum(float(np.linalg.norm(b - a)) for a, b in joints) / _REFERENCE_BODY:.3g}") or 1.0
    out = dict(cfg)
    out.update({key: float(cfg[key]) * size for key in _LENGTHS})
    out.update({key: float(cfg[key]) * size * step for key in _SPEEDS})
    out.update({key: max(1, round(int(cfg[key]) / step)) for key in _FRAME_COUNTS})
    out["rotation_jump"] = min(float(cfg["rotation_jump"]) * step, max(float(cfg["rotation_jump"]), 175.0))
    out["arc_straight_angle"] = float(cfg["arc_straight_angle"]) * step
    out["body_scale"], out["frame_step"] = size, step
    return out


def apply_preset_to_scene(scene, preset_name: str) -> None:
    """Copia os limiares de um arquétipo para as propriedades editáveis da cena. A altura do chão é da cena, e fica."""
    preset = preset_name.upper()
    merged = dict(DEFAULT_THRESHOLDS)
    merged.update(ARCHETYPE_OVERRIDES.get(preset, {}))
    del merged["ground_z"]
    for key, val in merged.items():
        prop_name = f"motion_lens_{key}"
        if hasattr(scene, prop_name) and isinstance(val, (int, float, str, bool)):
            try:
                setattr(scene, prop_name, val)
            except Exception:
                pass
