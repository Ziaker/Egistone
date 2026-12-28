"""Auditoria do extrator de pose de vídeo, com um OpenCV e um MediaPipe de mentira que têm só a interface de hoje."""
from __future__ import annotations

from contextlib import nullcontext
import importlib.util
import json
import os
import sys
import tempfile
from types import ModuleType, SimpleNamespace
import unittest
from unittest import mock

_TOOL = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools", "extract_video_pose.py")


def load_tool():
    spec = importlib.util.spec_from_file_location("extract_video_pose", _TOOL)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def fake_modules(people: list[bool]) -> dict:
    """Um vídeo com um quadro por item: True se há alguém nele."""
    left = list(enumerate(people))
    cap = SimpleNamespace(isOpened=lambda: True, get=lambda _p: 30.0, release=lambda: None,
                          read=lambda: (True, left.pop(0)) if left else (False, None))
    cv2 = ModuleType("cv2")
    cv2.CAP_PROP_FPS, cv2.COLOR_BGR2RGB, cv2.VideoCapture, cv2.cvtColor = 5, 4, lambda _path: cap, lambda frame, _code: frame

    def detect(image, _ms):
        index, seen = image.data
        return SimpleNamespace(pose_world_landmarks=[[SimpleNamespace(x=float(index), y=0.0, z=0.0)] * 33] if seen else [])

    mp, tasks, python = ModuleType("mediapipe"), ModuleType("mediapipe.tasks"), ModuleType("mediapipe.tasks.python")
    mp.Image, mp.ImageFormat, mp.tasks = (lambda image_format, data: SimpleNamespace(data=data)), SimpleNamespace(SRGB=1), tasks
    python.BaseOptions = SimpleNamespace
    python.vision = SimpleNamespace(
        PoseLandmarkerOptions=SimpleNamespace, RunningMode=SimpleNamespace(VIDEO=1),
        PoseLandmarker=SimpleNamespace(create_from_options=lambda _o: nullcontext(SimpleNamespace(detect_for_video=detect))))
    tasks.python = python
    return {"cv2": cv2, "mediapipe": mp, "mediapipe.tasks": tasks, "mediapipe.tasks.python": python}


class ExtractVideoPose(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.out, self.model = os.path.join(folder.name, "pose.json"), os.path.join(folder.name, "modelo.task")
        with open(self.model, "wb") as handle:
            handle.write(b"modelo")

    def test_every_frame_of_the_video_keeps_its_place(self):
        """O MediaPipe de hoje não tem mais `solutions`; e quadro sem ninguém entra vazio, no começo ou no meio."""
        people = [False, False, True, False, True]
        with mock.patch.dict(sys.modules, fake_modules(people)):
            load_tool().main(["v.mp4", "-o", self.out, "--model", self.model])
        with open(self.out, encoding="utf-8") as handle:
            found = [item["landmarks"] for item in json.load(handle)["landmarks_per_frame"]]
        self.assertEqual([bool(item) for item in found], people)
        self.assertEqual(found[4][0]["x"], 4.0)

    def test_video_without_people_says_so(self):
        with mock.patch.dict(sys.modules, fake_modules([False, False])), self.assertRaisesRegex(SystemExit, "Nenhuma pessoa"):
            load_tool().main(["v.mp4", "-o", self.out, "--model", self.model])
        self.assertFalse(os.path.exists(self.out))


if __name__ == "__main__":
    unittest.main()
