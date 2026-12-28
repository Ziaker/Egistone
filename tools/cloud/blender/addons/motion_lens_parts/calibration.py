"""Calibração persistente por vereditos do criador (sem aprovação automática).

A ferramenta mede e sugere ajustes com base no histórico de falsos positivos
(`"bom_ignorar"`) e defeitos confirmados (`"defeito"`). Quem confirma, aprova
ou reprova é sempre o criador.
"""
from __future__ import annotations

from datetime import datetime, timezone
import json
import math
import os
from typing import Any

SCHEMA_VERSION = "motion-lens.calibracao/1"
VALID_VERDICTS = ("defeito", "bom_ignorar", "aprovar", "reprovar")


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _is_finite_number(value: Any) -> bool:
    if isinstance(value, bool) or value is None:
        return False
    try:
        return math.isfinite(float(value))
    except (TypeError, ValueError):
        return False


def empty_calibration() -> dict[str, Any]:
    """Retorna a estrutura vazia padrão de calibração."""
    return {
        "schema": SCHEMA_VERSION,
        "vereditos": [],
        "resumo": {
            "total": 0,
            "por_veredito": {verdict: 0 for verdict in VALID_VERDICTS},
            "por_tipo": {},
        },
        "ajustes_sugeridos": {
            "suppressed_kinds": [],
            "suppressed_details": {},
            "thresholds": {},
        },
        "suppressed_kinds": [],
        "suppressed_by_profile": {},
        "thresholds": {},
        "thresholds_by_profile": {},
    }


def _ensure_schema(data: dict[str, Any] | None) -> dict[str, Any]:
    base = empty_calibration()
    if not isinstance(data, dict):
        return base
    merged = dict(base)
    merged.update(data)
    if not merged.get("schema"):
        merged["schema"] = SCHEMA_VERSION
    if not isinstance(merged.get("vereditos"), list):
        merged["vereditos"] = []
    if not isinstance(merged.get("suppressed_kinds"), list):
        merged["suppressed_kinds"] = []
    if not isinstance(merged.get("suppressed_by_profile"), dict):
        merged["suppressed_by_profile"] = {}
    if not isinstance(merged.get("thresholds"), dict):
        merged["thresholds"] = {}
    if not isinstance(merged.get("thresholds_by_profile"), dict):
        merged["thresholds_by_profile"] = {}
    if not isinstance(merged.get("resumo"), dict):
        merged["resumo"] = base["resumo"]
    if not isinstance(merged.get("ajustes_sugeridos"), dict):
        merged["ajustes_sugeridos"] = base["ajustes_sugeridos"]
    return merged


def load_calibration(path: str) -> dict[str, Any]:
    """Carrega o arquivo JSON de calibração ou devolve o esquema vazio se ausente."""
    if not path or not os.path.exists(path):
        return empty_calibration()
    with open(path, "r", encoding="utf-8") as handle:
        raw = json.load(handle)
    data = _ensure_schema(raw)
    data["resumo"] = _compute_summary(data["vereditos"])
    if not data["ajustes_sugeridos"].get("suppressed_kinds") and not data["ajustes_sugeridos"].get("thresholds"):
        data["ajustes_sugeridos"] = compute_calibration_suggestions(data)
    return data


def save_calibration(path: str, data: dict[str, Any]) -> str:
    """Persiste os dados de calibração em JSON UTF-8 e devolve o caminho gravado."""
    normalized = _ensure_schema(data)
    parent = os.path.dirname(os.path.abspath(path))
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(normalized, handle, indent=2, ensure_ascii=False)
    return path


def _compute_summary(vereditos: list[dict[str, Any]]) -> dict[str, Any]:
    por_veredito: dict[str, int] = {verdict: 0 for verdict in VALID_VERDICTS}
    por_tipo: dict[str, dict[str, int]] = {}
    for item in vereditos:
        if not isinstance(item, dict):
            continue
        verdict = str(item.get("verdict", ""))
        kind = str(item.get("issue_kind", "") or "GERAL")
        if verdict in por_veredito:
            por_veredito[verdict] += 1
        bucket = por_tipo.setdefault(
            kind,
            {v: 0 for v in VALID_VERDICTS} | {"total": 0},
        )
        if verdict in VALID_VERDICTS:
            bucket[verdict] += 1
        bucket["total"] += 1
    return {
        "total": len(vereditos),
        "por_veredito": por_veredito,
        "por_tipo": por_tipo,
    }


