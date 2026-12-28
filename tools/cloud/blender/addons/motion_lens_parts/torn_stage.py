"""A cena como a câmera a vê, para o smear rasgado: que objetos formam cada parte, em que quadros aparecem e por onde andam na tela.

Aqui só se lê. Quem cria e apaga coisas na cena é `torn_smear.py`.
"""
from __future__ import annotations

from dataclasses import dataclass, field
import math
from typing import Any

import bpy
import numpy as np

from .common import _meshes_of, _parse_mapping, _resolve_bone
from .rig_resolver import resolve_rig
from .smear.sweep import TICK, Path
from .throw.blender_io import _clips, _curves_of, _motion_curves

SAMPLES = 6                         # leituras do caminho por tique
GRIPS = ("CHILD_OF", "COPY_TRANSFORMS", "COPY_LOCATION", "ARMATURE")        # restrições que fazem um objeto andar com o alvo delas
ENDLESS = ("CYCLES", "NOISE", "GENERATOR", "FNGENERATOR")                  # modificadores de curva que seguem mexendo depois da última chave
OWN = "ML_Smear"                    # camada de UV ou de cor da lasca quando cada objeto da parte usa no render uma de nome diferente


# ---------------------------------------------------------------------------------------------------- câmera

@dataclass
class View:
    """A câmera de um quadro. `flat` leva do mundo para a tela, com a distância na terceira coluna; `world` traz de volta."""

    origin: np.ndarray
    right: np.ndarray
    up: np.ndarray
    forward: np.ndarray
    persp: bool
    near: float = -math.inf                                    # o que chega mais perto que isto a câmera não mostra

    def flat(self, points):
        rel = points - self.origin
        depth = rel @ self.forward
        near = np.maximum(depth, 1e-6) if self.persp else 1.0
        return np.stack((rel @ self.right / near, rel @ self.up / near, depth), -1)

    def world(self, flat):
        x, y, depth = np.moveaxis(flat, -1, 0)
        wide = depth if self.persp else 1.0
        return self.origin + (x * wide)[..., None] * self.right + (y * wide)[..., None] * self.up + depth[..., None] * self.forward


def _view(scene, depsgraph) -> View:
    cam = scene.camera
    if cam is None:                 # sem câmera, a vista de frente do Blender
        return View(np.zeros(3), np.array((1.0, 0, 0)), np.array((0, 0, 1.0)), np.array((0, 1.0, 0)), False)
    m = np.array(cam.evaluated_get(depsgraph).matrix_world, dtype=float)
    axes = m[:3, :3] / np.linalg.norm(m[:3, :3], axis=0)
    persp = cam.data.type != 'ORTHO'
    return View(m[:3, 3], axes[:, 0], axes[:, 1], -axes[:, 2], persp, max(cam.data.clip_start, 1e-4) if persp else -math.inf)


# ---------------------------------------------------------------------------------------------------- as partes

@dataclass
class Piece:
    """Um objeto dentro de uma parte. Daqui para baixo de `held`, tudo é da malha com os modificadores e sai de `read_meshes`."""

    ob: Any
    chosen: list[int] | None = None                            # os vértices da malha original que entram; None: todos
    other: list[int] | None = None                             # os que o modificador Mirror traz do outro lado
    held: bool = False                                         # preso por restrição: em parte dos quadros pode estar solto
    group: str = ""                                            # o grupo de vértices que o Mask dele usa
    count: int = 0
    verts: np.ndarray | None = None                            # os vértices das faces da parte
    tris: np.ndarray | None = None                             # em posições de `verts`
    slot: np.ndarray | None = None                             # por triângulo, o material
    side: np.ndarray | None = None                             # por triângulo: 0 aparece dos dois lados; ±1, só com os cantos nesse sentido
    materials: list[Any] = field(default_factory=list)
    layers: dict[tuple[str, str], np.ndarray] = field(default_factory=dict)       # (tipo, nome) de UV e cor pintada: triângulo, canto, valores
    shown: dict[str, str | None] = field(default_factory=dict)                    # por tipo, a camada que o render usa

    @property
    def whole(self) -> bool:
        """Se o objeto entra inteiro, com o que os modificadores criam."""
        return self.chosen is None and self.other is None


