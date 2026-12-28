"""Testes unitários puros (stdlib + NumPy) para balística, molas secundárias e detecção de batidas de áudio."""
from __future__ import annotations

import os
import struct
import sys
import tempfile
import unittest
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PARTS_DIR = os.path.dirname(HERE)
ADDONS_DIR = os.path.dirname(PARTS_DIR)
if ADDONS_DIR not in sys.path:
    sys.path.insert(0, ADDONS_DIR)
sys.modules.setdefault("motion_lens_parts", type(sys)("motion_lens_parts")).__path__ = [PARTS_DIR]

from motion_lens_parts import audio_beats as ab  # noqa: E402
from motion_lens_parts import ballistics as bl  # noqa: E402
from motion_lens_parts import secondary_spring as sp  # noqa: E402


def _make_jump(
    fps: float = 24.0,
    g_up: float = 9.81,
    g_down: float = 9.81,
    v0: float = 4.0,
    absorb_drop: float = 0.14,
    with_foot: bool = True,
) -> tuple[np.ndarray, np.ndarray | None]:
    """Gera trajetória de salto com chão antes/depois, gravidade configurável e absorção opcional no pouso."""
    dt = 1.0 / fps
    t_up = v0 / g_up
    h_peak = 0.5 * g_up * t_up * t_up
    t_down = np.sqrt(2.0 * h_peak / g_down)

    pre_n = max(4, int(round(0.25 * fps)))
    air_n = max(6, int(round((t_up + t_down) * fps)))
    post_n = max(6, int(round(0.35 * fps)))

    com_z_list: list[float] = [1.0] * pre_n
    foot_z_list: list[float] = [0.0] * pre_n

    for k in range(1, air_n):
        t = k * (t_up + t_down) / air_n
        if t <= t_up:
            dz = v0 * t - 0.5 * g_up * t * t
        else:
            tau = t - t_up
            dz = h_peak - 0.5 * g_down * tau * tau
        dz = max(0.0, float(dz))
        com_z_list.append(1.0 + dz)
        foot_z_list.append(dz)

    # Pouso e absorção nos próximos 0.15 s
    absorb_frames = max(2, int(round(0.15 * fps)))
    for k in range(post_n):
        frac = min(1.0, k / max(1, absorb_frames - 1))
        com_z_list.append(1.0 - absorb_drop * frac)
        foot_z_list.append(0.0)

    n = len(com_z_list)
    com_pos = np.zeros((n, 3), dtype=float)
    com_pos[:, 0] = np.linspace(0.0, 1.5, n)
    com_pos[:, 2] = np.array(com_z_list, dtype=float)
    foot_min_z = np.array(foot_z_list, dtype=float) if with_foot else None
    return com_pos, foot_min_z


