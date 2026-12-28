"""Modo Headless CLI & Gate de Regressão CI para o Motion Lens.

Exemplos:
    blender --background cena.blend --python motion_lens_parts/cli.py -- audit --all-actions --min-score 75 --junit junit.xml
    blender --background cena.blend --python motion_lens_parts/cli.py -- audit --target Carta
    blender --background cena.blend --python motion_lens_parts/cli.py -- audit --target Rig --bone Carta
    blender --background --python motion_lens_parts/cli.py -- import-gesture gestos.json --save-blend gestos.blend
    blender --background gestos.blend --python motion_lens_parts/cli.py -- export-gesture --target Carta --out carta.json
    blender --background --python motion_lens_parts/cli.py -- prop-audit --json gestos.json --out medidas.json
    blender --background --python motion_lens_parts/cli.py -- prop-compare --before antes.json --after depois.json
    blender --background --python motion_lens_parts/cli.py -- recipe-to-blend receita.json --save-blend receita.blend
    blender --background receita.blend --python motion_lens_parts/cli.py -- recipe-from-blend --out receita_nova.json
    blender --background cena.blend --python motion_lens_parts/cli.py -- torn-smear --bones RightArm,LeftArm --out pasta --save-blend novo.blend
    blender --background cena.blend --python motion_lens_parts/cli.py -- squash-audit --target Bola --out squash.json
    blender --background cena.blend --python motion_lens_parts/cli.py -- squash-create --target Bola --strength 0.6 --out plano.json --save-blend nova.blend
    blender --background cena.blend --python motion_lens_parts/cli.py -- principles-audit --all-actions --skip Carta --out principios.json
Sem --target, o alvo é o campo Alvo salvo na cena e, com ele vazio, o objeto ativo; o JSON de saída sempre diz qual foi e por quê.
Saída: uma linha JSON com `exit_code` (0 = certo, 1 = nota ou regressão, 2 = contrato, 3 = erro de uso ou de dados) e, no erro, `error`.
"""
from __future__ import annotations

import argparse
import html
import json
import os
import sys
import time
import traceback
from typing import Any
import xml.etree.ElementTree as ET

import bpy

# Permite execução direta via `--python motion_lens_parts/cli.py`
_HERE = os.path.dirname(os.path.abspath(__file__))
_PARENT = os.path.dirname(_HERE)
if _PARENT not in sys.path:
    sys.path.insert(0, _PARENT)

import motion_lens  # noqa: E402

_LOADED = os.path.dirname(os.path.abspath(sys.modules["motion_lens_parts"].__file__))
if not os.path.samefile(_LOADED, _HERE):
    # O add-on instalado abre junto com o Blender: misturar as duas cópias daria resultado de nenhuma delas
    print(json.dumps({"exit_code": 3, "passed": False, "error": (
        f"O Blender ja carregou o Motion Lens de {_LOADED}. Use o cli.py de la, ou abra o Blender com --factory-startup para usar o de {_HERE}"
    )}, ensure_ascii=False))
    sys.exit(3)

from motion_lens_parts.analysis import analyze_motion  # noqa: E402
from motion_lens_parts.common import _ensure_output_dir, _restore_frame, _score_text, resolve_target  # noqa: E402
from motion_lens_parts.comparison import compare_baseline, save_baseline  # noqa: E402
from motion_lens_parts.dtw import play_action  # noqa: E402
from motion_lens_parts.fixes.action_utils import assign_action_with_slot  # noqa: E402
from motion_lens_parts.fixes.optimizer import run_closed_loop_optimizer  # noqa: E402
from motion_lens_parts.models import CATEGORY_CONTRACT, STATUS_NOT_EVALUATED  # noqa: E402
from motion_lens_parts import principles_cli, prop_cli, squash_cli, v2_cli  # noqa: E402
from motion_lens_parts.profiles import CATEGORY_WEIGHTS_BY_PROFILE  # noqa: E402
from motion_lens_parts.report import build_html_report  # noqa: E402
from motion_lens_parts.sampler import iter_action_fcurves  # noqa: E402
from motion_lens_parts.throw.blender_io import import_gesture, save_gesture  # noqa: E402
from motion_lens_parts.throw.recipe import Recipe  # noqa: E402
from motion_lens_parts.throw.recipe_blender import (  # noqa: E402
    actions_to_recipe,
    bake_gesture,
    gesture_drags,
    recipe_actions,
    recipe_to_actions,
)
from motion_lens_parts.torn_smear import create_torn_smear  # noqa: E402
from motion_lens_parts.version import VERSION_TEXT  # noqa: E402


