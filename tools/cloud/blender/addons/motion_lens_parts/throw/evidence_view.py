"""A trilha pronta para mostrar: textos para gente, o que cada quadro mede e os números da passagem.

Todas as imagens, o vídeo e a página tiram daqui o que escrevem: o mesmo valor aparece igual em todo lugar.
"""
from __future__ import annotations

from dataclasses import dataclass, replace
from functools import cached_property
import math
from typing import Any

import numpy as np

from ..models import CATEGORY_HANDOFF
from .camera import Camera
from .evidence_words import accents
from .handoff import OBJECT_PX, PLANE_S
from .mathx import angle_deg, mean_normals, norm, overlap_area, rotation_steps, unit, wrap_deg
from .result import Take, ThrowReport, _plain
from .track import MotionTrack, step_px


DRAW_FPS = 60.0                            # quadros por segundo das imagens; gravação mais fina é desenhada nesta taxa
DRAG_FRAMES = 8                            # quantos quadros do arraste, com o de soltar, entram nas folhas
JUDGE = "A ferramenta mede e alerta. Quem julga o visual é o criador."


@dataclass(frozen=True)
class Look:
    """Papel de uma trilha e a cor dele: a mesma em todas as imagens, no vídeo e na página."""

    name: str
    color: tuple[int, int, int]


BEFORE = Look("Antes", (217, 89, 38))
AFTER = Look("Depois", (57, 135, 229))


# ---------------------------------------------------------------------- textos

SINGULAR = {"graus": "grau", "larguras": "largura", "silhuetas": "silhueta", "quadros": "quadro", "voltas": "volta"}


def number(value: float, digits: int | None = None) -> str:
    """Número com vírgula. Sem `digits`: 3 algarismos, 2 quando é menor que 1, ou inteiro quando é grande."""
    value = float(value) + 0.0
    if digits is None:
        text = f"{value:.0f}" if abs(value) >= 100.0 else (f"{value:.3g}" if abs(value) >= 1.0 else f"{value:.2g}")
    else:
        text = f"{value:.{digits}f}"
    return (text if text.strip("-0.") else text.lstrip("-")).replace(".", ",")      # sem "-0,0"


def signed(value: float) -> str:
    """Inteiro com sinal, menos no zero, que não tem lado."""
    return f"{value:+.0f}" if abs(value) > 0.5 else "0"


def quantity(value: float, unit_name: str) -> str:
    """Valor com a unidade dos limites, escrita para gente: 0,29 "fracao por quadro" é 29% por quadro."""
    if unit_name.startswith("fracao"):
        return f"{number(value * 100.0)}%{accents(unit_name[6:])}"
    words = unit_name.split(" ")
    if abs(value) < 2.0:
        words[0] = SINGULAR.get(words[0], words[0])
    glue = "" if words[0] in ("x", "") else " "
    return f"{number(value)}{glue}{accents(' '.join(words))}"


def frame_name(flight: int) -> str:
    """Nome do quadro contado do instante de soltar: voo+5, soltar, arraste-3."""
    return f"voo+{flight}" if flight >= 1 else ("soltar" if flight == 0 else f"arraste{flight}")


def alert_name(issue) -> str:
    """Nome do alerta. Os de forma dizem também o canal: são três."""
    name = accents(issue["kind"].replace("_", " ")).capitalize()
    return f"{name}, {accents(issue['bone'])}" if "forma" in issue["kind"] else name


def alert_text(issue) -> str:
    """O alerta em uma linha: o que é, quanto mediu e o limite. Aceita o `Issue` ou o dicionário dele."""
    m = issue["metadata"]
    limit = quantity(m["limit"], "fracao") if m["unit"].startswith("fracao") else number(m["limit"])
    return f"{alert_name(issue)}: {quantity(m['measured'], m['unit'])} (limite {limit})"


