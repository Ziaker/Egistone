"""Abre um vídeo com o ffmpeg: as medidas dele, quadros pequenos para medir e quadros grandes para mostrar."""
from __future__ import annotations

from dataclasses import dataclass
import json
import os
import shutil
import subprocess
from typing import Iterator, Sequence

import numpy as np


Box = tuple[int, int, int, int]              # x, y, largura e altura, em pixels do vídeo
LONGEST_S = 60.0                             # trecho mais longo que se lê de uma vez
PIXELS = 8000                                # tamanho da cópia pequena: os blocos dela ainda separam um pé de uma perna
DETAIL = 80000                               # a cópia em que ainda se veem as lascas de um rasgo
BLOCK = 5                                    # lado de um bloco da cópia pequena
FASTEST = 60


@dataclass(frozen=True)
class Clip:
    """Um trecho de vídeo a uma taxa constante. O quadro `i` aparece em `start + i / fps`."""

    path: str
    width: int
    height: int
    fps: float
    start: float
    seconds: float

    def source(self) -> list[str]:
        """O trecho, do jeito que o ffmpeg o abre: ele vai direto ao começo, sem ler o que vem antes."""
        ahead = 0.25 / self.fps                                              # o arredondamento do tempo não pode pular o primeiro quadro
        return ["-ss", f"{max(self.start - ahead, 0.0):.6f}", "-t", f"{self.seconds:.6f}", "-i", self.path, "-map", "0:v:0"]

    def filters(self, box: Box | None, size: tuple[int, int] | None) -> str:
        parts = [f"fps={self.fps:.6f}:start_time=0:round=near"]
        if box:
            parts.append("crop={2}:{3}:{0}:{1}".format(*box))
        if size:
            parts.append("scale={}:{}:flags=area".format(*size))
        return ",".join(parts)


def _tool(name: str) -> str:
    found = shutil.which(name)
    if not found:
        raise RuntimeError(f"Nao achei o {name}: ler video precisa do ffmpeg instalado e no PATH (https://ffmpeg.org)")
    return found


def run(command: Sequence[str], data: bytes | None = None) -> bytes:
    """Roda o ffmpeg sem abrir terminal. O que ele reclama vira a mensagem do erro."""
    hidden = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    done = subprocess.run(command, input=data, stdin=None if data is not None else subprocess.DEVNULL, capture_output=True, creationflags=hidden, check=False)
    if done.returncode:
        said = done.stderr.decode("utf-8", "replace").strip().splitlines()
        raise ValueError(f"O ffmpeg nao conseguiu ler: {said[-1] if said else 'sem explicacao'}")
    return done.stdout


def _rate(text: str) -> float:
    top, _bar, low = str(text or "0").partition("/")
    return float(top) / float(low or 1) if float(low or 1) else 0.0


def open_clip(path: str, start: float = 0.0, end: float | None = None) -> Clip:
    """Mede o vídeo. O trecho vai de `start` a `end`, em segundos."""
    path = os.path.abspath(path)
    if not os.path.isfile(path):
        raise ValueError(f"Nao existe: {path}")
    said = run([_tool("ffprobe"), "-v", "error", "-select_streams", "v:0", "-of", "json", "-show_entries",
                "stream=width,height,avg_frame_rate,r_frame_rate,duration,sample_aspect_ratio:stream_side_data=rotation:format=duration", path])
    data = json.loads(said or b"{}")
    if not data.get("streams"):
        raise ValueError(f"Nao ha video em {path}")
    stream = data["streams"][0]
    width, height = int(stream["width"]), int(stream["height"])
    turned = next((int(item["rotation"]) for item in stream.get("side_data_list", ()) if "rotation" in item), 0)
    if turned % 180:                                                        # celular em pé: o ffmpeg já entrega girado
        width, height = height, width
    average, nominal = _rate(stream.get("avg_frame_rate")), _rate(stream.get("r_frame_rate"))
    fps = average if abs(average - nominal) < 0.02 * max(nominal, 1.0) else max(average, min(nominal, FASTEST))
    whole = float(stream.get("duration") or data.get("format", {}).get("duration") or 0.0)
    if fps <= 0.0 or whole <= 0.0:
        raise ValueError(f"{path} nao diz a taxa de quadros ou a duracao: nao da para medir o ritmo")
    start, stop = round(start * fps) / fps, whole if end is None else min(round(end * fps) / fps, whole)
    if not 0.0 <= start < stop:
        raise ValueError(f"O trecho pedido, de {start:g} a {stop:g} s, nao cabe no video, que tem {whole:.2f} s")
    if stop - start > LONGEST_S + 1.0 / fps:
        raise ValueError(f"O trecho tem {stop - start:.0f} s e a leitura vai ate {LONGEST_S:.0f} s de cada vez: escolha com --from e --to")
    return Clip(path, width, height, fps, start, stop - start)


def small_size(width: float, height: float, pixels: int = PIXELS) -> tuple[int, int]:
    """O tamanho da cópia pequena, em blocos inteiros."""
    scale = min((pixels / (width * height)) ** 0.5, 1.0)
    return max(round(width * scale / BLOCK), 3) * BLOCK, max(round(height * scale / BLOCK), 3) * BLOCK


def read(clip: Clip, box: Box | None = None, size: tuple[int, int] | None = None) -> np.ndarray:
    """Todos os quadros do trecho, (quadros, altura, largura, 3), no tamanho pedido ou no da cópia pequena."""
    size = size or small_size(*(box[2:] if box else (clip.width, clip.height)))
    raw = run([_tool("ffmpeg"), "-v", "error", *clip.source(), "-vf", clip.filters(box, size), "-f", "rawvideo", "-pix_fmt", "rgb24", "-"])
    frames = np.frombuffer(raw, np.uint8)
    each = size[0] * size[1] * 3
    if len(frames) < 2 * each:
        raise ValueError(f"O trecho de {clip.path} tem menos de dois quadros")
    return frames[: len(frames) // each * each].reshape(-1, size[1], size[0], 3)


def grays(clip: Clip, box: Box | None = None) -> Iterator[np.ndarray]:
    """Os quadros em cinza e com mais detalhe, um de cada vez: o trecho inteiro nesse tamanho não caberia na memória."""
    size = small_size(*(box[2:] if box else (clip.width, clip.height)), DETAIL)
    command = [_tool("ffmpeg"), "-v", "error", *clip.source(), "-vf", clip.filters(box, size), "-f", "rawvideo", "-pix_fmt", "gray", "-"]
    hidden = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    with subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, creationflags=hidden) as job:
        while len(raw := job.stdout.read(size[0] * size[1])) == size[0] * size[1]:
            yield np.frombuffer(raw, np.uint8).reshape(size[1], size[0])
