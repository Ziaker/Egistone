"""Diário de iterações: o que foi medido, o que mudou e o que o criador disse, para outra sessão continuar daqui.

Um arquivo `.jsonl`, uma linha por acontecimento, só cresce. O veredito guarda as palavras do criador ao pé da letra:
a ferramenta e a IA medem, quem julga o visual é ele.
"""
from __future__ import annotations

from datetime import datetime
import json
import os
from typing import Any


MEASURE = "medida"
CHANGE = "mudanca"
VERDICT = "veredito"
KINDS = {
    MEASURE: "o que a ferramenta mediu",
    CHANGE: "o que foi mudado na animacao, e por que",
    VERDICT: "o que o criador disse, ao pe da letra",
}


def read(path: str) -> list[dict[str, Any]]:
    if not os.path.isfile(path):
        return []
    entries, at = [], 0
    with open(path, "r", encoding="utf-8-sig") as handle:          # o Bloco de Notas pode pôr a marca no começo
        try:
            for at, line in enumerate(handle, 1):
                if line.strip():
                    entries.append(json.loads(line))
        except ValueError as error:
            raise ValueError(f"{path}, linha {at}: nao e um registro do diario, que tem um por linha ({error})") from None
    return entries


def add(path: str, kind: str, text: str, numbers: dict[str, Any] | None = None, files: list[str] | None = None,
        inputs: list[str] | None = None, limits: list[str] | None = None) -> dict[str, Any]:
    if kind not in KINDS:
        raise ValueError(f"Tipo desconhecido no diario: {kind}. Existem: {', '.join(KINDS)}")
    if not text.strip():
        raise ValueError("O diario nao aceita registro sem texto")
    missing = [f for f in (*(files or ()), *(inputs or ())) if not os.path.exists(f)]
    if missing:
        raise ValueError(f"O diario aponta para arquivo que nao existe: {', '.join(missing)}")
    entry = {
        "n": len(read(path)) + 1,
        "quando": datetime.now().isoformat(timespec="seconds"),
        "tipo": kind,
        "texto": text,
        "numeros": numbers or {},
        "limites_trocados": limits or [],
        "entradas": [os.path.abspath(f) for f in inputs or ()],
        "arquivos": [os.path.abspath(f) for f in files or ()],
    }
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "ab+") as handle:
        if handle.tell():
            handle.seek(-1, os.SEEK_END)
            if handle.read(1) != b"\n":                             # salvo em um editor sem a última quebra: os dois colariam
                handle.write(b"\n")
        handle.write((json.dumps(entry, ensure_ascii=False) + "\n").encode("utf-8"))
    return entry


def pending(entries: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Mudanças feitas depois do último veredito: ainda ninguém julgou."""
    last = max((i for i, e in enumerate(entries) if e["tipo"] == VERDICT), default=-1)
    return [e for e in entries[last + 1:] if e["tipo"] == CHANGE]


def summary(path: str, last: int = 8) -> str:
    """Resumo para começar uma sessão: o último veredito, o que espera julgamento e os registros recentes."""
    entries = read(path)
    if not entries:
        return f"Diario vazio: {path}"
    lines = [f"{len(entries)} registros em {path}"]
    verdicts = [e for e in entries if e["tipo"] == VERDICT]
    lines.append(f"Ultimo veredito do criador ({verdicts[-1]['quando']}): "
                 f"\"{verdicts[-1]['texto']}\"" if verdicts else "O criador ainda nao julgou nada.")
    waiting = pending(entries)
    if waiting:
        lines.append(f"Esperando o julgamento do criador: {len(waiting)} mudanca(s), a ultima \"{waiting[-1]['texto']}\"")
    lines.append("")
    for e in entries[-last:]:
        numbers = ", ".join(f"{k} {v}" for k, v in e["numeros"].items())
        lines.append(f"#{e['n']} {e['quando']} [{e['tipo']}] {e['texto']}" + (f" ({numbers})" if numbers else ""))
        lines += [f"     limite trocado: {text}" for text in e.get("limites_trocados", ())]
        lines += [f"     de: {f}" for f in e.get("entradas", ())] + [f"     {f}" for f in e["arquivos"]]
    return "\n".join(lines)
