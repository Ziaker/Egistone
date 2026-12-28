"""Autodescrição: tudo que uma IA precisa saber para usar a parte de arremessos sem ler o código."""
from __future__ import annotations

import argparse
from typing import Any

from ..models import (
    CATEGORY_ARCS_OVERLAP,
    CATEGORY_CONTACTS_WEIGHT,
    CATEGORY_CONTRACT,
    CATEGORY_HANDOFF,
    CATEGORY_RIG_HYGIENE,
    CATEGORY_SCREEN,
    CATEGORY_SPIN,
    CATEGORY_TIMING,
)
from ..profiles import CATEGORY_WEIGHTS_BY_PROFILE
from ..version import VERSION
from .limits import describe_limits
from .result import PROFILE, label_of
from .synth import DEFECTS
from .track import FORMAT, FORMAT_VERSION


JUDGE = "A ferramenta mede e alerta. Quem julga o visual e o criador do jogo: nota alta nunca quer dizer aprovado."

# pilar -> o que mede e quando fica sem dados (None: nunca)
PILLARS = {
    CATEGORY_HANDOFF: ("o voo continua o arraste no instante de soltar: lugar, direcao, velocidade, giro, tamanho e "
                       "forma", "a gravacao nao traz o arraste, ou ele dura menos de um quadro, ou o voo acaba antes do fim da passagem (50 ms)"),
    CATEGORY_SCREEN: ("o olho consegue ligar cada pose a seguinte, na tela do jogo", "a gravacao nao traz a camera, ou o objeto nao sai "
                                                                                     "do lugar na tela"),
    CATEGORY_SPIN: ("o giro proprio da carta, separado do balanco e da virada: sem parar, voltar nem pular", "a carta nao gira"),
    CATEGORY_TIMING: ("o ritmo do voo: picos, arrancos e suavidade", "o objeto nao sai do lugar, ou o voo tem menos de 5 quadros"),
    CATEGORY_ARCS_OVERLAP: ("o desenho da rota: quinas, curva e o lado por onde sai", "o objeto nao sai do lugar, ou o voo tem menos de 4 quadros"),
    CATEGORY_CONTACTS_WEIGHT: ("chega acelerando, nao escorrega e termina na pose exata", "a gravacao termina antes do pouso"),
    CATEGORY_RIG_HYGIENE: ("os dados em si: quadros repetidos, buracos no tempo, matriz impossivel", None),
    CATEGORY_CONTRACT: ("as janelas e os limites que alguem escreveu para este lancamento", "nenhum contrato foi carregado, ele so troca "
                                                                                            "limites, ou nada dele cabe no trecho gravado"),
}

FORMATS = {
    FORMAT: f"versao {FORMAT_VERSION}: gravacao de arraste e voo, quadro a quadro (docs/GRAVAR.md). O formato antigo do Magispelll tambem e lido",
    "motion-lens.lancamento": "versao 1: receita adaptavel do movimento, para o jogo tocar de qualquer comeco (docs/RECEITA.md)",
    "contrato": "janelas em segundos, limites e pose final de um lancamento (docs/CONTRATO_ARREMESSO.md)",
}


def _arguments(parser: argparse.ArgumentParser) -> list[dict[str, Any]]:
    out = []
    for action in parser._actions:
        if isinstance(action, argparse._HelpAction):
            continue
        out.append({
            "name": action.option_strings[-1] if action.option_strings else action.dest,
            "required": bool(action.required),
            "choices": list(action.choices) if action.choices else None,
            "default": action.default,
            "help": action.help or "",
        })
    return out


def _commands(parser: argparse.ArgumentParser) -> dict[str, Any]:
    sub = next(a for a in parser._actions if isinstance(a, argparse._SubParsersAction))
    helps = {item.dest: item.help for item in sub._choices_actions}
    return {
        name: {"help": helps.get(name, ""), "usage": " ".join(p.format_usage().split()[1:]), "arguments": _arguments(p)}
        for name, p in sub.choices.items()
    }


def describe(parser: argparse.ArgumentParser, exit_codes: dict[int, str], machine: dict[str, str]) -> dict[str, Any]:
    """`machine`: o que existe nesta máquina, nome -> caminho ou o que falta por causa da ausência dele."""
    from .alerts import ALERTS

    weights = CATEGORY_WEIGHTS_BY_PROFILE[PROFILE]
    return {
        "schema": "arenamon.motion-lens-describe/1.1",
        "tool": "Motion Lens",
        "version": ".".join(str(v) for v in VERSION),
        "judge": JUDGE,
        "machine": machine,
        "commands": _commands(parser),
        "exit_codes": {str(k): v for k, v in exit_codes.items()},
        "pillars": {
            key: {"label": label_of(key), "measures": what, "not_evaluated_when": when, "weight": weights.get(key, 0.0)}
            for key, (what, when) in PILLARS.items()
        },
        "alerts": {kind: {"means": text, "pillar": label_of(category)} for kind, (category, text) in ALERTS.items()},
        "severities": (
            "BAIXO a partir do limite, MEDIO a partir de 1,4 vez, ALTO a partir de 2,8 vezes. INFO e aviso: vale ler, nao pesa na nota "
            "nem muda o codigo de saida, a menos que se peca --fail-on INFO"
        ),
        "limits": describe_limits(),
        "plantable_defects": DEFECTS,
        "formats": FORMATS,
        "conventions": {
            "angulos": "na tela, 0 = direita, -90 = para cima, 90 = para baixo",
            "tempo": "segundos; quadros do voo contam a partir de 1 (voo+1); 0 e o instante de soltar; negativos sao o arraste",
            "mundo": "metros, Z para cima (Blender); as gravacoes do Godot vem com Y para cima e sao convertidas na leitura",
            "larguras": "distancia na tela dividida pela largura da carta naquele quadro",
        },
    }


def to_text(data: dict[str, Any]) -> str:
    lines = [f"{data['tool']} {data['version']}. {data['judge']}", "", "NESTA MAQUINA", *(f"  {k}: {v}" for k, v in data["machine"].items())]
    lines += ["", "COMANDOS"]
    for name, item in data["commands"].items():
        lines += [f"  {name}: {item['help']}", f"      {item['usage']}"]
    lines += ["", "CODIGOS DE SAIDA", *(f"  {k}: {v}" for k, v in data["exit_codes"].items()), "", "PILARES"]
    for item in data["pillars"].values():
        lines.append(f"  {item['label']} (peso {item['weight']:.2f}): {item['measures']}. "
                     + (f"NAO_AVALIADO quando {item['not_evaluated_when']}." if item["not_evaluated_when"] else "Sempre avaliado."))
    lines += ["", "ALERTAS", *(f"  {kind} ({item['pillar']}): {item['means']}" for kind, item in data["alerts"].items())]
    lines += ["", "LIMITES (nome = valor unidade; quem decidiu; o que e)"]
    for item in data["limits"]:
        who = f"{item['source']}, " + ("confirmado" if item["confirmed"] else "valor inicial, falta o criador confirmar")
        lines.append(f"  {item['name']} = {item['value']:g} {item['unit']}; {who}; {item['text']}")
    lines += ["", "FORMATOS", *(f"  {k}: {v}" for k, v in data["formats"].items())]
    lines += ["", "CONVENCOES", *(f"  {k}: {v}" for k, v in data["conventions"].items())]
    return "\n".join(lines)
