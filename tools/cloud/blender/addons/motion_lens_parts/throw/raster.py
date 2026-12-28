"""Tela de desenho em NumPy: formas de borda suave, texto com fonte própria, PNG e PNG animado. Sem dependências.

A borda suave sai da distância de cada pixel à forma, calculada já no tamanho final: não há tela ampliada para reduzir
depois, e por isso um quadro custa pouca memória. O pixel (0, 0) ocupa de 0 a 1 nos dois eixos; o Y cresce para baixo.
"""
from __future__ import annotations

from functools import lru_cache
import math
import struct
from typing import Iterable, Iterator
import unicodedata
import zlib

import numpy as np


Color = tuple[int, int, int]


def mix(a: Color, b: Color, k: float) -> Color:
    """Cor entre `a` (k = 0) e `b` (k = 1)."""
    return tuple(int(round(x + (y - x) * k)) for x, y in zip(a, b))


# ---------------------------------------------------------------------- fonte

# Cada letra é uma ou mais linhas separadas por "/", em uma grade em que a maiúscula tem 10 de altura e a minúscula 7,2.
# "x,y" é canto vivo; com "o" ou "u" no fim, canto bem ou pouco arredondado; "z" no fim fecha a linha.
GLYPHS: dict[str, str] = {
    "A": "0,0 3.5,10 7,0/1.2,3.3 5.8,3.3",
    "B": "0,5.2 0,10 5.6,10o 5.6,5.2o 0,5.2 0,0 6.2,0o 6.2,5.2o 3,5.2",
    "C": "6.2,7.2 6.2,10o 0,10o 0,0o 6.2,0o 6.2,2.8",
    "D": "0,0 0,10 6.5,10o 6.5,0o z",
    "E": "5.6,10 0,10 0,0 5.6,0/0,5.2 4.8,5.2",
    "F": "5.6,10 0,10 0,0/0,5 4.7,5",
    "G": "6.3,7.4 6.3,10o 0,10o 0,0o 6.3,0o 6.3,4.8 3.7,4.8",
    "H": "0,0 0,10/6.4,0 6.4,10/0,5.2 6.4,5.2",
    "I": "0,0 0,10",
    "J": "4.6,10 4.6,0o 0,0o 0,2.6",
    "K": "0,0 0,10/6.2,10 0,3.7/2.2,6 6.5,0",
    "L": "0,10 0,0 5.3,0",
    "M": "0,0 0,10 4,3 8,10 8,0",
    "N": "0,0 0,10 6.4,0 6.4,10",
    "O": "0,0o 6.8,0o 6.8,10o 0,10o z",
    "P": "0,0 0,10 6.2,10o 6.2,4.5o 0,4.5",
    "Q": "0,0o 6.8,0o 6.8,10o 0,10o z/4,2.6 7.3,-1",
    "R": "0,0 0,10 6.2,10o 6.2,4.7o 0,4.7/3.2,4.7 6.6,0",
    "S": "5.9,7.8 5.9,10o 0.1,10o 0.1,5.2o 6.1,5.2o 6.1,0o 0,0o 0,2.2",
    "T": "0,10 7,10/3.5,10 3.5,0",
    "U": "0,10 0,0o 6.4,0o 6.4,10",
    "V": "0,10 3.5,0 7,10",
    "W": "0,10 2.5,0 5,8.4 7.5,0 10,10",
    "X": "0,10 6.6,0/6.6,10 0,0",
    "Y": "0,10 3.4,4.6 6.8,10/3.4,4.6 3.4,0",
    "Z": "0,10 6.2,10 0,0 6.2,0",
    "a": "0.5,7.2 5,7.2o 5,0/5,4.1 0,4.1o 0,0o 3.4,0 5,1.2",
    "b": "0,10 0,0 5.2,0o 5.2,7.2o 0,7.2",
    "c": "4.8,7.2 0,7.2o 0,0o 4.8,0",
    "d": "5.2,10 5.2,0 0,0o 0,7.2o 5.2,7.2",
    "e": "0,3.7 5.2,3.7 5.2,7.2o 0,7.2o 0,0o 4.9,0",
    "f": "3.8,10 1.5,10o 1.5,0/0,7 3.6,7",
    "g": "5.2,0 0,0o 0,7.2o 5.2,7.2 5.2,-2.9o 0.5,-2.9",
    "h": "0,10 0,0/0,7.2 5,7.2o 5,0",
    "i": "0,0 0,7.2/0,9.8 0,10.1",
    "j": "1.7,7.2 1.7,-2.9u 0,-2.9/1.7,9.8 1.7,10.1",
    "k": "0,10 0,0/4.9,7.2 0,2.5/1.8,4.3 5.2,0",
    "l": "0,10 0,0u 1.7,0",
    "m": "0,0 0,7.2/0,7.2 4.1,7.2o 4.1,0/2.8,7.2 8.2,7.2o 8.2,0",
    "n": "0,0 0,7.2/0,7.2 5,7.2o 5,0",
    "o": "0,0o 5.4,0o 5.4,7.2o 0,7.2o z",
    "p": "0,-2.9 0,7.2 5.2,7.2o 5.2,0o 0,0",
    "q": "5.2,-2.9 5.2,7.2 0,7.2o 0,0o 5.2,0",
    "r": "0,0 0,7.2/0,5.4 0.5,7.2u 3.4,7.2",
    "s": "4.6,7.2 0,7.2o 0,3.7o 4.8,3.7o 4.8,0o 0,0",
    "t": "1.6,9.6 1.6,0u 3.9,0/0,7.2 3.8,7.2",
    "u": "0,7.2 0,0o 5,0/5,7.2 5,0",
    "v": "0,7.2 2.7,0 5.4,7.2",
    "w": "0,7.2 2.1,0 4.2,6.2 6.3,0 8.4,7.2",
    "x": "0,7.2 5,0/5,7.2 0,0",
    "y": "0,7.2 2.7,0/5.4,7.2 1.8,-2.9u 0.3,-2.9",
    "z": "0,7.2 4.8,7.2 0,0 4.8,0",
    "0": "0,0o 6,0o 6,10o 0,10o z",
    "1": "0.7,7.8 3.3,10 3.3,0",
    "2": "0.1,7.6 0.1,10o 5.9,10o 5.9,5.9u 0,0 6,0",
    "3": "0.3,10 5.8,10o 5.8,5.3o 2.2,5.3/3.4,5.3 6,5.3o 6,0o 0,0",
    "4": "4.7,0 4.7,10 0,2.9 6.4,2.9",
    "5": "5.6,10 0.6,10 0.3,5.9 6,5.9o 6,0o 0,0",
    "6": "5.4,10 0,10o 0,0o 6,0o 6,5.7o 0,5.7",
    "7": "0,10 6,10 2,0",
    "8": "0.4,5.3o 5.6,5.3o 5.6,10o 0.4,10o z/0,0o 6,0o 6,5.3o 0,5.3o z",
    "9": "0.6,0 6,0o 6,10o 0,10o 0,4.3o 6,4.3",
    " ": "",
    ".": "0,0 0,0.3",
    ",": "0.5,0.3 -0.3,-1.9",
    ":": "0,0.5 0,0.8/0,6 0,6.3",
    ";": "0.5,0.3 -0.3,-1.9/0.4,6 0.4,6.3",
    "!": "0,10 0,3.2/0,0 0,0.3",
    "?": "0,8 0,10o 5.2,10o 5.2,5.7u 2.6,4.9u 2.6,3.2/2.6,0 2.6,0.3",
    "'": "0,10 0,7.4",
    '"': "0,10 0,7.4/2.2,10 2.2,7.4",
    "(": "2.2,11.4 0,8.6o 0,0.9o 2.2,-1.9",
    ")": "0,11.4 2.2,8.6o 2.2,0.9o 0,-1.9",
    "[": "2.2,11.4 0,11.4 0,-1.9 2.2,-1.9",
    "]": "0,11.4 2.2,11.4 2.2,-1.9 0,-1.9",
    "+": "0,4.6 5.6,4.6/2.8,1.8 2.8,7.4",
    "-": "0,4.4 3.6,4.4",
    "–": "0,4.4 5.6,4.4",
    "*": "0,6 4,9.4/4,6 0,9.4/2,5.2 2,10.2",
    "/": "0,-1.4 4.4,11.2",
    "=": "0,3.1 5.6,3.1/0,6.1 5.6,6.1",
    "<": "5,8 0,4.6 5,1.2",
    ">": "0,8 5,4.6 0,1.2",
    "%": "0,5.8o 3,5.8o 3,10o 0,10o z/5.4,0o 8.4,0o 8.4,4.2o 5.4,4.2o z/7.2,10 1.2,0",
    "&": "6.8,0 0.9,7.6u 1.1,10o 4.7,10o 4.7,6.6o 0,4.4o 0,0o 4.8,0o 6.6,3.8",
    "_": "0,-1.8 6,-1.8",
    "|": "0,11.4 0,-1.9",
    "#": "2.4,9.6 1.2,0.4/5.6,9.6 4.4,0.4/0.4,6.7 6.8,6.7/0,3.3 6.4,3.3",
    "$": "5.7,7.6 5.7,9o 0.1,9o 0.1,5u 5.9,5u 5.9,1o 0,1o 0,2.4/2.9,11 2.9,-1",
    "@": "6,3.2 6,7o 2.8,7o 2.8,3u 6,3u 9,3u 9,10o 0,10o 0,-1o 7.4,-1",
    "^": "0,6.4 2.4,10 4.8,6.4",
    "`": "0,10.4 1.7,8.4",
    "{": "2.8,11.4 1.2,11.4u 1.2,4.8u 0,4.8 1.2,4.8u 1.2,-1.9u 2.8,-1.9",
    "}": "0,11.4 1.6,11.4u 1.6,4.8u 2.8,4.8 1.6,4.8u 1.6,-1.9u 0,-1.9",
    "~": "0,3.8 0.8,5.6u 2.8,4.6u 4.8,3.6u 5.6,5.4",
    "°": "0,7.4o 2.7,7.4o 2.7,10.2o 0,10.2o z",
    "²": "0,8.9 0,10.4u 2.6,10.4u 2.6,8.6u 0,6.2 2.7,6.2",
    "×": "0,2 5,7/5,2 0,7",
    "±": "0,5.6 5.6,5.6/2.8,2.9 2.8,8.3/0,0.4 5.6,0.4",
    "≤": "5,9 0,6 5,3/0,0.6 5,0.6",
    "≥": "0,9 5,6 0,3/0,0.6 5,0.6",
    "→": "0,4.6 8,4.6/5,7.6 8,4.6 5,1.6",
    "←": "8,4.6 0,4.6/3,7.6 0,4.6 3,1.6",
    "↑": "3,0 3,9.4/0,6.4 3,9.4 6,6.4",
    "↓": "3,9.4 3,0/0,3 3,0 6,3",
}
SAME_AS = {"º": "°", "—": "–", "−": "–", "’": "'", "“": '"', "”": '"', "\\": "/", " ": " "}

