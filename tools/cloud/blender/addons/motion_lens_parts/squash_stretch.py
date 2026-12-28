"""Squash & stretch: mede a deformação, dá nome a cada momento e cria a deformação a partir do movimento. Só NumPy, sem Blender.

A forma de cada quadro é comparada com a forma de repouso e vira um esticão em eixos do mundo (logaritmo: 0 = repouso,
positivo estica, negativo amassa). Velocidades em tamanhos da peça por segundo: 30 e 60 fps dão o mesmo resultado.
"""
from __future__ import annotations

from dataclasses import asdict, dataclass, field, fields, replace
from typing import Any

import numpy as np

# Medido quadro a quadro em "Billy Character Demo - It's Showtime!" (Zenless Zone Zero, 60 fps), trechos de 18,0 a 27,5 s e 33,0 a 38,5 s
REFERENCE = {
    "coracao": {"amassa_altura": 0.41, "amassa_largura": 1.35, "salta_altura": 1.39, "amassando_s": 0.083, "segura_s": 0.050, "solta_s": 0.050,
                "salto_s": 0.050, "assenta_s": 0.033, "rebote": 0.23, "oscilacoes": 1},
    "cabelo": {"queda_altura_por_largura": 1.64, "chegada_altura_por_largura": 0.80, "atraso_s": 0.10, "velocidade_tamanhos_s": 7.0},
    "corpo": {"deslocamento_s": (0.12, 0.15), "assenta_s": 0.17, "pausa_s": (0.08, 0.42)},
}

LIMITS: dict[str, tuple[float, str, str]] = {
    "minimo": (0.03, "ln", "abaixo de 3% a deformacao nao conta; o pico de um evento precisa do dobro"),
    "plana": (0.15, "fracao do tamanho", "peca mais fina que isto e medida como plana: a espessura dela nao diz nada"),
    "clareza": (0.50, "fracao", "quanto da deformacao um esticao explica; abaixo disto a forma dobra, e nao estica"),
    "volume": (0.20, "ln", "volume pode variar 20% no pico; a regra classica e manter o volume"),
    "eixo": (30.0, "graus", "o esticao segue a direcao do movimento"),
    "atraso": (0.10, "s", "do contato ao pico do amasso; no video o cabelo leva 0,10 s"),
    "adianto": (0.034, "s", "amassar antes de tocar: ate 2 quadros a 60 fps"),
    "oscilacoes": (3, "vezes", "no video ha 1 rebote e a forma assenta"),
    "sempre": (0.60, "fracao", "deformado em mais de 60% do tempo parece borracha"),
    "contato": (3.0, "tamanhos/s", "mudanca de velocidade que pede amasso"),
    "voo": (5.0, "tamanhos/s", "velocidade que pede esticao"),
}
STRETCH, SQUASH = "estica", "amassa"
CROUCH = 0.6                      # quem corre rente ao chão agacha esta parte do amasso; amassar de lado faria dele um poste
ROLES = {
    "preparacao": "amassa antes de sair",
    "esticao": "estica na direcao do movimento",
    "impacto": "amassa ao tocar ou parar",
    "rebote": "passa do repouso para o lado contrario",
    "assentamento": "ultimas oscilacoes, menores",
    "acento": "deforma sem deslocamento: emocao ou destaque",
}
BEATS = ("contato", "saida", "chegada", "acento")
FORMAT, FORMAT_VERSION = "motion-lens.squash", 1


def limit(name: str) -> float:
    return LIMITS[name][0]


# ---------------------------------------------------------------- medir a forma

@dataclass
class Shape:
    """Deformação de cada quadro, em eixos do mundo."""
    fps: float
    size: float
    dims: int                    # 2 = peça plana, 3 = sólida
    rest: int                    # linha usada como repouso
    center: np.ndarray           # (n, 3)
    strain: np.ndarray           # (n, 3, 3) logaritmo do esticão
    volume: np.ndarray           # (n,) soma dos logaritmos: 0 = volume mantido
    bend: np.ndarray             # (n,) quanto a forma dobra além do esticão
    clarity: np.ndarray          # (n,) 1 = a deformação é só esticão, 0 = é só dobra
    plane: np.ndarray            # (n, 3, 3) projeta no plano da peça; identidade na sólida

    @property
    def pure(self) -> np.ndarray:
        """Só a mudança de forma, sem a de volume."""
        return self.strain - (self.volume / self.dims)[:, None, None] * self.plane

    @property
    def amount(self) -> np.ndarray:
        return np.abs(np.linalg.eigvalsh(self.pure)).max(axis=1)


