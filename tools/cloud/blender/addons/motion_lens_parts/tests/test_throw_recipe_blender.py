"""A receita dentro do Blender: Actions editáveis, ida e volta, alças mexidas e a prévia assada.

blender --background --factory-startup --python-exit-code 1 --python test_throw_recipe_blender.py [-- Classe.teste ...]
"""
from __future__ import annotations

import os
import sys
import tempfile
import unittest

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
for folder in (os.path.dirname(os.path.dirname(HERE)), HERE):
    if folder not in sys.path:
        sys.path.insert(0, folder)

import motion_lens  # noqa: E402
from motion_lens_parts.sampler import iter_action_fcurves  # noqa: E402
from motion_lens_parts.throw import mathx  # noqa: E402
from motion_lens_parts.throw.blender_io import track_from_object  # noqa: E402
from motion_lens_parts.throw.recipe import CURVES, Recipe, Start, curve_at, play  # noqa: E402
from motion_lens_parts.throw.recipe_blender import FRAMES, TOLERANCE, actions_to_recipe, bake_preview, recipe_to_actions  # noqa: E402
from motion_lens_parts.throw.track import load_tracks  # noqa: E402
from test_throw_recipe import MIXED, RECIPE, busy_recipe  # noqa: E402


U = np.linspace(0.0, 1.0, 401)


def clean() -> None:
    """Uma cena só, sem objetos nem Actions."""
    bpy.context.window.scene = bpy.data.scenes[0]
    bpy.data.batch_remove([*bpy.data.scenes[1:], *bpy.data.objects, *bpy.data.actions])


def curves(action) -> dict:
    return {fc.data_path[2:-2]: fc for fc in iter_action_fcurves(action)}


def values(fc) -> np.ndarray:
    return np.array([fc.evaluate(float(u * FRAMES)) for u in U])


def state(action) -> list:
    """Tudo que alguém poderia estragar em uma Action."""
    return [action.name, tuple(action.frame_range), action["ml_receita"], sorted(
        (path, [(*p.co, *p.handle_left, *p.handle_right, p.interpolation, p.handle_left_type, p.handle_right_type) for p in fc.keyframe_points])
        for path, fc in curves(action).items())]


class RoundTrip(unittest.TestCase):
    def setUp(self) -> None:
        clean()

    def test_exact_for_any_valid_recipe(self) -> None:
        for recipe in (Recipe.load(RECIPE), busy_recipe(np.random.default_rng(1))):
            actions = recipe_to_actions(recipe)
            back, notes = actions_to_recipe(actions)
            self.assertEqual(back.to_dict(), recipe.to_dict())
            self.assertEqual(notes, [])
            for action, item in zip(actions, recipe.data["slots"]):
                drawn = curves(action)
                self.assertEqual(set(drawn), {f"{label}.{name}" for label in item for name in item[label]})
                for path, fc in drawn.items():
                    label, _dot, name = path.partition(".")
                    self.assertEqual(len(fc.keyframe_points), len(item[label][name]))
                    truth = curve_at(item[label][name], U)
                    self.assertLess(np.abs(values(fc) - truth).max(), 2e-6 * max(float(np.abs(truth).max()), 1.0), path)

    def test_editable_and_playable(self) -> None:
        """A propriedade do Empty anda com a linha do tempo, e toda curva existe nas duas forças para receber chaves."""
        action = recipe_to_actions(Recipe.load(RECIPE))[1]
        owner = bpy.data.objects["Giro_slot_1"]
        self.assertIs(owner.animation_data.action, action)
        self.assertEqual(set(owner.keys()), {f"{label}.{name}" for label in ("calmo", "forte") for name in CURVES})
        bpy.context.scene.frame_set(50)
        self.assertAlmostEqual(owner["calmo.inclina_x"], 35.0, 4)
        self.assertEqual(tuple(action.frame_range), (0.0, FRAMES))

    def test_making_actions_again_touches_nothing(self) -> None:
        recipe = Recipe.load(RECIPE)
        first = recipe_to_actions(recipe)
        before = [state(a) for a in first]
        second = recipe_to_actions(recipe)
        self.assertEqual([state(a) for a in first], before)
        self.assertEqual(len({a.name for a in (*first, *second)}), 6)