@dataclass
class Part:
    """Um pedaço do desenho que borra junto: as faces de um ou mais ossos e dos filhos deles, ou um objeto inteiro. Os vetores juntam os pedaços."""

    name: str
    root: Any                                                  # a Armature ou o objeto que move a parte
    bones: set[str] | None                                     # os ossos dela; None: tudo o que anda com o objeto
    pieces: list[Piece]
    group: str = ""                                            # o grupo de vértices que marca, em cada malha com pesos, as faces dela
    names: tuple[str, ...] = ()                                # numa união de `Stage.union`, as partes que andam juntas; senão, só ela
    tris: np.ndarray | None = None
    tri_mat: np.ndarray | None = None
    side: np.ndarray | None = None
    materials: list[Any] = field(default_factory=list)
    layers: dict[tuple[str, str], np.ndarray] = field(default_factory=dict)
    shown: dict[str, str | None] = field(default_factory=dict)

    def __post_init__(self):
        self.names = self.names or (self.name,)


def find_parts(context, target, asked: list[tuple[str, list[str]]]) -> tuple[list[Part], list[str]]:
    """As partes pedidas e os ossos que faltam ou não têm malha."""
    ob, seen = target.obj, {o for layer in shown_layers(context.view_layer) for o in layer.collection.objects}
    shows = lambda o: o in seen and o.visible_camera and not o.get("motion_lens_generated") and (not o.hide_render or _varies(o, "hide_render"))
    hung = [o for o in carried(ob) if shows(o)]
    if ob.type != 'ARMATURE':
        pieces = [Piece(o, held=o != ob and _gripped(o, ob)) for o in ([ob] if ob.type == 'MESH' and shows(ob) else []) + hung]
        if not pieces:
            raise RuntimeError(f"'{ob.name}' ({ob.type}) nao tem malha para borrar, ou ela esta escondida no render")
        return [Part(ob.name, ob, None, _local(pieces))], []
    mapping = _parse_mapping(context.scene.motion_lens_bone_map)
    rig_map, missing, found = resolve_rig(ob, mapping), [], {}
    for name, roles in asked:
        bones = [(role, _resolve_bone(ob, role, mapping, rig_map=rig_map)) for role in roles]
        missing += [role for role, bone in bones if bone is None]
        found[name] = [bone.name for _role, bone in bones if bone is not None]
    parts, worn = [], [o for o in _meshes_of(ob) if shows(o)]
    for name, bones in found.items():
        if not bones:
            continue
        names = set().union(*(_subtree(ob, b) for b in bones))
        for other in (b for key, others in found.items() if key != name for b in others):       # um filho pedido à parte borra sozinho
            if other in names and other not in bones:
                names -= _subtree(ob, other)
        pieces = [Piece(o, held=_gripped(o, ob)) for o in hung if _reaches(o, ob, names)]
        flipped = {bpy.utils.flip_name(n) for n in names}
        for o in (m for m in worn if m not in [p.ob for p in pieces]):
            verts, other = _inside(o, names, ob.data.bones), None
            if flipped != names and any(m.type == 'MIRROR' and m.use_mirror_vertex_groups for m in o.modifiers):
                other = _inside(o, flipped, ob.data.bones)                   # o outro lado, que o Mirror traz para cá
            if verts or other:
                pieces.append(Piece(o, verts, other))
        if pieces:
            parts.append(Part(name, ob, names, _local(pieces)))
        else:
            missing.append(name)
    return parts, missing


def bones_with_mesh(arm) -> list[str]:
    """Os ossos que movem alguma malha, para quem precisa escolher."""
    used = {g.name for ob in _meshes_of(arm) for g in ob.vertex_groups} | {bone for ob in carried(arm) for who, bone in _carriers(ob) if who == arm}
    return [b.name for b in arm.data.bones if b.name in used]


def _local(pieces: list[Piece]) -> list[Piece]:
    for ob in (p.ob for p in pieces):
        if ob.library or ob.data.library:
            raise RuntimeError(f"'{ob.name}' vem de outro arquivo e nao pode receber o smear: torne-o local")
        if ob.mode == 'EDIT':
            raise RuntimeError(f"'{ob.name}' esta em modo de edicao: saia dele antes de criar o smear")
    return pieces


def _subtree(arm, bone: str) -> set[str]:
    root = arm.data.bones[bone]
    return {root.name, *(b.name for b in root.children_recursive)}


