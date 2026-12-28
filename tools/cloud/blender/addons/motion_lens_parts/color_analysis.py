"""Leitura, amostragem com cache incremental e métricas perceptuais (OKLab ΔE) de cor animada em shaders."""
from __future__ import annotations

import hashlib
import json
import math
import os
import re
import shutil
import tempfile
import time
from typing import Any

import bpy
from mathutils import Vector
import numpy as np

from .common import _context, _restore_frame, _target_object
from .models import CATEGORY_COLOR, Issue
from .sampler import iter_action_fcurves


# Cache em memória invalidado por assinatura de fcurves, materiais, objetos, modo, resolução e intervalo.
_COLOR_CACHE: dict[tuple[Any, ...], tuple[str, dict[str, Any]]] = {}
_MAX_COLOR_CACHE_ENTRIES = 12


def clear_color_cache() -> None:
    _COLOR_CACHE.clear()


# ---------------------------------------------------------------------------
# Espaço de cor perceptual: linear RGB <-> sRGB <-> OKLab (Björn Ottosson)
# ---------------------------------------------------------------------------

def linear_to_srgb(rgb: np.ndarray) -> np.ndarray:
    x = np.clip(rgb, 0.0, 1.0)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(np.maximum(x, 1e-12), 1.0 / 2.4) - 0.055)


def srgb_to_linear(rgb: np.ndarray) -> np.ndarray:
    x = np.clip(rgb, 0.0, 1.0)
    return np.where(x <= 0.04045, x / 12.92, np.power((x + 0.055) / 1.055, 2.4))


def linear_rgb_to_oklab(rgb: np.ndarray) -> np.ndarray:
    """Converte array (..., 3) de RGB linear para OKLab (L, a, b)."""
    c = np.clip(rgb, 0.0, 1.0)
    r = c[..., 0]
    g = c[..., 1]
    b = c[..., 2]

    l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
    m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
    s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b

    l_ = np.cbrt(np.maximum(l, 0.0))
    m_ = np.cbrt(np.maximum(m, 0.0))
    s_ = np.cbrt(np.maximum(s, 0.0))

    L = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
    a = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
    bb = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
    return np.stack((L, a, bb), axis=-1)


def relative_luminance(linear_rgb: np.ndarray) -> np.ndarray:
    """Luminância relativa WCAG (Rec.709) sobre RGB linear (..., 3)."""
    c = np.clip(linear_rgb, 0.0, 1.0)
    return 0.2126 * c[..., 0] + 0.7152 * c[..., 1] + 0.0722 * c[..., 2]


def rgb_to_hex(rgb: tuple[float, float, float] | np.ndarray) -> str:
    r, g, b = (int(round(float(np.clip(c, 0.0, 1.0)) * 255.0)) for c in rgb[:3])
    return f"#{r:02x}{g:02x}{b:02x}"


# ---------------------------------------------------------------------------
# Descoberta de malhas e materiais com animação de shader
# ---------------------------------------------------------------------------

def _collect_target_meshes(target_obj) -> list[Any]:
    """Descobre malhas do objeto selecionado ou de uma armature (modificador ARMATURE ou parentesco)."""
    if target_obj is None:
        return []
    if target_obj.type == 'MESH':
        return [target_obj]
    if target_obj.type != 'ARMATURE':
        return []
    meshes = []
    seen = set()
    for ob in bpy.data.objects:
        if ob.type != 'MESH' or ob.name in seen:
            continue
        has_mod = any(m.type == 'ARMATURE' and m.object == target_obj for m in ob.modifiers)
        is_child = ob.parent == target_obj or target_obj in getattr(ob, "parent_recursive", ())
        if has_mod or is_child:
            meshes.append(ob)
            seen.add(ob.name)
    return meshes


def _shader_trees(mat) -> list[Any]:
    """A árvore do material e as dos grupos de nós dentro dela."""
    waiting, trees = [mat.node_tree], []
    while waiting:
        nt = waiting.pop(0)
        if nt is not None and nt not in trees:
            trees.append(nt)
            waiting.extend(n.node_tree for n in nt.nodes if n.type == 'GROUP')
    return trees


def _upstream(sockets) -> set[Any]:
    """Os nós que alimentam estas entradas, sem atravessar um shader para as entradas dele."""
    waiting, found = list(sockets), set()
    while waiting:
        for link in waiting.pop().links:
            if link.from_node not in found and link.from_socket.type != 'SHADER':
                found.add(link.from_node)
                waiting.extend(link.from_node.inputs)
    return found


def _opacity_paths(nt) -> tuple[str, ...]:
    """Começo do caminho das curvas que só mexem na opacidade: um fade não é cor animada."""
    fade = [n.inputs["Alpha"] for n in nt.nodes if n.type == 'BSDF_PRINCIPLED']
    fade += [n.inputs[0] for n in nt.nodes if n.type == 'MIX_SHADER'
             and any(lk.from_node.type == 'BSDF_TRANSPARENT' for s in n.inputs[1:] for lk in s.links)]
    ends = [n for n in nt.nodes if not n.outputs or any(s.type == 'SHADER' for s in n.outputs)]
    only = _upstream(fade) - _upstream(s for n in ends for s in n.inputs if s not in fade)
    return tuple([s.path_from_id() + "." for s in fade] + [n.path_from_id() + "." for n in only])


def _plays_by_itself(nt) -> bool:
    """Imagem em sequência ou driver que lê o quadro: a cor anda sem nenhuma chave."""
    ad = nt.animation_data
    return (any(n.type == 'TEX_IMAGE' and n.image is not None and n.image.source in ('SEQUENCE', 'MOVIE') for n in nt.nodes)
            or ad is not None and any("frame" in fc.driver.expression for fc in ad.drivers))


def discover_color_sources(target_obj) -> dict[str, Any]:
    """Lista malhas, materiais e as FCurves de cor dos shaders, também as de dentro dos grupos de nós."""
    meshes = _collect_target_meshes(target_obj)
    animated_materials: list[dict[str, Any]] = []
    all_materials: list[Any] = []
    trees: list[Any] = []

    for ob in meshes:
        for slot in getattr(ob, "material_slots", ()):
            mat = slot.material
            if mat is None or mat in all_materials:
                continue
            all_materials.append(mat)
            for nt in _shader_trees(mat):
                if nt in trees:
                    continue
                trees.append(nt)
                ad = getattr(nt, "animation_data", None)
                act = ad.action if ad else None
                if act is None:
                    continue
                fading = _opacity_paths(nt)
                fcurves_info = []
                for fc in iter_action_fcurves(act, getattr(ad, "action_slot", None)):
                    if len(fc.keyframe_points) == 0 or fc.data_path.startswith(fading):
                        continue
                    xs = [float(kp.co.x) for kp in fc.keyframe_points]
                    ys = [float(kp.co.y) for kp in fc.keyframe_points]
                    fcurves_info.append({
                        "data_path": fc.data_path,
                        "array_index": int(fc.array_index),
                        "key_count": len(xs),
                        "frame_min": min(xs),
                        "frame_max": max(xs),
                        "value_span": max(ys) - min(ys),
                        "fcurve": fc,
                    })
                if fcurves_info:
                    animated_materials.append({
                        "material": mat,
                        "tree": nt,
                        "material_name": mat.name,
                        "action_name": act.name,
                        "frame_range": (float(act.frame_range[0]), float(act.frame_range[1])),
                        "fcurves": fcurves_info,
                    })

    return {
        "target_name": target_obj.name if target_obj else "",
        "meshes": meshes,
        "all_materials": all_materials,
        "trees": trees,
        "animated_materials": animated_materials,
        "has_animated_color": bool(animated_materials) or any(_plays_by_itself(nt) for nt in trees),
    }