class Edited(unittest.TestCase):
    def setUp(self) -> None:
        clean()
        self.recipe = Recipe.load(RECIPE)
        self.actions = recipe_to_actions(self.recipe)
        self.fc = curves(self.actions[2])["calmo.desvio_x"]

    def read(self, extra: bool, path: str = "calmo.desvio_x", slot: int = 2, limit: float = TOLERANCE) -> list:
        """Lê de volta e confere: a curva mexida segue o desenho, as Actions não mudaram e o resto voltou número por número."""
        before = [state(a) for a in self.actions]
        back, notes = actions_to_recipe(self.actions)
        self.assertEqual([state(a) for a in self.actions], before)
        self.assertIn(f"slot {slot} {path}: mudou", notes[0])
        self.assertEqual("ganhou" in notes[0], extra, notes)
        label, _dot, name = path.partition(".")
        keys = back.data["slots"][slot][label].pop(name)
        want = self.recipe.to_dict()
        want["slots"][slot][label].pop(name, None)
        self.assertEqual(back.to_dict(), want)
        drawn = values(curves(self.actions[slot])[path])
        self.assertLess(np.abs(curve_at(keys, U) - drawn).max(), 1.02 * limit * np.ptp(drawn))
        self.assertTrue(all(b[0] > a[0] for a, b in zip(keys[:-1], keys[1:])))
        return keys

    def test_new_value_and_slope_come_back_clean(self) -> None:
        key = self.fc.keyframe_points[2]
        for part in (key.co, key.handle_left, key.handle_right):
            part[1] += 30.0
        self.fc.update()
        was = self.recipe.data["slots"][2]["calmo"]["desvio_x"]
        self.assertEqual(self.read(extra=False), [*was[:2], [was[2][0], round(was[2][1] + 30.0, 3), *was[2][2:]], *was[3:]])

    def test_handle_away_from_the_third_gains_keys(self) -> None:
        key = self.fc.keyframe_points[2]
        key.handle_right_type = key.handle_left_type = 'FREE'
        key.handle_right = (key.co[0] + 18.0, key.co[1] + 40.0)
        self.fc.update()
        self.read(extra=True)

    def test_key_dragged_in_time(self) -> None:
        self.fc.keyframe_points[2].co_ui = (50.0, 180.0)
        self.fc.update()
        keys = self.read(extra=True)
        self.assertIn(0.5, [k[0] for k in keys])

    def test_automatic_handles_need_no_extra_keys(self) -> None:
        for key in self.fc.keyframe_points[1:-1]:
            key.handle_left_type = key.handle_right_type = 'AUTO_CLAMPED'
        self.fc.update()
        self.assertEqual(len(self.read(extra=False)), len(self.fc.keyframe_points))

    def test_new_and_removed_keys(self) -> None:
        self.fc.keyframe_points.insert(80.0, 60.0)
        self.assertIn(0.8, [k[0] for k in self.read(extra=False)])
        # Sem a do meio, as alças das vizinhas ficam curtas para o trecho novo
        self.fc.keyframe_points.remove(self.fc.keyframe_points[1])
        self.fc.update()
        self.read(extra=True)

    def test_other_interpolations_are_followed(self) -> None:
        """Reta e BACK são cúbicas e cabem nas chaves que já existem; as outras ganham algumas."""
        bounce = curves(self.actions[0])["calmo.tamanho"]
        for kind, extra in (('LINEAR', False), ('BACK', False), ('SINE', True), ('QUINT', True)):
            with self.subTest(kind):
                for key in bounce.keyframe_points:
                    key.interpolation = kind
                bounce.update()
                self.read(extra, path="calmo.tamanho", slot=0)

    def test_a_jump_is_reported(self) -> None:
        self.fc.keyframe_points[2].interpolation = 'CONSTANT'
        self.fc.update()
        _back, notes = actions_to_recipe(self.actions)
        self.assertIn("ainda se afasta", " ".join(notes))

    def test_force_gains_and_loses_a_curve(self) -> None:
        owner = bpy.data.objects["Giro_slot_1"]
        action = self.actions[1]
        new = action.fcurve_ensure_for_datablock(owner, '["forte.tamanho"]')
        for x, y in ((0.0, 0.0), (50.0, 0.4), (100.0, 0.0)):
            new.keyframe_points.insert(x, y)
        action.layers[0].strips[0].channelbags[0].fcurves.remove(curves(action)["forte.esticao"])
        back, notes = actions_to_recipe(self.actions)
        self.assertEqual([k[:2] for k in back.data["slots"][1]["forte"]["tamanho"]], [[0.0, 0.0], [0.5, 0.4], [1.0, 0.0]])
        self.assertNotIn("esticao", back.data["slots"][1]["forte"])
        self.assertEqual(sorted(notes), ["slot 1 forte.esticao: sem chaves, passa a valer a curva calmo", "slot 1 forte.tamanho: mudou"])

    def test_copies_and_names_are_accepted(self) -> None:
        """Quem corrige uma Action corrige uma cópia: ela vale tanto quanto a original, e um slot só também serve."""
        copy = self.actions[2].copy()
        curves(copy)["calmo.desvio_x"].keyframe_points[2].co[1] += 5.0
        back, notes = actions_to_recipe([copy.name])
        self.assertEqual(notes, ["slot 2 calmo.desvio_x: mudou"])
        self.assertEqual(back.data["slots"][:2], self.recipe.data["slots"][:2])

    def test_what_cannot_play_is_an_error(self) -> None:
        self.fc.keyframe_points[0].co[1] = 12.0
        self.fc.update()
        with self.assertRaisesRegex(ValueError, "comeca em 12 e a carta pularia ao soltar"):
            actions_to_recipe(self.actions)
        with self.assertRaisesRegex(ValueError, "Actions criadas por recipe_to_actions"):
            actions_to_recipe([bpy.data.actions.new("Outra")])
        with self.assertRaisesRegex(ValueError, "uma por slot"):
            actions_to_recipe([self.actions[0], self.actions[0].copy()])