def _inside(ob, names: set[str], every) -> list[int]:
    """Os vértices que seguem estes ossos mais do que todos os outros juntos."""
    mine = {g.index for g in ob.vertex_groups if g.name in names}
    hold = {g.index for g in ob.vertex_groups if g.name in every}
    out = []
    for v in ob.data.vertices if mine else ():
        weight = sum(g.weight for g in v.groups if g.group in mine)
        if weight > 0 and weight > 0.5 * sum(g.weight for g in v.groups if g.group in hold):
            out.append(v.index)
    return out


# ---------------------------------------------------------------------------------------------------- o que aparece e quem leva quem

def shown_layers(view_layer):
    """As coleções que o render mostra nesta camada. A desligada no render leva as filhas junto; a excluída da camada, só o que está nela."""
    left = [(view_layer.layer_collection, False)]
    while left:
        layer, off = left.pop()
        off = off or layer.collection.hide_render
        if not off and not layer.exclude:
            yield layer
        left += [(child, off) for child in layer.children]


def _varies(ob, prop: str) -> bool:
    """Se uma chave, uma faixa da NLA ou um driver mexe nesta propriedade do objeto."""
    ad = ob.animation_data
    return ad is not None and (any(d.data_path == prop for d in ad.drivers) or bool(_curves_of(ob, lambda path: path == prop)))


def _ends(con) -> list[tuple[Any, str, float]]:
    """(objeto, osso, peso) de cada alvo da restrição."""
    if con.type == 'ARMATURE':
        return [(t.target, t.subtarget, t.weight) for t in con.targets]
    return [(con.target, con.subtarget, 1.0)]


def _parent(ob) -> tuple[Any, str]:
    return ob.parent, ob.parent_bone if ob.parent_type == 'BONE' else ""


def _carriers(ob) -> list[tuple[Any, str]]:
    """Quem pode levar este objeto, em algum quadro: o pai e os alvos das restrições que prendem."""
    return [_parent(ob), *((who, bone) for con in ob.constraints if con.type in GRIPS for who, bone, _weight in _ends(con))]


def _reaches(ob, root, bones: set[str] | None, passed=()) -> bool:
    """Se algum caminho, de pai em pai ou de restrição em restrição, leva este objeto a `root` por um destes ossos."""
    for who, bone in _carriers(ob):
        if who == root and (bones is None or bone in bones):
            return True
        if who not in (None, root, ob, *passed) and _reaches(who, root, bones, (*passed, ob)):
            return True
    return False


def _gripped(ob, root) -> bool:
    """Se há restrição no caminho até `root`: aí quem leva o objeto pode mudar de um quadro para outro."""
    left, seen = [ob], {root, None}
    while left:
        ob = left.pop()
        if ob not in seen:
            seen.add(ob)
            if any(con.type in GRIPS for con in ob.constraints):
                return True
            left.append(ob.parent)
    return False


def _hangs(ob, root, bones: set[str] | None, depsgraph) -> bool:
    """Se é um destes ossos que leva o objeto agora. A última restrição com mais de meia influência manda; sem nenhuma, vale o pai."""
    for _step in range(32):
        who, bone = _parent(ob)
        for con in ob.evaluated_get(depsgraph).constraints:
            if con.type in GRIPS and not con.mute and con.influence > 0.5:
                ends = [end for end in _ends(con) if end[0] is not None]
                if ends:
                    end, bone, _weight = max(ends, key=lambda e: e[2])
                    who = end.original
        if who is None or who == root:
            return who is not None and (bones is None or bone in bones)
        ob = who
    return False


def carried(root) -> list[Any]:
    """As malhas que andam com este objeto sem serem deformadas por ele: filhas, netas e as presas por restrição."""
    out = [o for o in root.children_recursive if o.type == 'MESH']
    return out + [o for o in bpy.data.objects if o.type == 'MESH' and o != root and o not in out and _reaches(o, root, None)]


def family(root) -> set[Any]:
    """Todas as malhas que podem entrar no smear deste alvo."""
    return {root, *carried(root), *(_meshes_of(root) if root.type == 'ARMATURE' else ())}


