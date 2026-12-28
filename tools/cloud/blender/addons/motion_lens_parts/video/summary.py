"""O que se leu de um vídeo, em dados e em palavras, e a comparação de dois vídeos."""
from __future__ import annotations

import os
from typing import Any

import numpy as np

from .clip import Clip
from .rhythm import Drawing, Shot


SCHEMA = "motion-lens.video"
STEPS = 96                                    # em quantas partes se divide uma volta para comparar duas
ALIKE = 0.08                                  # dois acontecimentos são o mesmo se caem a menos disto da volta
KINDS = {
    "rasgo": ("rasgo", "o desenho tem bem mais contorno que os vizinhos e nao se parece com nenhum: lascas, copias ou riscos de smear"),
    "macio": ("borrao macio", "o desenho perde contorno e nao se parece com nenhum vizinho: desfoque de movimento"),
    "salto": ("salto", "a peca saiu de um lugar e apareceu longe, sem desenho no meio e sem smear"),
    "clarao": ("clarao", "a imagem fica clara e volta"),
    "escuro": ("quadro escuro", "a imagem fica escura e volta"),
    "parada": ("pose parada", "o mesmo desenho fica na tela bem mais que os outros"),
    "tremor": ("tremor", "a imagem inteira vai e volta"),
}


# ---------------------------------------------------------------------------------------------------- dados

def to_data(clip: Clip, shots: list[Shot]) -> dict[str, Any]:
    """Tudo o que se mediu. Quadros contam desde o começo do vídeo, a partir de 0; o quadro `i` aparece em `i / fps` segundos."""
    first = round(clip.start * clip.fps)
    return {
        "schema": SCHEMA, "version": 1, "file": clip.path, "width": clip.width, "height": clip.height, "fps": round(clip.fps, 3),
        "start_s": round(clip.start, 4), "seconds": round(clip.seconds, 4),
        "shots": [_shot(clip, shot, first + shot.first) for shot in shots],
    }


def _shot(clip: Clip, shot: Shot, base: int) -> dict[str, Any]:
    def when(frame: int) -> float:
        return round((base + frame) / clip.fps, 4)

    lag = shot.cycle["drawings"] if shot.cycle else 0
    ends = [d.frame + d.hold for d in shot.drawings]
    sections = [
        {**part, "frame": base + shot.drawings[part["first"]].frame, "end_frame": base + ends[part["last"]] - 1, "time_s": when(shot.drawings[part["first"]].frame),
         "cycle_s": round(lag / part["drawings_per_s"], 3) if lag and part["last"] - part["first"] + 1 >= lag else None}
        for part in shot.sections
    ]
    events = [
        {**event, "frame": base + shot.drawings[event["first"]].frame, "time_s": when(shot.drawings[event["first"]].frame),
         "lasts_s": round((ends[event["last"]] - shot.drawings[event["first"]].frame) / clip.fps, 4)}
        for event in shot.events
    ]
    return {
        "frame": base, "end_frame": base + shot.last - shot.first, "time_s": when(0), "seconds": round((shot.last - shot.first + 1) / clip.fps, 4),
        "area": list(shot.box), "other_areas": [list(box) for box in shot.others], "cycle": shot.cycle, "sections": sections, "events": events,
        "each_cycle": _each_cycle(shot), "drawings": [_drawing(d, base) for d in shot.drawings],
    }


def _drawing(d: Drawing, base: int) -> dict[str, Any]:
    out = {"frame": base + d.frame, "hold": d.hold, "changed": round(d.changed, 3), "speed": None if d.speed is None else round(d.speed, 4),
           "toward": [round(v, 4) for v in d.toward], "new": round(min(d.before, d.after), 2)}
    if any(d.camera):
        out["camera"] = [round(v, 4) for v in d.camera]
    return out


def _each_cycle(shot: Shot) -> list[dict[str, Any]]:
    """O que acontece em toda volta, e em que desenho dela. A volta começa no primeiro desenho da tomada."""
    if not shot.cycle:
        return []
    lag, groups = shot.cycle["drawings"], []
    for event in shot.events:
        place, long = event["first"] % lag, event["last"] - event["first"] + 1
        same = next((g for g in groups if g["kind"] == event["kind"] and min((g["first"] - place) % lag, (place - g["first"]) % lag) <= 1), None)
        if same:
            same["times"] += 1
        else:
            groups.append({"kind": event["kind"], "first": place, "drawings": long, "times": 1})
    turns = max(int(len(shot.drawings) / lag), 1)
    return [g for g in groups if g["times"] >= max(0.6 * turns, 2)]