def measure(points: Any, fps: float, rest: int | None = None) -> Shape:
    """Mede a deformação de uma nuvem de pontos (n quadros, m pontos, 3). Sem `rest`, o repouso é o quadro de forma mais comum."""
    cloud = np.asarray(points, float)
    if cloud.ndim != 3 or cloud.shape[2] != 3 or cloud.shape[1] < 3:
        raise ValueError("Preciso de pelo menos 3 pontos por quadro, cada um com x, y e z")
    if not np.isfinite(cloud).all():
        raise ValueError("Ha pontos sem posicao valida (NaN ou infinito)")
    if fps <= 0:
        raise ValueError("Quadros por segundo tem de ser maior que zero")
    n = len(cloud)
    if rest is not None and not 0 <= rest < n:
        raise ValueError(f"Repouso {rest} fora da gravacao, que tem {n} quadros")
    center = cloud.mean(axis=1)
    local = cloud - center[:, None]

    def fit(row: int):
        _, spread, axes = np.linalg.svd(local[row], full_matrices=False)
        dims = int((spread > 1e-6 * max(spread[0], 1e-12)).sum())
        if spread[0] < 1e-9 or dims < 2:
            raise ValueError("Os pontos estao em cima de uma linha ou de um ponto: nao ha forma para medir")
        dims = 3 if dims == 3 and spread[2] > limit("plana") * spread[0] else 2
        flat = local[row] @ axes[:dims].T
        grad = np.einsum("km,nmi->nik", np.linalg.pinv(flat), local)          # (n, 3, dims)
        u, s, vt = np.linalg.svd(grad, full_matrices=False)
        logs = np.log(np.maximum(s, 1e-6))
        body = np.einsum("nki,nk,nkj->nij", vt, logs, vt)
        return dims, flat, grad, u, logs, vt, body

    row = 0 if rest is None else rest
    if rest is None:
        for _ in range(3):
            body = fit(row)[-1]
            middle = np.median(body, axis=0)
            nearest = int(np.argmin(((body - middle) ** 2).sum(axis=(1, 2)).round(10)))
            if nearest == row:
                break
            row = nearest
    dims, flat, grad, u, logs, vt, _ = fit(row)
    size = float(np.ptp(flat, axis=0).max())
    left = local - np.einsum("mk,nik->nmi", flat, grad)
    if dims == 2:                                             # a espessura acompanha o plano: não é dobra
        first, thick = np.linalg.svd(grad[row])[0][:, 2], local[row]
        depth = thick @ first
        normal = np.cross(u[:, :, 0], u[:, :, 1])
        for i in range(1, n):
            normal[i] *= np.sign(normal[i] @ normal[i - 1]) or 1
        left = left - np.einsum("ni,m->nmi", normal * (np.sign(normal[row] @ first) or 1), depth)
    bend = (left ** 2).sum(axis=2).mean(axis=1)
    body = np.einsum("nki,nk,nkj->nij", vt, np.exp(logs), vt) - np.eye(dims)
    pull = (np.einsum("mk,nki->nmi", flat, body) ** 2).sum(axis=2).mean(axis=1)
    return Shape(
        fps=float(fps), size=size, dims=dims, rest=row, center=center,
        strain=np.einsum("nik,nk,njk->nij", u, logs, u), volume=logs.sum(axis=1),
        bend=np.sqrt(bend) / size, clarity=pull / np.maximum(pull + bend, 1e-18),
        plane=np.einsum("nik,njk->nij", u, u),
    )


def shape_from_boxes(width: Any, height: Any, fps: float, center: Any = None, rest: int | None = None) -> Shape:
    """Mesma medida a partir de largura e altura na tela (uma mancha de cor de um vídeo, por exemplo). X = lado, Z = cima."""
    w, h = np.asarray(width, float), np.asarray(height, float)
    if w.shape != h.shape or w.ndim != 1 or (w <= 0).any() or (h <= 0).any():
        raise ValueError("Largura e altura precisam de um valor positivo por quadro")
    mid = np.zeros((len(w), 2)) if center is None else np.asarray(center, float)
    signs = np.array([(-.5, -.5), (.5, -.5), (.5, .5), (-.5, .5)])
    cloud = np.zeros((len(w), 4, 3))
    cloud[:, :, 0] = mid[:, None, 0] + signs[:, 0] * w[:, None]
    cloud[:, :, 2] = mid[:, None, 1] + signs[:, 1] * h[:, None]
    return measure(cloud, fps, rest)


# ---------------------------------------------------------------- ler o movimento

@dataclass
class Beat:
    """Instante que pede amasso. `quadro` conta da primeira linha; `eixo` aponta para longe do apoio."""
    tipo: str
    quadro: int
    eixo: tuple[float, float, float]
    amassa: float                # quanto sobra no eixo: 0.7 = 70% da altura
    forca: float = 0.0           # mudanca de velocidade medida, em tamanhos/s
    inclina: tuple[float, float] = (0.0, 0.0)    # quanto o topo vai para o lado (x, y) com a base plantada, em alturas da peça

    def __post_init__(self) -> None:
        if self.tipo not in BEATS:
            raise ValueError(f"Batida '{self.tipo}' desconhecida; use {', '.join(BEATS)}")
        axis = np.asarray(self.eixo, float)
        if axis.shape != (3,) or not np.isfinite(axis).all() or np.linalg.norm(axis) < 1e-9:
            raise ValueError(f"Batida do quadro {self.quadro}: o eixo precisa de tres numeros, nao todos zero")
        if not 0.05 <= self.amassa <= 1.0:
            raise ValueError(f"Batida do quadro {self.quadro}: amassa vai de 0.05 a 1 (1 = nao amassa)")
        lean = np.asarray(self.inclina, float)
        if lean.shape != (2,) or not np.isfinite(lean).all() or np.abs(lean).max() > 2:
            raise ValueError(f"Batida do quadro {self.quadro}: inclina precisa de dois numeros, de -2 a 2")
        self.inclina = tuple(float(x) for x in lean)
        self.eixo = tuple(float(x) for x in axis / np.linalg.norm(axis))
        self.quadro = int(self.quadro)


def _steps(path: np.ndarray, fps: float, size: float) -> np.ndarray:
    """Velocidade de cada intervalo entre quadros (n - 1), em tamanhos por segundo."""
    return np.diff(path, axis=0) * fps / size


def find_changes(path: Any, fps: float, size: float) -> list[dict[str, Any]]:
    """Onde a velocidade muda de repente: contato (bate ou para seco), chegada (freia em pouco tempo) e saída."""
    return _changes(_steps(np.asarray(path, float), fps, size), fps)