def widths_text(wide: float) -> str:
    return f"{number(wide, 2)} largura{'s' if wide >= 1.995 else ''}"


# ---------------------------------------------------------------------- a trilha pronta para desenhar

def _facing_camera(track: MotionTrack) -> Camera:
    """Vista para a gravação que não traz câmera: de frente para o plano do movimento, meio virada para a face do objeto.

    Os pixels dela são os da passagem sem câmera: ao soltar, o objeto tem `OBJECT_PX` de largura.
    """
    center = 0.5 * (track.pos.min(axis=0) + track.pos.max(axis=0))
    _u, spread, axes = np.linalg.svd(track.pos - track.pos.mean(axis=0), full_matrices=True)
    back = axes[2] if spread[1] > 1e-6 else np.array([0.0, -1.0, 0.0])
    if back @ np.array([0.2, -1.0, 0.5]) < 0.0:
        back = -back                                       # de frente ou de cima, como se olha uma cena no Blender
    normals = track.rot[:, :, 2]
    face = np.linalg.eigh(normals.T @ normals)[1][:, 2]    # de lado, um objeto chato seria só um fio
    side = face - (face @ back) * back
    if norm(side) > 0.2:
        side *= np.sign(side @ np.array([0.2, -1.0, 0.5])) or 1.0
        back = unit(back + 0.6 * unit(side))
    up = np.array([0.0, 0.0, 1.0]) if abs(back[2]) < 0.9 else np.array([0.0, 1.0, 0.0])
    right = unit(np.cross(up, back))
    basis = np.stack((right, np.cross(back, right), back), axis=1)
    reach = float(norm(track.pos - center).max()) + float(max(track.size_m) * track.size.max())
    half = math.tan(math.radians(18.0))
    camera = Camera(center + back * reach / half * 1.05, basis, half, (1080, 1080))
    release = max(track.cut - 1, 0)
    wide = float(track.size[release] * track.size_m[0] * camera.scale(camera.project(track.pos[release])[1]))
    side_px = max(int(round(1080.0 * OBJECT_PX / wide)), 2)
    return replace(camera, screen=(side_px, side_px))


