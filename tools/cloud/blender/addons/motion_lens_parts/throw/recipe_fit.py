"""Tira a receita de gravações do jogo: poucas chaves, números redondos e o erro medido contra cada quadro.

A gravação mostra o resultado de tudo somado. Aqui cada curva é separada na ordem em que dá para vê-la sozinha: a
distância da câmera, a rota, as rotações (que só saem juntas), o tamanho, o esticão e a curvatura.
"""
from __future__ import annotations

import copy
import math
from typing import Any, Callable, Iterable

import numpy as np

from .camera import Y_TO_Z
from .mathx import angle_between_quats, norm, quat_conj, quat_log, quat_mul, split_card
from .recipe import CURVES, PROGRESS, RECIPE_FORMAT, RECIPE_VERSION, Flight, Recipe, Start, check, curve_at, melt, reach
from .track import MotionTrack


# Quanto a receita pode se afastar da gravação antes de ganhar mais uma chave
TOLERANCE = {"px": 1.5, "m": 0.01, "deg": 1.0, "shape": 0.01, "bend": 0.008}
EARLY, EARLY_WEIGHT = 0.15, 2.0    # no começo do voo (50 ms) a rota ainda é comparada com a mão: ali o erro vale o dobro
MOST_INNER_KEYS = 6
LEAST_GAP = 0.04               # fração do voo entre duas chaves
ENOUGH_INSTANTS = 18           # instantes do voo em que a gravação mostra a forma entre os quadros: 60 FPS dá 20
FORCE_SPAN = 0.3               # quanto a força precisa variar em um slot para se saber a curva `forte`

# O que poucas gravações não mostram: as regras do Giro, lidas em throws.gd (_swing e _slam) e card.gd (squash)
GIRO_RULES: dict[str, Any] = {
    "voo_s": 0.52 / 1.5,
    "lado": {"gesto_minimo": 0.12, "por_slot": [-1, 1, 1]},
    "voltas": [[0.0, 1], [0.55, 2]],
    # O jogo divide o espaço por 1,25 e usa isso como largura da volta; aqui ele conta para o pico dela, que muda com a forma
    "borda": {"limite_px": 430.0, "folga": [1.183, 1.242, 1.159], "minimo_px": 42.0, "trava": False},
    "ritmo_cheio_px_s": 5000.0,
    "inicio": {"velocidade": 1.0, "giro": 1.0, "inclinacao": 0.3, "esticao": 0.3, "curvatura": 0.3},
    "pouso": {
        "altura_m": 1.0, "queda_s": 0.055 / 1.3, "assenta_s": 0.30 / 1.3,
        "achata_x": [[0.0, 0.40, 0.0, -1.880632], [1.0, 0.0, 0.0, 0.0]],       # o TRANS_BACK do Godot é uma cúbica só
        "achata_y": [[0.0, 0.28, 0.0, -1.3164424], [1.0, 0.0, 0.0, 0.0]],
    },
}


# ---------------------------------------------------------------------- medir

def distance(recipe: Recipe, track: MotionTrack, start: Start | None = None) -> dict[str, float]:
    """Distância entre a receita e uma gravação, nos instantes gravados, do primeiro quadro do voo ao último.

    A queda e o assentamento vêm à parte. O jogo só passa de uma fase para outra no quadro seguinte, e esse atraso
    (`fall_delay_s`, `contact_delay_s`) é arredondamento dele, não erro da receita: há a medida com ele e sem ele.
    """
    flight = Flight(recipe, int(track.meta["slot"]), start or Start.from_track(track))
    t = track.t - track.release_time
    landed = norm(track.pos - flight.end_pos) < 1e-4
    fly = np.nonzero((t > 1e-9) & (t < flight.flight_s))[0]
    fall = np.nonzero((t >= flight.flight_s) & ~landed)[0]
    settle = np.nonzero((t >= flight.flight_s) & landed)[0]

    def gap(rows: np.ndarray, delay: float = 0.0) -> dict[str, np.ndarray]:
        pose = flight.at(t[rows] - delay)
        _rot, size, stretch = split_card(pose.base)
        real = split_card(track.base[rows])[2]
        corpo = 1.0 if track.corpo is None else track.corpo[rows]
        return {
            "px": norm(flight.camera.project(pose.pos)[0] - np.asarray(track.px)[rows]),
            "m": norm(pose.pos - track.pos[rows]),
            "deg": angle_between_quats(pose.quat, track.quats[rows]),
            "size": np.abs(size / track.size[rows] - 1.0),
            "shape": np.maximum(np.abs(stretch - real).max(axis=(1, 2)), np.abs(pose.corpo - corpo).max(axis=1)),
            "bend": np.abs(pose.bend - (0.0 if track.bend is None else track.bend[rows])),
        }

    flown, out = gap(fly), {}
    for key, value in flown.items():
        out[f"{key}_max"], out[f"{key}_mean"] = float(value.max()), float(value.mean())
    out["worst_frame"] = int(np.argmax(flown["px"])) + 1
    if len(fall):
        out["fall_delay_s"] = float(t[fall[0]]) - flight.flight_s
        out["fall_px_max"] = float(gap(fall)["px"].max())
        out["fall_px_max_without_delay"] = float(gap(fall, out["fall_delay_s"])["px"].max())
    if len(settle):
        out["contact_delay_s"] = float(t[settle[0]]) - flight.flight_s - flight.fall_s
        out["settle_shape_max"] = float(gap(settle)["shape"].max())
        out["settle_shape_max_without_delay"] = float(gap(settle, out["contact_delay_s"])["shape"].max())
    return out


