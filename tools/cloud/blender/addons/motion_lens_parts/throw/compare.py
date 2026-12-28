"""Antes e depois: o que uma mudança resolveu, o que piorou e o que apareceu de novo, lançamento por lançamento."""
from __future__ import annotations

from typing import Any, Iterable

from ..models import CATEGORY_HANDOFF, SEVERITY_INFO, Issue
from .analyze import analyze_set
from .result import ThrowReport, _plain
from .track import MotionTrack


SOLVED, NEW, BETTER, WORSE, SAME = "resolvido", "novo", "melhorou", "piorou", "igual"
UNSEEN = "nao medido"                                   # o alerta só existe de um lado porque o outro não tinha dados para o pilar
_SAME_SCORE = 0.10                                      # diferença de gravidade que não conta como mudança


Group = list[Issue]                                     # os alertas do mesmo tipo e canal, do mais grave para o mais leve


def _weight(issue: Issue) -> float:
    """Gravidade para comparar. Um reflexo não pesa na nota, mas continua acontecendo: vale a que ele tinha."""
    return issue.metadata["own_score"] if "reflex_of" in issue.metadata else issue.score


def _by_kind(issues: Iterable[Issue]) -> dict[tuple[str, str], Group]:
    out: dict[tuple[str, str], Group] = {}
    for issue in sorted(issues, key=lambda i: -_weight(i)):
        out.setdefault((issue.kind, issue.bone), []).append(issue)
    return out


def _is_alert(issue: Issue) -> bool:
    return issue.severity != SEVERITY_INFO


def _pairs(before: Iterable[Issue], after: Iterable[Issue]) -> list[tuple[Group, Group]]:
    """Cada alerta de antes com o dele de depois. Recebe também os avisos: o alerta que era ou virou reflexo de outro não é
    novo nem resolvido, só trocou de peso.

    O que não casa pelo tipo casa pelo canal do mesmo pilar: a troca de forma que virou uma mudança rápida é a mesma
    queixa, menor, e não um defeito resolvido e outro novo.
    """
    old, new = _by_kind(i for i in before if _is_alert(i)), _by_kind(i for i in after if _is_alert(i))
    for here, there, issues in ((old, new, after), (new, old, before)):
        reflexes = _by_kind(i for i in issues if "reflex_of" in i.metadata)
        there.update({key: reflexes[key] for key in here if key not in there and key in reflexes})
    out = [(old.pop(key), new.pop(key)) for key in list(old) if key in new]
    for key, group in list(old.items()):
        same = next((k for k, g in new.items() if (g[0].category, g[0].bone) == (group[0].category, group[0].bone)), None)
        if same is not None:
            out.append((old.pop(key), new.pop(same)))
    return out + [(g, []) for g in old.values()] + [([], g) for g in new.values()]


def _side(group: Group) -> dict[str, Any] | None:
    """O pior do grupo e quantos eles são."""
    if not group:
        return None
    issue = group[0]
    m = issue.metadata
    return {
        "count": len(group),
        "kind": issue.kind, "severity": issue.severity, "score": issue.score, "reflex_of": m.get("reflex_of"), "flight_frame": m.get("flight_frame"), "measured": m.get("measured"),
        "limit": m.get("limit"), "unit": m.get("unit"), "detail": issue.detail,
    }


def _changes(before: Iterable[Issue], after: Iterable[Issue], unseen: tuple[set[str], set[str]] = (set(), set())) -> list[dict[str, Any]]:
    """`unseen`: os pilares sem dados em cada lado."""
    alerts = []
    for a, b in _pairs(before, after):
        if not b:
            state = UNSEEN if a[0].category in unseen[1] else SOLVED
        elif not a:
            state = UNSEEN if b[0].category in unseen[0] else NEW
        else:
            # Manda o pior de cada lado. Se a quantidade não vai no mesmo rumo dele, manda a soma
            change, more = _weight(b[0]) - _weight(a[0]), len(b) - len(a)
            if more and (abs(change) <= _SAME_SCORE or change * more < 0.0):
                change = sum(map(_weight, b)) - sum(map(_weight, a))
            state = SAME if abs(change) <= _SAME_SCORE else (WORSE if change > 0.0 else BETTER)
        now = (b or a)[0]
        alerts.append({"kind": now.kind, "channel": now.bone, "state": state, "before": _side(a), "after": _side(b)})
    alerts.sort(key=lambda item: -max((item[k] or {}).get("score", 0.0) for k in ("before", "after")))
    return alerts


def compare_reports(before: ThrowReport, after: ThrowReport) -> dict[str, Any]:
    pillars = {}
    for name, was in before.category_scores.items():
        now = after.category_scores.get(name)
        if now is not None:
            pillars[name] = {"label": was.label, "before": was.score, "after": now.score}
    return {"score": {"before": before.overall_score, "after": after.overall_score}, "pillars": pillars,
            "alerts": _changes(before.issues, after.issues, (_unseen(before), _unseen(after)))}


