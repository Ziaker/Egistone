"""Gestos e gravador: o que a lista cobre, a mão imitada, as gravações do jogo e o gravador em GDScript.

    python -X utf8 test_throw_gestures.py                                       tudo em Python puro
    ML_GODOT=<godot.exe> python -X utf8 test_throw_gestures.py                  e também ml_gravador.gd e o exemplo de GRAVAR.md
    ML_GODOT=... ML_JOGO=<projeto do Magispelll> python -X utf8 test_throw_...  e também o jogo de verdade, que só é lido
"""
from __future__ import annotations

from dataclasses import replace
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PARTS = os.path.dirname(HERE)
sys.path.insert(0, os.path.dirname(PARTS))

from motion_lens_parts.throw import track as track_module  # noqa: E402
from motion_lens_parts.throw import mathx  # noqa: E402
from motion_lens_parts.throw.camera import Y_TO_Z, magispelll  # noqa: E402
from motion_lens_parts.throw.gestures import (  # noqa: E402
    DRAG_LIFT, FLICK_WINDOW, SCREEN, Gesture, aim, drag_track, hand_point, load_gestures, record_game, save_gestures, standard_gestures,
)
from motion_lens_parts.throw.result import Take  # noqa: E402
from motion_lens_parts.throw.synth import SLOTS, make_throw  # noqa: E402
from motion_lens_parts.throw.track import gesture_velocity, load_tracks, save_tracks  # noqa: E402


CAMERA = magispelll()
SLOT_PX = CAMERA.project(np.array(SLOTS))[0]
GAME = os.path.join(HERE, "dados", "giro_varios_gestos.json")      # gravado com o rastro, pelo caminho de hoje
NINE = os.path.join(HERE, "dados", "giro_jogo.json")               # os 9 de sempre, gravados antes do gravador existir
WHIRL_S = 0.52 / 1.5                                               # quanto dura o voo do Giro no jogo
PROJECT = os.path.join(HERE, "godot_gravador")
GODOT, MAGISPELLL = os.environ.get("ML_GODOT", ""), os.environ.get("ML_JOGO", "")


def turn_between(a, b) -> float:
    return abs(float(mathx.wrap_deg(mathx.angle_deg(b) - mathx.angle_deg(a))))


