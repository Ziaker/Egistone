"""Modelos de dados tipados do Motion Lens v1.0 com compatibilidade de dicionário."""
from __future__ import annotations

from dataclasses import dataclass, field
import hashlib
from typing import Any, Iterator


SEVERITY_HIGH = "ALTO"
SEVERITY_MEDIUM = "MEDIO"
SEVERITY_LOW = "BAIXO"
SEVERITY_INFO = "INFO"

CATEGORY_TIMING = "timing"
CATEGORY_ARCS_OVERLAP = "arcs_overlap"
CATEGORY_CONTACTS_WEIGHT = "contacts_weight"
CATEGORY_RIG_HYGIENE = "rig_hygiene"
CATEGORY_CONTRACT = "contract"
CATEGORY_COLOR = "color_rhythm"
CATEGORY_HANDOFF = "handoff"
CATEGORY_SCREEN = "screen_reading"
CATEGORY_SPIN = "spin"
CATEGORY_LANDING = "landing"       # nome do pilar Pouso no formato do prop-audit; a nota o guarda em CATEGORY_CONTACTS_WEIGHT

# Pilar sem dados não vale 100 nem 0: fica sem nota (None) e sai da média.
STATUS_EVALUATED = "AVALIADO"
STATUS_NOT_EVALUATED = "NAO_AVALIADO"
NOT_EVALUATED = STATUS_NOT_EVALUATED

CATEGORY_LABELS: dict[str, str] = {
    CATEGORY_TIMING: "Timing & Spacing",
    CATEGORY_ARCS_OVERLAP: "Arcos & Overlap",
    CATEGORY_CONTACTS_WEIGHT: "Contatos & Peso",
    CATEGORY_RIG_HYGIENE: "Higiene do Rig",
    CATEGORY_CONTRACT: "Contrato",
    CATEGORY_COLOR: "Cor & Ritmo",
    CATEGORY_HANDOFF: "Continuidade do gesto",
    CATEGORY_SCREEN: "Leitura na tela",
    CATEGORY_SPIN: "Giro",
    CATEGORY_LANDING: "Pouso",
}

# Num objeto arremessado os mesmos pilares falam de outra coisa.
PROFILE_LABELS: dict[str, dict[str, str]] = {
    "PROP_THROW": {
        CATEGORY_TIMING: "Ritmo",
        CATEGORY_ARCS_OVERLAP: "Trajetória",
        CATEGORY_CONTACTS_WEIGHT: "Pouso",
        CATEGORY_RIG_HYGIENE: "Higiene dos dados",
    },
}


def score_text(score: float | None, digits: int = 0) -> str:
    """Nota para mostrar. Sem dados não é 0 nem 100: é NAO_AVALIADO."""
    return NOT_EVALUATED if score is None else f"{float(score):.{digits}f}"


def _round_score(score: float | None) -> float | None:
    return None if score is None else round(float(score), 2)


def severity_from_score(score: float) -> str:
    if score >= 3.0:
        return SEVERITY_HIGH
    if score >= 1.5:
        return SEVERITY_MEDIUM
    if score >= 0.75:
        return SEVERITY_LOW
    return SEVERITY_INFO


def make_issue_id(kind: str, bone: str, frame: int, frame_end: int | None = None) -> str:
    end = frame if frame_end is None else frame_end
    raw = f"{kind}:{bone}:{frame}:{end}".encode("utf-8")
    return hashlib.blake2b(raw, digest_size=6).hexdigest()


class _DictCompatMixin:
    """Permite acesso legado via item['chave'], .get(), 'chave' in item e iteracao."""

    def to_dict(self) -> dict[str, Any]:
        raise NotImplementedError

    def __getitem__(self, key: str) -> Any:
        data = self._as_mapping()
        return data[key]

    def get(self, key: str, default: Any = None) -> Any:
        return self._as_mapping().get(key, default)

    def __contains__(self, key: object) -> bool:
        return key in self._as_mapping()

    def keys(self):
        return self._as_mapping().keys()

    def items(self):
        return self._as_mapping().items()

    def values(self):
        return self._as_mapping().values()

    def __iter__(self) -> Iterator[str]:
        return iter(self._as_mapping())

    def _as_mapping(self) -> dict[str, Any]:
        return self.to_dict()