def _curve_state(id_data) -> list[Any]:
    """As curvas e os drivers de um ID, chave por chave."""
    ad = getattr(id_data, "animation_data", None)
    if ad is None:
        return []
    out: list[Any] = [(fc.data_path, fc.array_index, fc.driver.expression) for fc in ad.drivers]
    for fc in iter_action_fcurves(ad.action, getattr(ad, "action_slot", None)):
        out.append((fc.data_path, fc.array_index, fc.mute, fc.extrapolation, [(m.type, m.mute) for m in fc.modifiers]))
        out += [(k.co[:], k.handle_left[:], k.handle_right[:], k.interpolation, k.easing) for k in fc.keyframe_points]
    return out


_NODE_LAYOUT = frozenset(p.identifier for p in bpy.types.Node.bl_rna.properties) - {"mute"}


def _node_state(nt) -> list[Any]:
    """O que o usuário pode mudar num shader. O valor de uma entrada animada fica de fora: ele muda com o quadro em que a cena está."""
    ad = nt.animation_data
    animated = {fc.data_path for fc in (*iter_action_fcurves(ad.action, ad.action_slot), *ad.drivers)} if ad else set()
    # Em ordem: a própria medida tira e repõe ligações
    out: list[Any] = sorted((lk.from_socket.path_from_id(), lk.to_socket.path_from_id(), lk.is_muted) for lk in nt.links)
    for node in nt.nodes:
        out.append(node.name)
        for p in node.bl_rna.properties:
            if p.identifier not in _NODE_LAYOUT and p.type != 'COLLECTION' and node.path_from_id(p.identifier) not in animated:
                value = getattr(node, p.identifier)
                if p.identifier == "image" and value is not None:
                    file = bpy.path.abspath(value.filepath, library=value.library)
                    value = (value.name, value.source, file, os.path.getmtime(file) if os.path.isfile(file) else 0.0)
                elif p.identifier == "color_ramp":
                    value = (value.interpolation, value.color_mode, [(e.position, e.color[:]) for e in value.elements]
                             if not any(path.startswith(node.path_from_id()) for path in animated) else ())
                elif p.identifier == "mapping":             # RGB Curves e Float Curve
                    value = [[point.location[:] for point in curve.points] for curve in value.curves]
                elif p.type == 'POINTER':
                    value = getattr(value, "name", "")
                out.append((p.identifier, str(value)))
        for sock in (*node.inputs, *node.outputs):
            if hasattr(sock, "default_value") and sock.path_from_id("default_value") not in animated:
                value = sock.default_value
                out.append(value[:] if hasattr(value, "__getitem__") and not isinstance(value, str) else str(value))
    return out


def _color_source_fingerprint(scene, sources: dict[str, Any], *settings) -> str:
    """Tudo o que muda a medida: as opções, os shaders, e a câmera e as peças, que decidem o que se vê."""
    state: list[Any] = [settings]
    owners = [scene.camera, *sources["meshes"]]
    owners += [ob.parent for ob in sources["meshes"]] + [m.object for ob in sources["meshes"] for m in ob.modifiers if m.type == 'ARMATURE']
    for ob in owners:
        if ob is not None:
            curves = _curve_state(ob)
            state += [ob.name, ob.hide_render, curves or [tuple(row) for row in ob.matrix_world]]
    for ob in sources["meshes"]:
        state += [len(ob.data.vertices), [slot.material.name if slot.material else "" for slot in ob.material_slots]]
    for nt in sources["trees"]:
        state += [_node_state(nt), _curve_state(nt)]
    return hashlib.blake2b(repr(state).encode("utf-8"), digest_size=10).hexdigest()


# ---------------------------------------------------------------------------
# Paleta de referência opcional
# ---------------------------------------------------------------------------

def parse_reference_palette(value: Any) -> list[np.ndarray]:
    """Lê paleta JSON inline ou arquivo (lista de RGB/RGBA [0..1] ou [0..255], ou hex '#rrggbb'). O que não for isso é erro."""
    if not value:
        return []
    raw = str(value).strip()
    if not raw:
        return []
    try:
        path = bpy.path.abspath(raw)
        if os.path.isfile(path):
            with open(path, "r", encoding="utf-8") as handle:
                parsed = json.load(handle)
        else:
            parsed = json.loads(raw)
    except (OSError, ValueError) as exc:
        raise ValueError(f"Paleta de referencia: '{raw[:80]}' nao e um arquivo que existe nem uma lista JSON de cores") from exc

    if isinstance(parsed, dict):
        parsed = parsed.get("colors") or parsed.get("palette") or list(parsed.values())
    if not isinstance(parsed, list):
        raise ValueError("Paleta de referencia: o JSON precisa ser uma lista de cores")

    # Quem escreve de 0 a 255 escreve a paleta toda assim: [1, 1, 1] ali é quase preto
    bytes_scale = any(isinstance(c, (int, float)) and c > 1.0 for item in parsed if isinstance(item, (list, tuple)) for c in item[:3])
    out: list[np.ndarray] = []
    for item in parsed:
        if isinstance(item, str) and re.fullmatch(r"#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})", item):
            r = int(item[1:3], 16) / 255.0
            g = int(item[3:5], 16) / 255.0
            b = int(item[5:7], 16) / 255.0
            out.append(srgb_to_linear(np.array([r, g, b], dtype=np.float64)))
        elif isinstance(item, (list, tuple)) and len(item) >= 3 and all(isinstance(c, (int, float)) for c in item):
            rgb = np.array([float(item[0]), float(item[1]), float(item[2])], dtype=np.float64)
            if bytes_scale:
                rgb = srgb_to_linear(rgb / 255.0)
            out.append(np.clip(rgb, 0.0, 1.0))
        else:
            raise ValueError(f"Paleta de referencia: '{item}' nao e uma cor; use '#rrggbb' ou [r, g, b]")
    return out


# ---------------------------------------------------------------------------
# Modos de amostragem: Rápido (FCurves de sockets) vs Preciso (Pixels EEVEE Emit)
# ---------------------------------------------------------------------------