def _midpoint_threshold(ignored_vals: list[float], defect_vals: list[float]) -> float:
    max_ign = max(ignored_vals)
    min_ign = min(ignored_vals)
    max_def = max(defect_vals)
    min_def = min(defect_vals)
    if max_ign <= min_def:
        return (max_ign + min_def) / 2.0
    if min_ign >= max_def:
        return (min_ign + max_def) / 2.0
    mean_ign = sum(ignored_vals) / len(ignored_vals)
    mean_def = sum(defect_vals) / len(defect_vals)
    return (mean_ign + mean_def) / 2.0


def compute_calibration_suggestions(
    data: dict[str, Any],
    min_samples: int = 2,
) -> dict[str, Any]:
    """Calcula sugestões de supressão e ajuste de limiares a partir dos vereditos.

    Todas as sugestões nascem com ``confirmed=False`` até o criador executar
    ``confirm_calibration``.
    """
    normalized = _ensure_schema(data)
    vereditos = normalized["vereditos"]
    min_samples = max(1, int(min_samples))

    kind_counts: dict[tuple[str, str], dict[str, int]] = {}
    metric_values: dict[tuple[str, str], dict[str, list[float]]] = {}

    for entry in vereditos:
        if not isinstance(entry, dict):
            continue
        verdict = str(entry.get("verdict", ""))
        if verdict not in ("bom_ignorar", "defeito"):
            continue
        profile = str(entry.get("profile") or "CUSTOM")
        kind = str(entry.get("issue_kind") or "")
        if kind:
            counts = kind_counts.setdefault(
                (profile, kind),
                {"bom_ignorar": 0, "defeito": 0},
            )
            counts[verdict] += 1

        metric_name = str(entry.get("metric_name") or "")
        metric_val = entry.get("metric_value")
        if metric_name and _is_finite_number(metric_val):
            buckets = metric_values.setdefault(
                (profile, metric_name),
                {"bom_ignorar": [], "defeito": []},
            )
            buckets[verdict].append(float(metric_val))

    suppressed_kinds: list[str] = []
    suppressed_details: dict[str, dict[str, Any]] = {}
    for (profile, kind), counts in sorted(kind_counts.items()):
        ignored = counts["bom_ignorar"]
        defects = counts["defeito"]
        total_labeled = ignored + defects
        if total_labeled <= 0:
            continue
        ratio = ignored / total_labeled
        if ignored >= min_samples and ignored > defects and ratio >= 0.75:
            if kind not in suppressed_kinds:
                suppressed_kinds.append(kind)
            entry = {
                "kind": kind,
                "profile": profile,
                "ignored_count": ignored,
                "defect_count": defects,
                "ratio": round(ratio, 4),
                "confirmed": False,
            }
            prev = suppressed_details.get(kind)
            if prev is None:
                suppressed_details[kind] = {**entry, "profiles": {profile: dict(entry)}}
            else:
                profiles = prev.setdefault("profiles", {prev["profile"]: {k: v for k, v in prev.items() if k != "profiles"}})
                profiles[profile] = entry

    thresholds: dict[str, dict[str, Any]] = {}
    for (profile, metric_name), buckets in sorted(metric_values.items()):
        ign_vals = buckets["bom_ignorar"]
        def_vals = buckets["defeito"]
        if not ign_vals:
            continue
        if def_vals:
            suggested = _midpoint_threshold(ign_vals, def_vals)
            method = "midpoint"
        else:
            max_ign = max(ign_vals)
            suggested = max_ign * 1.10 if max_ign >= 0.0 else max_ign + abs(max_ign) * 0.10
            method = "relax_10pct"
        entry = {
            "metric_name": metric_name,
            "profile": profile,
            "value": round(float(suggested), 6),
            "method": method,
            "ignored_count": len(ign_vals),
            "defect_count": len(def_vals),
            "max_ignored": max(ign_vals),
            "min_defect": min(def_vals) if def_vals else None,
            "confirmed": False,
        }
        prev = thresholds.get(metric_name)
        if prev is None:
            thresholds[metric_name] = {**entry, "profiles": {profile: dict(entry)}}
        else:
            profiles = prev.setdefault("profiles", {prev["profile"]: {k: v for k, v in prev.items() if k != "profiles"}})
            profiles[profile] = entry

    return {
        "suppressed_kinds": suppressed_kinds,
        "suppressed_details": suppressed_details,
        "thresholds": thresholds,
    }