def _changes(speed: np.ndarray, fps: float) -> list[dict[str, Any]]:
    n = len(speed) + 1
    if n < 4:
        return []
    pace = np.linalg.norm(speed, axis=1)
    found: list[dict[str, Any]] = []
    for seconds, stop in ((0.033, "contato"), (0.085, "chegada")):
        width = max(1, int(round(seconds * fps)))
        padded = np.concatenate([np.repeat(speed[:1], width, axis=0), speed, np.repeat(speed[-1:], width, axis=0)])
        total = np.concatenate([np.zeros((1, 3)), np.cumsum(padded, axis=0)])
        mean = (total[width:] - total[:-width]) / width                      # mean[i] = média de padded[i : i + width]
        before, after = mean[:n], mean[width:width + n]                      # intervalos que chegam e que saem do quadro
        delta = after - before
        jump = np.linalg.norm(delta, axis=1)
        vin, vout = np.linalg.norm(before, axis=1), np.linalg.norm(after, axis=1)
        for i in np.argsort(-jump, kind="stable"):
            if jump[i] < limit("contato"):
                break
            if any(abs(i - other["quadro"]) <= max(width, round(0.1 * fps)) for other in found):
                continue
            along = float(after[i] @ before[i]) / max(vin[i], 1e-9)
            # No topo de um salto a velocidade também cai e volta, mas a aceleração é a mesma o tempo todo: ali não há freada nem arrancada
            rests_after = i < n - 1 and pace[i:i + 2 * width].mean() <= 0.35 * vin[i] and jump[min(n - 1, i + 2 * width)] <= 0.5 * jump[i]
            rests_before = i > 0 and pace[max(0, i - 2 * width):i].mean() <= 0.35 * vout[i] and jump[max(0, i - 2 * width)] <= 0.5 * jump[i]
            if vin[i] >= 0.6 * limit("contato") and along <= 0.35 * vin[i] and (stop == "contato" or rests_after):
                kind = stop
            elif rests_before:
                kind = "saida"
            else:
                continue
            found.append({"tipo": kind, "quadro": int(i), "eixo": delta[i] / jump[i], "forca": float(jump[i]),
                          "chega": float(vin[i]), "sai": float(vout[i])})
    return sorted(found, key=lambda item: item["quadro"])


# ---------------------------------------------------------------- reconhecer

@dataclass
class Event:
    papel: str
    tipo: str
    inicio: int
    pico: int
    fim: int
    quanto: float                # razão no eixo: 1.4 estica 40%, 0.6 fica com 60%
    lado: float                  # razão do outro lado, a média se forem dois
    eixo: list[float]
    volume: float                # razão de volume no pico; de área, se a peça é plana
    contato: int | None = None


