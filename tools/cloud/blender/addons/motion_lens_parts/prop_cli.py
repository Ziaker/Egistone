"""Comandos para uma IA usar o Motion Lens sozinha com objetos lançados: tudo entra e sai por arquivo.

describe        diz o que a ferramenta mede, com quais limites e quais comandos existem
self-test       planta defeitos conhecidos e mostra o menor que o medidor enxerga
prop-audit      analisa gravações JSON, um objeto ou um osso do .blend
prop-compare    compara duas gravações com os mesmos nomes, medida por medida
import-gesture  monta a gravação em uma cena do Blender
evidence        folha de quadros, caminhos, curvas e vídeo
"""
from __future__ import annotations

import hashlib
import json
import os
import time
from typing import Any

import bpy

from .contract import load_contract
from .models import CATEGORY_LABELS, CATEGORY_SCREEN, NOT_EVALUATED, SEVERITY_INFO, score_text
from .prop_analysis import (
    CONTRACT_CHECKS, CONTRACT_KEYS, DEFECTS, PROP_PROFILE, analyze_track, analyze_tracks, build_prop_report, jsonable, limits_table,
)
from .prop_bridge import DEFECT_OF, LIMIT_NAMES, THROW_CONTRACT_KEYS
from .prop_limits import PROP_LIMITS
from .scoring import PROP_CATEGORIES
from .throw.alerts import ALERTS
from .trajectory import REFERENCE_FPS, apply_contract, load_gesture_tracks
from .version import VERSION_TEXT


COMMANDS = ("describe", "self-test", "prop-audit", "prop-compare", "import-gesture", "evidence")
RULER = "throw/1"          # quem dá a nota: muda quando a mesma gravação passa a ter outra nota
EXIT_OK, EXIT_SCORE, EXIT_CONTRACT, EXIT_ERROR = 0, 1, 2, 3
# Defeito -> pilares que precisam de dados para ele ser visto. O rumo, a velocidade e o lado do gesto só pesam pelo que se vê na tela
PILLARS_OF = {number: {ALERTS[kind][0] for kind, n in DEFECT_OF.items() if n == number} | ({CATEGORY_SCREEN} if number in (1, 2, 5) else set())
              for number in DEFECTS}


def add_parsers(sub) -> None:
    sub.add_parser("describe", help="Lista comandos, pilares, limites e formatos em JSON").add_argument("--out", default="")
    p = sub.add_parser("self-test", help="Planta defeitos conhecidos e mede o menor que o medidor enxerga")
    p.add_argument("--contract", default="")
    p.add_argument("--rate", type=float, default=REFERENCE_FPS, help="Quadros por segundo da gravacao simulada")
    p.add_argument("--out", default="")

    p = sub.add_parser("prop-audit", help="Analisa objeto lancado: gravacao JSON, objeto ou osso")
    p.add_argument("--json", default="", help="Gravacao: {nome: [quadros]} ou motion-lens.gesto")
    p.add_argument("--take", action="append", default=[], help="So esta gravacao (pode repetir)")
    p.add_argument("--object", default="", help="Objeto do .blend")
    p.add_argument("--bone", default="", help="Osso de nome livre, junto com --object")
    p.add_argument("--contract", default="", help="Caminho ou JSON inline; aceita limits, phases, final_pose...")
    p.add_argument("--min-score", type=float, default=None)
    p.add_argument("--max-defects", type=int, default=None, help="Falha se mais defeitos (1 a 6) que isto aparecerem")
    p.add_argument("--journal", default="", help="Arquivo .jsonl que guarda cada rodada e a diferenca para a anterior")
    p.add_argument("--note", default="", help="O que mudou nesta rodada, para o diario")
    p.add_argument("--out", default="", help="Arquivo JSON com todas as medidas")

    p = sub.add_parser("prop-compare", help="Tabela antes e depois de duas gravacoes")
    p.add_argument("--before", required=True)
    p.add_argument("--after", required=True)
    p.add_argument("--contract", default="")
    p.add_argument("--out", default="")

    p = sub.add_parser("import-gesture", help="Monta a gravacao em uma cena nova")
    p.add_argument("file", nargs="?", default="", help="Gravacao: uma cena por lancamento, com o que a cena precisa para ser medida de volta")
    p.add_argument("--only", default="", help="Com o arquivo solto: so as trilhas com este trecho no nome")
    p.add_argument("--json", default="", help="Gravacao: uma cena so, com todas as cartas soltas no mesmo quadro")
    p.add_argument("--take", action="append", default=[], help="Com --json: so esta gravacao (pode repetir)")
    p.add_argument("--save-blend", default="", help="Arquivo .blend a gravar (com o arquivo solto, obrigatorio)")

    p = sub.add_parser("evidence", help="Gera folha, caminhos, curvas e video")
    p.add_argument("--json", default="")
    p.add_argument("--object", default="")
    p.add_argument("--bone", default="")
    p.add_argument("--title", default="Gravação")
    p.add_argument("--compare", default="", help="Segunda gravacao, mostrada junto")
    p.add_argument("--compare-title", default="Comparação")
    p.add_argument("--front", default="", help="Imagem da frente da carta")
    p.add_argument("--back", default="", help="Imagem do verso")
    p.add_argument("--group", default="", help="So as gravacoes terminadas em _GRUPO (o slot)")
    p.add_argument("--what", default="folha,caminho,curvas,video")
    p.add_argument("--contract", default="")
    p.add_argument("--out", required=True)