class BallisticsTests(unittest.TestCase):
    def test_ideal_jump_has_no_gravity_or_landing_alerts(self):
        com_pos, foot_z = _make_jump(fps=30.0, g_up=9.81, g_down=9.81, v0=4.2, absorb_drop=0.14)
        res = bl.analyze_ballistics(com_pos, fps=30.0, ground_z=0.0, foot_min_z=foot_z, start_frame=10)
        kinds = {a["kind"] for a in res["alertas"]}
        self.assertEqual(kinds, set())
        self.assertEqual(len(res["intervals"]), 1)
        self.assertAlmostEqual(res["intervals"][0]["g_effective"], 9.81, delta=0.4)
        self.assertEqual(res["julgamento"], "a ferramenta mede; quem julga o visual e o criador")

    def test_ideal_jump_without_foot_min_z(self):
        com_pos, _ = _make_jump(fps=30.0, g_up=9.81, g_down=9.81, v0=4.2, absorb_drop=0.14, with_foot=False)
        res = bl.analyze_ballistics(com_pos, fps=30.0, foot_min_z=None)
        kinds = {a["kind"] for a in res["alertas"]}
        self.assertEqual(kinds, set())
        self.assertEqual(len(res["intervals"]), 1)

    def test_floaty_jump_triggers_flutuacao_acidental(self):
        com_pos, foot_z = _make_jump(fps=30.0, g_up=4.0, g_down=4.0, v0=2.8, absorb_drop=0.14)
        res = bl.analyze_ballistics(com_pos, fps=30.0, ground_z=0.0, foot_min_z=foot_z)
        kinds = {a["kind"] for a in res["alertas"]}
        self.assertIn("flutuacao_acidental", kinds)

    def test_heavy_drop_triggers_queda_sem_peso(self):
        com_pos, foot_z = _make_jump(fps=30.0, g_up=18.5, g_down=18.5, v0=5.5, absorb_drop=0.15)
        res = bl.analyze_ballistics(com_pos, fps=30.0, ground_z=0.0, foot_min_z=foot_z)
        kinds = {a["kind"] for a in res["alertas"]}
        self.assertIn("queda_sem_peso", kinds)

    def test_asymmetric_jump_triggers_assimetria_subida_descida(self):
        com_pos, foot_z = _make_jump(fps=30.0, g_up=17.0, g_down=5.5, v0=4.8, absorb_drop=0.15)
        res = bl.analyze_ballistics(com_pos, fps=30.0, ground_z=0.0, foot_min_z=foot_z)
        kinds = {a["kind"] for a in res["alertas"]}
        self.assertIn("assimetria_subida_descida", kinds)

    def test_stiff_landing_triggers_aterrissagem_sem_absorcao(self):
        com_pos, foot_z = _make_jump(fps=30.0, g_up=9.81, g_down=9.81, v0=4.5, absorb_drop=0.0)
        res = bl.analyze_ballistics(com_pos, fps=30.0, ground_z=0.0, foot_min_z=foot_z)
        kinds = {a["kind"] for a in res["alertas"]}
        self.assertIn("aterrissagem_sem_absorcao", kinds)

    def test_squash_beats_schema_and_bounds(self):
        com_pos, foot_z = _make_jump(fps=24.0, g_up=9.81, g_down=9.81, v0=4.0, absorb_drop=0.12)
        res = bl.analyze_ballistics(com_pos, fps=24.0, ground_z=0.0, foot_min_z=foot_z, start_frame=5)
        beats = res["squash_beats"]
        self.assertEqual(len(beats), 2)
        self.assertEqual({b["tipo"] for b in beats}, {"saida", "contato"})
        for b in beats:
            self.assertIsInstance(b["quadro"], int)
            self.assertEqual(b["eixo"], [0, 0, 1])
            self.assertEqual(b["inclina"], [0, 0])
            self.assertGreaterEqual(b["amassa"], 0.55)
            self.assertLessEqual(b["amassa"], 0.90)


