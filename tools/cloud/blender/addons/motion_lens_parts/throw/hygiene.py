"""Higiene dos dados: o que está quebrado na gravação, e não no estilo da animação.

Quadro repetido, buraco no tempo, matriz espelhada ou sem tamanho e tela que não bate com a câmera. Achatar no pouso e
esticar no sentido do voo é estilo, e só vira alerta quando um contrato diz em que janelas a carta pode deformar e ela
deforma fora delas. Tamanho e pose finais são do pouso (`landing.py`).
"""
from __future__ import annotations

import numpy as np

from ..models import CATEGORY_RIG_HYGIENE
from .contract import DEFORMED, Contract, deformation
from .contact import find_touch, object_width
from .limits import grade
from .mathx import norm
from .result import PillarResult, Take
from .track import MotionTrack


FROZEN = 1e-4                 # larguras que a borda anda em um quadro: menos que isso é o mesmo quadro de novo
ALIVE = 0.01                  # e o que ela precisa andar antes e depois para a parada ser do dado, e não da animação
GAP = 1.5                     # intervalo entre duas amostras, em quadros da gravação, a partir do qual falta quadro
FLAT = 1e-3                   # eixo menor que esta fração do tamanho final: o objeto sumiu
PX_OFF = 2.0                  # px: a mesma folga com que a leitura das gravações aceita uma câmera


MENDED_S = 0.050              # defeito de dado até este tamanho é refeito entre os vizinhos; maior, o jogador viu acontecer


def mend(take: Take) -> Take:
    """O lançamento sem os quadros estragados, para os outros pilares medirem o movimento e não o defeito do dado.

    Quem conta do quadro ruim é a higiene, na gravação crua. Parada ou sumiço longo não se refaz: é do movimento.
    """
    tr = take.track
    masks = []
    for bad in (_frozen(take)[0], _flat(tr)):
        for a, b in _runs(bad):
            if float(tr.t[b] - tr.t[a]) + 1.0 / tr.fps > MENDED_S + 1e-3:
                bad[a:b + 1] = False
        masks.append(bad)
    track = tr.mended(*masks)
    return take if track is tr else take.on(track)


def analyze_hygiene(take: Take) -> PillarResult:
    out = PillarResult(CATEGORY_RIG_HYGIENE)
    _matrices(take, out)
    _repeated(take, out)
    _gaps(take, out)
    _screen(take, out)
    _undeclared(take, out)
    return out


def _runs(mask) -> list[tuple[int, int]]:
    """Trechos seguidos de verdadeiro: (primeiro, último)."""
    edges = np.diff(np.concatenate(([0], np.asarray(mask, dtype=np.int8), [0])))
    return list(zip(np.nonzero(edges == 1)[0].tolist(), (np.nonzero(edges == -1)[0] - 1).tolist()))


def _worn(track: MotionTrack) -> np.ndarray:
    """A matriz que o jogador vê, já com o esticão de dentro."""
    base = track.base.copy()
    if track.corpo is not None:
        base[:, :, :2] *= np.asarray(track.corpo, dtype=np.float64)[:, None, :]
    return base


def _place(take: Take, i: int) -> str:
    n = i - take.track.cut + 1
    return f"voo+{n}" if n > 0 else "instante de soltar" if n == 0 else f"arraste{n}"


# ---------------------------------------------------------------------- matriz

def _flat(track: MotionTrack) -> np.ndarray:
    """Amostras em que a matriz não tem tamanho em algum eixo."""
    size = np.linalg.norm(track.base, axis=1).max(axis=1)
    return np.linalg.norm(_worn(track), axis=1).min(axis=1) < FLAT * max(float(np.linalg.norm(track.goal_base, axis=0).max()), float(np.median(size)))


