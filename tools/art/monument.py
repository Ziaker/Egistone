"""Monuments from real museum pieces (tools/art/silhouettes/<name>/), placed in a scene.

Each silhouette folder holds data extracted from a CC0/public-domain photo (see silhouette.json "source"):
  outline  polygon of the piece, normalized so the longest side is 1
  holes    gaps through the piece (e.g. between Seth's scepter and body)
  lines    interior edges found on the photo
  tone.png light and shade of the photo inside the outline (255 = dark)
  crease.png dark creases (deepest shadows) of the photo
"""
from __future__ import annotations

import json
import os

import numpy as np
import cv2

from ink import poly_mask, imread

HERE = os.path.dirname(os.path.abspath(__file__))


class Silhouette:
    def __init__(self, name: str):
        d = os.path.join(HERE, "silhouettes", name)
        data = json.load(open(os.path.join(d, "silhouette.json"), encoding="utf-8"))
        self.name = name
        self.source = data["source"]
        self.license = data["license"]
        self.size = np.array(data["size"], np.float32)              # (w, h), longest side = 1
        self.outline = np.array(data["outline"], np.float32)
        self.holes = [np.array(h, np.float32) for h in data["holes"]]
        self.lines = [np.array(p, np.float32) for p in data["lines"]]
        self.tone = imread(os.path.join(d, "tone.png"), cv2.IMREAD_GRAYSCALE).astype(np.float32) / 255
        self.crease = imread(os.path.join(d, "crease.png"), cv2.IMREAD_GRAYSCALE).astype(np.float32) / 255

    @property
    def aspect(self) -> float:
        return float(self.size[1] / self.size[0])


class Placed:
    """A silhouette at a screen position: bottom-left anchor (x, y_base), width in pixels, optional mirror."""

    def __init__(self, sil: Silhouette, x: float, y_base: float, width: float, flip: bool = False):
        self.sil, self.flip = sil, flip
        self.scale = width / float(sil.size[0])
        self.width = width
        self.height = float(sil.size[1]) * self.scale
        self.x0 = x
        self.y0 = y_base - self.height

    def pts(self, p: np.ndarray) -> np.ndarray:
        q = np.asarray(p, np.float32).copy()
        if self.flip:
            q[:, 0] = self.sil.size[0] - q[:, 0]
        return np.stack([self.x0 + q[:, 0] * self.scale, self.y0 + q[:, 1] * self.scale], 1)

    def mask(self, h: int, w: int) -> np.ndarray:
        m = poly_mask(h, w, [self.pts(self.sil.outline)])
        for hole in self.sil.holes:
            m = m * (1 - poly_mask(h, w, [self.pts(hole)]))
        return np.clip(m, 0, 1)

    def _image(self, img: np.ndarray, h: int, w: int) -> np.ndarray:
        src = img[:, ::-1] if self.flip else img
        sh, sw = src.shape
        M = np.float32([[self.width / sw, 0, self.x0], [0, self.height / sh, self.y0]])
        return cv2.warpAffine(src, M, (w, h), flags=cv2.INTER_LINEAR, borderValue=0)

    def tone(self, h: int, w: int) -> np.ndarray:
        return self._image(self.sil.tone, h, w)

    def crease(self, h: int, w: int) -> np.ndarray:
        return self._image(self.sil.crease, h, w)

    def lines(self) -> list[np.ndarray]:
        return [self.pts(p) for p in self.sil.lines]

    def rim(self, h: int, w: int, toward: tuple[float, float], px: float) -> np.ndarray:
        """Band along the edges that face `toward` (a unit screen direction), `px` wide: where light wraps."""
        m = self.mask(h, w)
        M = np.float32([[1, 0, -toward[0] * px], [0, 1, -toward[1] * px]])
        shifted = cv2.warpAffine(m, M, (w, h), flags=cv2.INTER_LINEAR, borderValue=0)
        return np.clip(m - shifted, 0, 1)
