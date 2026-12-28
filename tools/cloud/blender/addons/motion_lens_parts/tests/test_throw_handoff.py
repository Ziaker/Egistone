"""Continuidade do gesto (handoff.py) e influência do gesto no conjunto (influence.py). Python puro.

    python -X utf8 test_throw_handoff.py

A numeração é a dos testes obrigatórios do criador. Os números esperados do Giro antigo são os da tabela dele.
"""
from __future__ import annotations

from dataclasses import replace
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))

from motion_lens_parts.models import CATEGORY_HANDOFF  # noqa: E402
from motion_lens_parts.scoring import compute_scores  # noqa: E402
from motion_lens_parts.throw import mathx  # noqa: E402
from motion_lens_parts.throw.handoff import analyze_handoff  # noqa: E402
from motion_lens_parts.throw.influence import analyze_influence  # noqa: E402
from motion_lens_parts.throw.result import PROFILE, Take, for_score  # noqa: E402
from motion_lens_parts.throw.synth import make_throw, random_gesture  # noqa: E402
from motion_lens_parts.throw.track import load_tracks  # noqa: E402


OLD = load_tracks(os.path.join(HERE, "dados", "giro_antigo.json"))
NOW = load_tracks(os.path.join(HERE, "dados", "giro_jogo.json"))
HELD = load_tracks(os.path.join(HERE, "dados", "giro_solto_da_mao.json"))      # o Giro de 23/12: a carta presa na mao cede pouco ao dedo
CALM, PULLED = [f"Giro_calmo_{k}" for k in range(3)], [f"Giro_{g}_{k}" for g in ("medio", "rapido") for k in range(3)]

# Gestos dos testes de defeito: puxão reto, na diagonal, contra o slot e fraco; e a carta solta parada
STRONG, SIDEWAYS = {"gesture": (0.0, -3300.0)}, {"gesture": (1500.0, -1500.0), "release_px": (430.0, 1310.0)}
AGAINST, WEAK = {"gesture": (1200.0, -1700.0), "slot": 0}, {"gesture": (-500.0, -900.0), "release_px": (600.0, 1250.0)}
RESTING = {"gesture": (0.0, 0.0), "release_px": (520.0, 1180.0)}
MOVING, ALL = (STRONG, SIDEWAYS, AGAINST, WEAK), (STRONG, SIDEWAYS, AGAINST, WEAK, RESTING)


def analyzed(track, limits=None):
    return analyze_handoff(Take(track, limits))


def channels(result) -> list[str]:
    return sorted(i.bone for i in result.issues)


def only(result, kind: str):
    """O único alerta desse tipo: um por acontecimento."""
    found = [i for i in result.issues if i.kind == kind]
    if len(found) != 1:
        raise AssertionError(f"{len(found)} alertas '{kind}' em vez de 1: {[i.detail for i in result.issues]}")
    return found[0]


def note(track) -> float:
    """O que este pilar tira ou deixa na nota geral, com os outros limpos."""
    return compute_scores(for_score(analyzed(track).issues), int(round(track.flight_duration * 24)), PROFILE)[0]


