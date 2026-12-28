"""Erros que a auditoria achou na receita, no gravador, nas evidências e no diário, um teste para cada. Python puro.

    python -X utf8 test_audit_receita.py                          tudo menos os .gd
    ML_GODOT=<godot.exe> python -X utf8 test_audit_receita.py     e também o gravador e o leitor de receitas
"""
from __future__ import annotations

import contextlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from dataclasses import replace
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))

import motion_lens_parts  # noqa: E402
from motion_lens_parts import ml as tool  # noqa: E402
from motion_lens_parts.throw import evidence, evidence_sheets, evidence_video, journal, raster, recipe_fit, search, sweep  # noqa: E402
from motion_lens_parts.throw.analyze import analyze_track  # noqa: E402
from motion_lens_parts.throw.camera import Camera  # noqa: E402
from motion_lens_parts.throw.evidence_draw import Shot, slot_rims  # noqa: E402
from motion_lens_parts.throw.evidence_view import AFTER, BEFORE, View, frame_name  # noqa: E402
from motion_lens_parts.throw.gestures import Gesture, hand_point, load_gestures, standard_gestures  # noqa: E402
from motion_lens_parts.throw.recipe import Recipe, check  # noqa: E402
from motion_lens_parts.throw.track import load_tracks, save_tracks  # noqa: E402

PARTS = os.path.dirname(os.path.abspath(motion_lens_parts.__file__))
RECIPE = os.path.join(PARTS, "docs", "giro_do_jogo.json")
NINE = os.path.join(HERE, "dados", "giro_jogo.json")
MANY = os.path.join(HERE, "dados", "giro_varios_gestos.json")
GODOT = os.environ.get("ML_GODOT", "")
HOOK = {g.name: g for g in standard_gestures("rapido")}["Giro_gancho_esq_067ms_1"]      # dá uma quebra de direção em voo+3
STOP = mock.Mock(side_effect=RuntimeError("comecou a trabalhar"))


def run(*args: str) -> tuple[int, str, str]:
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        code = tool.main(list(args))
    return code, out.getvalue(), err.getvalue()


def read(path: str) -> str:
    with open(path, encoding="utf-8") as handle:
        return handle.read()


def write(path: str, text: str) -> str:
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)
    return path


def thrown(gesture: Gesture, fps: float):
    return sweep.throws_from_recipe(Recipe.load(RECIPE), [gesture], fps)[gesture.name]


class Folder(unittest.TestCase):
    def setUp(self) -> None:
        self._dir = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(self._dir.cleanup)

    def at(self, *names: str) -> str:
        return os.path.join(self._dir.name, *names)


class Files(Folder):
    """--out: nunca por cima de uma entrada, e conferido antes do trabalho."""

    def test_out_is_never_an_input(self) -> None:
        for command, given, work in (("fit", MANY, "motion_lens_parts.throw.recipe.fit"), ("play", RECIPE, "motion_lens_parts.throw.sweep.throws_from_recipe"),
                                     ("search", RECIPE, "motion_lens_parts.throw.search.search")):
            source = shutil.copy(given, self.at("Giro.json"))
            other = self.at("mesmo_arquivo.json")               # outro nome do mesmo arquivo, como giro.json no Windows
            os.link(source, other)
            for out in (source, other):
                with self.subTest(command, out=os.path.basename(out)), mock.patch(work, STOP):
                    code, _said, wrong = run(command, *(() if command == "fit" else ("--recipe",)), source, "--out", out)
                    self.assertEqual(code, 3)
                    self.assertIn("--out precisa de outro nome", wrong)
            self.assertEqual(read(source), read(given))
            os.remove(other)

    def test_the_folder_of_out_is_ready_before_the_work(self) -> None:
        for command, given, work in (("fit", MANY, "motion_lens_parts.throw.recipe.fit"), ("search", RECIPE, "motion_lens_parts.throw.search.search")):
            with self.subTest(command), mock.patch(work, STOP):
                _code, _said, wrong = run(command, *(() if command == "fit" else ("--recipe",)), given, "--out", self.at(command, "nova", "saida.json"))
                self.assertIn("comecou a trabalhar", wrong)
                self.assertTrue(os.path.isdir(self.at(command, "nova")))
        out = self.at("outra", "voo.json")
        self.assertEqual(run("play", "--recipe", RECIPE, "--gestures", "padrao", "--only", "medio_1", "--out", out)[0], 0)
        self.assertEqual(list(load_tracks(out)), ["Giro_medio_1"])


