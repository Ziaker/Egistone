"""Junta as medidas de todos os princípios em um resultado só."""
from __future__ import annotations

import re
from typing import Any

from . import anticipation, arcs, holds, line, staging
from .clip import Clip, drawings
from .poses import find_poses

MODULES = {"antecipacao": anticipation, "pausas": holds, "arcos": arcs, "pose": line, "camera": staging}
TITLES = {"antecipacao": "Antecipação e continuidade", "pausas": "Pausas e ação secundária", "arcos": "Arcos", "pose": "Linha de ação, contraste e espelhamento",
          "camera": "Silhueta e enquadramento"}

_BODY = {"Hips": "quadril", "Spine": "tronco", "Chest": "peito", "Neck": "pescoço", "Head": "cabeça", "Tail": "cauda", "Star": "estrela"}
_SIDED = {"Arm": ("braço", "o"), "ForeArm": ("antebraço", "o"), "Hand": ("mão", "a"), "UpLeg": ("coxa", "a"), "Leg": ("perna", "a"), "Foot": ("pé", "o")}
_WORD = re.compile(r"\b(de )?(?:(Left|Right)(%s)|(%s))\b" % ("|".join(_SIDED), "|".join(_BODY)))


def readable(text: str) -> str:
    """Troca os nomes padrão do rig por partes do corpo. Um osso com nome próprio, como Copa07, fica como está."""
    def name(found: re.Match) -> str:
        of, side, limb, alone = found.groups()
        word = _BODY[alone] if alone else f"{_SIDED[limb][0]} {'esquerd' if side == 'Left' else 'direit'}{_SIDED[limb][1]}"
        word = (("da " if (_SIDED[limb][1] if limb else word[-1]) == "a" else "do ") if of else "") + word
        return word[0].upper() + word[1:] if found.start() == 0 else word
    return _WORD.sub(name, text)


def limits() -> dict[str, dict[str, dict[str, Any]]]:
    return {name: {k: {"valor": v[0], "unidade": v[1], "porque": v[2]} for k, v in module.LIMITS.items()} for name, module in MODULES.items()}


def analyze(clip: Clip, only: tuple[str, ...] = ()) -> dict[str, Any]:
    """Mede o clipe. `only`: nomes de MODULES, quando não se quer todos."""
    unknown = set(only) - set(MODULES)
    if unknown:
        raise ValueError(f"Medida desconhecida: {', '.join(sorted(unknown))}. Existem: {', '.join(MODULES)}")
    poses, drawn = find_poses(clip), drawings(clip)
    out: dict[str, Any] = {
        "clipe": clip.name, "fps": clip.fps, "quadros": [clip.first, clip.first + clip.count - 1], "segundos": clip.second(clip.count - 1), "tamanho": round(clip.size, 4),
        "desenhos_por_segundo": round(drawn.per_second, 2), "segurado": drawn.stepped, "ciclo": poses.cycle, "correntes": {k: list(v) for k, v in clip.chains.items()},
        "poses_chave": [{"quadro": clip.frame(k.row), "inicio": clip.frame(k.start), "fim": clip.frame(k.end), "tipo": k.kind} for k in poses.keys],
        "medidas": {}, "alertas": [], "nao_avaliado": {}, "intencionais": [], "julgamento": "a ferramenta mede; quem julga o visual e o criador"}
    for name, module in MODULES.items():
        if only and name not in only:
            continue
        part = module.analyze(clip, poses)
        out["medidas"][name] = part["medidas"]
        out["alertas"] += [{**a, "principio": name, "texto": readable(a["texto"]), "corrigir": readable(a["corrigir"])} for a in part["alertas"]]
        if part["nao_avaliado"]:
            out["nao_avaliado"][name] = part["nao_avaliado"]
        out["intencionais"] += [[clip.frame(a), clip.frame(b), role] for a, b, role in part["intencionais"]]
    out["alertas"].sort(key=lambda a: (a["nivel"] != "alerta", a["quadro"]))
    out["intencionais"].sort()
    return out


def lines(result: dict[str, Any]) -> list[str]:
    """O resultado em linhas curtas, para o painel e o terminal."""
    rows = [f"{a['quadro']}  {'ALERTA' if a['nivel'] == 'alerta' else 'aviso'}  {a['texto']}" for a in result["alertas"]]
    return rows or ["Nenhum alerta. Isso não quer dizer aprovado."]