# Acentos: linhas em volta do centro da letra, com o zero na altura em que o acento começa
MARKS: dict[str, str] = {
    "̀": "-1.1,2 0.8,0",
    "́": "-0.8,0 1.1,2",
    "̂": "-1.9,0 0,2 1.9,0",
    "̃": "-2.2,0.3 -1.1,1.5u 1.1,0.5u 2.2,1.7",
    "̈": "-1.4,0.6 -1.4,0.9/1.4,0.6 1.4,0.9",
    "̧": "0.2,0 0.2,-1.2 1.4,-1.8u 0.6,-3 -0.8,-3",
}
CEDILLA = "̧"
ROUNDING = {"o": 3.1, "u": 1.5}
GAP = 2.5                  # espaço entre letras, na grade
SPACE = 2.2                # largura do espaço em branco, fora os dois vãos ao lado dele
DIGIT_WIDTH = 6.0
LETTER_TOP = 10.0


def _parse(path: str) -> list[np.ndarray]:
    lines = []
    for part in filter(None, path.split("/")):
        tokens = part.split()
        closed = tokens[-1] == "z"
        if closed:
            tokens.pop()
        pts, radii = [], []
        for token in tokens:
            radii.append(ROUNDING.get(token[-1], 0.0))
            pts.append([float(v) for v in token.rstrip("ou").split(",")])
        p = np.array(pts, dtype=np.float64)
        n = len(p)
        out: list[np.ndarray] = []
        for i in range(n):
            if radii[i] == 0.0 or (not closed and i in (0, n - 1)):
                out.append(p[i])
                continue
            a, b = p[(i - 1) % n] - p[i], p[(i + 1) % n] - p[i]
            la, lb = float(np.hypot(*a)), float(np.hypot(*b))
            # Canto redondo dos dois lados de um trecho: cada um fica com metade dele
            ra = min(radii[i], la * (0.5 if radii[(i - 1) % n] else 1.0))
            rb = min(radii[i], lb * (0.5 if radii[(i + 1) % n] else 1.0))
            u = np.linspace(0.0, 1.0, 7)[:, None]
            start, end = p[i] + a / la * ra, p[i] + b / lb * rb
            # Entre a parábola e o círculo: canto cheio, que deixa a letra pequena mais aberta
            out.extend((1.0 - u) ** 3 * start + 3.0 * u * (1.0 - u) * ((1.0 - u) * (start * 0.40 + p[i] * 0.60)
                       + u * (end * 0.40 + p[i] * 0.60)) + u ** 3 * end)
        if closed:
            out.append(out[0])
        lines.append(np.array(out))
    return lines


