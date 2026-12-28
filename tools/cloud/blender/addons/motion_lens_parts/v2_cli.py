"""Comandos CLI Headless do Motion Lens 2.0 (Wave 3) seguindo a convenção de `cli.py`."""
from __future__ import annotations

import html
import inspect
import json
import os
from typing import Any, Callable

import bpy

from . import (
    ai_pipeline,
    calibration,
    nla_layers,
    poses_tween,
    rhythm_editor,
    v2_blender,
)
from .analysis import analyze_motion
from .common import _context, resolve_target
from .fixes.action_utils import assign_action_with_slot
from .sampler import action_span

JULGAMENTO_TEXT = "a ferramenta mede e prepara a candidata; quem aprova ou reprova e o criador"


def _resolve_path(raw: str) -> str:
    if not raw:
        return ""
    if raw.startswith("//"):
        return os.path.abspath(bpy.path.abspath(raw))
    return os.path.abspath(raw)


def _blend_path(raw: str) -> str:
    resolved = _resolve_path(raw)
    return resolved if resolved.lower().endswith(".blend") else resolved + ".blend"


def _is_open_blend(path: str) -> bool:
    here = getattr(bpy.data, "filepath", "") or ""
    if not here or not path:
        return False
    if os.path.exists(path) and os.path.exists(here):
        return os.path.samefile(path, here)
    return os.path.normcase(os.path.realpath(path)) == os.path.normcase(os.path.realpath(here))


def _preflight_save_blend(save_blend: str) -> str:
    """Valida `--save-blend` antes de mutar a cena para nunca sobrescrever o arquivo aberto."""
    if not save_blend:
        return ""
    full = _blend_path(save_blend)
    if _is_open_blend(full):
        raise ValueError("--save-blend aponta para o arquivo aberto: use outro nome para preservar o original")
    if os.path.isdir(full):
        raise ValueError(f"--save-blend '{full}' e uma pasta, nao um arquivo .blend")
    parent = os.path.dirname(full)
    if parent:
        os.makedirs(parent, exist_ok=True)
    return full


def _save_blend_if_requested(save_blend: str) -> dict[str, str]:
    full = _preflight_save_blend(save_blend)
    if not full:
        return {}
    bpy.ops.wm.save_as_mainfile(filepath=full)
    return {"blend": full}


def _jsonable(value: Any) -> Any:
    return ai_pipeline._jsonable(value)


def _write_json(path: str, payload: Any) -> str:
    full = _resolve_path(path)
    parent = os.path.dirname(full)
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(full, "w", encoding="utf-8") as handle:
        json.dump(_jsonable(payload), handle, ensure_ascii=False, indent=2)
    return full


def _csv_list(raw: str) -> list[str]:
    return [item.strip() for item in (raw or "").split(",") if item.strip()]


def _csv_ints(raw: str) -> list[int]:
    out: list[int] = []
    for item in _csv_list(raw):
        out.append(int(item))
    return out


def _csv_floats(raw: str) -> list[float]:
    return [float(item) for item in _csv_list(raw)]


def _parse_bool_flag(raw: str) -> bool:
    low = raw.strip().lower()
    if low in ("1", "true", "sim", "yes", "on"):
        return True
    if low in ("0", "false", "nao", "no", "off"):
        return False
    raise ValueError(f"Valor booleano invalido: '{raw}'")


def _call_with_accepted_kwargs(fn, *pos_args, **kwargs) -> Any:
    try:
        sig = inspect.signature(fn)
    except (TypeError, ValueError):
        return fn(*pos_args, **kwargs)
    params = sig.parameters
    if any(p.kind == inspect.Parameter.VAR_KEYWORD for p in params.values()):
        return fn(*pos_args, **kwargs)
    filtered = {k: v for k, v in kwargs.items() if k in params}
    return fn(*pos_args, **filtered)


def _wrap(command: str, payload: dict[str, Any], exit_code: int = 0) -> dict[str, Any]:
    clean = _jsonable(payload) if isinstance(payload, dict) else {"result": _jsonable(payload)}
    return {
        "command": command,
        "exit_code": int(exit_code),
        "julgamento": JULGAMENTO_TEXT,
        **clean,
    }


def _resolve_obj(context, target_name: str = "", action_name: str = ""):
    target = resolve_target(context, target_name or None)
    obj = target.obj
    if action_name:
        act = bpy.data.actions.get(action_name)
        if act is None:
            raise RuntimeError(f"Action '{action_name}' nao encontrada")
        assign_action_with_slot(obj, act)
    return target, obj


def _import_optional(mod_name: str):
    if mod_name == "multi_target":
        try:
            from . import multi_target  # type: ignore
            return multi_target
        except ImportError as exc:
            raise RuntimeError("Modulo 'multi_target' ainda nao disponivel em motion_lens_parts") from exc
    if mod_name == "visual_guides":
        try:
            from . import visual_guides  # type: ignore
            return visual_guides
        except ImportError as exc:
            raise RuntimeError("Modulo 'visual_guides' ainda nao disponivel em motion_lens_parts") from exc
    raise RuntimeError(f"Modulo desconhecido '{mod_name}'")


# ---------------------------------------------------------------------------
# Parsers
# ---------------------------------------------------------------------------


