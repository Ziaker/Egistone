"""Testes da varredura pela receita e da busca em laço fechado. Python puro."""
from __future__ import annotations

import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PARTS = os.path.dirname(HERE)
sys.path.insert(0, os.path.dirname(PARTS))

from motion_lens_parts.throw import search, sweep  # noqa: E402
from motion_lens_parts.throw.gestures import standard_gestures  # noqa: E402
from motion_lens_parts.throw.recipe import CURVES, PROGRESS, Recipe, check, curve_at  # noqa: E402

RECIPE = os.path.join(PARTS, "docs", "giro_do_jogo.json")
U = np.linspace(0.0, 1.0, 201)
# A receita guardada e a do Giro de 22/12, que ja solta a carta desfazendo a inclinacao da mao. Nenhum botao de esticao mexe nisso:
# para medir so o problema plantado, a inclinacao fica fora da conta.
ONLY_STRETCH = {"spin_reverse_deg": 60.0}


class Knobs(unittest.TestCase):
    def setUp(self) -> None:
        self.recipe = Recipe.load(RECIPE)
        self.data = self.recipe.to_dict()

    def test_every_curve_has_a_knob(self) -> None:
        found = search.knobs(self.data)
        self.assertEqual({k.path[-1] for k in found if len(k.path) == 4}, set(CURVES))
        self.assertEqual([k.name for k in found if k.kind == search.HOLD], [f"slots.{i}.calmo (espera)" for i in range(3)])
        self.assertEqual({k.slot for k in found}, {None, 0, 1, 2})
        names = {k.path[0] for k in found}
        for creators in ("voo_s", "voltas", "lado", "borda", "pouso", "cena"):
            self.assertNotIn(creators, names, "decisao do criador nao pode ser botao")

    def test_only(self) -> None:
        some = search.knobs(self.data, ["slots.1", "inicio"])
        self.assertTrue(some)
        self.assertEqual({k.path[0] for k in some}, {"slots", "inicio"})
        self.assertEqual({k.slot for k in some}, {1, None})

    def test_turned_recipe_still_plays(self) -> None:
        """Qualquer botão, girado ao máximo para os dois lados, dá uma receita sem problema de formato."""
        for knob in search.knobs(self.data):
            for amount in (0.3, -0.3):
                if not knob.allows(amount, 0.3):
                    self.assertEqual(knob.kind, search.HOLD)
                    continue
                turned = search.turn(self.data, {knob: amount})
                self.assertEqual(check(Recipe(turned)), [], f"{knob.name} {amount:+.0%}")
                at_top = knob.path[0] == "inicio" and self.data["inicio"][knob.path[1]] == 1.0 and amount > 0.0
                self.assertTrue(turned != self.data or at_top, f"{knob.name} {amount:+.0%} nao mudou nada")

    def test_the_original_is_never_touched(self) -> None:
        before = self.recipe.to_dict()
        search.turn(self.data, {k: 0.2 for k in search.knobs(self.data)})
        self.assertEqual(self.data, before)

    def test_new_key_in_the_middle_keeps_the_drawing(self) -> None:
        curve = [[0.0, 0.0, 0.0, 0.7], [1.0, 1.0, -0.4, 0.0]]
        split = [list(k) for k in curve]
        search._split(split)
        self.assertEqual(len(split), 3)
        np.testing.assert_allclose(curve_at(split, U), curve_at(curve, U), atol=1e-12)

    def test_wait_only_delays(self) -> None:
        """Espera: a rota autoral fica parada até ali e depois faz o mesmo desenho, mais depressa."""
        knob = next(k for k in search.knobs(self.data) if k.kind == search.HOLD and k.slot == 0)
        turned = search.turn(self.data, {knob: 0.2})["slots"][0]["calmo"]
        for name in search.ROUTE:
            was, now = self.data["slots"][0]["calmo"][name], turned[name]
            np.testing.assert_allclose(curve_at(now, np.linspace(0.0, 0.2, 9)), 0.0, atol=1e-12)
            np.testing.assert_allclose(curve_at(now, 0.2 + 0.8 * U), curve_at(was, U), atol=1e-9)
        self.assertEqual(turned["giro"], self.data["slots"][0]["calmo"]["giro"])

    def test_later_means_later(self) -> None:
        """Tempo para mais: o progresso chega depois, sem sair das pontas."""
        knob = next(k for k in search.knobs(self.data) if k.path == ("slots", 1, "calmo", "progresso"))
        self.assertEqual(knob.kind, search.TIME)
        self.assertIn("progresso", PROGRESS)
        was = curve_at(self.data["slots"][1]["calmo"]["progresso"], U)
        now = curve_at(search.turn(self.data, {knob: 0.3})["slots"][1]["calmo"]["progresso"], U)
        self.assertTrue(np.all(now <= was + 1e-9))
        self.assertGreater(float(np.max(was - now)), 0.05)
        np.testing.assert_allclose(now[[0, -1]], [0.0, 1.0], atol=1e-12)


