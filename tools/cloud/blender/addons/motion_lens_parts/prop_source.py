"""Alvo do prop-audit em uma cena: escolha explícita e leitura da trilha, com os nomes que esse comando sempre teve.

A escolha é a de `common.resolve_target` e a leitura, a de `throw.blender_io`, as mesmas do painel: o mesmo objeto não pode
ter duas notas conforme o comando que o mediu.
"""
from __future__ import annotations

from typing import Any

import bpy

from . import common
from .common import rig_to_edit
from .prop_bridge import prop_track
from .throw.blender_io import track_from_object
from .trajectory import MotionTrack


def resolve_target(context, name: str | None = None, bone: str | None = None) -> tuple[Any, str | None, str]:
    """Devolve (objeto, osso, como foi escolhido). Nunca troca o objeto ativo por outro sem dizer."""
    return tuple(common.resolve_target(context, name, bone))


def declared_by(obj, bone: str | None = None, contract: dict[str, Any] | None = None) -> dict[str, Any]:
    """O que o contrato e a carta de `import-gesture --json` dizem do objeto, com os nomes que a leitura da cena entende."""
    spec, out = contract or {}, {}
    size = spec.get("piece_size") or obj.get("ml_size")
    if size is not None:
        size = [float(v) for v in size]
        if len(size) != 2 or min(size) <= 0.0:
            raise ValueError("piece_size precisa de largura e altura maiores que zero")
        out["ml_medidas"] = size
        if spec.get("piece_size"):          # outra peça: o contorno gravado não é mais o dela
            out["ml_contorno"] = None
    if bone is None and obj.get("ml_take") is not None and obj.parent is not None:
        out["ml_corpo"] = 1             # a escala local desta carta é o esticão que o jogo aplica por dentro
    if spec.get("release") is not None:
        if float(spec["release"]) != int(spec["release"]):
            raise ValueError(f"release precisa ser um quadro inteiro da cena, e veio {spec['release']}")
        out["ml_soltar"] = int(spec["release"])
    return out


def _check_evaluated(context, obj) -> None:
    """Fora da cena ou escondido, o Blender não atualiza o objeto e ele pareceria parado."""
    if context.scene.objects.get(obj.name) is not obj:
        homes = ", ".join(s.name for s in bpy.data.scenes if s.objects.get(obj.name) is obj) or "nenhuma"
        raise RuntimeError(f"'{obj.name}' nao esta na cena ativa '{context.scene.name}' (esta em: {homes}); ative a cena dele")
    if not obj.visible_get(view_layer=context.view_layer):
        raise RuntimeError(f"'{obj.name}' esta escondido e o Blender nao atualiza a animacao dele; mostre o objeto para analisar")


def sample_track(context, obj, bone: str | None = None, how: str = "", contract: dict[str, Any] | None = None) -> MotionTrack:
    """Lê a animação avaliada em amostras finas, com subframes, sem editar nada."""
    _check_evaluated(context, obj)
    given = declared_by(obj, bone, contract)
    full = track_from_object(context, obj, bone, common.Target(obj.name, obj.type, bone, how or "objeto pedido"), given)
    if "ml_soltar" in given and not full.has_gesture:
        first = full.meta["quadro_inicial"]
        raise RuntimeError(f"O instante de soltar (quadro {given['ml_soltar']}) esta fora da animacao ({first} a {first + len(full) - 1})")
    track = prop_track(full)
    track.name = obj.name
    return track


__all__ = ["declared_by", "resolve_target", "rig_to_edit", "sample_track"]
