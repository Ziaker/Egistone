"""Pacote orquestrador dos detectores modulares do Motion Lens v1.0."""
from __future__ import annotations

from .arcs_overlap import analyze_arcs_and_overlap
from .balance_collision import analyze_balance_and_collisions, knee_axes
from .contacts import analyze_contacts, treadmill
from .handoff import analyze_handoff, compare_gestures
from .kinematics import analyze_kinematics
from .orientation import analyze_orientation
from .prop_motion import analyze_flight, analyze_landing, analyze_screen, analyze_spin

__all__ = [
    "analyze_arcs_and_overlap",
    "analyze_balance_and_collisions",
    "analyze_contacts",
    "analyze_flight",
    "analyze_handoff",
    "analyze_kinematics",
    "analyze_landing",
    "analyze_orientation",
    "analyze_screen",
    "analyze_spin",
    "compare_gestures",
    "knee_axes",
    "treadmill",
]
