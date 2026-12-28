"""A receita no Blender: uma Action editável por slot, de volta para o JSON, e o lançamento pronto para assistir.

Cada curva é uma propriedade personalizada de um Empty, com o nome que tem no arquivo ("calmo.desvio_x", "forte.esticao").
Um quadro vale 1% do voo: a linha do tempo vai de 0 a 100, em qualquer taxa. A Action guarda a receita de onde saiu, então o
que não é curva (duração, voltas, borda, pouso) volta de lá, e curva em que ninguém mexeu volta número por número.
"""
from __future__ import annotations

import json
from typing import Any, Iterable

import bpy
import numpy as np

from ..common import _context
from ..sampler import iter_action_fcurves
from .blender_io import scene_from_track
from .gestures import drag_track, standard_gestures
from .recipe import CURVES, Recipe, Start, check, curve_at, play
from .track import MotionTrack


FRAMES = 100.0            # quadros da linha do tempo por voo inteiro
FORCES = ("calmo", "forte")
RECIPE_KEY, SLOT_KEY = "ml_receita", "ml_receita_slot"
TOLERANCE = 1e-4          # quanto a receita pode se afastar da F-Curve, em fração da altura dela
LEAST_GAP = 0.5           # quadros: trecho menor que isso não ganha mais chaves


# ---------------------------------------------------------------------- receita -> Actions

def _points(keys) -> np.ndarray:
    """(N, 6) chave, alça da esquerda e alça da direita. Alças a 1/3 do trecho: a Bezier do Blender é a mesma cúbica da receita."""
    k = np.asarray(keys, dtype=np.float64)
    x, y = k[:, 0] * FRAMES, k[:, 1]
    third = np.diff(x) / 3.0
    before, after = np.append(third[0], third), np.append(third, third[-1])
    return np.stack((x, y, x - before, y - k[:, 2] * before / FRAMES, x + after, y + k[:, 3] * after / FRAMES), axis=-1)


def _draw(action, owner, label: str, name: str, keys) -> None:
    curve = action.fcurve_ensure_for_datablock(owner, f'["{label}.{name}"]', group_name=label)
    curve.keyframe_points.add(len(keys))
    for point, row, key in zip(curve.keyframe_points, _points(keys), keys):
        point.interpolation = 'BEZIER'
        point.handle_left_type = point.handle_right_type = 'ALIGNED' if key[2] == key[3] else 'FREE'
        point.co, point.handle_left, point.handle_right = row[:2], row[2:4], row[4:]
    curve.update()


def recipe_to_actions(recipe: Recipe, context=None) -> list[Any]:
    """Uma Action nova por slot, cada uma em um Empty novo da cena. Nada que já existe é tocado.

    O Empty tem as onze curvas nas duas forças. `forte` sem chaves vale a mesma curva do `calmo`: para ela mudar com a força,
    ponha chaves nela.
    """
    scene, story = _context(context).scene, json.dumps(recipe.data, ensure_ascii=False)
    out = []
    for slot, item in enumerate(recipe.data["slots"]):
        name = f"{recipe.name}_slot_{slot}"
        owner = bpy.data.objects.new(name, None)
        scene.collection.objects.link(owner)
        action = bpy.data.actions.new(name)
        owner.animation_data_create().action = action
        action.use_fake_user = action.use_frame_range = True
        action.frame_start, action.frame_end = 0.0, FRAMES
        action[RECIPE_KEY], action[SLOT_KEY] = story, slot
        for label in FORCES:
            for curve in CURVES:
                owner[f"{label}.{curve}"] = 0.0
                if curve in item.get(label, {}):
                    _draw(action, owner, label, curve, item[label][curve])
        out.append(action)
    return out


# ---------------------------------------------------------------------- Actions -> receita

def recipe_actions(active=None) -> list[Any]:
    """As Actions de receita em uso por algum objeto do arquivo; com `active` sendo um deles, só as da mesma receita."""
    used = [o.animation_data.action for o in bpy.data.objects if o.animation_data and o.animation_data.action]
    found = [a for a in dict.fromkeys(used) if RECIPE_KEY in a]
    own = active.animation_data.action if active is not None and active.animation_data else None
    return [a for a in found if own not in found or a[RECIPE_KEY] == own[RECIPE_KEY]]