def interval(scene, ob, parts: list[Part]) -> tuple[int, int]:
    """Do primeiro ao último quadro em que algo leva o alvo: a Action dele, as faixas da NLA, quem o carrega e quem puxa os ossos das partes. Uma
    curva que não para na última chave, ou um driver que lê o quadro, vai até onde a cena vai. Sem curva nenhuma, vale o intervalo da cena."""
    data, bones = ob.animation_data, {None}
    for part in (p for p in parts if p.bones):
        for bone in (ob.pose.bones[name] for name in part.bones):
            if bone.constraints or bone.parent is None or bone.parent.name not in part.bones:
                bones.add(bone.name)
    clocks: list[Any] = []
    curves = _curves_of(ob, lambda path: True) + [c for bone in bones for c in _motion_curves(ob, bone, clocks)]
    if data is not None and data.use_tweak_mode:                            # a Action em ajuste toca no tempo da faixa, e não no dela
        played = {(strip.frame_start, strip.frame_end) for track in data.nla_tracks for strip in _clips(track.strips)}
        curves = [c for c in curves if c.curve.id_data != data.action or c.span in played]
    spots = [x for c in curves for x in c.span]
    if not spots or round(min(spots)) == round(max(spots)):
        return scene.frame_start, scene.frame_end
    if clocks or any(_endless(c) for c in curves):
        spots += [scene.frame_start, scene.frame_end]
    return round(min(spots)), round(max(spots))


def _endless(timed) -> bool:
    """Se a curva segue mexendo depois da última chave: a que se repete e a que sai em linha reta."""
    curve = timed.curve
    if any(m.type in ENDLESS and not m.mute and not m.use_restricted_range for m in curve.modifiers):
        return True
    return curve.extrapolation == 'LINEAR' and len(curve.keyframe_points) > 0 and any(abs(_slope(curve, k, way)) > 1e-6 for k, way in ((0, -1), (-1, 1)))


def _slope(curve, k: int, way: int) -> float:
    """Quanto a curva anda por quadro para fora da primeira chave (-1) ou da última (1)."""
    at = curve.keyframe_points[k].co[0]
    return curve.evaluate(at + way) - curve.evaluate(at)


# ---------------------------------------------------------------------------------------------------- as malhas

def _off(ob, when: str = "") -> RuntimeError:
    return RuntimeError(f"'{ob.name}' esta desligado na vista{when} e aparece no render: o Blender nao calcula a pose dele, ligue-o antes de criar o smear")


def read_meshes(context, parts: list[Part], first: int, last: int) -> None:
    """Triângulos, materiais, UV e cor pintada de cada parte. Cada malha é lida num quadro em que a vista a mostra."""
    left = [(part, piece) for part in parts for piece in part.pieces]
    for frame in (None, *range(first, last + 1)):
        if frame is not None:
            context.scene.frame_set(frame)
        depsgraph = context.evaluated_depsgraph_get()
        left = [(part, piece) for part, piece in left if not _read_mesh(part, piece, depsgraph)]
        if not left:
            break
    for part, piece in left:                                                # escondido na Action inteira
        part.pieces.remove(piece)
    for part in parts:
        _join(part)


def _read_mesh(part: Part, piece: Piece, depsgraph) -> bool:
    ob, ev = piece.ob, piece.ob.evaluated_get(depsgraph)
    if not ev.is_evaluated:
        raise _off(ob)
    if ev.hide_viewport:                                                    # com chave: pode aparecer em outro quadro
        if not ev.hide_render:
            raise _off(ob, " neste quadro")
        return False
    me = ev.to_mesh()
    if piece.whole:
        inside = np.ones(len(me.vertices), dtype=bool)
        if ev.evaluated_geometry().instances_pointcloud() is not None:
            raise RuntimeError(f"'{ob.name}' tem instancias de Geometry Nodes, que ficariam inteiras no quadro do borrao: ponha um Realize Instances no fim dos nos")
    else:
        index = ob.vertex_groups[piece.group].index
        inside = np.fromiter((any(g.group == index and g.weight > 0.5 for g in v.groups) for v in me.vertices), dtype=bool, count=len(me.vertices))
    me.calc_loop_triangles()
    count = len(me.loop_triangles)
    vert, loop, poly = (np.empty(count * k, dtype=np.int32) for k in (3, 3, 1))
    me.loop_triangles.foreach_get("vertices", vert)
    me.loop_triangles.foreach_get("loops", loop)
    me.loop_triangles.foreach_get("polygon_index", poly)
    slot = np.empty(len(me.polygons), dtype=np.int32)
    me.polygons.foreach_get("material_index", slot)
    # O Mask tira a face que tem qualquer vértice escondido: são estas as faces da parte
    vert, loop = vert.reshape(-1, 3), loop.reshape(-1, 3)
    touched = np.zeros(len(me.polygons), dtype=bool)
    touched[poly[inside[vert].any(1)]] = True
    use = touched[poly]
    piece.materials = [s.material.original if s.material else None for s in ev.material_slots] or [None]
    piece.slot = np.clip(slot[poly[use]], 0, len(piece.materials) - 1)
    turned = -1 if ev.matrix_world.determinant() < 0 else 1                  # escala negativa inverte o sentido dos cantos
    piece.side = np.array([turned if m is not None and m.use_backface_culling else 0 for m in piece.materials])[piece.slot]
    piece.count = len(me.vertices)
    piece.verts, tris = np.unique(vert[use], return_inverse=True)
    piece.tris = tris.reshape(-1, 3)
    _read_layers(piece, me, vert[use], loop[use])
    ev.to_mesh_clear()
    return True