class Coverage(unittest.TestCase):
    """A lista cobre o que o criador mandou testar, nos três slots, e só com gestos que o jogo aceita."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.levels = {level: standard_gestures(level) for level in ("padrao", "rapido", "completo")}
        cls.pull = {g.name: np.array(drag_track(g).meta["flick"]) for g in cls.levels["completo"]}

    def of_slot(self, slot: int, *families: str) -> list[Gesture]:
        return [g for g in self.levels["completo"] if g.slot == slot and (not families or g.family in families)]

    def test_every_family_in_every_slot(self) -> None:
        self.assertEqual([len(v) for v in self.levels.values()], [9, 75, 503])
        for level in ("rapido", "completo"):
            found = {(g.family, g.slot) for g in self.levels[level]}
            wanted = {(f, s) for f in ("padrao", "mao", "mesa", "slot", "parado", "pausa", "gancho", "oposto", "toque") for s in range(3)}
            self.assertEqual(found, wanted, level)
            self.assertEqual(len({g.name for g in self.levels[level]}), len(self.levels[level]))

    def test_from_many_places_of_hand_and_table(self) -> None:
        for slot in range(3):
            hand = {round(g.end[0]) for g in self.of_slot(slot, "mao", "oposto") if g.end[1] > 1420.0}
            table = np.array(sorted({(round(g.end[0]), round(g.end[1])) for g in self.of_slot(slot) if g.end[1] <= 1420.0}))
            cards = {round(g.start[0]) for g in self.of_slot(slot)}
            self.assertGreaterEqual((len(hand), len(cards)), (10, 3))
            self.assertGreaterEqual(len(table), 30)
            self.assertLess(table[:, 0].min(), 200)
            self.assertGreater(table[:, 0].max(), 850)

    def test_force_goes_from_zero_to_full_without_gaps(self) -> None:
        for slot in range(3):
            force = np.unique([np.linalg.norm(self.pull[g.name]) for g in self.of_slot(slot)])
            self.assertEqual(force[0], 0.0)
            self.assertAlmostEqual(force[-1], 1.0, 9)
            self.assertLess(np.diff(force).max(), 0.20)

    def test_every_heading_weak_and_strong(self) -> None:
        for slot in range(3):
            pulls = np.array([self.pull[g.name] for g in self.of_slot(slot)])
            force, heading = mathx.norm(pulls), mathx.angle_deg(pulls)
            for label, lo, hi in (("cima", -100, -80), ("diagonal esq", -145, -105), ("diagonal dir", -75, -35), ("quase lateral esq", -180, -150),
                                  ("quase lateral dir", -30, 0)):
                some = force[(heading >= lo) & (heading <= hi) & (force > 0.12)]
                with self.subTest(slot=slot, heading=label):
                    self.assertGreaterEqual(len(some), 20)
                    self.assertLess(some.min(), 0.16)
                    self.assertGreater(some.max(), 0.99)

    def test_hard_cases(self) -> None:
        for slot in range(3):
            with self.subTest("solta em cima do slot, parado e de passagem", slot=slot):
                over = self.of_slot(slot, "slot")
                self.assertEqual(len(over), 5)
                for g in over:
                    self.assertLess(mathx.norm(np.array(g.end) + DRAG_LIFT - SLOT_PX[slot]), 1.0)
                self.assertEqual(sum(np.linalg.norm(self.pull[g.name]) == 0.0 for g in over), 1)
            with self.subTest("para antes de soltar", slot=slot):
                waits = {g.pause_s: float(np.linalg.norm(self.pull[g.name])) for g in self.of_slot(slot, "pausa")}
                self.assertLess(min(waits), 0.04)
                self.assertEqual([v for k, v in waits.items() if k > FLICK_WINDOW], [0.0, 0.0])
                self.assertEqual(sorted(waits.values(), reverse=True), [waits[k] for k in sorted(waits)])
            with self.subTest("muda de direcao no fim", slot=slot):
                hooks = [np.array(g.keys)[:3, 1:] for g in self.of_slot(slot, "gancho")]
                self.assertEqual(len(hooks), 7)
                self.assertGreater(min(turn_between(k[1] - k[0], k[2] - k[1]) for k in hooks), 45.0)
            with self.subTest("puxa para o lado oposto ao slot", slot=slot):
                against = self.of_slot(slot, "oposto")
                self.assertGreater(len(against), 50)
                for g in against:
                    self.assertLess(self.pull[g.name][0] * (SLOT_PX[slot][0] - g.end[0]), 0.0, g.name)

    def test_the_game_accepts_every_gesture(self) -> None:
        for g in self.levels["completo"]:
            path = np.array(g.keys)[:, 1:]
            with self.subTest(g.name):
                self.assertTrue(np.all(path > 0.0) and np.all(path < SCREEN))
                self.assertEqual(aim(g), g.slot)
                self.assertRegex(g.name, rf"^Giro_.+_{g.slot}$")

    def test_unknown_level_is_refused(self) -> None:
        with self.assertRaisesRegex(ValueError, "Existem: padrao, rapido, completo"):
            standard_gestures("tudo")


class File(unittest.TestCase):
    """A lista que o jogo lê."""

    def test_round_trip(self) -> None:
        gestures = standard_gestures("rapido")
        with tempfile.TemporaryDirectory() as folder:
            back = load_gestures(save_gestures(os.path.join(folder, "gestos.json"), gestures))
        self.assertEqual(len(back), len(gestures))
        for a, b in zip(gestures, back):
            np.testing.assert_allclose(b.keys, a.keys, atol=1e-12)
            self.assertEqual({**b.to_dict(), "dedo": 0}, {**a.to_dict(), "dedo": 0})
            np.testing.assert_allclose([b.pause_s, b.turn_s], [a.pause_s, a.turn_s], atol=1e-12)

    def test_wrong_files_are_refused(self) -> None:
        with self.assertRaisesRegex(ValueError, "nao e uma lista de gestos"):
            load_gestures(NINE)
        with self.assertRaisesRegex(ValueError, "'dedo' precisa de 3 pontos"):
            Gesture.from_dict({"nome": "Giro_x_1", "slot": 1, "dedo": [[0.0, 1.0, 2.0], [1.0, 3.0, 4.0]]})


class Missing(unittest.TestCase):
    """O que falta é dito pelo nome, e não pelo erro cru do sistema."""

    def test_godot_or_game_not_found(self) -> None:
        with self.assertRaisesRegex(FileNotFoundError, "Godot: Z:/nada/godot.exe"):
            record_game([], "x.json", PARTS, "Z:/nada/godot.exe")
        with self.assertRaisesRegex(FileNotFoundError, "project.godot na pasta do jogo: Z:/nada"):
            record_game([], "x.json", "Z:/nada", sys.executable)


class Said(unittest.TestCase):
    """O que o Godot disse decide se a gravação vale: um erro de script no meio não derruba o jogo, que termina com 0."""

    WANTED = [Gesture(f"Giro_x_{k}", k, hand_point(3), (540.0, 1300.0), 0.2) for k in (0, 1)]

    def record(self, said: str, names=("Giro_x_0", "Giro_x_1"), code: int = 0, wanted=None):
        """record_game com um Godot de mentira, que grava estes nomes e diz isto."""
        def play(command, **_options):
            save_tracks(command[-1].partition("=")[2], {n: replace(make_throw(), name=n) for n in names})
            return subprocess.CompletedProcess(command, code, said)

        with tempfile.TemporaryDirectory() as folder, mock.patch.object(subprocess, "run", play):
            with open(os.path.join(folder, "project.godot"), "w", encoding="utf-8"):
                pass
            return record_game(wanted or self.WANTED, os.path.join(folder, "nova", "pasta", "x.json"), folder, sys.executable)

    def test_a_clean_run(self) -> None:
        self.assertEqual(set(self.record("FIM: 2 gestos, 0 com problema")), {"Giro_x_0", "Giro_x_1"})
        self.record("WARNING: Motion Lens: em 'Giro_x_0' o jogo parou o tempo por 3 quadros")

    def test_a_script_error_is_not_a_recording(self) -> None:
        for said in ("SCRIPT ERROR: Invalid access to property '_ages'", "ERROR: Motion Lens: a tela passou para outra camera"):
            with self.assertRaisesRegex(RuntimeError, re.escape(said)):
                self.record(f"{said}\nFIM: 2 gestos, 0 com problema")

    def test_a_gesture_that_vanished(self) -> None:
        with self.assertRaisesRegex(RuntimeError, "nao gravou 1 de 2 gestos: Giro_x_1"):
            self.record("FIM: 2 gestos, 0 com problema", names=("Giro_x_0",))

    def test_the_cause_comes_first(self) -> None:
        long = "PROBLEMA em Giro_vazio_1: o dedo nao pegou carta nenhuma\n" + "Giro_y forca 0.400\n" * 40 + "FIM: 41 gestos, 1 com problema"
        with self.assertRaises(RuntimeError) as caught:
            self.record(long, code=1)
        self.assertIn("PROBLEMA em Giro_vazio_1", str(caught.exception))
        self.assertNotIn("forca 0.400", str(caught.exception))
        self.assertIn("nao confie nele", str(caught.exception))

    def test_what_cannot_be_recorded_is_refused_before_playing(self) -> None:
        with self.assertRaisesRegex(ValueError, "Nome repetido na lista de gestos: Giro_x_0"):
            self.record("", wanted=[self.WANTED[0], self.WANTED[0]])
        with self.assertRaisesRegex(ValueError, "e isto e uma pasta"):
            record_game(self.WANTED, HERE, PARTS, sys.executable)
        with self.assertRaisesRegex(ValueError, "pelo menos 1 quadro"):
            record_game(self.WANTED, "x.json", PARTS, sys.executable, fps=0)

    def test_impossible_gestures(self) -> None:
        good = {"name": "Giro_x_1", "slot": 1, "start": (540.0, 1700.0), "end": (540.0, 1200.0), "drag_s": 0.2}
        for bad, words in (({"drag_s": 0.0}, "durar mais que zero"), ({"drag_s": -1.0}, "durar mais que zero"), ({"pause_s": -0.1}, "pausa nao pode ser negativa"),
                           ({"slot": 7}, "slot precisa ser 0, 1 ou 2"), ({"hand": 0}, "a mao tem de 1 a 8"), ({"end": (float("nan"), 0.0)}, "nao e numero"),
                           ({"turn": (500.0, 1500.0), "turn_s": 0.3}, "cair dentro do arraste"), ({"turn": (500.0, 1500.0)}, "cair dentro do arraste")):
            with self.subTest(bad), self.assertRaisesRegex(ValueError, words):
                Gesture(**{**good, **bad})


class Hand(unittest.TestCase):
    """O arraste imitado: contínuo, o mesmo em qualquer taxa e igual ao do jogo."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.gestures = standard_gestures("rapido")

    def test_same_as_the_recorded_game(self) -> None:
        """Se a mão do jogo mudar, uma gravação nova derruba este teste: é hora de ajustar gestures.py."""
        for name, take in load_tracks(GAME).items():
            mine, c = drag_track(Gesture.from_dict(take.meta["pedido"])), take.cut
            with self.subTest(name):
                self.assertEqual(len(mine), c)
                np.testing.assert_allclose(mine.t, take.t[:c], atol=1e-6)
                self.assertLess(mathx.norm(mine.px - take.px[:c]).max(), 0.01)
                self.assertLess(mathx.angle_between_quats(mine.quats, take.quats[:c]).max(), 0.01)
                self.assertLess(np.abs(mine.base - take.base[:c]).max(), 1e-5)
                self.assertLess(np.abs(mine.corpo - take.corpo[:c]).max() + np.abs(mine.bend - take.bend[:c]).max(), 1e-4)
                # O que a mão entrega ao voo: o puxão, a velocidade da carta na tela e a do giro
                np.testing.assert_allclose(mine.meta["flick"], take.meta["flick"], atol=1e-5)
                np.testing.assert_allclose(mine.meta["drift"], take.meta["drift"], atol=0.05)
                self.assertAlmostEqual(mine.meta["twirl"], take.meta["twirl"], 4)

    def test_same_as_the_nine_older_takes(self) -> None:
        takes = load_tracks(NINE)
        for g in standard_gestures("padrao"):
            mine, take = drag_track(g), takes[g.name]
            self.assertEqual(len(mine), take.cut)
            self.assertLess(mathx.norm(mine.finger - take.finger[:take.cut]).max(), 0.01, g.name)
            self.assertLess(mathx.norm(mine.px - take.px[:take.cut]).max(), 0.01, g.name)

    def test_nothing_jumps(self) -> None:
        for g in self.gestures:
            track, keys = drag_track(g), np.array(g.keys)
            legs = np.diff(keys, axis=0)
            # Por toque ninguém puxa a carta: ela só sobe um pouco na mão, a menos de 200 px/s
            fast = 80.0 if g.tap else max(np.hypot(dx, dy) / dt for dt, dx, dy in legs if dt > 0.0)     # px/s do dedo
            step = mathx.norm(np.diff(track.px, axis=0)) * 60.0
            with self.subTest(g.name):
                self.assertTrue(np.all(np.abs(np.diff(track.t) - 1.0 / 60.0) < 1e-9))
                self.assertAlmostEqual(track.t[-1], g.release_s, delta=1.0 / 60.0)
                # No começo a carta corre da mão até o dedo; depois disso não passa muito dele
                self.assertLess(step[6:].max(initial=0.0), 1.6 * fast + 60.0)
                self.assertLess(np.degrees(mathx.norm(mathx.rotation_steps(track.quats))).max(), 14.0)
                self.assertLess(np.abs(np.diff(track.size)).max(), 0.03)
                self.assertLess(max(np.abs(np.diff(track.corpo, axis=0)).max(), np.abs(np.diff(track.bend)).max()), 0.17)

    def test_frame_rate_only_changes_the_lag(self) -> None:
        """A carta segue o dedo com o atraso do jogo, que é de quadros: ao soltar, a diferença entre taxas cabe em um quadro."""
        for g in self.gestures:
            if g.tap:
                continue
            legs = np.diff(np.array(g.keys), axis=0)
            fast = max(np.hypot(dx, dy) / dt for dt, dx, dy in legs if dt > 0.0)
            ends = {fps: drag_track(g, fps) for fps in (30, 60, 240)}
            for fps in (30, 60):
                with self.subTest(g.name, fps=fps):
                    self.assertAlmostEqual(ends[fps].t[-1], ends[240].t[-1], delta=1.0 / fps)
                    self.assertLess(mathx.norm(ends[fps].px[-1] - ends[240].px[-1]), fast / fps + 1.0)

    def test_waiting_brings_the_card_to_rest(self) -> None:
        by_name = {g.name: g for g in standard_gestures("completo")}
        for name in ("Giro_calmo_2", "Giro_pausa_300ms_1", "Giro_slot_parado_0"):
            track = drag_track(by_name[name])
            self.assertLess(mathx.norm(gesture_velocity(track)), 1.0, name)
            self.assertLess(np.linalg.norm(track.meta["drift"]), 1.0, name)
            self.assertEqual(track.meta["flick"], [0.0, 0.0], name)

    def test_a_tap_has_no_finger_and_no_force(self) -> None:
        g = next(g for g in self.gestures if g.tap)
        track = drag_track(g)
        self.assertIsNone(track.finger)
        self.assertEqual((track.meta["flick"], track.meta["twirl"]), ([0.0, 0.0], 0.0))

    def test_a_flick_shorter_than_a_frame(self) -> None:
        with self.assertRaisesRegex(ValueError, "cabe em um quadro a 30 FPS"):
            drag_track(Gesture("Giro_x_1", 1, hand_point(3), (540.0, 1300.0), 0.03), fps=30)

    def test_no_card_under_the_finger(self) -> None:
        with self.assertRaisesRegex(ValueError, "nao ha carta da mao"):
            drag_track(Gesture("Giro_x_1", 1, (540.0, 300.0), (540.0, 900.0), 0.2))