def _untouched(curve, keys) -> bool:
    """A F-Curve ainda é a que `_draw` fez com estas chaves? O Blender guarda em precisão simples."""
    points = curve.keyframe_points
    if len(points) != len(keys) or curve.modifiers or any(p.interpolation != 'BEZIER' for p in points[:-1]):
        return False
    now, was = np.array([[*p.co, *p.handle_left, *p.handle_right] for p in points]), _points(keys)
    now[0, 2:4], now[-1, 4:6] = was[0, 2:4], was[-1, 4:6]          # as alças para fora do voo não mudam nada
    # O arredondamento é do tamanho do maior número da curva, mesmo em uma alça que passa perto de zero
    return np.allclose(now, was, rtol=0.0, atol=1e-6 * max(1.0, np.abs(was).max()))


def _slope(curve, x: float, way: float) -> float:
    """Inclinação da F-Curve, por quadro, só do lado `way` de `x`."""
    e = 0.05 * way
    return (4.0 * curve.evaluate(x + e) - curve.evaluate(x + 2.0 * e) - 3.0 * curve.evaluate(x)) / (2.0 * e)


def _key_at(curve, x: float) -> list[float]:
    """Chave da receita no quadro `x`. Onde a F-Curve tem uma chave Bezier, a inclinação sai exata das alças."""
    before, after = _slope(curve, x, -1.0), _slope(curve, x, 1.0)
    points = curve.keyframe_points
    for i, p in enumerate(points):
        if abs(p.co[0] - x) < 1e-6 and not curve.modifiers:
            if i > 0 and points[i - 1].interpolation == 'BEZIER' and p.co[0] - p.handle_left[0] > 1e-3:
                before = (p.co[1] - p.handle_left[1]) / (p.co[0] - p.handle_left[0])
            if i < len(points) - 1 and p.interpolation == 'BEZIER' and p.handle_right[0] - p.co[0] > 1e-3:
                after = (p.handle_right[1] - p.co[1]) / (p.handle_right[0] - p.co[0])
    return [x / FRAMES, curve.evaluate(x), before * FRAMES, after * FRAMES]


def _read(curve, tolerance: float) -> tuple[list[list[float]], int, float]:
    """Chaves da receita para uma F-Curve qualquer. Devolve também quantas entraram a mais e quanto ela ainda se afasta."""
    marks = sorted({0.0, FRAMES, *(float(p.co[0]) for p in curve.keyframe_points if 0.0 < p.co[0] < FRAMES)})
    reach = float(np.ptp([curve.evaluate(float(x)) for x in np.linspace(0.0, FRAMES, 201)]))
    keys, worst, i = [_key_at(curve, x) for x in marks], 0.0, 0
    while i < len(keys) - 1:
        a, b = keys[i], keys[i + 1]
        x = np.linspace(a[0], b[0], 17)[1:-1]
        gap = float(np.abs(curve_at([a, b], x) - [curve.evaluate(float(v * FRAMES)) for v in x]).max())
        if gap > tolerance * reach and (b[0] - a[0]) * FRAMES > LEAST_GAP:
            keys.insert(i + 1, _key_at(curve, 0.5 * (a[0] + b[0]) * FRAMES))
            continue
        worst, i = max(worst, gap), i + 1

    def short(value: float, scale: float) -> float:
        return 0.0 if abs(value) < 1e-5 * scale else float(f"{value:.6g}")

    clean = [[float(f"{u:.6g}"), short(v, reach), short(s, reach), short(e, reach)] for u, v, s, e in keys]
    return clean, len(keys) - len(marks), worst if worst > tolerance * reach else 0.0


