"""Acentos de volta aos textos dos analisadores, que escrevem sem eles: quem lê as imagens e a página é gente.

Texto novo em um analisador pode trazer palavra que falta aqui: `test_throw_evidence.py` procura as que ficaram para trás.
"""
from __future__ import annotations

import re
import unicodedata


def plain(text: str) -> str:
    """O mesmo texto sem acento nem cedilha."""
    return "".join(c for c in unicodedata.normalize("NFD", text) if not unicodedata.combining(c))


# Palavras que, nestes textos, só têm uma forma possível
WORDS = {plain(word): word for word in (
    "aceleração ações ação além aí ângulo ângulos animação animações antecipação área até atrás câmera começa começam cópia cópias começar começo confiável "
    "contrário dão deformação diferença diferenças direção direções distância duração então espaço estão esticão existência faça física força "
    "forças fração gravação gravações há horário ilusão inclinação início já lá lançamento lançamentos lê mão mãos máxima máximo média "
    "médio mínima mínimo "
    "mudança mudanças não número números pedaço pedaços peça posição posições própria próprio próximo puxão puxões rápida rápido razão relação "
    "repetição resolução rotação rotações saída saírem são só também tão típico trajetória trás três última últimas último últimos única "
    "único vão variação "
    "vê versão vértice"
).split()}

# As que mudam de sentido com o acento ("e" e "é") voltam pela vizinhança
PHRASES = [(re.compile(pattern), right) for pattern, right in (
    (r"(?<=\b[Nn]ao )e\b", "é"),
    (r"(?<=\bisso )e(?= um\b)", "é"),
    (r"(?<=\bvoo )e(?= \d)", "é"),
    (r"(?<=\bmedia )e(?= \d)", "é"),
    (r"(?<=\bmediana )e(?= \d)", "é"),
    (r"(?<=\bgravacao )e(?= \d)", "é"),
    (r"(?<=, )e(?= \S+ vezes a media\b)", "é"),
    (r"(?<=\bcarta )e(?= girar\b)", "é"),
    (r"\be(?= (?:mais (?:forte|lenta) que|lento demais|curto demais|cobrada|exata|grande|feito de|fixo|um palpite|do slot|do lugar|o do mundo"
     r"|o da (?:esquerda|direita)|o do meio|a duracao fixa|tambem a duracao)\b)", "é"),
    (r"\b([Ee])sta\b(?! grava)", r"\1stá"),
    (r"\bda(?= (?:um|para|quase)\b)", "dá"),
    (r"\bde a(?= carta um lado\b)", "dê à"),
    (r"(?<=\bchegue )a(?= do\b)|(?<=\brelacao )a(?= (?:do|media|silhueta)\b)|(?<=\^2 )a(?= curva\b)", "à"),
    (r"px/s2\b", "px/s²"),
)]


def accents(text: str) -> str:
    """O texto com os acentos que os analisadores não escrevem. O que já tem acento, e os nomes de código, ficam como estão."""
    for pattern, right in PHRASES:
        text = pattern.sub(right, text)

    def fixed(match: re.Match) -> str:
        word = match.group()
        right = WORDS.get(word.lower(), word)
        return right[0].upper() + right[1:] if word[0].isupper() else right

    return re.sub(r"(?<![\w.])[A-Za-z]+(?!\w)", fixed, text)
