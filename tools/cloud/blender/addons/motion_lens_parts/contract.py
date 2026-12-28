"""Motor declarativo de verificação de contratos de animação e persistência de perfis."""
from __future__ import annotations

import json
import os
from typing import Any

import bpy

from .common import PROFILE_KEYS, _context, _ensure_output_dir


# O que check_contract sabe conferir num personagem; a nota minima fica com quem calcula a nota
CONTRACT_KEYS = ("frame_start", "frame_end", "frame_count", "windows", "contact_window", "max_slide", "loop_tolerance", "min_overall_score")


def _load_json_value(value: Any) -> dict[str, Any]:
    if not value:
        return {}
    if isinstance(value, dict):
        return value
    raw = str(value).strip()
    if not raw:
        return {}
    path = bpy.path.abspath(raw)
    inline = not os.path.isfile(path)
    if inline and raw[0] not in "{[":
        raise ValueError(f"O arquivo '{path}' nao existe")
    try:
        if inline:
            parsed = json.loads(raw)
        else:
            with open(path, "r", encoding="utf-8-sig") as handle:       # o Bloco de Notas pode gravar com BOM
                parsed = json.load(handle)
    except ValueError as exc:
        raise ValueError(f"{'O texto' if inline else path} nao e JSON valido: {exc}") from exc
    if not isinstance(parsed, dict):
        raise ValueError("Esperado objeto JSON ou caminho para JSON")
    return parsed


def load_contract(scene, value: Any = None) -> dict[str, Any]:
    raw = value if value is not None else getattr(scene, "motion_lens_contract", "")
    return _load_json_value(raw)


def _extract_scale_xyz(item: Any) -> tuple[float, float, float]:
    if hasattr(item, "x") and hasattr(item, "y") and hasattr(item, "z"):
        return float(item.x), float(item.y), float(item.z)
    return float(item[0]), float(item[1]), float(item[2])


def _check_frame_bounds(frames: list[int], contract: dict[str, Any], violations: list[str], checked: list[str]) -> None:
    expected_start = contract.get("frame_start")
    expected_end = contract.get("frame_end")
    expected_count = contract.get("frame_count")
    checked += [key for key in ("frame_start", "frame_end", "frame_count") if contract.get(key) is not None]
    if expected_start is not None and frames[0] != int(expected_start):
        violations.append(f"Inicio {frames[0]}; esperado {int(expected_start)}")
    if expected_end is not None and frames[-1] != int(expected_end):
        violations.append(f"Fim {frames[-1]}; esperado {int(expected_end)}")
    if expected_count is not None and len(frames) != int(expected_count):
        violations.append(f"Duracao {len(frames)} frames; esperado {int(expected_count)}")


def _check_declared_windows(
    frames: list[int],
    windows: dict[str, Any],
    violations: list[str],
    notes: list[str],
    checked: list[str],
) -> dict[str, set[int]]:
    resolved_sets: dict[str, set[int]] = {}
    for name, spec in windows.items():
        if isinstance(spec, (list, tuple)) and len(spec) == 2 and None not in spec:
            start, end = int(spec[0]), int(spec[1])
            checked.append(f"windows.{name}")
            if start < frames[0] or end > frames[-1] or end < start:
                violations.append(f"Janela {name} invalida: {spec}")
            else:
                resolved_sets[name] = set(range(start, end + 1))
            continue
        if not isinstance(spec, dict):
            notes.append(f"Janela {name} nao possui formato verificavel")
            continue
        start, end, duration = spec.get("start"), spec.get("end"), spec.get("duration")
        if start is not None and end is not None:
            s_i, e_i = int(start), int(end)
            checked.append(f"windows.{name}")
            if s_i < frames[0] or e_i > frames[-1] or e_i < s_i:
                violations.append(f"Janela {name} fora do intervalo da action: {s_i}..{e_i}")
            else:
                resolved_sets[name] = set(range(s_i, e_i + 1))
            if duration is not None:
                actual = e_i - s_i + 1
                if actual != int(duration):
                    violations.append(f"Janela {name} tem {actual} frames; contrato pede {int(duration)}")
        elif duration is not None:
            notes.append(f"{name} pede {duration} frames, mas nao declara onde a janela comeca")
    return resolved_sets


