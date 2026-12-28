"""Vídeo de um lançamento, ou de dois lado a lado, em velocidade normal e devagar. MP4 com o ffmpeg; sem ele, PNG animado."""
from __future__ import annotations

from functools import lru_cache
import math
import os
import shutil
import subprocess
from typing import Iterator, Sequence

import numpy as np

from .evidence_draw import BG, GRID, INK, PANEL, SOFT, Shot, paint_details, paint_finger, paint_place, paint_trail, pose, slots_of
from .evidence_view import AFTER, BEFORE, DRAW_FPS, Look, View, frame_name, number, signed
from .mathx import norm
from .raster import Canvas, Layer, mix, write_apng
from .track import MotionTrack


FPS = 60
WIDTH, HEIGHT = 1280, 960                  # o maior tamanho da área das cartas
BAR = 64                                   # faixa de baixo: quadro, linha do tempo e velocidade
LEAD_S, TAIL_S, HOLD_S = 0.45, 0.20, 0.60  # arraste mostrado, assentamento mostrado e pausa no fim
GHOSTS = 3                                 # quadros anteriores do jogo que ainda se veem, cada vez mais fracos


def _speed_label(speed: float) -> str:
    return "velocidade normal" if abs(speed - 1.0) < 1e-6 else f"{number(speed * 100.0)}% da velocidade"