def describe(everything: dict[str, str] | None = None) -> dict[str, Any]:
    """`everything`: todos os comandos do cli.py e o que cada um faz."""
    return {
        "schema": "arenamon.motion-lens-describe/1.1", "version": VERSION_TEXT, "profile": PROP_PROFILE,
        "comandos": {name: line.strip() for name, line in
                     (row.split(None, 1) for row in (__doc__ or "").splitlines() if row.split(" ")[0] in COMMANDS)},
        "outros_comandos": {name: text for name, text in (everything or {}).items() if name not in COMMANDS},
        "saida": {"0": "ok", "1": "nota ou defeitos fora do pedido", "2": "contrato violado", "3": "erro de uso ou de dados"},
        "pilares": {key: CATEGORY_LABELS[key] for key in PROP_CATEGORIES},
        "sem_dados": f"nota null e status {NOT_EVALUATED}; o pilar sai da media",
        "defeitos": {str(k): v for k, v in DEFECTS.items()},
        "limites": {key: {"valor": v[0], "unidade": v[1], "origem": v[2], "descricao": v[3]} for key, v in PROP_LIMITS.items()},
        "quem_da_a_nota": "um julgamento so, o de throw/, o mesmo de ml.py analyze e do painel; 'limites' vale para as medidas "
                          "(handoff, flight...) e 'limites_da_nota' para a nota, os alertas e os defeitos",
        "limites_da_nota": limits_table(),
        "limite_igual_na_nota": {key: name for key, (name, _factor) in LIMIT_NAMES.items()},
        "contrato": {"chaves": list(CONTRACT_KEYS), "chaves_do_arremesso": list(THROW_CONTRACT_KEYS), "tempo": "segundos desde o instante de soltar",
                     "release": "quadro do .blend, ou linha da gravacao contando de 0",
                     "da_nota_ao_pilar": list(CONTRACT_CHECKS),
                     "exemplo": {"limits": {"screen_step": 0.8}, "duration": {"min": 0.3, "max": 0.4},
                                 "declared": [{"t": [0.05, 0.2], "canais": ["esticao"], "motivo": "smear"}]}},
        "gravacao": {"formato": "{nome: [quadro, ...]}, ou o do gravador: {formato: motion-lens.gesto, trilhas: {nome: {quadros: [...]}}}",
                     "obrigatorio": ["t", "pos", "base"],
                     "opcional": ["fase", "dedo", "px", "corpo", "bend", "rastro_px"],
                     "eixos": "Godot, Y para cima; base = eixo X, eixo Y, eixo Z"},
        "julgamento": "a ferramenta mede; quem julga o visual e o criador",
    }