class View:
    """Uma trilha pronta para desenhar: com câmera, no máximo 60 quadros por segundo (ou `fps`), e os alertas por quadro."""

    def __init__(self, track: MotionTrack, report: ThrowReport | None = None, look: Look = AFTER, fps: float | None = None) -> None:
        self.notes: list[str] = []
        self.look = look
        self.is_card = track.outline is None
        self.thing, self.of_thing = ("a carta", "da carta") if self.is_card else ("o objeto", "do objeto")
        self.seen = "pela câmera do jogo" if track.camera is not None else "em vista automática"
        if not track.has_gesture:
            self.notes.append("A gravação não traz o arraste.")
        elif track.finger is None:
            self.notes.append("A gravação não traz o dedo.")
        if track.camera is None:
            self.notes.append(f"Sem câmera na gravação: vista automática, em que {self.thing} tem {OBJECT_PX:.0f} px de largura ao soltar.")
            track = replace(track, camera=_facing_camera(track), px=None, finger=None, trails=None)
        if fps is not None:
            track = track.resampled(fps, glide=True)
        elif track.fps > DRAW_FPS * 1.05:
            self.notes.append(f"Gravada a {track.fps:.0f} quadros por segundo, desenhada a {DRAW_FPS:.0f}.")
            track = track.resampled(DRAW_FPS)
        elif track.fps < DRAW_FPS * 0.95:
            self.notes.append(f"Gravada a {track.fps:.0f} quadros por segundo; os limites por quadro valem para 1/60 s.")
        if report is None:
            self.notes.append("Sem análise: os alertas não estão marcados.")
        self.track = track
        self.take = Take(track, report.limits if report is not None else None)
        self.contact = self.take.contact
        self.start = max(track.cut - DRAG_FRAMES, 0)
        self.alerts = list(report.alerts) if report is not None else []
        # Quebram um limite do criador sem pesar na nota: reflexo de outro alerta, ou medido sem câmera
        self.quiet = [i for i in report.notices if i.metadata["creator_limits"]] if report is not None else []
        self.judged = report.measures.get(CATEGORY_HANDOFF, {}) if report is not None else {}
        self.resting = self.judged.get("at_rest", self.take.at_rest)   # a mão parou: não há rumo nem velocidade a continuar
        self.steps = step_px(track)
        # A velocidade do gesto que os limites usaram: a da janela ou a do último quadro, a que ficar mais perto do voo
        aim, pace = self.judged.get("reference_direction_deg"), self.judged.get("reference_speed_px_s")
        known = aim is not None and pace is not None
        self.reference = pace * np.array([math.cos(math.radians(aim)), math.sin(math.radians(aim))]) if known else self.take.gesture

    @property
    def has_finger(self) -> bool:
        return self.track.finger is not None and self.track.has_gesture

    # -------------------------------------------------------------- quadros

    @property
    def held_still(self) -> str:
        """Por que não há rumo a continuar, quando `resting`: o dedo parou, ou puxava e a carta mal andava na mão."""
        if self.take.let_go:
            return "o gesto parou antes de soltar"
        return f"o dedo puxava, mas {self.thing} quase não andava na mão"

    def flight(self, i: int) -> int:
        return i - self.track.cut + 1

    def ms(self, i: int) -> float:
        return float(self.track.t[i] - self.track.release_time) * 1000.0

    def frame_of(self, t: float) -> int:
        return int(np.argmin(np.abs(self.track.t - t)))

    def alerts_at(self, i: int) -> list:
        return [a for a in self.alerts if self.frame_of(a.metadata["t"]) == i]

    def in_alert(self, i: int) -> bool:
        return any(
            self.frame_of(a.metadata["t"]) <= i <= self.frame_of(a.metadata["t_end"] or a.metadata["t"]) for a in self.alerts
        )

    # -------------------------------------------------------------- o que cada quadro mede, no quadro em que o passo chega

    @cached_property
    def speed(self) -> np.ndarray:
        """Velocidade na tela, px/s. A primeira amostra não tem passo: NaN."""
        return np.concatenate(([np.nan], self.steps[1:] / np.diff(self.track.t)))

    @cached_property
    def heading(self) -> np.ndarray:
        """Rumo do passo na tela, em graus: 0 = direita, -90 = para cima. Passo pequeno demais não tem rumo: NaN."""
        angle = np.concatenate(([np.nan], angle_deg(np.diff(self.track.px, axis=0))))
        return np.where(np.nan_to_num(self.speed) >= self.take.limits["rest_speed_px_s"], angle, np.nan)

    @cached_property
    def turns(self) -> np.ndarray:
        """Rotação inteira de cada passo, em graus, com o balanço e a virada: um vetor por amostra."""
        return np.concatenate((np.zeros((1, 3)), np.degrees(rotation_steps(self.track.quats))))

    @cached_property
    def roll(self) -> np.ndarray:
        """Só o giro de cada passo, em graus, em volta da normal do plano do objeto, como os alertas medem. + = anti-horário para quem olha."""
        tr, hand = self.track, max(self.track.cut, 1)
        normal = tr.rot[:, :, 2]
        axis = mean_normals(normal, tr.t, PLANE_S)         # no ar a carta vira de costas: vale a média em volta de cada instante
        axis[:hand] = normal[:hand]
        axis[:hand] *= np.where(axis[:hand] @ tr.camera.at_sample(hand - 1).basis[:, 2] < 0.0, -1.0, 1.0)[:, None]
        if hand < len(tr) and axis[hand] @ axis[hand - 1] < 0.0:
            axis[hand:] *= -1.0
        return np.concatenate(([0.0], np.sum(self.turns[1:] * unit(axis[1:] + axis[:-1]), axis=1)))

    def widths(self, i: int) -> float:
        """Passo até a amostra `i`, em larguras do objeto naquele quadro."""
        return float(self.steps[i] / max(float(self.track.width_px[i]), 1e-6))

    def apart(self, i: int) -> bool:
        """A pose não encosta na anterior: nada na tela liga uma à outra."""
        outlines = self.track.silhouettes
        return i > 0 and overlap_area(outlines[i - 1], outlines[i]) <= 0.0

    def face(self, i: int) -> float:
        """1 = de frente para a câmera, 0 = de perfil, -1 = de costas."""
        tr = self.track
        return float(tr.rot[i][:, 2] @ unit(tr.camera.at_sample(i).origin - tr.pos[i]))

    def facts(self, i: int) -> list[str]:
        """O quadro em números curtos, para quem não quer adivinhar pelo desenho: os canais que o criador cobra."""
        face, tr = self.face(i), self.track
        out = [f"{signed(self.ms(i))} ms", self.take.phase_at(tr.t[i]), "de perfil" if abs(face) < 0.17 else ("frente" if face > 0.0 else "verso")]
        if i > 0:
            out.append(f"rumo {wrap_deg(self.heading[i]):.0f}°" if np.isfinite(self.heading[i]) else "sem rumo")
            out.append(f"giro {signed(self.roll[i])}°")
        out.append(f"altura {number(tr.shape[i, 1], 2)}")
        if tr.bend is not None:
            out.append(f"curva {number(tr.bend[i], 2)}")
        return out