class Diary(Folder):
    def test_a_diary_without_the_last_line_break_goes_on(self) -> None:
        path = self.at("d.jsonl")
        journal.add(path, journal.CHANGE, "volta menor")
        write(path, "\ufeff" + read(path).rstrip("\n"))           # como um editor salva: com a marca no começo e sem a quebra no fim
        journal.add(path, journal.VERDICT, "gostei")
        self.assertEqual([(e["n"], e["texto"]) for e in journal.read(path)], [(1, "volta menor"), (2, "gostei")])

    def test_a_broken_diary_says_where_and_hides_nothing(self) -> None:
        path = write(self.at("d.jsonl"), '{"n": 1}\n{"n": 2}{"n": 3}\n')
        with self.assertRaisesRegex(ValueError, r"d\.jsonl, linha 2: "):
            journal.read(path)
        code, said, wrong = run("analyze", NINE, "--only", "calmo_1", "--journal", path)
        self.assertEqual(code, 3)
        self.assertIn("Giro_calmo_1: nota", said)                 # a medida aparece mesmo sem dar para anotar
        self.assertIn("linha 2", wrong)


class Lists(Folder):
    """O que some calado e o que quebra por dentro."""

    def test_repeated_and_broken_gestures_are_told(self) -> None:
        twice = [Gesture("Giro_a_1", 1, hand_point(3), (540.0, y), 0.2).to_dict() for y in (1200.0, 1000.0)]

        def saved(gestures) -> str:
            return write(self.at("g.json"), json.dumps({"formato": "motion-lens.lista-de-gestos", "versao": 1, "gestos": gestures}))

        with self.assertRaisesRegex(ValueError, "Nome repetido na lista de gestos: Giro_a_1"):
            load_gestures(saved(twice))
        with self.assertRaisesRegex(ValueError, r"g\.json: o gesto 1 nao traz 'dedo'"):
            load_gestures(saved([{"nome": "a_b_0", "slot": 0}]))
        with self.assertRaisesRegex(ValueError, r"g\.json: nao e uma lista de gestos"):
            load_gestures(write(self.at("g.json"), "[]"))

    def test_show_has_no_ceiling(self) -> None:
        _code, said, _wrong = run("sweep", "--recipe", RECIPE, "--show", "30")
        self.assertGreater(int(re.search(r"(\d+) com alerta", said)[1]), 30)
        self.assertEqual(said.count("(nota "), 30)

    def test_slots_that_do_not_exist_are_told(self) -> None:
        tracks = load_tracks(MANY)
        tracks["Giro_medio_3"] = replace(tracks["Giro_medio_2"], name="Giro_medio_3", meta={**tracks["Giro_medio_2"].meta, "slot": 3})
        with self.assertRaisesRegex(ValueError, r"slots de 0 a 2.*Giro_medio_3 \(slot 3\)"):
            recipe_fit.fit_recipe(tracks, "Giro", None, None)
        one = Recipe.load(RECIPE)
        for part, key in ((one.data, "slots"), (one.data["lado"], "por_slot"), (one.data["borda"], "folga"), (one.data["cena"], "slots")):
            part[key] = part[key][:1]
        self.assertEqual(check(one), [])
        with self.assertRaisesRegex(ValueError, "Giro_calmo_1: o gesto pede o slot 1, e a receita so tem os slots: 0"):
            sweep.throws_from_recipe(one, standard_gestures("padrao"))
        # A conferência da busca, em gestos que ela não usou, fica nos slots da receita
        with mock.patch.object(search, "search", STOP) as work:
            run("search", "--recipe", one.save(self.at("um.json")), "--slot", "0", "--out", self.at("c.json"))
        self.assertEqual({g.slot for g in work.call_args.kwargs["unseen"]}, {0})

    def test_a_comparison_without_pairs_is_told(self) -> None:
        tracks = load_tracks(NINE)
        old = save_tracks(self.at("antes.json"), {k: tracks[k] for k in ("Giro_calmo_0", "Giro_calmo_1")})
        new = save_tracks(self.at("depois.json"), {k: tracks[k] for k in ("Giro_calmo_1", "Giro_calmo_2")})
        with mock.patch.object(evidence, "make_video", return_value=(new, "mp4", 2, 2)):
            code, _said, wrong = run("evidence", save_tracks(self.at("so.json"), {"Outro_calmo_1": tracks["Giro_calmo_1"]}), "--before", old, "--out", self.at("p"))
            self.assertEqual(code, 3)
            self.assertIn("Nenhuma gravacao com o mesmo nome. Antes: Giro_calmo_0, Giro_calmo_1. Depois: Outro_calmo_1", wrong)
            code, said, _wrong = run("evidence", new, "--before", old, "--out", self.at("p"))
        self.assertEqual(code, 0)
        self.assertIn("so no depois, sem comparacao: Giro_calmo_2", said)
        self.assertIn("so no antes, sem comparacao: Giro_calmo_0", said)