def _matrices(take: Take, out: PillarResult) -> None:
    tr, base, flat = take.track, _worn(take.track), _flat(take.track)
    mirrored = ~flat & (np.linalg.det(base) < 0.0)
    out.measures.update({"flat_frames": int(flat.sum()), "mirrored_frames": int(mirrored.sum())})
    for mask in (flat, mirrored):
        gone = mask is flat
        for a, b in _runs(mask):
            count = b - a + 1
            where = "na gravacao inteira" if count == len(tr) else f"no {_place(take, a)}" if a == b else f"do {_place(take, a)} ao {_place(take, b)}"
            out.issues.append(take.issue(
                CATEGORY_RIG_HYGIENE, "tamanho_zero" if gone else "matriz_espelhada", "tamanho", float(tr.t[a]), count, 0.0,
                f"A matriz da carta esta {'sem tamanho em pelo menos um eixo' if gone else 'espelhada (um dos eixos esta do avesso)'} {where}: "
                f"{count} quadro{'s' if count > 1 else ''}",
                cause="Uma chave de tamanho em zero, ou uma conta que divide por zero e apaga a matriz" if gone
                else "Tamanho negativo em um eixo. A carta espelhada mostra o desenho invertido, e a rotacao dela deixa de ser confiavel",
                change="Tire a chave de tamanho zero. Para esconder a carta, use a visibilidade, nao o tamanho" if gone
                else "Troque o sinal do tamanho por uma rotacao de 180 graus: virar a carta e girar, nao espelhar",
                t_end=float(tr.t[b]), score=3.0, unit="quadros",
            ))


# ---------------------------------------------------------------------- tempo

def _frozen(take: Take) -> tuple[np.ndarray, list[tuple[int, int]]]:
    """Amostras iguais à anterior em pleno movimento, e os trechos de passos parados. Parar de leve é da animação; igual é do dado."""
    tr, base = take.track, _worn(take.track)
    half = 0.5 * np.array([tr.size_m[0], tr.size_m[1], tr.size_m[0]])
    # Média quadrática do que as quinas andam: lugar, giro, virada e tamanho de uma vez
    turned = np.sum(np.sum(np.diff(base, axis=0) ** 2, axis=1) * half ** 2, axis=1)
    moved = np.sqrt(np.sum(np.diff(tr.pos, axis=0) ** 2, axis=1) + turned) / object_width(tr)
    last = find_touch(tr).index
    found = [
        (a, b) for a, b in _runs(moved < FROZEN)
        if a >= max(tr.cut - 1, 1) and b + 1 < min(last + 1, len(moved)) and moved[a - 1] > ALIVE and moved[b + 1] > ALIVE
    ]
    mask = np.zeros(len(tr), dtype=bool)
    for a, b in found:
        mask[a + 1:b + 2] = True
    return mask, found


def _repeated(take: Take, out: PillarResult) -> None:
    tr, frame = take.track, take.limits["ref_frame_s"]
    mask, found = _frozen(take)
    frames = np.nonzero(mask)[0].tolist()
    out.measures["repeated_frames"] = [take.flight_frame(tr.t[i]) for i in frames]
    if not frames:
        return
    frozen = float(sum(tr.t[b + 1] - tr.t[a] for a, b in found))
    names = ", ".join(_place(take, i) for i in frames[:4]) + (f" e mais {len(frames) - 4}" if len(frames) > 4 else "")
    often = len(found) >= 3 and len(set(np.diff([a for a, _b in found]).tolist())) == 1
    out.issues.append(take.issue(
        CATEGORY_RIG_HYGIENE, "quadro_repetido", "posicao", float(tr.t[frames[0]]), len(frames), 0.0,
        f"A carta congela em pleno voo: {names} {'repete' if len(frames) == 1 else 'repetem'} o quadro anterior, {1000.0 * frozen:.0f} ms ao todo",
        cause=f"Um quadro repetido a cada {found[1][0] - found[0][0]}: a gravacao tem mais quadros por segundo que a animacao, que so "
              f"anda de vez em quando" if often
        else "Duas chaves iguais seguidas, ou um quadro em que o jogo nao atualizou a carta",
        change="Grave na taxa em que a animacao roda, ou atualize a carta em todo quadro (_process), e nao na fisica" if often
        else "Tire a chave repetida e deixe a curva passar direto",
        t_end=float(tr.t[frames[-1]]), score=grade(frozen, 0.5 * frame) or 0.75, unit="quadros",
    ))