# ---------------------------------------------------------------------------------------------------- palavras

def _n(value: float, digits: int = 2) -> str:
    text = f"{value:.{digits}f}"
    return text.rstrip("0").rstrip(".") if "." in text else text


def _pace(part: dict[str, Any]) -> str:
    frames = part["frames_per_drawing"]
    each = "um desenho por quadro" if frames < 1.12 else f"{_n(frames, 1)} quadros por desenho"
    return f"{each} ({_n(part['drawings_per_s'], 1)} desenhos por segundo)"


def _place(group: dict[str, Any]) -> str:
    first = group["first"] + 1
    return f"desenho {first}" if group["drawings"] == 1 else f"desenhos {first} a {first + group['drawings'] - 1}"


def to_text(data: dict[str, Any]) -> str:
    end = data["start_s"] + data["seconds"]
    lines = [f"{os.path.basename(data['file'])}: {data['width']}x{data['height']}, {_n(data['fps'])} quadros por segundo, de {_n(data['start_s'])} a {_n(end)} s"]
    for number, shot in enumerate(data["shots"], 1):
        x, y, w, h = shot["area"]
        lines.append(f"Tomada {number}: {_n(shot['time_s'])} a {_n(shot['time_s'] + shot['seconds'])} s, {len(shot['drawings'])} desenhos. "
                     f"Area medida: {w}x{h} em ({x}, {y})")
        if shot["other_areas"]:
            more = "; ".join(f"--area {','.join(map(str, box))}" for box in shot["other_areas"][:3])
            lines.append(f"  Outra parte da imagem tambem se mexe. Para medir ela: {more}")
        if len(shot["drawings"]) == 1:
            lines.append("  Imagem parada")
            continue
        for part in shot["sections"]:
            turn = f"; uma volta dura {_n(part['cycle_s'])} s" if part["cycle_s"] else ""
            lines.append(f"  {_n(part['time_s'])} s: {_pace(part)}{turn}")
        if shot["cycle"]:
            lines.append(f"  Ciclo de {shot['cycle']['drawings']} desenhos, visto {_n(shot['cycle']['times'], 1)} vezes")
        for group in shot["each_cycle"]:
            lines.append(f"  Em toda volta: {KINDS[group['kind']][0]} no {_place(group)}" if group["drawings"] == 1 else
                         f"  Em toda volta: {KINDS[group['kind']][0]} nos {_place(group)}")
        loose = _loose(shot)
        for event in loose[:12]:
            lines.append(f"  {_n(event['time_s'])} s (quadro {event['frame']}): {KINDS[event['kind']][0]}, {_n(event['lasts_s'] * 1000, 0)} ms")
        if len(loose) > 12:
            lines.append(f"  e mais {len(loose) - 12}; a lista inteira esta no JSON")
    said = {e["kind"] for shot in data["shots"] for e in shot["events"]}
    lines += [f"{KINDS[kind][0].capitalize()}: {KINDS[kind][1]}." for kind in KINDS if kind in said]
    return "\n".join(lines)


def _loose(shot: dict[str, Any]) -> list[dict[str, Any]]:
    """Os acontecimentos que não são de toda volta."""
    lag = shot["cycle"]["drawings"] if shot["cycle"] else 1
    each = {(g["kind"], (g["first"] + step) % lag) for g in shot["each_cycle"] for step in (-1, 0, 1)}
    return [e for e in shot["events"] if (e["kind"], e["first"] % lag) not in each]


# ---------------------------------------------------------------------------------------------------- dois vídeos

def _main(data: dict[str, Any]) -> dict[str, Any]:
    """A tomada que se compara: a que tem mais desenhos."""
    return max(data["shots"], key=lambda shot: len(shot["drawings"]))