def _save(payload: Any, path: str) -> None:
    if path:
        path = os.path.abspath(path)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as handle:
            json.dump(jsonable(payload), handle, ensure_ascii=False, indent=1)


def _tracks(path: str, takes: list[str] | tuple[str, ...] = (), contract: dict[str, Any] | None = None) -> dict[str, Any]:
    tracks = {name: apply_contract(track, contract) for name, track in load_gesture_tracks(path).items()}
    missing = [name for name in takes if name not in tracks]
    if missing:
        raise ValueError(f"Gravacao inexistente: {', '.join(missing)}. Ha: {', '.join(tracks)}")
    return {name: tracks[name] for name in takes} if takes else tracks


def _object_track(args, contract):
    from .prop_source import resolve_target, sample_track

    obj, bone, how = resolve_target(bpy.context, args.object, args.bone or None)
    track = sample_track(bpy.context, obj, bone, how, contract)
    return {track.name if bone is None else f"{track.name}:{bone}": track}


def _color(args, tracks) -> dict[str, Any]:
    """O shader animado do alvo entra na nota como no painel, com a mesma opção da cena que liga essa análise."""
    if not args.object or not getattr(bpy.context.scene, "motion_lens_analyze_color", True):
        return {}
    from .color_analysis import analyze_color_animation
    from .prop_source import resolve_target

    obj, bone, _how = resolve_target(bpy.context, args.object, args.bone or None)
    (name, track), = tracks.items()
    first = int(round(track.first_frame))
    frames = list(range(first, first + int(round(track.duration * track.frame_rate)) + 1)) if bone else None
    data = analyze_color_animation(context=bpy.context, target_obj=obj, frames=frames, force_analyze=False)
    return {name: (list(data.get("_issue_objects", ())), len(data["frames"]))} if data.get("has_animated_color") else {}


def _load(args, contract) -> dict[str, Any]:
    if bool(args.json) == bool(args.object):
        raise ValueError("Informe --json ou --object (um dos dois)")
    if args.bone and not args.object:
        raise ValueError("--bone precisa de --object")
    return _tracks(args.json, getattr(args, "take", ()), contract) if args.json else _object_track(args, contract)


def summary_of(result: dict[str, Any]) -> dict[str, Any]:
    """As medidas que resumem uma trilha, no formato usado pela comparação e pelo diário."""
    hand, flight, screen = result["handoff"], result["flight"], result["screen"]
    shape = hand.get("mudanca_por_quadro") or {}
    return {
        "nota": result["overall_score"],
        "pilares": {key: item.score for key, item in result["category_scores"].items()},
        "defeitos": sorted({i.metadata["defeito"] for i in result["all_issues"] if i.metadata.get("defeito")}),
        "alertas": sum(1 for i in result["all_issues"] if i.severity != SEVERITY_INFO),
        "avisos": sum(1 for i in result["all_issues"] if i.severity == SEVERITY_INFO),
        "mudanca_direcao_graus": hand.get("mudanca_direcao_graus"), "razao_velocidade": hand.get("razao_velocidade"),
        "saida_do_repouso": hand.get("saida_do_repouso"), "pico_px_s": hand.get("pico_voo"),
        "salto_giro_graus_s": hand.get("salto_giro_graus_s"), "giro_ao_contrario_graus": hand.get("giro_ao_contrario_graus"),
        "escala_por_quadro": shape.get("escala"), "esticao_por_quadro": shape.get("esticao"), "curvatura_por_quadro": shape.get("curvatura"),
        "passo_maximo_px": screen.get("passo_maximo_px"), "passo_maximo_larguras": screen.get("passo_maximo_larguras"),
        "pico_sobre_media": flight.get("pico_sobre_media"), "duracao_voo_s": flight.get("duracao_voo_s"),
    }


