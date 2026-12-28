"""Câmera do jogo: do mundo (Z para cima) para os pixels que o jogador vê, e de volta."""
from __future__ import annotations

from dataclasses import dataclass, replace
import math
from typing import Any

import numpy as np

from .mathx import quat_exp, quat_to_matrix


# Mundo do Godot (Y para cima) para o do Blender (Z para cima). Os eixos do próprio objeto não mudam.
Y_TO_Z = np.array([[1.0, 0.0, 0.0], [0.0, 0.0, -1.0], [0.0, 1.0, 0.0]])


@dataclass(frozen=True)
class Camera:
    """Colunas de `basis`: direita, cima e para trás. `half` é a tangente de meia largura da tela.

    Câmera parada: `origin` (3,) e `basis` (3, 3). Em movimento: uma por amostra, (N, 3) e (N, 3, 3).
    """

    origin: np.ndarray
    basis: np.ndarray
    half: float
    screen: tuple[int, int] = (1080, 1920)

    @property
    def moving(self) -> bool:
        return np.ndim(self.origin) == 2

    def at_sample(self, i: int) -> "Camera":
        return replace(self, origin=self.origin[i], basis=self.basis[i]) if self.moving else self

    def _to_local(self, points) -> np.ndarray:
        p = np.asarray(points, dtype=np.float64)
        if not self.moving:
            return (p - self.origin) @ self.basis
        o, b = self.origin, self.basis
        while o.ndim < p.ndim:
            o, b = o[:, None], b[:, None]
        return np.einsum("...i,...ij->...j", p - o, b)

    def project(self, points) -> tuple[np.ndarray, np.ndarray]:
        """Pixels e distância da câmera. Câmera em movimento: o primeiro eixo de `points` é o das amostras."""
        local = self._to_local(points)
        depth = -local[..., 2]
        k = self.scale(depth)
        px = np.stack((self.screen[0] * 0.5 + local[..., 0] * k, self.screen[1] * 0.5 - local[..., 1] * k), axis=-1)
        return px, depth

    def scale(self, depth) -> np.ndarray:
        """Quantos pixels vale 1 metro a essa distância."""
        return self.screen[0] * 0.5 / (self.half * np.maximum(np.asarray(depth, dtype=np.float64), 1e-6))

    def unproject(self, px, depth) -> np.ndarray:
        px, depth = np.asarray(px, dtype=np.float64), np.asarray(depth, dtype=np.float64)
        k = self.scale(depth)
        local = np.stack(((px[..., 0] - self.screen[0] * 0.5) / k, (self.screen[1] * 0.5 - px[..., 1]) / k, -depth), axis=-1)
        if not self.moving:
            return local @ self.basis.T + self.origin
        return np.einsum("...ij,...j->...i", self.basis, local) + self.origin

    def to_dict(self) -> dict[str, Any]:
        """Formato do JSON de gesto (câmera parada), em Z para cima."""
        cam = self.at_sample(0)
        return {
            "pos": cam.origin.tolist(),
            "base": cam.basis.T.ravel().tolist(),
            "fov": math.degrees(2.0 * math.atan(self.half)),
            "fov_eixo": "largura",
        }


def camera_from_dict(data: dict[str, Any], screen: tuple[int, int], y_up: bool) -> Camera:
    """`base` traz os eixos X, Y e Z da câmera, em sequência. `fov_eixo`: "largura" ou "altura"."""
    turn = Y_TO_Z if y_up else np.eye(3)
    basis = np.array(data["base"], dtype=np.float64).reshape(3, 3).T
    basis = basis / np.linalg.norm(basis, axis=0)
    half = math.tan(math.radians(float(data["fov"])) * 0.5)
    if data.get("fov_eixo", "largura") == "altura":
        half *= screen[0] / float(screen[1])
    return Camera(turn @ np.array(data["pos"], dtype=np.float64), turn @ basis, half, screen)


def magispelll(tilt: float = 37.0, away: float = 1.15) -> Camera:
    """Visão "Inclinada" do Magispelll: a das gravações antigas, que não trazem a câmera."""
    a = math.radians(-tilt)
    basis = np.array([[1.0, 0.0, 0.0], [0.0, math.cos(a), -math.sin(a)], [0.0, math.sin(a), math.cos(a)]])
    half = math.tan(math.radians(18.0))
    depth = 8.2 * away
    look = np.array([0.0, (960.0 - 1390.0) / 540.0 * half * depth, -depth])
    origin = np.array([0.0, 0.0, 3.55]) - basis @ look
    return Camera(Y_TO_Z @ origin, Y_TO_Z @ basis, half)


