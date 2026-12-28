"""Guarda e lê um clipe em .npz, para medir sem abrir o Blender."""
from __future__ import annotations

import json
from typing import Any

import numpy as np

from .clip import Clip, View


def save(path: str, clip: Clip) -> str:
    """Grava ossos, câmera e, se houver, a malha de cada quadro."""
    head = {"fps": clip.fps, "names": clip.names, "parents": [int(p) for p in clip.parents], "chains": {k: list(v) for k, v in clip.chains.items()}, "roles": clip.roles,
            "first": clip.first, "size": clip.size, "name": clip.name, "contract": clip.contract}
    data: dict[str, Any] = {"heads": clip.heads.astype(np.float32), "tails": clip.tails.astype(np.float32)}
    if clip.turns is not None:
        data["turns"] = clip.turns.astype(np.float32)
    if clip.view is not None:
        data["camera"] = clip.view.matrix
        head["view"] = [clip.view.width, clip.view.height, clip.view.fixed]
    if clip.mesh is not None:
        rows = [clip.mesh(i) for i in range(clip.count)]
        data |= {"verts": np.stack([r[0] for r in rows]).astype(np.float32), "tris": rows[0][1], "owner": rows[0][2]}
    np.savez_compressed(path, head=json.dumps(head, ensure_ascii=False), **data)
    return path


def load(path: str) -> Clip:
    with np.load(path, allow_pickle=False) as data:
        head, arrays = json.loads(str(data["head"])), {k: data[k] for k in data.files if k != "head"}
    view = View(arrays["camera"], *head["view"]) if "camera" in arrays else None
    mesh = None
    if "verts" in arrays:
        verts, tris, owner = arrays["verts"], arrays["tris"], arrays["owner"]
        mesh = lambda i: (verts[i].astype(float), tris, owner)                                      # noqa: E731
    return Clip(head["fps"], head["names"], head["parents"], arrays["heads"], arrays["tails"], arrays.get("turns"), {k: tuple(v) for k, v in head["chains"].items()},
                head["roles"], head["first"], view, mesh, head["size"], head["name"], head["contract"])