def _color_base(nt, path: str):
    """O valor de agora de uma propriedade que é cor (entrada RGBA ou parada de um Color Ramp), ou None se ela não é cor."""
    owner = nt.path_resolve(path.rpartition(".")[0])
    is_color = path.endswith(".color") or getattr(owner, "type", "") == 'RGBA'
    return tuple(nt.path_resolve(path))[:3] if is_color else None


def socket_turn(nt, path: str) -> float:
    """Quanto a curva pode andar e voltar à mesma cor: um matiz que deu a volta já fechou. Zero se ela não dá voltas."""
    sock = nt.path_resolve(path.rpartition(".")[0])
    node = getattr(sock, "node", None)
    if node is None:
        return 0.0
    if node.type == 'HUE_SAT' and sock.name == "Hue" or node.type == 'COMBINE_COLOR' and node.mode != 'RGB' and sock == node.inputs[0]:
        return 1.0
    return math.tau if node.type == 'MAPPING' and sock.name == "Rotation" else 0.0


def _sample_fast_sockets(sources: dict[str, Any], frames: list[int]) -> dict[str, Any]:
    """Avalia diretamente as FCurves dos nós/sockets animados (rápido, <5 ms), sem saber o que o resto do shader faz com elas."""
    n = len(frames)
    channels: dict[tuple[int, str], dict[int, Any]] = {}
    for source, info in enumerate(sources["animated_materials"]):
        for fci in info["fcurves"]:
            channels.setdefault((source, fci["data_path"]), {})[fci["array_index"]] = fci["fcurve"]

    colors, params, steps, loop_de = [], [], [], 0.0
    for (source, path), curves in channels.items():
        raw = {i: np.array([float(fc.evaluate(float(f))) for f in frames]) for i, fc in curves.items()}
        base = _color_base(sources["animated_materials"][source]["tree"], path)
        if base is not None:
            rgb = np.column_stack([raw.get(i, np.full(n, float(base[i]))) for i in range(3)])
            colors.append(rgb)
            values = linear_rgb_to_oklab(rgb)
            gap = values[-1] - values[0]
        else:
            # Parâmetro solto: conta inteiro o que anda menos de 1; o que anda mais conta pela fração do caminho todo
            values = np.column_stack(list(raw.values()))
            reach, turn = np.maximum(np.ptp(values, axis=0), 1.0), socket_turn(sources["animated_materials"][source]["tree"], path)
            gap = values[-1] - values[0]
            gap = (gap - np.round(gap / turn) * turn if turn else gap) / reach
            values = (values - values.min(axis=0)) / reach
            params.append(values)
        steps.append(np.linalg.norm(np.diff(values, axis=0), axis=1))
        loop_de = max(loop_de, float(np.linalg.norm(gap)))

    delta = np.zeros(n, dtype=np.float64)
    if steps:
        delta[1:] = np.max(steps, axis=0)
    if colors:
        lum = np.column_stack([relative_luminance(rgb) for rgb in colors])
        mean_rgb = np.mean(colors, axis=0)
    else:
        # Sem nenhuma cor nas curvas, a tira é só um desenho dos parâmetros, em cinza
        mean_rgb = np.repeat(0.25 + 0.5 * np.mean(np.column_stack(params), axis=1, keepdims=True), 3, axis=1) if params else np.zeros((n, 3))
        lum = relative_luminance(mean_rgb)[:, None]

    return {
        "mode": "FAST",
        "series": np.column_stack([*map(linear_rgb_to_oklab, colors), *params]) if steps else np.zeros((n, 1)),
        "delta_e": delta,
        "loop_delta_e": loop_de,
        "mean_linear_rgb": mean_rgb,
        "coverage": np.zeros(n, dtype=np.float64),
        "lum_pixels": lum,
        "dominant_rgb_linear": [],
        "dominant_per_frame_count": [0] * n,
        "all_sampled_oklab": np.empty((0, 3), dtype=np.float64),
        "has_visual_pixels": False,
    }


def _compute_camera_framing(meshes: list[Any], scene, context) -> tuple[Vector, float, Any]:
    """Calcula centro e tamanho para enquadrar as malhas na vista frontal ou câmera ativa."""
    depsgraph = context.evaluated_depsgraph_get()
    pts = []
    for ob in meshes:
        ev = ob.evaluated_get(depsgraph)
        for corner in ev.bound_box:
            pts.append(ev.matrix_world @ Vector(corner))
    if not pts:
        return Vector((0.0, 0.0, 0.0)), 1.5, None
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    center = (lo + hi) * 0.5
    size = max((hi - lo).x, (hi - lo).y, (hi - lo).z, 0.1)
    return center, size, getattr(scene, "camera", None)


def _emit_own_color(trees: list[Any]) -> list[tuple[Any, Any, list[Any], list[Any], list[tuple[Any, Any]]]]:
    """Troca por emissão, um a um, os shaders que dependem de luz: misturas, grupos e nós Emission continuam como estão.

    Devolve, por shader trocado: a árvore, a saída dele, as entradas que ele alimentava, os nós postos e os pares de entradas
    soltas a copiar a cada quadro, porque a chave está no nó original.
    """
    patched = []
    for nt in trees:
        for node in list(nt.nodes):
            color = node.inputs.get("Base Color") or node.inputs.get("Color")
            if (color is None or not node.outputs or node.outputs[0].type != 'SHADER' or "VOLUME" in node.type
                    or node.type in ('EMISSION', 'BSDF_TRANSPARENT', 'GROUP')):
                continue
            fed = [lk.to_socket for lk in node.outputs[0].links if not lk.is_muted]
            if not fed:
                continue
            wanted = [((color, "Color"),)]
            if node.type == 'BSDF_PRINCIPLED':
                wanted.append(((node.inputs["Emission Color"], "Color"), (node.inputs["Emission Strength"], "Strength")))
            added, loose = [], []
            for pairs in wanted:
                emit = nt.nodes.new("ShaderNodeEmission")
                added.append(emit)
                for source, name in pairs:
                    if source.links:
                        nt.links.new(source.links[0].from_socket, emit.inputs[name])
                    else:
                        loose.append((source, emit.inputs[name]))
            out = added[0].outputs[0]
            if len(added) > 1:
                both = nt.nodes.new("ShaderNodeAddShader")
                for emit, sock in zip(list(added), both.inputs):
                    nt.links.new(emit.outputs[0], sock)
                added.append(both)
                out = both.outputs[0]
            for sock in fed:
                nt.links.new(out, sock)
            patched.append((nt, node.outputs[0], fed, added, loose))
    return patched


def _restore_shaders(patched) -> None:
    for nt, out, fed, added, _loose in patched:
        for sock in fed:
            nt.links.new(out, sock)
        for node in added:
            nt.nodes.remove(node)


def _bake_nodes(trees: list[Any]) -> list[tuple[Any, Any, Any]]:
    """O nó de imagem que o bake exige ativo em cada árvore, com o que estava ativo antes."""
    out = []
    for nt in trees:
        before = nt.nodes.active
        node = nt.nodes.new("ShaderNodeTexImage")
        nt.nodes.active = node
        out.append((nt, node, before))
    return out