class Fit(Folder):
    def test_the_fall_of_another_game_is_given(self) -> None:
        known = Recipe.load(RECIPE)
        known.data["voo_s"], known.data["pouso"]["queda_s"] = 0.5, 0.1
        names = set(load_tracks(MANY))
        path = save_tracks(self.at("g.json"), sweep.throws_from_recipe(known, [g for g in standard_gestures("completo") if g.name in names]))
        code, _said, wrong = run("fit", path, "--flight-s", "0.5", "--out", self.at("r.json"))
        self.assertEqual(code, 3)
        low, high = map(float, re.search(r"voo \+ queda somam de (\S+) a (\S+) s", wrong).groups())
        self.assertTrue(low <= 0.6005 and high >= 0.5995, wrong)
        self.assertIn("--fall-s", wrong)
        code, said, wrong = run("fit", path, "--flight-s", "0.5", "--fall-s", "0.1", "--out", self.at("r.json"))
        self.assertEqual(code, 0, wrong)
        self.assertNotIn("FORA", said)
        self.assertEqual(Recipe.load(self.at("r.json")).data["pouso"]["queda_s"], 0.1)

    @unittest.skipUnless(GODOT, "defina ML_GODOT=<executavel do Godot 4> para provar ml_lancamento.gd")
    def test_the_game_of_the_recording_gets_its_own_speed(self) -> None:
        """A receita tirada de um jogo de 540 x 960 sai com a velocidade que ele mede, nos pixels dele."""
        first = {}
        for name, k in (("inteira", 1.0), ("metade", 0.5)):
            data = json.loads(read(MANY))
            data["tela"] = [int(v * k) for v in data["tela"]]
            for take in data["trilhas"].values():
                for row in take["quadros"]:
                    row.update({key: [v * k for v in row[key]] for key in ("px", "dedo") if key in row}, rastro=[])
            tracks = load_tracks(write(self.at("g.json"), json.dumps(data)))
            recipe = Recipe.load(RECIPE)
            recipe.data["cena"] = recipe_fit._scene(list(tracks.values()), 3)
            self.assertEqual(check(recipe), [])
            write(self.at("r.json"), json.dumps(recipe.data))
            first[name] = float(re.search(r"ANDA (\S+)", godot(self._dir.name, READER, self.at("r.json"), str(3000.0 * k)))[1])
        # O leitor mede em metros: a mesma mão, em outra tela, é a mesma carta no mundo
        self.assertAlmostEqual(first["metade"] / first["inteira"], 1.0, delta=0.01)


