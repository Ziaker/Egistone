"""Receita de lançamento: continuidade ao soltar, pose final, fidelidade ao jogo, formato e o leitor em GDScript.

    python -X utf8 test_throw_recipe.py                          tudo em Python puro
    ML_GODOT=<godot.exe> python -X utf8 test_throw_recipe.py     e também ml_lancamento.gd, no Godot sem janela
"""
from __future__ import annotations

import copy
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))

from motion_lens_parts.throw import mathx, recipe_fit  # noqa: E402
from motion_lens_parts.throw.camera import Y_TO_Z, magispelll  # noqa: E402
from motion_lens_parts.throw.recipe import BUMPS, CURVES, FULL_FLICK, PROGRESS, Flight, Recipe, Start, check, curve_at, fit, play  # noqa: E402
from motion_lens_parts.throw.track import load_tracks, tracks_from_data, tracks_to_data  # noqa: E402


GAME = os.path.join(HERE, "dados", "giro_jogo.json")
MIXED = os.path.join(HERE, "dados", "giro_varios_gestos.json")      # a receita guardada foi tirada destas 15 gravações
RECIPE = os.path.join(HERE, "..", "docs", "giro_do_jogo.json")
DOC = os.path.join(HERE, "..", "docs", "RECEITA.md")
CAMERA = magispelll()
EYE = mathx.quat_from_matrix(CAMERA.basis)


def hand_start(rng: np.random.Generator) -> Start:
    """Um início que o jogador faria: da mão ou da mesa, parado ou num puxão para cima, na diagonal ou quase de lado."""
    force = 0.0 if rng.random() < 0.2 else float(rng.uniform(0.13, 1.0))
    heading = np.radians(rng.uniform(-150.0, -30.0))
    flick = force * np.array([np.cos(heading), np.sin(heading)])
    roll = float(np.clip(-np.degrees(flick[0] * FULL_FLICK * 3e-4), -74.0, 74.0))
    lean = mathx.quat_axis([1.0, 0.0, 0.0], -rng.uniform(0.0, 29.2))
    return Start(
        pos=CAMERA.unproject((rng.uniform(150.0, 930.0), rng.uniform(900.0, 1600.0)), 2.55),
        rot=mathx.quat_mul(EYE, mathx.quat_mul(mathx.quat_axis([0.0, 0.0, 1.0], roll), lean)),
        size=float(rng.uniform(0.25, 0.36)), vel=flick * FULL_FLICK * rng.uniform(0.9, 1.0), spin=rng.uniform(-4.0, 4.0, 3),
        corpo=np.array([1.0 - 0.10 * force, 1.0 + 0.22 * force]), bend=-0.22 * float(flick[1]), flick=flick, camera=CAMERA,
    )


def wild_start(rng: np.random.Generator) -> Start:
    """Qualquer coisa: rotação, giro, velocidade, tamanho e forma sorteados sem relação entre si."""
    flick = rng.uniform(-1.0, 1.0, 2)
    return Start(
        pos=CAMERA.unproject((rng.uniform(0.0, 1080.0), rng.uniform(200.0, 1900.0)), rng.uniform(2.0, 6.0)),
        rot=mathx.unit(rng.normal(size=4)), size=float(rng.uniform(0.1, 1.2)), vel=rng.uniform(-6000.0, 6000.0, 2), spin=rng.uniform(-12.0, 12.0, 3),
        corpo=rng.uniform(0.7, 1.4, 2), bend=float(rng.uniform(-0.3, 0.3)), flick=flick / max(1.0, float(np.linalg.norm(flick))), camera=CAMERA,
    )


def busy_recipe(rng: np.random.Generator) -> Recipe:
    """Receita que ninguém animaria, mas válida: usa tudo que o formato permite, com carta atravessada e outra câmera."""
    data = Recipe.load(RECIPE).to_dict()
    for item in data["slots"]:
        for label in ("calmo", "forte"):
            for name in CURVES:
                scale = {"desvio_x": 200.0, "desvio_y": 250.0, "inclina_x": 40.0, "inclina_y": 40.0}.get(name, 0.3)
                inner = [[u, float(rng.uniform(-1.0, 1.0)) * scale, *(rng.uniform(-3.0, 3.0, 2) * scale)] for u in (0.2, 0.45, 0.8)]
                if name in PROGRESS:
                    inner = [[u, u, *rng.uniform(0.5, 1.5, 2)] for u in (0.3, 0.7)]
                item[label][name] = [[0.0, 0.0, 0.0, 0.0], *inner, [1.0, 1.7 if name in PROGRESS else 0.0, 0.0, 0.0]]
    data["voo_s"], data["voltas"] = 0.41, [[0.0, 0], [0.3, 1], [0.6, 3]]
    data["inicio"] = {"velocidade": 0.7, "giro": 0.6, "inclinacao": 0.45, "esticao": 0.2, "curvatura": 0.9}
    data["borda"]["trava"] = True
    across = np.array([[0.0, 1.0, 0.0], [1.0, 0.0, 0.0], [0.0, 0.0, -1.0]]) * 0.82
    for place in data["cena"]["slots"]:
        place["base"] = (Y_TO_Z.T @ across).T.ravel().tolist()
    data["cena"]["camera"].update(fov=float(np.degrees(2.0 * np.arctan(CAMERA.half * 1920.0 / 1080.0))), fov_eixo="altura")
    return Recipe(data)