def _travel(shape: Shape, cloud: np.ndarray | None) -> np.ndarray:
    """Velocidade da peça em cada intervalo, sem o que a própria mudança de forma causa.

    Quando só a forma muda, o centro se mexe mas o apoio quase não: vale o ponto mais lento, menos o que o esticão daquele
    intervalo ainda pode ter empurrado. Em movimento rígido não há o que descontar.
    """
    if len(shape.center) < 2:
        return np.zeros((0, 3))
    if cloud is None:
        speed = _steps(shape.center, shape.fps, shape.size)
    else:
        each = np.diff(cloud[:, :: max(1, cloud.shape[1] // 400)], axis=0) * shape.fps / shape.size
        speed = each[np.arange(len(each)), np.linalg.norm(each, axis=2).argmin(axis=1)]
    own = 0.5 * shape.fps * np.abs(np.linalg.eigvalsh(np.diff(shape.pure, axis=0))).max(axis=1)
    norm = np.linalg.norm(speed, axis=1)
    return speed * (np.maximum(norm - own, 0) / np.maximum(norm, 1e-12))[:, None]


def _ways(on: np.ndarray, speed: np.ndarray, near: int) -> np.ndarray:
    """Direção do movimento em volta de cada quadro. Sem movimento perto, a do mesmo trecho deformado; sem nenhuma, a vertical."""
    n, norm = len(on), np.linalg.norm(speed, axis=1)
    ways, known = np.zeros((n, 3)), np.zeros(n, bool)
    for i in np.flatnonzero(on):
        a, b = max(0, i - near), min(len(norm), i + near)
        if b > a and norm[a:b].max() > 0.5:
            best = a + int(np.argmax(norm[a:b]))
            ways[i], known[i] = speed[best] / norm[best], True
    for rows in (range(n), range(n - 1, -1, -1)):             # primeiro o que veio antes, depois o que vem a seguir
        last = None
        for i in rows:
            if known[i]:
                last = i
            elif on[i] and last is not None and abs(i - last) <= near:
                ways[i], known[i], last = ways[last], True, i
    ways[~known] = (0.0, 0.0, 1.0)
    return ways


def _runs(shape: Shape, speed: np.ndarray) -> list[tuple[int, int, int, bool]]:
    """Trechos deformados de um só tipo: (início, pico, fim, estica?)."""
    pure, amount = shape.pure, shape.amount
    n = len(amount)
    on = (amount > limit("minimo")) & (shape.clarity >= limit("clareza"))
    ways = _ways(on, speed, max(1, int(round(0.1 * shape.fps))))
    values = np.linalg.eigvalsh(pure if shape.dims == 3 else shape.strain)
    sign = np.zeros(n, int)
    for i in np.flatnonzero(on):
        low, high = -values[i, 0], values[i, -1]              # o eixo principal muda o dobro dos lados: é ele que diz se estica ou amassa
        if abs(high - low) > (0.1 if shape.dims == 3 else 0.25) * max(high, low):
            sign[i] = 1 if high > low else -1
            continue
        flat = shape.plane[i] @ ways[i]                       # plana e com a área mantida: estica de um lado e amassa do outro; a direção decide
        if np.linalg.norm(flat) < 0.2:                        # ela está de frente para o movimento
            flat = shape.plane[i] @ np.array([1.0, 0.0, 0.0])
        sign[i] = 1 if flat @ pure[i] @ flat >= 0 else -1
    runs, i = [], 0
    while i < n:
        j = i
        while j + 1 < n and sign[j + 1] == sign[i]:
            j += 1
        peak = i + int(np.argmax(amount[i:j + 1]))
        if sign[i] and amount[peak] > 2 * limit("minimo"):
            runs.append((i, peak, j, bool(sign[i] > 0)))
        i = j + 1
    return runs


def _axis(tensor: np.ndarray, stretch: bool) -> tuple[np.ndarray, float]:
    values, axes = np.linalg.eigh(tensor)
    pick = -1 if stretch else 0
    return axes[:, pick], float(values[pick])


def _contact_row(path: np.ndarray, first: int, last: int) -> int:
    """Quadro em que o ponto de apoio mais muda de velocidade."""
    bend = np.linalg.norm(path[2:] - 2 * path[1:-1] + path[:-2], axis=1)
    a, b = max(1, first), min(len(path) - 2, last)
    return a + int(np.argmax(bend[a - 1:b])) if b >= a else first


def recognise(points: Any, fps: float, rest: int | None = None, shape: Shape | None = None) -> dict[str, Any]:
    """Diz onde a peça estica e amassa, o papel de cada momento, o que está errado e onde falta deformação."""
    if shape is None:
        shape = measure(points, fps, rest)
    cloud = None if points is None else np.asarray(points, float)
    n, fps = len(shape.center), shape.fps
    speed = _travel(shape, cloud)
    norm = np.linalg.norm(speed, axis=1)
    near = max(1, int(round(0.1 * fps)))
    pure, amount = shape.pure, shape.amount
    events: list[Event] = []
    alerts: list[dict[str, Any]] = []

    def alert(kind: str, row: int, end: int, value: float, text: str, fix: str) -> None:
        alerts.append({"tipo": kind, "quadro": int(row), "ate": int(end), "valor": round(float(value), 3), "texto": text, "corrigir": fix})

    def fastest(a: int, b: int) -> np.ndarray:
        a, b = max(0, a), min(len(speed), b)
        return speed[a + int(np.argmax(norm[a:b]))] if b > a else np.zeros(3)

    ground = None if cloud is None else find_floor(cloud, shape.size)
    main: Event | None = None
    main_value = 0.0
    for start, peak, end, stretch in _runs(shape, speed):
        axis, value = _axis(pure[peak], stretch)
        came, left = fastest(start - near, start + 1), fastest(end, end + near + 1)
        here = fastest(peak - 1, peak + 1)
        vin, vout, now = (float(np.linalg.norm(v)) for v in (came, left, here))
        flying, moved = limit("voo") * 0.4, limit("contato") * 0.6
        contact = None
        follows = main is not None and start - main.fim <= 0.25 * fps and abs(value) < 0.75 * main_value
        if stretch:
            role = "esticao" if now >= flying else ("rebote" if follows else "acento")
        else:
            change = left - came
            stands = ground is not None and float(cloud[peak][:, 2].min()) <= ground + 0.05 * shape.size      # no chão, agachar já é amassar
            along_out = float(left @ pure[peak] @ left) if vout > 1e-9 else 0.0
            along_hit = float(change @ pure[peak] @ change)
            if vin >= moved and vin > 0.35 * vout and (along_hit < 0 or stands):
                role = "impacto"
            elif vout >= moved and (along_out < 0 or stands):
                role = "preparacao"
            else:
                role = ("assentamento" if main.tipo == SQUASH else "rebote") if follows else "acento"
            if role == "impacto" and cloud is not None:
                push = axis if change @ axis > 0 else -axis
                foot = int(np.argmin((cloud[peak] - shape.center[peak]) @ push))
                contact = _contact_row(cloud[:, foot], start - near, end + near)
        along = float(axis @ shape.strain[peak] @ axis)
        across = (float(shape.volume[peak]) - along) / (shape.dims - 1)
        event = Event(role, STRETCH if stretch else SQUASH, start, peak, end, round(float(np.exp(along)), 3), round(float(np.exp(across)), 3),
                      [round(float(x), 3) for x in axis], round(float(np.exp(shape.volume[peak])), 3), contact)
        events.append(event)
        if role in ("impacto", "preparacao", "acento", "esticao"):
            main, main_value = event, abs(value)

        # Numa peça plana a profundidade não aparece: a área pode mudar até a metade do que mudou no eixo
        hidden = np.clip(shape.volume[peak], *sorted((0.0, along / 2))) if shape.dims == 2 else 0.0
        if abs(shape.volume[peak] - hidden) > limit("volume"):
            alert("volume", start, end, event.volume, f"{'A area' if shape.dims == 2 else 'O volume'} vai a {event.volume:.2f} do original no pico, com {event.quanto:.2f} no eixo",
                  "engordar de lado o que perdeu no eixo (ou afinar o que ganhou)")
        if role == "esticao" and now >= limit("contato"):
            tilt = float(np.degrees(np.arccos(np.clip(abs(axis @ here) / now, 0, 1))))
            if tilt > limit("eixo"):
                alert("eixo_torto", start, end, tilt, f"Estica {tilt:.0f} graus fora da direcao do movimento", "girar o eixo para a direcao da velocidade")
        if contact is not None:
            if (peak - contact) / fps > limit("atraso"):
                alert("amassa_tarde", contact, peak, (peak - contact) / fps, f"Toca no quadro {contact} e so chega ao pico no {peak}",
                      "adiantar o pico para 1 ou 2 quadros depois do toque")
            if (contact - peak) / fps > limit("adianto"):
                alert("amassa_cedo", peak, contact, (contact - peak) / fps, f"Amassa no quadro {peak}, antes de tocar no {contact}", "atrasar o amasso para o toque")

    # O que falta: batidas e voos sem deformação nenhuma por perto
    missing = []
    for change in _changes(speed, fps):
        row = change["quadro"]
        if change["tipo"] != "saida" and not any(e.tipo == SQUASH and e.inicio - near <= row <= e.fim + near for e in events):
            missing.append({"tipo": "impacto_seco", "quadro": row, "valor": round(change["forca"], 2), "texto": "Bate ou para de repente e a forma nao cede"})
        if change["tipo"] == "saida" and not any(e.tipo == SQUASH and e.inicio <= row <= e.fim + near for e in events):
            missing.append({"tipo": "saida_sem_preparo", "quadro": row, "valor": round(change["forca"], 2), "texto": "Dispara sem amassar antes"})
    fast = norm >= limit("voo")
    i = 0
    while i < len(fast):
        if not fast[i]:
            i += 1
            continue
        j = i
        while j + 1 < len(fast) and fast[j + 1]:
            j += 1
        if not any(e.tipo == STRETCH and e.inicio <= j + 1 and e.fim >= i for e in events):
            missing.append({"tipo": "voo_duro", "quadro": i, "valor": round(float(norm[i:j + 1].max()), 2), "texto": "Passa rapido sem esticar"})
        i = j + 1

    clear = shape.clarity >= limit("clareza")
    deformed = (amount > limit("minimo")) & clear
    if n and deformed[-1] and not deformed[0]:
        alert("nao_volta", events[-1].inicio if events else n - 1, n - 1, amount[-1], "Termina deformado", "voltar ao repouso antes do fim")
    swings, last = 0, None
    for event in events:
        close = last is not None and event.inicio - last.fim <= 0.1 * fps and event.tipo != last.tipo
        swings = swings + 1 if close and event.papel in ("rebote", "assentamento", "acento") else 0
        if swings == limit("oscilacoes") + 1:
            alert("borracha", event.inicio, event.fim, swings, "Oscila vezes demais depois da batida", "deixar um rebote e assentar")
        last = event
    share = float(deformed.mean()) if n else 0.0
    if share > limit("sempre") and len(events) > 2:
        alert("borracha", 0, n - 1, share, f"Deformado em {share:.0%} do tempo", "deixar pausas com a forma em repouso")
    bent = int(((shape.bend > limit("minimo")) & ~clear).sum())
    return {
        "quadros": n, "fps": fps, "tamanho": round(shape.size, 5), "plana": shape.dims == 2, "repouso": shape.rest,
        "tem_squash_stretch": bool(events), "eventos": [asdict(e) for e in events], "alertas": sorted(alerts, key=lambda a: a["quadro"]),
        "falta": sorted(missing, key=lambda a: a["quadro"]), "deformado": round(share, 3),
        "maior_esticao": max((e.quanto for e in events if e.tipo == STRETCH), default=1.0),
        "maior_amasso": min((e.quanto for e in events if e.tipo == SQUASH), default=1.0),
        "dobra": round(float(shape.bend.max()), 3) if n else 0.0,
        "quadros_de_dobra": bent,
        "nota": f"Em {bent} quadros a forma dobra ou muda de pose mais do que estica: ali nada foi marcado. Meca parte por parte" if bent else "",
    }


def is_squash_run(scale: Any, row_before: bool, row_after: bool, fps: float) -> bool:
    """Um trecho de escala de osso é squash & stretch, e não defeito: tem a forma de um, é curto e volta ao repouso.

    A forma: um eixo deforma e os outros compensam, os dois por igual ou, em peça plana, um só. O desvio aceito é um
    quarto da deformação, porque a escala interpolada entre duas chaves certas não guarda o volume no meio do caminho.
    """
    logs = np.log(np.maximum(np.abs(np.asarray(scale, float)), 1e-6))
    if not (row_before and row_after and len(logs) <= max(3, round(0.6 * fps)) and np.abs(logs).max() > limit("minimo")):
        return False
    main, rows = np.abs(logs).argmax(axis=1), np.arange(len(logs))
    amount, one, two = (logs[rows, (main + k) % 3] for k in range(3))
    solid = np.maximum(np.abs(one + amount / 2), np.abs(two + amount / 2))
    flat = np.minimum(np.maximum(np.abs(one + amount), np.abs(two)), np.maximum(np.abs(two + amount), np.abs(one)))
    off = np.minimum(solid, flat)
    return bool((off <= np.maximum(0.05, np.abs(amount) / 4)).all())


# ---------------------------------------------------------------- criar

@dataclass
class Style:
    """Quanto e em quanto tempo. Os valores de saída são os medidos no vídeo de referência."""
    forca: float = 1.0           # multiplica toda a deformação
    estica_max: float = 1.39
    amassa_min: float = 0.45     # com o lado a 1,49, a mesma proporção do coração: 0,41 de altura por 1,35 de largura
    ganho: float = 0.065         # ln por tamanho/s: a 7 tamanhos/s estica 1,31x por 0,87: proporção 1,5, e o cabelo na queda chega a 1,64
    parado: float = 1.0          # abaixo disto não estica
    rebote: float = 0.23
    inclina: float = 0.8         # rente ao chão, quanto o topo se inclina com a base plantada
    preparo_s: float = 0.083
    segura_s: float = 0.050
    ataque_s: float = 0.033
    solta_s: float = 0.050
    salto_s: float = 0.050
    assenta_s: float = 0.033

    def __post_init__(self) -> None:
        for item in fields(self):
            value = getattr(self, item.name)
            if not isinstance(value, (int, float)) or isinstance(value, bool) or not np.isfinite(value) or value < 0:
                raise ValueError(f"Estilo: {item.name} precisa ser um numero a partir de 0")
        if self.estica_max < 1 or not 0.05 <= self.amassa_min <= 1:
            raise ValueError("Estilo: estica_max comeca em 1, e amassa_min vai de 0.05 a 1")
        if self.forca > 3 or self.rebote > 1 or self.inclina > 2:
            raise ValueError("Estilo: forca vai ate 3, rebote ate 1 e inclina ate 2")

    @classmethod
    def from_dict(cls, data: dict[str, Any]) -> "Style":
        known = {item.name for item in fields(cls)}
        strange = sorted(set(data) - known)
        if strange:
            raise ValueError(f"Estilo: nao conheco {', '.join(strange)}. Ha: {', '.join(sorted(known))}")
        return cls(**data)

    def frames(self, seconds: float, fps: float) -> int:
        return max(1, int(round(seconds * fps)))


def _saturate(value: Any, top: float) -> Any:
    return top * np.tanh(np.asarray(value) / top) if top > 1e-9 else np.zeros_like(np.asarray(value, float))


def plan(path: Any, fps: float, size: float, style: Style | None = None, accents: list[int] | None = None) -> list[Beat]:
    """Batidas que o movimento pede, prontas para editar. `accents`: quadros de destaque sem deslocamento."""
    style = style or Style()
    top = -np.log(style.amassa_min)
    beats = [
        Beat(change["tipo"], change["quadro"], tuple(change["eixo"]), round(float(np.exp(-_saturate(change["forca"] * style.ganho, top))), 3), round(change["forca"], 2))
        for change in find_changes(path, fps, size)
    ]
    n = len(np.asarray(path))
    for row in accents or ():
        if not 0 <= row < n:
            raise ValueError(f"Destaque no quadro {row} fora da gravacao, que tem {n} quadros")
        beats.append(Beat("acento", row, (0.0, 0.0, 1.0), style.amassa_min))
    return sorted(beats, key=lambda beat: beat.quadro)


def _curve(keys: list[tuple[int, float]], n: int) -> np.ndarray:
    """Passa suave por (quadro, valor); fora das chaves vale zero."""
    out = np.zeros(n)
    for (a, va), (b, vb) in zip(keys, keys[1:]):
        for row in range(max(a, 0), min(b, n - 1) + 1):
            t = (row - a) / (b - a) if b > a else 1.0
            out[row] = va + (vb - va) * t * t * (3 - 2 * t)
    return out


def _envelope(beat: Beat, style: Style, fps: float, n: int, free: int) -> np.ndarray:
    """Quanto do amasso vale em cada quadro: 1 = todo, negativo = rebote. `free` = primeiro quadro livre para preparar."""
    f = lambda seconds: style.frames(seconds, fps)          # noqa: E731
    row, back = beat.quadro, -style.rebote
    if beat.tipo in ("contato", "chegada"):
        a = row + f(style.ataque_s)
        b = a + f(style.ataque_s)
        keys = [(row, 0.0), (a, 1.0), (b, 1.0)]
    else:
        hold, ramp = f(style.segura_s), f(style.preparo_s)
        room = row - free
        if beat.tipo == "saida" and room < 2:               # sem pausa antes, não há como preparar
            return np.zeros(n)
        if room < hold + ramp:
            hold = max(1, room * hold // (hold + ramp))
            ramp = max(1, room - hold)
        a, b = row - hold, row
        keys = [(a - ramp, 0.0), (a, 1.0), (b, 1.0)]
        if beat.tipo == "saida":                            # quem continua daqui é o esticão do voo
            return _curve([*keys, (b + f(style.assenta_s), 0.0)], n)
    c = b + f(style.solta_s)
    d = c + f(style.salto_s)
    return _curve([*keys, (c, back), (d, back), (d + f(style.assenta_s), 0.0)], n)


def find_floor(points: Any, size: float) -> float | None:
    """Altura do chão: a mais baixa do movimento, se a peça descansa ou bate nela. Sem isso, não há chão."""
    low = np.asarray(points, float)[:, :, 2].min(axis=1)
    level = float(low.min())
    down = low <= level + 0.02 * size
    if (down[1:-1] & down[:-2] & down[2:]).any():
        return level
    turn = np.diff(low)                                       # quica: desce e sobe de um quadro para o outro, sem arredondar
    for i in np.flatnonzero(down[1:-1]) + 1:
        if turn[i - 1] < -0.03 * size and turn[i] > 0.03 * size:
            return level
    return None


def _exp(tensor: np.ndarray) -> np.ndarray:
    values, axes = np.linalg.eigh(tensor)
    return np.einsum("nik,nk,njk->nij", axes, np.exp(values), axes)


@dataclass
class Deform:
    """Para cada quadro, ponto novo = matriz @ ponto + desloca, em coordenadas do mundo."""
    matriz: np.ndarray           # (n, 3, 3)
    desloca: np.ndarray          # (n, 3)
    batidas: list[Beat] = field(default_factory=list)

    def apply(self, points: Any) -> np.ndarray:
        return np.einsum("nij,nmj->nmi", self.matriz, np.asarray(points, float)) + self.desloca[:, None]


def build(points: Any, fps: float, style: Style | None = None, beats: list[Beat] | None = None, accents: list[int] | None = None,
          loop: bool = False, floor: float | None | bool = True) -> Deform:
    """Cria a deformação para o movimento destes pontos. `loop`: o último quadro emenda no primeiro.

    `floor`: altura do chão; True procura sozinho, False ou None diz que não há.
    """
    style = style or Style()
    cloud = np.asarray(points, float)
    base = measure(cloud, fps)
    n = len(cloud)
    if loop:
        if n < 4:
            raise ValueError("Um ciclo precisa de pelo menos 4 quadros")
        jump = cloud[-1] - cloud[0]
        same = float(np.abs(jump - jump.mean(axis=0)).max()) < 0.02 * base.size
        if not same:
            raise ValueError("O ultimo quadro nao tem a mesma forma do primeiro: este movimento nao fecha o ciclo")
        drift = jump.mean(axis=0)                            # quem anda também fecha o ciclo: a volta seguinte começa mais adiante
        lap = np.concatenate([cloud[:-1] - drift, cloud[:-1], cloud[:-1] + drift, cloud[-1:] + drift])
        length = n - 1
        if beats is None:
            middle = [b for b in plan(lap.mean(axis=1), fps, base.size, style) if length <= b.quadro < 2 * length]
            beats = [replace(b, quadro=b.quadro - length) for b in middle] + [
                Beat("acento", row, (0.0, 0.0, 1.0), style.amassa_min) for row in accents or ()]
        spread = [replace(b, quadro=b.quadro + k * length) for k in range(3) for b in beats]
        whole = build(lap, fps, style, spread, floor=floor)
        cut = slice(length, length + n)
        return Deform(whole.matriz[cut], whole.desloca[cut], sorted(beats, key=lambda beat: beat.quadro))

    center, size = base.center, base.size
    ground = find_floor(cloud, size) if floor is True else (None if floor is False else floor)
    low = cloud[:, :, 2].min(axis=1)
    if beats is None:
        beats = plan(center, fps, size, style, accents)
        for beat in beats:
            if ground is None or low[beat.quadro] > ground + 0.05 * size:
                continue
            if beat.eixo[2] > 0.5:                            # quem bate no chão ou salta dele amassa contra o chão
                beat.eixo = (0.0, 0.0, 1.0)
            elif abs(beat.eixo[2]) < 0.3:                     # quem corre rente a ele se recolhe para trás na saída e se embola para a frente na parada
                side = np.array(beat.eixo[:2]) / np.linalg.norm(beat.eixo[:2])
                depth = -np.log(beat.amassa)
                beat.eixo, beat.amassa = (0.0, 0.0, 1.0), round(float(np.exp(-CROUCH * depth)), 3)
                beat.inclina = tuple(round(float(x), 3) for x in -style.inclina * depth * side)
    beats = sorted(beats, key=lambda beat: beat.quadro)

    # Esticão do voo: segue a velocidade, sem misturar o antes e o depois de uma batida
    speed = _steps(center, fps, size)
    hits = {beat.quadro for beat in beats if beat.tipo != "acento"}
    flow = np.zeros((n, 3))
    for i in range(n):
        near = [speed[k] for k in (i - 1, i) if 0 <= k < n - 1 and not (k == i and i in hits)]
        flow[i] = np.mean(near, axis=0) if near else 0.0
    pace = np.linalg.norm(flow, axis=1)
    longest = np.log(style.estica_max)
    along = _saturate(np.maximum(pace - style.parado, 0) * style.ganho, longest) * style.forca
    gate = np.ones(n)
    waves, first_free = [], 0
    for beat in beats:
        wave = _envelope(beat, style, fps, n, first_free)
        waves.append(wave)
        if beat.tipo in ("contato", "chegada"):
            down = style.frames(style.ataque_s, fps) * 2
            first_free = beat.quadro + down + style.frames(style.solta_s, fps)
            if beat.tipo == "contato":                       # no toque o esticão some; volta enquanto a forma solta
                for i in range(beat.quadro, min(n, first_free)):
                    gate[i] = min(gate[i], max(0.0, (i - beat.quadro - down) / max(1, first_free - beat.quadro - down)))
        else:
            first_free = beat.quadro + 1
    along = along * gate

    def tensor(axis: np.ndarray, amount: np.ndarray) -> np.ndarray:
        """+amount no eixo e metade do contrário em cada um dos outros dois lados: o volume não muda.

        A peça plana é a vista de um corpo sólido: engorda metade no desenho e metade na profundidade, que não aparece. Manter a
        área faria um chapéu amassado de lado virar um poste; no vídeo o coração vai a 0,41 de altura e só 1,35 de largura.
        """
        flat = np.einsum("nij,nj->ni", base.plane, axis)
        length = np.linalg.norm(flat, axis=1)
        unit = flat / np.maximum(length, 1e-9)[:, None]
        amount = np.where(length > 0.2, amount * length, 0.0)
        line = np.einsum("ni,nj->nij", unit, unit)
        return amount[:, None, None] * (1.5 * line - 0.5 * base.plane)

    way = flow / np.maximum(pace, 1e-9)[:, None]
    flight = _exp(tensor(way, along))
    push = np.zeros((n, 3, 3))
    pull, weight, lean = np.zeros((n, 3)), np.zeros(n), np.zeros((n, 2))
    planes = []
    for beat, wave in zip(beats, waves):
        axis = np.array(beat.eixo)
        amount = np.log(beat.amassa) * style.forca * wave
        push += tensor(np.tile(axis, (n, 1)), amount)
        depth = np.einsum("nmi,i->nm", cloud - center[:, None], axis).min(axis=1)
        lean += (style.forca * wave)[:, None] * np.array(beat.inclina)
        share = np.abs(amount)
        pull += share[:, None] * depth[:, None] * axis
        weight += share
        if beat.tipo in ("contato", "saida"):
            planes.append((axis, float((cloud[beat.quadro] @ axis).min()), beat.quadro))
    pivot = center + pull / np.maximum(weight, 1e-12)[:, None]

    press = _exp(push)
    matrix = press @ flight
    offset = np.einsum("nij,nj->ni", press, center - np.einsum("nij,nj->ni", flight, center)) + pivot - np.einsum("nij,nj->ni", press, pivot)
    skew = np.tile(np.eye(3), (n, 1, 1))                      # o topo vai para o lado e a base fica
    skew[:, :2, 2] = lean
    matrix, offset = skew @ matrix, np.einsum("nij,nj->ni", skew, offset)
    offset[:, :2] -= lean * low[:, None]                      # a partir da base da peça, que pode já ter saído do chão
    result = Deform(matrix, offset, beats)

    # A forma não atravessa a superfície em que bate ou de onde sai, nem o chão
    moved = result.apply(cloud)
    reach = int(round(0.2 * fps))
    for axis, floor, row in planes:
        a, b = max(0, row - reach), min(n, row + reach + 1)
        allowed = np.minimum(floor, (cloud[a:b] @ axis).min(axis=1))
        sunk = np.maximum(allowed - (moved[a:b] @ axis).min(axis=1), 0.0)
        result.desloca[a:b] += sunk[:, None] * axis
        moved[a:b] += sunk[:, None, None] * axis
    if ground is not None:
        result.desloca[:, 2] += np.maximum(np.minimum(low, ground) - moved[:, :, 2].min(axis=1), 0.0)
    return result


# ---------------------------------------------------------------- arquivo

_GODOT = np.array([[1.0, 0, 0], [0, 0, 1.0], [0, -1.0, 0]])


def split(matrix: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """matriz = fora @ diag(escala) @ dentro, com rotações próprias e eixos que não pulam de um quadro para o outro."""
    u, s, vt = np.linalg.svd(matrix)
    outer, scale, inner = np.empty_like(u), np.empty_like(s), np.empty_like(vt)
    last = np.eye(3)
    orders = [(0, 1, 2), (0, 2, 1), (1, 0, 2), (1, 2, 0), (2, 0, 1), (2, 1, 0)]
    for i in range(len(matrix)):
        if s[i, 0] - s[i, 2] < 1e-6:                         # sem deformação qualquer eixo serve: fica o anterior
            turn = u[i] @ vt[i]
            outer[i], scale[i], inner[i] = turn @ last, s[i], last.T
            continue
        best = max(orders, key=lambda order: np.abs(np.einsum("ik,ik->k", vt[i].T[:, list(order)], last)).sum())
        v, w, size = vt[i].T[:, list(best)], u[i][:, list(best)], s[i][list(best)]
        flip = np.where(np.einsum("ik,ik->k", v, last) < 0, -1.0, 1.0)
        if np.linalg.det(v * flip) < 0:
            flip[np.argmin(np.abs(np.einsum("ik,ik->k", v, last)))] *= -1
        v, w = v * flip, w * flip
        outer[i], scale[i], inner[i], last = w, size, v.T, v
    return outer, scale, inner


def to_dict(deform: Deform, fps: float, first: int, style: Style, name: str = "", loop: bool = False) -> dict[str, Any]:
    """Arquivo para o jogo ou outro motor, já nos eixos do Blender e do Godot. `batidas` pode ser editado e devolvido ao criar."""
    def rows(matrix: np.ndarray, offset: np.ndarray) -> list[list[float]]:
        return [[round(float(x), 6) for x in np.hstack([m, o[:, None]]).ravel()] for m, o in zip(matrix, offset)]

    outer, scale, _ = split(deform.matriz)
    return {
        "formato": FORMAT, "versao": FORMAT_VERSION, "alvo": name, "fps": fps, "primeiro_quadro": first, "ciclo": loop, "estilo": asdict(style),
        "batidas": [{**asdict(beat), "quadro": beat.quadro + first, "eixo": [round(x, 5) for x in beat.eixo], "inclina": list(beat.inclina)} for beat in deform.batidas],
        "leia": "cada linha e uma matriz 3x4 por linhas, no mundo: ponto novo = matriz @ (x, y, z, 1)",
        "blender": rows(deform.matriz, deform.desloca),
        "godot": rows(_GODOT @ deform.matriz @ _GODOT.T, deform.desloca @ _GODOT.T),
        "escala": [[round(float(x), 4) for x in row] for row in scale],
    }


def beats_from_dict(data: dict[str, Any], first: int) -> tuple[list[Beat], Style, bool]:
    """Lê de volta as batidas e o estilo de um arquivo gravado (ou escrito à mão)."""
    if data.get("formato", FORMAT) != FORMAT:
        raise ValueError(f"O arquivo e '{data.get('formato')}', nao '{FORMAT}'")
    if int(data.get("versao", FORMAT_VERSION)) > FORMAT_VERSION:
        raise ValueError(f"Arquivo da versao {data['versao']}; esta ferramenta le ate a {FORMAT_VERSION}")
    rows = data.get("batidas")
    if not isinstance(rows, list):
        raise ValueError("Falta a lista 'batidas'")
    beats = []
    for row in rows:
        try:
            beats.append(Beat(row["tipo"], int(row["quadro"]) - first, tuple(row["eixo"]), float(row["amassa"]), float(row.get("forca", 0.0)),
                              tuple(row.get("inclina", (0.0, 0.0)))))
        except (KeyError, TypeError) as exc:
            raise ValueError(f"Batida incompleta ({exc}): preciso de tipo, quadro, eixo e amassa") from exc
    return beats, Style.from_dict(data.get("estilo", {})), bool(data.get("ciclo", False))