READER = """extends SceneTree
const Launcher := preload("PARTS/godot/ml_lancamento.gd")
func _xf(d: Dictionary) -> Transform3D:
	var v: Array = d["base"] + d["pos"]
	return Transform3D(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]), Vector3(v[6], v[7], v[8]), Vector3(v[9], v[10], v[11]))
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var recipe := Launcher.read(args[0])
	var eye := _xf(recipe["cena"]["camera"])
	var from := Transform3D(eye.basis.scaled(Vector3.ONE * 0.3), eye * Vector3(0.1, -0.5, -2.5))
	var fly := Launcher.new(recipe, 1, from, _xf(recipe["cena"]["slots"][1]), eye, {"vel": Vector2(0, -float(args[1])), "flick": Vector2(0, -0.6)})
	print("ANDA ", fly.at(0.001)["xf"].origin.distance_to(fly.at(0.0)["xf"].origin) * 1000.0)
	quit()
"""
SAVER = """extends SceneTree
const Recorder := preload("PARTS/godot/ml_gravador.gd")
func _initialize() -> void:
	_run()
func _take(rec: Recorder, node: Node3D, name: String) -> void:
	rec.start(node, name)
	for i in 6:
		node.position.x += 0.1
		await process_frame
		if i == 2:
			rec.release()
	rec.stop(node.transform)
func _run() -> void:
	root.size = Vector2i(1080, 1920)
	await process_frame
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position.z = 5.0
	camera.make_current()
	var node := Node3D.new()
	root.add_child(node)
	var folder := OS.get_cmdline_user_args()[0]
	var rec := Recorder.new(camera, Vector2(1.0, 1.43))
	await _take(rec, node, "Vaso_a_1")
	var said := [rec.save(folder + "/um.json")]
	camera.position.x = 0.5
	await _take(rec, node, "Vaso_b_1")
	said.append(rec.save(folder + "/x/../um.json"))
	said.append(rec.save(folder + "/um.json"))
	await _take(rec, node, "Vaso_c_1")
	said.append(rec.save(folder + "/dois.json"))
	await _take(rec, node, "Vaso_a_1")
	said.append(rec.save(folder + "/um.json"))
	print("SALVOU ", said)
	quit()
"""


def godot(folder: str, code: str, *args: str) -> str:
    """Roda um script no projeto de prova, sem janela, e devolve o que o Godot disse."""
    script = write(os.path.join(folder, "prova.gd"), code.replace("PARTS", PARTS.replace("\\", "/")))
    return subprocess.run(
        [GODOT, "--headless", "--log-file", os.path.join(folder, "godot.log"), "--path", os.path.join(HERE, "godot_gravador"), "--fixed-fps", "60",
         "--quit-after", "2000", "--script", script, "--", *args],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace", timeout=100, check=False,
    ).stdout


@unittest.skipUnless(GODOT, "defina ML_GODOT=<executavel do Godot 4> para provar ml_gravador.gd")
class Recorder(Folder):
    def test_saving_again_loses_nothing(self) -> None:
        os.mkdir(self.at("x"))
        said = godot(self._dir.name, SAVER, self._dir.name.replace("\\", "/"))
        self.assertIn("SALVOU [0, 0, 33, 0, 0]", said)            # o terceiro save() não tinha trilha nova
        self.assertIn("nao ha trilha nova para salvar", said)
        self.assertIn("'Vaso_a_1' ja estava em", said)
        self.assertNotIn("SCRIPT ERROR", said)
        both, alone = load_tracks(self.at("um.json")), load_tracks(self.at("dois.json"))
        self.assertEqual((list(both), list(alone)), (["Vaso_a_1", "Vaso_b_1"], ["Vaso_c_1"]))
        for take in (*both.values(), *alone.values()):
            # Cada trilha com a sua câmera: a mudou de lugar entre um save() e outro
            self.assertLess(np.abs(take.camera.project(take.pos)[0] - take.px).max(), 0.01, take.name)
        self.assertFalse(alone["Vaso_c_1"].camera.moving)