def record_verdict(
    data: dict[str, Any],
    issue_kind: str,
    verdict: str,
    profile: str = "CUSTOM",
    metric_name: str = "",
    metric_value: float | None = None,
    note: str = "",
    frame: int | None = None,
    action: str = "",
) -> dict[str, Any]:
    """Registra um veredito do criador, atualiza resumo e recalcula sugestões."""
    if verdict not in VALID_VERDICTS:
        raise ValueError(
            f"Veredito inválido '{verdict}'. Esperado um de: {', '.join(VALID_VERDICTS)}."
        )

    normalized = _ensure_schema(data)
    if data is not normalized:
        data.clear()
        data.update(normalized)

    parsed_metric: float | None = None
    if metric_value is not None:
        if not _is_finite_number(metric_value):
            raise ValueError(f"metric_value inválido: {metric_value!r}")
        parsed_metric = float(metric_value)

    entry = {
        "timestamp": _utc_now_iso(),
        "issue_kind": str(issue_kind or ""),
        "verdict": verdict,
        "profile": str(profile or "CUSTOM"),
        "metric_name": str(metric_name or ""),
        "metric_value": parsed_metric,
        "note": str(note or ""),
        "frame": None if frame is None else int(frame),
        "action": str(action or ""),
    }
    data["vereditos"].append(entry)
    data["resumo"] = _compute_summary(data["vereditos"])
    data["ajustes_sugeridos"] = compute_calibration_suggestions(data)
    return data


def confirm_calibration(
    data: dict[str, Any],
    kinds: list[str] | None = None,
    metrics: list[str] | None = None,
    profile: str | None = None,
) -> dict[str, Any]:
    """Marca sugestões selecionadas (ou todas) como confirmadas pelo criador."""
    normalized = _ensure_schema(data)
    if data is not normalized:
        data.clear()
        data.update(normalized)

    suggestions = data.get("ajustes_sugeridos") or compute_calibration_suggestions(data)
    confirm_all = kinds is None and metrics is None
    kind_filter = None if kinds is None else set(kinds)
    metric_filter = None if metrics is None else set(metrics)

    details = suggestions.get("suppressed_details") or {}
    for kind in suggestions.get("suppressed_kinds", []):
        if not confirm_all and (kind_filter is None or kind not in kind_filter):
            continue
        info = details.get(kind, {})
        if not isinstance(info, dict):
            continue
        item_profiles = info.get("profiles")
        if not isinstance(item_profiles, dict) or not item_profiles:
            item_profiles = {str(info.get("profile") or profile or "CUSTOM"): info}
        for item_profile, prof_info in item_profiles.items():
            item_profile = str(item_profile)
            if profile is not None and item_profile != profile:
                continue
            if isinstance(prof_info, dict):
                prof_info["confirmed"] = True
            if item_profile == str(info.get("profile") or item_profile):
                info["confirmed"] = True
            if kind not in data["suppressed_kinds"]:
                data["suppressed_kinds"].append(kind)
            prof_list = data["suppressed_by_profile"].setdefault(item_profile, [])
            if kind not in prof_list:
                prof_list.append(kind)

    suggested_thresholds = suggestions.get("thresholds") or {}
    for metric_name, entry in suggested_thresholds.items():
        if not isinstance(entry, dict):
            continue
        if not confirm_all and (metric_filter is None or metric_name not in metric_filter):
            continue
        item_entries = entry.get("profiles")
        if not isinstance(item_entries, dict) or not item_entries:
            item_entries = {str(entry.get("profile") or profile or "CUSTOM"): entry}
        for item_profile, prof_entry in item_entries.items():
            item_profile = str(item_profile)
            if profile is not None and item_profile != profile:
                continue
            if not isinstance(prof_entry, dict):
                continue
            prof_entry["confirmed"] = True
            if item_profile == str(entry.get("profile") or item_profile):
                entry["confirmed"] = True
            confirmed_record = {
                "metric_name": metric_name,
                "profile": item_profile,
                "value": float(prof_entry["value"]),
                "method": prof_entry.get("method", "manual"),
                "confirmed": True,
                "confirmed_at": _utc_now_iso(),
            }
            data["thresholds"][metric_name] = confirmed_record
            prof_thresholds = data["thresholds_by_profile"].setdefault(item_profile, {})
            prof_thresholds[metric_name] = dict(confirmed_record)

    return data