EXIT_OK = 0
EXIT_REGRESSION_OR_SCORE = 1
EXIT_CONTRACT_VIOLATION = 2
EXIT_RUNTIME_ERROR = 3


def _ensure_registered() -> None:
    if not hasattr(bpy.types.Scene, "motion_lens_profile_preset"):
        motion_lens.register()


def _write_junit_xml(results: list[dict[str, Any]], output_path: str) -> None:
    os.makedirs(os.path.dirname(os.path.abspath(output_path)) or ".", exist_ok=True)
    suites = ET.Element("testsuites", name="MotionLensAudit")
    failures_total = sum(1 for r in results if not r["passed"])
    suite = ET.SubElement(
        suites,
        "testsuite",
        name="MotionLens",
        tests=str(len(results)),
        failures=str(failures_total),
    )
    for item in results:
        tc = ET.SubElement(
            suite,
            "testcase",
            classname=f"MotionLens.{item['armature']}",
            name=item["action"],
            time=f"{item.get('elapsed_s', 0.0):.3f}",
        )
        for violation in item.get("contract_violations", ()):
            fail = ET.SubElement(tc, "failure", type="ContractViolation", message=violation)
            fail.text = violation
        for reg in item.get("regressions", ()):
            fail = ET.SubElement(tc, "failure", type="QualityGateFailure", message=reg)
            fail.text = reg

    tree = ET.ElementTree(suites)
    ET.indent(tree, space="  ")
    tree.write(output_path, encoding="utf-8", xml_declaration=True)


def _write_batch_index_html(results: list[dict[str, Any]], out_dir: str) -> str:
    rows = []
    for r in results:
        # A página conta o que foi cobrado e o que foi achado. Ela não aprova nada: quem julga a animação é o criador
        badge, col = ("quebrou", "#f7524f") if not r["passed"] else ("cumpriu", "#eef1f8") if r["gates"] else ("nada pedido", "#939bb2")
        link = f"<a href='{html.escape(os.path.basename(r['dashboard']))}' style='color:#47b5ff'>Abrir</a>" if r.get("dashboard") else "-"
        reasons = "; ".join(r.get("contract_violations", []) + r.get("regressions", [])) or (
            f"Cobrado: {', '.join(r['gates'])}" if r["gates"] else "Nenhum criterio foi pedido (contrato, baseline ou nota minima)")
        found = ", ".join(f"{count} {name}" for name, count in r["severities"].items() if count) or "0"
        rows.append(
            f"<tr><td style='color:{col};font-weight:700'>{badge}</td>"
            f"<td>{html.escape(r['action'])}</td>"
            f"<td><strong>{_score_text(r['overall_score'])}</strong></td>"
            f"<td>{found}</td>"
            f"<td>{html.escape(reasons)}</td>"
            f"<td>{link}</td></tr>"
        )
    doc = f"""<!doctype html><meta charset="utf-8"><title>Motion Lens CI Index</title>
<style>body{{font-family:system-ui;background:#0f1117;color:#eef1f8;padding:28px;max-width:1200px;margin:auto}}
table{{width:100%;border-collapse:collapse;background:#171a23;border-radius:10px;overflow:hidden}}
th,td{{padding:10px 14px;border-bottom:1px solid #2b3145;text-align:left}}th{{color:#939bb2}}</style>
<h1>Motion Lens {VERSION_TEXT} — Relatório Agregado CI</h1>
<table><thead><tr><th>Critérios pedidos</th><th>Action</th><th>Nota</th><th>Alertas</th><th>O que foi cobrado</th><th>Painel</th></tr></thead>
<tbody>{"".join(rows)}</tbody></table>
<p style="color:#939bb2">A ferramenta mede e alerta. Quem julga o visual é o criador do jogo: cumprir os critérios não quer dizer aprovado.</p>"""
    index_path = os.path.join(out_dir, "index.html")
    with open(index_path, "w", encoding="utf-8") as handle:
        handle.write(doc)
    return index_path


def _clips(strips):
    for strip in strips:
        yield strip
        yield from _clips(strip.strips)


def _uses(ob, action) -> bool:
    """O objeto usa a Action, direto ou em uma faixa NLA?"""
    ad = ob.animation_data
    return ad is not None and (ad.action == action or any(s.action == action for t in ad.nla_tracks for s in _clips(t.strips)))


