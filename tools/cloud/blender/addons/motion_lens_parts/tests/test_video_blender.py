"""O botão "Ler vídeo de referência": marcas na linha do tempo, página e o que ele não pode mexer. Roda no Blender."""
from __future__ import annotations

import os
import shutil
import sys
import tempfile
import unittest

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(os.path.dirname(HERE))]
sys.dont_write_bytecode = True

import motion_lens  # noqa: E402
import test_video as videos  # noqa: E402


class Button(videos.Videos):
    def setUp(self) -> None:
        self.scene = bpy.context.scene
        self.scene.timeline_markers.clear()
        self.scene.render.fps, self.scene.render.fps_base = 24, 1.0
        self.scene.frame_set(101)
        self.scene.motion_lens_output_dir = self.folder
        images = [videos.body(i // 2 / 10) for i in range(60)]
        images[6] = images[7] = images[26] = images[27] = images[46] = images[47] = videos.shards(4)
        self.path = self.make(images, fps=30)

    def marks(self) -> dict[str, int]:
        return {m.name: m.frame for m in self.scene.timeline_markers}

    def test_marks_follow_the_scene_rate(self) -> None:
        self.scene.timeline_markers.new("minha", frame=7)
        self.assertEqual(bpy.ops.motionlens.read_video(filepath=self.path), {'FINISHED'})
        marks = self.marks()
        self.assertEqual(marks.pop("minha"), 7)
        self.assertEqual(list(marks), ["REF 1", "REF 2", "REF 3", "REF 4 rasgo", *(f"REF {i}" for i in range(5, 11)), "REF volta"])
        self.assertEqual([marks[k] for k in ("REF 1", "REF 4 rasgo", "REF volta")], [101, 101 + round(6 / 30 * 24), 101 + 16])
        self.assertEqual(self.scene.frame_current, 101)

        bpy.ops.motionlens.read_video(filepath=self.path)                    # a leitura nova troca as marcas da anterior
        self.assertEqual(len(self.marks()), 12)
        bpy.ops.motionlens.clear()
        self.assertEqual(self.marks(), {"minha": 7})

    def test_page_and_no_marks(self) -> None:
        data = motion_lens.read_video(self.path, marks=False)
        self.assertEqual((data["marks"], self.marks()), (0, {}))
        self.assertTrue(os.path.isfile(data["page"]) and data["page"].startswith(os.path.abspath(self.folder)))

    def test_a_bad_file_says_why(self) -> None:
        with self.assertRaisesRegex(RuntimeError, "Nao existe"):
            bpy.ops.motionlens.read_video(filepath=os.path.join(self.folder, "nada.mp4"))


if __name__ == "__main__":
    motion_lens.register()
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(Button))
    sys.stdout.flush()
    os._exit(0 if result.wasSuccessful() else 1)