class OldGiro(unittest.TestCase):
    """1. Os defeitos 1, 2, 4 e 6 do criador, achados no Giro antigo com quadro e valor."""

    def test_numbers_of_his_table(self) -> None:
        table = {  # ao soltar (px/s, graus) e o primeiro quadro do voo
            "Giro_rapido_0": (3338, -98, 3056, 138), "Giro_rapido_1": (3311, -84, 3044, 138), "Giro_rapido_2": (3483, -70, 3029, 41),
            "Giro_calmo_0": (0, None, 2907, 138), "Giro_calmo_2": (0, None, 2907, 41),
        }
        for name, (hand, heading, first, turned) in table.items():
            m = analyzed(OLD[name]).measures
            self.assertAlmostEqual(m["hand_last_speed_px_s"], hand, delta=1.0, msg=name)
            self.assertAlmostEqual(m["first_frame_speed_px_s"], first, delta=1.0, msg=name)
            if heading is not None:
                expected = abs(float(mathx.wrap_deg(turned - heading)))
                self.assertAlmostEqual(m["direction_by_frame_deg"][0], expected, delta=2.0, msg=name)

    def test_1_recoil_against_the_gesture(self) -> None:
        for name in PULLED:
            issue = only(analyzed(OLD[name]), "tranco_para_tras")
            self.assertEqual((issue.severity, issue.metadata["flight_frame"], issue.metadata["phase"]), ("ALTO", 1, "passagem"), name)
            self.assertTrue(109.0 <= issue.metadata["measured"] <= 140.0, f"{name}: {issue.detail}")   # "110 a 140 graus em um quadro"
            self.assertGreater(issue.metadata["recoil_px"], 15.0)
        for name in CALM:                                                                              # parada: nao ha gesto a contrariar
            self.assertNotIn("direcao", channels(analyzed(OLD[name])))

    def test_2_speed_without_relation_to_the_gesture(self) -> None:
        for name in CALM:
            issue = only(analyzed(OLD[name]), "velocidade_solta_do_gesto")
            self.assertEqual((issue.severity, issue.metadata["flight_frame"]), ("ALTO", 1), name)
            self.assertAlmostEqual(issue.metadata["measured"], 0.29, delta=0.005)                      # larguras, de quem estava parada
        for name in PULLED:
            issue = only(analyzed(OLD[name]), "velocidade_solta_do_gesto")
            self.assertEqual(issue.metadata["flight_frame"], 3, name)                                  # "em 2 ou 3 quadros"
        for name in ("Giro_rapido_0", "Giro_rapido_2"):                                                # "cerca de 5 vezes"
            self.assertAlmostEqual(only(analyzed(OLD[name]), "velocidade_solta_do_gesto").metadata["measured"], 4.75, delta=0.1)

    def test_4_shape_swap(self) -> None:
        for k in range(3):                                                                             # "1,17 para 0,88 e 0,17 para 0 em um quadro"
            found = {i.bone: i for i in analyzed(OLD[f"Giro_rapido_{k}"]).issues if i.kind == "troca_de_forma"}
            for channel, before, after in (("esticao", "1.1", "0.88"), ("curvatura", "0.17", "0.00")):
                self.assertEqual((found[channel].severity, found[channel].metadata["flight_frame"]), ("ALTO", 1))
                self.assertRegex(found[channel].detail, rf"vai de {before}[0-9]* para {after} (e o da largura .*)?no voo[+]1 ")
            m = analyzed(OLD[f"Giro_rapido_{k}"]).measures
            self.assertAlmostEqual(m["stretch_before"][1], 1.17, delta=0.015)
            self.assertAlmostEqual(m["stretch_after_first_frame"][1], 0.88, delta=0.005)

    def test_6_loose_spin(self) -> None:
        for name in CALM + PULLED:
            issue = only(analyzed(OLD[name]), "giro_solto")
            self.assertEqual((issue.severity, issue.metadata["flight_frame"]), ("ALTO", 1), name)
            self.assertTrue(17.0 < issue.metadata["measured"] < 30.0, issue.detail)
            back, main = ("horario", "anti-horario") if name.endswith("2") else ("anti-horario", "horario")
            self.assertIn(f"no sentido {back} ate", issue.detail)
            self.assertIn(f"so entao gira no {main} ", issue.detail)