def _changed(was: dict[str, Any], now: dict[str, Any]) -> dict[str, list[int]]:
    """Os defeitos que mudaram entre dois resumos. O que só existe de um lado porque o outro não tinha dados não é novo nem resolvido."""
    def unseen(side) -> set[int]:
        return {number for number, pillars in PILLARS_OF.items() if any(side["pilares"].get(key) is None for key in pillars)}

    gone, fresh = set(was["defeitos"]) - set(now["defeitos"]), set(now["defeitos"]) - set(was["defeitos"])
    blind = gone & unseen(now) | fresh & unseen(was)
    return {"defeitos_novos": sorted(fresh - blind), "defeitos_resolvidos": sorted(gone - blind), "defeitos_nao_medidos": sorted(blind)}


def _journal(path: str, note: str, source: str, takes: dict[str, Any]) -> dict[str, Any]:
    path = os.path.abspath(path)
    previous, glue = None, ""
    if os.path.isfile(path):
        with open(path, "r", encoding="utf-8") as handle:
            text = handle.read()
        lines = [line for line in text.split("\n") if line.strip()]
        glue = "" if not text or text.endswith("\n") else "\n"        # diário editado à mão, sem a última quebra: a rodada nova não cola na velha
        previous = json.loads(lines[-1]) if lines else None
    entry: dict[str, Any] = {"rodada": (previous or {}).get("rodada", 0) + 1, "quando": time.strftime("%Y-%m-%dT%H:%M:%S"),
                             "versao": VERSION_TEXT, "regua": RULER, "nota_do_autor": note, "fonte": source,
                             "takes": {name: summary_of(item) for name, item in takes.items()}}
    entry["impressao"] = hashlib.sha256(json.dumps(entry["takes"], sort_keys=True).encode()).hexdigest()[:12]
    if previous:
        delta = {}
        same_ruler = previous.get("regua") == RULER
        for name, item in entry["takes"].items() if same_ruler else ():
            old = previous["takes"].get(name)
            if old is None:
                continue
            both = item["nota"] is not None and old["nota"] is not None
            delta[name] = {"nota": round(item["nota"] - old["nota"], 2) if both else None, **_changed(old, item)}
        if same_ruler:
            entry["mudou_desde_a_anterior"] = delta
            entry["igual_a_anterior"] = entry["impressao"] == previous.get("impressao")
        else:
            entry["aviso"] = "a rodada anterior foi medida com outra regua: as duas notas nao se comparam"
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "a", encoding="utf-8") as handle:
        handle.write(glue + json.dumps(entry, ensure_ascii=False) + "\n")
    return entry


def _together(result: dict[str, Any]) -> list[str]:
    """O que só aparece comparando os gestos entre si, no texto do prop-audit."""
    lines = [f"  [{i.severity}] {i.detail}\n      causa provavel: {i.metadata['causa']} | receita: {i.metadata['receita']}" for i in result["set_issues"]]
    lines += [f"  {text}" for text in result["influence"]["da_nota"].get("leitura", ())]
    return ["CONJUNTO (a forca e o lado do gesto mandam no voo?)\n" + "\n".join(lines)] if lines else []


def _audit(args) -> tuple[int, dict[str, Any]]:
    contract = load_contract(None, args.contract) if args.contract else {}
    tracks = _load(args, contract)
    result = analyze_tracks(tracks, contract, _color(args, tracks))
    failures = []
    broken = [f"{name}: {text}" for name, item in result["takes"].items() for text in item["contract"]["violations"]]
    for name, item in result["takes"].items():
        if args.min_score is not None and (item["overall_score"] is None or item["overall_score"] < args.min_score):
            failures.append(f"{name}: nota {score_text(item['overall_score'], 1)} abaixo de {args.min_score:.1f}")
    found = [d["defeito"] for d in result["defects"] if d["ocorrencias"]]
    if args.max_defects is not None and len(found) > args.max_defects:
        failures.append(f"{len(found)} defeitos encontrados ({', '.join(map(str, found))}); o maximo pedido e {args.max_defects}")
    payload = {**result, "resumo": {name: summary_of(item) for name, item in result["takes"].items()},
               "passed": not broken and not failures, "contract_violations": broken, "regressions": failures,
               "texto": "\n\n".join([build_prop_report(result["takes"][name]) for name in result["worst_first"]] + _together(result))}
    if args.journal:
        payload["diario"] = _journal(args.journal, args.note, args.json or args.object, result["takes"])
    _save(payload, args.out)
    return (EXIT_CONTRACT if broken else EXIT_SCORE if failures else EXIT_OK), payload