def _render_pixels(scene, buf: np.ndarray, path: str) -> np.ndarray:
    """O render em luz linear, com a cor já dividida pelo alfa. Passa por um EXR: o Render Result não deixa ler os pixels."""
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True, scene=scene.name)
    img = bpy.data.images.load(path, check_existing=False)
    try:
        img.pixels.foreach_get(buf)
    finally:
        bpy.data.images.remove(img)
    rgba = buf.reshape(-1, 4).copy()
    rgba[:, :3] /= np.maximum(rgba[:, 3:], 1e-6)
    return rgba


# De onde olhar quando não há câmera da cena, ou ela não vê a peça: de frente; uma carta deitada, de cima; uma de perfil, do lado
_OWN_VIEWS = ((0.0, -1.0, 0.0), (0.0, 0.0, 1.0), (1.0, 0.0, 0.0))


def _sample_accurate_pixels(
    context,
    sources: dict[str, Any],
    frames: list[int],
    resolution: int = 64,
    pass_mode: str = "ALBEDO",
    view_mode: str = "SINGLE",
    cancel_check=None,
    own_view: int = -1,
) -> dict[str, Any] | None:
    """Renderiza quadros pequenos em BLENDER_EEVEE (filme transparente) com a cor própria do shader, ou com a luz da cena.

    `own_view`: -1 é a câmera da cena; daí em diante, uma de `_OWN_VIEWS`. None: nada do alvo aparece por nenhuma delas.
    """
    scene = context.scene
    meshes = sources["meshes"]
    n = len(frames)
    res = max(16, min(256, int(resolution)))
    # O bake recusa peça sem UV, escondida do render ou com slot vazio
    baked = [ob for ob in meshes if view_mode == "UV_BAKE" and ob.data.uv_layers and ob.data.polygons and not ob.hide_render
             and all(slot.material for slot in ob.material_slots)]

    temp_dir = tempfile.mkdtemp(prefix="ml_color_px_")
    path = os.path.join(temp_dir, "c.exr")
    hidden_state = [(ob, ob.hide_render) for ob in scene.objects]
    render, image, cycles = scene.render, scene.render.image_settings, getattr(scene, "cycles", None)
    # Nesta ordem: trocar o formato muda o que vem depois dele
    old = [(owner, name, getattr(owner, name)) for owner, names in (
        (scene, ("camera",)),
        (render, ("engine", "resolution_x", "resolution_y", "resolution_percentage", "film_transparent", "filepath",
                  "use_sequencer", "use_compositing", "use_border", "use_multiview")),
        (image, ("media_type", "file_format", "color_mode", "color_depth")),
        (scene.eevee, ("taa_render_samples",)),
        (cycles, ("device", "samples") if baked and cycles is not None else ()),
    ) for name in names]
    temp_cam = None
    patched, bake_nodes = [], []
    wm = getattr(context, "window_manager", None)

    mean_lin_rgb = np.zeros((n, 3), dtype=np.float64)
    mean_oklab = np.zeros((n, 3), dtype=np.float64)
    delta_e = np.zeros(n, dtype=np.float64)
    dominant_per_frame_count = [0] * n
    all_px_samples: list[np.ndarray] = []
    mask_px_oklab_frames: list[np.ndarray] = []
    lum_pixels: list[np.ndarray] = []

    try:
        render.engine = 'BLENDER_EEVEE'
        render.resolution_x = render.resolution_y = res
        render.resolution_percentage = 100
        render.film_transparent = True
        # Faixa no Video Sequencer, compositor, recorte e estéreo dariam outra imagem que não a do material
        render.use_sequencer = render.use_compositing = render.use_border = render.use_multiview = False
        image.media_type = 'IMAGE'        # com a cena em vídeo, EXR nem existe na lista
        image.file_format = 'OPEN_EXR'    # luz linear, sem os 256 degraus do PNG nem a transformação de cor da cena
        image.color_mode = 'RGBA'
        image.color_depth = '32'
        scene.eevee.taa_render_samples = 1

        center, size, active_cam = _compute_camera_framing(meshes, scene, context)
        if active_cam is None:
            own_view = max(own_view, 0)
        if own_view >= 0:
            active_cam = None
            away = Vector(_OWN_VIEWS[own_view])
            cam_data = bpy.data.cameras.new("ML_ColorTempCam")
            temp_cam = bpy.data.objects.new("ML_ColorTempCam", cam_data)
            scene.collection.objects.link(temp_cam)
            temp_cam.location = center + away * max(2.0, size * 2.8)
            temp_cam.rotation_euler = (-away).to_track_quat('-Z', 'Y').to_euler()
            temp_cam.data.type = 'ORTHO'
            temp_cam.data.ortho_scale = max(0.2, size * 1.15)
            temp_cam.data.clip_end = max(100.0, size * 6.0)
            scene.camera = temp_cam

        allowed_objs = set(meshes) | ({scene.camera} if scene.camera else set())
        if pass_mode == "SHADED":
            allowed_objs |= {ob for ob in scene.objects if ob.type == 'LIGHT'}
        for ob in scene.objects:
            if ob not in allowed_objs:
                ob.hide_render = True

        if pass_mode != "SHADED" or baked:
            patched = _emit_own_color(sources["trees"])

        is_quad = view_mode == "QUAD" and own_view == 0
        bake_img = None
        if baked:
            render.engine = 'CYCLES'
            cycles.device = 'CPU'
            cycles.samples = 1
            bake_img = bpy.data.images.new("__ML_UVBakeTmp", width=res, height=res, alpha=True, float_buffer=True)
            bake_nodes = _bake_nodes(sources["trees"])
            for _nt, node, _before in bake_nodes:
                node.image = bake_img
        buf = np.empty(res * res * 4, dtype=np.float32)
        prev_oklab_full = None
        prev_mask = None
        blank, compared = [], []                # quadros sem nada à vista; quadros comparados com o anterior
        # Uma peça que voa sairia de uma câmera parada; o personagem é visto do mesmo lugar o tempo todo, como sempre foi
        follow = temp_cam is not None and not any(m.type == 'ARMATURE' for ob in meshes for m in ob.modifiers)
        stride_sample = max(1, res * res * (4 if is_quad else max(1, len(baked))) // 640)

        if wm is not None:
            try:
                wm.progress_begin(0, n)
            except Exception:
                wm = None

        with _restore_frame(scene):
            for idx, f in enumerate(frames):
                if cancel_check is not None and cancel_check():
                    raise InterruptedError("Amostragem de cor cancelada pelo usuario")
                scene.frame_set(int(f))
                if follow:
                    center = _compute_camera_framing(meshes, scene, context)[0]
                    temp_cam.location = center + away * max(2.0, size * 2.8)
                for *_, loose in patched:
                    for source, copy in loose:
                        copy.default_value = source.default_value
                if baked:
                    tiles = []
                    for ob in baked:
                        bake_img.pixels.foreach_set(np.zeros(len(buf), dtype=np.float32))      # onde nenhum UV cai, nada
                        with context.temp_override(object=ob, active_object=ob, selected_objects=[ob], selected_editable_objects=[ob]):
                            bpy.ops.object.bake(type='EMIT', margin=2, use_clear=False)
                        bake_img.pixels.foreach_get(buf)
                        tiles.append(buf.reshape(-1, 4).copy())
                    rgba = np.vstack(tiles)
                elif is_quad:
                    cam_dist = max(2.0, size * 2.8)
                    tiles = []
                    for axis_dir in map(Vector, ((0.0, -1.0, 0.0), (1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (-1.0, 0.0, 0.0))):
                        temp_cam.location = center + axis_dir * cam_dist
                        temp_cam.rotation_euler = (-axis_dir).to_track_quat('-Z', 'Y').to_euler()
                        tiles.append(_render_pixels(scene, buf, path))
                    rgba = np.vstack(tiles)
                else:
                    rgba = _render_pixels(scene, buf, path)
                mask = rgba[:, 3] > 0.5
                if not np.any(mask):
                    # Nada à vista (de perfil, fora do quadro, tamanho zero): sem dados, e não preto
                    blank.append(idx)
                    prev_oklab_full = None
                    all_px_samples.append(np.empty((0, 3)))
                    mask_px_oklab_frames.append(np.empty((0, 3)))
                    lum_pixels.append(np.full(len(mask[::stride_sample]), np.nan))
                    if wm is not None:
                        wm.progress_update(idx + 1)
                    continue
                rgb_lin = np.clip(rgba[:, :3].astype(np.float64), 0.0, 1.0)
                ok_full = linear_rgb_to_oklab(rgb_lin)
                lum_pixels.append(np.where(mask, relative_luminance(rgb_lin), np.nan)[::stride_sample])

                vis_rgb = rgb_lin[mask]
                vis_ok = ok_full[mask]
                mean_lin_rgb[idx] = np.mean(vis_rgb, axis=0)
                mean_oklab[idx] = np.mean(vis_ok, axis=0)

                # Subamostra pixels visíveis para histograma de cores dominantes e cobertura
                sub_rgb = vis_rgb[::stride_sample]
                sub_ok = vis_ok[::stride_sample]
                all_px_samples.append(sub_rgb)
                mask_px_oklab_frames.append(sub_ok)

                # Quantização rápida 3D para contagem de cores distintas no quadro
                q_rgb = np.unique(np.round(sub_rgb * 7.0).astype(np.int32), axis=0)
                dominant_per_frame_count[idx] = int(len(q_rgb))

                if prev_oklab_full is not None:
                    both = mask & prev_mask
                    if np.any(both):
                        compared.append(idx)
                        delta_e[idx] = float(np.mean(np.linalg.norm(ok_full[both] - prev_oklab_full[both], axis=1)))
                prev_oklab_full = ok_full
                prev_mask = mask

                if wm is not None:
                    wm.progress_update(idx + 1)
    finally:
        if wm is not None:
            try:
                wm.progress_end()
            except Exception:
                pass
        for nt, node, before in bake_nodes:
            nt.nodes.remove(node)
            nt.nodes.active = before
        if baked and bake_nodes:
            bpy.data.images.remove(bake_img)
        _restore_shaders(patched)
        for owner, name, value in old:
            setattr(owner, name, value)
        for ob, hid in hidden_state:
            if ob.name in bpy.data.objects:
                ob.hide_render = hid
        if temp_cam is not None:
            cdata = temp_cam.data
            bpy.data.objects.remove(temp_cam, do_unlink=True)
            if cdata and cdata.users == 0:
                bpy.data.cameras.remove(cdata)
        shutil.rmtree(temp_dir, ignore_errors=True)

    if len(blank) == n:
        # Desta vista não aparece nada em quadro nenhum: mede pela seguinte
        return _sample_accurate_pixels(context, sources, frames, resolution, pass_mode, view_mode, cancel_check, own_view + 1) if own_view + 1 < len(_OWN_VIEWS) else None

    # Cobertura de tinta: fração de pixels que diferem do tom neutro/base mais frequente (baixa saturação / fundo pedra)
    all_rgb = np.vstack(all_px_samples)
    all_ok = np.vstack(mask_px_oklab_frames)
    coverage = np.zeros(n, dtype=np.float64)
    if len(all_ok) > 0:
        # Croma OKLab (a,b) identifica pigmento colorido vs pedra/fundo acromático
        # Para tintas muito escuras (ex.: indigo/carvão), também conta se L for muito distinto da mediana neutra
        chroma_all = np.linalg.norm(all_ok[:, 1:], axis=1)
        neutral_mask = chroma_all < 0.045
        if np.any(neutral_mask):
            base_ok = np.median(all_ok[neutral_mask], axis=0)
        else:
            # Se tudo é colorido (ex.: marmoreio), usa o cluster de referência mais comum
            base_ok = np.median(all_ok, axis=0)
        for idx, sub_ok in enumerate(mask_px_oklab_frames):
            chroma = np.linalg.norm(sub_ok[:, 1:], axis=1)
            dist_base = np.linalg.norm(sub_ok - base_ok, axis=1)
            ink_mask = (chroma >= 0.055) | (dist_base >= 0.14)
            coverage[idx] = float(np.mean(ink_mask)) if len(ink_mask) else 0.0
    if blank:
        # Quadro sem nada à vista fica entre os vizinhos vistos: nem salto, nem brilho, nem cor parada que ninguém veria
        spots = np.arange(n)
        seen = np.setdiff1d(spots, blank)
        for values in (mean_lin_rgb, mean_oklab):
            for k in range(3):
                values[:, k] = np.interp(spots, seen, values[seen, k])
        coverage = np.interp(spots, seen, coverage[seen])
        delta_e[1:] = np.interp(spots[1:], compared, delta_e[compared]) if compared else 0.0

    dominant_rgb_linear = _extract_dominant_colors_kmeans(all_rgb, max_k=14)

    return {
        "mode": "ACCURATE",
        "view_mode": "UV_BAKE" if baked else "QUAD" if is_quad else "SINGLE",
        "series": mean_oklab,
        "delta_e": delta_e,
        "loop_delta_e": float(np.linalg.norm(mean_oklab[-1] - mean_oklab[0])),
        "mean_linear_rgb": mean_lin_rgb,
        "coverage": coverage,
        "lum_pixels": np.vstack(lum_pixels),
        "dominant_rgb_linear": dominant_rgb_linear,
        "dominant_per_frame_count": dominant_per_frame_count,
        "all_sampled_oklab": all_ok,
        "has_visual_pixels": True,
    }


def _extract_dominant_colors_kmeans(rgb_samples: np.ndarray, max_k: int = 12) -> list[dict[str, Any]]:
    """Extrai cores dominantes via quantização + refinamento k-means em NumPy (sem dependências externas)."""
    if len(rgb_samples) == 0:
        return []
    ok = linear_rgb_to_oklab(rgb_samples)
    # Remove amostras quase idênticas agrupando em grade perceptual para seed estável
    q_keys = np.round(ok * 14.0).astype(np.int32)
    uniq, inv, counts = np.unique(q_keys, axis=0, return_inverse=True, return_counts=True)
    order = np.argsort(-counts)
    # Mantém seeds suficientemente distintos em OKLab (ΔE >= 0.075)
    centers_ok: list[np.ndarray] = []
    for uidx in order:
        c = np.mean(ok[inv == uidx], axis=0)
        if all(float(np.linalg.norm(c - ex)) >= 0.075 for ex in centers_ok):
            centers_ok.append(c)
        if len(centers_ok) >= max_k:
            break
    if not centers_ok:
        return []

    centers = np.vstack(centers_ok)
    # 4 iterações de k-means leve em OKLab
    sub = ok[::max(1, len(ok) // 2500)]
    sub_rgb = rgb_samples[::max(1, len(rgb_samples) // 2500)]
    for _ in range(4):
        d = np.linalg.norm(sub[:, None, :] - centers[None, :, :], axis=2)
        labels = np.argmin(d, axis=1)
        for k_i in range(len(centers)):
            m = labels == k_i
            if np.any(m):
                centers[k_i] = np.mean(sub[m], axis=0)

    d = np.linalg.norm(sub[:, None, :] - centers[None, :, :], axis=2)
    labels = np.argmin(d, axis=1)
    total = float(len(sub))
    out = []
    for k_i in range(len(centers)):
        m = labels == k_i
        frac = float(np.sum(m)) / max(total, 1.0)
        if frac < 0.008:
            continue
        mean_lin = np.mean(sub_rgb[m], axis=0)
        srgb = linear_to_srgb(mean_lin)
        out.append({
            "linear_rgb": [round(float(x), 4) for x in mean_lin],
            "srgb": [round(float(x), 4) for x in srgb],
            "hex": rgb_to_hex(srgb),
            "fraction": round(frac, 4),
        })
    out.sort(key=lambda item: -item["fraction"])
    return out


# ---------------------------------------------------------------------------
# Métricas temporais, periodicidade, WCAG flashes e geração de alertas
# ---------------------------------------------------------------------------

def _worst_second(lum: np.ndarray, frames: list[int], fps: float) -> tuple[float, tuple[int, int] | None]:
    """Clarões no pior segundo, pela conta da WCAG 2.3.1, e os quadros em que esse segundo começa e termina.

    Um clarão é um par de mudanças opostas de luminância, cada uma de 0,10 ou mais e com o lado escuro abaixo de 0,80. A mudança pode
    levar vários quadros. Vale o que acontece ao mesmo tempo em 25% da área ou mais; `lum` tem um quadro por linha e NaN no que não se vê.
    """
    turns = np.zeros(lum.shape, dtype=np.int32)
    high, low, going = lum[0].copy(), lum[0].copy(), np.zeros(lum.shape[1])
    for i, now in enumerate(lum[1:], 1):
        high, low = np.fmax(high, now), np.fmin(low, now)
        up = (now - low >= 0.10 - 1e-6) & (low < 0.80) & (going <= 0)
        down = (high - now >= 0.10 - 1e-6) & (now < 0.80) & (going >= 0) & ~up
        going = np.where(up, 1, np.where(down, -1, going))
        high, low = np.where(up, now, high), np.where(down, now, low)
        turns[i] = up | down
    seen = ~np.all(np.isnan(lum), axis=0)
    total = np.vstack([np.zeros(int(seen.sum()), dtype=np.int32), np.cumsum(turns[:, seen], axis=0)])
    ends = np.searchsorted(frames, np.asarray(frames) + max(1, round(fps)))
    flashes = np.sort((total[ends] - total[:-1]) // 2, axis=1)[:, ::-1]
    rate = flashes[:, max(0, math.ceil(0.25 * flashes.shape[1]) - 1)]
    worst = int(np.argmax(rate))
    return (float(rate[worst]), (int(frames[worst]), int(frames[ends[worst] - 1]))) if rate[worst] else (0.0, None)


def _detect_periodicity(series: np.ndarray) -> tuple[int | None, float]:
    """Autocorrelação normalizada multivariada para detectar ciclos e repetição curta."""
    n = len(series)
    if n < 12:
        return None, 0.0
    centered = series - np.mean(series, axis=0, keepdims=True)
    denom = float(np.sum(centered * centered))
    if denom < 1e-8:
        return None, 0.0

    max_lag = n // 2
    ac = []
    for lag in range(2, max_lag + 1):
        a = centered[: n - lag]
        b = centered[lag:]
        corr = float(np.sum(a * b) / max(math.sqrt(float(np.sum(a * a)) * float(np.sum(b * b))), 1e-12))
        ac.append((lag, corr))
    if not ac:
        return None, 0.0

    # Procura primeiro pico local significativo (evita lag=2 trivial por suavidade do sinal)
    best_lag = None
    best_corr = 0.0
    for i in range(1, len(ac) - 1):
        lag, val = ac[i]
        if lag < 4:
            continue
        if val >= ac[i - 1][1] and val >= ac[i + 1][1] and val > 0.72:
            if val > best_corr:
                best_corr = val
                best_lag = lag
                break  # primeiro período fundamental
    if best_lag is None:
        lag_max, val_max = max(ac, key=lambda t: t[1])
        if val_max > 0.80 and lag_max >= 4:
            return lag_max, val_max
        return None, max(0.0, float(val_max))
    return best_lag, float(best_corr)


def analyze_color_animation(
    context=None,
    target_obj=None,
    frames: list[int] | None = None,
    mode: str | None = None,
    resolution: int | None = None,
    delta_e_threshold: float | None = None,
    palette_value: Any = None,
    use_cache: bool = True,
    force_analyze: bool = False,
    pass_mode: str | None = None,
    view_mode: str | None = None,
    cancel_check=None,
) -> dict[str, Any]:
    """Executa análise completa de cor animada com cache incremental.
    Retorna dict vazio com `has_animated_color=False` se não houver animação de shader e `force_analyze=False`.
    """
    t0 = time.perf_counter()
    context = _context(context)
    scene = context.scene
    obj = target_obj if target_obj is not None else _target_object(context)
    sources = discover_color_sources(obj)

    if not sources["has_animated_color"] and not force_analyze:
        return {"has_animated_color": False, "issues": []}
    if not sources["meshes"] or not sources["all_materials"]:
        return {"has_animated_color": False, "issues": []}

    eff_mode = (mode or getattr(scene, "motion_lens_color_mode", "ACCURATE") or "ACCURATE").upper()
    if eff_mode not in ("ACCURATE", "FAST"):
        eff_mode = "ACCURATE"
    eff_res = int(resolution if resolution is not None else getattr(scene, "motion_lens_color_resolution", 64))
    eff_pop_th = float(delta_e_threshold if delta_e_threshold is not None else getattr(scene, "motion_lens_color_delta_e_threshold", 0.14))
    eff_pass = (pass_mode or getattr(scene, "motion_lens_color_pass_mode", "ALBEDO") or "ALBEDO").upper()
    if eff_pass not in ("ALBEDO", "SHADED"):
        eff_pass = "ALBEDO"
    eff_view = (view_mode or getattr(scene, "motion_lens_color_view_mode", "SINGLE") or "SINGLE").upper()
    if eff_view not in ("SINGLE", "QUAD", "UV_BAKE"):
        eff_view = "SINGLE"
    eff_palette_raw = palette_value if palette_value is not None else getattr(scene, "motion_lens_color_palette", "")
    pause_th = float(getattr(scene, "motion_lens_color_pause_threshold", 0.004))
    pause_frames = int(getattr(scene, "motion_lens_color_pause_frames", 6))

    if frames is None:
        if sources["animated_materials"]:
            f0 = min(int(math.floor(m["frame_range"][0])) for m in sources["animated_materials"])
            f1 = max(int(math.ceil(m["frame_range"][1])) for m in sources["animated_materials"])
            if f1 > f0:
                frames = list(range(f0, f1 + 1))
            else:
                frames = list(range(scene.frame_start, scene.frame_end + 1))
        else:
            frames = list(range(scene.frame_start, scene.frame_end + 1))
    if not frames:
        return {"has_animated_color": False, "issues": []}

    fps = float(scene.render.fps) / max(float(scene.render.fps_base), 1e-8)
    if eff_mode == "FAST" and not sources["animated_materials"]:
        eff_mode = "ACCURATE"                   # sem curva de cor para ler, só olhando os pixels
    ref_palette = parse_reference_palette(eff_palette_raw)
    fp = _color_source_fingerprint(scene, sources, frames, fps, eff_mode, eff_res, eff_pass, eff_view, eff_pop_th, pause_th, pause_frames,
                                   [color.tolist() for color in ref_palette])
    # A luz da cena, o que um driver lê e uma imagem pintada sem salvar não cabem na assinatura
    use_cache = use_cache and eff_pass != "SHADED" and not any(
        nt.animation_data and nt.animation_data.drivers or any(n.type == 'TEX_IMAGE' and n.image and n.image.is_dirty for n in nt.nodes)
        for nt in sources["trees"])
    cache_key = (
        sources["target_name"],
        tuple(m.name for m in sources["meshes"]),
        eff_mode,
        eff_res,
        frames[0],
        frames[-1],
        len(frames),
        eff_pass,
        eff_view,
    )

    if use_cache and cache_key in _COLOR_CACHE:
        old_fp, old_res = _COLOR_CACHE[cache_key]
        if old_fp == fp:
            cached = dict(old_res)
            cached["cache_mode"] = "hit"
            cached["elapsed_ms"] = round((time.perf_counter() - t0) * 1000.0, 2)
            return cached

    if eff_mode == "FAST":
        raw_data = _sample_fast_sockets(sources, frames)
    else:
        raw_data = _sample_accurate_pixels(
            context, sources, frames, resolution=eff_res,
            pass_mode=eff_pass, view_mode=eff_view, cancel_check=cancel_check,
        )
        if raw_data is None:
            return {"has_animated_color": False, "issues": [],
                    "reason": f"nada de '{sources['target_name']}' aparece no render: veja se a malha esta escondida ou com escala zero"}

    n = len(frames)
    delta_e = raw_data["delta_e"]
    mean_rgb_lin = raw_data["mean_linear_rgb"]
    coverage = raw_data["coverage"]
    dominant = raw_data["dominant_rgb_linear"]
    all_ok = raw_data["all_sampled_oklab"]

    color_energy = delta_e.copy()
    mean_de = float(np.mean(delta_e[1:])) if n >= 2 else 0.0
    peak_de = float(np.max(delta_e[1:])) if n >= 2 else 0.0
    loop_de = raw_data["loop_delta_e"]

    period, periodicity_score = _detect_periodicity(raw_data["series"])

    # Paleta de referência opcional
    palette_matched = 0
    palette_missing_hex: list[str] = []
    if ref_palette and len(all_ok) > 0:
        ref_ok = linear_rgb_to_oklab(np.vstack(ref_palette))
        for p_idx, target_ok in enumerate(ref_ok):
            min_d = float(np.min(np.linalg.norm(all_ok - target_ok, axis=1)))
            if min_d <= 0.14:
                palette_matched += 1
            else:
                palette_missing_hex.append(rgb_to_hex(linear_to_srgb(ref_palette[p_idx])))

    max_flashes_per_sec, worst_flash_window = _worst_second(raw_data["lum_pixels"], frames, fps)

    # Construção dos alertas no padrão Motion Lens
    target_label = sources["meshes"][0].name if sources["meshes"] else sources["target_name"]
    issues: list[Issue] = []

    # 1. cor_parada
    # O limiar e a duração são de 24 q/s: a mesma cor gravada a 60 anda menos por quadro e não está parada por isso
    pause_th, pause_frames = pause_th * 24.0 / fps, pause_frames * fps / 24.0
    if n >= 2 and sources["has_animated_color"]:
        p_start = None
        for i in range(1, n):
            if float(delta_e[i]) <= pause_th:
                if p_start is None:
                    p_start = i
            else:
                if p_start is not None and (i - p_start) >= pause_frames:
                    issues.append(Issue(
                        frame=int(frames[p_start]),
                        frame_end=int(frames[i - 1]),
                        kind="cor_parada",
                        category=CATEGORY_COLOR,
                        bone=target_label,
                        score=1.3,
                        detail=f"cor praticamente parada por {i - p_start} frames (ΔE <= {pause_th:.3f})",
                    ))
                p_start = None
        if p_start is not None and (n - p_start) >= pause_frames:
            issues.append(Issue(
                frame=int(frames[p_start]),
                frame_end=int(frames[n - 1]),
                kind="cor_parada",
                category=CATEGORY_COLOR,
                bone=target_label,
                score=1.3,
                detail=f"cor praticamente parada por {n - p_start} frames (ΔE <= {pause_th:.3f})",
            ))

    # 2. cor_pop
    if n >= 2:
        pop_idxs = np.where(delta_e[1:] > eff_pop_th)[0] + 1
        run_s = None
        run_peak = 0.0
        for i in pop_idxs:
            ii = int(i)
            val = float(delta_e[ii])
            if run_s is None:
                run_s = ii
                run_peak = val
            elif ii == prev_ii + 1:
                run_peak = max(run_peak, val)
            else:
                issues.append(Issue(
                    frame=int(frames[max(0, run_s - 1)]),
                    frame_end=int(frames[prev_ii]),
                    kind="cor_pop",
                    category=CATEGORY_COLOR,
                    bone=target_label,
                    score=min(4.0, run_peak / max(eff_pop_th, 1e-6)),
                    detail=f"salto brusco de cor ΔE={run_peak:.3f} (limiar {eff_pop_th:.3f})",
                    metadata={"delta_e": run_peak},
                ))
                run_s = ii
                run_peak = val
            prev_ii = ii
        if run_s is not None:
            issues.append(Issue(
                frame=int(frames[max(0, run_s - 1)]),
                frame_end=int(frames[prev_ii]),
                kind="cor_pop",
                category=CATEGORY_COLOR,
                bone=target_label,
                score=min(4.0, run_peak / max(eff_pop_th, 1e-6)),
                detail=f"salto brusco de cor ΔE={run_peak:.3f} (limiar {eff_pop_th:.3f})",
                metadata={"delta_e": run_peak},
            ))

    # 3. cor_flash (WCAG > 3 flashes/s)
    if max_flashes_per_sec > 3.0 and worst_flash_window is not None:
        issues.append(Issue(
            frame=int(worst_flash_window[0]),
            frame_end=int(worst_flash_window[1]),
            kind="cor_flash",
            category=CATEGORY_COLOR,
            bone=target_label,
            score=min(4.5, 2.2 + (max_flashes_per_sec - 3.0) * 0.4),
            detail=f"{max_flashes_per_sec:.1f} flashes/s (limite WCAG 3/s)",
            metadata={"flashes_per_sec": max_flashes_per_sec},
        ))

    # 4. cor_periodica
    if period is not None and periodicity_score >= 0.72 and period <= max(48, n // 2):
        issues.append(Issue(
            frame=int(frames[0]),
            frame_end=int(frames[-1]),
            kind="cor_periodica",
            category=CATEGORY_COLOR,
            bone=target_label,
            score=1.1 if period < 36 else 0.8,
            detail=f"padrao repetitivo detectado com periodo ~{period} frames (autocorr {periodicity_score:.2f})",
            metadata={"period_frames": int(period), "autocorrelation": round(periodicity_score, 3)},
        ))

    # 5. cor_loop_aberto
    if n >= 6 and loop_de > max(0.06, eff_pop_th * 0.45):
        issues.append(Issue(
            frame=int(frames[0]),
            frame_end=int(frames[-1]),
            kind="cor_loop_aberto",
            category=CATEGORY_COLOR,
            bone=target_label,
            score=min(2.5, loop_de / 0.08),
            detail=f"diferenca f{frames[0]} vs f{frames[-1]}: ΔE={loop_de:.3f} (loop aberto)",
            metadata={"loop_delta_e": round(loop_de, 4)},
            fix_ids=["fix_color_loop"],
        ))

    # 6. cor_paleta_incompleta
    if ref_palette and raw_data["has_visual_pixels"] and palette_matched < len(ref_palette):
        issues.append(Issue(
            frame=int(frames[0]),
            frame_end=int(frames[-1]),
            kind="cor_paleta_incompleta",
            category=CATEGORY_COLOR,
            bone=target_label,
            score=1.2,
            detail=f"{palette_matched}/{len(ref_palette)} cores da paleta de referencia apareceram",
            metadata={"matched": palette_matched, "expected": len(ref_palette), "missing_hex": palette_missing_hex},
        ))

    strip_srgb = linear_to_srgb(mean_rgb_lin)
    strip_hex = [rgb_to_hex(row) for row in strip_srgb]
    strip_rgb_list = [[round(float(c), 4) for c in row] for row in strip_srgb]

    result: dict[str, Any] = {
        "schema": "arenamon.motion-lens-color/1.0",
        "has_animated_color": True,
        "target_object": target_label,
        "materials": [
            {
                "name": m["material_name"],
                "action": m["action_name"],
                "fcurve_count": len(m["fcurves"]),
                "fcurves": [
                    {
                        "data_path": fci["data_path"],
                        "array_index": fci["array_index"],
                        "keys": fci["key_count"],
                    }
                    for fci in m["fcurves"]
                ],
            }
            for m in sources["animated_materials"]
        ],
        "mode": eff_mode,
        "resolution": eff_res,
        "pass_mode": eff_pass,
        "view_mode": raw_data.get("view_mode", eff_view),
        "cache_mode": "cold",
        "elapsed_ms": round((time.perf_counter() - t0) * 1000.0, 2),
        "frames": list(frames),
        "fps": round(fps, 3),
        "delta_e": [round(float(v), 5) for v in delta_e],
        "color_energy": [round(float(v), 5) for v in color_energy],
        "coverage": [round(float(v), 4) for v in coverage],
        "luminance": [round(float(v), 4) for v in relative_luminance(mean_rgb_lin)],
        "mean_delta_e": round(mean_de, 5),
        "peak_delta_e": round(peak_de, 5),
        "loop_delta_e": round(loop_de, 5),
        "coverage_min": round(float(np.min(coverage)), 4) if n else 0.0,
        "coverage_max": round(float(np.max(coverage)), 4) if n else 0.0,
        "coverage_mean": round(float(np.mean(coverage)), 4) if n else 0.0,
        "dominant_colors": dominant,
        "dominant_count": len(dominant),
        "dominant_per_frame_count": raw_data["dominant_per_frame_count"],
        "palette_expected_count": len(ref_palette) if raw_data["has_visual_pixels"] else 0,
        "palette_matched_count": palette_matched,
        "period_frames": int(period) if period is not None else None,
        "periodicity_score": round(periodicity_score, 4),
        "max_flashes_per_sec": round(max_flashes_per_sec, 2),
        "color_strip_hex": strip_hex,
        "color_strip_srgb": strip_rgb_list,
        "issues": [it.to_dict() for it in issues],
        "_issue_objects": issues,
    }

    # A medida nova entra no cache mesmo quando ele não foi lido: o Auto-Live parte dela
    if len(_COLOR_CACHE) >= _MAX_COLOR_CACHE_ENTRIES and cache_key not in _COLOR_CACHE:
        del _COLOR_CACHE[next(iter(_COLOR_CACHE))]
    _COLOR_CACHE[cache_key] = (fp, dict(result))

    return result


def read_color_metrics_summary(color_data: dict[str, Any] | None) -> dict[str, Any]:
    data = color_data or {}
    period = data.get("period_frames")
    return {
        "mean_delta_e": float(data.get("mean_delta_e", 0.0) or 0.0),
        "peak_delta_e": float(data.get("peak_delta_e", 0.0) or 0.0),
        "loop_delta_e": float(data.get("loop_delta_e", 0.0) or 0.0),
        "coverage_mean": float(data.get("coverage_mean", 0.0) or 0.0),
        "dominant_count": int(data.get("dominant_count", 0) or 0),
        "max_flashes_per_sec": float(data.get("max_flashes_per_sec", 0.0) or 0.0),
        "period_frames": int(period) if period is not None else None,
    }