def _foreign(action, target) -> bool:
    """A Action é de outro objeto? Vale quem a usa; se ninguém usa, os objetos da cena com o nome escrito nos slots dela."""
    owners = {ob.name for ob in bpy.data.objects if _uses(ob, action)}
    owners = owners or {slot.name_display for slot in action.slots if slot.name_display in bpy.data.objects}
    return bool(owners) and target.name not in owners


def _moves(action, target) -> bool:
    """A Action tem algum canal que mexe com o alvo? As de shader ou shape key, e as de outro objeto, não são auditadas nele."""
    paths = [fc.data_path for fc in iter_action_fcurves(action)]
    whole = ("location", "rotation_", "scale", "delta_")
    if target.character:
        # Mover a Armature inteira (deslocamento de raiz) também é movimento do personagem, se a Action for dele
        return any(p.startswith("pose.bones[") for p in paths) or any(p.startswith(whole) for p in paths) and not _foreign(action, target)
    if _foreign(action, target):
        return False
    heads = whole + ((f'pose.bones["{target.bone}"].',) if target.bone else ())
    return any(p.startswith(heads) for p in paths)


def _writable(path: str) -> str:
    """Caminho completo de um arquivo de saída, com a pasta dele criada."""
    full = os.path.abspath(path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    return full


def _blend_path(path: str) -> str:
    return os.path.abspath(path if path.lower().endswith(".blend") else path + ".blend")


def _save_blend(path: str) -> str:
    full = _writable(_blend_path(path))
    bpy.ops.wm.save_as_mainfile(filepath=full)
    return full


def _is_open(path: str) -> bool:
    """Se este caminho é o do arquivo aberto, com outra letra maiúscula, outra barra ou por outro atalho que seja."""
    here = bpy.data.filepath
    if not here:
        return False
    if os.path.exists(path) and os.path.exists(here):
        return os.path.samefile(path, here)
    return os.path.normcase(os.path.realpath(path)) == os.path.normcase(os.path.realpath(here))


def _cmd_import_gesture(context, args) -> dict[str, Any]:
    if args.json or args.take:
        raise ValueError("Escolha um jeito so: ARQUIVO com --only, ou --json ARQUIVO com --take")
    if not args.save_blend:
        raise ValueError("Informe --save-blend: o arquivo .blend a gravar")
    made = import_gesture(os.path.abspath(args.file), context, args.only)
    return {"scenes": made, "blend": _save_blend(args.save_blend)}


def _cmd_export_gesture(context, args) -> dict[str, Any]:
    target = resolve_target(context, args.target, args.bone)
    return {"target": target.to_dict(), **save_gesture(context, target, _writable(args.out))}


def _cmd_recipe_to_blend(context, args) -> dict[str, Any]:
    recipe = Recipe.load(os.path.abspath(args.file))
    gesture_drags(range(len(recipe.data["slots"])), args.gesture)          # reclama antes de criar qualquer coisa
    actions = recipe_to_actions(recipe, context)
    made = bake_gesture(recipe, range(len(actions)), args.gesture, context)
    return {"recipe": recipe.name, "actions": [a.name for a in actions], "previews": made, "blend": _save_blend(args.save_blend)}


def _cmd_recipe_from_blend(context, args) -> dict[str, Any]:
    unknown = [name for name in args.actions if name not in bpy.data.actions]
    if unknown:
        raise ValueError(f"Actions que nao existem no arquivo: {', '.join(unknown)}")
    actions = args.actions or recipe_actions()
    if not actions:
        raise ValueError("Nenhum objeto deste arquivo usa uma Action de receita: crie-as com recipe-to-blend, ou diga quais com --actions")
    recipe, notes = actions_to_recipe(actions)
    return {"recipe": recipe.name, "notes": notes, "json": recipe.save(_writable(args.out))}


def _photos(scene, folder: str, frames: list[int]) -> list[str]:
    """Uma foto de cada quadro pela câmera da cena, com as opções de render dela, que voltam ao que eram."""
    render, files = scene.render, []
    image = render.image_settings
    # Nesta ordem: trocar o formato muda o que vem depois dele
    kept = [(render, "filepath"), (render, "use_sequencer"), *((image, name) for name in ("media_type", "file_format", "color_mode", "color_depth") if hasattr(image, name))]
    kept = [(owner, name, getattr(owner, name)) for owner, name in kept]
    try:
        if hasattr(image, "media_type"):
            image.media_type = 'IMAGE'
        image.file_format = 'PNG'
        render.use_sequencer = False                                        # com uma faixa no Video Sequencer, a foto seria a dela
        with _restore_frame(scene):
            for frame in frames:
                scene.frame_set(frame)
                render.filepath = os.path.join(folder, f"smear_{frame:04d}.png")
                bpy.ops.render.render(write_still=True, scene=scene.name)
                files.append(render.filepath)
    finally:
        for owner, name, value in kept:
            setattr(owner, name, value)
    return files


def _cmd_torn_smear(context, args) -> dict[str, Any]:
    scene = context.scene
    folder = os.path.abspath(args.out) if args.out else ""
    if args.save_blend and _is_open(_blend_path(args.save_blend)):
        raise ValueError("--save-blend aponta para o arquivo aberto: use outro nome, para o original ficar como esta")
    if args.save_blend:                                                     # antes do smear e das fotos, que demoram
        if os.path.isdir(_blend_path(args.save_blend)):
            raise ValueError(f"--save-blend e um arquivo, e '{_blend_path(args.save_blend)}' e uma pasta")
        try:
            _writable(_blend_path(args.save_blend))
        except OSError as error:
            raise ValueError(f"--save-blend nao pode ser gravado em '{_blend_path(args.save_blend)}': {error.strerror or error}") from None
    if os.path.isfile(folder):
        raise ValueError(f"--out e uma pasta, e '{folder}' e um arquivo")
    if args.seed is not None and not 0 <= args.seed < 2 ** 31:
        raise ValueError(f"--seed vai de 0 a {2 ** 31 - 1}; veio {args.seed}")
    if args.min_sweep is not None and not 0.01 <= args.min_sweep <= 10:
        raise ValueError(f"--min-sweep vai de 0.01 a 10; veio {args.min_sweep:g}")
    if args.target:
        scene.motion_lens_target = args.target
    if args.action:
        if args.action not in bpy.data.actions:
            raise ValueError(f"Action '{args.action}' nao existe")
        assign_action_with_slot(resolve_target(context).obj, bpy.data.actions[args.action])
    scene.motion_lens_smear_shape = 'TORN'
    scene.motion_lens_smear_torn_frames = args.frames
    for name, value in (("bones", args.bones or None), ("min_sweep", args.min_sweep), ("seed", args.seed), ("style", args.style)):
        if value is not None:
            setattr(scene, f"motion_lens_smear_{name}", value)
    result = create_torn_smear(context, json_path=os.path.join(folder, "smear.json") if folder else "")
    if folder and scene.camera is not None:
        around = set()
        for start, stop in (b["window"] for b in result["bursts"] if b["kind"] == "borrao"):
            around.update(range(2 * start - stop - 2, 2 * stop - start + 3))    # o borrao, as franjas dos dois lados e mais um quadro limpo
        result["photos"] = _photos(scene, folder, sorted(around))
    elif folder:
        result["photos"], result["note"] = [], "Sem camera na cena: o smear foi feito para a vista de frente e nao ha fotos"
    if args.save_blend:
        result["blend"] = _save_blend(args.save_blend)
    return result


_SCENE_COMMANDS = {
    "torn-smear": _cmd_torn_smear,
    "import-gesture": _cmd_import_gesture,
    "export-gesture": _cmd_export_gesture,
    "recipe-to-blend": _cmd_recipe_to_blend,
    "recipe-from-blend": _cmd_recipe_from_blend,
    **squash_cli.COMMANDS,
    **principles_cli.COMMANDS,
    **v2_cli.COMMANDS,
}


def run_cli(argv: list[str] | None = None) -> tuple[int, dict[str, Any]]:
    """Executa a CLI do Motion Lens e retorna (exit_code, payload_dict)."""
    _ensure_registered()

    if argv is None:
        if "--" in sys.argv:
            argv = sys.argv[sys.argv.index("--") + 1:]
        else:
            argv = []

    parser = argparse.ArgumentParser(prog="motion_lens_cli", description=f"Motion Lens {VERSION_TEXT} Headless CI Runner")
    sub = parser.add_subparsers(dest="command")

    p_audit = sub.add_parser("audit", help="Audita 1 ou todas as Actions com gate de score, contrato e baseline")
    p_audit.add_argument("--target", "--armature", default="", help="Objeto ou Armature a auditar (padrao: o campo Alvo da cena; vazio, o objeto ativo)")
    p_audit.add_argument("--bone", default="", help="Osso de nome livre a medir como objeto")
    p_audit.add_argument("--action", default="", help="Nome de uma Action especifica")
    p_audit.add_argument("--all-actions", action="store_true", help="Audita todas as Actions do arquivo .blend")
    p_audit.add_argument("--profile", default="", help="Perfil arquetipo: LOCOMOTION, STRIKE_COMBAT, etc. (padrao: o da cena)")
    p_audit.add_argument("--contract", default="", help="Caminho ou JSON inline de contrato")
    p_audit.add_argument("--baseline", default="", help="Caminho para arquivo JSON de baseline")
    p_audit.add_argument("--min-score", type=float, default=None, help="Score geral minimo exigido (0-100)")
    p_audit.add_argument("--out", default="", help="Diretorio de saida dos artefatos")
    p_audit.add_argument("--junit", default="", help="Caminho de saida do relatorio JUnit XML")
    p_audit.add_argument("--dashboard", action="store_true", help="Gera Dashboard HTML5 interativo por Action")
    p_audit.add_argument("--color", action="store_true", help="Ativa analise de cor animada do shader")
    p_audit.add_argument("--color-mode", default="", choices=["ACCURATE", "FAST"], help="Modo de analise de cor; liga a analise (padrao: o da cena)")
    p_audit.add_argument("--color-palette", default="", help="Paleta de referencia de cores; liga a analise (padrao: a da cena)")
    p_audit.add_argument("--max-flashes", type=float, default=None, help="Limite maximo de flashes por segundo")

    p_base = sub.add_parser("save-baseline", help="Salva baseline JSON da Action")
    p_base.add_argument("--target", "--armature", default="")
    p_base.add_argument("--bone", default="")
    p_base.add_argument("--action", default="")
    p_base.add_argument("--profile", default="", help="Perfil arquetipo (padrao: o da cena, como em audit)")
    p_base.add_argument("--out", required=True, help="Arquivo JSON de baseline a gravar")

    p_fix = sub.add_parser("auto-fix", help="Executa o Closed-Loop Optimizer em modo headless (so Armature)")
    p_fix.add_argument("--target", "--armature", default="")
    p_fix.add_argument("--action", default="")
    p_fix.add_argument("--max-iter", type=int, default=6)
    p_fix.add_argument("--include-principles", action="store_true", help="Tambem tenta corretores de principles/ com gate de rollback")
    p_fix.add_argument("--out", default="", help="Arquivo JSON de resumo do otimizador")
    p_fix.add_argument("--save-blend", default="", help="Salva arquivo .blend derivado com a Action polida")

    p_exp = sub.add_parser("export-gesture", help="Objeto ou osso animado -> motion-lens.gesto v2, para ml.py analyze, compare e evidence")
    p_exp.add_argument("--target", default="", help="Objeto a medir (padrao: o campo Alvo da cena; vazio, o objeto ativo)")
    p_exp.add_argument("--bone", default="", help="Osso a medir como objeto")
    p_exp.add_argument("--out", required=True, help="Arquivo JSON a gravar")

    p_to = sub.add_parser("recipe-to-blend", help="Receita de lancamento -> uma Action editavel por slot e a previa assada de cada um")
    p_to.add_argument("file", help="Receita (motion-lens.lancamento)")
    p_to.add_argument("--save-blend", required=True, help="Arquivo .blend a gravar")
    p_to.add_argument("--gesture", default="rapido", choices=["calmo", "medio", "rapido"], help="Gesto da previa (padrao: rapido)")

    p_from = sub.add_parser("recipe-from-blend", help="Le as Actions de volta para uma receita nova, sem mexer nelas")
    p_from.add_argument("--out", required=True, help="Receita JSON a gravar")
    p_from.add_argument("--actions", nargs="+", default=[], metavar="NOME", help="Quais Actions ler (padrao: as que algum objeto usa)")

    p_torn = sub.add_parser("torn-smear", help="Smear rasgado: a parte rapida some por um instante e vira lascas no arco dela")
    p_torn.add_argument("--target", default="", help="Personagem ou objeto (padrao: o campo Alvo da cena; vazio, o objeto ativo)")
    p_torn.add_argument("--action", default="", help="Action a usar (padrao: a que esta ativa)")
    p_torn.add_argument("--bones", default="", help="Partes que borram, separadas por virgula; cada osso leva os filhos, e Nome=Osso1+Osso2 junta ossos numa parte")
    p_torn.add_argument("--frames", default="", help="Quadros em que o borrao comeca, como 12,19 (padrao: os picos de velocidade)")
    p_torn.add_argument("--min-sweep", type=float, default=None, help="Quanto a parte anda em 1/30 s para borrar, em tamanhos dela (padrao: o da cena, 0.4)")
    p_torn.add_argument("--seed", type=int, default=None, help="Outro numero, outro desenho de rasgo (padrao: o da cena, 1)")
    p_torn.add_argument("--style", default=None, help="Medidas do rasgo a trocar, como long=0.5,slits=3 (padrao: as da cena; a lista esta em docs/SMEAR.md)")
    p_torn.add_argument("--out", default="", help="Pasta para smear.json, com os contornos, e uma foto pela camera de cada quadro em volta do smear")
    p_torn.add_argument("--save-blend", default="", help="Arquivo .blend novo a gravar, com o smear na cena")

    for command in (p_audit, p_base, p_fix, p_exp, p_torn):
        command.add_argument("--scene", default="", help="Cena onde o alvo esta (padrao: a que ficou aberta no arquivo)")

    prop_cli.add_parsers(sub)
    squash_cli.add_parsers(sub)
    principles_cli.add_parsers(sub)
    v2_cli.add_parsers(sub)

    try:
        args = parser.parse_args(argv)
    except SystemExit as stop:      # o argparse sairia com 2, que aqui quer dizer contrato violado
        if not stop.code:
            return EXIT_OK, {"passed": True}
        return EXIT_RUNTIME_ERROR, {"passed": False, "error": "Comando ou opcao invalida; a mensagem acima diz qual"}
    if not args.command:
        parser.print_help()
        return EXIT_RUNTIME_ERROR, {"error": "Nenhum subcomando informado"}

    # import-gesture tem dois jeitos: com --json, uma cena só com as cartas lado a lado; com o arquivo solto, uma cena por lançamento
    if args.command in prop_cli.COMMANDS and not getattr(args, "file", ""):
        return prop_cli.run(args, {action.dest: action.help for action in sub._choices_actions})

    context = bpy.context
    if getattr(args, "scene", ""):
        if args.scene not in bpy.data.scenes:
            names = ", ".join(s.name for s in bpy.data.scenes[:12])
            return EXIT_RUNTIME_ERROR, {"command": args.command, "error": f"A cena '{args.scene}' nao existe. Ha: {names}"}
        context.window.scene = bpy.data.scenes[args.scene]
    if args.command in _SCENE_COMMANDS:
        try:
            payload = _SCENE_COMMANDS[args.command](context, args)
            return payload.pop("exit_code", EXIT_OK), {"command": args.command, **payload}
        except (OSError, RuntimeError, ValueError) as exc:
            return EXIT_RUNTIME_ERROR, {"command": args.command, "error": str(exc)}

    scene = context.scene
    try:
        target = resolve_target(context, args.target, getattr(args, "bone", ""))
    except RuntimeError as exc:
        return EXIT_RUNTIME_ERROR, {"error": str(exc)}
    obj = target.obj
    if obj.animation_data is None:
        obj.animation_data_create()
    if obj.animation_data.use_tweak_mode and (args.action or getattr(args, "all_actions", False)):
        return EXIT_RUNTIME_ERROR, {"error": f"'{obj.name}' esta editando uma faixa NLA, e o Blender nao deixa trocar a Action: saia com Tab e salve o arquivo"}
    if getattr(args, "profile", ""):
        try:
            scene.motion_lens_profile_preset = args.profile.upper()
        except TypeError:
            return EXIT_RUNTIME_ERROR, {"error": f"O perfil '{args.profile}' nao existe. Ha: {', '.join(CATEGORY_WEIGHTS_BY_PROFILE)}"}

    if args.command == "save-baseline":
        if args.action:
            act = bpy.data.actions.get(args.action)
            if act is None:
                return EXIT_RUNTIME_ERROR, {"error": f"Action '{args.action}' nao existe"}
            assign_action_with_slot(obj, act)
        saved = save_baseline(context, path=args.out, armature_name=obj.name, bone=target.bone)
        return EXIT_OK, {"command": "save-baseline", "path": saved, "target": target.to_dict()}

    if args.command == "auto-fix":
        if target.type != 'ARMATURE':
            return EXIT_RUNTIME_ERROR, {"error": f"auto-fix so corrige Armature; o alvo e '{target.name}' ({target.type}, {target.chosen_by})"}
        if args.action:
            act = bpy.data.actions.get(args.action)
            if act is None:
                return EXIT_RUNTIME_ERROR, {"error": f"Action '{args.action}' nao existe"}
            assign_action_with_slot(obj, act)
        summary = run_closed_loop_optimizer(
            context,
            max_iterations=args.max_iter,
            activate_result=True,
            armature_name=obj.name,
            include_principles=bool(args.include_principles),
        )
        if args.out:
            os.makedirs(os.path.dirname(os.path.abspath(args.out)) or ".", exist_ok=True)
            with open(args.out, "w", encoding="utf-8") as handle:
                json.dump(summary, handle, ensure_ascii=False, indent=2)
        if args.save_blend:
            summary = {**summary, "blend": _save_blend(args.save_blend)}
        return EXIT_OK, summary

    # Subcomando: audit
    baseline = os.path.abspath(args.baseline) if args.baseline else ""
    if baseline and not os.path.isfile(baseline):
        return EXIT_RUNTIME_ERROR, {"error": f"O baseline '{baseline}' nao existe: grave-o com save-baseline", "target": target.to_dict()}
    out_dir = os.path.abspath(args.out if args.out else _ensure_output_dir(scene))
    os.makedirs(out_dir, exist_ok=True)
    scene.motion_lens_output_dir = out_dir
    if args.contract:
        scene.motion_lens_contract = args.contract
    # Cobrar flashes, ou pedir um modo ou uma paleta, sem olhar a cor passaria sempre
    include_color_metrics = bool(args.color or args.color_mode or args.color_palette or args.max_flashes is not None)
    if include_color_metrics:
        scene.motion_lens_analyze_color = True
        scene.motion_lens_color_mode = args.color_mode or scene.motion_lens_color_mode
        scene.motion_lens_color_palette = args.color_palette or scene.motion_lens_color_palette

    skipped: list[str] = []
    if args.all_actions:
        long_enough = [a for a in bpy.data.actions if (a.frame_range[1] - a.frame_range[0]) >= 1.0]
        actions_to_audit = [a for a in long_enough if _moves(a, target)]
        skipped = [a.name for a in long_enough if a not in actions_to_audit]
    elif args.action:
        act = bpy.data.actions.get(args.action)
        if act is None:
            return EXIT_RUNTIME_ERROR, {"error": f"Action '{args.action}' nao encontrada"}
        actions_to_audit = [act]
    elif obj.animation_data.action or not target.character or any(track.strips for track in obj.animation_data.nla_tracks):
        # Objeto sem Action própria pode ser movido por pai ou restrição, e o personagem, por faixas NLA: audita como está
        actions_to_audit = [obj.animation_data.action]
    else:
        actions_to_audit = []

    if not actions_to_audit:
        return EXIT_RUNTIME_ERROR, {"error": "Nenhuma Action disponivel para auditar"}

    orig_action = obj.animation_data.action
    orig_slot = getattr(obj.animation_data, "action_slot", None)

    audit_results: list[dict[str, Any]] = []
    has_contract_fail = False
    has_quality_fail = False

    # O osso que só outra Action mexe ficaria na pose dela, e a nota mudaria com a ordem
    compared, home = [a for a in {orig_action, *actions_to_audit} if a], obj.matrix_basis.copy()
    try:
        with _restore_frame(scene):
            for act in actions_to_audit:
                t0 = time.perf_counter()
                if act is not None and not obj.animation_data.use_tweak_mode:
                    play_action(obj, act, orig_slot, compared, home)
                res = analyze_motion(context, armature_name=obj.name, use_cache=False, bone=target.bone)
                res.target["chosen_by"] = target.chosen_by
                elapsed = time.perf_counter() - t0

                c_violations = list(res.contract.get("violations", ()))
                regressions: list[str] = []
                color_metrics: dict[str, Any] = {}
                if include_color_metrics:
                    cdata = res.color_analysis or {}
                    color_metrics = {
                        "mode": cdata.get("mode", scene.motion_lens_color_mode),
                        "mean_delta_e": cdata.get("mean_delta_e", 0.0),
                        "peak_delta_e": cdata.get("peak_delta_e", 0.0),
                        "loop_delta_e": cdata.get("loop_delta_e", 0.0),
                        "coverage_mean": cdata.get("coverage_mean", 0.0),
                        "max_flashes_per_sec": cdata.get("max_flashes_per_sec", 0.0),
                    }
                if args.max_flashes is not None:
                    flashes = float((res.color_analysis or {}).get("max_flashes_per_sec", 0.0) or 0.0)
                    if flashes > float(args.max_flashes):
                        regressions.append(
                            f"Flashes/s {flashes:.2f} > maximo permitido {float(args.max_flashes):.2f}"
                        )

                if args.min_score is not None:
                    if res.overall_score is None:
                        why = next((c.reason for c in res.category_scores.values() if c.reason), "")
                        regressions.append(f"Score {STATUS_NOT_EVALUATED} ({why}): nao da para garantir o minimo {float(args.min_score):.1f}")
                    elif res.overall_score < float(args.min_score):
                        regressions.append(f"Score {res.overall_score:.1f} < minimo exigido {float(args.min_score):.1f}")

                if baseline:
                    base_cmp = compare_baseline(context, path=baseline, analysis=res)
                    if not base_cmp["passed"]:
                        regressions.extend(base_cmp["regressions"])

                if c_violations:
                    has_contract_fail = True
                if regressions:
                    has_quality_fail = True

                dash_path = ""
                act_name = act.name if act else "(sem action)"
                if args.dashboard:
                    safe_name = "".join(ch if ch.isalnum() or ch in ("_", "-") else "_" for ch in act_name)
                    dash_path = os.path.join(out_dir, f"dashboard_{safe_name}.html")
                    build_html_report(context, output_path=dash_path, include_renders=False, analysis=res)

                passed = (not c_violations) and (not regressions)
                pillar = res.category_scores.get(CATEGORY_CONTRACT)
                has_contract = pillar is not None and pillar.evaluated or bool(res.contract.get("checked"))
                gates = [name for name, asked in (
                    ("contrato", has_contract), ("baseline", bool(baseline)), (f"nota minima {args.min_score}", args.min_score is not None),
                    (f"no maximo {args.max_flashes} flashes por segundo", args.max_flashes is not None),
                ) if asked]
                entry: dict[str, Any] = {
                    "armature": obj.name,
                    "target": res.target,
                    "coverage": res.coverage,
                    "action": act_name,
                    "profile": res.profile,
                    "overall_score": res.overall_score,
                    "category_scores": {k: v.to_dict() for k, v in res.category_scores.items()},
                    "issue_count": res.issue_count_total,
                    "severities": {name: sum(1 for i in res.all_issues if i.severity == name) for name in ("ALTO", "MEDIO", "BAIXO", "INFO")},
                    "passed": passed,
                    "gates": gates,
                    "contract_violations": c_violations,
                    "regressions": regressions,
                    "dashboard": dash_path,
                    "elapsed_s": round(elapsed, 4),
                }
                if include_color_metrics:
                    entry["color_metrics"] = color_metrics
                audit_results.append(entry)
    except (RuntimeError, ValueError) as exc:
        return EXIT_RUNTIME_ERROR, {"error": str(exc), "target": target.to_dict()}
    finally:
        if not obj.animation_data.use_tweak_mode:
            assign_action_with_slot(obj, orig_action, orig_slot)

    summary_payload = {
        "schema": "arenamon.motion-lens-ci-audit/1.1",
        "passed": (not has_contract_fail) and (not has_quality_fail),
        "target": target.to_dict(),
        "skipped_actions": skipped,
        "total_actions": len(audit_results),
        "failed_actions": sum(1 for r in audit_results if not r["passed"]),
        "results": audit_results,
    }

    summary_json_path = os.path.join(out_dir, "motion_lens_ci_summary.json")
    with open(summary_json_path, "w", encoding="utf-8") as handle:
        json.dump(summary_payload, handle, ensure_ascii=False, indent=2)
    summary_payload["summary_json"] = summary_json_path

    if args.dashboard:
        summary_payload["index_html"] = _write_batch_index_html(audit_results, out_dir)

    if args.junit:
        _write_junit_xml(audit_results, args.junit)
        summary_payload["junit_xml"] = os.path.abspath(args.junit)

    exit_code = EXIT_OK
    if has_contract_fail:
        exit_code = EXIT_CONTRACT_VIOLATION
    elif has_quality_fail:
        exit_code = EXIT_REGRESSION_OR_SCORE

    return exit_code, summary_payload


if __name__ == "__main__":
    try:
        code, out = run_cli()
    except Exception as exc:                               # sem isto o Blender sairia com 0 e sem a linha JSON
        traceback.print_exc()
        code, out = EXIT_RUNTIME_ERROR, {"error": f"{type(exc).__name__}: {exc}"}
    brief: dict[str, Any] = {k: out[k] for k in ("command", "target", "error") if k in out}
    if "error" not in out:
        if out.get("texto"):
            print(out["texto"])
            brief["resumo"] = out["resumo"]
        elif "command" in out or any(name in sys.argv for name in prop_cli.COMMANDS):
            brief = prop_cli.jsonable(out)
    print(json.dumps({"exit_code": code, "passed": out.get("passed", code == 0), **brief}, ensure_ascii=False))
    if code != 0:
        sys.exit(code)
