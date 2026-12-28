"""Busca em laço fechado: mexe na receita aos poucos, mede em muitos gestos e só fica com o que diminui os alertas.

A receita original nunca muda. O resultado é uma candidata, perto do original de propósito, com a lista do que mudou e
do que ainda sobra. Quem decide se ela fica é o criador.
"""
from __future__ import annotations

import copy
from dataclasses import dataclass
import time
from typing import Any, Callable, Iterable

from .analyze import analyze_track
from .recipe import PROGRESS, Recipe
from .result import _plain
from .sweep import crowd, sweep, throws_from_recipe


SIZE, TIME, VALUE, HOLD = "tamanho", "tempo", "valor", "espera"
ROUTE = ("progresso", "distancia", "desvio_x", "desvio_y")
STYLE_WEIGHT = 6.0                                      # quanto custa se afastar do original: 10% de mudança = 0,06 alerta
MIN_STEP = 0.02
REACH = (0.02, 0.90)                                    # o que `reach` aceita: menos não move nada, mais acaba com a curva


@dataclass(frozen=True)
class Knob:
    """Um botão da receita: o tamanho de uma curva, o tempo das chaves do meio dela, um valor solto ou a espera, que é a
    fração do voo em que a rota autoral ainda não começou e a carta só segue o gesto."""

    path: tuple[Any, ...]
    kind: str

    @property
    def name(self) -> str:
        return ".".join(str(p) for p in self.path) + f" ({self.kind})"

    @property
    def slot(self) -> int | None:
        """Slot que ele muda; None = todos."""
        return self.path[1] if self.path[0] == "slots" else None

    def allows(self, amount: float, reach: float) -> bool:
        return (0.0 if self.kind == HOLD else -reach) - 1e-9 <= amount <= reach + 1e-9


def _get(data: Any, path: Iterable[Any]) -> Any:
    for part in path:
        data = data[part]
    return data


def knobs(data: dict[str, Any], only: Iterable[str] = ()) -> list[Knob]:
    """Todos os botões de uma receita (`Recipe.to_dict()`), ou só os que têm um dos textos de `only` no nome.

    Progresso, distância, giro e virada sempre vão de 0 a 1: aumentar a curva inteira não muda nada, então só têm tempo.
    Duração, voltas, lado, borda e pouso não são botões: isso é do criador.
    """
    found = [Knob(("inicio", key), VALUE) for key in data["inicio"]] + [Knob(("ritmo_cheio_px_s",), VALUE)]
    for i, slot in enumerate(data["slots"]):
        for force, curves in slot.items():
            if any(name in curves for name in ROUTE):
                found.append(Knob(("slots", i, force), HOLD))
            for name, keys in curves.items():
                if name not in PROGRESS and any(any(k[1:]) for k in keys):
                    found.append(Knob(("slots", i, force, name), SIZE))
                if name in PROGRESS or len(keys) > 2:
                    found.append(Knob(("slots", i, force, name), TIME))
    wanted = tuple(only)
    return [k for k in found if not wanted or any(text in k.name for text in wanted)]


def _split(curve: list[list[float]]) -> None:
    """Põe uma chave no meio de uma curva de duas, sem mudar o desenho: é ela que o botão de tempo empurra."""
    (u0, a, _x, out), (u1, b, into, _y) = curve
    h = u1 - u0
    slope = 1.5 * (b - a) / h - 0.25 * (out + into)
    curve.insert(1, [0.5 * (u0 + u1), 0.5 * (a + b) + h * (out - into) / 8.0, slope, slope])


def _wait(curve: list[list[float]], hold: float) -> None:
    """A curva fica em zero até `hold` e faz o mesmo desenho no tempo que sobra."""
    for key in curve:
        key[0] = hold + key[0] * (1.0 - hold)
        key[2:] = [slope / (1.0 - hold) for slope in key[2:]]
    curve.insert(0, [0.0, 0.0, 0.0, 0.0])