class _Take:
    """Uma gravação vista pela receita: os quadros do voo, em fração dele, e o início que o jogo usou."""

    def __init__(self, recipe: Recipe, track: MotionTrack) -> None:
        self.start, self.slot = Start.from_track(track), int(track.meta["slot"])
        self.flight = Flight(recipe, self.slot, self.start)
        t = track.t - track.release_time
        on = (t > 1e-9) & (t < self.flight.flight_s)
        self.u = t[on] / self.flight.flight_s
        self.px, self.depth, self.quats = np.asarray(track.px)[on], track.depth[on], track.quats[on]
        self.seen = track.size[on] / self.depth
        # No esticão da rota, o lado que afina é o menor autovalor: 1 / raiz(esticão)
        self.long = np.linalg.eigvalsh(split_card(track.base[on])[2])[:, 0] ** -2.0
        self.bend = np.zeros(int(on.sum())) if track.bend is None else track.bend[on]


# ---------------------------------------------------------------------- uma curva

def _with_ends(name: str, inner: Iterable[Any] = ()) -> list[list[float]]:
    """Chaves do meio [u, valor, inclinação] com as duas pontas que toda curva tem."""
    end = 1.0 if name in PROGRESS else 0.0
    return [[0.0, 0.0, 0.0, 0.0], *([float(u), float(v), float(s), float(s)] for u, v, s in inner), [1.0, end, 0.0, 0.0]]


def _short(keys: list, places: int) -> list[list[float]]:
    """Valor com `places` casas e inclinação com uma a menos. O + 0.0 apaga o -0.0."""
    return [[round(u, 2), round(v, places) + 0.0, round(a, places - 1) + 0.0, round(b, places - 1) + 0.0] for u, v, a, b in keys]


def _hermite_columns(times: np.ndarray, u: np.ndarray) -> np.ndarray:
    """Matriz que leva [valor, inclinação] de cada chave ao valor da curva em `u`."""
    n, rows = len(times), np.arange(len(u))
    i = np.clip(np.searchsorted(times, u, side="right") - 1, 0, n - 2)
    h = times[i + 1] - times[i]
    x = (u - times[i]) / h
    y = 1.0 - x
    out = np.zeros((len(u), 2 * n))
    out[rows, 2 * i], out[rows, 2 * i + 1] = (1.0 + 2.0 * x) * y * y, h * x * y * y
    out[rows, 2 * i + 2], out[rows, 2 * i + 3] = x * x * (3.0 - 2.0 * x), -h * x * x * y
    return out


def _instants(u) -> int:
    """Quantos instantes diferentes do voo as gravações mostram."""
    return len(np.unique(np.round(np.asarray(u) / LEAST_GAP * 2.0)))


