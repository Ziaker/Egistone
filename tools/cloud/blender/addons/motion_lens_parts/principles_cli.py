"""Comandos das medidas de princípios de animação para a linha de comando do Motion Lens."""
from __future__ import annotations

import json
import os
from typing import Any

import bpy

from .common import resolve_target
from .contract import load_contract
from .fixes.action_utils import assign_action_with_slot
from .principles import blender_io, report, store
from .sampler import action_span, iter_action_fcurves


def add_parsers(sub) -> None:
    p = sub.add_parser("principles-audit", help="Antecipacao, continuidade, pausas, arcos, linha de acao, contraste, espelhamento, silhueta e acao secundaria")
    p.add_argument("--target", default="", help="Armature ou objeto (padrao: o campo Alvo da cena; vazio, o objeto ativo)")
    p.add_argument("--action", default="", help="Mede esta Action (padrao: a que esta no alvo)")
    p.add_argument("--all-actions", action="store_true", help="Mede todas as Actions que mexem nos ossos do alvo")
    p.add_argument("--start", type=int, default=None)
    p.add_argument("--end", type=int, default=None)
    p.add_argument("--only", default="", help="So estas medidas, com virgula: " + ", ".join(report.MODULES))
    p.add_argument("--skip", default="", help="Ossos que nao sao do corpo, com virgula: a carta na mao, por exemplo")
    p.add_argument("--camera", default="", help="Camera que ve a cena (padrao: a da cena)")
    p.add_argument("--declare", default="", help="JSON, ou arquivo, com o que o criador declara: ciclo, mecanico, acao, simetrico, principal, contatos...")
    p.add_argument("--scene", default="", help="Cena onde o alvo esta (padrao: a aberta no arquivo)")
    p.add_argument("--max-alerts", type=int, default=None, help="Sai com codigo 1 se houver mais alertas que isto; avisos nao contam")
    p.add_argument("--out", default="", help="Arquivo JSON com o resultado")
    p.add_argument("--save-clips", default="", help="Pasta onde gravar cada movimento em .npz, para medir depois sem o Blender")
    sub.add_parser("principles-describe", help="As medidas de principios e o limite de cada alerta, em JSON")


_CHANNELS = ("location", "rotation_quaternion", "rotation_euler", "rotation_axis_angle", "scale")
_REST = {"location": (0, 0, 0), "rotation_quaternion": (1, 0, 0, 0), "rotation_euler": (0, 0, 0), "rotation_axis_angle": (0, 0, 1, 0), "scale": (1, 1, 1)}


def _bones_of(action, bones: set[str]) -> set[str]:
    """Os ossos do alvo em que a Action tem curvas."""
    return {b for fc in iter_action_fcurves(action) if fc.data_path.startswith('pose.bones["') for b in (fc.data_path.split('"')[1],) if b in bones}


def measure(context, name: str = "", action: str = "", every: bool = False, first: int | None = None, last: int | None = None, only: tuple[str, ...] = (),
            skip: tuple[str, ...] = (), camera: str = "", declared: dict[str, Any] | None = None, folder: str = "") -> list[dict[str, Any]]:
    """Mede o alvo em uma ou em todas as Actions dele. A Action que estava no alvo volta no fim."""
    scene, target = context.scene, resolve_target(context, name)
    ob = target.obj
    lens = scene.objects.get(camera) if camera else None
    if camera and (lens is None or lens.type != 'CAMERA'):
        raise RuntimeError(f"A cena '{scene.name}' nao tem a camera '{camera}'")
    contract = {**load_contract(scene).get("principios", {}), **(declared or {})}
    data = ob.animation_data
    kept = (data.action, data.action_slot) if data else (None, None)
    bones = {b.name for b in ob.data.bones} if ob.type == 'ARMATURE' else set()
    moved = {a: found for a in bpy.data.actions if (found := _bones_of(a, bones))} if every or action else {}
    if every:
        mine = list(moved)
    else:
        mine = [bpy.data.actions[action]] if action in bpy.data.actions else [kept[0]]
        if action and action not in bpy.data.actions:
            raise RuntimeError(f"Nao ha Action com o nome '{action}'")
    if not mine:
        raise RuntimeError(f"Nenhuma Action mexe nos ossos de '{ob.name}'")
    # O osso que só outra Action mexe fica onde ela o deixou; cada uma é medida a partir do repouso, e no fim a pose volta
    loose = set().union(*moved.values())
    pose = {b: {c: tuple(getattr(ob.pose.bones[b], c)) for c in _CHANNELS} for b in loose}

    def back() -> None:
        if ob.animation_data is not None and ob.animation_data.action != kept[0]:
            ob.animation_data.action = kept[0]
            if kept[1] is not None:
                ob.animation_data.action_slot = kept[1]

    results = []
    try:
        for wanted in mine:
            if wanted is not None and wanted == kept[0]:
                back()
            elif wanted is not None:
                assign_action_with_slot(ob, wanted)
            for b in loose:
                for channel, value in _REST.items():
                    setattr(ob.pose.bones[b], channel, value)
            begin, end = (int(round(x)) for x in action_span(wanted, getattr(ob.animation_data, "action_slot", None))) if wanted else (scene.frame_start, scene.frame_end)
            begin, end = begin if first is None else first, end if last is None else last
            clip = blender_io.read(context, ob, begin, end, contract=contract, skip=skip, camera=lens)
            clip.name = wanted.name if wanted else ob.name
            if folder:
                os.makedirs(folder, exist_ok=True)
                store.save(os.path.join(folder, f"{bpy.path.clean_name(clip.name)}.npz"), clip)
            results.append({"alvo": ob.name, "escolhido": target.chosen_by, **report.analyze(clip, only)})
    finally:
        back()
        for b, channels in pose.items():
            for channel, value in channels.items():
                setattr(ob.pose.bones[b], channel, value)
        context.view_layer.update()
    return results


def _names(value: str) -> tuple[str, ...]:
    return tuple(x.strip() for x in value.split(",") if x.strip())


def _audit(context, args) -> dict[str, Any]:
    declared = load_contract(context.scene, args.declare) if args.declare else {}
    results = measure(context, args.target, args.action, args.all_actions, args.start, args.end, _names(args.only), _names(args.skip), args.camera, declared,
                      os.path.abspath(args.save_clips) if args.save_clips else "")
    if args.out:
        full = os.path.abspath(args.out)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8") as handle:
            json.dump(results, handle, ensure_ascii=False, indent=1)
    count = sum(a["nivel"] == "alerta" for r in results for a in r["alertas"])
    failed = args.max_alerts is not None and count > args.max_alerts
    brief = [{"clipe": r["clipe"], "alertas": report.lines(r), "nao_avaliado": r["nao_avaliado"]} for r in results]
    return {"exit_code": 1 if failed else 0, "passed": not failed, "alertas": count, "clipes": brief if args.out else results}


def _describe(_context, _args) -> dict[str, Any]:
    return {"medidas": report.TITLES, "limites": report.limits(), "julgamento": "a ferramenta mede; quem julga o visual e o criador"}


COMMANDS = {"principles-audit": _audit, "principles-describe": _describe}
