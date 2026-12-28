"""FixColorLoop: fecha loop de cor em materiais animados clonando a Action sem mutar a original."""
from __future__ import annotations

from typing import Any

from ..color_analysis import discover_color_sources, socket_turn
from ..common import _target_object
from ..models import Issue, RigMap
from ..sampler import iter_action_fcurves
from .action_utils import assign_action_with_slot, refresh_frame, rewrite_window, unique_action_name, without_modifiers


# O deslocamento do SCROLL_LOOP: fechá-lo faria a textura voltar para trás no fim
SCROLL_LABEL = "ML_Scroll_Mapping"


def _smoothstep(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _loop_gap(nt, fc, first: int, last: int) -> float:
    """Quanto a curva termina longe de onde começou."""
    gap = float(fc.evaluate(last)) - float(fc.evaluate(first))
    turn = socket_turn(nt, fc.data_path)
    return gap - round(gap / turn) * turn if turn else gap


def close_tree_loop(nt, first: int, last: int, blend_frames: int, suffix: str, wanted=None) -> tuple[str, int]:
    """Fecha, numa cópia da Action, as curvas que não voltam ao começo entre `first` e `last`; `wanted` diz quais entram.

    Devolve o nome da cópia e quantas curvas mudaram. Sem nada a fechar, a Action fica a mesma e não nasce cópia nenhuma.
    """
    ad = getattr(nt, "animation_data", None)
    src = ad.action if ad else None
    blend = min(int(blend_frames), last - first)
    if src is None or blend <= 0:
        return "", 0
    slot = getattr(ad, "action_slot", None)
    scroll = {n.inputs["Location"].path_from_id("default_value") for n in nt.nodes if n.label == SCROLL_LABEL}

    def open_curves(action, action_slot) -> list[tuple[Any, float]]:
        curves = [fc for fc in iter_action_fcurves(action, action_slot)
                  if fc.data_path not in scroll and (wanted is None or (fc.data_path, fc.array_index) in wanted)]
        with without_modifiers(curves):
            return [(fc, gap) for fc in curves if abs(gap := _loop_gap(nt, fc, first, last)) > 1e-4]

    if not open_curves(src, slot):
        return "", 0
    src.use_fake_user = True                    # sem usuário, o Blender a descartaria ao salvar
    cloned = src.copy()
    cloned.name = unique_action_name(f"{src.name}_{suffix}")
    cloned.use_fake_user = True
    todo = open_curves(cloned, assign_action_with_slot(nt, cloned, slot))
    start = last - blend
    for fc, gap in todo:
        with without_modifiers([fc]):
            rewrite_window(fc, {f: fc.evaluate(f) - gap * _smoothstep((f - start) / blend) for f in range(start, last + 1)})
    return cloned.name, len(todo)


def apply_color_loop(
    context,
    arm,
    action,
    rig_map: RigMap,
    issue: Issue,
    blend_frames: int = 8,
) -> dict[str, Any]:
    target = arm or _target_object(context)
    sources = discover_color_sources(target)
    blend = int(blend_frames)
    cloned_actions: list[str] = []
    modified_curves = 0
    first, last = int(issue.frame), int(issue.frame_end or issue.frame)

    for info in sources.get("animated_materials", ()):
        name, count = close_tree_loop(info["tree"], first, last, blend, "ML_Loop",
                                      {(fci["data_path"], fci["array_index"]) for fci in info["fcurves"]})
        if name:
            cloned_actions.append(name)
            modified_curves += count

    if context is not None and getattr(context, "scene", None) is not None:
        refresh_frame(context.scene)

    return {
        "cloned_actions": cloned_actions,
        "modified_curves": modified_curves,
        "blend_frames": blend,
    }