@lru_cache(maxsize=None)
def _glyph(char: str) -> tuple[list[np.ndarray], float]:
    """Linhas e largura de um caractere na grade da fonte. Caractere sem desenho vira uma caixa, para o erro aparecer."""
    char = SAME_AS.get(char, char)
    base, *marks = unicodedata.normalize("NFD", char)
    lines = _parse(GLYPHS.get(base, "0,0 5,0 5,10 0,10 z"))
    if base == " ":
        return [], SPACE
    width = max(float(p[:, 0].max()) for p in lines)
    if base.isdigit():
        width = DIGIT_WIDTH
    lower = base.islower()
    if marks and base in "ij" and any(m != CEDILLA for m in marks):
        lines = lines[:1]                                  # o acento toma o lugar do pingo
    for mark in marks:
        if mark in MARKS:
            up = 0.0 if mark == CEDILLA else (9.2 if lower else 11.6)
            lines = lines + [p + np.array([width * 0.5, up]) for p in _parse(MARKS[mark])]
    return lines, width


def _weight_px(size: float, bold: bool) -> float:
    return max(size * (0.17 if bold else 0.115), 1.35)


def text_width(text: str, size: float, bold: bool = False) -> float:
    """Largura em pixels. `size` é a altura das maiúsculas."""
    pen = _weight_px(size, bold)
    k = (size - pen) / LETTER_TOP
    widths = [_glyph(c)[1] for c in text]
    return (sum(widths) + GAP * max(len(widths) - 1, 0)) * k + (pen if widths else 0.0)