class GiroOfToday(unittest.TestCase):
    """O Giro que está no jogo: sem os quatro defeitos da passagem; o esticão passa um pouco dos 3% por quadro, e a inclinação
    da mão é desfeita ao soltar em todo puxão."""

    def test_only_the_stretch_and_the_tilt_pass_the_limit(self) -> None:
        for name, track in NOW.items():
            result = analyzed(track)
            tilt = {"calmo": set(), "medio": {("inclinacao_solta", "inclinacao", "ALTO")}, "rapido": {("inclinacao_solta", "inclinacao", "BAIXO")}}
            found = {(i.kind, i.bone, i.severity) for i in result.issues}
            self.assertEqual(found - {("forma_muda_rapido", "esticao", "BAIXO")}, tilt[name.split("_")[1]], name)
            # Conferido no esticao cru, quadro a quadro: de 2,7% (calmo_2) a 5,4% (rapido_0), largura e altura juntas
            self.assertTrue(0.026 < result.measures["stretch_change_per_frame"] < 0.055, name)
            if name in PULLED:
                self.assertLess(result.measures["direction_change_deg"], 20.0)
                self.assertTrue(0.8 <= result.measures["speed_ratio"] <= 1.25, name)

    def test_tilt_of_the_hand_is_undone(self) -> None:
        """Conferido na normal crua da carta, quadro a quadro: a 208 a 212 graus/s na mão, e o primeiro quadro do voo já volta."""
        for k in range(3):
            track = NOW[f"Giro_medio_{k}"]
            normal = track.rot[:, :, 2]
            steps = np.degrees(np.cross(normal[:-1], normal[1:]))
            i = track.cut - 1
            self.assertLess(float(steps[i] @ steps[i - 1]), 0.0)                 # trocou de sentido no primeiro passo do voo
            issue = only(analyzed(track), "inclinacao_solta")
            self.assertAlmostEqual(issue.metadata["measured"], 13.9, delta=0.3)
            self.assertEqual(issue.metadata["flight_frame"], 1)
            self.assertIn("na mao a borda de baixo da carta vinha para perto de quem ve, a 3.5 graus por quadro", issue.detail)
            self.assertEqual([b["limit_name"] for b in issue.metadata["creator_limits"]], ["spin_reverse_window_s"])

    def test_size_in_the_world_is_told_apart_from_the_screen(self) -> None:
        for name, track in NOW.items():
            result = analyzed(track)
            self.assertNotIn("tamanho", channels(result), name)
            self.assertTrue(any("a distancia da camera compensa" in n for n in result.notes), name)
        self.assertFalse(any("a distancia da camera compensa" in n for n in analyzed(make_throw(**STRONG)).notes))

    def test_every_alert_says_what_to_do(self) -> None:
        for track in [*OLD.values(), *NOW.values()]:
            for issue in analyzed(track).issues:
                self.assertTrue(issue.metadata["cause"] and issue.metadata["change"] and issue.metadata["phase"] == "passagem", issue.detail)
                self.assertTrue((issue.detail + issue.metadata["cause"] + issue.metadata["change"]).isascii(), issue.detail)


class CleanThrow(unittest.TestCase):
    """2. Movimento contínuo de propósito: nenhum alerta. 4. Solta parada: nenhuma direção é cobrada."""

    def test_two_hundred_gestures(self) -> None:
        rng = np.random.default_rng(2026)
        for _ in range(200):
            gesture = random_gesture(rng)
            result = analyzed(make_throw(**gesture))
            self.assertEqual([i.detail for i in result.issues], [], gesture)

    def test_released_at_rest(self) -> None:
        for slot in range(3):
            result = analyzed(make_throw(slot=slot, **RESTING))
            self.assertTrue(result.measures["at_rest"])
            self.assertEqual(result.issues, [])
            for key in ("direction_change_deg", "speed_ratio", "speed_burst", "gesture_direction_deg"):
                self.assertIsNone(result.measures[key], key)

    def test_finger_that_stops_before_letting_go_is_at_rest(self) -> None:
        # Puxao forte, mas o dedo ja estava parado havia 100 ms: o que vale e o fim do gesto
        track = OLD["Giro_rapido_0"]
        still = 6
        order = np.r_[np.arange(track.cut), np.full(still, track.cut - 1), np.arange(track.cut, len(track))]
        paused = replace(
            track, t=track.t[0] + np.arange(len(order)) / 60.0, cut=track.cut + still,
            **{key: getattr(track, key)[order] for key in ("pos", "base", "corpo", "bend", "finger", "px")},
        )
        result = analyzed(paused)
        self.assertTrue(result.measures["at_rest"])
        self.assertNotIn("direcao", channels(result))