@dataclass(slots=True)
class BoneRoleMatch(_DictCompatMixin):
    role: str
    bone_name: str
    confidence: float = 1.0
    source: str = "direct"
    control_bone: str | None = None

    def to_dict(self) -> dict[str, Any]:
        return {
            "role": self.role,
            "bone_name": self.bone_name,
            "confidence": round(float(self.confidence), 3),
            "source": self.source,
            "control_bone": self.control_bone or self.bone_name,
        }


@dataclass(slots=True)
class RigMap(_DictCompatMixin):
    armature_name: str
    rig_type: str = "custom"
    roles: dict[str, BoneRoleMatch] = field(default_factory=dict)
    chains: dict[str, list[str]] = field(default_factory=dict)
    missing_roles: list[str] = field(default_factory=list)

    def bone_for(self, role: str) -> str | None:
        match = self.roles.get(role)
        return match.bone_name if match else None

    def control_for(self, role: str) -> str | None:
        match = self.roles.get(role)
        if not match:
            return None
        return match.control_bone or match.bone_name

    def legacy_roles_dict(self) -> dict[str, str]:
        return {role: match.bone_name for role, match in self.roles.items()}

    def signature(self) -> str:
        items = sorted((role, m.bone_name, m.control_bone or m.bone_name) for role, m in self.roles.items())
        chains = sorted((k, tuple(v)) for k, v in self.chains.items())
        raw = repr((self.armature_name, self.rig_type, items, chains)).encode("utf-8")
        return hashlib.blake2b(raw, digest_size=8).hexdigest()

    def to_dict(self) -> dict[str, Any]:
        return {
            "armature_name": self.armature_name,
            "rig_type": self.rig_type,
            "roles": {r: m.to_dict() for r, m in self.roles.items()},
            "chains": {k: list(v) for k, v in self.chains.items()},
            "missing_roles": list(self.missing_roles),
        }


@dataclass(slots=True)
class Issue(_DictCompatMixin):
    frame: int
    kind: str
    bone: str
    score: float
    detail: str
    category: str = CATEGORY_TIMING
    frame_end: int | None = None
    severity: str = ""
    id: str = ""
    fix_ids: list[str] = field(default_factory=list)
    metadata: dict[str, Any] = field(default_factory=dict)

    def __post_init__(self) -> None:
        self.frame = int(self.frame)
        self.score = float(self.score)
        if self.frame_end is None:
            self.frame_end = self.frame
        else:
            self.frame_end = max(self.frame, int(self.frame_end))
        if not self.severity:
            self.severity = severity_from_score(self.score)
        if not self.id:
            self.id = make_issue_id(self.kind, self.bone, self.frame, self.frame_end)

    @property
    def frame_label(self) -> str:
        if self.frame_end and self.frame_end > self.frame:
            return f"f{self.frame}..{self.frame_end}"
        return f"f{self.frame}"

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "frame": self.frame,
            "frame_end": self.frame_end if self.frame_end is not None else self.frame,
            "kind": self.kind,
            "category": self.category,
            "bone": self.bone,
            "score": round(self.score, 4),
            "severity": self.severity,
            "detail": self.detail,
            "fix_ids": list(self.fix_ids),
            "metadata": dict(self.metadata),
        }


@dataclass(slots=True)
class CategoryScore(_DictCompatMixin):
    category: str
    label: str
    score: float | None
    weight: float
    issue_count: int = 0
    penalty: float = 0.0
    reason: str = ""

    @property
    def evaluated(self) -> bool:
        return self.score is not None

    @property
    def status(self) -> str:
        return STATUS_EVALUATED if self.evaluated else STATUS_NOT_EVALUATED

    @property
    def score_text(self) -> str:
        return score_text(self.score)

    def to_dict(self) -> dict[str, Any]:
        return {
            "category": self.category,
            "label": self.label,
            "status": self.status,
            "reason": self.reason,
            "score": _round_score(self.score),
            "weight": round(float(self.weight), 3),
            "issue_count": int(self.issue_count),
            "penalty": round(float(self.penalty), 4),
        }