def wrap(text: str, size: float, width: float, bold: bool = False) -> list[str]:
    """Quebra o texto em linhas que cabem em `width` pixels."""
    lines: list[str] = []
    for word in text.split():
        trial = f"{lines[-1]} {word}" if lines else word
        if lines and text_width(trial, size, bold) <= width:
            lines[-1] = trial
        else:
            lines.append(word)
    return lines


def fit(text: str, size: float, width: float, bold: bool = False) -> str:
    """Corta o texto com reticências se ele não couber em `width` pixels."""
    if text_width(text, size, bold) <= width:
        return text
    while text and text_width(text.rstrip() + "...", size, bold) > width:
        text = text[:-1]
    return text.rstrip() + "..."


@lru_cache(maxsize=None)
def _letter_mask(char: str, size: float, bold: bool, halo: float, part: int) -> tuple[np.ndarray, int, int]:
    """Máscara de uma letra que começa em `part` quartos de pixel, e o canto dela em relação ao ponto de escrita."""
    pen = _weight_px(size, bold)
    k = (size - pen) / LETTER_TOP
    lines = [np.stack((0.25 * part + p[:, 0] * k, -pen * 0.5 - p[:, 1] * k), axis=1) for p in _glyph(char)[0]]
    grow = pen * 0.5 + halo + 1.0
    allp = np.concatenate(lines)
    x0, y0 = (int(math.floor(v - grow)) for v in allp.min(axis=0))
    x1, y1 = (int(math.ceil(v + grow)) for v in allp.max(axis=0))
    return stroke_mask(lines, pen + 2.0 * halo, x0, y0, x1, y1), x0, y0


@lru_cache(maxsize=4096)
def _text_mask(text: str, size: float, bold: bool, halo: float) -> tuple[np.ndarray, int, int]:
    """Máscara do texto e onde ela começa em relação ao ponto de escrita (esquerda, linha de base)."""
    pen = _weight_px(size, bold)
    k = (size - pen) / LETTER_TOP
    x, letters = pen * 0.5, []
    for char in text:
        if char != " ":
            # Cada letra cai no quarto de pixel mais perto: as mesmas poucas máscaras servem para todos os textos
            at, part = divmod(int(round(x * 4.0)), 4)
            mask, dx, dy = _letter_mask(char, size, bold, halo, part)
            letters.append((mask, at + dx, dy))
        x += (_glyph(char)[1] + GAP) * k
    if not letters:
        return np.zeros((0, 0), dtype=np.float32), 0, 0
    x0, y0 = min(at for _m, at, _y in letters), min(top for _m, _x, top in letters)
    x1, y1 = max(at + m.shape[1] for m, at, _y in letters), max(top + m.shape[0] for m, _x, top in letters)
    out = np.zeros((y1 - y0, x1 - x0), dtype=np.float32)
    for mask, at, top in letters:
        place = out[top - y0:top - y0 + mask.shape[0], at - x0:at - x0 + mask.shape[1]]
        np.maximum(place, mask, out=place)
    return out, x0, y0


# ---------------------------------------------------------------------- máscaras

def stroke_mask(lines: Iterable[np.ndarray], width: float, x0: int, y0: int, x1: int, y1: int) -> np.ndarray:
    """Cobertura (0 a 1) de linhas de ponta redonda na janela pedida. Onde duas se cruzam vale a maior: nada escurece."""
    mask = np.zeros((y1 - y0, x1 - x0), dtype=np.float32)
    half = width * 0.5
    reach = half + 1.0
    for pts in lines:
        for (ax, ay), (bx, by) in zip(pts[:-1].tolist(), pts[1:].tolist()):
            left, right = max(int(min(ax, bx) - reach), x0), min(int(max(ax, bx) + reach) + 1, x1)
            top, bottom = max(int(min(ay, by) - reach), y0), min(int(max(ay, by) + reach) + 1, y1)
            if left >= right or top >= bottom:
                continue
            gx = np.arange(left, right, dtype=np.float32) + np.float32(0.5 - ax)
            gy = np.arange(top, bottom, dtype=np.float32)[:, None] + np.float32(0.5 - ay)
            dx, dy = bx - ax, by - ay
            size2 = dx * dx + dy * dy
            if size2 > 1e-9:
                u = np.clip((gx * dx + gy * dy) / size2, 0.0, 1.0)
                gx, gy = gx - u * dx, gy - u * dy
            part = mask[top - y0:bottom - y0, left - x0:right - x0]
            np.maximum(part, np.clip(half + 0.5 - np.sqrt(gx * gx + gy * gy), 0.0, 1.0), out=part)
    return mask