def _read_layers(piece: Piece, me, vert, loop) -> None:
    """Os valores de cada camada de UV e de cor pintada nos cantos destes triângulos."""
    for layer in me.uv_layers:
        values = np.empty(len(me.loops) * 2, dtype=np.float32)
        layer.uv.foreach_get("vector", values)
        piece.layers["uv", layer.name] = values.reshape(-1, 2)[loop]
    for layer in me.color_attributes:
        values = np.empty(len(layer.data) * 4, dtype=np.float32)
        layer.data.foreach_get("color", values)
        piece.layers["cor", layer.name] = values.reshape(-1, 4)[vert if layer.domain == 'POINT' else loop]
    colors = me.color_attributes
    piece.shown = {"uv": next((layer.name for layer in me.uv_layers if layer.active_render), None),
                   "cor": colors[colors.render_color_index].name if 0 <= colors.render_color_index < len(colors) else None}


def _join(part: Part) -> None:
    pieces, given = part.pieces, [dict(piece.layers) for piece in part.pieces]
    if not pieces:
        raise RuntimeError(f"A parte '{part.name}' nao aparece em nenhum quadro da Action")
    starts, slots = (np.cumsum([0, *counts]) for counts in ([len(p.verts) for p in pieces], [len(p.materials) for p in pieces]))
    part.tris = np.concatenate([p.tris + start for p, start in zip(pieces, starts)])
    if not len(part.tris):
        raise RuntimeError(f"A parte '{part.name}' nao tem faces no fim dos modificadores. Se um deles joga fora os grupos de vertices, como o Remesh, "
                           "aplique-o antes")
    part.tri_mat, part.side = np.concatenate([p.slot + slot for p, slot in zip(pieces, slots)]), np.concatenate([p.side for p in pieces])
    part.materials = [m for p in pieces for m in p.materials]
    for kind in ("uv", "cor"):
        names = list(dict.fromkeys(p.shown[kind] for p in pieces if p.shown[kind]))
        part.shown[kind] = OWN if len(names) > 1 else names[0] if names else None
        if len(names) > 1:                                                  # corpo com "UVMap" e espada com "map1": cada um com a dele, numa só
            for p, layers in ((p, layers) for p, layers in zip(pieces, given) if p.shown[kind]):
                layers[kind, OWN] = layers[kind, p.shown[kind]]
    keys = dict.fromkeys(key for layers in given for key in layers)
    for key in sorted(keys, key=lambda k: k[1] != part.shown[k[0]]):        # a do render primeiro: uma malha só guarda oito UVs
        wide = next(layers[key].shape[2] for layers in given if key in layers)
        part.layers[key] = np.concatenate([layers.get(key, np.zeros((len(p.tris), 3, wide), np.float32)) for p, layers in zip(pieces, given)])


# ---------------------------------------------------------------------------------------------------- as poses

@dataclass
class Look:
    """O que se vê num instante: por parte, os vértices dela na tela; NaN nos de um objeto que ali não aparece, está encolhido a um ponto ou não anda
    com ela, e em todos se ela chega perto demais da câmera ou passa por ela."""

    camera: Any
    view: View
    spots: dict[str, np.ndarray]
    tints: dict[str, tuple[tuple[float, ...], int]]            # por objeto, a cor e o número que o material pode ler dele (Object Info)