@dataclass(slots=True)
class FixProposal(_DictCompatMixin):
    fix_id: str
    title: str
    description: str
    issue_id: str
    kind: str
    bone: str
    frame_start: int
    frame_end: int
    safe_auto: bool = True
    params: dict[str, Any] = field(default_factory=dict)

    def to_dict(self) -> dict[str, Any]:
        return {
            "fix_id": self.fix_id,
            "title": self.title,
            "description": self.description,
            "issue_id": self.issue_id,
            "kind": self.kind,
            "bone": self.bone,
            "frame_start": self.frame_start,
            "frame_end": self.frame_end,
            "safe_auto": self.safe_auto,
            "params": dict(self.params),
        }


@dataclass(slots=True)
class FixStepLog(_DictCompatMixin):
    step: int
    fix_id: str
    issue_id: str
    bone: str
    frame_range: tuple[int, int]
    score_before: float
    score_after: float
    accepted: bool
    reason: str

    def to_dict(self) -> dict[str, Any]:
        return {
            "step": self.step,
            "fix_id": self.fix_id,
            "issue_id": self.issue_id,
            "bone": self.bone,
            "frame_range": [self.frame_range[0], self.frame_range[1]],
            "score_before": round(self.score_before, 2),
            "score_after": round(self.score_after, 2),
            "accepted": self.accepted,
            "reason": self.reason,
        }


class ObjectPillars(dict):
    """Os pilares de um objeto. O Pouso responde pelos dois nomes que já teve, `contacts_weight` e `landing`, e aparece uma vez."""

    def __missing__(self, key):
        if key == CATEGORY_LANDING:
            return self[CATEGORY_CONTACTS_WEIGHT]
        raise KeyError(key)

    def __contains__(self, key) -> bool:
        return super().__contains__(CATEGORY_CONTACTS_WEIGHT if key == CATEGORY_LANDING else key)

    def get(self, key, default=None):
        return self[key] if key in self else default