def convex_mask(points, x0: int, y0: int, x1: int, y1: int) -> np.ndarray:
    """Cobertura de um polígono convexo: a menor distância até as retas dos lados. De perfil, sobra um fio visível."""
    p = np.asarray(points, dtype=np.float64)
    q = np.concatenate((p[1:], p[:1]))
    if float(np.sum(p[:, 0] * q[:, 1] - q[:, 0] * p[:, 1])) < 0.0:
        p, q = q, p
    gx = np.arange(x0, x1, dtype=np.float32) + 0.5
    gy = np.arange(y0, y1, dtype=np.float32)[:, None] + 0.5
    inside = np.full((y1 - y0, x1 - x0), 1e6, dtype=np.float32)
    for (ax, ay), (bx, by) in zip(p.tolist(), q.tolist()):
        dx, dy = bx - ax, by - ay
        size = math.hypot(dx, dy)
        if size > 1e-6:
            np.minimum(inside, (gx - ax) * (-dy / size) + (gy - ay) * (dx / size), out=inside)
    return np.clip(inside + 0.5, 0.0, 1.0)


# ---------------------------------------------------------------------- tela

class Canvas:
    """Imagem RGB de 8 bits. Nada do que se desenha fora dela dá erro: só não aparece."""

    rounding = 0.5                                         # o que somar para a cor cair no inteiro mais perto

    def __init__(self, width: int, height: int, color: Color = (0, 0, 0)) -> None:
        self.rgb = np.empty((int(height), int(width), 3), dtype=np.uint8)
        self.rgb[:] = color

    @property
    def width(self) -> int:
        return self.rgb.shape[1]

    @property
    def height(self) -> int:
        return self.rgb.shape[0]

    def copy(self) -> "Canvas":
        out = Canvas.__new__(Canvas)
        out.rgb = self.rgb.copy()
        return out

    def view(self, x: int, y: int, width: int, height: int) -> "Canvas":
        """Um pedaço da tela com coordenadas próprias: desenhar nele é desenhar aqui, e nada vaza para fora."""
        out = Canvas.__new__(Canvas)
        out.rgb = self.rgb[int(y):int(y + height), int(x):int(x + width)]
        return out

    def _window(self, points, grow: float) -> tuple[int, int, int, int] | None:
        p = np.asarray(points, dtype=np.float64).reshape(-1, 2)
        lo, hi = p.min(axis=0) - grow, p.max(axis=0) + grow
        x0, y0 = max(int(math.floor(lo[0])), 0), max(int(math.floor(lo[1])), 0)
        x1, y1 = min(int(math.ceil(hi[0])), self.width), min(int(math.ceil(hi[1])), self.height)
        return (x0, y0, x1, y1) if x0 < x1 and y0 < y1 else None

    def _blend(self, x0: int, y0: int, mask: np.ndarray, color, alpha: float) -> None:
        """Pinta onde a máscara cobre. `color` é uma cor só ou uma por pixel da máscara."""
        part = self.rgb[y0:y0 + mask.shape[0], x0:x0 + mask.shape[1]]
        color = np.asarray(color, dtype=np.float32)
        where = ...
        if np.count_nonzero(mask) * 3 < mask.size:         # linha fina em uma janela grande: só os pixels dela
            where = np.nonzero(mask)
            mask = mask[where]
            color = color[where] if color.ndim == 3 else color
        mask = mask * np.float32(alpha)
        for c in range(3):                                 # um canal por vez: medido, os três juntos levam de 2 a 5 vezes mais
            plane = part[..., c]
            old = plane[where].astype(np.float32)
            plane[where] = old + (color[..., c] - old) * mask + self.rounding

    def rect(self, x0: float, y0: float, x1: float, y1: float, color: Color, alpha: float = 1.0) -> None:
        """Retângulo alinhado à tela, com a borda que cai no meio de um pixel pintada em parte."""
        box = self._window([[x0, y0], [x1, y1]], 0.0)
        if box is None:
            return
        cols, rows = np.arange(box[0], box[2]), np.arange(box[1], box[3])
        across = np.clip(np.minimum(cols + 1.0, x1) - np.maximum(cols, x0), 0.0, 1.0)
        down = np.clip(np.minimum(rows + 1.0, y1) - np.maximum(rows, y0), 0.0, 1.0)
        self._blend(box[0], box[1], (down[:, None] * across[None, :]).astype(np.float32), color, alpha)

    def frame(self, x0: float, y0: float, x1: float, y1: float, color: Color, alpha: float = 1.0, width: float = 1.0) -> None:
        """Só a borda de um retângulo, por dentro."""
        for a, b, c, d in ((x0, y0, x1, y0 + width), (x0, y1 - width, x1, y1), (x0, y0 + width, x0 + width, y1 - width),
                           (x1 - width, y0 + width, x1, y1 - width)):
            self.rect(a, b, c, d, color, alpha)

    def polygon(self, points, color: Color, alpha: float = 1.0) -> None:
        """Polígono convexo cheio."""
        box = self._window(points, 1.0)
        if box is not None:
            self._blend(box[0], box[1], convex_mask(points, *box), color, alpha)

    def patches(self, polygons, colors, alpha: float = 1.0) -> None:
        """Polígonos convexos vizinhos pintados como uma forma só: a emenda entre eles não aparece."""
        box = self._window(np.concatenate([np.asarray(p) for p in polygons]), 1.0)
        if box is None:
            return
        cover = np.zeros((box[3] - box[1], box[2] - box[0]), dtype=np.float32)
        paint = np.zeros(cover.shape + (3,), dtype=np.float32) if len(set(colors)) > 1 else None
        for points, color in zip(polygons, colors):
            own = self._window(points, 1.0)
            if own is None:
                continue
            mask = convex_mask(points, *own)
            part = (slice(own[1] - box[1], own[3] - box[1]), slice(own[0] - box[0], own[2] - box[0]))
            cover[part] += mask
            if paint is not None:
                paint[part] += mask[..., None] * np.asarray(color, dtype=np.float32)
        if paint is not None:
            paint /= np.maximum(cover, 1e-6)[..., None]
        self._blend(box[0], box[1], np.minimum(cover, 1.0), colors[0] if paint is None else paint, alpha)

    def line(self, points, width: float, color: Color, alpha: float = 1.0, closed: bool = False) -> None:
        """Linha de ponta redonda. A linha inteira é uma forma só: transparente, ela não escurece nas emendas."""
        self.lines([points], width, color, alpha, closed)

    def lines(self, many, width: float, color: Color, alpha: float = 1.0, closed: bool = False) -> None:
        """Várias linhas pintadas como uma forma só."""
        paths = [np.asarray(p, dtype=np.float64).reshape(-1, 2) for p in many]
        paths = [np.concatenate((p, p[:1])) if closed else p for p in paths if len(p)]
        paths = [np.repeat(p, 2, axis=0) if len(p) == 1 else p for p in paths]
        box = self._window(np.concatenate(paths), width * 0.5 + 1.0) if paths else None
        if box is not None:
            self._blend(box[0], box[1], stroke_mask(paths, width, *box), color, alpha)

    def disc(self, center, radius: float, color: Color, alpha: float = 1.0) -> None:
        self.line([center], radius * 2.0, color, alpha)

    def ring(self, center, radius: float, width: float, color: Color, alpha: float = 1.0) -> None:
        box = self._window(center, radius + width * 0.5 + 1.0)
        if box is not None:
            gx = np.arange(box[0], box[2], dtype=np.float32) + np.float32(0.5 - center[0])
            gy = np.arange(box[1], box[3], dtype=np.float32)[:, None] + np.float32(0.5 - center[1])
            away = np.abs(np.sqrt(gx * gx + gy * gy) - np.float32(radius))
            self._blend(box[0], box[1], np.clip(np.float32(width * 0.5 + 0.5) - away, 0.0, 1.0), color, alpha)

    def dashes(self, a, b, width: float, color: Color, alpha: float = 1.0, on: float = 6.0, off: float = 5.0) -> None:
        """Reta tracejada."""
        a, b = np.asarray(a, dtype=np.float64), np.asarray(b, dtype=np.float64)
        size = float(np.hypot(*(b - a)))
        if size < 1e-6:
            return
        starts = np.arange(0.0, size, on + off)
        self.lines([[a + (b - a) * s / size, a + (b - a) * min(s + on, size) / size] for s in starts], width, color, alpha)

    def arrow(self, a, b, width: float, color: Color, alpha: float = 1.0, head: float = 7.0) -> None:
        """Seta de `a` até `b`. Curta demais para ter ponta, vira só a reta."""
        a, b = np.asarray(a, dtype=np.float64), np.asarray(b, dtype=np.float64)
        size = float(np.hypot(*(b - a)))
        if size < 1e-6:
            return
        u = (b - a) / size
        v = np.array([-u[1], u[0]])
        tip = min(head, size * 0.6)
        self.lines([[a, b], [b - u * tip + v * tip * 0.6, b, b - u * tip - v * tip * 0.6]], width, color, alpha)

    def text(self, x: float, y: float, text: str, size: float, color: Color, alpha: float = 1.0, align: str = "left",
             bold: bool = False, halo: Color | None = None, halo_px: float = 2.0) -> float:
        """Escreve com a linha de base em `y`; `size` é a altura das maiúsculas. Devolve a largura."""
        width = text_width(text, size, bold)
        x -= {"left": 0.0, "center": width * 0.5, "right": width}[align]
        at_x, at_y = int(round(x)), int(round(y))
        if halo is not None:
            self._letters(at_x, at_y, _text_mask(text, float(size), bold, halo_px), halo, 0.85 * alpha)
        self._letters(at_x, at_y, _text_mask(text, float(size), bold, 0.0), color, alpha)
        return width

    def _letters(self, x: int, y: int, letters: tuple[np.ndarray, int, int], color: Color, alpha: float) -> None:
        mask, dx, dy = letters
        x, y = x + dx, y + dy
        left, top = max(-x, 0), max(-y, 0)
        part = mask[top:self.height - y if self.height > y else 0, left:self.width - x if self.width > x else 0]
        if part.size:
            self._blend(x + left, y + top, part, color, alpha)

    def stamp(self, layer: "Layer", alpha: float = 1.0) -> None:
        """Carimba uma camada já desenhada, no lugar dela."""
        x0, y0 = max(layer.x, 0), max(layer.y, 0)
        x1, y1 = min(layer.x + layer.width, self.width), min(layer.y + layer.height, self.height)
        if x0 >= x1 or y0 >= y1:
            return
        part = (slice(y0 - layer.y, y1 - layer.y), slice(x0 - layer.x, x1 - layer.x))
        here, paint, keep = self.rgb[y0:y1, x0:x1], layer.rgb[part], 1.0 - layer.cover[part] * np.float32(alpha)
        for c in range(3):
            here[..., c] = here[..., c] * keep + paint[..., c] * np.float32(alpha) + self.rounding

    def save(self, path: str) -> str:
        return write_png(path, self.rgb)