# ---------------------------------------------------------------------- os números da passagem

def passage_numbers(track: MotionTrack, report: ThrowReport | None = None) -> dict[str, Any]:
    """Os números da passagem e do voo, os mesmos das imagens. None = não existe nesta gravação.

    `release_*` é o último passo da mão; `gesture_*` é a média da janela da passagem; `reference_*` é a régua dos limites, que é
    a dessas duas que ficar mais perto do voo. Com relatório, a mudança de direção e a razão das velocidades são as que ele julgou.
    """
    view = View(track, report)
    tr, take = view.track, view.take
    begin = max(tr.cut - 1, 0)
    first = begin + 1
    end = max(view.contact, first)
    held, moving = tr.has_gesture, tr.has_gesture and not view.resting
    speed, heading, spin = np.nan_to_num(view.speed), view.heading, view.roll
    peak = first + int(np.argmax(speed[first:end + 1]))
    biggest = first + int(np.argmax(view.steps[first:end + 1]))
    widest = max(range(first, end + 1), key=view.widths)          # longe da câmera a carta é menor: pode ser outro quadro
    early = [i for i in range(first, end + 1) if tr.t[i] - tr.release_time <= take.limits["handoff_direction_window_s"] + 1e-6]
    turns = np.abs(wrap_deg(heading[early] - angle_deg(view.reference)))
    turns = turns[np.isfinite(turns)]
    change = turns.max() if moving and len(turns) else None
    ratio = speed[first] / norm(view.reference) if moving else None
    bend = np.zeros(len(tr)) if tr.bend is None else tr.bend
    return _plain({
        "release_speed_px_s": speed[begin] if held else None,
        "release_direction_deg": wrap_deg(heading[begin]) if held else None,
        "finger_speed_px_s": take.hand_speed if held and tr.finger is not None else None,
        "finger_direction_deg": angle_deg(take.hand) if held and tr.finger is not None and not take.let_go else None,
        "gesture_speed_px_s": take.gesture_speed if held else None,
        "gesture_direction_deg": angle_deg(take.gesture) if moving else None,
        "reference_speed_px_s": norm(view.reference) if moving else None,
        "reference_direction_deg": angle_deg(view.reference) if moving else None,
        "first_speed_px_s": speed[first],
        "first_direction_deg": wrap_deg(heading[first]),
        "direction_change_deg": view.judged.get("direction_change_deg", change),
        "speed_ratio": view.judged.get("speed_ratio", ratio),
        "peak_speed_px_s": speed[peak],
        "peak_frame": view.flight(peak),
        "biggest_step_px": view.steps[biggest],
        "biggest_step_frame": view.flight(biggest),
        "biggest_step_widths": view.widths(widest),
        "biggest_step_widths_frame": view.flight(widest),
        "apart_frames": [view.flight(i) for i in range(first, end + 1) if view.apart(i)],
        "stretch_release": tr.shape[begin, 1] if held else None,
        "stretch_first": tr.shape[first, 1],
        "bend_release": bend[begin] if held else None,
        "bend_first": bend[first],
        "spin_release_deg_frame": spin[begin] if held else None,
        "spin_first_deg_frame": spin[first],
    })