def _check_contact_rules(
    analysis: dict[str, Any],
    contract: dict[str, Any],
    windows: dict[str, Any],
    violations: list[str],
    notes: list[str],
    checked: list[str],
) -> None:
    contact_spec = windows.get("contact") or contract.get("contact_window")
    if not contact_spec:
        return

    target_bones: list[str] = []
    bounds: tuple[int, int] | None = None
    if isinstance(contact_spec, dict):
        if contact_spec.get("start") is not None and contact_spec.get("end") is not None:
            bounds = (int(contact_spec["start"]), int(contact_spec["end"]))
        if contact_spec.get("bones"):
            target_bones = list(contact_spec["bones"])
        elif contact_spec.get("bone"):
            target_bones = [str(contact_spec["bone"])]
    elif isinstance(contact_spec, (list, tuple)) and len(contact_spec) == 2 and None not in contact_spec:
        bounds = (int(contact_spec[0]), int(contact_spec[1]))

    if bounds is None:
        return

    allowed = set(range(bounds[0], bounds[1] + 1))
    contacts = analysis.get("contacts", {})

    if target_bones:
        # Contato explícito por osso (pés ou efetores de mão com pico/parada na janela)
        frames = analysis["frames"]
        speed_map = analysis.get("speed", {})
        for role in target_bones:
            if role in contacts:
                checked.append(f"contact.{role}")
                if not allowed.intersection(contacts[role].get("frames", ())):
                    violations.append(f"Nenhum contato de {role} detectado na janela {bounds[0]}..{bounds[1]}")
            elif role in speed_map:
                vals = speed_map[role]
                peak_i = max(range(len(vals)), key=vals.__getitem__) if vals else 0
                if frames[peak_i] not in allowed:
                    notes.append(f"Pico cinematico de {role} ocorreu em f{frames[peak_i]} (janela declarada {bounds[0]}..{bounds[1]}).")
            else:
                violations.append(f"Contato de {role}: nao ha dados desse osso; use o nome do papel, como LeftFoot, de um osso que o rig tenha")
    else:
        actual = set()
        for info in contacts.values():
            actual.update(info.get("frames", ()))
        if not actual:
            notes.append(f"Nenhum pe tocou o chao na animacao: a janela de contato {bounds[0]}..{bounds[1]} nao foi conferida")
        else:
            checked.append("contact")
        if actual and not (actual & allowed):
            violations.append(f"Nenhum contato de pe detectado na janela {bounds[0]}..{bounds[1]}")
        notes.append("Contato narrativo/impacto de mao exige papel de osso explicito; contato dos pes foi verificado separadamente.")


def _check_scale_deformation_windows(
    analysis: dict[str, Any],
    windows: dict[str, Any],
    violations: list[str],
    notes: list[str],
) -> dict[str, set[int]]:
    """Valida deformações de smear/stretch dentro e fora das janelas declaradas."""
    frames: list[int] = analysis["frames"]
    scales: dict[str, list[Any]] = analysis.get("scales", {})
    deform_names = ("smear", "stretch")

    # Mapa de todos os frames permitidos por osso somando janelas adjacentes de deformação
    allowed_by_bone: dict[str, set[int]] = {}
    for wname in deform_names:
        spec = windows.get(wname)
        if isinstance(spec, dict) and spec.get("start") is not None and spec.get("end") is not None:
            wset = set(range(int(spec["start"]), int(spec["end"]) + 1))
            for role in spec.get("bones") or ():
                allowed_by_bone.setdefault(role, set()).update(wset)

    for wname in deform_names:
        if wname not in windows:
            continue
        notes.append(f"A duracao de {wname} e verificavel; a intencao visual ainda exige aprovacao humana.")
        spec = windows[wname]
        if not (isinstance(spec, dict) and spec.get("start") is not None and spec.get("end") is not None):
            continue

        allowed = sorted(range(int(spec["start"]), int(spec["end"]) + 1))
        allowed_set = set(allowed)
        tolerance = float(spec.get("scale_tolerance", 0.02))
        min_dev = float(spec.get("min_deviation", 0.05))
        edge_exempt = max(0, int(spec.get("edge_exempt", 0)))
        exempt_frames = set(allowed[:edge_exempt] + allowed[max(0, len(allowed) - edge_exempt):]) if edge_exempt else set()

        declared_bones = spec.get("bones") or []
        if not declared_bones:
            notes.append(f"NAO VERIFICADO: {wname} nao declara 'bones'; a deformacao dentro/fora da janela nao foi checada")
            continue

        for role in declared_bones:
            values = scales.get(role, [])
            if not values:
                violations.append(f"{wname}: sem dados de escala para {role} (papel de osso ausente?)")
                continue

            missing_deform = []
            leaked_frame = None
            union_allowed = allowed_by_bone.get(role, allowed_set)

            for idx, sc_val in enumerate(values):
                frame = frames[idx]
                sx, sy, sz = _extract_scale_xyz(sc_val)
                deviation = max(abs(sx - 1.0), abs(sy - 1.0), abs(sz - 1.0))
                if frame in allowed_set and frame not in exempt_frames and deviation < min_dev:
                    missing_deform.append(frame)
                if frame not in union_allowed and deviation > tolerance and leaked_frame is None:
                    leaked_frame = frame

            if missing_deform:
                joined = ",".join(str(f) for f in missing_deform)
                violations.append(f"{wname}: {role} sem deformacao (desvio < {min_dev}) dentro da janela em f{joined}")
            if leaked_frame is not None:
                violations.append(f"{wname}: {role} permanece escalado fora da janela em f{leaked_frame}")

    return allowed_by_bone


