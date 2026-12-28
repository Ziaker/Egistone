"""Detecção de batidas de áudio em arquivos WAV (PCM 8/16/24/32-bit e float 32-bit) e snap de quadros. Apenas stdlib + NumPy."""
from __future__ import annotations

import math
import struct
from typing import Any
import wave

import numpy as np


def _read_wav_riff_fallback(path: str) -> tuple[np.ndarray, int]:
    """Lê arquivos WAV PCM ou IEEE float 32-bit (tag 3 / 0xFFFE) via cabeçalho RIFF."""
    with open(path, "rb") as handle:
        data = handle.read()
    if len(data) < 12 or data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        raise ValueError(f"Arquivo WAV invalido: {path}")

    pos = 12
    audio_format = None
    channels = 1
    sample_rate = 0
    bits_per_sample = 0
    raw_audio = b""

    while pos + 8 <= len(data):
        chunk_id = data[pos : pos + 4]
        chunk_size = struct.unpack_from("<I", data, pos + 4)[0]
        chunk_start = pos + 8
        chunk_end = min(len(data), chunk_start + chunk_size)
        if chunk_id == b"fmt " and chunk_size >= 16:
            audio_format, channels, sample_rate, _, _, bits_per_sample = struct.unpack_from("<HHIIHH", data, chunk_start)
            if audio_format == 0xFFFE and chunk_size >= 40:
                subformat = struct.unpack_from("<H", data, chunk_start + 24)[0]
                audio_format = subformat
        elif chunk_id == b"data":
            raw_audio = data[chunk_start:chunk_end]
        pos = chunk_start + chunk_size + (chunk_size & 1)

    if sample_rate <= 0 or channels <= 0 or bits_per_sample <= 0:
        raise ValueError(f"Cabecalho fmt ausente ou invalido em {path}")
    if audio_format == 3 and bits_per_sample == 32:
        arr = np.frombuffer(raw_audio, dtype="<f4").astype(np.float64)
        mono = arr.reshape(-1, channels).mean(axis=1) if channels > 1 else arr
        return np.clip(mono, -1.0, 1.0), int(sample_rate)
    if audio_format == 1:
        return _decode_pcm_bytes(raw_audio, channels, bits_per_sample // 8, sample_rate)
    raise ValueError(f"Formato WAV nao suportado (tag={audio_format}, bits={bits_per_sample})")


def _decode_pcm_bytes(raw: bytes, channels: int, sampwidth: int, sample_rate: int) -> tuple[np.ndarray, int]:
    """Converte bytes PCM (1, 2, 3 ou 4 bytes/amostra) em sinal mono float64 em [-1, 1]."""
    if not raw:
        return np.zeros(0, dtype=np.float64), int(sample_rate)
    frame_bytes = channels * sampwidth
    usable = (len(raw) // frame_bytes) * frame_bytes
    if usable != len(raw):
        raw = raw[:usable]

    if sampwidth == 1:
        arr = (np.frombuffer(raw, dtype=np.uint8).astype(np.float64) - 128.0) / 128.0
    elif sampwidth == 2:
        arr = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
    elif sampwidth == 3:
        bytes_u8 = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 3)
        vals = (
            bytes_u8[:, 0].astype(np.int32)
            | (bytes_u8[:, 1].astype(np.int32) << 8)
            | (bytes_u8[:, 2].astype(np.int32) << 16)
        )
        vals = np.where(vals & 0x800000, vals - 0x1000000, vals)
        arr = vals.astype(np.float64) / 8388608.0
    elif sampwidth == 4:
        arr = np.frombuffer(raw, dtype="<i4").astype(np.float64) / 2147483648.0
    else:
        raise ValueError(f"Largura de amostra nao suportada: {sampwidth} bytes")

    mono = arr.reshape(-1, channels).mean(axis=1) if channels > 1 else arr
    return np.clip(mono, -1.0, 1.0), int(sample_rate)


def read_wav_mono(path: str) -> tuple[np.ndarray, int]:
    """Lê um arquivo WAV (PCM 8/16/24/32-bit ou float 32-bit) e retorna (amostras_mono_float64, sample_rate)."""
    try:
        with wave.open(path, "rb") as wf:
            channels = wf.getnchannels()
            sampwidth = wf.getsampwidth()
            sample_rate = wf.getframerate()
            n_frames = wf.getnframes()
            raw = wf.readframes(n_frames)
        return _decode_pcm_bytes(raw, channels, sampwidth, sample_rate)
    except wave.Error:
        return _read_wav_riff_fallback(path)


def _classify_beat(strength: float) -> str:
    if strength >= 0.70:
        return "forte"
    if strength >= 0.40:
        return "medio"
    return "leve"


def detect_audio_beats(
    samples: np.ndarray,
    sample_rate: int,
    fps: float = 24.0,
    start_frame: int = 1,
    hop_ms: float = 10.0,
    threshold_sigma: float = 1.6,
    min_gap_s: float = 0.14,
) -> dict[str, Any]:
    """Detecta transientes rítmicos via envelope RMS + fluxo espectral positivo com limiar adaptativo."""
    sig = np.asarray(samples, dtype=np.float64)
    if sig.ndim == 2:
        sig = sig.mean(axis=1)
    elif sig.ndim != 1:
        raise ValueError("samples precisa ser vetor 1D (ou 2D com canais)")
    if not np.isfinite(sig).all():
        raise ValueError("samples contem NaN ou infinito")
    if sample_rate <= 0:
        raise ValueError("sample_rate precisa ser maior que zero")
    if fps <= 0:
        raise ValueError("fps precisa ser maior que zero")
    if hop_ms <= 0:
        raise ValueError("hop_ms precisa ser maior que zero")

    duration_s = float(len(sig) / sample_rate)
    if len(sig) < 8 or float(np.max(np.abs(sig))) < 1e-7:
        return {
            "sample_rate": int(sample_rate),
            "duration_s": round(duration_s, 4),
            "fps": float(fps),
            "beats": [],
            "envelope": [],
            "estimated_bpm": None,
        }

    hop = max(1, int(round(sample_rate * hop_ms / 1000.0)))
    target_win = max(64, int(round(sample_rate * 0.046)))
    win = 1 << int(math.ceil(math.log2(target_win)))
    win = min(2048, max(64, win))

    pad = win // 2
    padded = np.pad(sig, (pad, pad), mode="constant")
    if len(padded) < win:
        padded = np.pad(padded, (0, win - len(padded)), mode="constant")

    frames_raw = np.lib.stride_tricks.sliding_window_view(padded, win)[::hop]
    n_hops = len(frames_raw)
    if n_hops < 3:
        return {
            "sample_rate": int(sample_rate),
            "duration_s": round(duration_s, 4),
            "fps": float(fps),
            "beats": [],
            "envelope": [],
            "estimated_bpm": None,
        }

    # Envelope RMS e derivada positiva (energia crescente)
    rms = np.sqrt(np.mean(frames_raw * frames_raw, axis=1))
    energy_diff = np.maximum(0.0, np.diff(rms, prepend=rms[:1]))

    # Fluxo espectral positivo com janela de Hann
    hann = np.hanning(win)
    spec = np.abs(np.fft.rfft(frames_raw * hann[None, :], axis=1))
    flux = np.sum(np.maximum(0.0, np.diff(spec, axis=0, prepend=spec[:1, :])), axis=1)

    max_e = float(np.max(energy_diff))
    max_f = float(np.max(flux))
    norm_e = energy_diff / max(max_e, 1e-12)
    norm_f = flux / max(max_f, 1e-12)
    novelty = 0.5 * norm_e + 0.5 * norm_f

    dt_hop = hop / float(sample_rate)
    hop_times = np.arange(n_hops, dtype=float) * dt_hop

    # Limiar adaptativo = mediana local + threshold_sigma * desvio robusto
    local_half = max(3, int(round(0.25 / dt_hop)))
    local_med = np.empty(n_hops, dtype=float)
    local_std = np.empty(n_hops, dtype=float)
    for idx in range(n_hops):
        lo = max(0, idx - local_half)
        hi = min(n_hops, idx + local_half + 1)
        seg = novelty[lo:hi]
        med = float(np.median(seg))
        mad = float(np.median(np.abs(seg - med))) * 1.4826
        local_med[idx] = med
        local_std[idx] = max(mad, float(np.std(seg)))

    global_med = float(np.median(novelty))
    global_sigma = max(float(np.std(novelty)), 1e-4)
    sigma_curve = np.maximum(local_std, 0.75 * global_sigma)
    threshold = np.maximum(local_med, global_med) + float(threshold_sigma) * sigma_curve
    threshold = np.maximum(threshold, 0.12 * float(np.max(novelty)))

    # Picos locais acima do limiar
    candidates: list[tuple[float, int]] = []
    for idx in range(1, n_hops - 1):
        if novelty[idx] >= threshold[idx] and novelty[idx] >= novelty[idx - 1] and novelty[idx] > novelty[idx + 1]:
            if hop_times[idx] <= duration_s + dt_hop * 0.5:
                candidates.append((float(novelty[idx]), idx))

    # Supressão de não-máximos gulosa respeitando min_gap_s
    min_gap_hops = max(1, int(round(min_gap_s / dt_hop)))
    candidates.sort(key=lambda item: item[0], reverse=True)
    kept_indices: list[int] = []
    for _, idx in candidates:
        if all(abs(idx - other) >= min_gap_hops for other in kept_indices):
            kept_indices.append(idx)
    kept_indices.sort()

    max_nov = max(float(np.max(novelty)), 1e-12)
    beats: list[dict[str, Any]] = []
    for idx in kept_indices:
        # Interpolação parabólica sub-hop para precisão de instante
        offset = 0.0
        if 0 < idx < n_hops - 1:
            y0, y1, y2 = float(novelty[idx - 1]), float(novelty[idx]), float(novelty[idx + 1])
            denom = y0 - 2.0 * y1 + y2
            if denom < -1e-12:
                offset = float(np.clip(0.5 * (y0 - y2) / denom, -0.5, 0.5))
        t_s = max(0.0, float(hop_times[idx] + offset * dt_hop))
        strength = float(np.clip(novelty[idx] / max_nov, 0.0, 1.0))
        frame = int(start_frame + round(t_s * float(fps)))
        beats.append({
            "time_s": round(t_s, 4),
            "frame": frame,
            "strength": round(strength, 4),
            "kind": _classify_beat(strength),
        })

    # Resumo compacto do envelope
    stride = max(1, n_hops // 120)
    envelope = [
        {"time_s": round(float(hop_times[i]), 4), "rms": round(float(rms[i]), 5)}
        for i in range(0, n_hops, stride)
        if hop_times[i] <= duration_s + 1e-6
    ]

    estimated_bpm: float | None = None
    if len(beats) >= 3:
        ibis = np.diff([b["time_s"] for b in beats])
        ibis = ibis[ibis > 1e-4]
        if len(ibis) >= 2:
            med_ibi = float(np.median(ibis))
            if med_ibi > 1e-6:
                estimated_bpm = round(60.0 / med_ibi, 2)

    return {
        "sample_rate": int(sample_rate),
        "duration_s": round(duration_s, 4),
        "fps": float(fps),
        "beats": beats,
        "envelope": envelope,
        "estimated_bpm": estimated_bpm,
    }


def detect_wav_beats(path: str, fps: float = 24.0, start_frame: int = 1, **kwargs: Any) -> dict[str, Any]:
    """Lê um arquivo WAV e detecta suas batidas rítmicas."""
    samples, sample_rate = read_wav_mono(path)
    return detect_audio_beats(samples, sample_rate, fps=fps, start_frame=start_frame, **kwargs)


def snap_frames_to_beats(
    frames: list[int],
    beats: list[dict[str, Any]],
    max_shift: int = 3,
) -> list[dict[str, Any]]:
    """Alinha uma lista de quadros às batidas mais próximas dentro de `max_shift` quadros."""
    tol = max(0, int(max_shift))
    out: list[dict[str, Any]] = []
    for f in frames:
        orig = int(f)
        best: dict[str, Any] | None = None
        best_dist = tol + 1
        best_strength = -1.0
        for beat in beats:
            bf = int(beat["frame"])
            dist = abs(bf - orig)
            if dist <= tol:
                strength = float(beat.get("strength", 0.0))
                if dist < best_dist or (dist == best_dist and strength > best_strength):
                    best = beat
                    best_dist = dist
                    best_strength = strength
        if best is None:
            out.append({"original": orig, "snapped": orig, "shift": 0, "beat_strength": 0.0})
        else:
            snapped = int(best["frame"])
            out.append({
                "original": orig,
                "snapped": snapped,
                "shift": snapped - orig,
                "beat_strength": round(float(best.get("strength", 0.0)), 4),
            })
    return out
