"""Evidências: o movimento em imagens paradas e em vídeo, para a IA e para o criador olharem.

Uma IA não assiste a um vídeo. Ela lê o conjunto, a rota, a folha quadro a quadro e os gráficos, e por isso cada imagem diz
o que mostra, usa sempre as mesmas cores e cabe no tamanho em que a IA enxerga sem perder detalhe. Aqui fica a porta de
entrada, que são as funções `write_*`, e o pacote, que junta tudo com um manifesto e uma página.
"""
from __future__ import annotations

from datetime import datetime
import json
import os
import re
from typing import Any, Iterable, Sequence

import numpy as np

from .analyze import analyze_track
from .evidence_draw import ALERT, FINGER, Shot, slot_rims
from .evidence_family import write_family
from .evidence_graphs import write_graphs
from .evidence_page import build_page
from .evidence_route import write_route
from .evidence_sheets import write_compare, write_sheet
from .evidence_video import make_video, write_video
from .evidence_view import AFTER, BEFORE, JUDGE, View, passage_numbers, slot_name, track_label
from .hygiene import mend
from .influence import analyze_influence
from .limits import changed_limits
from .mathx import norm
from .raster import Canvas, png_size
from .result import Take, ThrowReport, _plain
from .track import MotionTrack


SCHEMA = "arenamon.motion-lens-evidence/1.1"
HOW_TO = {
    "family": ("os gestos de cada slot juntos: rotas, velocidades e o que cada gesto deu",
               "Quanto mais clara a linha, mais forte o gesto. Curvas com o mesmo pico querem dizer que a força não manda no voo; rotas todas pelo "
               "mesmo lado, que o lado não vem do gesto"),
    "video": ("em velocidade normal e depois a 25%",
              "Os fantasmas são os três quadros anteriores do jogo e cada ponto do caminho é um quadro. Quem não assiste a vídeo lê a "
              "rota e as folhas"),
    "route": ("o caminho do dedo e o da carta, a passagem de perto, os números e os alertas",
              "Pontos afastados são passos grandes. No quadro da passagem, os círculos vazios são onde a carta estaria se seguisse o "
              "gesto, e o cone é "
              "o rumo dele com o limite de direção: a carta que continua o arraste passa por eles. Os contornos são as poses"),
    "graphs": ("velocidade, direção, giro, esticão e curvatura no tempo, atravessando o instante de soltar",
               "A linha branca é o instante de soltar. Um degrau em cima dela quer dizer que o voo não continua o arraste. As áreas claras são os "
               "limites da passagem"),
    "compare": ("antes em cima e depois embaixo, quadro a quadro, com o mesmo gesto",
                "Cada coluna é o mesmo instante. O fantasma é o quadro anterior: se ele não toca a carta, o olho não liga uma pose à outra"),
    "sheet": ("todos os quadros, dos 8 últimos do arraste até o contato",
              "O fantasma e a seta mostram o passo, o canto marcado mostra o giro, e os números ao lado dizem rumo, giro, esticão e curvatura de "
              "cada quadro. A miniatura mostra onde a carta está na tela"),
}


def write_pack(
    tracks: dict[str, MotionTrack], out_dir: str, reports: dict[str, ThrowReport] | None = None,
    before: dict[str, MotionTrack] | None = None, title: str = "", before_reports: dict[str, ThrowReport] | None = None,
) -> dict[str, Any]:
    """Todas as evidências de cada trilha, a comparação quando `before` traz o mesmo nome, `manifest.json` e `index.html`.

    O relatório que não vier é feito aqui. Devolve o manifesto; os caminhos dele contam a partir de `out_dir`.
    """
    os.makedirs(out_dir, exist_ok=True)
    before = {name: track for name, track in (before or {}).items() if name in tracks}
    reports = {name: (reports or {}).get(name) or analyze_track(track) for name, track in tracks.items()}
    old_reports = {name: (before_reports or {}).get(name) or analyze_track(track) for name, track in before.items()}
    slots = _all_slots([*tracks.values(), *before.values()])
    group = str(next(iter(tracks.values())).meta.get("grupo") or "Lançamentos")
    files: list[dict[str, Any]] = []
    entries: dict[str, Any] = {}

    def told(issue, view: View) -> dict[str, Any]:
        """O alerta com o quadro das imagens: gravação mais fina que 60 por segundo é desenhada com menos quadros do que tem."""
        item = _plain(issue.to_dict())
        item["metadata"]["drawn_frame"] = view.flight(view.frame_of(issue.metadata["t"]))
        return item

    def add(kind: str, name: str | None, label: str, version: str, paths: list[str], size: tuple[int, int] | None = None) -> None:
        shows, how = HOW_TO[kind]
        for k, path in enumerate(paths):
            width, height = size or png_size(path)
            files.append({
                "path": os.path.basename(path), "track": name, "kind": kind, "version": version,
                "shows": f"{label}: {shows}" + (f" (folha {k + 1} de {len(paths)})" if len(paths) > 1 else ""),
                "how_to_read": how, "width": width, "height": height, "bytes": os.path.getsize(path),
            })

    family = write_family(tracks, os.path.join(out_dir, "conjunto.png"), before, slots, f"{group}: o conjunto dos gestos")
    if family:
        add("family", None, group, "antes e depois" if before else "depois", [family])
    stems = _stems(tracks)
    changed = sorted({text for report in (*reports.values(), *old_reports.values()) for text in changed_limits(report.limits)})
    for name, track in tracks.items():
        old, report, old_report = before.get(name), reports[name], old_reports.get(name)
        label = track_label(track)
        stem = os.path.join(out_dir, stems[name])
        version = "antes e depois" if old is not None else "depois"
        items = [t for t in (old, track) if t is not None]
        video, _kind, width, height = make_video(items, f"{stem}_video.mp4", (1.0, 0.25), None if old is not None else [label], None, slots)
        add("video", name, label, version, [video], (width, height))
        add("route", name, label, version, [write_route(track, f"{stem}_rota.png", old, report, slots=slots, title=label, other_report=old_report)])
        add("graphs", name, label, version, [write_graphs(track, f"{stem}_graficos.png", old, report, title=label, other_report=old_report)])
        if old is not None:
            add("compare", name, label, version, write_compare(old, track, f"{stem}_comparacao.png", (old_report, report), slots, label))
        add("sheet", name, label, "depois", write_sheet(track, f"{stem}_folha.png", report, AFTER, slots, label))
        if old is not None:
            add("sheet", name, label, "antes", write_sheet(old, f"{stem}_folha_antes.png", old_report, BEFORE, slots, f"{label}, antes"))
        entries[name] = {"label": label, "slot": track.meta.get("slot"), "slot_name": slot_name(track)}
        for key, tr, rep in (("before", old, old_report), ("after", track, report)):
            if tr is not None:
                view = View(tr, rep)
                entries[name][key] = {
                    "numbers": passage_numbers(tr, rep), "score": rep.overall_score,
                    "alerts": [told(i, view) for i in rep.alerts], "notices": [told(i, view) for i in rep.notices],
                    "notes": view.notes + rep.notes,
                }

    manifest = {
        "schema": SCHEMA,
        "title": title or f"{group}: {'antes e depois' if before else 'evidências'}",
        "judge": JUDGE,
        "created": datetime.now().isoformat(timespec="seconds"),
        "page": "index.html",
        "colors": {"antes": BEFORE.color, "depois": AFTER.color, "dedo": FINGER, "alerta": ALERT},
        "limits_changed": changed,
        "without_before": [name for name in tracks if name not in before] if before else [],
        "set": {key: _influence(some, reps) for key, some, reps in (("before", before, old_reports), ("after", tracks, reports)) if some},
        "tracks": entries,
        "files": files,
    }
    with open(os.path.join(out_dir, "manifest.json"), "w", encoding="utf-8", newline="\n") as handle:
        json.dump(manifest, handle, ensure_ascii=False, indent=1)
    with open(os.path.join(out_dir, "index.html"), "w", encoding="utf-8", newline="\n") as handle:
        handle.write(_page_of(manifest, tracks, before, slots))
    return manifest