class Recording(unittest.TestCase):
    """As gravações do jogo que acompanham o add-on: inteiras, exatas e com o rastro no lugar."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.takes = load_tracks(GAME)

    def test_covers_easy_and_hard(self) -> None:
        self.assertEqual({t.meta["familia"] for t in self.takes.values()}, {"padrao", "toque", "gancho", "pausa", "oposto", "slot", "mesa"})
        self.assertEqual([n for n, t in self.takes.items() if t.meta["mira_forcada"]], [])

    def test_no_hole_and_no_repeated_frame(self) -> None:
        for name, take in self.takes.items():
            with self.subTest(name):
                np.testing.assert_allclose(np.diff(take.t), 1.0 / 60.0, atol=1e-9)
                self.assertAlmostEqual(take.release_time, Gesture.from_dict(take.meta["pedido"]).release_s, 6)
                air = slice(take.cut - 1, Take(take).contact + 1)
                moved = np.abs(np.diff(take.pos[air], axis=0)).max(1) + np.abs(np.diff(take.base[air], axis=0)).max((1, 2))
                self.assertGreater(moved.min(), 1e-4)

    def test_ends_exactly_on_the_slot(self) -> None:
        for name, take in self.takes.items():
            self.assertEqual(np.abs(take.pos[-1] - take.goal_pos).max(), 0.0, name)
            self.assertEqual(np.abs(take.base[-1] - take.goal_base).max(), 0.0, name)
            np.testing.assert_allclose(take.goal_pos, SLOTS[take.meta["slot"]], atol=1e-6)
            np.testing.assert_allclose(take.corpo[-1], 1.0, atol=1e-5)

    def test_stays_on_the_screen(self) -> None:
        """O centro nunca sai; a carta inteira quase nunca: um puxão forte para o lado errado raspa a borda."""
        for name, take in self.takes.items():
            self.assertTrue(np.all(take.px > 0.0) and np.all(take.px < SCREEN), name)
            corners = np.concatenate(take.silhouettes)
            out = max(float(-corners.min()), float((corners - SCREEN).max()))
            self.assertLess(out, 160.0 if take.meta["familia"] == "oposto" else 40.0, name)

    def test_px_matches_the_camera(self) -> None:
        for name, take in self.takes.items():
            self.assertFalse(take.camera.moving)
            self.assertLess(mathx.norm(take.camera.project(take.pos)[0] - take.px).max(), 0.002, name)

    def test_trails_leave_from_the_corners(self) -> None:
        """Cada linha termina num canto da carta daquele quadro, ou é uma fita que já parou e está se apagando."""
        fed = 0
        for name, take in self.takes.items():
            old, before = [], None
            for i, lines in enumerate(take.trails):
                u = (take.t[i] - take.release_time) / WHIRL_S
                if i < take.cut:
                    corners = [[-0.5, -0.5, 0.0], [0.5, -0.5, 0.0]]                 # a cauda do puxão: _carry, em main.gd
                else:
                    short = 1.0 + (0.22 - 1.0) * float(mathx.smoothstep(0.52, 0.80, u))   # a fita se fecha no fim: _swing, em throws.gd
                    corners = [[-0.5 * short, -0.715 * short, 0.0], [0.5 * short, 0.715 * short, 0.0]]
                tips = take.camera.project(np.array(corners) @ take.base[i].T + take.pos[i])[0]
                # No fim do voo a fita para entre dois quadros; em todos os outros a ponta é o canto, a menos do arredondamento
                spots, slack = (tips[None], 0.75) if u < 0.98 else (np.linspace(before, tips, 60), 3.0)
                ends = [tuple(line[-1]) for line in lines]
                for end in ends:
                    if end not in old:
                        fed += 1
                        self.assertLess(mathx.norm(spots - end).min(), slack, f"{name}, quadro {i}")
                old, before = ends, tips
        self.assertGreater(fed, 600)


class Doc(unittest.TestCase):
    """GRAVAR.md descreve o formato que se grava e que se lê."""

    @classmethod
    def setUpClass(cls) -> None:
        with open(os.path.join(PARTS, "docs", "GRAVAR.md"), encoding="utf-8") as handle:
            cls.text = handle.read()

    def test_every_recorded_field_is_explained(self) -> None:
        with open(GAME, encoding="utf-8") as handle:
            data = json.load(handle)
        takes = list(data["trilhas"].values())
        found = {*data, *data["camera"], *data["objeto"], *(k for take in takes for k in take), *(k for take in takes for row in take["quadros"] for k in row)}
        for key in sorted(found):
            self.assertIn(f"`{key}`", self.text)

    def test_every_explained_field_is_read(self) -> None:
        source = ""
        for name in ("track.py", "camera.py"):
            with open(os.path.join(PARTS, "throw", name), encoding="utf-8") as handle:
                source += handle.read()
        table = self.text.partition("## O formato")[2]
        fields = {f for row in re.findall(r"^\| (`.+?) \|", table, re.M) for f in re.findall(r"`(\w+)`", row)}
        self.assertGreater(len(fields), 20)
        for field in sorted(fields):
            self.assertIn(f'"{field}"', source)

    def test_every_level_is_explained(self) -> None:
        for level in ("padrao", "rapido", "completo"):
            self.assertIn(f"| `{level}` | {len(standard_gestures(level))} |", self.text)


def where(t) -> tuple[np.ndarray, np.ndarray]:
    """A mesma conta de Mover.go, em godot_gravador/prova.gd, já no mundo do Blender: posição e eixos no instante `t`."""
    t = np.asarray(t, dtype=np.float64)
    pos = np.stack((1.2 * np.sin(4.0 * t), 0.6 * t, -0.8 * np.sin(3.0 * t)), axis=-1)
    turn = mathx.quat_to_matrix(mathx.quat_axis(np.broadcast_to([0.6, 0.8, 0.0], pos.shape), np.degrees(3.0 * t)))
    return pos @ Y_TO_Z.T, Y_TO_Z @ (turn * (np.array([1.0, 1.2, 1.0]) * (0.5 + 0.4 * t)[..., None])[..., None, :])


def as_recorded(path: str):
    """A gravação como o arquivo a traz, sem passar a escala para o tamanho da peça nem os pixels para a tela de referência."""
    with mock.patch.object(track_module, "at_rest", lambda track: track), \
            mock.patch.object(track_module, "on_reference_screen", lambda track, _screen: track):
        return load_tracks(path)


def run_godot(folder: str, script: str, *args: str, fps: int = 60) -> str:
    """Roda um script no projeto de prova, sem janela, e devolve o que o Godot disse."""
    done = subprocess.run(
        [GODOT, "--headless", "--log-file", os.path.join(folder, "godot.log"), "--path", PROJECT, "--fixed-fps", str(fps),
         "--quit-after", "5000", "--script", script, "--", folder, *args],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace", timeout=100, check=False,
    )
    return done.stdout


@unittest.skipUnless(GODOT, "defina ML_GODOT=<executavel do Godot 4> para provar ml_gravador.gd")
class Recorder(unittest.TestCase):
    """ml_gravador.gd contra um movimento de conta conhecida, movido de todos os jeitos que um jogo usa, em duas taxas."""

    RATES = (60, 37)

    @classmethod
    def setUpClass(cls) -> None:
        cls.takes, cls.rows = {}, {}
        for fps in cls.RATES:
            with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
                said = run_godot(folder, os.path.join(PROJECT, "prova.gd"), fps=fps)
                if "ERROR" in said:
                    raise AssertionError(said)
                for file in (f for f in os.listdir(folder) if f.endswith(".json")):
                    path = os.path.join(folder, file)
                    with open(path, encoding="utf-8") as handle:
                        data = json.load(handle)["trilhas"]
                    for name, take in as_recorded(path).items():
                        key = (file[:-5] if len(data) == 1 else name, fps)
                        cls.takes[key], cls.rows[key] = take, data[name]["quadros"]

    def column(self, name: str, fps: int, key: str) -> np.ndarray:
        return np.array([row[key] for row in self.rows[name, fps]])

    def check_pose(self, take, clock) -> None:
        pos, base = where(clock)
        self.assertLess(np.abs(take.pos - pos).max(), 2e-6)
        self.assertLess(np.abs(take.base - base).max(), 2e-6)

    def test_the_pose_is_the_one_of_this_frame(self) -> None:
        """Quem move é _process ou um tween, que roda depois dele: a amostra nunca traz a pose do quadro anterior."""
        for name in ("processo", "altura", "tween", "tween_depois", "lento", "pausa", "some", "camera_anda", "camera_anda_altura"):
            for fps in self.RATES:
                with self.subTest(name, fps=fps):
                    take, clock = self.takes[name, fps], self.column(name, fps, "relogio")
                    np.testing.assert_allclose(take.t, clock, atol=1e-6)
                    self.check_pose(take, clock)

    def test_physics(self) -> None:
        """Movido pela física, aparece a pose do último passo dela; com interpolação, a que o Godot mostra entre dois passos."""
        for fps in self.RATES:
            for name in ("fisica", "fisica_lenta"):
                with self.subTest(name, fps=fps):
                    take, clock = self.takes[name, fps], self.column(name, fps, "relogio")
                    self.check_pose(take, clock)
                    self.assertGreaterEqual((take.t - clock).min(), 0.0)
            with self.subTest("fisica_lisa", fps=fps):
                take, clock, part = self.takes["fisica_lisa", fps], self.column("fisica_lisa", fps, "relogio"), self.column("fisica_lisa", fps, "fracao")
                old, new = where(np.maximum(clock - 1.0 / 20.0, 0.0))[0], where(clock)[0]
                self.assertLess(np.abs(take.pos - old - (new - old) * part[:, None]).max(), 2e-6)

    def test_time_is_the_time_of_the_game(self) -> None:
        for fps in self.RATES:
            with self.subTest("camera lenta e tempo parado", fps=fps):
                take = self.takes["lento", fps]
                steps = np.diff(take.t) * fps
                self.assertGreaterEqual(int(np.sum(np.abs(steps - 0.1) < 0.03)), 4)
                self.assertGreater(np.abs(np.diff(take.pos, axis=0)).max(1).min(), 0.0)      # em 0 o quadro se repete e fica de fora
            with self.subTest("pausa", fps=fps):
                steps = np.diff(self.takes["pausa", fps].t) * fps
                np.testing.assert_allclose(steps, 1.0, atol=0.02)                            # nem buraco nem quadro repetido
            with self.subTest("o que o jogador viu a mais e contado", fps=fps):
                slow, pause = (self.takes[name, fps].meta["tempo_mexido"] for name in ("lento", "pausa"))
                self.assertEqual(slow["parado"], 5)
                self.assertGreaterEqual(slow["outro_ritmo"], 5)
                self.assertIn(pause["parado"], (6, 7))
                self.assertEqual(pause["outro_ritmo"], 0)
                for (name, _fps), take in self.takes.items():
                    self.assertEqual("tempo_mexido" in take.meta, name in ("lento", "pausa"), name)

    def test_an_object_that_leaves(self) -> None:
        for fps in self.RATES:
            with self.subTest("some", fps=fps):
                take = self.takes["some", fps]
                self.assertAlmostEqual(take.t[-1], 0.40, delta=1.0 / fps)
                self.assertAlmostEqual(take.release_time, 0.25, delta=1.0 / fps)
            with self.subTest("sai_e_volta", fps=fps):
                take = self.takes["sai_e_volta", fps]
                self.check_pose(take, self.column("sai_e_volta", fps, "relogio"))
                self.assertEqual(np.round(np.sort(np.diff(take.t) * fps)[-2:]).tolist(), [1.0, 7.0])     # o buraco aparece no tempo

    def test_the_landing_frame_is_kept(self) -> None:
        for fps in self.RATES:
            take = self.takes["pousa", fps]
            self.assertLess(np.abs(take.pos[-1] - where(0.51)[0]).max(), 2e-6)
            self.assertEqual(np.abs(take.pos[-1] - take.goal_pos).max(), 0.0)
            self.assertEqual((take.cut, take.has_gesture), (0, False))

    def test_turning_the_node_over_is_not_a_turn_on_the_screen(self) -> None:
        for fps in self.RATES:
            take = self.takes["verso", fps]
            self.check_pose(take, take.t)
            self.assertTrue(0 < take.cut < len(take))
            self.assertLess(np.abs(take.end_base - take.base[-1]).max(), 2e-6)

    def test_the_screen_is_the_one_godot_draws(self) -> None:
        """O pixel anotado, o do próprio Godot e o que o Python calcula com a câmera do arquivo são o mesmo."""
        for (name, fps), take in self.takes.items():
            with self.subTest(name, fps=fps):
                self.assertEqual(take.camera.screen, (720, 1280))
                self.assertLess(mathx.norm(take.camera.project(take.pos)[0] - take.px).max(), 0.002)
                if "olho" in self.rows[name, fps][0]:
                    self.assertLess(mathx.norm(self.column(name, fps, "olho") - take.px).max(), 0.002)
                # A última de "varias" está parada, mas em outro lugar: também leva a câmera em cada quadro
                self.assertEqual(take.camera.moving, "anda" in name or name == "Prova_outra_2")

    def test_the_shake_stays_out(self) -> None:
        for fps in self.RATES:
            take = self.takes["treme", fps]
            self.assertFalse(take.camera.moving)
            np.testing.assert_allclose(take.camera.origin, self.takes["Prova_parada_0", fps].camera.origin, atol=1e-6)

    def test_the_trail_is_simplified_without_drifting(self) -> None:
        def seen(points) -> np.ndarray:
            return self.takes["treme", 60].camera.project(np.asarray(points) @ Y_TO_Z.T)[0]

        turn = 0.03 * np.arange(80)
        arc = seen(np.stack((np.cos(turn), np.sin(turn), 0.0 * turn), axis=-1))
        for bent, line in self.takes["treme", 60].trails:
            # Sai o ponto do meio da reta, e também o que ficou atrás da câmera
            np.testing.assert_allclose(bent, seen([[-1.0, 0.0, 0.0], [1.0, 0.0, 0.0], [1.0, 1.0, 0.0]]), atol=0.51)
            # No arco, tirar pontos muda a linha em 1 pixel, mais o arredondamento de cada ponta: o erro não se acumula
            at, leg = np.array(line)[:-1, None], np.diff(line, axis=0)[:, None]
            along = np.clip(np.sum((arc - at) * leg, axis=2) / np.sum(leg * leg, axis=2), 0.0, 1.0)
            self.assertLess(mathx.norm(at + leg * along[..., None] - arc).min(axis=0).max(), 1.8)
            self.assertLess(len(line), 25)

    def test_what_goes_with_the_take(self) -> None:
        take = self.takes["processo", 60]
        self.assertAlmostEqual(take.release_time, 0.25, 9)
        self.assertEqual((take.meta["grupo"], take.meta["gesto"], take.meta["slot"]), ("Prova", "x", 1))
        self.assertEqual((take.meta["pedido"], take.meta["flick"]), ("extra", [0.25, -0.5]))
        np.testing.assert_allclose(take.end_pos, Y_TO_Z @ [1.0, 2.0, 3.0], atol=1e-6)
        np.testing.assert_allclose(take.finger[1:, 0], 10.0 + 100.0 * take.t[:-1], atol=1e-3)      # o toque chega no quadro seguinte
        self.assertIn(("depois", 60), self.takes)                                    # save() esvazia o gravador: a seguinte vai sozinha

    def test_wrong_use_is_explained(self) -> None:
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
            said = run_godot(folder, os.path.join(PROJECT, "prova.gd"), "erros")
            takes = load_tracks(os.path.join(folder, "erros.json"))
        for words in ("a tela do Godot tem 64 x 64", "'Prova_sem_voo_0' ficou de fora: tem 5 quadros e nao chegou a voar. Faltou release()?",
                      "'Prova_repetida_1' foi gravada de novo", "a abertura da camera mudou durante 'Prova_zoom_2'", "esta camera nao e de perspectiva simples",
                      "release() sem start()", "stop() sem start()", "'Prova_perdida_0' ficou de fora: 'Prova_corte_1' comecou antes do stop() dela",
                      "a tela passou para outra camera durante 'Prova_corte_1'", "nao salvou"):
            self.assertIn(words, said)
        self.assertEqual({k: t.meta.get("vez") for k, t in takes.items()}, {"Prova_repetida_1": 2, "Prova_zoom_2": None, "Prova_corte_1": None})

    def test_the_example_of_the_document(self) -> None:
        """O script de GRAVAR.md roda como está, trocando só os dois caminhos."""
        with open(os.path.join(PARTS, "docs", "GRAVAR.md"), encoding="utf-8") as handle:
            code = re.search(r"```gdscript\n(.*?)```", handle.read(), re.S).group(1)
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
            for old, new in (("C:/motion_lens_parts", PARTS), ("C:/gravacoes", folder)):
                self.assertEqual(code.count(old), 1)
                code = code.replace(old, new.replace("\\", "/"))
            script = os.path.join(folder, "grava.gd")
            with open(script, "w", encoding="utf-8", newline="\n") as handle:
                handle.write(code)
            said = run_godot(folder, script)
            self.assertNotIn("ERROR", said)
            take = load_tracks(os.path.join(folder, "arremesso.json"))["Arremesso_forte_1"]
        self.assertEqual(take.camera.screen, (1080, 1920))
        self.assertAlmostEqual(take.release_time, 0.15, 9)
        self.assertLess(mathx.norm(take.px[:take.cut] - take.finger[:take.cut]).max(), 0.01)       # neste jogo a carta vai colada no dedo
        np.testing.assert_allclose(take.finger[[0, -1]], [[360.0, 1100.0], [420.0, 700.0]])
        self.assertAlmostEqual(take.flight_duration, 0.40, 9)
        self.assertEqual(np.abs(take.pos[-1] - take.goal_pos).max(), 0.0)


@unittest.skipUnless(GODOT and MAGISPELLL, "defina ML_JOGO=<projeto do Magispelll>, alem de ML_GODOT, para gravar o jogo de verdade")
class Magispelll(unittest.TestCase):
    """magispelll_giro.gd no jogo de hoje. O que o voo faz é assunto do criador; aqui só se confere a gravação.

    A mão de `drag_track` é a de 22/12, em que a carta ia colada no dedo; a do jogo hoje a segura. Dela só se compara a força."""

    def test_records_the_real_game(self) -> None:
        known = {g.name: g for g in standard_gestures("rapido")}
        wanted = [known["Giro_rapido_2"], known["Giro_toque_centro_0"], Gesture("Giro_meu_2", 2, hand_point(3), (700.0, 1300.0), 0.2)]
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
            takes = record_game(wanted, os.path.join(folder, "jogo.json"), MAGISPELLL, GODOT, fps=60, seconds=100.0)
        self.assertEqual(list(takes), [g.name for g in wanted])
        for g in wanted:
            take, mine = takes[g.name], drag_track(g)
            with self.subTest(g.name):
                self.assertFalse(take.meta["mira_forcada"])
                np.testing.assert_allclose(mine.meta["flick"], take.meta["flick"], atol=1e-5)
                self.assertEqual(np.abs(take.pos[-1] - take.goal_pos).max(), 0.0)
                self.assertGreater(sum(len(lines) for lines in take.trails), 20)
                # O no da meia volta ao soltar, para mostrar o verso: na tela a carta nao gira
                self.assertLess(np.degrees(mathx.norm(mathx.rotation_steps(take.quats)[take.cut - 1])), 30.0)


if __name__ == "__main__":
    unittest.main(verbosity=1)