def add_parsers(sub) -> None:
    def _add_scene(p):
        p.add_argument("--scene", default="", help="Cena onde o alvo esta (padrao: a aberta no arquivo)")

    # 1. ai-run
    p = sub.add_parser("ai-run", help="Pipeline mestre AI-first: analisa, corrige em clone e gera revisao_criador.html")
    p.add_argument("--target", default="", help="Armature ou objeto alvo")
    p.add_argument("--out", default="", help="Pasta de saida (padrao: //motion_lens_output/ai_run)")
    p.add_argument("--save-blend", default="", help="Novo arquivo .blend candidato a gravar")
    p.add_argument("--ref-video", default="", help="JSON de video de referencia para ritmo")
    p.add_argument("--audio", default="", help="Arquivo WAV para batidas e sync")
    p.add_argument("--secondary-bones", "--secondary", dest="secondary_bones", default="", help="Cadeia de ossos secundarios separada por virgula")
    p.add_argument("--spring-preset", default="cauda_elastica", help="Preset da mola secundaria")
    p.add_argument("--defender", default="", help="Objeto defensor para auditoria multi-alvo")
    p.add_argument("--calibration", "--cal", dest="calibration", default="", help="Arquivo JSON de calibracao persistente")
    p.add_argument("--max-iter", type=int, default=6, help="Maximo de iteracoes do otimizador e principios")
    p.add_argument("--apply-squash", action="store_true", help="Aplica squash & stretch guiado por balistica")
    p.add_argument("--apply-moving-hold", action="store_true", help="Converte pausas mortas em moving holds")
    p.add_argument("--apply-gaze", action="store_true", help="Adianta cabeca/olhos antes dos membros")
    p.add_argument("--loop", action="store_true", help="Trata a animacao como ciclo fechado")
    p.add_argument("--max-alerts", type=int, default=None, help="Sai com exit_code=1 se alertas restantes excederem este valor")
    _add_scene(p)

    # 2. ballistics-audit
    p = sub.add_parser("ballistics-audit", help="Audita parabolas balisticas, gravidade efetiva e pouso")
    p.add_argument("--target", default="", help="Armature ou objeto alvo")
    p.add_argument("--gravity", type=float, default=9.81)
    p.add_argument("--ground-z", type=float, default=None)
    p.add_argument("--plan-out", default="", help="Arquivo JSON para gravar batidas de squash")
    p.add_argument("--out", default="", help="Arquivo JSON completo da auditoria")
    p.add_argument("--max-alerts", type=int, default=None)
    _add_scene(p)

    # 3. spring-bake
    p = sub.add_parser("spring-bake", help="Simula mola secundaria em cadeia de ossos e assa em Action/NLA")
    p.add_argument("--target", default="")
    p.add_argument("--bones", required=True, help="Ossos da cadeia em ordem, separados por virgula")
    p.add_argument("--preset", default="cauda_elastica")
    p.add_argument("--loop", action="store_true")
    p.add_argument("--max-energy-ratio", type=float, default=0.85)
    p.add_argument("--use-layer", "--layer", dest="use_layer", action="store_true", help="Grava numa camada NLA ML_Layer_spring")
    p.add_argument("--layer-name", default="spring")
    p.add_argument("--in-place", action="store_true", help="Edita na Action ativa (quando nao usar --use-layer)")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    # 4. audio-beats
    p = sub.add_parser("audio-beats", help="Detecta batidas de um WAV e cria marcadores na timeline")
    p.add_argument("--wav", required=True)
    p.add_argument("--start-frame", "--start", dest="start_frame", type=int, default=None)
    p.add_argument("--threshold", "--sigma", dest="threshold", type=float, default=1.6)
    p.add_argument("--prefix", default="AUD ")
    p.add_argument("--out", default="")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    # 5. audio-sync
    p = sub.add_parser("audio-sync", help="Faz snap de quadros para batidas detectadas em WAV")
    p.add_argument("--wav", required=True)
    p.add_argument("--frames", required=True, help="Quadros separados por virgula")
    p.add_argument("--max-shift", type=int, default=3)
    p.add_argument("--start-frame", "--start", dest="start_frame", type=int, default=None)
    p.add_argument("--out", default="")
    _add_scene(p)

    # 6. gaze-audit
    p = sub.add_parser("gaze-audit", help="Audita se o olhar (cabeca/olhos) antecipa a acao dos membros")
    p.add_argument("--target", default="")
    p.add_argument("--head-bone", default="")
    p.add_argument("--eye-bones", default="")
    p.add_argument("--action-bones", default="")
    p.add_argument("--min-lead", type=int, default=2)
    p.add_argument("--max-lead", type=int, default=6)
    p.add_argument("--max-alerts", type=int, default=None)
    p.add_argument("--out", default="")
    _add_scene(p)

    # 7. gaze-fix
    p = sub.add_parser("gaze-fix", help="Adianta FCurves de rotacao do olhar e opcionalmente adiciona piscadas")
    p.add_argument("--target", default="")
    p.add_argument("--lead", type=int, default=3)
    p.add_argument("--head-bone", default="")
    p.add_argument("--eye-bones", default="")
    p.add_argument("--add-blinks", action="store_true")
    p.add_argument("--blink-targets", default="")
    p.add_argument("--in-place", action="store_true")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    # 8. rhythm-step
    p = sub.add_parser("rhythm-step", help="Quantiza FCurves em 1s/2s/3s (CONSTANT) preservando quadros protegidos")
    p.add_argument("--target", default="")
    p.add_argument("--step", type=int, default=2)
    p.add_argument("--protected", "--protect", dest="protected", default="", help="Quadros protegidos separados por virgula")
    p.add_argument("--start", type=int, default=None)
    p.add_argument("--end", type=int, default=None)
    p.add_argument("--create-constraint", action="store_true", help="Cria CHILD_OF persistente se nao houver constraint equivalente")
    p.add_argument("--in-place", action="store_true")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    # 9. rhythm-apply-ref
    p = sub.add_parser("rhythm-apply-ref", help="Remapeia chaves pelo ritmo de um JSON de video de referencia")
    p.add_argument("--target", default="")
    p.add_argument("--video-json", required=True)
    p.add_argument("--in-place", action="store_true")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    # 10. moving-hold
    p = sub.add_parser("moving-hold", help="Converte pausas mortas em moving holds organicos")
    p.add_argument("--target", default="")
    p.add_argument("--amplitude", type=float, default=0.03)
    p.add_argument("--breath-cycles", type=float, default=1.0)
    p.add_argument("--min-hold", type=int, default=6)
    p.add_argument("--in-place", action="store_true")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    # 11. poses-extract
    p = sub.add_parser("poses-extract", help="Extrai poses em JSON (motion-lens.poses/1)")
    p.add_argument("--target", default="")
    p.add_argument("--frames", default="", help="Quadros separados por virgula")
    p.add_argument("--action", default="")
    p.add_argument("--out", default="")
    _add_scene(p)

    # 12. breakdown
    p = sub.add_parser("breakdown", help="Cria pose de breakdown em arco entre dois quadros")
    p.add_argument("--target", default="")
    p.add_argument("--frame-a", "--a", dest="frame_a", type=int, required=True)
    p.add_argument("--frame-b", "--b", dest="frame_b", type=int, required=True)
    p.add_argument("--target-frame", "--frame", dest="target_frame", type=int, default=None)
    p.add_argument("--bias", type=float, default=0.5)
    p.add_argument("--overshoot", type=float, default=0.0)
    p.add_argument("--arc-height", type=float, default=0.12)
    p.add_argument("--mirror", action="store_true")
    p.add_argument("--bones", default="")
    p.add_argument("--in-place", action="store_true")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    # 13. pose-apply
    p = sub.add_parser("pose-apply", help="Aplica ou mistura pose salva (motion-lens.poses/1)")
    p.add_argument("--target", default="")
    p.add_argument("--pose-json", "--poses", dest="pose_json", required=True)
    p.add_argument("--pose-frame", type=int, default=None)
    p.add_argument("--target-frame", "--frame", dest="target_frame", type=int, default=None)
    p.add_argument("--blend", type=float, default=1.0)
    p.add_argument("--mirror", action="store_true")
    p.add_argument("--bones", default="")
    p.add_argument("--in-place", action="store_true")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    # 14-18. NLA layers
    p = sub.add_parser("layer-list", help="Lista camadas NLA do alvo")
    p.add_argument("--target", default="")
    _add_scene(p)

    p = sub.add_parser("layer-create", help="Cria camada NLA nao destrutiva ML_Layer_<nome>")
    p.add_argument("--target", default="")
    p.add_argument("--name", required=True)
    p.add_argument("--action", default="")
    p.add_argument("--blend-type", "--blend", dest="blend_type", default="COMBINE", choices=["REPLACE", "COMBINE", "ADD", "SUBTRACT", "MULTIPLY"])
    p.add_argument("--influence", type=float, default=1.0)
    p.add_argument("--frame-start", type=int, default=None)
    p.add_argument("--duplicate", action="store_true")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    p = sub.add_parser("layer-set", help="Ajusta influencia, mute ou blend_type de uma camada NLA")
    p.add_argument("--target", default="")
    p.add_argument("--name", required=True)
    p.add_argument("--influence", type=float, default=None)
    p.add_argument("--mute", nargs="?", const="true", default="", help="true/false para mutar ou desmutar")
    p.add_argument("--unmute", action="store_true", help="Desmuta a camada (equivalente a --mute false)")
    p.add_argument("--blend-type", default="", choices=["", "REPLACE", "COMBINE", "ADD", "SUBTRACT", "MULTIPLY"])
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    p = sub.add_parser("layer-bake", help="Assa a pilha NLA em uma nova Action derivada")
    p.add_argument("--target", default="")
    p.add_argument("--out-action", "--out-name", dest="out_action", default="")
    p.add_argument("--clear-ml-layers", "--clear-layers", dest="clear_ml_layers", action="store_true")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    p = sub.add_parser("layer-clear", help="Remove uma ou todas as camadas ML_Layer_*")
    p.add_argument("--target", default="")
    p.add_argument("--name", default="")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    # 19-21. Multi-target
    p = sub.add_parser("multi-audit", help="Audita interacao entre atacante e defensor")
    p.add_argument("--target", "--attacker", dest="target", default="")
    p.add_argument("--defender", required=True)
    p.add_argument("--contact-dist", type=float, default=None)
    p.add_argument("--max-alerts", type=int, default=None)
    p.add_argument("--out", default="")
    _add_scene(p)

    p = sub.add_parser("multi-hitstop", help="Aplica hitstop sincronizado entre atacante e defensor")
    p.add_argument("--target", "--attacker", dest="target", default="")
    p.add_argument("--defender", required=True)
    p.add_argument("--frame", type=int, required=True)
    p.add_argument("--duration", type=int, default=3)
    p.add_argument("--in-place", action="store_true")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    p = sub.add_parser("space-switch", help="Assa mudanca de espaco/pai temporario em Action derivada")
    p.add_argument("--target", default="")
    p.add_argument("--bone", required=True)
    p.add_argument("--parent", "--new-parent", dest="parent", required=True)
    p.add_argument("--parent-bone", default="")
    p.add_argument("--start", type=int, default=None)
    p.add_argument("--end", type=int, default=None)
    p.add_argument("--create-constraint", action="store_true", help="Cria CHILD_OF persistente se nao houver constraint equivalente")
    p.add_argument("--in-place", action="store_true")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    # 22-23. Visual guides
    p = sub.add_parser("arc-edit", help="Edita ponto de arco em um quadro especifico")
    p.add_argument("--target", default="")
    p.add_argument("--bone", default="")
    p.add_argument("--frame", type=int, required=True)
    p.add_argument("--delta", required=True, help="Deslocamento x,y,z em metros (ex: 0,0,0.1)")
    p.add_argument("--in-place", action="store_true")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    p = sub.add_parser("visual-guides", help="Grava guias SVG e previa HTML opcional de visual_guides")
    p.add_argument("--target", default="")
    p.add_argument("--out", required=True, help="Pasta onde gravar os arquivos SVG")
    p.add_argument("--html", action="store_true", help="Gera mini previa visual_guides.html")
    _add_scene(p)

    # 24-26. Calibration
    p = sub.add_parser("calibrate-import", help="Importa veredito.json para arquivo de calibracao")
    p.add_argument("--cal", required=True, help="Arquivo JSON de calibracao")
    p.add_argument("--verdict", required=True, help="Arquivo veredito.json exportado da pagina HTML5")

    p = sub.add_parser("calibrate-confirm", help="Confirma sugestoes pendentes e salva o arquivo de calibracao")
    p.add_argument("--cal", required=True)
    p.add_argument("--kinds", default="", help="Tipos separados por virgula (padrao: todos)")
    p.add_argument("--metrics", default="", help="Metricas separadas por virgula (padrao: todas)")
    p.add_argument("--profile", default=None)

    p = sub.add_parser("calibrate-show", help="Carrega e exibe o resumo do arquivo de calibracao")
    p.add_argument("--cal", required=True)

    # 27-30. Sintese procedural, pacote de jogo, higiene de export e catalogo para agentes
    p = sub.add_parser("motion-synth", help="Gera blocking base procedural (idle, walk, run, jump, strike) em nova Action")
    p.add_argument("--target", default="")
    p.add_argument("--preset", required=True, choices=["idle", "walk", "run", "jump", "strike"])
    p.add_argument("--duration", type=float, default=None, help="Duracao em segundos (padrao: do preset)")
    p.add_argument("--amplitude", type=float, default=1.0)
    p.add_argument("--gravity", type=float, default=9.81, help="Gravidade em m/s^2 (usada em jump)")
    p.add_argument("--root-speed", type=float, default=0.0, help="Velocidade de root motion em m/s")
    p.add_argument("--start", type=int, default=None)
    p.add_argument("--action-name", default="")
    p.add_argument("--save-blend", default="")
    _add_scene(p)

    p = sub.add_parser("game-pack", help="Empacota eventos, squash, smear, audio e paridade em um unico .mlpack.json")
    p.add_argument("--target", default="")
    p.add_argument("--out", required=True, help="Arquivo .mlpack.json de saida")
    p.add_argument("--loop", action="store_true")
    p.add_argument("--squash-plan", default="", help="JSON de plano de squash opcional")
    p.add_argument("--smear-json", default="", help="smear.json opcional")
    p.add_argument("--audio", default="", help="WAV opcional para incluir batidas")
    p.add_argument("--cal", default="", help="Arquivo de calibracao opcional")
    _add_scene(p)

    p = sub.add_parser("export-check", help="Audita higiene de exportacao glTF/Godot (somente leitura)")
    p.add_argument("--target", default="")
    p.add_argument("--out", default="", help="Arquivo JSON opcional")
    p.add_argument("--strict", action="store_true", help="Sai com codigo 1 se houver alerta ALTO")
    _add_scene(p)

    sub.add_parser("v2-describe", help="Catalogo JSON de todos os comandos Motion Lens 2.0, usos e fluxo para agentes")