def _unseen(report: ThrowReport) -> set[str]:
    return {name for name, item in report.category_scores.items() if item.score is None}


def compare_sets(
    before: dict[str, MotionTrack],
    after: dict[str, MotionTrack],
    limits: dict[str, Any] | None = None,
    contract: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Compara as gravações de mesmo nome. As que só existem de um lado são listadas, nunca ignoradas em silêncio."""
    shared = [name for name in before if name in after]
    if not shared:
        raise ValueError(f"Nenhuma gravacao com o mesmo nome. Antes: {', '.join(before)}. Depois: {', '.join(after)}")
    old = analyze_set({k: before[k] for k in shared}, limits, contract)
    new = analyze_set({k: after[k] for k in shared}, limits, contract)
    tracks = {name: compare_reports(old["reports"][name], new["reports"][name]) for name in shared}
    count = {state: 0 for state in (SOLVED, BETTER, SAME, WORSE, NEW, UNSEEN)}
    group = _changes(old["issues"], new["issues"], tuple({CATEGORY_HANDOFF} if side["influence_reason"] else set() for side in (old, new)))
    for alert in [a for item in tracks.values() for a in item["alerts"]] + group:
        count[alert["state"]] += 1
    return {
        "schema": "arenamon.motion-lens-throw-compare/1.1",
        "tracks": tracks,
        "set": group,
        "count": count,
        "only_before": [n for n in before if n not in after],
        "only_after": [n for n in after if n not in before],
        "influence": {"before": old["influence"], "after": new["influence"]},
        "set_issues": {"before": [i.to_dict() for i in old["issues"]], "after": [i.to_dict() for i in new["issues"]]},
        "reports": {"before": old["reports"], "after": new["reports"]},
    }


def to_data(result: dict[str, Any]) -> dict[str, Any]:
    """Versão para JSON, sem os relatórios completos."""
    return _plain({k: v for k, v in result.items() if k != "reports"})


def _number(value: float | None) -> str:
    return "NAO_AVALIADO" if value is None else f"{value:.1f}"


def _where(side: dict[str, Any], group: bool) -> str:
    if group:
        return f"{side['measured']:g}"
    reflex = f" (reflexo de {side['reflex_of']})" if side["reflex_of"] else ""
    frame = side["flight_frame"]
    place = f"voo+{frame}" if frame is not None and frame >= 1 else f"arraste{frame}" if frame else "ao soltar"
    return f"{side['measured']:g} em {place}{reflex}"


def _line(alert: dict[str, Any], group: bool = False) -> str:
    was, now = alert["before"], alert["after"]
    ref = now or was
    none = "sem dados" if alert["state"] == UNSEEN else "sem alerta"
    values = f"{_where(was, group) if was else none} -> {_where(now, group) if now else none}"
    times = [side["count"] if side else 0 for side in (was, now)]
    if was and now and times[0] != times[1]:
        values += f", {times[0]} -> {times[1]} vezes"
    elif max(times) > 1:
        values += f", {max(times)} vezes"
    kind = alert["kind"] if was is None or was["kind"] == alert["kind"] else f"{was['kind']} -> {alert['kind']}"
    return f"  {alert['state']:10s} {kind} [{alert['channel']}] {values} (limite {ref['limit']:g} {ref['unit']})"


def to_text(result: dict[str, Any]) -> str:
    """Resumo curto: uma linha por gravação e uma por alerta que mudou."""
    lines = []
    for name, item in result["tracks"].items():
        lines.append(f"{name}: nota {_number(item['score']['before'])} -> {_number(item['score']['after'])}")
        lines += [_line(alert) for alert in item["alerts"]]
        for side, label in (("before", "antes"), ("after", "depois")):
            lost = [p["label"] for p in item["pillars"].values() if p[side] is None and p["after" if side == "before" else "before"] is not None]
            if lost:
                lines.append(f"  Sem dados na gravacao de {label}: {', '.join(lost)}. As notas dos dois lados nao se comparam")
    if result["set"]:
        lines += ["CONJUNTO (o que so aparece olhando todos juntos)", *(_line(alert, group=True) for alert in result["set"])]
    c = result["count"]
    lines.append(f"Total: {c[SOLVED]} resolvidos, {c[BETTER]} melhoraram, {c[SAME]} iguais, {c[WORSE]} pioraram, {c[NEW]} novos"
                 + (f", {c[UNSEEN]} sem dados de um dos lados." if c[UNSEEN] else "."))
    for key, label in (("only_before", "antes"), ("only_after", "depois")):
        if result[key]:
            lines.append(f"So existe na gravacao de {label}: {', '.join(result[key])}")
    lines.append("Medida nao e julgamento: quem diz se o visual ficou bom e o criador.")
    return "\n".join(lines)