class PlantedDefect(unittest.TestCase):
    """3. Um defeito por vez acusa só o canal certo, grande ou perto do menor que se vê."""

    CASES = (  # defeito, canal, tipos aceitos, tamanhos (perto do menor visivel e grandes), gestos
        ("direction", "direcao", {"quebra_de_direcao"}, (21.0, -21.0, 45.0, -60.0), MOVING),
        ("speed", "velocidade", {"velocidade_solta_do_gesto"}, (0.72, 1.32, 0.4, 2.0), MOVING),
        ("position", "posicao", {"pulo_de_posicao"}, (27.0, -27.0, 90.0), ALL),
        ("rotation", "rotacao", {"pulo_de_rotacao"}, (8.0, -8.0, 45.0), ALL),
        ("spin_rate", "giro", {"giro_solto", "tranco_no_giro"}, (900.0, -900.0, 2500.0), ALL),
        ("spin_reverse", "giro", {"giro_solto"}, (8.0, 40.0), ALL),
        ("tilt_reverse", "inclinacao", {"inclinacao_solta"}, (6.0, -6.0, 14.0, -25.0), ALL),
        ("size", "tamanho", {"troca_de_forma"}, (0.05, -0.05, 0.3), ALL),
        ("stretch", "esticao", {"troca_de_forma"}, (0.05, -0.05, 0.3), ALL),
        ("bend", "curvatura", {"troca_de_forma"}, (0.07, -0.07, 0.3), ALL),
    )

    def test_only_the_right_channel(self) -> None:
        for defect, channel, kinds, sizes, gestures in self.CASES:
            for size in sizes:
                for gesture in gestures:
                    with self.subTest(defect=defect, size=size, gesture=gesture):
                        result = analyzed(make_throw(defects={defect: size}, **gesture))
                        self.assertEqual(channels(result), [channel], [i.detail for i in result.issues])
                        self.assertIn(result.issues[0].kind, kinds)
                        self.assertLessEqual(result.issues[0].metadata["flight_frame"], 3)

    def test_recoil_is_told_apart_from_a_turn(self) -> None:
        for gesture in (STRONG, SIDEWAYS):
            result = analyzed(make_throw(defects={"recoil": 200.0}, **gesture))
            issue = only(result, "tranco_para_tras")
            self.assertGreater(issue.metadata["recoil_px"], 15.0)

    def test_tilt_that_was_already_dying_may_go_back(self) -> None:
        """A carta balançou no arraste e já tinha parado quando foi solta: inclinar para qualquer lado é do voo."""
        track = make_throw(defects={"tilt_reverse": 20.0}, drag_s=0.4, **{k: v for k, v in STRONG.items()})
        still = 6
        order = np.r_[np.arange(track.cut), np.full(still, track.cut - 1), np.arange(track.cut, len(track))]
        paused = replace(track, t=track.t[0] + np.arange(len(order)) / 60.0, cut=track.cut + still,
                         **{key: np.asarray(getattr(track, key))[order] for key in ("pos", "base", "corpo", "bend", "finger", "px")})
        self.assertNotIn("inclinacao", channels(analyzed(paused)))
        self.assertIn("inclinacao", channels(analyzed(track)))

    def test_tilt_and_spin_undone_together_are_one_event(self) -> None:
        result = analyzed(make_throw(spin_rate=-300.0, defects={"spin_rate": 600.0, "tilt_reverse": 14.0}, **STRONG))
        found = {i.kind: i for i in result.issues}
        self.assertEqual(sorted(found), ["giro_solto", "inclinacao_solta"])
        self.assertEqual(sorted(i.severity == "INFO" for i in found.values()), [False, True])
        # Uma volta grande de inclinacao arrasta um pouco do giro no plano: continua sendo um alerta so
        for gesture in ALL:
            result = analyzed(make_throw(defects={"tilt_reverse": -60.0}, **gesture))
            self.assertEqual([i.kind for i in result.issues if i.severity != "INFO"], ["inclinacao_solta"], gesture)

    def test_tilt_says_which_edge_was_coming(self) -> None:
        for size, edge in ((14.0, "cima"), (-14.0, "baixo")):
            track = make_throw(defects={"tilt_reverse": size}, **STRONG)
            i = track.cut - 1
            up = track.camera.at_sample(i).basis[:, 1]
            # A normal da carta aponta para quem ve; a borda de cima chega perto quando a normal desce na tela
            moved = float((track.rot[i, :, 2] - track.rot[i - 2, :, 2]) @ up) * (1.0 if track.rot[i, :, 2] @ track.camera.at_sample(i).basis[:, 2] > 0.0 else -1.0)
            self.assertEqual("cima" if moved < 0.0 else "baixo", edge)
            self.assertIn(f"a borda de {edge} da carta", only(analyzed(track), "inclinacao_solta").detail)

    def test_too_small_to_see_is_silent(self) -> None:
        for defect, size in (("tilt_reverse", 2.0), ("direction", 12.0), ("speed", 1.1), ("position", 9.0), ("rotation", 3.0), ("size", 0.012), ("stretch", 0.012), ("bend", 0.02)):
            for gesture in MOVING:
                result = analyzed(make_throw(defects={defect: size}, **gesture))
                self.assertEqual([i.detail for i in result.issues], [], (defect, gesture))