class _CurveFit:
    """Uma curva atrás dos quadros de várias gravações: `value` pesado por `weight`, misturado pela força de cada uma."""

    def __init__(self, name: str, u, value, weight, force) -> None:
        self.name, self.u, self.value, self.weight, self.force = name, u, value, weight, force
        # Cada chave são dois números: com menos de três instantes por chave, a curva inventaria a forma entre os quadros
        self.most = min(MOST_INNER_KEYS, max(1, _instants(u) // 3))

    def solve(self, times: tuple[float, ...], flat: tuple[bool, ...], split: bool) -> tuple[float, list, list]:
        """Melhores valores e inclinações para estes tempos. `flat`: chaves sem inclinação. Devolve o maior erro e as curvas."""
        columns = _hermite_columns(np.array([0.0, *times, 1.0]), self.u)
        goal = (self.value - (columns[:, -2] if self.name in PROGRESS else 0.0)) * self.weight
        free = np.array([on for f in flat for on in (True, not f)], dtype=bool)
        a = columns[:, 2:-2][:, free] * self.weight[:, None]
        a = np.concatenate((a * (1.0 - self.force)[:, None], a * self.force[:, None]), axis=1) if split else a
        worst, best = float(np.abs(goal).max()), np.zeros(a.shape[1])
        if a.shape[1]:
            trust, worst = np.ones(len(goal)), math.inf
            for _ in range(8):
                # Mínimos quadrados repesados pelo próprio erro: em poucas voltas, o maior erro é quase o menor possível
                x = np.linalg.lstsq(a * trust[:, None], goal * trust, rcond=None)[0]
                error = np.abs(a @ x - goal)
                if error.max() < worst:
                    worst, best = float(error.max()), x
                trust = trust * np.sqrt(error / max(float(error.max()), 1e-12) + 1e-3)

        def curve(part: np.ndarray) -> list[list[float]]:
            full = np.zeros(2 * len(times))
            full[free] = part
            return _with_ends(self.name, ((u, *pair) for u, pair in zip(times, full.reshape(-1, 2))))

        half = len(best) // 2
        return worst, curve(best[:half] if split else best), curve(best[half:] if split else best)

    def error(self, calm: list, strong: list) -> np.ndarray:
        got = curve_at(calm, self.u)
        return np.abs(got + (curve_at(strong, self.u) - got) * self.force - self.value) * self.weight

    def nudge(self, times: tuple[float, ...], flat: tuple[bool, ...], split: bool) -> tuple[float, tuple[float, ...]]:
        """Empurra uma chave por vez, em centésimos do voo, enquanto o maior erro diminuir."""
        worst = self.solve(times, flat, split)[0]
        for step in (0.08, 0.04, 0.02, 0.01):
            moved = True
            while moved:
                moved = False
                for j in range(len(times)):
                    for d in (-step, step):
                        trial = tuple(round(v + (d if k == j else 0.0), 2) for k, v in enumerate(times))
                        if np.any(np.diff([0.0, *trial, 1.0]) < LEAST_GAP):
                            continue
                        error = self.solve(trial, flat, split)[0]
                        if error < worst - 1e-9:
                            worst, times, moved = error, trial, True
        return worst, times

    def fewest(self, tolerance: float, places: int) -> tuple[float, list, list]:
        """As curvas `calmo` e `forte` com menos chaves que passam a menos de `tolerance` de todos os quadros."""
        can_split = float(np.ptp(self.force)) > FORCE_SPAN
        best: tuple[float, tuple[float, ...], bool] = (self.solve((), (), False)[0], (), False)
        last: dict[bool, tuple[float, ...]] = {False: (), True: ()}
        # Do menor total de chaves para o maior. Duas curvas custam o dobro: só entram quando a força muda mesmo a forma
        for total in range(1, 2 * self.most + 1):
            for split, n in ((False, total), (True, total // 2)):
                if best[0] <= tolerance or n > self.most or (split and (total % 2 or not can_split)):
                    continue
                # Dois pontos de partida: chaves por igual, e as de antes com mais uma onde o erro é maior
                starts = [tuple(round(k / (n + 1), 2) for k in range(1, n + 1))]
                _worst, calm, strong = self.solve(last[split], (False,) * (n - 1), split)
                more = tuple(sorted((*last[split], round(float(self.u[np.argmax(self.error(calm, strong))]), 2))))
                if np.all(np.diff([0.0, *more, 1.0]) >= LEAST_GAP):
                    starts.append(more)
                worst, last[split] = min(self.nudge(start, (False,) * n, split) for start in starts)
                if worst < best[0]:
                    best = (worst, last[split], split)
        worst, times, split = best
        # Curva limpa: extremos sem inclinação e números curtos, enquanto o erro couber na tolerância
        flat, limit = (False,) * len(times), max(tolerance, worst)
        for j in range(len(times)):
            trial = flat[:j] + (True,) + flat[j + 1:]
            error, moved = self.nudge(times, trial, split)
            if error <= limit:
                flat, times = trial, moved
        _worst, calm, strong = self.solve(times, flat, split)
        for digits in range(places, places + 6):
            a, b = _short(calm, digits), _short(strong, digits)
            worst = float(self.error(a, b).max())
            if worst <= limit:
                break
        return worst, a, b


# ---------------------------------------------------------------------- as rotações, juntas

def _tune(residual: Callable[[np.ndarray], np.ndarray], x: np.ndarray, rounds: int = 40) -> np.ndarray:
    """Levenberg-Marquardt com derivada numérica: desce até a soma dos quadrados parar de cair."""
    r, damp = residual(x), 1e-3
    for _ in range(rounds):
        jac = np.stack([(residual(x + e) - r) / 1e-6 for e in np.eye(len(x)) * 1e-6], axis=-1)
        a, g, before = jac.T @ jac, jac.T @ r, r @ r
        while damp < 1e9:
            trial = x - np.linalg.solve(a + damp * np.diag(np.diag(a) + 1e-9), g)
            new = residual(trial)
            if new @ new < before:
                x, r, damp = trial, new, damp * 0.2
                break
            damp *= 5.0
        if r @ r > before * (1.0 - 1e-5):
            break
    return x


def _apart(rows: list[tuple]) -> list[tuple]:
    """Tempos em centésimos, com as chaves de cada curva a pelo menos um centésimo uma da outra e das pontas."""
    out = []
    for name in dict.fromkeys(row[0] for row in rows):
        keys = sorted(row[1:] for row in rows if row[0] == name)
        at = [int(round(100.0 * key[0])) for key in keys]
        for i in range(len(at)):
            at[i] = max(at[i], at[i - 1] + 1 if i else 1)
        for i in reversed(range(len(at))):
            at[i] = min(at[i], at[i + 1] - 1 if i + 1 < len(at) else 99)
        out += [(name, u / 100.0, *key[1:]) for u, key in zip(at, keys)]
    return out


class _TurnFit:
    """Giro, virada e inclinações de um grupo de gravações: elas só mostram a soma, então as quatro curvas saem juntas."""

    NAMES = ("giro", "virada", "inclina_x", "inclina_y")

    def __init__(self, recipe: Recipe, takes: list[_Take]) -> None:
        self.recipe, self.takes, self.slots = recipe, takes, sorted({k.slot for k in takes})

    def put(self, curves: dict[str, list]) -> None:
        for s in self.slots:
            self.recipe.data["slots"][s]["calmo"].update(copy.deepcopy(curves))

    def errors(self) -> np.ndarray:
        """Um vetor de rotação por quadro, em graus."""
        return np.degrees(np.concatenate([quat_log(quat_mul(quat_conj(k.quats), k.flight.rotation(k.u))) for k in self.takes]))

    def worst(self) -> float:
        return float(norm(self.errors()).max())

    def tuned(self, rows: list[tuple], free: np.ndarray) -> tuple[float, list[tuple]]:
        """`rows`: chaves do meio (curva, u, valor, inclinação). `free`: quais desses números podem mudar, (N, 3)."""
        given = np.array([row[1:] for row in rows])

        def place(x: np.ndarray) -> list[tuple]:
            full = given.copy()
            full[free] = x
            full[:, 0] = np.clip(full[:, 0], 0.01, 0.99)
            out = [(row[0], *map(float, values)) for row, values in zip(rows, full)]
            self.put({c: _with_ends(c, sorted(r[1:] for r in out if r[0] == c)) for c in self.NAMES})
            return out

        def residual(x: np.ndarray) -> np.ndarray:
            place(x)
            return self.errors().ravel()

        out = place(_tune(residual, given[free]))
        return self.worst(), out

    def fewest(self, tolerance: float) -> float:
        """Começa simples, põe uma chave por vez onde mais ajuda e depois limpa. Deixa as curvas na receita."""
        worst, rows = math.inf, []
        for a, b in ((20.0, 20.0), (20.0, -20.0), (-20.0, 20.0), (-20.0, -20.0)):
            if worst > tolerance:
                guess = [("virada", 0.10, 0.0, 0.0), ("virada", 0.50, 1.0, 0.0), ("inclina_x", 0.5, a, 0.0), ("inclina_y", 0.5, b, 0.0)]
                worst, rows = min((worst, rows), self.tuned(guess, np.ones((4, 3), dtype=bool)), key=lambda item: item[0])
        while worst > tolerance and len(rows) < 2 * MOST_INNER_KEYS:
            grown = []
            for c in self.NAMES:
                keys = _with_ends(c, sorted(r[1:] for r in rows if r[0] == c))
                gap = max(range(len(keys) - 1), key=lambda i: keys[i + 1][0] - keys[i][0])
                u = 0.5 * (keys[gap][0] + keys[gap + 1][0])
                low, here, high = curve_at(keys, np.array([u - 1e-4, u, u + 1e-4]))
                grown.append(self.tuned([*rows, (c, u, float(here), float(high - low) / 2e-4)], np.ones((len(rows) + 1, 3), dtype=bool)))
            error, longer = min(grown, key=lambda item: item[0])
            if error > 0.9 * worst:
                break                                      # mais chaves não resolvem: a gravação não segue esta receita
            worst, rows = error, longer

        # Curva limpa: extremos sem inclinação, tempos em centésimos e números curtos, enquanto o erro couber na tolerância
        free, limit = np.ones((len(rows), 3), dtype=bool), max(tolerance, worst)
        for j in range(len(rows)):
            trial = free.copy()
            trial[j, 2] = False
            error, moved = self.tuned([(c, u, v, 0.0 if k == j else s) for k, (c, u, v, s) in enumerate(rows)], trial)
            if error <= limit:
                free, rows = trial, moved
        free[:, 0] = False
        worst, rows = self.tuned(_apart(rows), free)
        limit = max(limit, worst)
        exact = {c: _with_ends(c, sorted(r[1:] for r in rows if r[0] == c)) for c in self.NAMES}
        for digits in range(6):
            self.put({c: _short(exact[c], digits + (2 if c in PROGRESS else 0)) for c in self.NAMES})
            if self.worst() <= limit:
                break
        return self.worst()


# ---------------------------------------------------------------------- a receita inteira

def _scene(tracks: list[MotionTrack], count: int) -> dict[str, Any]:
    """Câmera, carta e slots das gravações, nos eixos do Godot: Y para cima."""
    first, back = tracks[0], Y_TO_Z.T
    camera = first.camera.at_sample(-1)

    def nine(m: np.ndarray, places: int) -> list[float]:
        return [round(float(v), places) + 0.0 for v in (back @ m).T.ravel()]

    slots = []
    for s in range(count):
        track = next(tr for tr in tracks if int(tr.meta["slot"]) == s)
        slots.append({"pos": [round(float(v), 6) + 0.0 for v in back @ track.goal_pos], "base": nine(track.goal_base, 6)})
    game = first.meta.get("tela_gravada")                 # a leitura leva os pixels para a tela de referência; o jogo segue nos dele
    return {
        "eixo_vertical": "Y",
        "tela": [int(v) for v in camera.screen],
        **({"tela_do_jogo": list(game)} if game else {}),
        "camera": {**camera.to_dict(), "pos": [float(v) for v in back @ camera.origin], "base": nine(camera.basis, 15)},
        "carta": {"largura": first.size_m[0], "altura": first.size_m[1]},
        "slots": slots,
    }


def _check_flight_time(recipe: Recipe, takes: list[_Take], tracks: list[MotionTrack]) -> None:
    """Sem a duração certa do voo nenhuma curva encaixa, e a procura pelas chaves levaria minutos para dar uma receita errada."""
    rows = []
    for k, tr in zip(takes, tracks):
        landed = np.nonzero((norm(tr.pos - k.flight.end_pos) < 1e-4) & (tr.t > tr.release_time))[0]
        if len(landed):
            rows.append((float(tr.t[landed[0]]) - tr.release_time - k.flight.fall_s, 1.0 / tr.fps))
    # O jogo só troca de fase no quadro seguinte, na queda e no contato: a carta encosta de zero a dois quadros depois da conta
    flight = recipe.data["voo_s"]
    if rows and not any(-0.05 <= (seen - flight) / frame <= 2.05 for seen, frame in rows):
        low, high = max(seen - 2.0 * frame for seen, frame in rows), min(seen for seen, _frame in rows)
        fall = recipe.data["pouso"]["queda_s"]
        low, high = min(low, high), max(low, high)
        raise ValueError(f"O voo destas gravacoes nao dura os {flight:.4g} s das regras: do soltar ao contato, voo + queda somam de "
                         f"{low + fall:.3f} a {high + fall:.3f} s; com a queda de {fall:.4g} s das regras, o voo dura de {low:.3f} a {high:.3f} s. "
                         "Passe as duas duracoes que estao no jogo (--flight-s e --fall-s, ou voo_s e pouso.queda_s em rules)")


def fit_recipe(
    tracks: dict[str, MotionTrack] | Iterable[MotionTrack], name: str, tolerance: dict[str, float] | None, rules: dict[str, Any] | None,
) -> tuple[Recipe, dict[str, Any]]:
    """As curvas com menos chaves que passam a menos de `tolerance` (veja TOLERANCE) de todos os quadros das gravações.

    `rules`: as regras que a gravação não mostra (duração, lado, voltas, borda, pouso); None = as do Giro do jogo.
    Devolve a receita e {"tracks": erro de cada gravação, "keys": chaves de cada curva, "notes": avisos, "tolerance"}.
    """
    items = list(tracks.values()) if isinstance(tracks, dict) else list(tracks)
    tol, rules = {**TOLERANCE, **(tolerance or {})}, copy.deepcopy(rules or GIRO_RULES)
    count = len(rules["lado"]["por_slot"])
    extra = [f"{tr.name} (slot {tr.meta.get('slot')})" for tr in items if tr.meta.get("slot") not in range(count)]
    if extra:
        raise ValueError(f"As regras so conhecem os slots de 0 a {count - 1}, e ha gravacao fora deles: {', '.join(extra)}. "
                         "Tire essas trilhas, ou passe rules com mais slots em lado.por_slot e borda.folga")
    missing = set(range(count)) - {int(tr.meta["slot"]) for tr in items}
    if missing:
        raise ValueError(f"Falta gravacao do slot {', '.join(map(str, sorted(missing)))}: a receita precisa de todos")
    data = {"formato": RECIPE_FORMAT, "versao": RECIPE_VERSION, "nome": name, **rules}
    data["slots"] = [{"calmo": {c: _with_ends(c) for c in CURVES}, "forte": {}} for _ in range(count)]
    data["cena"] = _scene(items, count)
    recipe, notes = Recipe(data), []
    if "tela_do_jogo" in data["cena"]:
        wide, tall = data["cena"]["tela_do_jogo"]
        notes.append(f"o jogo tem uma tela de {wide} x {tall}, e os pixels da receita sao os de {' x '.join(map(str, data['cena']['tela']))}: o "
                     "ml_lancamento.gd desta versao converte vel sozinho (cena.tela_do_jogo); troque o que estiver no jogo se for mais antigo")
    takes = [_Take(recipe, tr) for tr in items]
    _check_flight_time(recipe, takes, items)

    def settle(names: tuple[str, ...], target: Callable[[_Take], tuple[Any, Any]], limit: float, places: int,
               slots: Iterable[int] = range(count)) -> None:
        """Uma curva só para todos os `slots`, se couber na tolerância; senão, uma para cada. `target`: valor e peso por quadro."""
        slots = list(slots)
        group = [k for k in takes if k.slot in slots]
        rows = [target(k) for k in group]
        worst, calm, strong = _CurveFit(
            names[0],
            np.concatenate([k.u for k in group]),
            np.concatenate([value for value, _weight in rows]),
            np.concatenate([np.broadcast_to(weight, k.u.shape) for k, (_value, weight) in zip(group, rows)]),
            np.concatenate([np.full(len(k.u), k.flight.force) for k in group]),
        ).fewest(limit, places)
        if worst > limit and len(slots) > 1:
            for s in slots:
                settle(names, target, limit, places, [s])
            return
        for s in slots:
            for c in names:
                data["slots"][s]["calmo"][c] = copy.deepcopy(calm)
                data["slots"][s]["forte"].pop(c, None)
                if strong != calm:
                    data["slots"][s]["forte"][c] = copy.deepcopy(strong)

    seen = min(_instants(np.concatenate([k.u for k in takes if k.slot == s])) for s in range(count))
    if seen < ENOUGH_INSTANTS:
        notes.append(f"so {seen} instantes por voo: entre eles a receita e um palpite, e o erro medido aqui nao o mostra; grave a 60 FPS ou mais")
    for s in range(count):
        if float(np.ptp([k.flight.force for k in takes if k.slot == s])) <= FORCE_SPAN:
            notes.append(f"slot {s}: so ha gravacoes de uma forca, entao a curva forte ficou igual a calmo; grave puxoes fracos e fortes")

    # O caminho avança junto com a distância da câmera, que a gravação mostra sozinha
    settle(("distancia", "progresso"), lambda k: ((k.depth - k.flight.d0 - k.flight.sink * reach(k.u)) / (k.flight.d1 - k.flight.d0),
                                                  k.flight.d1 - k.flight.d0), tol["m"], 2)
    axis = tol["px"] / math.sqrt(2.0)
    for s in range(count):
        group = [k for k in takes if k.slot == s]
        away = [k.px - k.flight.path(k.u)[0] for k in group]
        pull = [np.where(k.u < EARLY, EARLY_WEIGHT, 1.0) for k in group]
        settle(("desvio_y",), lambda k: (away[group.index(k)][:, 1], pull[group.index(k)]), axis, 0, [s])
        side = [k.flight.side * a[:, 0] for k, a in zip(group, away)]
        # A borda da tela encolhe a volta, e quanto depende da própria curva: começa pela proporção que se vê e repete
        rooms = [float(v.max()) / max(float(w.max()) for w in side) for v in side]
        for _ in range(8):
            settle(("desvio_x",), lambda k: (side[group.index(k)] / max(rooms[group.index(k)], 0.05),
                                             rooms[group.index(k)] * pull[group.index(k)]), axis, 0, [s])
            for k in group:
                k.flight.room = k.flight.fit_screen()
            rooms = [k.flight.room for k in group]
            if max(float(np.abs(k.flight.curve("desvio_x", k.u) * k.flight.room - v).max()) for k, v in zip(group, side)) <= axis:
                break
        wide = max(float(k.flight.curve("desvio_x", k.u).max()) for k in group)
        if wide > 0.0 and all(k.flight.loop_space() < 1.02 * wide for k in group):
            notes.append(f"slot {s}: a volta nunca coube inteira nestas gravacoes, entao ela pode ser maior que os {wide:.0f} px da receita; "
                         "acrescente um lancamento com mais espaco desse lado")
    if _TurnFit(recipe, takes).fewest(tol["deg"]) > tol["deg"]:
        for s in range(count):
            _TurnFit(recipe, [k for k in takes if k.slot == s]).fewest(tol["deg"])
    settle(("tamanho",), lambda k: (k.seen / (k.flight.seen0 + (k.flight.seen1 - k.flight.seen0) * k.flight.curve("distancia",
                                                                                                                  k.u)) - 1.0, 1.0), tol["shape"], 2)

    def stretch(k: _Take) -> tuple[np.ndarray, np.ndarray]:
        pull = np.maximum(k.flight.pull(k.u)[1], 0.05)
        return (k.long - 1.0) / pull, pull

    settle(("esticao",), stretch, tol["shape"], 2)
    settle(("curvatura",), lambda k: (k.bend - k.start.bend * melt(k.u, k.flight.fades["curvatura"]), 1.0), tol["bend"], 2)

    report, fps = {tr.name: distance(recipe, tr, k.start) for tr, k in zip(items, takes)}, {tr.name: tr.fps for tr in items}
    for key, row in report.items():
        for part, unit in (("px", "px"), ("deg", "graus"), ("size", "do tamanho"), ("bend", "de curvatura")):
            limit = tol["shape" if part == "size" else part]
            if row[f"{part}_max"] > limit * 1.001:
                notes.append(f"{key}: erro de {row[f'{part}_max']:.3g} {unit}, acima da tolerancia ({limit:.3g})")
        if row["deg_max"] > 20.0:
            notes.append(f"{key}: confira se as regras de lado e voltas valem para esta gravacao")
        late = row.get("contact_delay_s", 0.0) * fps[key]
        if not -0.05 <= late <= 2.05:
            notes.append(f"{key}: a carta encosta {abs(late):.1f} quadros {'depois' if late > 0.0 else 'antes'} do que a receita diz; "
                         f"confira voo_s ({data['voo_s']:g} s)")
    problems = check(recipe)
    if problems:
        raise ValueError("Estas gravacoes nao dao uma receita que toca: " + "; ".join(problems))
    return recipe, {"tracks": report, "keys": [{c: len(recipe.pair(s, c)[0]) for c in CURVES} for s in range(count)], "notes": notes,
                    "tolerance": tol}
