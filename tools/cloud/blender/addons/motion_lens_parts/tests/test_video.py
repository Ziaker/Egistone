"""Leitura do ritmo de um vídeo, contra vídeos feitos aqui, em que se sabe a resposta de cada quadro."""
from __future__ import annotations

import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))
sys.dont_write_bytecode = True

from motion_lens_parts.video.clip import open_clip  # noqa: E402
from motion_lens_parts.video.rhythm import read_rhythm  # noqa: E402
from motion_lens_parts.video.summary import compare, compare_text, to_data, to_text  # noqa: E402

W, H = 320, 240
_Y, _X = np.mgrid[0:H, 0:W].astype(np.float32)
ROOM = np.stack([90 + 25 * np.sin(_X / 17 + k) * np.cos(_Y / 23) + 20 * (_Y > 170) for k in range(3)], -1)


def soft(distance) -> np.ndarray:
    return np.clip(0.5 - distance, 0, 1)[..., None]


def bar(image, x: float, y: float, angle: float, long: float = 34, thick: float = 9, color=(235, 225, 210)) -> np.ndarray:
    c, s = math.cos(angle), math.sin(angle)
    u, v = (_X - x) * c + (_Y - y) * s, -(_X - x) * s + (_Y - y) * c
    mask = soft(np.maximum(np.abs(u) - long, np.abs(v) - thick))
    return image * (1 - mask) + np.array(color, np.float32) * mask


def body(phase: float, room=ROOM, x: float = 160) -> np.ndarray:
    """Um boneco de quatro peças que balança; `phase` de 0 a 1 é uma volta."""
    a = 2 * math.pi * phase
    out = bar(room, x + 30 * math.sin(a), 120, 1.57, 30, 13, (150, 60, 60))
    out = bar(out, x + 30 * math.sin(a) + 34 * math.cos(a), 95 + 10 * math.sin(2 * a), 0.8 * math.sin(a + 0.6), 28, 8)
    return bar(out, x + 20 * math.sin(a) - 30 * math.cos(a), 160, 0.5 + 0.7 * math.cos(a), 30, 8, (60, 90, 200))


def shards(seed: int) -> np.ndarray:
    """O boneco em lascas: muitas peças finas onde não havia nada."""
    rng, out = np.random.default_rng(seed), ROOM
    for _ in range(26):
        out = bar(out, rng.uniform(80, 240), rng.uniform(60, 185), rng.uniform(-0.5, 0.5), rng.uniform(12, 30), rng.uniform(1.2, 2.6))
    return out


def blurred(image, reach: int = 20) -> np.ndarray:
    return np.mean([np.roll(image, k, 1) for k in range(-reach, reach + 1)], 0)


class Videos(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if not (shutil.which("ffmpeg") and shutil.which("ffprobe")):
            raise unittest.SkipTest("sem ffmpeg no PATH")
        cls.folder = tempfile.mkdtemp(prefix="ml video ação ")
        cls.addClassCleanup(shutil.rmtree, cls.folder, ignore_errors=True)

    def make(self, images, fps: float = 24, crf: int = 18, name: str = "v.mp4", extra: tuple[str, ...] = ()) -> str:
        path = os.path.join(self.folder, f"{self._testMethodName}_{name}")
        raw = b"".join(np.clip(i, 0, 255).astype(np.uint8).tobytes() for i in images)
        high, wide = images[0].shape[:2]
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{wide}x{high}", "-r", str(fps), "-i", "-", *extra, "-c:v", "libx264",
                        "-crf", str(crf), "-pix_fmt", "yuv420p", path], input=raw, check=True)
        return path

    def read(self, path: str, box=None, start: float = 0.0, end: float | None = None) -> dict:
        clip = open_clip(path, start, end)
        return to_data(clip, read_rhythm(clip, box))

    def kinds(self, shot: dict) -> list[tuple[str, int, int]]:
        return [(e["kind"], e["first"], e["last"]) for e in shot["events"]]