class SlowHandSpin(unittest.TestCase):
    """A carta ia para um lado bem devagar na mao e o voo gira para o outro: fica dito, sem pesar na nota."""

    def test_notice_without_weight(self) -> None:
        track = load_tracks(os.path.join(HERE, "dados", "giro_quinas.json"))["Giro_oposto_mao_centro_diag_esq_f040_2"]
        issue = only(analyzed(track), "giro_solto")
        self.assertEqual((issue.severity, issue.bone), ("INFO", "giro"))
        self.assertIn("nao pesa na nota", issue.detail)
        self.assertEqual(note(track), 100.0)

    def test_a_hand_that_does_not_turn_says_nothing(self) -> None:
        for name in CALM:
            self.assertNotIn("giro_solto", [i.kind for i in analyzed(HELD[name]).issues], name)


class SameMovement(unittest.TestCase):
    """5. A nota não depende da taxa de quadros. 6. Nem do sinal do quaternion."""

    def test_rates(self) -> None:
        rng = np.random.default_rng(9)
        for _ in range(12):
            gesture = random_gesture(rng)
            for defects in ({}, {"position": 60.0}, {"stretch": 0.15}, {"spin_reverse": 30.0}, {"tilt_reverse": 14.0}):
                notes = [note(make_throw(fps=fps, defects=defects, **gesture)) for fps in (30.0, 60.0, 120.0)]
                self.assertLessEqual(max(notes) - min(notes), 3.0, (gesture, defects, notes))

    def test_recordings_resampled(self) -> None:
        for name, track in NOW.items():
            notes = [note(track), *(note(track.resampled(fps)) for fps in (30.0, 120.0))]
            self.assertLessEqual(max(notes) - min(notes), 3.0, (name, notes))

    def test_quaternion_sign(self) -> None:
        for name in ("Giro_rapido_0", "Giro_medio_2"):
            plain = OLD[name]
            signs = np.where(np.arange(len(plain)) % 2 == 0, 1.0, -1.0)[:, None]
            at = np.linspace(plain.t[0], plain.t[-1], 97)
            np.testing.assert_allclose(mathx.rotation_steps(plain.quats * signs), mathx.rotation_steps(plain.quats), atol=1e-9)
            same = mathx.interp_quats(plain.t, plain.quats * signs, at)
            self.assertLess(mathx.angle_between_quats(same, mathx.interp_quats(plain.t, plain.quats, at)).max(), 1e-6)
            flipped = replace(plain)
            flipped.__dict__["quats"] = plain.quats * signs
            a, b = analyzed(plain), analyzed(flipped)
            self.assertEqual([i.detail for i in a.issues], [i.detail for i in b.issues])
            for key in ("windup_deg", "rotation_jump_deg", "spin_total_deg", "turn_rate_change_deg_per_frame"):
                self.assertAlmostEqual(a.measures[key], b.measures[key], places=6, msg=key)