class Release(unittest.TestCase):
    """O primeiro instante do voo continua o arraste e o último é o slot, para qualquer início."""

    def check_starts(self, make, count: int, seed: int) -> None:
        recipe, rng, tiny = Recipe.load(RECIPE), np.random.default_rng(seed), 1e-6
        for k in range(count):
            start, slot = make(rng), int(rng.integers(0, 3))
            flight = Flight(recipe, slot, start)
            pose = flight.at([0.0, tiny, flight.flight_s + flight.fall_s, flight.duration, flight.duration + 1.0])
            px = CAMERA.project(pose.pos)[0]
            with self.subTest(k=k, slot=slot):
                self.assertLess(np.abs(pose.pos[0] - start.pos).max(), 1e-9)
                self.assertLess(np.abs((px[1] - px[0]) / tiny - start.vel).max(), 0.5)
                self.assertLess(mathx.angle_between_quats(pose.quat[0], start.rot), 1e-6)
                self.assertLess(np.abs(mathx.rotation_steps(pose.quat[:2], local=True)[0] / tiny - start.spin).max(), 0.01)
                self.assertLess(np.abs(pose.base[0] - mathx.quat_to_matrix(start.rot) * start.size).max(), 1e-9)
                self.assertLess(np.abs(pose.corpo[0] - start.corpo).max(), 1e-12)
                self.assertLess(abs(pose.bend[0] - start.bend), 1e-12)
                end_pos, end_base = recipe.goal(slot)
                self.assertLess(np.abs(pose.pos[2:] - end_pos).max(), 1e-9)
                self.assertLess(np.abs(pose.base[2:] - end_base).max(), 1e-9)
                self.assertLess(np.abs(pose.corpo[3:] - 1.0).max() + np.abs(pose.bend[2:]).max(), 1e-9)

    def test_any_start_is_continuous_and_lands_exactly(self) -> None:
        self.check_starts(wild_start, 2000, 1)

    def test_player_starts_are_continuous_and_land_exactly(self) -> None:
        self.check_starts(hand_start, 1000, 2)

    def test_no_jump_anywhere(self) -> None:
        """Do soltar ao contato, nem o lugar, nem a rotação, nem a forma pulam: passos de 0,1 ms ficam pequenos."""
        recipe, rng = Recipe.load(RECIPE), np.random.default_rng(3)
        for _ in range(40):
            flight = Flight(recipe, int(rng.integers(0, 3)), hand_start(rng))
            pose = flight.at(np.arange(0.0, flight.flight_s + flight.fall_s - 1e-6, 1e-4))
            self.assertLess(mathx.norm(np.diff(CAMERA.project(pose.pos)[0], axis=0)).max(), 1.0)
            self.assertLess(np.degrees(mathx.norm(mathx.rotation_steps(pose.quat))).max(), 1.0)
            self.assertLess(np.abs(np.diff(pose.base, axis=0)).max(), 0.02)
            self.assertLess(np.abs(np.diff(pose.corpo, axis=0)).max() + np.abs(np.diff(pose.bend)).max(), 0.01)

    def test_fall_continues_the_flight(self) -> None:
        recipe, rng, tiny = Recipe.load(RECIPE), np.random.default_rng(4), 1e-6
        for _ in range(200):
            flight = Flight(recipe, int(rng.integers(0, 3)), hand_start(rng))
            pos = flight.at(flight.flight_s + np.array([-tiny, 0.0, tiny])).pos
            self.assertLess(np.abs(pos[1] - pos[0] - (pos[2] - pos[1])).max() / tiny, 0.05)