class Layer(Canvas):
    """Desenho em fundo transparente, para carimbar várias vezes sem refazer as contas. (`x`, `y`) é o canto dela na tela."""

    rounding = 0.0

    def __init__(self, x: int, y: int, width: int, height: int) -> None:
        self.x, self.y = int(x), int(y)
        self.rgb = np.zeros((int(height), int(width), 3), dtype=np.float32)       # cor já multiplicada pela cobertura
        self.cover = np.zeros((int(height), int(width)), dtype=np.float32)

    def _blend(self, x0: int, y0: int, mask: np.ndarray, color, alpha: float) -> None:
        super()._blend(x0, y0, mask, color, alpha)
        part = self.cover[y0:y0 + mask.shape[0], x0:x0 + mask.shape[1]]
        part += (1.0 - part) * mask * np.float32(alpha)


# ---------------------------------------------------------------------- PNG

PNG_HEAD = b"\x89PNG\r\n\x1a\n"


def _chunk(kind: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)


def _header(width: int, height: int) -> bytes:
    return _chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))


def _packed(rgb: np.ndarray) -> bytes:
    """Linhas comprimidas sem filtro: medido, nestes desenhos de cor chapada nenhum filtro do PNG deixa o arquivo menor."""
    h, w, _ = rgb.shape
    rows = np.zeros((h, w * 3 + 1), dtype=np.uint8)
    rows[:, 1:] = rgb.reshape(h, w * 3)
    return zlib.compress(rows.tobytes(), 7)