class SecondarySpringTests(unittest.TestCase):
    def test_presets_stability_and_exact_link_lengths(self):
        fps = 24.0
        n = 48
        t = np.arange(n) / fps
        base_pos = np.stack([0.6 * np.sin(2.0 * np.pi * t), np.zeros(n), 0.3 * np.cos(4.0 * np.pi * t)], axis=1)
        rest_offsets = np.array([[0.0, -0.25, -0.05], [0.0, -0.22, -0.05], [0.0, -0.20, -0.05]], dtype=float)
        expected_lens = np.linalg.norm(rest_offsets, axis=-1)

        for preset in sp.SPRING_PRESETS:
            out = sp.solve_spring_chain(base_pos, None, rest_offsets, fps=fps, preset=preset)
            pos = out["positions"]
            self.assertEqual(pos.shape, (n, 4, 3))
            self.assertTrue(np.isfinite(pos).all())
            self.assertTrue(np.isfinite(out["rotations_delta_deg"]).all())
            seg_lens = np.linalg.norm(pos[:, 1:, :] - pos[:, :-1, :], axis=-1)
            np.testing.assert_allclose(seg_lens, np.broadcast_to(expected_lens, seg_lens.shape), atol=1e-7)
            self.assertLessEqual(out["max_angle_deg"], sp.SPRING_PRESETS[preset]["max_angle_deg"] + 1e-3)

    def test_loop_closes_seam_cleanly(self):
        fps = 24.0
        n = 37  # ciclo fechado onde quadro 36 == quadro 0
        theta = np.linspace(0.0, 2.0 * np.pi, n)
        base_pos = np.stack([0.4 * np.sin(theta), np.zeros(n), 0.2 * np.cos(2.0 * theta)], axis=1)
        rest_offsets = np.array([[0.0, -0.3, 0.0], [0.0, -0.3, 0.0]], dtype=float)
        expected_lens = np.linalg.norm(rest_offsets, axis=-1)

        out = sp.solve_spring_chain(base_pos, None, rest_offsets, fps=fps, preset="cauda_elastica", loop=True, warmup_cycles=2)
        self.assertLess(out["loop_seam_error"], 1e-4)
        seg_lens = np.linalg.norm(out["positions"][:, 1:, :] - out["positions"][:, :-1, :], axis=-1)
        np.testing.assert_allclose(seg_lens, np.broadcast_to(expected_lens, seg_lens.shape), atol=1e-7)

    def test_max_energy_ratio_clamps_excessive_motion(self):
        fps = 24.0
        n = 36
        t = np.arange(n) / fps
        base_pos = np.stack([0.8 * np.sin(4.0 * np.pi * t), np.zeros(n), np.zeros(n)], axis=1)
        rest_offsets = np.array([[0.0, -0.4, 0.0], [0.0, -0.4, 0.0]], dtype=float)
        low_primary = np.full(n, 0.5, dtype=float)

        unclamped = sp.solve_spring_chain(base_pos, None, rest_offsets, fps=fps, preset="cabelo_leve")
        clamped = sp.solve_spring_chain(
            base_pos,
            None,
            rest_offsets,
            fps=fps,
            preset="cabelo_leve",
            max_energy_ratio=0.85,
            primary_speed=low_primary,
        )
        self.assertGreater(clamped["clamped_ratio"], 0.0)
        self.assertLess(clamped["max_angle_deg"], unclamped["max_angle_deg"])

    def test_direction_vectors_to_local_quats(self):
        def rotate_by_quat(q: np.ndarray, v: np.ndarray) -> np.ndarray:
            w = q[..., :1]
            u = q[..., 1:]
            t = 2.0 * np.cross(u, v)
            return v + w * t + np.cross(u, t)

        rest = np.array([
            [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]],
        ])
        sim = np.array([
            [[1.0, 0.0, 0.0], [-0.0, -1.0, 0.0], [0.6, 0.8, 0.0]],  # igual, antiparalelo, 90 graus inclinado
        ])
        quats = sp.direction_vectors_to_local_quats(rest, sim)
        self.assertEqual(quats.shape, (1, 3, 4))
        norms = np.linalg.norm(quats, axis=-1)
        np.testing.assert_allclose(norms, np.ones((1, 3)), atol=1e-7)

        rotated = rotate_by_quat(quats, rest)
        sim_u = sim / np.linalg.norm(sim, axis=-1, keepdims=True)
        np.testing.assert_allclose(rotated, sim_u, atol=1e-6)