class Gesture(unittest.TestCase):
    def test_side_comes_from_the_gesture_then_from_the_slot(self) -> None:
        recipe = Recipe.load(RECIPE)
        for flick, sides in (((0.5, -0.5), (1, 1, 1)), ((-0.5, -0.5), (-1, -1, -1)), ((0.05, -0.8), (-1, 1, 1)), ((0.0, 0.0), (-1, 1, 1))):
            for slot, side in enumerate(sides):
                start = hand_start(np.random.default_rng(0))
                start.flick = np.array(flick)
                self.assertEqual(Flight(recipe, slot, start).side, side, (flick, slot))

    def test_force_mixes_without_switching(self) -> None:
        """Um pouco mais de força muda a pose um pouco. A única troca é a de voltas inteiras, na força que a receita diz."""
        recipe, rng = Recipe.load(RECIPE), np.random.default_rng(5)
        times = np.linspace(0.0, 0.34, 30)
        for _ in range(30):
            start, slot = hand_start(rng), int(rng.integers(0, 3))
            up = mathx.unit(start.flick) if np.any(start.flick) else np.array([0.0, -1.0])
            poses = []
            for force in np.linspace(0.0, 1.0, 41):
                start.flick, start.vel = up * force, up * force * FULL_FLICK
                flight = Flight(recipe, slot, start)
                poses.append((flight.turns, flight.side, flight.at(times)))
            for (n0, s0, a), (n1, s1, b) in zip(poses[:-1], poses[1:]):
                self.assertLess(np.abs(a.bend - b.bend).max(), 0.01)
                if s0 == s1:
                    self.assertLess(mathx.norm(CAMERA.project(a.pos)[0] - CAMERA.project(b.pos)[0]).max(), 40.0)
                    if n0 == n1:
                        self.assertLess(mathx.angle_between_quats(a.quat, b.quat).max(), 5.0)

    def test_with_the_lock_the_loop_never_pushes_the_card_out(self) -> None:
        """O centro da carta fica a 430 px do meio (a carta inteira cabe). Só passa disso quem o próprio puxão já leva além."""
        recipe, rng, u = Recipe.load(RECIPE), np.random.default_rng(6), np.linspace(0.0, 1.0, 200)
        recipe.data["borda"]["trava"] = True
        limit = recipe.data["borda"]["limite_px"]
        for _ in range(3000):
            flight = Flight(recipe, int(rng.integers(0, 3)), hand_start(rng))
            away = np.abs(flight.route(u)[0][:, 0] - 540.0).max()
            alone = np.abs(flight.path(u)[0][:, 0] - 540.0).max()
            self.assertLess(away, max(limit, alone) + 2.0)         # a rota e conferida em 32 pontos, nao em todos
            self.assertLess(away, 540.0)


class Play(unittest.TestCase):
    def test_same_track_after_the_drag(self) -> None:
        recipe = Recipe.load(RECIPE)
        for name, take in load_tracks(GAME).items():
            got = play(recipe, take.meta["slot"], Start.from_track(take), drag=take)
            self.assertEqual((got.cut, got.name), (take.cut, name))
            np.testing.assert_array_equal(got.pos[:got.cut], take.pos[:take.cut])
            np.testing.assert_array_equal(got.finger[got.cut:], np.repeat(take.finger[take.cut - 1:take.cut], len(got) - got.cut, axis=0))
            self.assertAlmostEqual(got.t[got.cut] - got.release_time, 1.0 / 60.0, 12)
            self.assertLess(np.abs(got.pos[-1] - got.end_pos).max(), 1e-9)
            self.assertLess(np.abs(got.base[-1] - got.end_base).max(), 1e-9)
            self.assertEqual(got.meta["origem"], "receita")

    def test_frame_rate_does_not_change_the_motion(self) -> None:
        recipe, start = Recipe.load(RECIPE), hand_start(np.random.default_rng(7))
        slow, fast = play(recipe, 2, start, fps=30.0), play(recipe, 2, start, fps=120.0)
        np.testing.assert_allclose(slow.pos[:19], fast.pos[:76:4], atol=1e-12)
        np.testing.assert_allclose(slow.base[:19], fast.base[:76:4], atol=1e-12)
        self.assertEqual((slow.cut, slow.has_gesture), (0, False))

    def test_start_is_what_the_game_hands_over(self) -> None:
        """Velocidade e giro medidos no arraste contra os que o próprio jogo anotou ao soltar (card.drift e card.twirl)."""
        for name, take in load_tracks(MIXED).items():
            if take.meta["familia"] != "toque":                        # no toque ninguém segura a carta e o jogo não mede nada
                start = Start.from_track(take)
                self.assertLess(np.abs(start.vel - take.meta["drift"]).max(), 0.05, name)
                np.testing.assert_allclose(start.spin, [0.0, 0.0, take.meta["twirl"]], atol=1e-3, err_msg=name)

    def test_start_needs_the_drag(self) -> None:
        track = play(Recipe.load(RECIPE), 0, hand_start(np.random.default_rng(8)))
        with self.assertRaisesRegex(ValueError, "precisa do arraste"):
            Start.from_track(track)

    def test_recorded_flick_wins_over_the_shape(self) -> None:
        take = load_tracks(GAME)["Giro_rapido_0"]
        guessed = Start.from_track(take).flick
        self.assertAlmostEqual(float(np.linalg.norm(guessed)), 0.816, 3)
        self.assertLess(guessed[0], 0.0)
        take.meta["flick"] = [0.3, -0.4]
        np.testing.assert_array_equal(Start.from_track(take).flick, [0.3, -0.4])