def turn(data: dict[str, Any], amounts: dict[Knob, float]) -> dict[str, Any]:
    """Cópia da receita com os botões girados: 0,10 = curva ou valor 10% maior, chaves do meio 0,10 do vão mais tarde ou
    rota que só começa em 10% do voo."""
    out = copy.deepcopy(data)
    # A espera vem por último: ela desloca a curva já ajustada
    for knob, amount in sorted(amounts.items(), key=lambda item: item[0].kind == HOLD):
        if knob.kind == HOLD:
            curves = _get(out, knob.path)
            for name in ROUTE:
                if name in curves:
                    _wait(curves[name], amount)
            continue
        if knob.kind == VALUE:
            place, key = _get(out, knob.path[:-1]), knob.path[-1]
            place[key] *= 1.0 + amount
            if knob.path[0] == "inicio":
                place[key] = min(place[key], 1.0)      # nada da mão passa do fim do voo
            continue
        curve = _get(out, knob.path)
        if knob.kind == SIZE:
            for key in curve:
                key[1:] = [v * (1.0 + amount) for v in key[1:]]
            continue
        if len(curve) == 2:
            _split(curve)
        lo, hi = curve[0][0], curve[-1][0]
        for key in curve[1:-1]:
            u = (key[0] - lo) / (hi - lo)
            # Empurra mais quem está no meio; as pontas não saem do lugar e a ordem se mantém
            key[0] = lo + (u + amount * u * (1.0 - u)) * (hi - lo)
    return out


def _cost(job: tuple[dict[str, Any], Any, Any, Any]) -> float:
    """Gravidade de um gesto; o quadrado faz o pior alerta pesar mais do que muitos leves."""
    data, gesture, limits, contract = job
    (track,) = throws_from_recipe(Recipe(data), [gesture]).values()
    return sum(issue.score ** 2 for issue in analyze_track(track, limits, contract).alerts)


def search(
    recipe: Recipe,
    gestures: list[Any],
    limits: dict[str, Any] | None = None,
    contract: dict[str, Any] | None = None,
    only: Iterable[str] = (),
    reach: float = 0.30,
    seconds: float = 300.0,
    say: Callable[[str], None] | None = None,
    jobs: int = 1,
    unseen: list[Any] | None = None,
    keep: Callable[[Recipe], Any] | None = None,
) -> tuple[Recipe, dict[str, Any]]:
    """Devolve a receita candidata e o relatório. `reach`: o máximo que cada botão pode girar. `seconds`: tempo da busca.
    `jobs`: em quantos processos repartir os gestos. `unseen`: gestos que a busca não usa e em que a candidata é conferida.
    `keep`: recebe a candidata assim que ela existe, para uma falha na conferência não perder a busca."""
    if not REACH[0] <= reach <= REACH[1]:
        raise ValueError(f"reach precisa ficar entre {REACH[0]:g} e {REACH[1]:g} (esta {reach:g}): e a fracao que cada curva pode mudar")
    started = time.perf_counter()
    base = recipe.to_dict()
    dials = knobs(base, only)
    if not dials:
        raise ValueError(f"Nenhum botao da receita combina com: {', '.join(only)}")
    slots = sorted({g.slot for g in gestures})
    by_slot = {s: [g for g in gestures if g.slot == s] for s in slots}
    dials = [k for k in dials if k.slot is None or k.slot in by_slot]
    tried, evals = len(dials), 0
    amounts: dict[Knob, float] = {}

    def in_time() -> bool:
        return time.perf_counter() - started < seconds

    with crowd(jobs) as run:

        def cost_of(trial: dict[Knob, float], which: list[int]) -> dict[int, float]:
            nonlocal evals
            evals += 1
            data = turn(base, trial)
            asked = [(s, g) for s in which for g in by_slot[s]]
            each = run(_cost, [(data, g, limits, contract) for _slot, g in asked])
            return {s: sum(c for c, (at, _g) in zip(each, asked) if at == s) / len(by_slot[s]) for s in which}

        costs = cost_of({}, slots)
        first = best = sum(costs.values())
        step = reach * 0.5
        while step >= MIN_STEP and best > 0.0 and in_time():
            moved = False
            for knob in list(dials):
                which = slots if knob.slot is None else [knob.slot]
                if sum(costs[s] for s in which) <= 0.0:
                    continue                            # botão de um slot só, e nele já não há alerta
                useless = 0
                for sign in (1.0, -1.0):
                    while in_time():
                        value = amounts.get(knob, 0.0) + sign * step
                        if not knob.allows(value, reach):
                            break
                        trial = {**amounts, knob: value}
                        if abs(value) < 1e-9:
                            del trial[knob]
                        new = {**costs, **cost_of(trial, which)}
                        useless += new == costs
                        score = sum(new.values()) + STYLE_WEIGHT * sum(v * v for v in trial.values())
                        if score >= best - 1e-6:
                            break
                        amounts, costs, best, moved = trial, new, score, True
                        if say:
                            say(f"{knob.name} {value:+.0%}: custo {best:.3f}")
                if useless == 2:
                    dials.remove(knob)                  # não muda nenhum alerta para lado nenhum
            if not moved:
                step *= 0.5

    result = Recipe(turn(base, amounts))
    if keep:
        keep(result)
    before, after = (sweep(throws_from_recipe(r, gestures), limits, contract, jobs=jobs) for r in (recipe, result))
    others = [g for g in unseen or [] if repr(g) not in {repr(q) for q in gestures}] if amounts else []
    far = [sweep(throws_from_recipe(r, others), limits, contract, jobs=jobs) for r in (recipe, result)] if others else []
    return result, _plain({
        "schema": "arenamon.motion-lens-throw-search/1.1",
        "gestures": len(gestures),
        "knobs": tried,
        "evaluations": evals,
        "seconds": time.perf_counter() - started,
        "stopped_by_time": not in_time(),
        "cost": {"before": first, "after": sum(costs.values())},
        "changes": [{"knob": k.name, "amount": v} for k, v in sorted(amounts.items(), key=lambda kv: -abs(kv[1]))],
        "before": before,
        "after": after,
        "seen": _difference(before, after),
        "unseen": _difference(*far) if far else None,
    })