def _check_quality_thresholds(
    analysis: dict[str, Any],
    contract: dict[str, Any],
    violations: list[str],
    checked: list[str],
) -> None:
    max_slide = contract.get("max_slide")
    if max_slide is not None:
        limit = float(max_slide)
        for foot, info in analysis.get("contacts", {}).items():
            checked.append(f"max_slide.{foot}")
            actual = float(info.get("max_step_slide", 0.0))
            if actual > limit:
                violations.append(f"{foot}: slide maximo {actual:.3f} m excede limite do contrato ({limit:.3f} m)")

    loop_tol = contract.get("loop_tolerance")
    if loop_tol is not None:
        tol = float(loop_tol)
        positions = analysis.get("positions", {})
        for role in ("Hips", "Head", "LeftFoot", "RightFoot", "LeftHand", "RightHand"):
            pts = positions.get(role)
            if pts and len(pts) >= 2:
                checked.append(f"loop_tolerance.{role}")
                p0, p1 = pts[0], pts[-1]
                dx = float(p1.x - p0.x) if hasattr(p1, "x") else float(p1[0] - p0[0])
                dy = float(p1.y - p0.y) if hasattr(p1, "y") else float(p1[1] - p0[1])
                dz = float(p1.z - p0.z) if hasattr(p1, "z") else float(p1[2] - p0[2])
                gap = (dx * dx + dy * dy + dz * dz) ** 0.5
                if gap > tol:
                    violations.append(f"Loop quebrado em {role}: inicio/fim distam {gap:.3f} m (limite {tol:.3f} m)")


def get_allowed_scale_frames_by_bone(contract: dict[str, Any]) -> dict[str, set[int]]:
    """Retorna os frames em que cada osso tem permissão contratual para desviar da escala 1.0."""
    if not contract:
        return {}
    windows = contract.get("windows", {})
    allowed: dict[str, set[int]] = {}
    for wname in ("smear", "stretch"):
        spec = windows.get(wname)
        if isinstance(spec, dict) and spec.get("start") is not None and spec.get("end") is not None:
            fset = set(range(int(spec["start"]), int(spec["end"]) + 1))
            for role in spec.get("bones") or ():
                allowed.setdefault(str(role), set()).update(fset)
    return allowed


def check_contract(analysis: dict[str, Any], contract: dict[str, Any]) -> dict[str, Any]:
    """Verifica regras objetivas declaradas no contrato JSON. `checked`: as que havia como conferir, cumpridas ou nao."""
    if not contract:
        return {"violations": [], "notes": ["Nenhum contrato carregado."], "checked": []}

    frames = analysis["frames"]
    violations: list[str] = []
    notes = [f"Chave de contrato sem efeito em personagem: {key}" for key in contract if key not in CONTRACT_KEYS]
    checked: list[str] = []

    _check_frame_bounds(frames, contract, violations, checked)
    windows = contract.get("windows", {})
    if isinstance(windows, dict):
        _check_declared_windows(frames, windows, violations, notes, checked)
        _check_contact_rules(analysis, contract, windows, violations, notes, checked)
        _check_scale_deformation_windows(analysis, windows, violations, notes)
    else:
        _check_contact_rules(analysis, contract, {}, violations, notes, checked)

    _check_quality_thresholds(analysis, contract, violations, checked)
    return {"violations": violations, "notes": notes, "checked": checked}


def save_profile(context=None, path=None):
    context = _context(context)
    scene = context.scene
    path = bpy.path.abspath(
        path
        or scene.motion_lens_profile_path
        or os.path.join(_ensure_output_dir(scene), "motion_lens_profile.json")
    )
    payload = {key: getattr(scene, key) for key in PROFILE_KEYS if hasattr(scene, key)}
    payload["schema"] = 2
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(payload, handle, ensure_ascii=False, indent=2)
    return path


def load_profile(context=None, path=None):
    context = _context(context)
    scene = context.scene
    path = bpy.path.abspath(
        path
        or scene.motion_lens_profile_path
        or os.path.join(_ensure_output_dir(scene), "motion_lens_profile.json")
    )
    if not os.path.isfile(path):
        raise RuntimeError(f"Nao ha perfil em {path}: salve um antes de carregar")
    with open(path, "r", encoding="utf-8") as handle:
        payload = json.load(handle)
    before: dict[str, Any] = {}
    for key in PROFILE_KEYS:
        if key in payload and hasattr(scene, key):
            before[key] = getattr(scene, key)
            try:
                setattr(scene, key, payload[key])
            except (TypeError, ValueError) as exc:
                for name, value in before.items():
                    setattr(scene, name, value)
                raise ValueError(f"{path}: o valor de {key} nao serve ({payload[key]!r}), e nada do perfil foi carregado") from exc
    return path
