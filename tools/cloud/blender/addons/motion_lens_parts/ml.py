"""Motion Lens para IA: grava, mede, compara, varre e refaz arremessos pela linha de comando, sem abrir o Blender.

Comece por aqui:
    python motion_lens_parts/ml.py describe
    python motion_lens_parts/ml.py guide

Só precisa de Python 3.11 ou mais novo com NumPy. Sem NumPy no sistema, use o Python que vem dentro do Blender.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import traceback
from typing import Any, Iterable

HERE = os.path.dirname(os.path.abspath(__file__))
if os.path.dirname(HERE) not in sys.path:
    sys.path.insert(0, os.path.dirname(HERE))

EXIT_OK = 0
EXIT_ALERTS = 1
EXIT_CONTRACT = 2
EXIT_ERROR = 3
EXIT_CODES = {
    EXIT_OK: "nenhum alerta (em compare: nada piorou, apareceu nem deixou de ser medido)",
    EXIT_ALERTS: "ha alertas (em compare: algo piorou, apareceu ou ficou sem dados de um lado; em selftest: a ferramenta nao esta confiavel)",
    EXIT_CONTRACT: "contrato violado (em compare: pela gravacao de depois)",
    EXIT_ERROR: "erro: a mensagem sai em stderr",
}
SEVERITIES = ("INFO", "BAIXO", "MEDIO", "ALTO")
NO_CONTRACT = "Nenhum contrato carregado"      # o normal: não é falta de dado que valha repetir em cada lançamento
# Onde ficam o jogo e o Godot nesta máquina: {"game": pasta do projeto, "godot": executável}
MACHINE = os.path.join(HERE, "ml_maquina.json")


# ---------------------------------------------------------------------- entrada e saída

def _limits(pairs: list[str]) -> dict[str, float]:
    out = {}
    for pair in pairs:
        name, sep, value = pair.partition("=")
        if not sep:
            raise ValueError(f"Limite precisa ser nome=valor: {pair}")
        try:
            out[name.strip()] = float(value)
        except ValueError:
            raise ValueError(f"Limite {name.strip()} precisa de um numero, e veio \"{value}\"") from None
    return out


def _wanted(args: argparse.Namespace, name: str, slot: Any) -> bool:
    return args.only in name and args.slot in (None, slot)


def _asked(args: argparse.Namespace) -> str:
    return " ".join([f"'{args.only}' no nome"] * bool(args.only) + [f"slot {args.slot}"] * (args.slot is not None)) or "nada dentro"


def _tracks(args: argparse.Namespace, path: str) -> dict[str, Any]:
    from motion_lens_parts.throw.track import load_tracks

    tracks = {k: v for k, v in load_tracks(path).items() if _wanted(args, k, v.meta.get("slot"))}
    if not tracks:
        raise ValueError(f"Nenhuma trilha com {_asked(args)} em {path}")
    return tracks


def _contract(path: str) -> dict[str, Any] | None:
    if not path:
        return None
    from motion_lens_parts.throw.contract import load_contract

    return load_contract(path)


def _gestures(args: argparse.Namespace) -> list[Any]:
    """Um nível pronto (`padrao`, `rapido`, `completo`) ou o arquivo de uma lista."""
    from motion_lens_parts.throw.gestures import LEVELS, load_gestures, standard_gestures

    which = args.gestures
    found = [g for g in (standard_gestures(which) if which in LEVELS else load_gestures(which)) if _wanted(args, g.name, g.slot)]
    if not found:
        raise ValueError(f"Nenhum gesto com {_asked(args)} em {which}")
    return found


def _machine(key: str, given: str = "") -> str:
    """Caminho dado na linha de comando ou, sem ele, o desta máquina."""
    from motion_lens_parts.throw.track import read_json

    path = given or (read_json(MACHINE).get(key, "") if os.path.isfile(MACHINE) else "")
    if not os.path.exists(path):
        raise ValueError(f"Nao achei --{key} ({path or 'nada informado'}). Passe --{key} CAMINHO ou guarde \"{key}\" em {MACHINE}")
    return path


def _what_is_here() -> dict[str, str]:
    """O que esta máquina tem do que os comandos usam, ou o que deixa de funcionar sem aquilo."""
    import shutil

    import numpy

    out = {"python": f"{sys.version.split()[0]}, numpy {numpy.__version__}", "pasta": HERE}
    for key, without in (("game", "record precisa de --game"), ("godot", "record precisa de --godot")):
        try:
            out[key] = _machine(key)
        except ValueError:
            out[key] = f"nao configurado: {without}, ou guarde \"{key}\" em {MACHINE}"
    out["ffmpeg"] = shutil.which("ffmpeg") or "nao achei: o video sai como PNG animado"
    return out


def _save(out_dir: str, name: str, data: dict[str, Any]) -> str:
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.abspath(os.path.join(out_dir, name))
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(data, handle, ensure_ascii=False, indent=1)
    return path


def _ready(args: argparse.Namespace) -> None:
    """Confere o arquivo de --out antes do trabalho: nunca por cima de uma entrada (no Windows, Giro.json e giro.json sao o mesmo
    arquivo), e com a pasta dele ja criada."""
    if os.path.isdir(args.out):
        raise ValueError(f"--out precisa ser um arquivo .json, e isto e uma pasta: {os.path.abspath(args.out)}")
    for key in ("file", "recipe", "gestures", "contract", "journal"):
        given = getattr(args, key, "")
        if given and os.path.exists(given) and os.path.exists(args.out) and os.path.samefile(given, args.out):
            raise ValueError(f"--out precisa de outro nome: {args.out} e o mesmo arquivo de {given}, que nao pode mudar")
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)


def _changed(args: argparse.Namespace) -> list[str]:
    """Os limites que esta execução trocou, por `--limit` ou pelo contrato."""
    from motion_lens_parts.throw.limits import changed_limits, resolve_limits

    contract = _contract(getattr(args, "contract", "")) or {}
    return changed_limits(resolve_limits({**contract.get("limites", {}), **_limits(getattr(args, "limit", []))}))


def _show(args: argparse.Namespace, data: dict[str, Any], text: str) -> None:
    changed = data.get("limits_changed")
    if changed:
        text = f"LIMITES TROCADOS NESTA EXECUCAO: {'; '.join(changed)}\n{text}"
    print(json.dumps(data, ensure_ascii=False) if args.json else text)


def _note(args: argparse.Namespace, text: str, numbers: dict[str, Any], files: list[str], inputs: Iterable[str] = ()) -> None:
    if args.journal:
        from motion_lens_parts.throw import journal

        journal.add(args.journal, journal.MEASURE, text, numbers, files, list(inputs), _changed(args))


def _frames_per_second(text: str) -> int:
    value = int(text) if text.isdigit() else 0
    if not 1 <= value <= 1000:
        raise argparse.ArgumentTypeError(f"precisa ser um numero inteiro de 1 a 1000, e veio {text}")
    return value


def _pack(tracks: dict[str, Any], out_dir: str, **extra: Any) -> tuple[dict[str, Any], str]:
    """Todas as imagens, o vídeo e a página; devolve o manifesto e o caminho da página."""
    from motion_lens_parts.throw.evidence import write_pack

    pack = write_pack(tracks, out_dir, **extra)
    return pack, os.path.abspath(os.path.join(out_dir, pack["page"]))


class _Help(argparse.HelpFormatter):
    """A ajuda diz sempre o valor que vale quando o argumento falta."""

    def _get_help_string(self, action: argparse.Action) -> str:
        text = action.help or ""
        known = isinstance(action.default, (int, float, str)) and not isinstance(action.default, bool) and action.default not in ("",
                                                                                                                                  0.0, argparse.SUPPRESS)
        return f"{text} (se faltar: %(default)s)" if known and action.option_strings else text


class _Given(argparse.Action):
    """Guarda o valor e que ele foi pedido, para avisar quando não serve para nada."""

    def __call__(self, parser, namespace, values, option_string=None) -> None:
        setattr(namespace, self.dest, values)
        setattr(namespace, f"{self.dest}_given", True)


class _Parser(argparse.ArgumentParser):
    """Uso errado sai com o código de erro da ferramenta: o 2 do argparse aqui quer dizer contrato violado."""

    def __init__(self, **kwargs: Any) -> None:
        super().__init__(**{"formatter_class": _Help, **kwargs})

    def error(self, message: str) -> None:
        self.print_usage(sys.stderr)
        self.exit(EXIT_ERROR, f"ERRO: {message}\n")


def _jobs() -> int:
    """Processos para varrer e buscar: deixa folga no computador, que costuma ter outras coisas abertas."""
    return max(1, min(6, (os.cpu_count() or 2) // 2))


def _exit_code(issues: list[Any], fail_on: str) -> int:
    from motion_lens_parts.models import CATEGORY_CONTRACT

    serious = [i for i in issues if SEVERITIES.index(i.severity) >= SEVERITIES.index(fail_on)]
    if any(i.category == CATEGORY_CONTRACT for i in serious):
        return EXIT_CONTRACT
    return EXIT_ALERTS if serious else EXIT_OK


def _broke_contract(kinds: Iterable[str]) -> bool:
    from motion_lens_parts.models import CATEGORY_CONTRACT
    from motion_lens_parts.throw.alerts import ALERTS

    return any(ALERTS[kind][0] == CATEGORY_CONTRACT for kind in kinds)


# ---------------------------------------------------------------------- medir

def _report_text(name: str, report, details: bool) -> list[str]:
    lines = [f"{name}: nota {report.score_text}, {len(report.alerts)} alerta(s), {len(report.notices)} aviso(s)"]
    missing = [f"{v['label']} ({v['reason']})" for v in report.coverage.values() if v["reason"] and v["reason"] != NO_CONTRACT]
    if missing:
        lines.append(f"  sem dados: {'; '.join(missing)}")
    lines += [f"  nota: {note}" for note in report.notes]
    for issue in report.issues:
        frame = issue.metadata["flight_frame"]
        place = f"voo+{frame}" if frame >= 1 else f"arraste{frame}" if frame else "ao soltar"
        lines.append(f"  {issue.severity:5s} {issue.kind} [{issue.bone}] {place}: {issue.detail}")
        if details:
            lines += [f"        {label}: {issue.metadata[key]}" for key, label in (("cause", "causa"), ("change", "mude")) if issue.metadata[key]]
    return lines


def cmd_analyze(args: argparse.Namespace) -> int:
    from motion_lens_parts.throw.analyze import analyze_set
    from motion_lens_parts.throw.result import _plain

    tracks = _tracks(args, args.file)
    result = analyze_set(tracks, _limits(args.limit), _contract(args.contract))
    reports = result["reports"]
    data = _plain({
        "schema": "arenamon.motion-lens-throw-set/1.1",
        "file": os.path.abspath(args.file),
        "tracks": {k: r.to_dict(limits=False) for k, r in reports.items()},
        "influence": result["influence"],
        "influence_status": result["influence_status"],
        "influence_reason": result["influence_reason"],
        "set_issues": [i.to_dict() for i in result["issues"]],
        "notes": result["notes"],
        "limits_changed": _changed(args),
        "limits": next(iter(reports.values())).to_dict()["limits"],
    })
    lines = [line for name, r in reports.items() for line in _report_text(name, r, args.details)]
    for issue in result["issues"]:
        lines.append(f"CONJUNTO {issue.severity:5s} {issue.kind} [{issue.bone}]: {issue.detail}")
    if not args.contract:
        lines.append("Contrato: nenhum carregado, entao nada foi cobrado alem dos limites (use --contract)")
    if result["influence_reason"]:
        lines.append(f"CONJUNTO sem dados: {result['influence_reason']}")
    files = []
    if args.out:
        files.append(_save(args.out, "analise.json", data))
        if args.evidence:
            files.append(_pack(tracks, args.out, reports=reports)[1])
        lines += [f"Gravado: {f}" for f in files]
    alerts = [i for r in reports.values() for i in r.alerts] + list(result["issues"])
    scores = [r.overall_score for r in reports.values() if r.overall_score is not None]
    _show(args, data, "\n".join(lines))
    _note(args, f"analyze {os.path.basename(args.file)}",
          {"gravacoes": len(reports), "alertas": len(alerts), "pior nota": round(min(scores), 1) if scores else "NAO_AVALIADO"}, files, [args.file])
    return _exit_code([i for r in reports.values() for i in r.issues] + list(result["issues"]), args.fail_on)


def cmd_compare(args: argparse.Namespace) -> int:
    from motion_lens_parts.throw import compare

    before, after = _tracks(args, args.before), _tracks(args, args.after)
    result = compare.compare_sets(before, after, _limits(args.limit), _contract(args.contract))
    data, text, files = {**compare.to_data(result), "limits_changed": _changed(args)}, compare.to_text(result), []
    if args.out:
        files.append(_save(args.out, "comparacao.json", data))
        if args.evidence:
            shared, reports = list(result["tracks"]), result["reports"]
            files.append(_pack({k: after[k] for k in shared}, args.out, reports=reports["after"],
                               before={k: before[k] for k in shared}, before_reports=reports["before"])[1])
        text += "".join(f"\nGravado: {f}" for f in files)
    _show(args, data, text)
    _note(args, f"compare {os.path.basename(args.before)} -> {os.path.basename(args.after)}", result["count"], files, [args.before, args.after])
    if _broke_contract(i.kind for r in result["reports"]["after"].values() for i in r.alerts):
        return EXIT_CONTRACT
    return EXIT_ALERTS if any(result["count"][state] for state in (compare.WORSE, compare.NEW, compare.UNSEEN)) else EXIT_OK


def cmd_evidence(args: argparse.Namespace) -> int:
    from motion_lens_parts.throw.analyze import analyze_track

    tracks = _tracks(args, args.file)
    before = _tracks(args, args.before) if args.before else {}
    if before and not before.keys() & tracks.keys():
        raise ValueError(f"Nenhuma gravacao com o mesmo nome. Antes: {', '.join(before)}. Depois: {', '.join(tracks)}")
    limits, contract = _limits(args.limit), _contract(args.contract)
    reports, old = ({k: analyze_track(t, limits, contract) for k, t in some.items()} for some in (tracks, before))
    pack, page = _pack(tracks, args.out, reports=reports, before=before, before_reports=old, title=args.title)
    alone = [f"ATENCAO: so {side}, sem comparacao: {', '.join(names)}" for side, names in (
        ("no depois", pack["without_before"]), ("no antes", [name for name in before if name not in tracks])) if names]
    _show(args, pack, "\n".join([f"Pagina: {page}", *alone, *(f"  {f['path']}: {f['shows']}" for f in pack["files"])]))
    _note(args, f"evidence {os.path.basename(args.file)}", {"imagens": len(pack["files"])}, [page], [f for f in (args.before, args.file) if f])
    return EXIT_OK


# ---------------------------------------------------------------------- gravar e refazer

def cmd_record(args: argparse.Namespace) -> int:
    from motion_lens_parts.throw.gestures import record_game

    gestures = _gestures(args)
    _ready(args)
    tracks = record_game(gestures, args.out, _machine("game", args.game), _machine("godot", args.godot), args.fps, args.seconds)
    forced = {k: t.meta.get("mira_do_jogo") for k, t in tracks.items() if t.meta.get("mira_forcada")}
    saved = next((t.meta["opcoes_do_criador"] for t in tracks.values() if t.meta.get("opcoes_do_criador")), {})
    data = {"file": os.path.abspath(args.out), "fps": args.fps, "tracks": list(tracks), "forced_aim": forced, "creator_options": saved}
    lines = [f"{len(tracks)} lancamentos do jogo a {args.fps} FPS em {data['file']}"]
    if forced:
        lines.append(f"ATENCAO: {len(forced)} com a mira forcada, um voo que o jogo nao faria com aquele gesto: "
                     + ", ".join(f"{k} ({f'daria no slot {s}' if s in (0, 1, 2) else 'voltaria a mao'})" for k, s in list(forced.items())[:10])
                     + (" ..." if len(forced) > 10 else ""))
    if saved:
        lines.append("ATENCAO: o criador salvou outras opcoes no jogo, e nao e isto que ele ve: "
                     + "; ".join(f"{k} salva {v['salva']}, gravada {v['gravada']}" for k, v in saved.items()))
    _show(args, data, "\n".join(lines))
    _note(args, f"record {args.gestures} a {args.fps} "
                f"FPS", {"gravacoes": len(tracks), **({"mira forcada": len(forced)} if forced else {})}, [args.out])
    return EXIT_OK


def _fit_text(report: dict[str, Any]) -> tuple[str, dict[str, str]]:
    """O pior erro de cada medida, em que gravação, e se coube na tolerância."""
    lines, worst = [f"Pior erro contra {len(report['tracks'])} gravacoes, durante o voo:"], {}
    for part, label, unit, scale, limit in (("px", "lugar na tela", "px", 1.0, "px"), ("deg", "rotacao", "graus", 1.0, "deg"),
                                            ("size", "tamanho", "%", 100.0, "shape"),
                                            ("shape", "esticao", "%", 100.0, "shape"), ("bend", "curvatura", "", 1.0, "bend")):
        name, row = max(report["tracks"].items(), key=lambda item: item[1][f"{part}_max"])
        value, most = row[f"{part}_max"] * scale, report["tolerance"][limit] * scale
        worst[label] = f"{value:.3g} {unit}".strip()
        # O ajuste cobra o esticão só no sentido do voo; a diferença da forma inteira é maior e não tem tolerância própria
        fits = "forma inteira; o ajuste so cobra o sentido do voo" if part == "shape" else \
            f"{'dentro' if value <= most * 1.001 else 'FORA'} da tolerancia de {most:.3g} {unit}".rstrip()
        lines.append(f"  {label}: {worst[label]} em {name}; {fits}")
    lines.append("A queda e o pouso comecam ate dois quadros depois da conta, porque o jogo so troca de fase no quadro seguinte: isso nao "
                 "e erro da receita.")
    lines += [f"ATENCAO: {note}" for note in report["notes"]]
    return "\n".join(lines), worst


def cmd_fit(args: argparse.Namespace) -> int:
    from motion_lens_parts.throw.recipe import fit
    from motion_lens_parts.throw.recipe_fit import GIRO_RULES
    from motion_lens_parts.throw.result import _plain

    tracks, land = _tracks(args, args.file), GIRO_RULES["pouso"]
    _ready(args)
    rules = {**GIRO_RULES, "voo_s": args.flight_s or GIRO_RULES["voo_s"], "pouso": {**land, "queda_s": args.fall_s or land["queda_s"]}}
    recipe, report = fit(tracks, args.name, rules=rules)
    recipe.save(args.out)
    text, worst = _fit_text(report)
    _show(args, _plain({"file": os.path.abspath(args.out), "report": report}), f"Receita em {os.path.abspath(args.out)}\n{text}")
    _note(args, f"fit {os.path.basename(args.file)}", worst, [args.out], [args.file])
    return EXIT_OK


def cmd_play(args: argparse.Namespace) -> int:
    from motion_lens_parts.throw.recipe import Recipe
    from motion_lens_parts.throw.sweep import throws_from_recipe
    from motion_lens_parts.throw.track import save_tracks

    recipe, gestures = Recipe.load(args.recipe), _gestures(args)
    _ready(args)
    tracks = throws_from_recipe(recipe, gestures, args.fps)
    save_tracks(args.out, tracks)
    data = {"file": os.path.abspath(args.out), "fps": args.fps, "tracks": list(tracks)}
    _show(args, data, f"{len(tracks)} lancamentos da receita em {data['file']}: use em analyze, compare e evidence como uma gravacao do jogo")
    _note(args, f"play {os.path.basename(args.recipe)}", {"gravacoes": len(tracks)}, [args.out], [args.recipe])
    return EXIT_OK


def cmd_sweep(args: argparse.Namespace) -> int:
    from motion_lens_parts.throw import sweep
    from motion_lens_parts.throw.analyze import analyze_track

    if args.recording and getattr(args, "gestures_given", False):
        raise ValueError("--gestures so vale com --recipe: com --recording os gestos sao os que estao gravados (filtre com --only e --slot)")
    if args.recipe:
        from motion_lens_parts.throw.recipe import Recipe

        tracks = sweep.throws_from_recipe(Recipe.load(args.recipe), _gestures(args))
    else:
        tracks = _tracks(args, args.recording)
    limits, contract = _limits(args.limit), _contract(args.contract)
    data = {**sweep.sweep(tracks, limits, contract, keep=max(15, args.show), jobs=_jobs()), "limits_changed": _changed(args)}
    text, files = sweep.to_text(data, args.show), []
    if args.out:
        files.append(_save(args.out, "varredura.json", data))
        if args.evidence:
            # As imagens são dos piores: os que valem a pena olhar
            worst = [r["name"] for r in data["worst"] if r["worst"]][: args.show]
            if worst:
                reports = {k: analyze_track(tracks[k], limits, contract) for k in worst}
                files.append(_pack({k: tracks[k] for k in worst}, args.out, reports=reports)[1])
        text += "".join(f"\nGravado: {f}" for f in files)
    # A lista inteira, lançamento por lançamento, só vai para o arquivo
    _show(args, {k: v for k, v in data.items() if k != "rows"}, text)
    _note(args, f"sweep {os.path.basename(args.recipe or args.recording)}",
          {"lancamentos": data["throws"], "com alerta": data["with_alerts"],
           "limites do criador": len(data["exceptions"])}, files, [args.recipe or args.recording])
    if _broke_contract(data["kinds"]):
        return EXIT_CONTRACT
    return EXIT_ALERTS if data["with_alerts"] else EXIT_OK


def cmd_search(args: argparse.Namespace) -> int:
    from motion_lens_parts.throw import search
    from motion_lens_parts.throw.gestures import standard_gestures
    from motion_lens_parts.throw.recipe import Recipe

    recipe, gestures = Recipe.load(args.recipe), _gestures(args)
    _ready(args)
    _result, report = search.search(
        recipe, gestures, _limits(args.limit), _contract(args.contract),
        only=args.knob, reach=args.reach, seconds=args.seconds, say=None if args.json else lambda text: print(text, file=sys.stderr), jobs=_jobs(),
        unseen=[g for g in standard_gestures("completo") if g.slot < len(recipe.data["slots"])], keep=lambda found: found.save(args.out),
    )
    for side in ("before", "after"):
        del report[side]["rows"]
    _show(args, {"file": os.path.abspath(args.out), **report, "limits_changed": _changed(args)}, f"{search.to_text(report)}\nCandidata: "
                                                                                                 f"{os.path.abspath(args.out)}")
    _note(args, f"search {os.path.basename(args.recipe)}", {"antes": report["before"]["with_alerts"],
                                                            "depois": report["after"]["with_alerts"]}, [args.out], [args.recipe])
    if _broke_contract(report["after"]["kinds"]):
        return EXIT_CONTRACT
    return EXIT_ALERTS if report["after"]["with_alerts"] else EXIT_OK


def cmd_video(args: argparse.Namespace) -> int:
    from motion_lens_parts.video.clip import open_clip
    from motion_lens_parts.video.page import write_page
    from motion_lens_parts.video.rhythm import read_rhythm
    from motion_lens_parts.video.summary import compare, compare_text, to_data, to_text

    clips = [open_clip(args.file, args.start, args.end)]
    if args.mine:
        clips.append(open_clip(args.mine))
    elif args.mine_area:
        raise ValueError("--with-area precisa de --with VIDEO")
    read = [to_data(clip, read_rhythm(clip, _area(text, clip))) for clip, text in zip(clips, (args.area, args.mine_area))]
    found = compare(*read) if args.mine else None
    text, files = "\n\n".join([to_text(data) for data in read] + ([compare_text(found)] if found else [])), []
    data = {**read[0], **({"with": read[1], "compare": found} if found else {})}
    if args.out:
        files = [_save(args.out, "video.json", data), write_page(list(zip(clips, read)), args.out, found)]
        text += "".join(f"\nGravado: {f}" for f in files)
    main = max(read[0]["shots"], key=lambda shot: len(shot["drawings"]))
    _show(args, data, text)
    _note(args, f"video {os.path.basename(args.file)}", {"desenhos": len(main["drawings"]), "ciclo": main["cycle"]["drawings"] if main["cycle"] else 0}, files,
          [path for path in (args.file, args.mine) if path])
    return EXIT_OK


def _area(text: str, clip: Any) -> tuple[int, int, int, int] | None:
    if not text:
        return None
    try:
        x, y, w, h = (int(v) for v in text.split(","))
    except ValueError:
        raise ValueError(f"A area e X,Y,LARGURA,ALTURA em pixels do video, e veio \"{text}\"") from None
    if min(x, y) < 0 or min(w, h) < 16 or x + w > clip.width or y + h > clip.height:
        raise ValueError(f"A area {text} nao cabe no video, que tem {clip.width}x{clip.height}; o menor lado e 16")
    return x, y, w, h


# ---------------------------------------------------------------------- a própria ferramenta

def cmd_selftest(args: argparse.Namespace) -> int:
    from motion_lens_parts.throw import selftest

    data = {**selftest.run(not args.full, _limits(args.limit), jobs=_jobs()), "limits_changed": _changed(args)}
    _show(args, data, selftest.to_text(data))
    return EXIT_OK if data["trustworthy"] else EXIT_ALERTS


def cmd_journal(args: argparse.Namespace) -> int:
    from motion_lens_parts.throw import journal

    if args.action == "show":
        if not os.path.isfile(args.file):
            raise ValueError(f"Nao existe: {os.path.abspath(args.file)}. Um diario novo nasce no primeiro registro (journal change, ou "
                             f"--journal em outro comando)")
        _show(args, {"entries": journal.read(args.file)}, journal.summary(args.file, args.last))
        return EXIT_OK
    kind = {"change": journal.CHANGE, "verdict": journal.VERDICT, "measure": journal.MEASURE}[args.action]
    entry = journal.add(args.file, kind, args.text, files=args.attach)
    _show(args, entry, f"#{entry['n']} [{entry['tipo']}] anotado em {args.file}")
    return EXIT_OK


def cmd_describe(args: argparse.Namespace) -> int:
    from motion_lens_parts.throw.describe import describe, to_text

    data = describe(build_parser(), EXIT_CODES, _what_is_here())
    _show(args, data, to_text(data))
    return EXIT_OK


def cmd_guide(args: argparse.Namespace) -> int:
    path = os.path.join(HERE, "docs", "GUIA_IA.md")
    with open(path, "r", encoding="utf-8") as handle:
        text = handle.read()
    _show(args, {"path": path, "text": text}, text)
    return EXIT_OK


# ---------------------------------------------------------------------- argumentos

def build_parser() -> argparse.ArgumentParser:
    def shared(*groups: str) -> list[argparse.ArgumentParser]:
        """Grupos de argumentos que se repetem entre os comandos."""
        p = argparse.ArgumentParser(add_help=False)
        p.add_argument("--json", action="store_true", help="Escreve so o JSON na saida padrao")
        if "log" in groups:
            p.add_argument("--journal", default="", metavar="DIARIO.jsonl", help="Anota o resultado no diario")
        if "only" in groups:
            p.add_argument("--only", default="", metavar="TEXTO", help="So os lancamentos com este texto no nome")
            p.add_argument("--slot", type=int, choices=(0, 1, 2), help="So os deste slot: 0 esquerda, 1 meio, 2 direita")
        if "limit" in groups:
            p.add_argument("--limit", action="append", default=[], metavar="NOME=VALOR",
                           help="Troca um limite nesta execucao; o relatorio mostra que ele mudou")
        if "contract" in groups:
            p.add_argument("--contract", default="", metavar="JSON", help="Contrato de arremesso; veja docs/CONTRATO_ARREMESSO.md")
        if "out" in groups:
            p.add_argument("--out", default="", metavar="PASTA", help="Onde gravar o JSON e as imagens")
            p.add_argument("--evidence", action="store_true", help="Com --out, gera tambem folhas, graficos, video e pagina")
        if "gestures" in groups:
            p.add_argument("--gestures", default="rapido", metavar="LISTA", action=_Given,
                           help="padrao (9 gestos), rapido (75), completo (503) ou o arquivo de uma lista")
        return [p]

    parser = _Parser(prog="ml.py", description="Motion Lens para IA: arremessos medidos do gesto ao pouso")
    sub = parser.add_subparsers(dest="command", required=True)

    def command(name: str, func, groups: tuple[str, ...], text: str) -> argparse.ArgumentParser:
        p = sub.add_parser(name, parents=shared(*groups), help=text, description=text)
        p.set_defaults(func=func)
        return p

    command("describe", cmd_describe, (), "Autodescricao: comandos, pilares, alertas, limites e formatos")
    command("guide", cmd_guide, (), "Guia de trabalho para a IA")

    p = command("record", cmd_record, ("log", "only", "gestures"), "Joga os gestos no jogo de verdade, sem janela, e grava o arraste e o voo")
    p.add_argument("--out", required=True, metavar="JSON", help="Gravacao a criar")
    p.add_argument("--fps", type=_frames_per_second, default=60, help="Quadros por segundo do jogo")
    p.add_argument("--game", default="", metavar="PASTA", help="Projeto Godot do jogo, que so e lido; sem isto vale o desta maquina")
    p.add_argument("--godot", default="", metavar="EXE", help="Executavel do Godot; sem isto vale o desta maquina")
    p.add_argument("--seconds", type=float, default=600.0, help="Tempo maximo, em segundos; depois disso o Godot e encerrado")

    p = command("analyze", cmd_analyze, ("log", "only", "limit", "contract", "out"), "Mede uma gravacao: nota, alertas, causa e o que mudar")
    p.add_argument("file", help="Gravacao: motion-lens.gesto v2 ou o formato antigo do Magispelll")
    p.add_argument("--details", action="store_true", help="No texto, mostra a causa e o que mudar em cada alerta")
    p.add_argument("--fail-on", default="BAIXO", choices=SEVERITIES, help="Gravidade a partir da qual o codigo de saida e 1; contrato "
                                                                          "violado nessa gravidade e 2")

    p = command("compare", cmd_compare, ("log", "only", "limit", "contract", "out"), "Antes e depois: o que resolveu, piorou ou apareceu")
    p.add_argument("before", help="Gravacao de antes")
    p.add_argument("after", help="Gravacao de depois, com as mesmas trilhas")

    p = command("evidence", cmd_evidence, ("log", "only", "limit", "contract"), "Folhas, rota, graficos, video e pagina para olhar o movimento")
    p.add_argument("file", help="Gravacao a mostrar")
    p.add_argument("--before", default="", metavar="JSON", help="Gravacao de antes, para comparar lado a lado")
    p.add_argument("--out", required=True, metavar="PASTA", help="Pasta de saida")
    p.add_argument("--title", default="", help="Titulo da pagina")

    p = command("fit", cmd_fit, ("log", "only"), "Tira a receita (curvas editaveis) de gravacoes do jogo e diz o erro de cada uma")
    p.add_argument("file", help="Gravacao com o mesmo lancamento em varias forcas e slots")
    p.add_argument("--out", required=True, metavar="JSON", help="Receita a criar")
    p.add_argument("--name", default="Giro", help="Nome do lancamento")
    p.add_argument("--flight-s", type=float, default=0.0, metavar="S", help="Duracao do voo no jogo, sem a queda; sem isto vale a do Giro (0.3467 s)")
    p.add_argument("--fall-s", type=float, default=0.0, metavar="S", help="Duracao da queda, do fim do voo ao contato; sem isto vale a do Giro (0.0423 s)")

    p = command("play", cmd_play, ("log", "only", "gestures"), "Lanca a receita com uma lista de gestos e grava como se fosse o jogo (o do dia da receita; o de hoje so com record)")
    p.add_argument("--recipe", required=True, metavar="JSON")
    p.add_argument("--out", required=True, metavar="JSON", help="Gravacao a criar")
    p.add_argument("--fps", type=_frames_per_second, default=60, help="Quadros por segundo")

    p = command("sweep", cmd_sweep, ("log", "only", "limit", "contract", "out", "gestures"), "Muitos gestos de uma vez, com o pior caso primeiro")
    source = p.add_mutually_exclusive_group(required=True)
    source.add_argument("--recipe", default="", metavar="JSON", help="Lanca a receita com os gestos de --gestures, sem abrir o jogo")
    source.add_argument("--recording", default="", metavar="JSON", help="Usa os lancamentos que ja foram gravados do jogo")
    p.add_argument("--show", type=int, default=10, help="Quantos dos piores mostrar")

    p = command("search", cmd_search, ("log", "only", "limit", "contract", "gestures"), "Procura ajustes pequenos na receita que diminuem "
                                                                                        "os alertas; o original nao muda")
    p.add_argument("--recipe", required=True, metavar="JSON")
    p.add_argument("--out", required=True, metavar="JSON", help="Receita candidata a criar")
    p.add_argument("--knob", action="append", default=[], metavar="TEXTO", help="So mexe nas curvas com este texto no nome, ex.: slots.1 ou desvio_x")
    p.add_argument("--reach", type=float, default=0.30, help="Quanto cada curva pode mudar, no maximo: de 0.02 a 0.90 (0.30 = 30 por cento)")
    p.add_argument("--seconds", type=float, default=300.0, help="Tempo maximo da busca, em segundos; a conferencia no fim leva mais um pouco")

    p = command("video", cmd_video, ("log",), "Le o ritmo de um video: desenhos, exposicao, ciclo, rasgos, borroes e pausas; com --with, compara dois")
    p.add_argument("file", help="Video de referencia, em qualquer formato que o ffmpeg abra")
    p.add_argument("--from", dest="start", type=float, default=0.0, metavar="S", help="Onde comecar, em segundos")
    p.add_argument("--to", dest="end", type=float, metavar="S", help="Onde parar; sem isto vai ate o fim. Ate 60 s de cada vez")
    p.add_argument("--area", default="", metavar="X,Y,L,A", help="Parte da imagem a medir, em pixels; sem isto, a que mais se mexe em cada tomada")
    p.add_argument("--with", dest="mine", default="", metavar="VIDEO", help="O seu video, para comparar com a referencia")
    p.add_argument("--with-area", dest="mine_area", default="", metavar="X,Y,L,A", help="Parte a medir no video de --with")
    p.add_argument("--out", default="", metavar="PASTA", help="Grava o JSON e a pagina, com o video e cada desenho")

    p = command("selftest", cmd_selftest, ("limit",), "Da para confiar na ferramenta agora? Menor defeito visivel por canal e alarmes falsos")
    p.add_argument("--full", action="store_true", help="Mais gestos e mais precisao, alguns minutos")

    p = command("journal", cmd_journal, (), "Diario: medidas, mudancas e o veredito do criador, ao pe da letra")
    p.add_argument("action", choices=("show", "change", "verdict", "measure"))
    p.add_argument("file", help="Arquivo .jsonl do diario")
    p.add_argument("text", nargs="?", default="", help="Texto do registro; em verdict, as palavras do criador ao pe da letra")
    p.add_argument("--attach", action="append", default=[], metavar="ARQUIVO", help="Arquivo ligado ao registro")
    p.add_argument("--last", type=int, default=8, help="Quantos registros mostrar")
    return parser


def main(argv: list[str] | None = None) -> int:
    from subprocess import TimeoutExpired

    args = build_parser().parse_args(argv)
    try:
        if getattr(args, "evidence", False) and not args.out:
            raise ValueError("--evidence precisa de --out PASTA, para saber onde gravar as imagens")
        return args.func(args)
    except TimeoutExpired as error:
        print(f"ERRO: passou de {error.timeout:.0f} s e foi encerrado: {error.cmd[0]}", file=sys.stderr)
    except (OSError, ValueError, KeyError, RuntimeError) as error:
        print(f"ERRO: {error.args[0] if isinstance(error, KeyError) and error.args else error}", file=sys.stderr)
    except MemoryError as error:
        print(f"ERRO: faltou memoria. {error}", file=sys.stderr)
    except Exception as error:                         # defeito da ferramenta: sem isto o Python sairia com 1, "ha alertas"
        traceback.print_exc()
        print(f"ERRO da ferramenta: {type(error).__name__}: {error}", file=sys.stderr)
    return EXIT_ERROR


if __name__ == "__main__":
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8")
    sys.exit(main())
