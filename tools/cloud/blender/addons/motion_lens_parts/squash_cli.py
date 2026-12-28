"""Comandos de squash & stretch para a linha de comando do Motion Lens."""
from __future__ import annotations

import json
import os
from dataclasses import fields
from typing import Any

import bpy

from . import squash_blender
from .squash_stretch import LIMITS, REFERENCE, ROLES, Style


def add_parsers(sub) -> None:
    p = sub.add_parser("squash-audit", help="Reconhece squash & stretch: onde estica e amassa, o papel de cada momento, erros e o que falta")
    _common(p)
    p.add_argument("--rest", type=int, default=None, help="Quadro com a forma de repouso (padrao: a forma mais comum)")
    p.add_argument("--pose", action="store_true", help="Mede o esqueleto: o corpo que encolhe e se abre pela pose")
    p.add_argument("--max-alerts", type=int, default=None, help="Sai com codigo 1 se houver mais alertas que isto")
    p.add_argument("--out", default="", help="Arquivo JSON com o resultado")

    p = sub.add_parser("squash-create", help="Cria squash & stretch a partir do movimento, sem mexer na malha nem nas chaves")
    _common(p)
    p.add_argument("--strength", type=float, default=None, help="Forca: 0 nada, 1 como no video de referencia (padrao: 1)")
    p.add_argument("--style", default="", help="JSON com outros ajustes: " + ", ".join(f.name for f in fields(Style)))
    p.add_argument("--accent", type=int, action="append", default=[], metavar="QUADRO", help="Destaque sem deslocamento: amassa antes e salta neste quadro (pode repetir)")
    p.add_argument("--plan", default="", help="Arquivo gravado por --out, com as batidas editadas")
    p.add_argument("--loop", action="store_true", help="O ultimo quadro emenda no primeiro")
    p.add_argument("--floor", type=float, default=None, help="Altura do chao (padrao: procura sozinho)")
    p.add_argument("--no-floor", action="store_true", help="Nao ha chao")
    p.add_argument("--out", default="", help="Arquivo JSON com as batidas e a matriz de cada quadro, para o Blender e para o Godot")
    p.add_argument("--save-blend", default="", help="Arquivo .blend novo a gravar")

    p = sub.add_parser("squash-clear", help="Tira o squash & stretch criado")
    p.add_argument("--target", default="", help="So deste alvo (padrao: todos)")
    p.add_argument("--scene", default="")
    p.add_argument("--save-blend", default="")

    sub.add_parser("squash-describe", help="Papeis, limites, estilo e as medidas do video de referencia, em JSON")


def _common(p) -> None:
    p.add_argument("--target", default="", help="Objeto, malha ou Armature (padrao: o campo Alvo da cena; vazio, o objeto ativo)")
    p.add_argument("--bone", default="", help="So a parte movida por este osso e pelos filhos dele")
    p.add_argument("--start", type=int, default=None)
    p.add_argument("--end", type=int, default=None)
    p.add_argument("--scene", default="", help="Cena onde o alvo esta (padrao: a aberta no arquivo)")


def _json(value: str, what: str) -> dict[str, Any]:
    text = value
    if os.path.isfile(value):
        with open(value, encoding="utf-8") as handle:
            text = handle.read()
    elif not value.lstrip().startswith("{"):
        raise ValueError(f"{what}: o arquivo '{value}' nao existe")
    try:
        data = json.loads(text)
    except json.JSONDecodeError as exc:
        raise ValueError(f"{what}: JSON invalido ({exc})") from exc
    if not isinstance(data, dict):
        raise ValueError(f"{what}: esperava um objeto JSON")
    return data


def _path(value: str) -> str:
    full = os.path.abspath(value)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    return full


def _saved(value: str) -> dict[str, str]:
    if not value:
        return {}
    full = _path(value if value.lower().endswith(".blend") else value + ".blend")
    bpy.ops.wm.save_as_mainfile(filepath=full)
    return {"blend": full}


def _audit(context, args) -> dict[str, Any]:
    result = squash_blender.audit(context, args.target, args.bone, args.start, args.end, args.rest, args.pose)
    if args.out:
        with open(_path(args.out), "w", encoding="utf-8") as handle:
            json.dump(result, handle, ensure_ascii=False, indent=1)
    failed = args.max_alerts is not None and len(result["alertas"]) > args.max_alerts
    return {"exit_code": 1 if failed else 0, "passed": not failed, **result}


def _create(context, args) -> dict[str, Any]:
    if args.floor is not None and args.no_floor:
        raise ValueError("Escolha --floor ou --no-floor")
    plan = _json(args.plan, "--plan") if args.plan else None
    wanted = _json(args.style, "--style") if args.style else {}
    if args.strength is not None:
        wanted["forca"] = args.strength
    style = Style.from_dict({**(plan or {}).get("estilo", {}), **wanted}) if wanted else None
    floor = False if args.no_floor else True if args.floor is None else args.floor
    result = squash_blender.create(context, args.target, args.bone, style, plan, args.accent, args.loop, floor, args.start, args.end,
                                   _path(args.out) if args.out else "")
    return {**result, **_saved(args.save_blend)}


def _clear(context, args) -> dict[str, Any]:
    return {**squash_blender.clear(context, args.target), **_saved(args.save_blend)}


def _describe(_context, _args) -> dict[str, Any]:
    return {"papeis": ROLES, "limites": {k: {"valor": v[0], "unidade": v[1], "porque": v[2]} for k, v in LIMITS.items()},
            "estilo": {f.name: f.default for f in fields(Style)}, "medido_no_video": REFERENCE,
            "julgamento": "a ferramenta mede; quem julga o visual e o criador"}


COMMANDS = {"squash-audit": _audit, "squash-create": _create, "squash-clear": _clear, "squash-describe": _describe}