def _turn(shot: dict[str, Any], fps: float) -> dict[str, Any]:
    """Uma volta do movimento no tempo (ou a tomada inteira): quanto a imagem muda por segundo em cada instante, e onde cai cada acontecimento."""
    drawings = shot["drawings"]
    if shot["cycle"]:
        lag = shot["cycle"]["drawings"]
        part = next((p for p in shot["sections"] if p["cycle_s"]), None)
        first = part["first"] if part else 0
        if not first and len(drawings) > lag:                                # o primeiro desenho não tem anterior: vale a mudança dele na volta seguinte
            drawings = [{**drawings[0], "changed": drawings[lag]["changed"]}, *drawings[1:]]
        drawings = drawings[first: first + lag]
    else:
        first = 0
    start, end = drawings[0]["frame"], drawings[-1]["frame"] + drawings[-1]["hold"]
    marks = np.array([(d["frame"] - start) / (end - start) for d in drawings])
    at = (np.arange(STEPS) + 0.5) / STEPS
    which = np.searchsorted(marks, at, side="right") - 1
    curve = np.array([d["changed"] / d["hold"] for d in drawings])[which] * fps
    found = [{"kind": e["kind"], "at": (e["frame"] + 0.5 * e["lasts_s"] * fps - start) / (end - start)} for e in shot["events"]
             if first <= e["first"] < first + len(drawings) and e["kind"] != "parada"]
    return {"seconds": (end - start) / fps, "drawings": len(drawings), "curve": curve, "events": found}


def compare(reference: dict[str, Any], mine: dict[str, Any]) -> dict[str, Any]:
    """O ritmo de um vídeo contra o de uma referência. Dois ciclos não começam no mesmo ponto: procura o giro em que se parecem mais."""
    a, b = (_main(data) for data in (reference, mine))
    one, two = _turn(a, reference["fps"]), _turn(b, mine["fps"])
    looped = bool(a["cycle"] and b["cycle"])
    smooth = [_smooth(t["curve"], looped) for t in (one, two)]
    fits = [_alike(smooth[0], np.roll(smooth[1], step)) for step in range(STEPS if looped else 1)]
    step = int(np.argmax(fits))
    events, left = [], [{"kind": e["kind"], "at": (e["at"] + step / STEPS) % 1.0 if looped else e["at"]} for e in two["events"]]
    for event in one["events"]:
        gap = [min(abs(o["at"] - event["at"]), 1.0 - abs(o["at"] - event["at"]) if looped else 9.0) if o["kind"] == event["kind"] else 9.0 for o in left]
        near = int(np.argmin(gap)) if gap and min(gap) <= ALIKE else None
        events.append({"kind": event["kind"], "at": round(event["at"], 3), "found": near is not None,
                       "off_s": round(gap[near] * one["seconds"], 3) if near is not None else None})
        if near is not None:
            left.pop(near)
    return {
        "looped": looped, "seconds": [round(t["seconds"], 3) for t in (one, two)], "drawings": [t["drawings"] for t in (one, two)],
        "drawings_per_s": [round(t["drawings"] / t["seconds"], 1) for t in (one, two)], "alike": round(float(fits[step]), 3),
        "shift": round(step / STEPS, 3), "curves": [np.round(smooth[0], 3).tolist(), np.round(np.roll(smooth[1], step), 3).tolist()],
        "events": events, "extra": [{"kind": e["kind"], "at": round(e["at"], 3)} for e in left],
    }


def _smooth(curve, looped: bool) -> np.ndarray:
    wide = np.pad(curve, 4, mode="wrap" if looped else "edge")
    return np.convolve(wide, np.hanning(9)[1:-1] / np.hanning(9).sum(), mode="same")[4:-4]


def _alike(a, b) -> float:
    a, b = a - a.mean(), b - b.mean()
    size = float(np.linalg.norm(a) * np.linalg.norm(b))
    return float(a @ b) / size if size > 1e-9 else 0.0


def compare_text(found: dict[str, Any]) -> str:
    what = "uma volta" if found["looped"] else "a tomada"
    lines = [
        "Referencia contra o seu video",
        f"  Duracao de {what}: {_n(found['seconds'][0])} s contra {_n(found['seconds'][1])} s ({_n(100 * (found['seconds'][1] / found['seconds'][0] - 1), 0)}%)",
        f"  Desenhos por segundo: {_n(found['drawings_per_s'][0], 1)} contra {_n(found['drawings_per_s'][1], 1)}",
        f"  Forma do ritmo: {_n(100 * max(found['alike'], 0), 0)}% igual (onde acelera e onde segura, sem contar a duracao)",
    ]
    for event in found["events"]:
        name, place = KINDS[event["kind"]][0], f"a {_n(100 * event['at'], 0)}% do movimento"
        lines.append(f"  {name.capitalize()} {place}: {'tem, a ' + _n(1000 * event['off_s'], 0) + ' ms do lugar' if event['found'] else 'FALTA no seu'}")
    lines += [f"  {KINDS[e['kind']][0].capitalize()} a {_n(100 * e['at'], 0)}% do movimento: so no seu" for e in found["extra"]]
    return "\n".join(lines)