class FromRecipe(unittest.TestCase):
    def test_throws_are_complete(self) -> None:
        gestures = standard_gestures("padrao")
        tracks = sweep.throws_from_recipe(Recipe.load(RECIPE), gestures)
        self.assertEqual(list(tracks), [g.name for g in gestures])
        for g, track in zip(gestures, tracks.values()):
            self.assertTrue(track.has_gesture)
            self.assertEqual(track.meta["slot"], g.slot)
            self.assertEqual(track.meta["familia"], g.family)
            np.testing.assert_allclose(track.pos[-1], track.goal_pos, atol=1e-9)


class Search(unittest.TestCase):
    def test_undoes_a_planted_problem(self) -> None:
        """Estica demais a curva de esticão: a busca tem de trazê-la de volta sozinha, e sem mexer no original."""
        recipe = Recipe.load(RECIPE)
        for slot in recipe.data["slots"]:
            for part in slot.values():
                part["esticao"] = [[u, 2.2 * v, a, b] for u, v, a, b in part["esticao"]]
        before = recipe.to_dict()
        gestures = [g for g in standard_gestures("padrao") if g.slot == 1]
        result, report = search.search(recipe, gestures, ONLY_STRETCH, only=["esticao"], seconds=20.0)
        self.assertEqual(recipe.to_dict(), before)
        self.assertEqual(check(result), [])
        self.assertLess(report["cost"]["after"], 0.8 * report["cost"]["before"])
        self.assertTrue(report["changes"])
        self.assertTrue(all(abs(c["amount"]) <= 0.30 + 1e-9 for c in report["changes"]))
        self.assertIn("quem decide", search.to_text(report))

    def test_says_what_it_does_to_gestures_it_never_saw(self) -> None:
        recipe, saved = Recipe.load(RECIPE), []
        for slot in recipe.data["slots"]:
            for part in slot.values():
                part["esticao"] = [[u, 2.2 * v, a, b] for u, v, a, b in part["esticao"]]
        seen = [g for g in standard_gestures("padrao") if g.slot == 1][:1]
        result, report = search.search(recipe, seen, ONLY_STRETCH, only=["1.calmo.esticao", "1.forte.esticao"], seconds=15.0, unseen=standard_gestures("padrao"), keep=saved.append)
        far = report["unseen"]
        self.assertEqual(report["seen"]["gestures"], 1)
        self.assertIn("Nos gestos da busca: com alerta", search.to_text(report))
        report["seen"]["fell"] = [{"name": "Giro_rapido_2", "before": 96.1, "after": 93.9}]
        self.assertIn("Os que mais perdem: Giro_rapido_2 96.1 -> 93.9", search.to_text(report))
        self.assertEqual(far["gestures"], 8)
        self.assertEqual(saved[0].to_dict(), result.to_dict())
        self.assertGreater(far["better"], 0)
        self.assertIn("Conferida em 8 gestos que a busca nao usou", search.to_text(report))
        report["unseen"]["grew"] = {"chega_freando": [1, 41]}
        self.assertIn("ATENCAO, defeitos que ela cria ou aumenta neles: chega_freando 1 -> 41", search.to_text(report))

    def test_reach_has_a_range(self) -> None:
        for reach in (-0.3, 0.0, 1.0, 2.0):
            with self.assertRaisesRegex(ValueError, "reach precisa ficar entre"):
                search.search(Recipe.load(RECIPE), standard_gestures("padrao"), reach=reach)

    def test_unknown_knob_is_an_error(self) -> None:
        with self.assertRaisesRegex(ValueError, "inventado"):
            search.search(Recipe.load(RECIPE), standard_gestures("padrao"), only=["inventado"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