def reprojection_error(camera: Camera, pos, px) -> float:
    """Maior distância, em pixels, entre onde a câmera põe os pontos e onde o jogo os gravou."""
    got, _depth = camera.project(pos)
    return float(np.max(np.linalg.norm(got - np.asarray(px, dtype=np.float64), axis=-1)))


def find_camera(pos, px, guess: Camera) -> tuple[Camera, float]:
    """A câmera parada que explica os pixels, sem saber de onde ela olha. Um chute só para em um mínimo errado: tenta em volta da cena toda."""
    best = fit_camera(pos, px, guess)
    if best[1] <= 0.5:
        return best
    pos, px = np.asarray(pos, dtype=np.float64), np.asarray(px, dtype=np.float64)
    pick = np.linspace(0, len(pos) - 1, min(len(pos), 60)).astype(int)
    middle, seen = pos.mean(axis=0), px.mean(axis=0)
    wide = float(np.sqrt(np.mean(np.sum((pos - middle) ** 2, axis=1))))
    on_screen = max(float(np.sqrt(np.mean(np.sum((px - seen) ** 2, axis=1)))), 1e-6)
    away = wide * guess.screen[0] * 0.5 / (guess.half * on_screen)           # a distância em que a cena teria esse tamanho na tela
    tries = []
    for high in (10.0, 35.0, 60.0, 85.0):
        for turn in range(0, 360, 45):
            a, b = math.radians(high), math.radians(turn)
            back = np.array([math.cos(a) * math.sin(b), -math.cos(a) * math.cos(b), math.sin(a)])
            right = np.array([math.cos(b), math.sin(b), 0.0])
            camera = replace(guess, origin=middle + back * away, basis=np.stack((right, np.cross(back, right), back), axis=1))
            tries.append(fit_camera(pos[pick], px[pick], camera, steps=12))
    for camera, _error in sorted(tries, key=lambda item: item[1])[:4]:
        found = fit_camera(pos, px, camera)
        if found[1] < best[1]:
            best = found
        if best[1] <= 0.5:
            break
    return best


def fit_camera(pos, px, guess: Camera | None = None, steps: int = 60) -> tuple[Camera, float]:
    """Descobre a câmera pelos pares mundo-tela da própria gravação. Devolve a câmera e o maior erro em pixels."""
    pos, px = np.asarray(pos, dtype=np.float64), np.asarray(px, dtype=np.float64)
    cam = guess or magispelll()
    if len(pos) > 400:
        pick = np.linspace(0, len(pos) - 1, 400).astype(int)
        pos, px = pos[pick], px[pick]

    def moved(p: np.ndarray) -> Camera:
        return Camera(cam.origin + p[:3], quat_to_matrix(quat_exp(p[3:6])) @ cam.basis, cam.half * math.exp(p[6]), cam.screen)

    def residual(c: Camera) -> np.ndarray:
        with np.errstate(all="ignore"):
            got, depth = c.project(pos)
        # Ponto atrás da câmera conta como erro grande, mas finito
        return np.where((depth > 1e-3)[:, None], got - px, 1e4).ravel()

    damp = 1e-3
    err = residual(cam)
    for _ in range(steps):
        jac = np.empty((len(err), 7))
        for k in range(7):
            p = np.zeros(7)
            p[k] = 1e-6
            jac[:, k] = (residual(moved(p)) - err) / 1e-6
        a = jac.T @ jac
        try:
            delta = np.linalg.solve(a + damp * np.diag(np.diag(a) + 1e-9), -jac.T @ err)
        except np.linalg.LinAlgError:
            break
        if np.all(np.isfinite(delta)) and abs(delta[6]) < 3.0:         # abertura 20 vezes maior de uma vez: passo perdido, tenta um menor
            trial = moved(delta)
            new = residual(trial)
        else:
            trial, new = cam, err
        if new @ new < err @ err:
            done = err @ err - new @ new < 1e-14
            cam, err, damp = trial, new, damp * 0.3
            if done:
                break
        else:
            damp *= 6.0
            if damp > 1e9:
                break
    return cam, reprojection_error(cam, pos, px)