class Film:
    """O vídeo de um ou dois lançamentos lado a lado, alinhados pelo instante de soltar."""

    def __init__(self, tracks: Sequence[MotionTrack], titles: Sequence[str], looks: Sequence[Look], slots, width: int) -> None:
        self.tracks, self.titles, self.looks = tracks, titles, looks
        base = [View(track, None, look) for track, look in zip(tracks, looks)]
        self.rates = [view.track.fps for view in base]     # quadros por segundo de cada gravação, como a folha os conta
        self.clock = max(base, key=lambda view: view.ms(len(view.track) - 1)) if max(self.rates) <= 1.05 * min(self.rates) else None
        self.slots = [slots_of(view.track, slots) for view in base]
        self.lead = min(max(-view.ms(0) / 1000.0 for view in base), LEAD_S)
        self.contact = max(view.ms(view.contact) for view in base) / 1000.0
        self.end = min(self.contact + TAIL_S, max(view.ms(len(view.track) - 1) for view in base) / 1000.0)
        seen = []
        for view in base:
            part = (view.track.t - view.track.release_time >= -self.lead - 1e-6) & (view.track.t - view.track.release_time <= self.end + 1e-6)
            seen += [view.track.silhouettes[i] for i in np.nonzero(part)[0]]
        seen = np.concatenate(seen)
        lo, hi = seen.min(axis=0) - 24.0, seen.max(axis=0) + 24.0
        gap = 12 * (len(tracks) - 1)
        self.scale = min((width - gap) / len(tracks) / (hi[0] - lo[0]), width * HEIGHT / WIDTH / (hi[1] - lo[1]))
        self.center = 0.5 * (lo + hi)
        self.w, self.h = (int((hi[k] - lo[k]) * self.scale) // 2 * 2 for k in range(2))
        self.back = Canvas((self.w * len(tracks) + gap + 1) // 2 * 2, self.h + BAR, BG)
        self.panels = [(k * (self.w + 12), 0, self.w, self.h) for k in range(len(tracks))]
        self.text = max(self.back.width / 80.0, 12.0)
        for view, panel, places in zip(base, self.panels, self.slots):
            paint_place(self._shot(self.back, panel), view.track, -1, places)

    def _shot(self, canvas: Canvas, panel) -> Shot:
        return Shot(canvas.view(*panel), self.center, self.scale)

    def frames(self, speeds: Sequence[float]) -> Iterator[tuple[np.ndarray, float]]:
        """Pares (imagem, segundos na tela). O trecho lento desenha as poses entre um quadro e outro, em vez de repetir quadros."""
        for speed in speeds:
            views = [
                View(track, None, look, None if speed >= 1.0 and track.fps <= FPS * 1.05 else FPS / speed)
                for track, look in zip(self.tracks, self.looks)
            ]
            trail = self.back.copy()                       # o caminho só cresce: fica pintado de um quadro para o outro
            shots = [self._shot(trail, panel) for panel in self.panels]

            # A mesma pose volta como fantasma nos quadros seguintes: guardada, ela não é desenhada de novo. Cabe o dobro das que
            # estão em uso, porque a mais velha delas volta quando todas as outras já passaram
            @lru_cache(maxsize=2 * len(views) * (GHOSTS * math.ceil(DRAW_FPS / min(self.rates) / speed) + 1))
            def drawn(k: int, i: int) -> Layer:
                return pose(shots[k], views[k], i)

            count = int(math.ceil((self.lead + self.end) * FPS / speed - 1e-6))
            last = 0.0
            for n in range(count + 1):
                now = min(n * speed / FPS - self.lead, self.end)
                for shot, view, places, rate in zip(shots, views, self.slots, self.rates):
                    if view.track.camera.moving:           # a câmera anda: o fundo é o deste quadro, e o caminho volta por cima
                        paint_place(shot, view.track, self._sample(view, now), places)
                    self._draw_way(shot, view, 0.0 if view.track.camera.moving else last, now, rate)
                canvas = trail.copy()
                for k, (view, panel) in enumerate(zip(views, self.panels)):
                    self._draw_card(self._shot(canvas, panel), view, now, self.rates[k], lambda i, k=k: drawn(k, i))
                    x, y, size = panel[0], panel[1], self.text
                    canvas.disc((x + size * 1.6, y + size * 1.9), size * 0.45, view.look.color)
                    canvas.text(x + size * 2.5, y + size * 2.4, self.titles[k], size, INK, bold=True, halo=PANEL)
                self._draw_bar(canvas, now, speed)
                last = max(now, 0.0)
                yield canvas.rgb, (1.0 / FPS if n < count else HOLD_S)

    @staticmethod
    def _sample(view: View, when: float) -> int:
        """Amostra que está na tela em `when`, em segundos contados do instante de soltar."""
        return max(int(np.searchsorted(view.track.t - view.track.release_time, when + 1e-6, side="right")) - 1, 0)

    def _draw_way(self, shot: Shot, view: View, last: float, now: float, rate: float) -> None:
        """Pedaço do caminho entre dois quadros do vídeo, com um ponto em cada quadro do jogo."""
        if now <= 0.0:
            return
        a, b = self._sample(view, last), self._sample(view, now)
        shot.canvas.line(shot.at(view.track.px[a:b + 1]), 1.6, mix(PANEL, view.look.color, 0.65))
        for k in range(math.ceil(last * rate - 1e-6), math.floor(now * rate + 1e-6) + 1):
            shot.canvas.disc(shot.at(view.track.px[self._sample(view, k / rate)]), 3.0, view.look.color)

    def _draw_card(self, shot: Shot, view: View, now: float, rate: float, drawn) -> None:
        tr = view.track
        i = self._sample(view, now)
        for k in range(GHOSTS, 0, -1):
            was = self._sample(view, now - k / rate)
            if norm(tr.px[was] - tr.px[i]) > 2.0:
                shot.canvas.stamp(drawn(was), 0.32 - 0.08 * k)
        paint_trail(shot, view, i)
        shot.canvas.stamp(drawn(i))
        paint_details(shot, view, i)
        if view.has_finger:
            paint_finger(shot.canvas, shot.at(tr.finger[min(i, tr.cut - 1)]), 34.0 * shot.scale, lifted=now > 1e-6)

    def _draw_bar(self, canvas: Canvas, now: float, speed: float) -> None:
        size, y = self.text, self.h + BAR * 0.5
        # Duas gravações em taxas diferentes não têm um número de quadro que valha para as duas
        frame = f"{signed(now * 1000.0)} ms" if self.clock is None else frame_name(self.clock.flight(self._sample(self.clock, now)))
        left, right = size * 7.5, canvas.width - size * 14.0
        canvas.text(size, y + size * 0.5, frame, size, INK, bold=True)
        canvas.text(canvas.width - size, y + size * 0.5, _speed_label(speed), size, INK, bold=True, align="right")

        def at(when: float) -> float:
            return left + (when + self.lead) / (self.lead + self.end) * (right - left)

        canvas.line([[left, y], [right, y]], 3.0, GRID)
        canvas.line([[left, y], [at(now), y]], 3.0, SOFT)
        for when, label in ((0.0, "soltou"), (self.contact, "contato")):
            canvas.rect(at(when) - 1.0, y - 9.0, at(when) + 1.0, y + 9.0, INK)
            canvas.text(at(when), y + 11.0 + size * 0.85, label, size * 0.75, SOFT, align="center")
        canvas.disc((at(now), y), 6.0, INK)


def write_video(
    tracks: MotionTrack | Sequence[MotionTrack], path: str, speeds: Sequence[float] = (1.0, 0.25), titles: Sequence[str] | None = None,
    looks: Sequence[Look] | None = None, slots=None,
) -> tuple[str, str]:
    """Vídeo de um lançamento, ou de dois lado a lado, pela câmera do jogo: em velocidade normal e depois devagar.

    Os fantasmas são os três quadros anteriores do jogo, e cada ponto do caminho é um quadro. Devolve (caminho, tipo):
    "mp4" em H.264 quando o ffmpeg existe, ou "apng", um PNG animado menor, quando não.
    """
    return make_video([tracks] if isinstance(tracks, MotionTrack) else list(tracks), path, speeds, titles, looks, slots)[:2]


def make_video(items: list[MotionTrack], path: str, speeds, titles, looks, slots) -> tuple[str, str, int, int]:
    """O mesmo de `write_video`, com a largura e a altura do que foi gravado."""
    if not 1 <= len(items) <= 2:
        raise ValueError("O video mostra um lancamento, ou dois lado a lado")
    looks = looks or ([AFTER] if len(items) == 1 else [BEFORE, AFTER])
    titles = titles or ([items[0].name] if len(items) == 1 else [look.name for look in looks])
    tool = shutil.which("ffmpeg")
    if tool:
        film = Film(items, titles, looks, slots, WIDTH)
        if _encode(tool, path, film.back.width, film.back.height, film.frames(speeds)):
            return path, "mp4", film.back.width, film.back.height
    path = os.path.splitext(path)[0] + ".png"
    film = Film(items, titles, looks, slots, WIDTH // 2)
    return write_apng(path, film.frames(speeds)), "apng", film.back.width, film.back.height


def _encode(tool: str, path: str, width: int, height: int, frames: Iterator[tuple[np.ndarray, float]]) -> bool:
    """Manda os quadros direto para o ffmpeg, sem guardar nenhum em disco nem na memória. Falso = ele não conseguiu."""
    command = [
        tool, "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{width}x{height}", "-r", str(FPS), "-i", "-",
        "-an", "-vf", "scale=out_color_matrix=bt709:out_range=tv", "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-pix_fmt", "yuv420p",
        "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-movflags", "+faststart", path,
    ]
    hidden = getattr(subprocess, "CREATE_NO_WINDOW", 0)     # no Windows, sem abrir um terminal por cima do Blender
    with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, creationflags=hidden) as process:
        try:
            for rgb, seconds in frames:
                for _ in range(max(int(round(seconds * FPS)), 1)):
                    process.stdin.write(rgb.data)
        except OSError:                                     # o ffmpeg morreu no meio: quem diz é o código de saída
            pass
        process.communicate()
    return process.returncode == 0