def passage_rows(n: dict[str, Any]) -> list[tuple[str, str]]:
    """Os mesmos números em linhas de tabela: (o que é, valor escrito)."""
    held = n["release_speed_px_s"] is not None
    still = "parada ao soltar" if held else "sem arraste"

    def speed(value: str, angle: str) -> str:
        if n[value] is None:
            return "sem arraste"
        return f"{number(n[value], 0)} px/s" + (f" a {number(n[angle], 0)}°" if n[angle] is not None else ", sem rumo")

    def change(a: str, b: str, digits: int, unit_name: str = "") -> str:
        return ("" if n[a] is None else f"{number(n[a], digits)} para ") + f"{number(n[b], digits)}{unit_name}"

    finger = [] if n["finger_speed_px_s"] is None else [("Dedo ao soltar", speed("finger_speed_px_s", "finger_direction_deg"))]
    return finger + [
        ("Carta ao soltar", speed("release_speed_px_s", "release_direction_deg")),
        ("Carta na mão, a régua dos dois limites "
         "abaixo", still if n["reference_speed_px_s"] is None else speed("reference_speed_px_s", "reference_direction_deg")),
        ("Primeiro quadro do voo", speed("first_speed_px_s", "first_direction_deg")),
        ("Maior mudança de direção em 50 ms", still if n["direction_change_deg"] is None else f"{number(n['direction_change_deg'], 0)}°"),
        ("Primeiro quadro em relação à carta na mão", still if n["speed_ratio"] is None else f"{number(n['speed_ratio'], 2)}x"),
        ("Esticão, de soltar para voo+1", change("stretch_release", "stretch_first", 2)),
        ("Curvatura, de soltar para voo+1", change("bend_release", "bend_first", 2)),
        ("Giro por quadro, de soltar para voo+1", change("spin_release_deg_frame", "spin_first_deg_frame", 1, "°")),
        ("Pico de velocidade", f"{number(n['peak_speed_px_s'], 0)} px/s em voo+{n['peak_frame']}"),
        ("Maior passo entre dois quadros", f"{number(n['biggest_step_px'], 0)} px em voo+{n['biggest_step_frame']}"),
        ("Maior passo, em larguras", f"{widths_text(n['biggest_step_widths'])} em voo+{n['biggest_step_widths_frame']}"),
        ("Poses que não encostam na anterior", ", ".join(f"voo+{k}" for k in n["apart_frames"]) or "nenhuma"),
    ]


def slot_name(track: MotionTrack) -> str:
    return f"slot {('da esquerda', 'do meio', 'da direita')[track.slot_side + 1]}"


def track_label(track: MotionTrack) -> str:
    """Nome para gente: "Rápido, esquerda". Sem gesto e slot no nome da gravação, ele fica como está."""
    gesture = str(track.meta.get("gesto") or "")
    if not gesture or "slot" not in track.meta:
        return track.name
    return f"{accents(gesture.replace('_', ' ')).capitalize()}, {('esquerda', 'meio', 'direita')[track.slot_side + 1]}"