class Game(unittest.TestCase):
    """A receita guardada contra o Giro que está no jogo."""

    def test_recipe_matches_the_recordings(self) -> None:
        recipe = Recipe.load(RECIPE)
        for path in (GAME, MIXED):
            for name, take in load_tracks(path).items():
                got = recipe_fit.distance(recipe, take)
                with self.subTest(name):
                    self.assertLess(got["px_max"], 3.0)
                    self.assertLess(got["deg_max"], 1.0)
                    self.assertLess(max(got["size_max"], got["shape_max"], got["bend_max"]), 0.02)
                    self.assertLess(got["fall_px_max_without_delay"], 0.01)
                    self.assertLess(got["settle_shape_max_without_delay"], 1e-4)

    def test_fit_finds_it_again(self) -> None:
        recipe, report = fit(load_tracks(MIXED))
        self.assertEqual(check(recipe), [])
        self.assertEqual(report["notes"], [])
        self.assertEqual(recipe.to_dict(), Recipe.load(RECIPE).to_dict())

    def test_fit_says_when_the_loop_never_showed_whole(self) -> None:
        """Nas 9 gravações de sempre a borda da tela encolhe toda volta do slot da direita: o tamanho dela é um palpite."""
        recipe, report = fit(load_tracks(GAME))
        self.assertEqual(check(recipe), [])
        self.assertEqual(len(report["notes"]), 1)
        self.assertIn("slot 2: a volta nunca coube inteira", report["notes"][0])
        for name, row in report["tracks"].items():
            self.assertLess(row["px_max"], report["tolerance"]["px"], name)
            self.assertLess(row["deg_max"], report["tolerance"]["deg"], name)

    def test_fit_recovers_a_known_recipe(self) -> None:
        """Lança uma receita conhecida, trata os lançamentos como gravações e tira a receita de volta."""
        known = Recipe.load(RECIPE)
        for item in known.data["slots"]:
            item["calmo"]["desvio_x"] = [[0.0, 0.0, 0.0, 0.0], [0.45, 130.0, 0.0, 0.0], [1.0, 0.0, 0.0, 0.0]]
            item["calmo"]["inclina_x"] = [[0.0, 0.0, 0.0, 0.0], [0.6, -25.0, 0.0, 0.0], [1.0, 0.0, 0.0, 0.0]]
            item["forte"]["desvio_x"] = [[0.0, 0.0, 0.0, 0.0], [0.45, 60.0, 0.0, 0.0], [1.0, 0.0, 0.0, 0.0]]
        takes = {}
        for name, take in load_tracks(MIXED).items():
            takes[name] = play(known, take.meta["slot"], Start.from_track(take), drag=take)
        found, report = fit(takes)
        self.assertEqual(report["notes"], [])
        for item in found.data["slots"]:
            self.assertAlmostEqual(item["calmo"]["inclina_x"][1][1], -25.0, delta=1.5)
            u = np.linspace(0.0, 1.0, 50)
            for label, peak in (("calmo", 130.0), ("forte", 60.0)):
                truth = curve_at([[0.0, 0.0, 0.0, 0.0], [0.45, peak, 0.0, 0.0], [1.0, 0.0, 0.0, 0.0]], u)
                self.assertLess(np.abs(curve_at(item[label]["desvio_x"], u) - truth).max(), 6.0)

    def test_fit_from_a_slow_recording_says_it_guesses(self) -> None:
        """A 30 FPS são 10 instantes por voo: a curva não pode inventar o que há entre eles, e a nota tem de dizer."""
        sharp = load_tracks(MIXED)
        recipe, report = fit({name: take.resampled(30.0) for name, take in sharp.items()})
        self.assertTrue(any("instantes por voo" in note and "palpite" in note for note in report["notes"]), report["notes"])
        for row in report["keys"]:
            self.assertLessEqual(max(row.values()), 5 + 2)
        self.assertLess(max(recipe_fit.distance(recipe, take)["px_max"] for take in sharp.values()), 9.0)

    def test_fit_sees_another_flight_time(self) -> None:
        """Se o voo do jogo mudou de duração, o ajuste diz quanto ele dura; com a duração certa, a receita sai."""
        known = Recipe.load(RECIPE)
        for seconds in (0.25, 0.30, 0.40, 0.50):
            known.data["voo_s"] = seconds
            takes = {name: play(known, take.meta["slot"], Start.from_track(take), drag=take) for name, take in load_tracks(GAME).items()}
            with self.assertRaisesRegex(ValueError, "O voo destas gravacoes nao dura os 0.3467 s") as said:
                fit(takes)
            low, high = map(float, re.search(r"dura de (\S+) a (\S+) s", str(said.exception)).groups())
            self.assertLessEqual(low, seconds + 5e-4)
            self.assertGreaterEqual(high, seconds - 5e-4)
        known.data["voo_s"] = 0.40
        takes = {name: play(known, take.meta["slot"], Start.from_track(take), drag=take) for name, take in load_tracks(GAME).items()}
        found, report = fit(takes, rules={**recipe_fit.GIRO_RULES, "voo_s": 0.40})
        self.assertEqual((check(found), found.data["voo_s"]), ([], 0.40))
        self.assertLess(max(row["px_max"] for row in report["tracks"].values()), report["tolerance"]["px"] * 1.01)

    def test_fit_with_one_force_says_so(self) -> None:
        takes = {name: take for name, take in load_tracks(GAME).items() if "medio" in name}
        _recipe, report = fit(takes)
        for slot in range(3):
            self.assertTrue(any(f"slot {slot}: so ha gravacoes de uma forca" in note for note in report["notes"]), report["notes"])

    def test_keys_never_share_a_moment(self) -> None:
        rows = [("virada", 0.118, 0.0, 0.0), ("virada", 0.122, 0.1, 1.0), ("virada", 0.124, 0.2, 1.0), ("giro", 0.999, 1.0, 0.0), ("giro", 0.996, 0.9, 0.0)]
        out = recipe_fit._apart(rows)
        self.assertEqual(sorted(r[1] for r in out if r[0] == "virada"), [0.12, 0.13, 0.14])
        self.assertEqual(sorted(r[1] for r in out if r[0] == "giro"), [0.98, 0.99])

    def test_fit_says_what_is_missing(self) -> None:
        with self.assertRaisesRegex(ValueError, "Falta gravacao do slot 2"):
            fit({k: v for k, v in load_tracks(GAME).items() if not k.endswith("_2")})