def actions_to_recipe(actions: Iterable[Any], tolerance: float = TOLERANCE) -> tuple[Recipe, list[str]]:
    """Lê as Actions de volta: a receita nova e os avisos do que mudou. As Actions não mudam.

    `actions`: as que `recipe_to_actions` criou, ou cópias delas, ou os nomes; slot que faltar fica como era. Se uma alça saiu do
    1/3 do trecho, ou a curva tem outro tipo de interpolação, ela ganha as chaves que faltam para ficar a menos de `tolerance`
    (fração da altura da curva) do desenho. Curva que quebraria o lançamento é erro, com o que arrumar.
    """
    chosen = [bpy.data.actions[a] if isinstance(a, str) else a for a in actions]
    if not chosen or any(RECIPE_KEY not in a for a in chosen):
        raise ValueError("Passe as Actions criadas por recipe_to_actions, ou copias delas")
    if len({a[RECIPE_KEY] for a in chosen}) > 1 or len({a[SLOT_KEY] for a in chosen}) < len(chosen):
        which = ", ".join(f"{a.name} (slot {a[SLOT_KEY]})" for a in chosen)
        raise ValueError(f"As Actions precisam vir da mesma receita, uma por slot. Estas nao: {which}")
    recipe, notes = Recipe.from_dict(json.loads(chosen[0][RECIPE_KEY])), []
    for action in chosen:
        item = recipe.data["slots"][action[SLOT_KEY]]
        drawn = {fc.data_path[2:-2]: fc for fc in iter_action_fcurves(action) if len(fc.keyframe_points)}
        for label in FORCES:
            curves = item.setdefault(label, {})
            for name in CURVES:
                curve, old, where = drawn.get(f"{label}.{name}"), curves.get(name), f"slot {action[SLOT_KEY]} {label}.{name}"
                if curve is None and old is not None:
                    del curves[name]
                    notes.append(f"{where}: sem chaves" + (", passa a valer a curva calmo" if label == "forte" else ""))
                elif curve is not None and (old is None or not _untouched(curve, old)):
                    curves[name], extra, gap = _read(curve, tolerance)
                    notes.append(f"{where}: mudou" + (f"; ganhou {extra} chaves para seguir o desenho" if extra else ""))
                    if gap:
                        notes.append(f"{where}: ainda se afasta {gap:.3g} do desenho, que pula ou tem quina; a receita so tem curvas lisas")
    problems = check(recipe)
    if problems:
        raise ValueError("A receita que sai destas Actions nao toca: " + "; ".join(problems))
    return recipe, notes


# ---------------------------------------------------------------------- assistir

def bake_preview(recipe: Recipe, slot: int, start: Start, context=None, fps: float = 60.0, drag: MotionTrack | None = None) -> dict[str, Any]:
    """Cena nova com o lançamento quadro a quadro em uma carta, pela câmera do jogo; com `drag`, o arraste e o dedo vêm antes.

    Ela fica aberta e pronta para assistir ou analisar. Devolve os nomes, como `blender_io.scene_from_track`.
    """
    out = scene_from_track(play(recipe, slot, start, fps, drag), {i: recipe.goal(i) for i in range(len(recipe.data["slots"]))})
    window = _context(context).window
    if window is not None:
        window.scene = bpy.data.scenes[out["scene"]]
    return out


def gesture_drags(slots: Iterable[int], gesture: str) -> dict[int, MotionTrack]:
    """O arraste de cada slot em um dos gestos de sempre. Eles só vão aos slots do jogo: pedir outro é erro."""
    drags = {g.slot: drag_track(g) for g in standard_gestures("padrao") if f"_{gesture}_" in g.name}
    missing = [slot for slot in slots if slot not in drags]
    if missing:
        raise ValueError(f"Sem arraste para o slot {', '.join(map(str, missing))}: os gestos da previa so vao aos slots "
                         f"{', '.join(map(str, sorted(drags)))}")
    return drags


def bake_gesture(recipe: Recipe, slots: Iterable[int], gesture: str = "rapido", context=None) -> list[dict[str, Any]]:
    """`bake_preview` com o arraste de um dos gestos de sempre ("calmo", "medio" ou "rapido"), uma cena por slot."""
    slots = list(slots)
    drags = gesture_drags(slots, gesture)
    return [bake_preview(recipe, slot, Start.from_track(drags[slot]), context, drag=drags[slot]) for slot in slots]
