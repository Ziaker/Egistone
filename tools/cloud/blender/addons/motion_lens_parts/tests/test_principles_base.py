"""O que todas as medidas de princípios usam: clipe, poses-chave, corrente do corpo e o resultado junto. Só NumPy."""
from __future__ import annotations

import json
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(os.path.dirname(HERE)), HERE]

import numpy as np  # noqa: E402

import boneco  # noqa: E402
from motion_lens_parts.principles import report, store  # noqa: E402
from motion_lens_parts.principles.clip import Clip, from_joints, ortho  # noqa: E402
from motion_lens_parts.principles.poses import find_poses, main_chain  # noqa: E402

RATES = (12, 24, 30, 60, 120)


def puppet(data, **more):
    return from_joints(data, chains=boneco.CHAINS, **more)


def creature(chains, **contract):
    """Corpo de dois ossos e cauda de quatro que nasce na ponta dele."""
    names = ["A", "B", "C1", "C2", "C3", "C4"]
    heads = np.tile(np.arange(6.0)[None, :, None] * (0, 0, 1), (5, 1, 1))
    return Clip(24, names, [-1, 0, 1, 2, 3, 4], heads, heads + (0, 0, 1.0), chains=chains, contract=contract)


class Base(unittest.TestCase):
    def test_body_chain(self):
        body, tail = ("A", "B"), ("C1", "C2", "C3", "C4")
        for name in ("Spine", "Chain_Corpo"):
            self.assertEqual(main_chain(creature({name: body, "Tail": tail})), body + tail, name)
        self.assertEqual(main_chain(creature({"Spine": body, "Tail": tail, "LeftLeg": ("C4",)})), body)
        self.assertEqual(main_chain(creature({"Spine": body, "Tail": tail}, corrente_principal="Tail")), tail)
        self.assertEqual(main_chain(creature({"Spine": body, "Tail": tail}, corrente_principal="Nada")), body + tail)
        self.assertEqual(main_chain(creature({})), ())
        self.assertEqual(main_chain(puppet(boneco.idle())), boneco.CHAINS["Spine"])

    def test_poses_on_the_same_path_are_all_found(self):
        """Ida e volta pelo mesmo caminho: os braços sobem três vezes, então há quatro descansos e três auges."""
        for fps in RATES:
            keys = [k.row / fps for k in find_poses(puppet(boneco.raise_arms(fps))).keys]
            for rest in (0, 1.2, 2.1, 3.1):
                self.assertLess(min(abs(k - rest) for k in keys), .16, (fps, rest, keys))

    def test_slice_keeps_frames_and_seconds(self):
        clip = puppet(boneco.punch(60), contract={"contatos": [.8], "pausas": [.9, 1.2], "poses_chave": [40]}, first=10)
        part = clip.slice(30, 90)
        self.assertEqual((part.count, part.first, part.frame(0)), (61, 40, 40))
        np.testing.assert_allclose(part.contract["contatos"], [.3])
        np.testing.assert_allclose(part.contract["pausas"], [[.4, .7]])
        self.assertEqual((part.contract["poses_chave"], clip.contract["contatos"]), ([40], [.8]))
        self.assertEqual([clip.frame(r) for r in (0, .5, 1.5, 2.5)], [10, 11, 12, 13])

    def test_point_on_the_camera_plane(self):
        view = ortho()
        view.matrix = np.array([[1.0, 0, 0, 0], [0, 0, 1, 0], [0, 1, 0, 0], [0, 1, 0, 0]])
        self.assertTrue(np.isnan(view.jacobian((0, 0, 0), 0)).all())

    def test_plain_words(self):
        for text, said in (("RightArm: pare", "Braço direito: pare"), ("o caminho de LeftHand", "o caminho da mão esquerda"), ("recuar RightForeArm", "recuar antebraço direito"),
                           ("Copa07 e RightArm2", "Copa07 e RightArm2")):
            self.assertEqual(report.readable(text), said)

    def test_report(self):
        for contract in ({}, {"contatos": .8}, {"pausas": [.2, .4]}, {"corrente_principal": "Nada"}, {"trilhos": "RightArm"}, {"foco": "Nada"}):
            for data in (boneco.punch(30, windup=False, follow=False), boneco.punch(30)):
                result = report.analyze(puppet(data, contract=contract, view=ortho(center=(0, 0, .5))))
                json.dumps(result, allow_nan=False)
                self.assertEqual(set(result["medidas"]), set(report.MODULES))
        wrong = report.analyze(puppet(boneco.punch(60, windup=False, follow=False)))
        self.assertIn("sem_antecipacao", [a["tipo"] for a in wrong["alertas"]])
        self.assertFalse([a for a in wrong["alertas"] if "Arm" in a["texto"] + a["corrigir"]])
        self.assertEqual(report.analyze(puppet(boneco.punch(60)))["alertas"], [])
        self.assertEqual(list(report.analyze(puppet(boneco.idle()), ("arcos",))["medidas"]), ["arcos"])
        with self.assertRaises(ValueError):
            report.analyze(puppet(boneco.idle()), ("arco",))

    def test_store(self):
        clip = puppet(boneco.walk(24), contract={"ciclo": True}, view=ortho())
        with tempfile.TemporaryDirectory() as folder:
            back = store.load(store.save(os.path.join(folder, "a.npz"), clip))
        self.assertEqual((back.names, back.chains, back.contract, back.size), (clip.names, clip.chains, clip.contract, clip.size))
        np.testing.assert_allclose(back.heads, clip.heads, atol=1e-6)


if __name__ == "__main__":
    unittest.main()