class MissingData(unittest.TestCase):
    """8. Sem dados o pilar fica NAO_AVALIADO, com o motivo, e nunca vale 100."""

    def test_no_drag(self) -> None:
        track = OLD["Giro_rapido_0"]
        fly = slice(track.cut, None)
        alone = replace(track, cut=0, **{key: getattr(track, key)[fly] for key in ("t", "pos", "base", "corpo", "bend", "finger", "px")})
        result = analyzed(alone)
        self.assertIn("nao traz o arraste", result.reason)
        self.assertEqual((result.issues, result.measures), ([], {}))
        score = compute_scores([], 8, PROFILE, missing={CATEGORY_HANDOFF: result.reason})[1][CATEGORY_HANDOFF]
        self.assertIsNone(score.score)

    def test_drag_too_short(self) -> None:
        track = OLD["Giro_rapido_0"]
        keep = slice(track.cut - 1, None)
        result = analyzed(replace(track, cut=1, **{key: getattr(track, key)[keep] for key in ("t", "pos", "base", "corpo", "bend", "finger", "px")}))
        self.assertIn("menos de um quadro", result.reason)

    def test_flight_cut_too_soon(self) -> None:
        track = OLD["Giro_rapido_0"]
        keep = slice(None, track.cut + 3)
        result = analyzed(replace(track, end_pos=track.goal_pos, **{key: getattr(track, key)[keep] for key in ("t", "pos", "base", "corpo", "bend", "finger", "px")}))
        self.assertIn("acaba antes", result.reason)

    def test_without_camera_the_same_defects_are_found(self) -> None:
        for name in ("Giro_rapido_0", "Giro_calmo_1", "Giro_medio_2"):
            seen, blind = analyzed(OLD[name]), analyzed(replace(OLD[name], camera=None, px=None))
            self.assertEqual(blind.reason, "")
            self.assertTrue(any("sem camera" in n for n in blind.notes))
            self.assertLessEqual({"giro", "esticao", "velocidade"}, set(channels(blind)))
            self.assertEqual("direcao" in channels(seen), "direcao" in channels(blind), name)

    def test_without_finger(self) -> None:
        with_finger, without = analyzed(OLD["Giro_medio_0"]), analyzed(replace(OLD["Giro_medio_0"], finger=None))
        self.assertIsNone(without.measures["finger_lag_s"])
        self.assertTrue(any("nao traz o caminho do dedo" in n for n in without.notes))
        self.assertEqual([i.detail for i in with_finger.issues], [i.detail for i in without.issues])


class FingerLag(unittest.TestCase):
    """O atraso da carta atrás do dedo é medido quando o dedo muda de ritmo, e só então."""

    def track(self, lag: float):
        track = make_throw(gesture=(0.0, -2600.0), drag_s=0.5)
        n = track.cut
        wave = np.stack([110.0 * np.sin(14.0 * track.t), -900.0 * track.t ** 2], axis=-1)
        px = np.array(track.px)
        px[:n] += wave[:n] - wave[n - 1]
        finger = np.array(track.finger)
        for k in range(2):
            finger[:, k] = np.interp(track.t + lag, track.t[:n], px[:n, k]) + (0.0, 70.0)[k]
        return replace(track, px=px, pos=track.camera.unproject(px, track.depth), finger=finger)

    def test_known_lag(self) -> None:
        for lag in (0.03, 0.12):
            result = analyzed(self.track(lag))
            self.assertAlmostEqual(result.measures["finger_lag_s"], lag, delta=0.006)
            self.assertEqual("dedo" in channels(result), lag > 0.080)

    def test_steady_finger_is_not_guessed(self) -> None:
        result = analyzed(make_throw(**STRONG))
        self.assertIsNone(result.measures["finger_lag_s"])
        self.assertTrue(any("ritmo constante" in n for n in result.notes))