class Format(unittest.TestCase):
    def test_round_trip_is_exact(self) -> None:
        for recipe in (Recipe.load(RECIPE), busy_recipe(np.random.default_rng(10))):
            with tempfile.TemporaryDirectory() as folder:
                back = Recipe.load(recipe.save(os.path.join(folder, "receita.json")))
            self.assertEqual(back.to_dict(), recipe.to_dict())
            start = wild_start(np.random.default_rng(11))
            start.camera = None
            a, b = play(recipe, 1, start), play(back, 1, start)
            self.assertLess(mathx.norm(a.pos - b.pos).max(), 1e-12)
            self.assertLess(mathx.angle_between_quats(a.quats, b.quats).max(), 1e-9)

    def test_the_track_of_a_recipe_survives_the_gesture_format(self) -> None:
        track = play(Recipe.load(RECIPE), 0, hand_start(np.random.default_rng(12)), drag=load_tracks(GAME)["Giro_medio_0"])
        back = tracks_from_data(json.loads(json.dumps(tracks_to_data({track.name: track}, y_up=True))))[track.name]
        self.assertLess(np.abs(back.pos - track.pos).max(), 1e-12)
        self.assertEqual((back.cut, back.meta["flick"]), (track.cut, track.meta["flick"]))

    def test_copies_are_independent(self) -> None:
        recipe = Recipe.load(RECIPE)
        other = recipe.copy()
        other.data["slots"][0]["calmo"]["desvio_x"][1][1] = 999.0
        recipe.to_dict()["voo_s"] = 1.0
        self.assertEqual(recipe.to_dict(), Recipe.load(RECIPE).to_dict())

    def test_scaling_a_progress_curve_keeps_the_final_pose(self) -> None:
        """A busca automática estica qualquer curva: as que vão de 0 a 1 contam só pela forma."""
        recipe, start = Recipe.load(RECIPE), hand_start(np.random.default_rng(13))
        track = play(recipe, 1, start)
        for name in PROGRESS:
            for key in recipe.data["slots"][1]["calmo"][name]:
                key[1:] = [v * 1.3 for v in key[1:]]
        np.testing.assert_allclose(play(recipe, 1, start).base, track.base, atol=1e-12)

    def test_check_explains_each_problem(self) -> None:
        good = Recipe.load(RECIPE).to_dict()
        self.assertEqual(check(Recipe(good)), [])

        def broken(change) -> str:
            data = copy.deepcopy(good)
            change(data)
            return " | ".join(check(Recipe(data)))

        def curve(name: str, keys):
            return lambda d: d["slots"][1]["calmo"].update({name: keys})

        for change, words in (
            (lambda d: d.pop("voo_s"), "voo_s: precisa de um numero"),
            (lambda d: d["slots"][2]["calmo"].pop("giro"), "slots[2].calmo: falta giro"),
            (lambda d: d["slots"][0]["forte"].update(brilho=[]), "slots[0].forte.brilho: curva desconhecida"),
            (curve("desvio_x", [[0, 0, 0, 0]]), "slots[1].calmo.desvio_x: precisa de 2 ou mais chaves"),
            (curve("desvio_x", [[0, 0, 0, 0], [0.5, None, 0, 0], [1, 0, 0, 0]]), "so com numeros"),
            (curve("desvio_x", [[0, 0, 0, 0], [0.6, 1, 0, 0], [0.5, 1, 0, 0], [1, 0, 0, 0]]), "em ordem"),
            (curve("desvio_x", [[0, 5, 0, 0], [1, 0, 0, 0]]), "comeca em 5 e a carta pularia ao soltar"),
            (curve("desvio_x", [[0, 0, 0, 80], [1, 0, 0, 0]]), "comeca com inclinacao 80"),
            (curve("desvio_y", [[0, 0, 0, 0], [1, 0, 7, 0]]), "termina com inclinacao 7"),
            (curve("inclina_x", [[0, 0, 0, 0], [1, 4, 0, 0]]), "termina em 4 e a carta pularia no fim"),
            (curve("giro", [[0, 0, 0, 0], [1, 0, 0, 0]]), "esta curva vai de 0 a 1"),
            (curve("giro", [[0, 0, 0, 0], [0.9, 1, 0, 0]]), "a ultima em u = 1"),
            (lambda d: d.update(voltas=[[0.0, 1.5]]), "voltas inteiras"),
            (lambda d: d.update(voltas=[[0.2, 1]]), "comeca na forca 0"),
            (lambda d: d["lado"].update(por_slot=[-1, 0, 1]), "lado.por_slot"),
            (lambda d: d["slots"].pop(), "sao 2 em slots"),
            (lambda d: d["borda"].update(folga=[1.2, 1.2]), "2 em borda.folga"),
            (lambda d: d["borda"].update(folga=[1.2, "muita", 1.2]), "borda.folga[1]: precisa de um numero"),
            (lambda d: d["borda"].pop("trava"), "borda.trava: precisa ser true ou false"),
            (lambda d: d["inicio"].update(giro=0), "inicio.giro: precisa de um numero entre 0.01 e 1"),
            (lambda d: d["pouso"].pop("achata_x"), "pouso.achata_x"),
            (lambda d: d.pop("cena"), "cena: falta tela, camera, carta"),
            (lambda d: d.update(voltas=[[0.0, "duas"]]), "voltas: precisa de uma lista"),
            (lambda d: d.update(voltas=[["zero", 1]]), "voltas: precisa de uma lista"),
            (lambda d: d["slots"].__setitem__(1, 1), "slots[1]: precisa ser {calmo"),
            (lambda d: d["slots"][1].update(forte=None), "slots[1]: precisa ser {calmo"),
            (lambda d: d["slots"][1].update(calmo=[1]), "slots[1]: precisa ser {calmo"),
            (lambda d: d["lado"].update(por_slot=3), "0 em lado.por_slot"),
            (lambda d: d["cena"].update(slots=3), "0 em cena.slots"),
            (lambda d: d["cena"].update(slots=[1, 2, 3]), "cena.slots[0].pos: precisa de 3 numeros"),
            (lambda d: d["cena"].update(tela="grande"), "cena.tela: precisa de 2 numeros"),
            (lambda d: d["cena"].update(camera=[]), "cena.camera.fov: precisa de um numero"),
            (lambda d: d["cena"].update(carta={"largura": 1.0}), "cena.carta.altura: precisa de um numero"),
            (lambda d: d.update(voo_s=float("inf")), "voo_s: precisa de um numero"),
            (lambda d: d["pouso"].update(queda_s=float("nan")), "pouso.queda_s: precisa de um numero"),
            (lambda d: d["cena"].update(eixo_vertical="X"), "cena.eixo_vertical: so"),
            (lambda d: d["cena"].update(tela=[0, 1920]), "cena.tela[0]: precisa de um numero"),
            (lambda d: d["cena"]["camera"].update(fov=0), "cena.camera.fov: precisa de um numero entre 1 e 179"),
            (lambda d: d["cena"]["camera"].update(fov_eixo="vertical"), "cena.camera.fov_eixo: so"),
            (lambda d: d["cena"]["slots"][0].update(base=[1, 0, 0, 0, 0, -1, 0, -1, 0]), "cena.slots[0].base: a matriz esta espelhada"),
            (lambda d: d["cena"]["slots"][0].update(base=[0.0] * 9), "cena.slots[0].base: a matriz esta espelhada ou sem tamanho"),
            (lambda d: d["cena"]["slots"][2].update(base=[float("nan")] * 9), "cena.slots[2].base: precisa de 9 numeros"),
        ):
            with self.subTest(words):
                self.assertIn(words, broken(change))

    def test_wrong_files_are_refused(self) -> None:
        with self.assertRaisesRegex(ValueError, "Nao e uma receita"):
            Recipe.from_dict({"formato": "motion-lens.gesto"})
        with self.assertRaisesRegex(ValueError, "versao 9"):
            Recipe.from_dict({**Recipe.load(RECIPE).to_dict(), "versao": 9})
        # Auditoria do Blender, achado 5: outra forma de JSON também é ValueError, e em português
        for data in ([], 3, "oi", None):
            with self.assertRaisesRegex(ValueError, "Nao e uma receita"):
                Recipe.from_dict(data)
        with self.assertRaisesRegex(ValueError, "versao: precisa de um numero inteiro"):
            Recipe.from_dict({**Recipe.load(RECIPE).to_dict(), "versao": "a"})
        data = Recipe.load(RECIPE).to_dict()
        del data["voo_s"]
        with tempfile.TemporaryDirectory() as folder:
            path = Recipe(data).save(os.path.join(folder, "ruim.json"))
            with self.assertRaisesRegex(ValueError, "voo_s"):
                Recipe.load(path)

    def test_every_curve_is_documented(self) -> None:
        """Todo campo e toda curva da receita guardada aparecem no documento."""
        with open(DOC, encoding="utf-8") as handle:
            text = handle.read()
        data = Recipe.load(RECIPE).to_dict()
        inner = [f"{part}.{key}" for part in ("lado", "borda", "inicio", "pouso") for key in data[part]]
        for name in (*PROGRESS, *BUMPS, *data, *inner):
            self.assertTrue(f"`{name}`" in text or f"`{name.partition('.')[2]}`" in text, name)