class Stage:
    """As poses de todas as partes, em qualquer instante, já na tela da câmera dele. Guarda as últimas que leu."""

    def __init__(self, context, parts: list[Part]):
        self.context, self.scene, self.parts = context, context.scene, parts
        self.tick = self.scene.render.fps / self.scene.render.fps_base * TICK           # quadros em 1/30 s
        self.cuts: list[int] = []                              # os quadros em que começa outra tomada; sai de `watch`
        self.ends: list[int] = []                              # onde a cena começa e acaba, se a animação passa dali: ninguém vê a pose T do quadro 0
        self.unions: dict[tuple[str, ...], Part] = {}
        self.on: dict[tuple[str, int], set[int]] = {}          # por parte e pedaço, os quadros em que ele aparece
        self.seen: dict[int, Look] = {}

    def read(self, frame: float) -> Look:
        key = round(frame * 960)
        if key not in self.seen:
            whole = key // 960
            self.scene.frame_set(whole, subframe=key / 960 - whole)
            depsgraph = self.context.evaluated_depsgraph_get()
            view, flat, spots, tints = _view(self.scene, depsgraph), {}, {}, {}
            for part in self.parts:
                blocks = []
                for number, piece in enumerate(part.pieces):
                    name, there = piece.ob.name, self._there(part, piece, depsgraph)
                    if there and name not in flat:
                        flat[name] = view.flat(_coords(piece.ob, depsgraph))
                        ev = piece.ob.evaluated_get(depsgraph)
                        tints[name] = tuple(ev.color), ev.pass_index
                    if there and len(flat[name]) != piece.count:
                        raise RuntimeError(f"A malha de '{name}' muda de numero de vertices durante a Action: o smear rasgado precisa dela constante")
                    if there and key % 960 == 0:
                        self.on.setdefault((part.name, number), set()).add(whole)
                    spot = flat[name][piece.verts] if there else np.full((len(piece.verts), 3), np.nan)
                    blocks.append(np.full_like(spot, np.nan) if there and _a_dot(spot) else spot)
                spots[part.name] = np.concatenate(blocks)
                if (spots[part.name][:, 2] < view.near).any():
                    spots[part.name][:] = np.nan
            if len(self.seen) >= 64:
                self.seen.pop(next(iter(self.seen)))
            self.seen[key] = Look(self.scene.camera, view, spots, tints)
        return self.seen[key]

    def _there(self, part: Part, piece: Piece, depsgraph) -> bool:
        """Se o render mostra este pedaço agora, e se ele anda com a parte."""
        ev = piece.ob.evaluated_get(depsgraph)
        if ev.hide_render or piece.held and not _hangs(piece.ob, part.root, part.bones, depsgraph):
            return False
        if not ev.is_evaluated or ev.hide_viewport:
            raise _off(piece.ob, f" no quadro {self.scene.frame_current}")
        return True

    def watch(self, first: int, last: int) -> dict[str, np.ndarray]:
        """Passa a animação quadro a quadro. Por parte, até 400 pontos dela na tela: (quadros, pontos, 2), com NaN onde não há o que medir."""
        self.ends = [f for f in (self.scene.frame_start, self.scene.frame_end + 1) if first < f <= last]
        pick = {p.name: np.linspace(0, len(spots) - 1, min(len(spots), 400)).astype(int) for p in self.parts
                for spots in [self.read(first).spots[p.name]]}
        out, before = {p.name: [] for p in self.parts}, None
        for frame in range(first, last + 1):
            look = self.read(frame)
            if before is not None and self._cut(before, look, frame):
                self.cuts.append(frame)
            for part in self.parts:
                out[part.name].append(look.spots[part.name][pick[part.name], :2])
            before = look
        return {name: np.stack(spots) for name, spots in out.items()}

    def _cut(self, before: Look, look: Look, frame: int) -> bool:
        """Se neste quadro a câmera é outra, ou a mesma que pula para outro lugar com chave sem interpolação."""
        if before.camera != look.camera:
            return True
        flat = np.concatenate([spots[np.isfinite(spots[:, 0])] for spots in before.spots.values()])
        if not len(flat):
            return False
        flat = flat[np.linspace(0, len(flat) - 1, min(len(flat), 400)).astype(int)]
        gone = lambda view: np.percentile(np.linalg.norm(view.flat(before.view.world(flat))[:, :2] - flat[:, :2], axis=1), 90)       # o que é só da câmera
        jump = gone(look.view)
        # Quem corre está no meio do caminho no meio do quadro; quem pula ainda não saiu, a não ser pelo que a mão que segura a câmera treme
        return bool(jump > 0.5 * np.ptp(flat[:, :2], axis=0).max() and gone(self.read(frame - 0.5).view) < 0.1 * jump)

    @property
    def takes(self) -> list[int]:
        """Os quadros em que começa outra tomada, contando o começo e o fim do que a cena mostra."""
        return sorted({*self.cuts, *self.ends})

    def together(self, a: float, b: float) -> bool:
        """Se os dois instantes são da mesma tomada."""
        return not any(min(a, b) < take <= max(a, b) for take in self.takes) and self.read(a).camera == self.read(b).camera

    def union(self, parts: list[Part]) -> Part:
        """Estas partes como uma só, para o desenho: o corpo que pula inteiro rasga inteiro."""
        names = tuple(part.name for part in parts)
        if len(parts) == 1:
            return parts[0]
        if names not in self.unions:
            self.unions[names] = Part("+".join(names), parts[0].root, None, [piece for part in parts for piece in part.pieces], names=names)
            _join(self.unions[names])
        return self.unions[names]

    def pose(self, part: Part, frame: float) -> np.ndarray:
        look = self.read(frame)
        return np.concatenate([look.spots[name] for name in part.names])

    def there(self, part: Part, frame: float) -> np.ndarray:
        """Por vértice da parte, se ele aparece neste instante."""
        return np.isfinite(self.pose(part, frame)[:, 0])

    def path(self, part: Part, centre: float, start: float, stop: float) -> Path | None:
        """O caminho de `start` a `stop`, em tiques contados de `centre`. Lê entre os quadros, para o arco sair redondo.

        Vale para quem aparece em `centre`. Onde a tomada muda ou falta algum deles o caminho acaba, e dali em diante segue reto; quem não aparece
        fica no meio dos outros, só para não estragar a conta. Nada, se não sobram dois instantes.
        """
        step, here = 1 / SAMPLES, self.there(part, centre)
        if self._stepped(part, here, centre, start, stop):                  # pose parada até a próxima chave: entre os quadros não há caminho nenhum
            step = 1 / self.tick
            start, stop = start - step, stop + step
        times = np.arange(math.floor(start / step + 1e-6), math.ceil(stop / step - 1e-6) + 1) * step
        if step != 1 / SAMPLES:                                             # os instantes caem em quadros inteiros
            shift = (centre - math.floor(centre)) / self.tick
            times = times - shift if shift else times
        frames = [centre + t * self.tick for t in times]
        good = [here.any() and self.together(centre, f) and bool(self.there(part, f)[here].all()) for f in frames]
        a = b = min((i for i, ok in enumerate(good) if ok), key=lambda i: abs(times[i]), default=0)
        while a > 0 and good[a - 1]:
            a -= 1
        while b + 1 < len(good) and good[b + 1]:
            b += 1
        if a == b:
            return None
        spots = np.stack([self.pose(part, f) for f in frames[a:b + 1]])
        if not here.all():
            spots[:, ~here] = spots[:, here].mean(1, keepdims=True)
        return Path(times[a:b + 1], spots)

    def _stepped(self, part: Part, here, centre: float, start: float, stop: float) -> bool:
        """Se no meio do quadro em que ela mais anda a pose ainda é a do começo dele."""
        best, half = 0.0, 0.0
        for frame in range(math.floor(centre + start * self.tick), math.ceil(centre + stop * self.tick)):
            if here.any() and self.together(centre, frame) and self.together(centre, frame + 1):
                a, b, c = (self.pose(part, f)[here, :2] for f in (frame, frame + 0.5, frame + 1))
                far = float(np.linalg.norm(c - a, axis=1).max())             # NaN, se algum deles some no meio: não conta
                if far > best:
                    best, half = far, float(np.linalg.norm(b - a, axis=1).max())
        return half < 0.01 * best


def _a_dot(spots) -> bool:
    """Se todos caem no mesmo ponto: escala zero no objeto ou no osso, a não ser pelo erro de conta."""
    return len(spots) > 0 and float(np.ptp(spots, axis=0).max()) <= 1e-5 * float(np.abs(spots).max())


def _coords(ob, depsgraph) -> np.ndarray:
    """Os vértices do objeto no mundo, no instante atual."""
    ev = ob.evaluated_get(depsgraph)
    me = ev.to_mesh()
    co = np.empty(len(me.vertices) * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    ev.to_mesh_clear()
    m = np.array(ev.matrix_world, dtype=float)
    return co.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3]