def _active_suppressed_kinds(data: dict[str, Any], profile: str) -> set[str]:
    suppressed: set[str] = set()
    by_profile = data.get("suppressed_by_profile") or {}
    managed_kinds: set[str] = set()
    for prof_kinds in by_profile.values():
        if isinstance(prof_kinds, list):
            managed_kinds.update(str(k) for k in prof_kinds)

    for target_profile in (profile, "ALL", "*"):
        for kind in by_profile.get(target_profile, []):
            suppressed.add(str(kind))

    raw_suppressed = data.get("suppressed_kinds", [])
    if isinstance(raw_suppressed, dict):
        for target_profile in (profile, "ALL", "*"):
            for kind in raw_suppressed.get(target_profile, []):
                suppressed.add(str(kind))
    elif isinstance(raw_suppressed, list):
        for item in raw_suppressed:
            if isinstance(item, str):
                if item not in managed_kinds:
                    suppressed.add(item)
            elif isinstance(item, dict):
                if not item.get("confirmed", True):
                    continue
                item_prof = str(item.get("profile") or "CUSTOM")
                if item_prof in (profile, "ALL", "*"):
                    suppressed.add(str(item.get("kind") or ""))

    details = (data.get("ajustes_sugeridos") or {}).get("suppressed_details") or {}
    for kind, info in details.items():
        if isinstance(info, dict) and info.get("confirmed") is True:
            item_prof = str(info.get("profile") or "CUSTOM")
            if item_prof in (profile, "ALL", "*"):
                suppressed.add(str(kind))

    suppressed.discard("")
    return suppressed


def apply_calibration_to_issues(
    issues: list[dict[str, Any]],
    data: dict[str, Any],
    profile: str = "CUSTOM",
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Separa alertas em ``(active_issues, suppressed_issues)`` usando apenas supressões confirmadas."""
    suppressed_kinds = _active_suppressed_kinds(data or {}, profile)
    active_issues: list[dict[str, Any]] = []
    suppressed_issues: list[dict[str, Any]] = []
    for issue in issues:
        kind = str(issue.get("kind", "") if hasattr(issue, "get") else "")
        if kind in suppressed_kinds:
            suppressed_issues.append(issue)
        else:
            active_issues.append(issue)
    return active_issues, suppressed_issues


def apply_calibration_to_thresholds(
    thresholds: dict[str, Any],
    data: dict[str, Any],
    profile: str = "CUSTOM",
) -> dict[str, Any]:
    """Aplica somente limiares com ``confirmed=True`` para o perfil informado."""
    result = dict(thresholds)
    if not isinstance(data, dict):
        return result

    def _apply_mapping(mapping: dict[str, Any], enforce_profile: bool) -> None:
        for metric_name, entry in mapping.items():
            if not isinstance(entry, dict):
                continue
            if entry.get("confirmed") is not True:
                continue
            entry_profile = str(entry.get("profile") or "CUSTOM")
            if enforce_profile and entry_profile not in (profile, "ALL", "*"):
                continue
            if _is_finite_number(entry.get("value")):
                result[metric_name] = float(entry["value"])

    _apply_mapping(data.get("thresholds") or {}, enforce_profile=True)
    by_profile = (data.get("thresholds_by_profile") or {}).get(profile) or {}
    _apply_mapping(by_profile, enforce_profile=False)
    suggested_thresholds = (data.get("ajustes_sugeridos") or {}).get("thresholds") or {}
    _apply_mapping(suggested_thresholds, enforce_profile=True)
    return result


def import_verdict_file(cal_path: str, verdict_json_path: str) -> dict[str, Any]:
    """Importa vereditos exportados da página HTML5 (``veredito.json``) para ``cal_path``."""
    cal_data = load_calibration(cal_path)
    with open(verdict_json_path, "r", encoding="utf-8") as handle:
        payload = json.load(handle)

    default_profile = "CUSTOM"
    default_action = ""
    entries: list[dict[str, Any]] = []

    if isinstance(payload, list):
        entries = [item for item in payload if isinstance(item, dict)]
    elif isinstance(payload, dict):
        default_profile = str(payload.get("profile") or "CUSTOM")
        default_action = str(payload.get("action") or "")
        raw_entries = payload.get("vereditos")
        if isinstance(raw_entries, list):
            entries = [item for item in raw_entries if isinstance(item, dict)]
        elif payload.get("candidate_verdict") in VALID_VERDICTS:
            entries = [
                {
                    "issue_kind": "CANDIDATA",
                    "verdict": payload["candidate_verdict"],
                    "profile": default_profile,
                    "note": str(payload.get("candidate_note") or ""),
                    "action": default_action,
                }
            ]
    else:
        raise ValueError("Formato de arquivo de veredito inválido.")

    for entry in entries:
        verdict = entry.get("verdict")
        if not verdict:
            continue
        metric_val = entry.get("metric_value")
        frame_val = entry.get("frame")
        record_verdict(
            cal_data,
            issue_kind=str(entry.get("issue_kind") or "CANDIDATA"),
            verdict=str(verdict),
            profile=str(entry.get("profile") or default_profile),
            metric_name=str(entry.get("metric_name") or ""),
            metric_value=None if metric_val is None else float(metric_val),
            note=str(entry.get("note") or ""),
            frame=None if frame_val is None else int(frame_val),
            action=str(entry.get("action") or default_action),
        )

    save_calibration(cal_path, cal_data)
    return cal_data