class Rhythm(Videos):
    def test_twos_and_the_cycle(self) -> None:
        for crf in (18, 34):                                                 # a compressão forte não inventa nem perde desenho
            shot, = self.read(self.make([body(i // 2 / 10) for i in range(60)], crf=crf, name=f"{crf}.mp4"))["shots"]
            self.assertEqual([d["hold"] for d in shot["drawings"]], [2] * 30, crf)
            self.assertEqual(shot["cycle"]["drawings"], 10)
            self.assertEqual([(p["frames_per_drawing"], p["drawings_per_s"], p["cycle_s"]) for p in shot["sections"]], [(2.0, 12.0, 0.833)])
            self.assertEqual(shot["events"], [])

    def test_24_turned_into_30_still_reads_24(self) -> None:
        shot, = self.read(self.make([body(int(i * 24 / 30) / 12) for i in range(60)], fps=30))["shots"]
        self.assertEqual((len(shot["drawings"]), shot["cycle"]["drawings"], len(shot["sections"])), (48, 12, 1))
        self.assertAlmostEqual(shot["sections"][0]["drawings_per_s"], 24, delta=0.6)

    def test_slow_motion_is_the_same_cycle(self) -> None:
        shot, = self.read(self.make([body(i / 10) for i in range(30)] + [body(i // 4 / 10) for i in range(80)]))["shots"]
        self.assertEqual(shot["cycle"]["drawings"], 10)
        self.assertEqual([round(p["frames_per_drawing"]) for p in shot["sections"]], [1, 4])
        self.assertEqual(shot["sections"][1]["frame"], 30)

    def test_what_does_not_repeat_has_no_cycle(self) -> None:
        shot, = self.read(self.make([body(0.6 * i / 30, x=60 + 6 * i) for i in range(30)]))["shots"]
        self.assertIsNone(shot["cycle"])

    def test_a_held_pose(self) -> None:
        shot, = self.read(self.make([body(i / 24) for i in range(10)] + [body(10 / 24)] * 12 + [body(i / 24) for i in range(11, 20)]))["shots"]
        self.assertEqual(self.kinds(shot), [("parada", 10, 10)])
        self.assertAlmostEqual(shot["events"][0]["lasts_s"], 0.5, places=3)

    def test_a_still_video(self) -> None:
        data = self.read(self.make([ROOM] * 20))
        self.assertEqual([len(s["drawings"]) for s in data["shots"]], [1])
        self.assertIn("Imagem parada", to_text(data))


class Events(Videos):
    def test_torn_soft_and_jump_are_told_apart(self) -> None:
        """No lugar mais rápido, três desenhos possíveis: lascas, desfoque e a peça só mais longe."""
        far = bar(bar(ROOM, 200, 60, 0.2, 30, 13, (150, 60, 60)), 90, 180, 1.2, 28, 8)
        for kind, image in (("rasgo", shards(3)), ("macio", blurred(body(9.5 / 24), 26)), ("salto", far)):
            for turned in (False, True):                                     # vale para os dois lados
                images = [body(i / 24) for i in range(9)] + [image] + [body(i / 24) for i in range(10, 20)]
                shot, = self.read(self.make([i[:, ::-1] if turned else i for i in images], name=f"{kind}{turned}.mp4"))["shots"]
                self.assertEqual(self.kinds(shot), [(kind, 9, 9)], (kind, turned))

    def test_a_smear_of_two_drawings_at_60(self) -> None:
        images = [body(i / 48) for i in range(40)]
        images[20:22] = [shards(1), shards(1)[:, np.r_[4:W, 0:4]]]
        shot, = self.read(self.make(images, fps=60))["shots"]
        self.assertEqual(self.kinds(shot), [("rasgo", 20, 21)])

    def test_plain_motion_has_no_events(self) -> None:
        for fps, turn in ((24, 24), (30, 16), (60, 40)):
            shot, = self.read(self.make([body(i / turn) for i in range(2 * turn)], fps=fps, name=f"{fps}.mp4"))["shots"]
            self.assertEqual(self.kinds(shot), [], fps)

    def test_a_cut_is_not_a_flash(self) -> None:
        other = np.stack([60 + 120 * ((_X // 24 + _Y // 30) % 2)] * 3, -1)
        cut = self.read(self.make([body(i / 24) for i in range(14)] + [body(i / 24, other) for i in range(14)], name="corte.mp4"))
        self.assertEqual([s["frame"] for s in cut["shots"]], [0, 14])
        images = [body(i / 24) for i in range(28)]
        images[14] = 250 - 0.05 * images[14]
        flash, = self.read(self.make(images, name="clarao.mp4"))["shots"]
        self.assertEqual(self.kinds(flash), [("clarao", 14, 14)])
        images[14] = 0.05 * body(14 / 24)
        dark, = self.read(self.make(images, name="escuro.mp4"))["shots"]
        self.assertEqual(self.kinds(dark), [("escuro", 14, 14)])

    def test_shake_and_a_travelling_camera(self) -> None:
        def moved(i: int, dx: int) -> np.ndarray:
            return np.roll(body(i / 40), dx, 1)
        shake, = self.read(self.make([moved(i, (6 if i % 2 else -6) if 10 <= i < 18 else 0) for i in range(28)], name="tremor.mp4"))["shots"]
        self.assertEqual([e["kind"] for e in shake["events"]], ["tremor"])
        self.assertAlmostEqual(shake["events"][0]["first"], 10, delta=1)
        pan, = self.read(self.make([moved(i, 4 * i) for i in range(24)], name="pan.mp4"))["shots"]
        self.assertNotIn("tremor", [e["kind"] for e in pan["events"]])
        self.assertAlmostEqual(np.median([d.get("camera", (0, 0))[0] for d in pan["drawings"][1:]]), 4 / W, delta=0.006)


class Area(Videos):
    def test_it_measures_where_things_move(self) -> None:
        wide = np.concatenate([ROOM, ROOM], 1)
        images = []
        for i in range(36):
            image = wide.copy()
            image[:, W:] = body(i / 12)
            image[4:24, 4:60] = 255 if i < 18 else 0                          # a marca d'água pula uma vez
            images.append(image)
        shot, = self.read(self.make(images))["shots"]
        self.assertGreaterEqual(shot["area"][0], W)
        self.assertEqual((shot["cycle"]["drawings"], shot["events"], shot["other_areas"]), (12, [], []))

    def test_a_piece_of_the_video(self) -> None:
        path = self.make([body(i / 12) for i in range(48)])
        whole, piece = self.read(path)["shots"][0], self.read(path, start=1.0, end=1.5)["shots"][0]
        self.assertEqual((piece["frame"], piece["end_frame"], len(piece["drawings"])), (24, 35, 12))
        self.assertAlmostEqual(piece["drawings"][5]["changed"], whole["drawings"][29]["changed"], delta=0.05)

    def test_a_phone_video_lying_on_its_side(self) -> None:
        path = self.make([body(i / 12) for i in range(24)], name="deitado.mp4")
        turned = os.path.join(self.folder, "em_pe.mp4")
        done = subprocess.run(["ffmpeg", "-v", "error", "-y", "-display_rotation", "90", "-i", path, "-c", "copy", turned], capture_output=True)
        if done.returncode:
            self.skipTest("este ffmpeg não grava a rotação")
        clip = open_clip(turned)
        self.assertEqual((clip.width, clip.height), (H, W))
        self.assertEqual(self.read(turned)["shots"][0]["cycle"]["drawings"], 12)


class Compare(Videos):
    def test_same_motion_other_start_and_other_speed(self) -> None:
        def turn(offset: int, torn: bool, each: int = 1) -> list[np.ndarray]:
            one = [body((i + offset) / 16) for i in range(16)]
            if torn:
                one[(9 - offset) % 16] = shards(5)
            return [one[i // each % 16] for i in range(48 * each)]
        reference = self.read(self.make(turn(0, True), name="a.mp4"))
        same = compare(reference, self.read(self.make(turn(5, True), name="b.mp4")))
        self.assertGreater(same["alike"], 0.95)
        self.assertEqual([(e["kind"], e["found"]) for e in same["events"]], [("rasgo", True)])
        self.assertEqual((same["extra"], same["seconds"][0]), ([], same["seconds"][1]))
        slow = compare(reference, self.read(self.make(turn(5, False, 2), name="c.mp4")))
        self.assertAlmostEqual(slow["seconds"][1] / slow["seconds"][0], 2.0, places=2)
        self.assertEqual([e["found"] for e in slow["events"]], [False])
        self.assertIn("FALTA no seu", compare_text(slow))


class Command(Videos):
    def ml(self, *args: str) -> tuple[int, str, str]:
        done = subprocess.run([sys.executable, "-X", "utf8", os.path.join(HERE, "..", "ml.py"), "video", *args], capture_output=True, text=True, encoding="utf-8")
        return done.returncode, done.stdout, done.stderr

    def test_page_json_and_journal(self) -> None:
        images = [body(i / 12) for i in range(24)]
        images[5] = images[17] = shards(2)
        path, out = self.make(images), os.path.join(self.folder, "página nova")
        code, text, err = self.ml(path, "--with", path, "--out", out, "--journal", os.path.join(self.folder, "d.jsonl"))
        self.assertEqual((code, err), (0, ""))
        self.assertIn("rasgo no desenho 6", text)
        with open(os.path.join(out, "video.json"), encoding="utf-8") as handle:
            data = json.load(handle)
        self.assertEqual((data["schema"], data["compare"]["events"][0]["found"]), ("motion-lens.video", True))
        with open(os.path.join(out, "index.html"), encoding="utf-8") as handle:
            page = handle.read()
        import re
        for name in re.findall(r'(?:src|href)="([^"#:]+)"', page):
            self.assertTrue(os.path.getsize(os.path.join(out, name)) > 0, name)
        self.assertEqual(page.count('class="d"'), 12)
        self.assertTrue(os.path.getsize(os.path.join(self.folder, "d.jsonl")))

    def test_errors_are_clear(self) -> None:
        path, text = self.make([body(i / 12) for i in range(12)]), os.path.join(self.folder, "texto.mp4")
        with open(text, "w", encoding="utf-8") as handle:
            handle.write("isto não é um vídeo")
        for args, word in (
            (("nada.mp4",), "Nao existe"), ((text,), "ffmpeg nao conseguiu ler"), ((path, "--from", "9"), "nao cabe no video"), ((path, "--area", "1,2,3"), "X,Y,LARGURA,ALTURA"),
            ((path, "--area", "300,0,100,100"), "nao cabe no video, que tem 320x240"), ((path, "--with-area", "0,0,50,50"), "precisa de --with"),
        ):
            code, _out, err = self.ml(*args)
            self.assertEqual(code, 3, args)
            self.assertIn(word, err)
            self.assertNotIn("Traceback", err)


if __name__ == "__main__":
    unittest.main(verbosity=2)