def _gaps(take: Take, out: PillarResult) -> None:
    """Falta de quadro da passagem ao contato. Antes disso a mão pode esperar o dedo."""
    tr = take.track
    steps, frame = np.diff(tr.t), 1.0 / tr.fps
    out.measures["longest_gap_s"] = 0.0
    first = max(int(np.searchsorted(tr.t, tr.release_time - take.limits["handoff_direction_window_s"] - 1e-6)), 0)
    window = steps[first:find_touch(tr).index]
    if not len(window):
        return
    out.measures["longest_gap_s"] = float(window.max())
    for k in (first + np.nonzero(window > GAP * frame)[0]).tolist():
        lost = max(int(round(steps[k] / frame)) - 1, 1)
        out.issues.append(take.issue(
            CATEGORY_RIG_HYGIENE, "buraco_no_tempo", "tempo", float(tr.t[k + 1]), float(steps[k]), GAP * frame,
            f"Falta{'m' if lost > 1 else ''} {lost} quadro{'s' if lost > 1 else ''} entre {_place(take, k)} e {_place(take, k + 1)}: "
            f"{1000.0 * steps[k]:.0f} ms sem amostra, "
            f"e o normal desta gravacao e {1000.0 * frame:.0f}",
            cause="O jogo engasgou enquanto gravava, ou a gravacao foi cortada e emendada",
            change="Grave de novo com passo fixo. Ate la, o que as medidas dizem desse trecho e um palpite entre as duas pontas",
            unit="s",
        ))


# ---------------------------------------------------------------------- tela

def _screen(take: Take, out: PillarResult) -> None:
    tr = take.track
    out.measures["screen_error_px"] = None
    if tr.px is None:
        return
    if tr.camera is None:
        error = tr.meta.get("erro_camera_px")
        if error is not None:
            out.notes.append(f"Higiene: nao achei uma camera parada que explique os pixels gravados (o melhor ajuste erra {error:.0f} px). Grave a camera junto")
        return
    seen, there = np.asarray(tr.px, dtype=np.float64), tr.camera.project(tr.pos)[0]
    error = norm(seen - there)
    k = int(np.argmax(error))
    out.measures["screen_error_px"] = float(error[k])
    if error[k] <= PX_OFF:
        return
    late = bool(norm(seen[1:] - there[:-1]).max() <= PX_OFF)
    out.issues.append(take.issue(
        CATEGORY_RIG_HYGIENE, "tela_nao_bate", "posicao", float(tr.t[k]), float(error[k]), PX_OFF,
        f"O px gravado nao e onde a camera ve a carta: {error[k]:.1f} px de diferenca no {_place(take, k)} (limite {PX_OFF:g}), "
        f"{float(np.median(error)):.1f} no quadro tipico",
        cause="O px esta um quadro atrasado: foi lido antes de a carta andar" if late
        else "O px veio de outra camera, de outra resolucao de tela, ou a camera andou e a gravacao so guardou uma",
        change="Leia lugar e px no mesmo ponto do quadro, depois de mover a carta" if late
        else "Grave a camera de cada quadro, ou tire o px da gravacao: sem ele a ferramenta calcula pela camera",
        unit="px",
    ))


# ---------------------------------------------------------------------- deformação fora do contrato

def _undeclared(take: Take, out: PillarResult) -> None:
    if not take.contract:
        return
    contract, tr = Contract(take.contract), take.track
    if not contract.deformations:
        return
    amount, times = deformation(tr), tr.t - tr.release_time
    # Na mão a carta deforma com o dedo: o contrato é do que acontece depois de soltar
    outside = (amount > DEFORMED) & ~contract.allows(times, 1.0 / tr.fps) & (np.arange(len(tr)) >= tr.cut)
    out.measures["undeclared_deformation"] = float(amount[outside].max(initial=0.0))
    for a, b in _runs(outside):
        top = a + int(np.argmax(amount[a:b + 1]))
        out.issues.append(take.issue(
            CATEGORY_RIG_HYGIENE, "deformacao_fora_da_janela", "esticao", float(tr.t[a]), float(amount[top]), DEFORMED,
            f"A carta deforma fora das janelas do contrato, de {1000.0 * times[a]:.0f} a {1000.0 * times[b]:.0f} ms depois de soltar: "
            f"{100.0 * amount[top]:.0f}% no {_place(take, top)} (limite {100.0 * DEFORMED:g}%)",
            cause="A curva de esticao dura mais do que foi combinado, ou o contrato nao diz tudo que a animacao faz",
            change="Traga o esticao de volta a 1 dentro da janela, ou declare essa janela no contrato",
            t_end=float(tr.t[b]), unit="fracao",
        ))
