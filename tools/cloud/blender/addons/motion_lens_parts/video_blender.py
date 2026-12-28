"""Lê um vídeo de referência pelo painel: abre a página dos desenhos e põe na linha do tempo uma marca em cada desenho."""
from __future__ import annotations

import os
from typing import Any

import bpy

from .common import _ensure_output_dir
from .video.clip import open_clip
from .video.page import write_page
from .video.rhythm import read_rhythm
from .video.summary import KINDS, to_data, to_text


MARK = "REF "                                 # começo do nome das marcas: é por ele que uma leitura nova troca as da anterior
MOST_MARKS = 200


def clear_video_marks(scene=None) -> int:
    """Tira da linha do tempo as marcas de um vídeo lido. As do usuário ficam."""
    scene = scene or bpy.context.scene
    mine = [m for m in scene.timeline_markers if m.name.startswith(MARK)]
    for mark in mine:
        scene.timeline_markers.remove(mark)
    return len(mine)


def place_video_marks(data: dict[str, Any], scene=None, at: int | None = None) -> int:
    """Uma marca por desenho da tomada que tem mais: os de uma volta, se ela se repete. A primeira cai no quadro `at` ou no atual."""
    scene = scene or bpy.context.scene
    clear_video_marks(scene)
    shot = max(data["shots"], key=lambda s: len(s["drawings"]))
    count = shot["cycle"]["drawings"] + 1 if shot["cycle"] else len(shot["drawings"])        # a volta fecha no primeiro desenho da seguinte
    chosen = shot["drawings"][: min(count, MOST_MARKS)]
    what = {i: KINDS[e["kind"]][0] for e in reversed(shot["events"]) for i in range(e["first"], e["last"] + 1)}
    rate = scene.render.fps / scene.render.fps_base
    start = scene.frame_current if at is None else at
    for i, drawing in enumerate(chosen):
        name = "volta" if shot["cycle"] and i == shot["cycle"]["drawings"] else " ".join(filter(None, (str(i + 1), what.get(i))))
        scene.timeline_markers.new(MARK + name, frame=start + round((drawing["frame"] - shot["frame"]) / data["fps"] * rate))
    return len(chosen)


def read_video(path: str, start: float = 0.0, end: float | None = None, area: tuple[int, int, int, int] | None = None, marks: bool = True,
               folder: str = "", scene=None) -> dict[str, Any]:
    """Lê o vídeo, grava a página e devolve as medidas, com `page` (o caminho dela) e `marks` (quantas marcas pôs)."""
    scene = scene or bpy.context.scene
    clip = open_clip(bpy.path.abspath(path), start, end)
    data = to_data(clip, read_rhythm(clip, area))
    stem = "".join(c if c.isalnum() or c in "-_" else "_" for c in os.path.splitext(os.path.basename(clip.path))[0])[:60]
    data["page"] = write_page([(clip, data)], folder or os.path.join(_ensure_output_dir(scene), f"video_{stem}"))
    data["marks"] = place_video_marks(data, scene) if marks else 0
    return data


class ML_OT_read_video(bpy.types.Operator):
    bl_idname = "motionlens.read_video"
    bl_label = "Ler video de referencia"
    bl_description = ("Mede o ritmo de um video: quanto dura cada desenho, onde o movimento se repete e em que desenhos ha rasgo, borrao ou clarao. "
                      "Abre a pagina com os desenhos e poe uma marca em cada um, a partir do quadro atual")
    bl_options = {'UNDO'}

    filepath: bpy.props.StringProperty(name="Arquivo", subtype='FILE_PATH')
    filter_glob: bpy.props.StringProperty(default="*.mp4;*.mov;*.webm;*.mkv;*.avi;*.gif;*.m4v", options={'HIDDEN'})
    start: bpy.props.FloatProperty(name="Do segundo", default=0.0, min=0.0, description="Onde comecar a ler")
    end: bpy.props.FloatProperty(name="Ao segundo", default=0.0, min=0.0, description="Onde parar; 0 le ate o fim. Cada leitura vai ate 60 s")
    marks: bpy.props.BoolProperty(name="Marcas na linha do tempo", default=True, description="Troca as marcas da leitura anterior; as suas ficam")
    open_page: bpy.props.BoolProperty(name="Abrir a pagina", default=True, description="Mostra o video e os desenhos no navegador")

    def invoke(self, context, event):
        context.window_manager.fileselect_add(self)
        return {'RUNNING_MODAL'}

    def execute(self, context):
        context.window_manager.progress_begin(0, 1)
        try:
            data = read_video(self.filepath, self.start, self.end or None, marks=self.marks, scene=context.scene)
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}
        finally:
            context.window_manager.progress_end()
        print(to_text(data))
        shot = max(data["shots"], key=lambda s: len(s["drawings"]))
        turn = f", ciclo de {shot['cycle']['drawings']}" if shot["cycle"] else ""
        self.report({'INFO'}, f"{len(shot['drawings'])} desenhos{turn}, {data['marks']} marcas. Pagina: {data['page']}")
        if self.open_page and not bpy.app.background:
            bpy.ops.wm.path_open(filepath=data["page"])
        return {'FINISHED'}