# ---------------------------------------------------------------------------
# Command implementations
# ---------------------------------------------------------------------------


def _cmd_ai_run(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    res = ai_pipeline.run_ai_pipeline(
        context=context,
        target_name=args.target,
        out_dir=args.out,
        save_blend=args.save_blend,
        ref_video_json=args.ref_video,
        audio_wav=args.audio,
        secondary_bones=_csv_list(args.secondary_bones) or None,
        spring_preset=args.spring_preset,
        defender_name=args.defender,
        calibration_path=args.calibration,
        max_iterations=args.max_iter,
        apply_squash=args.apply_squash,
        apply_moving_hold=args.apply_moving_hold,
        apply_gaze=args.apply_gaze,
        loop=args.loop,
    )
    alerts = int((res.get("after") or {}).get("active_issue_count", 0))
    failed = args.max_alerts is not None and alerts > int(args.max_alerts)
    return _wrap("ai-run", {"passed": not failed, **res}, exit_code=1 if failed else 0)


def _cmd_ballistics_audit(context, args) -> dict[str, Any]:
    res = v2_blender.audit_ballistics_blender(
        context=context,
        target_name=args.target,
        gravity=args.gravity,
        ground_z=args.ground_z,
        plan_out=args.plan_out,
    )
    if args.out:
        res["out"] = _write_json(args.out, res)
    alerts = len(res.get("alertas", []))
    failed = args.max_alerts is not None and alerts > int(args.max_alerts)
    return _wrap("ballistics-audit", {"passed": not failed, **res}, exit_code=1 if failed else 0)


def _cmd_spring_bake(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    res = v2_blender.bake_secondary_spring(
        context=context,
        obj=obj,
        bone_names=_csv_list(args.bones),
        preset=args.preset,
        loop=args.loop,
        max_energy_ratio=args.max_energy_ratio,
        use_layer=args.use_layer,
        layer_name=args.layer_name,
        create_derived=not args.in_place,
    )
    return _wrap("spring-bake", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_audio_beats(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    res = v2_blender.mark_audio_beats(
        context=context,
        wav_path=args.wav,
        start_frame=args.start_frame,
        threshold_sigma=args.threshold,
        prefix=args.prefix,
    )
    if args.out:
        res["out"] = _write_json(args.out, res)
    return _wrap("audio-beats", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_audio_sync(context, args) -> dict[str, Any]:
    res = v2_blender.sync_frames_to_audio(
        context=context,
        wav_path=args.wav,
        frames=_csv_ints(args.frames),
        max_shift=args.max_shift,
        start_frame=args.start_frame,
    )
    if args.out:
        res["out"] = _write_json(args.out, res)
    return _wrap("audio-sync", res)


def _cmd_gaze_audit(context, args) -> dict[str, Any]:
    _, obj = _resolve_obj(context, args.target)
    res = v2_blender.audit_gaze_lead(
        context=context,
        obj=obj,
        head_bone=args.head_bone,
        eye_bones=_csv_list(args.eye_bones) if args.eye_bones else None,
        action_bones=_csv_list(args.action_bones) if args.action_bones else None,
        min_lead_frames=args.min_lead,
        max_lead_frames=args.max_lead,
    )
    if args.out:
        res["out"] = _write_json(args.out, res)
    alerts = len(res.get("alertas", []))
    failed = args.max_alerts is not None and alerts > int(args.max_alerts)
    return _wrap("gaze-audit", {"passed": not failed, **res}, exit_code=1 if failed else 0)


def _cmd_gaze_fix(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    res = v2_blender.apply_gaze_lead(
        context=context,
        obj=obj,
        lead_frames=args.lead,
        head_bone=args.head_bone,
        eye_bones=_csv_list(args.eye_bones) if args.eye_bones else None,
        add_blinks=args.add_blinks,
        blink_bones_or_keys=_csv_list(args.blink_targets) if args.blink_targets else None,
        create_derived=not args.in_place,
    )
    return _wrap("gaze-fix", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_rhythm_step(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    res = rhythm_editor.quantize_action_drawings(
        context=context,
        obj=obj,
        step=args.step,
        protected=_csv_ints(args.protected) if args.protected else None,
        start=args.start,
        end=args.end,
        create_derived=not args.in_place,
    )
    return _wrap("rhythm-step", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_rhythm_apply_ref(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    res = rhythm_editor.apply_ref_video_rhythm(
        context=context,
        obj=obj,
        video_json_path=args.video_json,
        create_derived=not args.in_place,
    )
    return _wrap("rhythm-apply-ref", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_moving_hold(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    res = rhythm_editor.convert_dead_holds(
        context=context,
        obj=obj,
        amplitude=args.amplitude,
        breath_cycles=args.breath_cycles,
        min_hold_frames=args.min_hold,
        create_derived=not args.in_place,
    )
    return _wrap("moving-hold", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_poses_extract(context, args) -> dict[str, Any]:
    _, obj = _resolve_obj(context, args.target)
    res = poses_tween.extract_poses(
        context=context,
        obj=obj,
        frames=_csv_ints(args.frames) if args.frames else None,
        action=args.action or None,
        out_path=_resolve_path(args.out) if args.out else "",
    )
    return _wrap("poses-extract", res)


def _cmd_breakdown(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    res = poses_tween.create_breakdown(
        context=context,
        obj=obj,
        frame_a=args.frame_a,
        frame_b=args.frame_b,
        target_frame=args.target_frame,
        bias=args.bias,
        overshoot=args.overshoot,
        arc_height=args.arc_height,
        mirror=args.mirror,
        bones=_csv_list(args.bones) if args.bones else None,
        create_derived=not args.in_place,
    )
    return _wrap("breakdown", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_pose_apply(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    res = poses_tween.apply_pose(
        context=context,
        obj=obj,
        pose_data=_resolve_path(args.pose_json),
        pose_frame=args.pose_frame,
        target_frame=args.target_frame,
        blend=args.blend,
        mirror=args.mirror,
        bones=_csv_list(args.bones) if args.bones else None,
        create_derived=not args.in_place,
    )
    return _wrap("pose-apply", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_layer_list(context, args) -> dict[str, Any]:
    _, obj = _resolve_obj(context, args.target)
    layers = nla_layers.list_layers(obj)
    return _wrap("layer-list", {"object": obj.name, "layers": layers, "count": len(layers)})


def _cmd_layer_create(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    res = nla_layers.create_layer(
        obj=obj,
        layer_name=args.name,
        action=args.action or None,
        blend_type=args.blend_type,
        influence=args.influence,
        frame_start=args.frame_start,
        duplicate_action=args.duplicate,
    )
    return _wrap("layer-create", {"object": obj.name, "layer": res, **_save_blend_if_requested(args.save_blend)})


def _cmd_layer_set(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    if getattr(args, "unmute", False):
        mute_val = False
    else:
        mute_val = _parse_bool_flag(args.mute) if args.mute else None
    blend_val = args.blend_type or None
    res = nla_layers.set_layer(
        obj=obj,
        layer_name=args.name,
        influence=args.influence,
        mute=mute_val,
        blend_type=blend_val,
    )
    return _wrap("layer-set", {"object": obj.name, "layer": res, **_save_blend_if_requested(args.save_blend)})


def _cmd_layer_bake(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    res = nla_layers.bake_layers(
        context=context,
        obj=obj,
        out_action_name=args.out_action,
        clear_ml_layers=args.clear_ml_layers,
    )
    return _wrap("layer-bake", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_layer_clear(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    res = nla_layers.clear_layers(obj=obj, layer_name=args.name)
    return _wrap("layer-clear", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_multi_audit(context, args) -> dict[str, Any]:
    mt = _import_optional("multi_target")
    _, attacker = _resolve_obj(context, args.target)
    defender = context.scene.objects.get(args.defender)
    if defender is None:
        raise RuntimeError(f"Defensor '{args.defender}' nao encontrado na cena '{context.scene.name}'")
    fn = mt.audit_multi_target
    sig = inspect.signature(fn)
    params = list(sig.parameters.keys())
    contact_kwargs: dict[str, Any] = {}
    if args.contact_dist is not None:
        contact_kwargs = {
            "contact_radius": args.contact_dist,
            "contact_dist": args.contact_dist,
            "contact_distance": args.contact_dist,
            "threshold": args.contact_dist,
        }
    if len(params) >= 3 and params[1] in ("attacker", "attacker_obj", "obj_a", "source"):
        res = _call_with_accepted_kwargs(fn, context, attacker, defender, **contact_kwargs)
    else:
        res = _call_with_accepted_kwargs(
            fn,
            context,
            actor_name=attacker.name,
            target_name=defender.name,
            **contact_kwargs,
        )
    if args.out:
        res["out"] = _write_json(args.out, res)
    alerts = len(res.get("alertas", [])) if isinstance(res, dict) else 0
    failed = args.max_alerts is not None and alerts > int(args.max_alerts)
    return _wrap("multi-audit", {"passed": not failed, **res}, exit_code=1 if failed else 0)


def _cmd_multi_hitstop(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    mt = _import_optional("multi_target")
    _, attacker = _resolve_obj(context, args.target)
    defender = context.scene.objects.get(args.defender)
    if defender is None:
        raise RuntimeError(f"Defensor '{args.defender}' nao encontrado na cena '{context.scene.name}'")
    fn = mt.apply_sync_hitstop
    sig = inspect.signature(fn)
    params = list(sig.parameters.keys())
    if len(params) >= 3 and params[1] in ("attacker", "attacker_obj", "obj_a", "source"):
        res = _call_with_accepted_kwargs(
            fn,
            context,
            attacker,
            defender,
            frame=args.frame,
            hit_frame=args.frame,
            duration=args.duration,
            hold_frames=args.duration,
            create_derived=not args.in_place,
        )
    else:
        res = _call_with_accepted_kwargs(
            fn,
            context,
            actor_name=attacker.name,
            target_name=defender.name,
            contact_frame=args.frame,
            hold_frames=args.duration,
            create_derived=not args.in_place,
        )
    return _wrap("multi-hitstop", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_space_switch(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    mt = _import_optional("multi_target")
    _, obj = _resolve_obj(context, args.target)
    parent_obj = context.scene.objects.get(args.parent)
    if parent_obj is None:
        raise RuntimeError(f"Objeto pai '{args.parent}' nao encontrado na cena '{context.scene.name}'")
    ad = getattr(obj, "animation_data", None)
    if ad is not None and getattr(ad, "action", None) is not None:
        span_start, span_end = action_span(ad.action, getattr(ad, "action_slot", None))
        default_start, default_end = int(round(span_start)), int(round(span_end))
    else:
        default_start, default_end = int(context.scene.frame_start), int(context.scene.frame_end)
    start_frame = default_start if args.start is None else int(args.start)
    end_frame = default_end if args.end is None else int(args.end)
    fn = mt.space_switch_bake
    res = _call_with_accepted_kwargs(
        fn,
        context,
        obj,
        bone_name=args.bone,
        start_frame=start_frame,
        end_frame=end_frame,
        new_parent_obj=parent_obj,
        new_parent_bone=args.parent_bone,
        create_derived=not args.in_place,
        create_constraint=bool(args.create_constraint),
    )
    return _wrap("space-switch", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_arc_edit(context, args) -> dict[str, Any]:
    _preflight_save_blend(args.save_blend)
    vg = _import_optional("visual_guides")
    _, obj = _resolve_obj(context, args.target)
    delta_vals = _csv_floats(args.delta)
    if len(delta_vals) != 3:
        raise ValueError("--delta deve ter 3 numeros separados por virgula (x,y,z)")
    fn = vg.edit_arc_frame
    res = _call_with_accepted_kwargs(
        fn,
        context,
        obj,
        bone_name=args.bone,
        frame=args.frame,
        world_offset=tuple(delta_vals),
        create_derived=not args.in_place,
    )
    return _wrap("arc-edit", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_visual_guides(context, args) -> dict[str, Any]:
    vg = _import_optional("visual_guides")
    _, obj = _resolve_obj(context, args.target)
    out_dir = _resolve_path(args.out)
    os.makedirs(out_dir, exist_ok=True)
    anal_res = analyze_motion(context, obj.name, use_cache=False)

    fn = vg.build_scene_svg_guides
    raw_guides = _call_with_accepted_kwargs(
        fn,
        context,
        obj,
        issue_frames=[int(it.frame) for it in anal_res.all_issues],
    )

    svg_items: list[tuple[str, str]] = []
    if isinstance(raw_guides, dict):
        for k, v in raw_guides.items():
            if isinstance(v, str) and "<svg" in v:
                svg_items.append((str(k), v))
    elif isinstance(raw_guides, list):
        for item in raw_guides:
            if isinstance(item, (list, tuple)) and len(item) >= 2 and "<svg" in str(item[1]):
                svg_items.append((str(item[0]), str(item[1])))

    written_files: list[str] = []
    for idx, (label, svg_text) in enumerate(svg_items, start=1):
        safe = "".join(ch if ch.isalnum() or ch in ("_", "-") else "_" for ch in label).strip("_") or f"guide_{idx}"
        svg_path = os.path.join(out_dir, f"{safe}.svg")
        with open(svg_path, "w", encoding="utf-8") as handle:
            handle.write(svg_text)
        written_files.append(svg_path)

    html_path = ""
    if args.html:
        blocks = "\n".join(
            f"<section><h2>{html.escape(label)}</h2><div>{svg_text}</div></section>"
            for label, svg_text in svg_items
        )
        doc = (
            "<!doctype html><meta charset='utf-8'><title>Motion Lens Visual Guides</title>"
            "<style>body{font-family:system-ui;background:#0f1117;color:#eef1f8;padding:24px}"
            "section{margin-bottom:20px;background:#171a23;padding:14px;border-radius:10px}</style>"
            f"<h1>Guias Visuais — {html.escape(obj.name)}</h1>{blocks}"
            f"<p style='color:#939bb2'>{html.escape(JULGAMENTO_TEXT)}</p>"
        )
        html_path = os.path.join(out_dir, "visual_guides.html")
        with open(html_path, "w", encoding="utf-8") as handle:
            handle.write(doc)

    return _wrap(
        "visual-guides",
        {
            "object": obj.name,
            "out_dir": out_dir,
            "svg_files": written_files,
            "html": html_path,
            "count": len(written_files),
        },
    )


def _cmd_calibrate_import(_context_arg, args) -> dict[str, Any]:
    cal_path = _resolve_path(args.cal)
    verdict_path = _resolve_path(args.verdict)
    data = calibration.import_verdict_file(cal_path, verdict_path)
    return _wrap("calibrate-import", {"cal_path": cal_path, "verdict_path": verdict_path, **data})


def _cmd_calibrate_confirm(_context_arg, args) -> dict[str, Any]:
    cal_path = _resolve_path(args.cal)
    data = calibration.load_calibration(cal_path)
    kinds = _csv_list(args.kinds) if args.kinds else None
    metrics = _csv_list(args.metrics) if args.metrics else None
    calibration.confirm_calibration(data, kinds=kinds, metrics=metrics, profile=args.profile)
    calibration.save_calibration(cal_path, data)
    return _wrap("calibrate-confirm", {"cal_path": cal_path, **data})


def _cmd_calibrate_show(_context_arg, args) -> dict[str, Any]:
    cal_path = _resolve_path(args.cal)
    data = calibration.load_calibration(cal_path)
    summary = {
        "cal_path": cal_path,
        "exists": os.path.exists(cal_path),
        "schema": data.get("schema"),
        "resumo": data.get("resumo"),
        "suppressed_kinds": data.get("suppressed_kinds"),
        "thresholds": data.get("thresholds"),
        "ajustes_sugeridos": data.get("ajustes_sugeridos"),
    }
    print(json.dumps(_jsonable(summary), ensure_ascii=False, indent=2))
    return _wrap("calibrate-show", summary)


def _cmd_motion_synth(context, args) -> dict[str, Any]:
    from . import motion_synth

    _preflight_save_blend(args.save_blend)
    _, obj = _resolve_obj(context, args.target)
    res = motion_synth.synthesize_action(
        context=context,
        obj=obj,
        preset=args.preset,
        duration_s=args.duration,
        amplitude=args.amplitude,
        gravity=args.gravity,
        root_motion_speed=args.root_speed,
        start_frame=args.start,
        action_name=args.action_name,
        activate=True,
    )
    return _wrap("motion-synth", {**res, **_save_blend_if_requested(args.save_blend)})


def _cmd_game_pack(context, args) -> dict[str, Any]:
    from . import game_pack

    res = game_pack.export_game_pack_blender(
        context=context,
        target_name=args.target,
        out_path=args.out,
        loop=args.loop,
        squash_plan_path=args.squash_plan,
        smear_json_path=args.smear_json,
        audio_wav_path=args.audio,
        calibration_path=args.cal,
    )
    parity_ok = bool(res.get("parity", {}).get("ok", True))
    return _wrap("game-pack", {"passed": parity_ok, **res}, exit_code=0 if parity_ok else 1)


def _cmd_export_check(context, args) -> dict[str, Any]:
    from . import export_hygiene

    res = export_hygiene.audit_export_hygiene(context=context, target_name=args.target)
    if args.out:
        res["out"] = _write_json(args.out, res)
    failed = bool(args.strict and not res.get("ready_for_review", True))
    return _wrap("export-check", {"passed": not failed, **res}, exit_code=1 if failed else 0)


def _cmd_v2_describe(_context_arg, _args) -> dict[str, Any]:
    from . import motion_synth, secondary_spring

    catalog = {
        "schema": "motion-lens.v2-describe/1",
        "filosofia": "A IA cria, edita, otimiza, audita e empacota tudo via CLI/JSON; o criador apenas aprova, reprova ou calibra via revisao_criador.html/veredito.json.",
        "julgamento": JULGAMENTO_TEXT,
        "regras_para_agentes": [
            "Nunca diga 'aprovado', 'validado' ou 'ficou bom'.",
            "Nunca sobrescreva o arquivo .blend aberto nem mute a Action original.",
            "Em maquinas com pouca RAM, rode no maximo 1 processo do Blender por vez.",
            "Use v2-describe e docs/AGENTES_MOTION_LENS.md antes de encadear comandos.",
            "Ajustes de calibracao so valem apos confirmacao explicita (calibrate-confirm).",
        ],
        "fluxo_recomendado": [
            "1. (Opcional) motion-synth para gerar blocking base em rig parado",
            "2. ai-run para otimizar, aplicar camadas/fisica/ritmo/olhar/squash e gerar revisao_criador.html",
            "3. Entregar revisao_criador.html ao criador e aguardar veredito.json",
            "4. calibrate-import (+ calibrate-confirm se autorizado) para incorporar o veredito",
            "5. export-check antes do export glTF e game-pack para gerar .mlpack.json unificado",
        ],
        "presets_synth": sorted(motion_synth.SYNTH_PRESETS.keys()),
        "presets_spring": sorted(secondary_spring.SPRING_PRESETS.keys()),
        "comandos": sorted(COMMANDS.keys()),
        "documentacao": "docs/AGENTES_MOTION_LENS.md",
    }
    print(json.dumps(catalog, ensure_ascii=False, indent=2))
    return _wrap("v2-describe", catalog)


COMMANDS: dict[str, Callable[[Any, Any], dict[str, Any]]] = {
    "ai-run": _cmd_ai_run,
    "ballistics-audit": _cmd_ballistics_audit,
    "spring-bake": _cmd_spring_bake,
    "audio-beats": _cmd_audio_beats,
    "audio-sync": _cmd_audio_sync,
    "gaze-audit": _cmd_gaze_audit,
    "gaze-fix": _cmd_gaze_fix,
    "rhythm-step": _cmd_rhythm_step,
    "rhythm-apply-ref": _cmd_rhythm_apply_ref,
    "moving-hold": _cmd_moving_hold,
    "poses-extract": _cmd_poses_extract,
    "breakdown": _cmd_breakdown,
    "pose-apply": _cmd_pose_apply,
    "layer-list": _cmd_layer_list,
    "layer-create": _cmd_layer_create,
    "layer-set": _cmd_layer_set,
    "layer-bake": _cmd_layer_bake,
    "layer-clear": _cmd_layer_clear,
    "multi-audit": _cmd_multi_audit,
    "multi-hitstop": _cmd_multi_hitstop,
    "space-switch": _cmd_space_switch,
    "arc-edit": _cmd_arc_edit,
    "visual-guides": _cmd_visual_guides,
    "calibrate-import": _cmd_calibrate_import,
    "calibrate-confirm": _cmd_calibrate_confirm,
    "calibrate-show": _cmd_calibrate_show,
    "motion-synth": _cmd_motion_synth,
    "game-pack": _cmd_game_pack,
    "export-check": _cmd_export_check,
    "v2-describe": _cmd_v2_describe,
}


__all__ = ["COMMANDS", "JULGAMENTO_TEXT", "add_parsers"]