def compare_sets(before: dict[str, Any], after: dict[str, Any], contract: dict[str, Any] | None = None) -> dict[str, Any]:
    shared = [name for name in before if name in after]
    if not shared:
        raise ValueError("As duas gravacoes nao tem nenhum nome em comum")
    rows = {}
    for name in shared:
        a, b = (summary_of(analyze_track(group[name], contract)) for group in (before, after))
        rows[name] = {"antes": a, "depois": b, **_changed(a, b)}
    return {"schema": "arenamon.motion-lens-prop-compare/1.1", "takes": rows,
            "so_antes": [n for n in before if n not in after], "so_depois": [n for n in after if n not in before]}


def run(args, everything: dict[str, str] | None = None) -> tuple[int, dict[str, Any]]:
    try:
        if args.command == "describe":
            payload: dict[str, Any] = describe(everything)
            _save(payload, args.out)
            return EXIT_OK, {"passed": True, **payload}
        if args.command == "prop-audit":
            return _audit(args)
        contract = load_contract(None, args.contract) if getattr(args, "contract", "") else {}
        if args.command == "self-test":
            from .prop_selftest import run_self_test

            if not args.rate > 0.0:
                raise ValueError(f"--rate e a taxa de quadros da gravacao simulada e precisa ser maior que zero; veio {args.rate:g}")
            payload = run_self_test(contract, args.rate)
            _save(payload, args.out)
            return (EXIT_OK if payload["passed"] else EXIT_SCORE), payload
        if args.command == "prop-compare":
            payload = {"passed": True, **compare_sets(_tracks(args.before, (), contract), _tracks(args.after, (), contract), contract)}
            _save(payload, args.out)
            return EXIT_OK, payload
        if args.command == "import-gesture":
            if not args.json:
                raise ValueError("Informe a gravacao: import-gesture ARQUIVO --save-blend S.blend, ou import-gesture --json ARQUIVO")
            if args.only:
                raise ValueError("--only vale com o arquivo solto; com --json, use --take NOME")
            from .gesture_import import import_gesture

            info = import_gesture(bpy.context, _tracks(args.json, args.take))
            if args.save_blend:
                info["blend"] = os.path.abspath(args.save_blend if args.save_blend.lower().endswith(".blend") else args.save_blend + ".blend")
                bpy.context.window.scene = bpy.data.scenes[info["scene"]]
                os.makedirs(os.path.dirname(info["blend"]), exist_ok=True)
                bpy.ops.wm.save_as_mainfile(filepath=info["blend"], copy=True)
            else:
                info["notes"].append("Sem --save-blend nada foi gravado: a cena existe so ate este Blender fechar")
            return EXIT_OK, {"passed": True, **info}
        from .evidence import build_evidence

        kinds = tuple(x for x in args.what.split(",") if x)
        unknown = [x for x in kinds if x not in ("folha", "caminho", "curvas", "video")]
        if unknown or not kinds:
            raise ValueError(f"--what aceita folha, caminho, curvas e video; recebeu '{args.what}'")
        tracks = _load(args, contract)
        sets = [(args.title, tracks, analyze_tracks(tracks, contract, _color(args, tracks)))]
        if args.compare:
            other = _tracks(args.compare, (), contract)
            sets.append((args.compare_title, other, analyze_tracks(other, contract)))
        payload = build_evidence(sets, os.path.abspath(args.out), args.front, args.back, args.group, kinds)
        return EXIT_OK, {"passed": True, **payload}
    except Exception as error:      # qualquer falha tem de sair com código 3: sem isso o Blender termina com 0
        return EXIT_ERROR, {"passed": False, "error": f"{type(error).__name__}: {error}"}