@unittest.skipUnless(os.environ.get("ML_GODOT"), "defina ML_GODOT=<executavel do Godot 4> para provar ml_lancamento.gd")
class Godot(unittest.TestCase):
    """O leitor em GDScript e o Python dão a mesma pose, para inícios sorteados em vários instantes."""

    def run_godot(self, project: str, script: str, *args: str, seconds: float = 100.0) -> str:
        """Roda um script sem janela e devolve o que o Godot disse. Se algo der errado, o teste mostra."""
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
            command = [os.environ["ML_GODOT"], "--headless", "--log-file", os.path.join(folder, "godot.log"), "--path", project, "--fixed-fps", "60"]
            try:
                done = subprocess.run([*command, "--quit-after", "600", "--script", f"res://{script}", "--", *args],
                                      stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=seconds, check=False)
                said, end = done.stdout, f"terminou com codigo {done.returncode}"
            except subprocess.TimeoutExpired as late:
                said, end = late.stdout or b"", f"passou de {seconds:.0f} s e foi encerrado"
        text = said.decode("utf-8", "replace")
        if "ERROR" in text or not end.endswith("codigo 0"):
            self.fail(f"O Godot {end} e disse:\n{text}")
        return text

    def test_the_reader_refuses_what_it_does_not_know(self) -> None:
        with open(RECIPE, encoding="utf-8") as handle:
            text = handle.read()
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
            for path in ("tests/godot_recipe/project.godot", "tests/godot_recipe/le.gd", "godot/ml_lancamento.gd"):
                shutil.copy(os.path.join(HERE, "..", path), folder)
            for name, body in (
                ("bom", text), ("nova", text.replace('"versao": 1', '"versao": 9')), ("outro", text.replace("motion-lens.lancamento", "motion-lens.gesto")),
                ("quebrado", "{"),
            ):
                with open(os.path.join(folder, name + ".json"), "w", encoding="utf-8", newline="\n") as handle:
                    handle.write(body)
            # Aqui o erro no console é o esperado
            done = subprocess.run([os.environ["ML_GODOT"], "--headless", "--log-file", os.path.join(folder, "godot.log"), "--path", folder, "--quit-after", "60",
                                   "--script", "res://le.gd"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=100.0, check=False)
        said = done.stdout.decode("utf-8", "replace")
        self.assertIn("LEU bom:True nova:False outro:False quebrado:False falta:False", said.replace("true", "True").replace("false", "False"), said)
        for words in ("da versao 9", "nao e uma receita", "nao achei a receita"):
            self.assertIn(words, said)

    def test_the_example_in_the_docs_runs(self) -> None:
        with open(DOC, encoding="utf-8") as handle:
            example = re.search(r"```gdscript\n(.*?)```", handle.read(), re.S).group(1)
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
            for path in ("tests/godot_recipe/project.godot", "tests/godot_recipe/exemplo.gd", "godot/ml_lancamento.gd", "docs/giro_do_jogo.json"):
                shutil.copy(os.path.join(HERE, "..", path), folder)
            with open(os.path.join(folder, "doc.gd"), "w", encoding="utf-8", newline="\n") as handle:
                handle.write(example)
            said = re.search(r"SAIU ([\d.]+) PAROU (\d+)", self.run_godot(folder, "exemplo.gd"))
        self.assertIsNotNone(said, "a carta nao parou no slot")
        self.assertLess(float(said[1]), 0.5)                       # um quadro depois ela ainda está perto da mão
        self.assertAlmostEqual(int(said[2]), 24, delta=2)          # o contato, 0,39 s depois, a 60 quadros por segundo

    def test_gdscript_gives_the_same_poses(self) -> None:
        rng, back = np.random.default_rng(14), Y_TO_Z.T
        recipes = [Recipe.load(RECIPE), busy_recipe(rng)]
        views = [CAMERA, magispelll(tilt=54.0, away=1.4), magispelll(tilt=21.0, away=0.95)]

        def twelve(pos, base) -> list[float]:
            return [*(back @ pos).tolist(), *(back @ base).T.ravel().tolist()]

        cases, truth = [], []
        for k in range(480):
            which, slot = int(k % 4 == 3), int(rng.integers(0, 3))
            start = hand_start(rng) if k % 2 else wild_start(rng)
            start.camera = views[k % 3]
            flight = Flight(recipes[which], slot, start)
            times = np.sort(np.concatenate(([0.0, flight.flight_s + flight.fall_s, flight.duration], rng.uniform(0.0, flight.duration, 13))))
            pose = flight.at(times)
            truth.append((pose, times))
            cases.append({
                "receita": which, "slot": slot, "de": twelve(start.pos, mathx.quat_to_matrix(start.rot) * start.size), "para": twelve(*recipes[which].goal(slot)),
                "camera": twelve(start.camera.origin, start.camera.basis), "vel": start.vel.tolist(), "spin": start.spin.tolist(), "flick": start.flick.tolist(),
                "corpo": start.corpo.tolist(), "bend": start.bend, "t": times.tolist(),
            })
        with tempfile.TemporaryDirectory() as folder:
            ask, answer = os.path.join(folder, "casos.json"), os.path.join(folder, "saida.json")
            with open(ask, "w", encoding="utf-8") as handle:
                json.dump({"receitas": [r.to_dict() for r in recipes], "casos": cases}, handle)
            self.run_godot(os.path.join(HERE, "godot_recipe"), "prova.gd", ask, answer)
            with open(answer, encoding="utf-8") as handle:
                said = json.load(handle)
        worst = {"m": 0.0, "graus": 0.0, "base": 0.0, "corpo": 0.0, "bend": 0.0}
        for rows, (pose, _times) in zip(said["casos"], truth):
            got = np.array(rows)
            base = np.swapaxes(got[:, 3:12].reshape(-1, 3, 3) @ back, 1, 2)
            size = mathx.norm(pose.base[:, :, 2])
            for key, value in (
                ("m", mathx.norm(got[:, :3] @ back - pose.pos)),
                ("graus", mathx.angle_between_quats(mathx.quat_from_matrix(mathx.split_card(base)[0]), pose.quat)),
                ("base", np.abs(base - pose.base).max(axis=(1, 2)) / size),
                ("corpo", np.abs(got[:, 12:14] - pose.corpo).max(axis=1)),
                ("bend", np.abs(got[:, 14] - pose.bend)),
            ):
                worst[key] = max(worst[key], float(value.max()))
        poses = sum(len(rows) for rows in said["casos"])
        print(f"\nGDScript x Python em {len(cases)} inicios, {poses} poses: " + ", ".join(f"{k} {v:.2g}" for k, v in worst.items()) + f"; {said['us'] / poses:.0f} us por pose")
        self.assertLess(worst["m"], 1e-3)
        self.assertLess(worst["graus"], 0.1)
        self.assertLess(max(worst["base"], worst["corpo"], worst["bend"]), 1e-3)


if __name__ == "__main__":
    unittest.main(verbosity=1)