class AudioBeatsTests(unittest.TestCase):
    def _write_pcm16_wav(self, path: str, samples: np.ndarray, sr: int) -> None:
        pcm = np.clip(np.round(samples * 32767.0), -32768, 32767).astype("<i2")
        with wave.open(path, "wb") as wf:
            wf.setnchannels(1)
            wf.setsampwidth(2)
            wf.setframerate(sr)
            wf.writeframes(pcm.tobytes())

    def test_detect_wav_beats_synthetic_120bpm(self):
        sr = 22050
        duration = 2.5
        n = int(round(sr * duration))
        t = np.arange(n) / sr
        audio = np.zeros(n, dtype=np.float64)

        beat_times = [0.5, 1.0, 1.5, 2.0]
        burst_len = int(round(0.05 * sr))
        tau = np.arange(burst_len) / sr
        burst = 0.9 * np.sin(2.0 * np.pi * 110.0 * tau) * np.exp(-tau / 0.015)
        for bt in beat_times:
            idx = int(round(bt * sr))
            audio[idx : idx + burst_len] += burst

        with tempfile.TemporaryDirectory() as tmp:
            wav_path = os.path.join(tmp, "kicks_120bpm.wav")
            self._write_pcm16_wav(wav_path, audio, sr)
            res = ab.detect_wav_beats(wav_path, fps=24.0, start_frame=1)

        self.assertEqual(res["sample_rate"], sr)
        beats = res["beats"]
        self.assertEqual(len(beats), 4)
        expected_frames = [1 + round(bt * 24.0) for bt in beat_times]
        for b, exp_f in zip(beats, expected_frames):
            self.assertLessEqual(abs(b["frame"] - exp_f), 1)
        self.assertIsNotNone(res["estimated_bpm"])
        self.assertAlmostEqual(res["estimated_bpm"], 120.0, delta=4.0)

        snapped = ab.snap_frames_to_beats([12, 26, 36, 48, 80], beats, max_shift=3)
        self.assertEqual(len(snapped), 5)
        self.assertLessEqual(abs(snapped[0]["snapped"] - expected_frames[0]), 1)
        self.assertLessEqual(abs(snapped[1]["snapped"] - expected_frames[1]), 1)
        self.assertLessEqual(abs(snapped[2]["snapped"] - expected_frames[2]), 1)
        self.assertLessEqual(abs(snapped[3]["snapped"] - expected_frames[3]), 1)
        self.assertEqual(snapped[4]["original"], 80)
        self.assertEqual(snapped[4]["snapped"], 80)
        self.assertEqual(snapped[4]["shift"], 0)
        self.assertEqual(snapped[4]["beat_strength"], 0.0)

    def test_read_wav_formats_8_24_32(self):
        sr = 8000
        sig = np.array([0.0, 0.5, -0.5, 0.25], dtype=np.float64)
        with tempfile.TemporaryDirectory() as tmp:
            # 8-bit unsigned
            p8 = os.path.join(tmp, "p8.wav")
            with wave.open(p8, "wb") as wf:
                wf.setnchannels(1)
                wf.setsampwidth(1)
                wf.setframerate(sr)
                wf.writeframes(np.round((sig + 1.0) * 128.0).clip(0, 255).astype(np.uint8).tobytes())
            s8, sr8 = ab.read_wav_mono(p8)
            self.assertEqual(sr8, sr)
            np.testing.assert_allclose(s8, sig, atol=0.02)

            # 24-bit signed stereo -> mono
            p24 = os.path.join(tmp, "p24.wav")
            ints24 = np.round(sig * 8388607.0).astype(np.int32)
            raw24 = bytearray()
            for v in ints24:
                b = int(v).to_bytes(4, "little", signed=True)[:3]
                raw24.extend(b)
                raw24.extend(b)
            with wave.open(p24, "wb") as wf:
                wf.setnchannels(2)
                wf.setsampwidth(3)
                wf.setframerate(sr)
                wf.writeframes(bytes(raw24))
            s24, sr24 = ab.read_wav_mono(p24)
            self.assertEqual(sr24, sr)
            np.testing.assert_allclose(s24, sig, atol=1e-5)

            # 32-bit IEEE float
            p32f = os.path.join(tmp, "p32f.wav")
            pcm_bytes = sig.astype("<f4").tobytes()
            fmt_chunk = struct.pack("<HHIIHH", 3, 1, sr, sr * 4, 4, 32)
            riff = (
                b"RIFF"
                + struct.pack("<I", 4 + 8 + len(fmt_chunk) + 8 + len(pcm_bytes))
                + b"WAVEfmt "
                + struct.pack("<I", len(fmt_chunk))
                + fmt_chunk
                + b"data"
                + struct.pack("<I", len(pcm_bytes))
                + pcm_bytes
            )
            with open(p32f, "wb") as fh:
                fh.write(riff)
            s32f, sr32f = ab.read_wav_mono(p32f)
            self.assertEqual(sr32f, sr)
            np.testing.assert_allclose(s32f, sig, atol=1e-6)


if __name__ == "__main__":
    unittest.main(verbosity=2)