class Pictures(Folder):
    """O mesmo instante e o mesmo quadro em todas as imagens."""

    def test_other_rates_are_compared_by_time(self) -> None:
        slow, fast = thrown(HOOK, 30.0), thrown(HOOK, 60.0)
        report = analyze_track(fast)
        with mock.patch.object(evidence_sheets, "_compare_cell", wraps=evidence_sheets._compare_cell) as cell:
            evidence_sheets.write_compare(slow, fast, self.at("c.png"), (None, report))
        cells = [(call.args[3], call.args[4]) for call in cell.call_args_list]
        pairs = [(a.ms(i), b.ms(j)) for (a, i), (b, j) in zip(cells[0::2], cells[1::2]) if i < len(a.track) and j < len(b.track)]
        self.assertGreater(len(pairs), 14)
        np.testing.assert_allclose(*zip(*pairs), atol=0.01)
        # A quebra cai em voo+3 da mais rápida, entre duas colunas, e mesmo assim é marcada
        with mock.patch.object(evidence_sheets, "warning_sign") as sign:
            evidence_sheets.write_compare(slow, fast, self.at("c.png"), (None, replace(report, issues=[i for i in report.alerts if i.kind == "quebra_de_direcao"])))
        self.assertEqual(sign.call_count, 1)

    def test_the_page_names_the_frame_of_the_pictures(self) -> None:
        track = thrown(HOOK, 120.0)
        report = analyze_track(track)
        with mock.patch.object(evidence, "make_video", return_value=(RECIPE, "mp4", 2, 2)):
            evidence.write_pack({track.name: track}, self.at("p"), {track.name: report})
        view = View(track, report)
        broke = next(i for i in report.alerts if i.kind == "quebra_de_direcao")
        drawn, real = (frame_name(k) for k in (view.flight(view.frame_of(broke.metadata["t"])), broke.metadata["flight_frame"]))
        self.assertNotEqual(drawn, real)
        self.assertIn(f"<b>{drawn}</b> ({real} na gravação) Quebra de direção", read(self.at("p", "index.html")))

    def test_the_video_counts_the_frames_of_the_recording(self) -> None:
        slow, fast = thrown(HOOK, 30.0), thrown(HOOK, 60.0)

        def bar(*tracks) -> str:
            film = evidence_video.Film(tracks, ["x"] * len(tracks), [BEFORE, AFTER][:len(tracks)], None, 320)
            with mock.patch.object(raster.Canvas, "text") as text:
                film._draw_bar(film.back.copy(), 1.0 / 3.0, 1.0)
            return text.call_args_list[0].args[2]

        self.assertEqual([bar(slow), bar(fast), bar(slow, slow), bar(slow, fast)], ["voo+10", "voo+20", "voo+10", "+333 ms"])
        # Os fantasmas são os três quadros anteriores do jogo, também a 30
        film = evidence_video.Film([slow], ["x"], [AFTER], None, 320)
        drawn = []

        def pose(shot, view, i, real=evidence_video.pose):
            drawn.append(view.flight(i))
            return real(shot, view, i)

        with mock.patch.object(evidence_video, "pose", pose):
            film._draw_card(film._shot(film.back.copy(), film.panels[0]), View(slow), 1.0 / 6.0, *(
                [film.rates[0]] if hasattr(film, "rates") else []), lambda i: evidence_video.pose(film._shot(film.back, film.panels[0]), View(slow), i))
        self.assertEqual(drawn, [2, 3, 4, 5])
        # E o caminho tem um ponto por quadro dele, mesmo no trecho lento, em que a pose desenhada fica entre dois
        with mock.patch.object(raster.Canvas, "disc") as disc:
            for _frame in film.frames((0.25,)):
                pass
        dots = {tuple(np.round(call.args[0], 3)) for call in disc.call_args_list if call.args[1] == 3.0}
        self.assertLessEqual(len(dots), film.end * 30.0 + 1.001)

    def test_the_table_follows_a_moving_camera(self) -> None:
        track = load_tracks(MANY)["Giro_rapido_1"]
        n, cam = len(track), track.camera
        moving = Camera(cam.origin + np.linspace(0.0, 1.0, n)[:, None] * [1.0, 0.0, 0.0], np.repeat(cam.basis[None], n, axis=0), cam.half, cam.screen)
        track = replace(track, camera=moving, px=None, finger=None, trails=None)
        film = evidence_video.Film([track], ["x"], [AFTER], None, 1280)
        when = round(film.lead * 60)
        image = next(rgb.copy() for k, (rgb, _s) in enumerate(film.frames((1.0,))) if k == when)
        rim = slot_rims(Shot(film.back.view(*film.panels[0]), film.center, film.scale), track, track.cut - 1, [(track.goal_pos, track.goal_base)])[0]
        points = np.concatenate([a + (b - a) * np.linspace(0.05, 0.95, 40)[:, None] for a, b in zip(rim, np.roll(rim, -1, 0))]).astype(int)
        lit = [image[y, x].min() > 60 for x, y in points if 2 < x < film.w - 2 and 2 < y < film.h - 2]
        self.assertGreater(np.mean(lit), 0.9)

    def test_every_sign_of_the_keyboard_has_a_drawing(self) -> None:
        box = [p.tolist() for p in raster._glyph("一")[0]]
        self.assertEqual([c for c in map(chr, range(33, 127)) if [p.tolist() for p in raster._glyph(c)[0]] == box], [])


if __name__ == "__main__":
    unittest.main(verbosity=1)