def write_png(path: str, rgb: np.ndarray) -> str:
    """Grava uma imagem (altura, largura, 3) de 8 bits."""
    data = np.ascontiguousarray(rgb, dtype=np.uint8)
    with open(path, "wb") as handle:
        handle.write(PNG_HEAD + _header(data.shape[1], data.shape[0]) + _chunk(b"IDAT", _packed(data)) + _chunk(b"IEND", b""))
    return path


def write_apng(path: str, frames: Iterable[tuple[np.ndarray, float]], loops: int = 0) -> str:
    """PNG animado: pares (imagem, segundos na tela). De cada quadro grava só o pedaço que mudou. `loops` 0 = sem fim.

    Quem não conhece APNG abre o arquivo como um PNG comum e vê o primeiro quadro.
    """
    with open(path, "wb") as handle:
        last: np.ndarray | None = None
        order = count = 0
        control = 0
        for rgb, seconds in frames:
            rgb = np.ascontiguousarray(rgb, dtype=np.uint8)
            h, w, _ = rgb.shape
            x0, y0, x1, y1 = 0, 0, w, h
            if last is None:
                handle.write(PNG_HEAD + _header(w, h))
                control = handle.tell()
                handle.write(_chunk(b"acTL", struct.pack(">II", 1, loops)))
            else:
                changed = np.any(rgb != last, axis=2)
                rows, cols = np.nonzero(changed.any(axis=1))[0], np.nonzero(changed.any(axis=0))[0]
                y0, y1 = (int(rows[0]), int(rows[-1]) + 1) if len(rows) else (0, 1)
                x0, x1 = (int(cols[0]), int(cols[-1]) + 1) if len(cols) else (0, 1)
            millis = min(max(int(round(seconds * 1000.0)), 1), 65535)
            handle.write(_chunk(b"fcTL", struct.pack(">IIIIIHHBB", order, x1 - x0, y1 - y0, x0, y0, millis, 1000, 0, 0)))
            data = _packed(rgb[y0:y1, x0:x1])
            if last is None:
                handle.write(_chunk(b"IDAT", data))
                order += 1
            else:
                handle.write(_chunk(b"fdAT", struct.pack(">I", order + 1) + data))
                order += 2
            last = rgb.copy()
            count += 1
        if last is None:
            raise ValueError("PNG animado precisa de pelo menos um quadro")
        handle.write(_chunk(b"IEND", b""))
        handle.seek(control)                               # só agora se sabe quantos quadros vieram
        handle.write(_chunk(b"acTL", struct.pack(">II", count, loops)))
    return path