class Influence(unittest.TestCase):
    """Quanto a força e a direção do gesto mudam o voo, comparando as gravações."""

    @staticmethod
    def of(tracks):
        return analyze_influence([Take(track) for track in tracks])

    def test_old_giro_ignores_the_hand(self) -> None:
        result = self.of(OLD.values())
        found = {(i.kind, i.metadata["tracks"][-1]): i for i in result.issues}
        self.assertEqual(sorted(kind for kind, _name in found), ["lado_errado"] * 2 + ["velocidade_solta_do_gesto"] * 2)
        # "Soltar parada ou com forca da quase o mesmo pico": 17190 e 15995 na esquerda, 19628 e 16431 na direita
        for slot, rest, strong in ((0, 17190, 15996), (2, 19628, 16432)):
            issue = found["velocidade_solta_do_gesto", f"Giro_rapido_{slot}"]
            for text in (f"{rest} px/s", f"{strong} com forca", f"Giro_calmo_{slot}", f"Giro_rapido_{slot}"):
                self.assertIn(text, issue.detail)
            self.assertAlmostEqual(issue.metadata["measured"], strong / rest - 1.0, delta=0.001)
            self.assertEqual((issue.severity, issue.metadata["flight_frame"]), ("ALTO", 3))
        # "no slot da esquerda a carta sempre sai pela direita, e no da direita sempre pela esquerda, mesmo contra o gesto"
        for slot, way in ((0, "direita"), (2, "esquerda")):
            issue = found["lado_errado", f"Giro_rapido_{slot}"]
            self.assertIn(f"saem todas pela {way}", issue.detail)
            self.assertEqual(issue.metadata["measured"], 1.0)
        for row in result.measures["slots"]:
            self.assertLess(row["first_frame_follows_hand"], 0.06)

    def test_giro_of_today_follows_the_hand(self) -> None:
        result = self.of(NOW.values())
        self.assertEqual([i.detail for i in result.issues], [])
        for row in result.measures["slots"]:
            self.assertGreater(row["first_frame_follows_hand"], 0.85)
            self.assertGreater(row["peak_gain"], 0.15)
            self.assertEqual((round(row["turns_weak"]), round(row["turns_strong"])), (1, 2))
            self.assertFalse(row["same_place"])

    def test_force_and_side_come_from_the_finger(self) -> None:
        """A carta presa na mão anda a menos de um terço do dedo: medida só por ela, o puxão com tudo pareceria fraco e sem lado."""
        for name, track in HELD.items():
            take, strength = Take(track), name.split("_")[1]
            self.assertEqual(take.let_go, strength == "calmo", name)
            if strength == "rapido":
                self.assertLess(take.gesture_speed, 0.32 * take.hand_speed, name)
                self.assertGreater(take.force, 0.94, name)
        self.assertEqual([Take(HELD[f"Giro_rapido_{k}"]).pulled for k in range(3)], [-1, 0, 1])
        self.assertLess(abs(Take(HELD["Giro_rapido_0"]).gesture[0]), 420.0)
        result = self.of(HELD.values())
        self.assertEqual([i.detail for i in result.issues], [])
        for row in result.measures["slots"]:
            self.assertTrue(0.25 < row["peak_gain"] < 0.45, row["peak_gain"])
            self.assertEqual(row["pairs"], 1)

    def test_no_side_is_asked_when_finger_and_card_disagree(self) -> None:
        """O dedo parou de ir para o lado e a carta ainda vai para o contrário do slot: não há um lado certo a cobrar."""
        track = make_throw(gesture=(1500.0, -1500.0), slot=0, release_px=(540.0, 1310.0))
        self.assertEqual(Take(track).side, 1)
        still = replace(track, finger=np.repeat(np.asarray(track.px)[track.cut - 1][None, :], len(track.t), axis=0))
        self.assertEqual((Take(still).pulled, Take(still).side), (0, 0))
        away = replace(track, finger=still.finger - np.outer(np.asarray(track.t) - track.release_time, [2000.0, 0.0]))
        self.assertEqual(Take(away).side, -1)

    def test_side_stuck_to_the_slot(self) -> None:
        def side(gesture, **bad):
            return make_throw(name=f"Sintetico_{gesture:.0f}_1", gesture=(gesture, -1500.0), release_px=(540.0, 1310.0), defects=bad)

        free = self.of([side(v) for v in (-1500.0, 1500.0)])
        self.assertEqual(free.issues, [])
        self.assertEqual((free.measures["slots"][0]["lateral_gestures"], free.measures["slots"][0]["against_gesture"]), (2, 0))
        stuck = self.of([side(-1500.0, wrong_side=1.0), side(1500.0)])
        self.assertEqual([i.kind for i in stuck.issues], ["lado_errado"])
        self.assertAlmostEqual(stuck.issues[0].metadata["measured"], 0.5)

    def test_nothing_to_compare(self) -> None:
        rest = OLD["Giro_calmo_0"]
        self.assertIn("uma gravacao de cada slot", self.of([rest]).reason)
        self.assertIn("uma gravacao de cada slot", self.of([OLD[name] for name in CALM]).reason)
        self.assertIn("parecidos demais", self.of([rest, NOW["Giro_calmo_0"]]).reason)
        self.assertIn("Nenhuma gravacao traz o arraste", self.of([]).reason)


if __name__ == "__main__":
    unittest.main(verbosity=1)