class Preview(unittest.TestCase):
    def setUp(self) -> None:
        clean()

    def test_baked_frames_are_the_ones_of_play(self) -> None:
        recipe = Recipe.load(RECIPE)
        actions = recipe_to_actions(recipe)
        before = [state(a) for a in actions]
        takes = load_tracks(MIXED)
        for name, fps in (("Giro_calmo_0", 60.0), ("Giro_mesa_540x1240_diag_dir_f065_2", 60.0), ("Giro_rapido_1", 30.0)):
            for drag in (None, takes[name]):
                start, slot = Start.from_track(takes[name]), takes[name].meta["slot"]
                want = play(recipe, slot, start, fps, None if drag is None else drag.resampled(fps))
                made = bake_preview(recipe, slot, start, fps=fps, drag=None if drag is None else drag.resampled(fps))
                self.assertEqual(bpy.context.scene.name, made["scene"])
                self.assertEqual(made["release_frame"], None if drag is None else made["frames"][0] + want.cut - 1)
                got = track_from_object(bpy.context, bpy.data.objects[made["object"]])
                self.assertEqual((len(got), got.cut), (len(want), want.cut))
                with self.subTest(name=name, drag=drag is not None):
                    self.assertLess(np.abs(np.diff(got.t) - np.diff(want.t)).max(), 1e-6)
                    self.assertLess(mathx.norm(got.pos - want.pos).max(), 1e-5)
                    self.assertLess(mathx.norm(got.px - want.px).max(), 0.01)
                    self.assertLess(mathx.angle_between_quats(got.quats, want.quats).max(), 1e-3)
                    self.assertLess(np.abs(got.base - want.base).max(), 1e-5)
                    self.assertLess(np.abs(got.corpo - want.corpo).max() + np.abs(got.bend - want.bend).max(), 1e-5)
                    self.assertLess(np.abs(got.goal_pos - want.goal_pos).max() + np.abs(got.goal_base - want.goal_base).max(), 1e-5)
        self.assertEqual([state(a) for a in actions], before)


class Panel(unittest.TestCase):
    """Os botões da receita: abrir, assar e salvar."""

    def setUp(self) -> None:
        clean()
        if not hasattr(bpy.types.Scene, "motion_lens_target"):
            motion_lens.register()

    def test_open_edit_bake_save(self) -> None:
        with self.assertRaisesRegex(RuntimeError, "abra uma receita primeiro"):
            bpy.ops.motionlens.bake_recipe()
        self.assertEqual(bpy.ops.motionlens.recipe_to_actions(filepath=RECIPE), {'FINISHED'})
        first, scene = bpy.context.active_object, bpy.context.scene
        self.assertEqual((first.name, len(bpy.context.selected_objects)), ("Giro_slot_0", 3))
        curves(first.animation_data.action)["calmo.tamanho"].keyframe_points[1].co[1] = 0.5
        # Com um Empty ativo, só o slot dele; e a prévia já traz a curva mexida
        self.assertEqual(bpy.ops.motionlens.bake_recipe(gesture="calmo"), {'FINISHED'})
        self.assertEqual((bpy.context.scene.name, len(bpy.data.scenes)), ("Giro_calmo_0", 2))
        track = track_from_object(bpy.context, bpy.context.active_object)
        seen = track.size / track.depth
        self.assertGreater(seen.max() / seen[-1], 1.2)
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "nova")
            self.assertEqual(bpy.ops.motionlens.recipe_from_actions(filepath=path), {'FINISHED'})
            self.assertEqual(Recipe.load(path + ".json").data["slots"][0]["calmo"]["tamanho"][1][1], 0.5)
            # Sem nome não há o que gravar: antes saía um arquivo chamado ".json"
            here = os.getcwd()
            os.chdir(folder)
            try:
                for nameless in ("", "  ", folder + os.sep, os.path.join(folder, ".json")):
                    with self.assertRaisesRegex(RuntimeError, "Diga o nome do arquivo"):
                        bpy.ops.motionlens.recipe_from_actions(filepath=nameless)
            finally:
                os.chdir(here)
            self.assertEqual(os.listdir(folder), ["nova.json"])
        # Sem nenhum deles ativo, os três; e a mesma receita aberta duas vezes não se resolve em silêncio
        self.assertEqual(bpy.ops.motionlens.bake_recipe(), {'FINISHED'})
        self.assertEqual(len(bpy.data.scenes), 5)
        bpy.context.window.scene = scene
        bpy.ops.motionlens.recipe_to_actions(filepath=RECIPE)
        with self.assertRaisesRegex(RuntimeError, "uma por slot"):
            bpy.ops.motionlens.bake_recipe()


if __name__ == "__main__":
    chosen = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    module, loader = sys.modules[__name__], unittest.defaultTestLoader
    suite = loader.loadTestsFromNames(chosen, module) if chosen else loader.loadTestsFromModule(module)
    if not unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful():
        sys.exit(1)