def _unfilter(raw: bytes, width: int, height: int, step: int) -> np.ndarray:
    line = width * step
    data = np.frombuffer(raw, dtype=np.uint8).reshape(height, line + 1)
    out = np.zeros((height, line), dtype=np.uint8)
    above = np.zeros(line, dtype=np.uint8)
    for y in range(height):
        kind, row = int(data[y, 0]), data[y, 1:]
        if kind == 0:
            out[y] = row
        elif kind == 1:
            out[y] = np.cumsum(row.reshape(width, step), axis=0, dtype=np.uint8).ravel()
        elif kind == 2:
            out[y] = row + above
        else:
            # Média e Paeth dependem do pixel já refeito à esquerda: não dá para fazer a linha de uma vez
            now, up, src = bytearray(line), above.tobytes(), row.tobytes()
            for i in range(line):
                a = now[i - step] if i >= step else 0
                b = up[i]
                if kind == 3:
                    guess = (a + b) >> 1
                else:
                    c = up[i - step] if i >= step else 0
                    pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                    guess = a if pa <= pb and pa <= pc else (b if pb <= pc else c)
                now[i] = (src[i] + guess) & 255
            out[y] = np.frombuffer(bytes(now), dtype=np.uint8)
        above = out[y]
    return out.reshape(height, width, step)


def _chunks(path: str) -> Iterator[tuple[bytes, bytes]]:
    with open(path, "rb") as handle:
        data = handle.read()
    if data[:8] != PNG_HEAD:
        raise ValueError(f"{path}: nao e um PNG")
    at = 8
    while at < len(data):
        size, kind = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + size]
        if struct.unpack(">I", data[at + 8 + size:at + 12 + size])[0] != zlib.crc32(kind + body) & 0xFFFFFFFF:
            raise ValueError(f"{path}: pedaco {kind.decode('latin-1')} corrompido")
        yield kind, body
        at += 12 + size


def read_png(path: str) -> np.ndarray:
    """Lê um PNG de 8 bits (cinza, RGB ou RGBA, sem entrelaçado) como RGB. De um PNG animado, o primeiro quadro."""
    return next(iter(read_frames(path)))[0]


def read_frames(path: str) -> list[tuple[np.ndarray, float]]:
    """Quadros de um PNG, animado ou não: pares (imagem RGB inteira, segundos na tela)."""
    size, step = (0, 0), 3
    frames: list[tuple[np.ndarray, float]] = []
    region: tuple[int, int, int, int] | None = None
    seconds, body = 0.0, bytearray()

    def close() -> None:
        if not body:
            return
        w, h, x, y = region or (*size, 0, 0)
        part = _unfilter(zlib.decompress(bytes(body)), w, h, step)
        part = np.repeat(part[..., :1], 3, axis=2) if step < 3 else part[..., :3]
        full = frames[-1][0].copy() if frames else np.zeros((size[1], size[0], 3), dtype=np.uint8)
        full[y:y + h, x:x + w] = part
        frames.append((full, seconds))
        body.clear()

    for kind, data in _chunks(path):
        if kind == b"IHDR":
            width, height, bits, color, _pack, _filter, laced = struct.unpack(">IIBBBBB", data)
            if bits != 8 or color not in (0, 2, 4, 6) or laced:
                raise ValueError(f"{path}: este leitor so conhece PNG de 8 bits, cinza ou RGB, sem entrelacado")
            size, step = (width, height), {0: 1, 2: 3, 4: 2, 6: 4}[color]
        elif kind == b"fcTL":
            close()
            _order, w, h, x, y, num, den = struct.unpack(">IIIIIHH", data[:24])
            region, seconds = (w, h, x, y), num / float(den or 100)
        elif kind == b"IDAT":
            body.extend(data)
        elif kind == b"fdAT":
            body.extend(data[4:])
    close()
    return frames


def png_size(path: str) -> tuple[int, int]:
    """Largura e altura, sem abrir a imagem inteira."""
    with open(path, "rb") as handle:
        head = handle.read(24)
    if head[:8] != PNG_HEAD:
        raise ValueError(f"{path}: nao e um PNG")
    return struct.unpack(">II", head[16:24])