def _difference(was: dict[str, Any], now: dict[str, Any]) -> dict[str, Any]:
    """Gesto por gesto, o que a candidata faz: a melhora de uns pode sair da piora de outros, e a soma não mostra isso."""
    scores = [{row["name"]: row["score"] for row in side["rows"]} for side in (was, now)]
    both = [(name, score, scores[1][name]) for name, score in scores[0].items() if score is not None and scores[1].get(name) is not None]
    change = [b - a for _name, a, b in both]
    fell = sorted((row for row in both if row[1] - row[2] > 0.5), key=lambda row: row[2] - row[1])
    count = [{kind: item["throws"] for kind, item in side["kinds"].items()} for side in (was, now)]
    return {
        "gestures": was["throws"],
        "with_alerts": [was["with_alerts"], now["with_alerts"]],
        "worse": sum(c < -0.5 for c in change),
        "better": sum(c > 0.5 for c in change),
        "biggest_drop": max(0.0, -min(change, default=0.0)),
        "fell": [{"name": name, "before": a, "after": b} for name, a, b in fell[:5]],
        "grew": {kind: [count[0].get(kind, 0), n] for kind, n in sorted(count[1].items()) if n > count[0].get(kind, 0)},
    }


def to_text(report: dict[str, Any]) -> str:
    b, a = report["before"], report["after"]
    lines = [
        f"{report['gestures']} gestos, {report['evaluations']} tentativas em {report['seconds']:.0f} "
        f"s" + (" (parou pelo tempo)" if report["stopped_by_time"] else ""),
        f"Lancamentos com alerta: {b['with_alerts']} -> {a['with_alerts']}. Limites do criador quebrados em: {len(b['exceptions'])} -> "
        f"{len(a['exceptions'])}.",
    ]
    for kind in sorted(set(b["kinds"]) | set(a["kinds"])):
        was, now = (side["kinds"].get(kind) for side in (b, a))
        lines.append(f"  {kind}: " + " -> ".join(f"{k['throws']} (pior {k['worst']['measured']:.3g})" if k else "0" for k in (was, now)))
    if report["changes"]:
        lines.append("O que mudou na receita:")
        lines += [f"  {c['knob']}: {c['amount']:+.0%}" for c in report["changes"]]
    else:
        lines.append("Nada na receita mudou: nenhum ajuste pequeno diminuiu os alertas.")
    for far, where in ((report["seen"], "Nos gestos da busca"), (report["unseen"], "Conferida em {} gestos que a busca nao usou")):
        if not far or not report["changes"]:
            continue
        lines.append(f"{where.format(far['gestures'])}: com alerta {far['with_alerts'][0]} -> {far['with_alerts'][1]}; "
                     f"a nota melhora em {far['better']} e piora em {far['worse']} (a pior queda e de {far['biggest_drop']:.1f} pontos).")
        if far["fell"]:
            lines.append("  Os que mais perdem: " + ", ".join(f"{row['name']} {row['before']:.1f} -> {row['after']:.1f}" for row in far["fell"]))
        if far["grew"]:
            lines.append("  ATENCAO, defeitos que ela cria ou aumenta neles: "
                         "" + ", ".join(f"{kind} {a} -> {b}" for kind, (a, b) in far["grew"].items()))
    lines.append("E uma candidata: o original nao mudou, e quem decide se ela fica e o criador.")
    return "\n".join(lines)