@dataclass
class AnalysisResult(_DictCompatMixin):
    """Resultado completo da análise v1.0, 100% compatível com o dict legado de analyze_motion()."""

    armature: str
    action: str
    profile: str
    frames: list[int]
    fps: float
    rig_map: RigMap
    overall_score: float | None
    category_scores: dict[str, CategoryScore]
    issues: list[Issue]
    all_issues: list[Issue]
    issue_count_total: int
    positions: dict[str, list[Any]]
    rotations: dict[str, list[Any]]
    scales: dict[str, list[Any]]
    speed: dict[str, list[float]]
    acceleration: dict[str, list[float]]
    jerk: dict[str, list[float]]
    height: dict[str, list[float]]
    energy: list[float]
    center_of_mass: list[Any]
    support_distance: list[float | None]
    collision_distance: list[float | None]
    arc_curvature: dict[str, list[float]]
    chain_lags: dict[str, dict[str, Any]]
    angles: dict[str, list[float | None]]
    mesh_min_z: list[float | None]
    contacts: dict[str, Any]
    contract: dict[str, Any]
    extra_bones: dict[str, str]
    color_analysis: dict[str, Any] = field(default_factory=dict)
    cache_stats: dict[str, Any] = field(default_factory=dict)
    target: dict[str, Any] = field(default_factory=dict)
    coverage: dict[str, Any] = field(default_factory=dict)
    throw: dict[str, Any] = field(default_factory=dict)
    prop: dict[str, Any] = field(default_factory=dict)
    schema: str = "arenamon.motion-lens-analysis/1.1"
    _legacy_cache: dict[str, Any] | None = field(default=None, repr=False)

    @property
    def roles(self) -> dict[str, str]:
        return self.rig_map.legacy_roles_dict()

    @property
    def missing_roles(self) -> list[str]:
        return list(self.rig_map.missing_roles)

    @property
    def score_text(self) -> str:
        return score_text(self.overall_score, 1)

    @property
    def counts(self) -> tuple[int, int]:
        """(alertas, avisos): o aviso (INFO) informa e não pesa na nota, então não conta como alerta."""
        notices = sum(1 for issue in self.all_issues if issue.severity == SEVERITY_INFO)
        return self.issue_count_total - notices, notices

    @property
    def count_text(self) -> str:
        alerts, notices = self.counts
        text = f"{alerts} alerta{'' if alerts == 1 else 's'}"
        return text + (f", {notices} aviso{'' if notices == 1 else 's'}" if notices else "")

    def _as_mapping(self) -> dict[str, Any]:
        if self._legacy_cache is None:
            self._legacy_cache = {
                "schema": self.schema,
                "armature": self.armature,
                "action": self.action,
                "profile": self.profile,
                "frames": self.frames,
                "fps": self.fps,
                "roles": self.roles,
                "rig_map": self.rig_map.to_dict(),
                "missing_roles": self.missing_roles,
                "extra_bones": self.extra_bones,
                "overall_score": _round_score(self.overall_score),
                "category_scores": type(self.category_scores)({k: v.to_dict() for k, v in self.category_scores.items()}),
                "positions": self.positions,
                "rotations": self.rotations,
                "scales": self.scales,
                "speed": self.speed,
                "acceleration": self.acceleration,
                "jerk": self.jerk,
                "height": self.height,
                "energy": self.energy,
                "center_of_mass": self.center_of_mass,
                "support_distance": self.support_distance,
                "collision_distance": self.collision_distance,
                "arc_curvature": self.arc_curvature,
                "chain_lags": self.chain_lags,
                "angles": self.angles,
                "mesh_min_z": self.mesh_min_z,
                "contacts": self.contacts,
                "contract": self.contract,
                "color_analysis": self.color_analysis,
                "issues": self.issues,
                "all_issues": self.all_issues,
                "issue_count_total": self.issue_count_total,
                "cache_stats": self.cache_stats,
                "target": self.target,
                "coverage": self.coverage,
                "throw": self.throw,
                "prop": self.prop,
            }
        return self._legacy_cache

    def to_dict(self) -> dict[str, Any]:
        return self._as_mapping()

    def to_json_dict(self) -> dict[str, Any]:
        """Serialização JSON pura (sem objetos Vector/Quaternion do mathutils)."""
        return {
            "schema": self.schema,
            "armature": self.armature,
            "action": self.action,
            "profile": self.profile,
            "frames": list(self.frames),
            "fps": round(float(self.fps), 4),
            "rig_map": self.rig_map.to_dict(),
            "roles": self.roles,
            "missing_roles": self.missing_roles,
            "extra_bones": dict(self.extra_bones),
            "target": dict(self.target),
            "coverage": dict(self.coverage),
            "overall_score": _round_score(self.overall_score),
            "category_scores": {k: v.to_dict() for k, v in self.category_scores.items()},
            "speed": {k: [round(float(x), 5) for x in v] for k, v in self.speed.items()},
            "acceleration": {k: [round(float(x), 5) for x in v] for k, v in self.acceleration.items()},
            "jerk": {k: [round(float(x), 5) for x in v] for k, v in self.jerk.items()},
            "height": {k: [round(float(x), 5) for x in v] for k, v in self.height.items()},
            "energy": [round(float(x), 5) for x in self.energy],
            "support_distance": [None if x is None else round(float(x), 5) for x in self.support_distance],
            "collision_distance": [None if x is None else round(float(x), 5) for x in self.collision_distance],
            "arc_curvature": {k: [round(float(x), 3) for x in v] for k, v in self.arc_curvature.items()},
            "chain_lags": self.chain_lags,
            "angles": {
                k: [None if x is None else round(float(x), 2) for x in v]
                for k, v in self.angles.items()
            },
            "mesh_min_z": [None if x is None else round(float(x), 5) for x in self.mesh_min_z],
            "contacts": self.contacts,
            "contract": self.contract,
            "color_analysis": {k: v for k, v in self.color_analysis.items() if not k.startswith("_")},
            "issues": [issue.to_dict() for issue in self.issues],
            "all_issues": [issue.to_dict() for issue in self.all_issues],
            "issue_count_total": self.issue_count_total,
            "cache_stats": dict(self.cache_stats),
            "throw": self.throw,
        }
