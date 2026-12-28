"""As medidas do rasgo. Saíram do vídeo que o criador mandou em 24/12/2026, contadas nas fotos dos quadros 3 e 10 do ciclo.

Comprimentos em tamanhos da parte (1 = a perna do vídeo, do quadril à ponta) e tempos em tiques (1 tique = 1/30 s).
"""
from __future__ import annotations

from dataclasses import dataclass, fields, replace


def _knob(value, unit: str, what: str, low: float, high: float):
    return value, unit, what, low, high


# nome: (valor, unidade, o que é, menor, maior)
KNOBS = {
    "hold": _knob(1.0, "tiques", "quanto tempo o borrao fica na tela", 0.5, 3.0),
    "span": _knob(0.8, "tiques", "os tufos vao deste tanto antes a este tanto depois do meio do borrao", 0.3, 2.0),
    "reach": _knob(0.95, "tiques", "o mesmo para o fio de fora, que passa um pouco dos tufos", 0.3, 2.5),
    "tuft": _knob(0.52, "tamanhos", "um tufo a cada tanto de caminho", 0.3, 3.0),
    "gap": _knob(0.42, "fracao", "parte do caminho que fica vazia entre os tufos", 0.0, 0.7),
    "pitch": _knob(0.085, "tamanhos", "de uma ponta a outra, nas pontas curtas", 0.02, 0.4),
    "long": _knob(0.34, "tamanhos", "comprimento das pontas longas", 0.0, 1.0),
    "short": _knob(0.10, "tamanhos", "comprimento das pontas curtas", 0.0, 0.5),
    "slits": _knob(2.4, "por tamanho", "fendas que cortam o tufo de lado", 0.0, 12.0),
    "crescent": _knob(0.050, "tamanhos", "grossura do fio de fora; 0 tira o fio", 0.0, 0.2),
    "flare": _knob(0.06, "tamanhos", "quanto as pontas do fio abrem para fora, em media", 0.0, 0.5),
    "fringe": _knob(0.65, "fracao", "aba rasgada dos quadros vizinhos: quanto ela mede do que a borda ainda anda ali", 0.0, 1.5),
    "fringe_max": _knob(0.50, "tamanhos", "a aba nunca passa disto", 0.05, 1.5),
    "fringe_least": _knob(0.12, "tamanhos por tique", "parte que anda menos que isto no quadro vizinho nao tem aba", 0.02, 1.0),
    "fringe_pitch": _knob(0.040, "tamanhos", "de um dente a outro, na aba", 0.015, 0.2),
}


@dataclass(frozen=True)
class Style:
    hold: float = KNOBS["hold"][0]
    span: float = KNOBS["span"][0]
    reach: float = KNOBS["reach"][0]
    tuft: float = KNOBS["tuft"][0]
    gap: float = KNOBS["gap"][0]
    pitch: float = KNOBS["pitch"][0]
    long: float = KNOBS["long"][0]
    short: float = KNOBS["short"][0]
    slits: float = KNOBS["slits"][0]
    crescent: float = KNOBS["crescent"][0]
    flare: float = KNOBS["flare"][0]
    fringe: float = KNOBS["fringe"][0]
    fringe_max: float = KNOBS["fringe_max"][0]
    fringe_least: float = KNOBS["fringe_least"][0]
    fringe_pitch: float = KNOBS["fringe_pitch"][0]


def parse_style(text: str) -> Style:
    """'long=0.5, slits=3' troca essas duas medidas e deixa o resto."""
    changes = {}
    for item in text.replace(";", ",").split(","):
        if not item.strip():
            continue
        name, _equal, value = (part.strip() for part in item.partition("="))
        if name not in KNOBS:
            raise ValueError(f"Medida de smear desconhecida: '{name}'. As que existem: {', '.join(KNOBS)}")
        try:
            number = float(value)
        except ValueError:
            raise ValueError(f"A medida '{name}' precisa de um numero, como {name}={KNOBS[name][0]:g}") from None
        low, high = KNOBS[name][3:]
        if not low <= number <= high:
            raise ValueError(f"A medida '{name}' vai de {low:g} a {high:g}; veio {number:g}")
        changes[name] = number
    return replace(Style(), **changes)


assert [f.name for f in fields(Style)] == list(KNOBS)