def _stems(names: Iterable[str]) -> dict[str, str]:
    """Começo do nome dos arquivos de cada trilha. Dois nomes que dariam no mesmo arquivo ganham número; o Windows não
    diferencia maiúscula de minúscula."""
    out: dict[str, str] = {}
    used = {"conjunto"}
    for name in names:
        stem = base = re.sub(r"[^A-Za-z0-9_-]+", "_", name)
        k = 1
        while stem.lower() in used:
            k += 1
            stem = f"{base}_{k}"
        used.add(stem.lower())
        out[name] = stem
    return out


def _influence(tracks: dict[str, MotionTrack], reports: dict[str, ThrowReport]) -> dict[str, Any]:
    """O que só o conjunto mostra: se a força e o lado do gesto mudam o voo."""
    found = analyze_influence([mend(Take(track, reports[name].limits)) for name, track in tracks.items()])
    return {"alerts": [_plain(i.to_dict()) for i in found.issues], "notes": found.notes, "reason": found.reason}


def _all_slots(tracks: Sequence[MotionTrack]) -> list[tuple[np.ndarray, np.ndarray]]:
    """Os lugares de pouso de todas as trilhas, sem repetir."""
    out: list[tuple[np.ndarray, np.ndarray]] = []
    for track in tracks:
        if all(norm(track.goal_pos - pos) > 0.05 for pos, _base in out):
            out.append((track.goal_pos, track.goal_base))
    return out


def _page_of(manifest: dict[str, Any], tracks: dict[str, MotionTrack], before: dict[str, MotionTrack], slots) -> str:
    """Prepara as miniaturas das rotas, todas na mesma janela da tela, e monta a página."""
    shapes: dict[str, Any] = {}
    corners = []
    for name, track in tracks.items():
        new = View(track)
        tr = new.track
        old = View(before[name]) if name in before else None
        shapes[name] = {
            "after": tr.px[new.start:new.contact + 1].tolist(),
            "before": [] if old is None else old.track.px[old.start:old.contact + 1].tolist(),
            "finger": tr.finger[new.start:tr.cut].tolist() if new.has_finger else [],
            "release": tr.px[max(tr.cut - 1, 0)].tolist(),
            "slots": [rim.tolist() for rim in slot_rims(Shot(Canvas(2, 2), (1.0, 1.0), 1.0), tr, -1, slots)],
        }
        corners += [np.array(line) for line in (*(shapes[name][key] for key in ("after", "before", "finger")), *shapes[name]["slots"]) if line]
    points = np.concatenate(corners)
    lo, hi = points.min(axis=0) - 50.0, points.max(axis=0) + 50.0
    sides = {track.meta.get("slot") for track in tracks.values()}
    columns = len(sides) if len(sides) > 1 and len(tracks) % len(sides) == 0 else min(len(tracks), 3)
    return build_page(manifest, shapes, f"{lo[0]:.0f} {lo[1]:.0f} {hi[0] - lo[0]:.0f} {hi[1] - lo[1]:.0f}", columns)


__all__ = ["HOW_TO", "passage_numbers", "write_compare", "write_family", "write_graphs", "write_pack", "write_route", "write_sheet", "write_video"]
