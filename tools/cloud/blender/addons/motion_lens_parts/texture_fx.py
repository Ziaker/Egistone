"""Efeitos de textura e animação de opacidade (Alpha) não destrutivos para Blender 5.x."""
from __future__ import annotations

import math
from typing import Any

import bpy
import numpy as np

from .color_analysis import _collect_target_meshes, _shader_trees
from .common import _context, _restore_frame, _target_object
from .fixes.action_utils import assign_action_with_slot, refresh_frame, unique_action_name
from .fixes.color_loop import SCROLL_LABEL, close_tree_loop
from .models import CATEGORY_COLOR, Issue
from .sampler import iter_action_fcurves


TEXTURE_FX_PRESETS: tuple[tuple[str, str, str], ...] = (
    ("FADE_OUT", "Fade-Out (Alpha)", "Reduz a opacidade de Alpha Max para Alpha Min no intervalo"),
    ("FADE_IN", "Fade-In (Alpha)", "Aumenta a opacidade de Alpha Min para Alpha Max no intervalo"),
    ("PULSE_LOOP", "Pulso de Opacidade (Loop)", "Oscilacao periodica suave em loop fechado no Alpha"),
    ("DISSOLVE", "Dissolve Organico (Noise)", "Aplica Noise + Map Range animado no Alpha para dissolver/revelar a textura"),
    ("SCROLL_LOOP", "Scroll de Textura", "Desloca a textura ao longo do intervalo, sem mudar a opacidade; avisa se o loop nao fecha"),
)

FX_EASING_ITEMS: tuple[tuple[str, str, str], ...] = (
    ("SMOOTH", "Suave (Bezier)", "Desaceleracao e aceleracao suaves nas pontas"),
    ("LINEAR", "Linear", "Reducao/aumento em taxa constante"),
    ("EXPO", "Exponencial", "Queda rapida no inicio e assentamento longo"),
)


class TextureFxNotApplicable(RuntimeError):
    """O efeito nao se aplica ao alvo; nenhum material foi alterado."""


# Rotulos dos nos criados aqui: permitem reaplicar um efeito sem empilhar nos e ler a opacidade depois
_LBL_OPACITY_MIX = "ML_Opacity_Mix"
_LBL_OPACITY_MUL = "ML_Opacity_Mul"
_LBL_DISSOLVE_REST = "ML_Dissolve_Rest"
_LBL_DISSOLVE_NOISE = "ML_Dissolve_Noise"
_LBL_DISSOLVE_RANGE = "ML_Dissolve_Range"
_LBL_DISSOLVE_MUL = "ML_Dissolve_Mul"


_COPY_MARK = "motion_lens_copy"     # nos materiais criados aqui: a copia que outro efeito substitui pode sumir, o original nao

_TEXTURE_NODE_TYPES = {
    'TEX_IMAGE', 'TEX_NOISE', 'TEX_VORONOI', 'TEX_WAVE', 'TEX_MUSGRAVE', 'TEX_GRADIENT',
    'TEX_CHECKER', 'TEX_BRICK', 'TEX_MAGIC', 'TEX_GABOR',
}


def _unique_mat_name(base: str) -> str:
    if bpy.data.materials.get(base) is None:
        return base
    idx = 1
    while bpy.data.materials.get(f"{base}_{idx:02d}") is not None:
        idx += 1
    return f"{base}_{idx:02d}"


def _set_material_blended(mat) -> str:
    """Configura transparência compatível com Blender 5.x EEVEE."""
    # Desenha so a superficie da frente: com sobreposicao, partes internas da malha aparecem durante o fade
    if hasattr(mat, "use_transparency_overlap"):
        mat.use_transparency_overlap = False
    if hasattr(mat, "surface_render_method"):
        try:
            mat.surface_render_method = 'BLENDED'
            return 'BLENDED'
        except Exception:
            try:
                mat.surface_render_method = 'DITHERED'
                return 'DITHERED'
            except Exception:
                pass
    return str(getattr(mat, "surface_render_method", "UNKNOWN"))


# ---------------------------------------------------------------------------
# FCurves de sockets
# ---------------------------------------------------------------------------

def _socket_path(sock) -> str:
    return sock.path_from_id("default_value")


def _socket_fcurves(nt, sock) -> list[Any]:
    ad = getattr(nt, "animation_data", None)
    act = ad.action if ad else None
    if act is None:
        return []
    path = _socket_path(sock)
    return [fc for fc in iter_action_fcurves(act, getattr(ad, "action_slot", None)) if fc.data_path == path]


def _socket_drivers(nt, sock) -> list[Any]:
    ad = getattr(nt, "animation_data", None)
    path = _socket_path(sock)
    return [fc for fc in ad.drivers if fc.data_path == path] if ad else []


def _key_socket(nt, sock, keys: list[tuple[int, Any]], easing: str) -> None:
    """Grava as chaves no socket, substituindo as que ja existiam no intervalo, e aplica a curva so nelas."""
    f0, f1 = keys[0][0], keys[-1][0]
    for fc in _socket_fcurves(nt, sock):
        for i in range(len(fc.keyframe_points) - 1, -1, -1):
            if f0 <= fc.keyframe_points[i].co.x <= f1:
                fc.keyframe_points.remove(fc.keyframe_points[i], fast=True)
        fc.update()
    for frame, value in keys:
        sock.default_value = value
        sock.keyframe_insert("default_value", frame=frame)
    for fc in _socket_fcurves(nt, sock):
        for kp in fc.keyframe_points:
            if not (f0 <= kp.co.x <= f1):
                continue
            if easing == "LINEAR":
                kp.interpolation = 'LINEAR'
            elif easing == "EXPO":
                kp.interpolation = 'EXPO'
                kp.easing = 'EASE_OUT' if int(round(kp.co.x)) == f0 else 'EASE_IN_OUT'
            else:
                kp.interpolation = 'BEZIER'
                kp.handle_left_type = 'AUTO_CLAMPED'
                kp.handle_right_type = 'AUTO_CLAMPED'
        fc.update()


# ---------------------------------------------------------------------------
# Alvos: todas as malhas e todos os slots, com uma copia por material
# ---------------------------------------------------------------------------

def _collect_slots(meshes) -> list[tuple[Any, int]]:
    """(objeto, indice) de cada slot; malha sem slots entra com indice -1."""
    out = []
    for ob in meshes:
        if len(ob.material_slots):
            out.extend((ob, i) for i in range(len(ob.material_slots)))
        else:
            out.append((ob, -1))
    return out


def _copy_material(src_mat, suffix: str):
    """Copia o material e a sua Action: Material.copy() mantem a Action compartilhada com o original."""
    if _COPY_MARK not in src_mat:
        src_mat.use_fake_user = True            # sem usuario, o Blender descartaria o material original ao salvar
    dst = src_mat.copy()
    dst.use_fake_user = False
    dst.name = _unique_mat_name(f"{src_mat.name}_{suffix}")
    ad = getattr(dst.node_tree, "animation_data", None)
    if ad is not None and ad.action is not None:
        slot = getattr(ad, "action_slot", None)
        act = ad.action.copy()
        act.name = unique_action_name(f"{ad.action.name}_{suffix}")
        assign_action_with_slot(dst.node_tree, act, slot)
    return dst


def _assign_material(ob, slot_index: int, mat) -> None:
    if slot_index < 0:
        slot_index = 0
        if not len(ob.material_slots):          # o slot nasce vazio: a malha pode ser de outros objetos tambem
            ob.data.materials.append(None)
    slot = ob.material_slots[slot_index]
    # Malha compartilhada com outros objetos: vincula ao objeto para nao alterar os demais
    if slot.link == 'DATA' and (ob.data.users > 1 or ob.data.library is not None):
        slot.link = 'OBJECT'
    slot.material = mat


# ---------------------------------------------------------------------------
# Opacidade: multiplica o que o material ja tem, sem trocar shader nem apagar recorte
# ---------------------------------------------------------------------------

def _active_output(nt):
    return nt.get_output_node('EEVEE') or nt.get_output_node('ALL')


def _surface_source(nt):
    out = _active_output(nt)
    surf = out.inputs.get("Surface") if out is not None else None
    return surf.links[0].from_socket if (surf is not None and surf.links) else None


def _find_opacity_socket(nt):
    """Socket que controla a opacidade do material inteiro, ou None se ele ainda nao existe."""
    src = _surface_source(nt)
    if src is None:
        return None
    if src.node.type == 'BSDF_PRINCIPLED':
        return src.node.inputs.get("Alpha")
    if src.node.type == 'MIX_SHADER' and src.node.label == _LBL_OPACITY_MIX:
        return src.node.inputs[0]
    return None


def _ensure_opacity_socket(nt):
    sock = _find_opacity_socket(nt)
    if sock is not None:
        return sock
    # Emission, Mix Shader, grupos etc.: mistura o resultado final com transparencia
    src = _surface_source(nt)
    surf = _active_output(nt).inputs["Surface"]
    transp = nt.nodes.new("ShaderNodeBsdfTransparent")
    transp.location = (src.node.location.x, src.node.location.y + 140.0)
    mix = nt.nodes.new("ShaderNodeMixShader")
    mix.label = _LBL_OPACITY_MIX
    mix.location = (src.node.location.x + 200.0, src.node.location.y + 140.0)
    mix.inputs[0].default_value = 1.0
    nt.links.new(transp.outputs[0], mix.inputs[1])
    nt.links.new(src, mix.inputs[2])
    nt.links.new(mix.outputs[0], surf)
    return mix.inputs[0]


def _insert_multiply(nt, sock, label: str):
    """Insere Multiply antes de `sock`, preservando link, valor e animacao atuais. Retorna o fator livre."""
    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = 'MULTIPLY'
    mul.label = label
    mul.location = (sock.node.location.x - 200.0, sock.node.location.y - 140.0)
    if sock.links:
        nt.links.new(sock.links[0].from_socket, mul.inputs[0])
    else:
        curves = _socket_fcurves(nt, sock) + _socket_drivers(nt, sock)
        mul.inputs[0].default_value = sock.default_value
        for fc in curves:
            fc.data_path = _socket_path(mul.inputs[0])
    mul.inputs[1].default_value = 1.0
    nt.links.new(mul.outputs[0], sock)
    return mul.inputs[1]


def _opacity_control(nt, sock):
    """Socket de valor livre onde a curva de fade/pulso e gravada."""
    if sock.links:
        node = sock.links[0].from_node
        if node.type == 'MATH' and node.label == _LBL_OPACITY_MUL:
            return node.inputs[1]
    elif not _socket_drivers(nt, sock) and (sock.default_value >= 1.0 - 1e-6 or _socket_fcurves(nt, sock)):
        return sock
    return _insert_multiply(nt, sock, _LBL_OPACITY_MUL)


def _apply_opacity_curve(nt, preset: str, f0: int, f1: int, lo_a: float, hi_a: float, easing: str) -> None:
    ctrl = _opacity_control(nt, _ensure_opacity_socket(nt))
    if preset == "FADE_OUT":
        keys = [(f0, hi_a), (f1, lo_a)]
    elif preset == "FADE_IN":
        keys = [(f0, lo_a), (f1, hi_a)]
    else:  # PULSE_LOOP
        steps = max(4, min(24, (f1 - f0) // 2))
        mid, amp = 0.5 * (hi_a + lo_a), 0.5 * (hi_a - lo_a)
        by_frame = {}
        for i in range(steps + 1):
            step = int(round(i * (f1 - f0) / steps))
            by_frame[f0 + step] = max(0.0, min(1.0, mid + amp * math.cos(math.tau * step / (f1 - f0))))
        keys = sorted(by_frame.items())
        easing = "SMOOTH"
    _key_socket(nt, ctrl, keys, easing)


# Largura da borda do dissolve, na escala do ruido
_DISSOLVE_EDGE = 0.2
# Limiar central -> fracao da superficie ainda visivel. Medido em 3 milhoes de pontos do Noise Texture
# (Detail 3). O ruido se concentra perto de 0.5: mover o limiar em linha reta dissolveria tudo no meio.
_DISSOLVE_MIDS = (0.06, 0.15, 0.20, 0.25, 0.30, 0.35, 0.40, 0.45, 0.50,
                  0.55, 0.60, 0.65, 0.70, 0.75, 0.80, 0.85, 0.94)
_DISSOLVE_VISIBLE = (1.0, 0.99998, 0.99951, 0.99572, 0.97894, 0.93165, 0.8358, 0.68578, 0.49977,
                     0.31387, 0.16394, 0.06822, 0.02103, 0.00425, 0.00049, 0.00003, 0.0)


def _ease(t: float, easing: str) -> float:
    if t <= 0.0 or t >= 1.0:
        return max(0.0, min(1.0, t))
    if easing == "LINEAR":
        return t
    if easing == "EXPO":
        return 1.0 - 2.0 ** (-10.0 * t)
    return t * t * (3.0 - 2.0 * t)


def _dissolve_mid(visible: float) -> float:
    return float(np.interp(1.0 - visible, [1.0 - v for v in _DISSOLVE_VISIBLE], _DISSOLVE_MIDS))


def _apply_dissolve(nt, f0: int, f1: int, lo_a: float, hi_a: float, easing: str, noise_scale: float, world_scale: float) -> None:
    mr = next((n for n in nt.nodes if n.label == _LBL_DISSOLVE_RANGE), None)
    noise = next((n for n in nt.nodes if n.label == _LBL_DISSOLVE_NOISE), None)
    if mr is None or noise is None:
        sock = _ensure_opacity_socket(nt)
        factor = _insert_multiply(nt, sock, _LBL_DISSOLVE_MUL)
        x, y = factor.node.location
        # A posicao antes da pose: pela coordenada Object, os furos andariam pela pele quando o personagem se mexe
        rest = nt.nodes.new("ShaderNodeAttribute")
        rest.label = _LBL_DISSOLVE_REST
        rest.attribute_name = "rest_position"
        rest.location = (x - 600.0, y - 200.0)
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.label = _LBL_DISSOLVE_NOISE
        noise.location = (x - 400.0, y - 200.0)
        noise.inputs["Detail"].default_value = 3.0
        mr = nt.nodes.new("ShaderNodeMapRange")
        mr.label = _LBL_DISSOLVE_RANGE
        mr.location = (x - 200.0, y - 200.0)
        mr.clamp = True
        nt.links.new(rest.outputs["Vector"], noise.inputs["Vector"])
        nt.links.new(noise.outputs["Fac"], mr.inputs["Value"])
        nt.links.new(mr.outputs["Result"], factor)
    # A malha pode estar em centimetros, com o objeto em 0,01: o desenho segue o tamanho que se ve
    noise.inputs["Scale"].default_value = max(0.5, float(noise_scale)) * world_scale
    mr.inputs["To Min"].default_value = lo_a
    mr.inputs["To Max"].default_value = hi_a
    # A curva escolhida rege a area visivel (1 -> 0) no intervalo inteiro; o limiar acompanha a distribuicao
    steps = max(1, min(24, f1 - f0))
    mids = {}
    for i in range(steps + 1):
        frame = f0 + int(round(i * (f1 - f0) / steps))
        mids[frame] = _dissolve_mid(1.0 - _ease((frame - f0) / float(f1 - f0), easing))
    half = 0.5 * _DISSOLVE_EDGE
    _key_socket(nt, mr.inputs["From Min"], [(f, m - half) for f, m in sorted(mids.items())], "SMOOTH")
    _key_socket(nt, mr.inputs["From Max"], [(f, m + half) for f, m in sorted(mids.items())], "SMOOTH")


# ---------------------------------------------------------------------------
# Scroll: desloca a coordenada que cada textura ja usa
# ---------------------------------------------------------------------------

def _scroll_textures(nt) -> list[Any]:
    if nt is None:
        return []
    # Textura solta, ou de uma dimensao so, nao mostraria deslocamento nenhum
    return [n for n in nt.nodes if n.type in _TEXTURE_NODE_TYPES and n.inputs.get("Vector") is not None and n.inputs["Vector"].enabled
            and any(s.is_linked for s in n.outputs)]


def _scroll_closes_loop(node, delta: tuple[float, float, float]) -> bool:
    """True quando deslocar `delta` devolve a textura exatamente ao ponto de partida."""
    if all(abs(d) < 1e-6 for d in delta):
        return True

    def _is_multiple(value: float, period: float) -> bool:
        return abs(value / period - round(value / period)) < 1e-4

    if node.type == 'TEX_IMAGE' and node.projection == 'FLAT':
        period = {'REPEAT': 1.0, 'MIRROR': 2.0}.get(node.extension)
        return period is not None and all(_is_multiple(d, period) for d in delta[:2])
    if node.type == 'TEX_CHECKER' and not node.inputs["Scale"].links:
        scale = float(node.inputs["Scale"].default_value)
        return all(_is_multiple(d * scale, 1.0) for d in delta) and _is_multiple(sum(delta) * scale, 2.0)
    return False


def _apply_scroll(nt, f0: int, f1: int, delta: tuple[float, float, float]) -> list[str]:
    """Insere um Mapping em cada coordenada usada pelas texturas; retorna as que nao fecham o loop."""
    mappings: dict[Any, Any] = {}
    not_closed = []
    default_tc = None
    for node in _scroll_textures(nt):
        vec = node.inputs["Vector"]
        if not _scroll_closes_loop(node, delta):
            not_closed.append(node.label or node.name)
        src = vec.links[0].from_socket if vec.links else None
        if src is not None and src.node.label == SCROLL_LABEL:
            mappings[src] = src.node
            continue
        if src is None:
            # Mesma coordenada implicita do Blender: UV para imagem, Generated para procedural
            if default_tc is None:
                default_tc = nt.nodes.new("ShaderNodeTexCoord")
                default_tc.location = (node.location.x - 400.0, node.location.y)
            src = default_tc.outputs["UV" if node.type == 'TEX_IMAGE' else "Generated"]
        key = (src.node.name, src.identifier)
        mapping = mappings.get(key)
        if mapping is None:
            mapping = nt.nodes.new("ShaderNodeMapping")
            mapping.label = SCROLL_LABEL
            mapping.location = (node.location.x - 200.0, node.location.y)
            nt.links.new(src, mapping.inputs["Vector"])
            mappings[key] = mapping
        nt.links.new(mapping.outputs["Vector"], vec)
    for mapping in mappings.values():
        _key_socket(nt, mapping.inputs["Location"], [(f0, (0.0, 0.0, 0.0)), (f1, delta)], "LINEAR")
    return not_closed


def apply_texture_fx_preset(
    context=None,
    target_obj=None,
    preset: str = "FADE_OUT",
    frame_start: int | None = None,
    frame_end: int | None = None,
    min_alpha: float = 0.0,
    max_alpha: float = 1.0,
    easing: str = "SMOOTH",
    noise_scale: float = 6.0,
    scroll_delta: tuple[float, float, float] = (1.0, 0.0, 0.0),
) -> dict[str, Any]:
    """Anima textura/opacidade em copias dos materiais de todas as malhas e slots do alvo."""
    context = _context(context)
    scene = context.scene
    obj = target_obj if target_obj is not None else _target_object(context)
    meshes = _collect_target_meshes(obj)
    if not meshes:
        raise RuntimeError("Selecione um objeto Mesh ou Armature com malhas")

    preset_u = (preset or "FADE_OUT").upper()
    if preset_u not in {p[0] for p in TEXTURE_FX_PRESETS}:
        raise ValueError(f"Preset de textura invalido: {preset}")
    is_scroll = preset_u == "SCROLL_LOOP"

    f0 = int(frame_start if frame_start is not None else scene.frame_start)
    f1 = int(frame_end if frame_end is not None else scene.frame_end)
    if f1 <= f0:
        f1 = f0 + 24

    lo_a = max(0.0, min(1.0, float(min_alpha)))
    hi_a = max(0.0, min(1.0, float(max_alpha)))
    ease_u = (easing or "SMOOTH").upper()
    delta = tuple(float(v) for v in scroll_delta)
    suffix = f"ML_{preset_u}"

    context.view_layer.update()                 # a escala no mundo, se um script acabou de muda-la
    # 1. Separa o que pode receber o efeito antes de alterar qualquer material
    warnings: list[str] = []
    targets = []
    skipped = set()
    for ob, idx in _collect_slots(meshes):
        src = ob.material_slots[idx].material if idx >= 0 else None
        if not ob.is_editable:
            reason = f"'{ob.name}' vem de outro arquivo; crie uma Library Override dele para aplicar o efeito"
        elif is_scroll:
            reason = "" if (src is not None and _scroll_textures(src.node_tree)) else "sem textura para rolar"
            if reason and src is not None and any(_scroll_textures(nt) for nt in _shader_trees(src)[1:]):
                reason = "a textura esta dentro de um grupo de nos, que o efeito nao abre"
        elif src is None:
            reason = ""
        else:
            reason = "" if (src.node_tree and _surface_source(src.node_tree)) else "sem shader ligado na saida"
        if not reason:
            targets.append((ob, idx, src))
            continue
        name = f"'{src.name}'" if src is not None else f"slot vazio de '{ob.name}'"
        if name not in skipped:
            skipped.add(name)
            warnings.append(f"{name}: {reason}; mantido intacto")
    if not targets:
        raise TextureFxNotApplicable(f"{preset_u} nao aplicado. {'; '.join(warnings)}")

    # 2. Uma copia por material, reutilizada em todos os slots que o usam
    copies: dict[Any, Any] = {}
    applied = []
    render_mode = ""
    not_closed: list[str] = []
    for ob, idx, src in targets:
        key = src.name_full if src is not None else None
        dst = copies.get(key)
        if dst is None:
            if src is None:
                dst = bpy.data.materials.new(_unique_mat_name(f"{ob.name}_{suffix}"))
            else:
                dst = _copy_material(src, suffix)
            dst[_COPY_MARK] = True
            copies[key] = dst
            nt = dst.node_tree
            if is_scroll:
                open_nodes = _apply_scroll(nt, f0, f1, delta)
                if open_nodes:
                    not_closed.append(f"{src.name} ({', '.join(open_nodes)})")
            else:
                _set_material_blended(dst)
                if preset_u == "DISSOLVE":
                    _apply_dissolve(nt, f0, f1, lo_a, hi_a, ease_u, noise_scale, max(map(abs, ob.matrix_world.to_scale())) or 1.0)
                else:
                    _apply_opacity_curve(nt, preset_u, f0, f1, lo_a, hi_a, ease_u)
            render_mode = render_mode or str(getattr(dst, "surface_render_method", "UNKNOWN"))
        _assign_material(ob, idx, dst)
        if preset_u == "DISSOLVE":
            ob.add_rest_position_attribute = True
        ad = getattr(dst.node_tree, "animation_data", None)
        applied.append({
            "object": ob.name,
            "slot": max(idx, 0),
            "source_material": src.name if src is not None else "",
            "result_material": dst.name,
            "action": ad.action.name if (ad and ad.action) else "",
        })
    if not_closed:
        warnings.append("o loop do scroll nao fecha (textura que nao se repete): " + "; ".join(not_closed))

    refresh_frame(scene)
    first = applied[0]
    return {
        "schema": "arenamon.motion-lens-texture-fx/1.0",
        "object": first["object"],
        "source_material": first["source_material"],
        "result_material": first["result_material"],
        "materials": applied,
        "preset": preset_u,
        "surface_render_method": render_mode,
        "frames": [f0, f1],
        "alpha_range": [lo_a, hi_a],
        "easing": ease_u,
        "action": first["action"],
        "loop_closed": (not not_closed) if is_scroll else None,
        "warnings": warnings,
    }


def _target_materials(meshes) -> list[Any]:
    out = []
    for ob in meshes:
        for slot in ob.material_slots:
            if slot.material is not None and slot.material not in out:
                out.append(slot.material)
    return out


def _loop_range(scene, trees) -> tuple[int, int]:
    """Do primeiro ao ultimo quadro das Actions destes shaders ou, sem nenhuma, da cena."""
    actions = [nt.animation_data.action for nt in trees if nt.animation_data and nt.animation_data.action]
    ranges = [act.frame_range for act in actions if act.frame_range[1] - act.frame_range[0] >= 1.0]
    if not ranges:
        return scene.frame_start, scene.frame_end
    return int(round(min(r[0] for r in ranges))), int(round(max(r[1] for r in ranges)))


def _eval_opacity(sock) -> float:
    """Opacidade animada no quadro atual. Texturas e outros nos variam por pixel e contam como 1."""
    if not sock.links:
        return float(sock.default_value)
    node = sock.links[0].from_node
    if node.type == 'VALUE':
        return float(node.outputs[0].default_value)
    if node.type == 'REROUTE':
        return _eval_opacity(node.inputs[0])
    if node.type == 'MATH' and node.operation == 'MULTIPLY':
        return _eval_opacity(node.inputs[0]) * _eval_opacity(node.inputs[1])
    if node.type == 'MAP_RANGE' and node.label == _LBL_DISSOLVE_RANGE:
        mid = 0.5 * (float(node.inputs["From Min"].default_value) + float(node.inputs["From Max"].default_value))
        lo, hi = float(node.inputs["To Min"].default_value), float(node.inputs["To Max"].default_value)
        return lo + (hi - lo) * float(np.interp(mid, _DISSOLVE_MIDS, _DISSOLVE_VISIBLE))
    return 1.0


def _shader_opacity(sock) -> float:
    """Opacidade do shader ligado nesta entrada, pelas misturas com Transparent que houver no caminho."""
    node = sock.links[0].from_node if sock.links else None
    if node is None:
        return 1.0
    if node.type == 'REROUTE':
        return _shader_opacity(node.inputs[0])
    if node.type == 'BSDF_PRINCIPLED':
        return max(0.0, min(1.0, _eval_opacity(node.inputs["Alpha"])))
    if node.type == 'MIX_SHADER':
        fac = max(0.0, min(1.0, _eval_opacity(node.inputs[0])))
        return (1.0 - fac) * _shader_opacity(node.inputs[1]) + fac * _shader_opacity(node.inputs[2])
    return 0.0 if node.type == 'BSDF_TRANSPARENT' else 1.0


def _opacity_source_mode(nt, sock) -> str:
    stack, seen = [sock], set()
    while stack:
        cur = stack.pop()
        for lk in cur.links:
            node = lk.from_node
            if node.label == _LBL_DISSOLVE_RANGE:
                return "dissolve_map_range"
            if node.name not in seen:
                seen.add(node.name)
                stack.extend(node.inputs)
    return "bsdf_alpha" if sock.node.type == 'BSDF_PRINCIPLED' else "mix_shader"


def analyze_opacity_animation(
    context=None,
    target_obj=None,
    frames: list[int] | None = None,
    pop_threshold: float = 0.25,
) -> dict[str, Any]:
    """Lê e audita a curva de opacidade de cada material do alvo.

    Os campos de topo descrevem o material com maior variacao; `materials` traz todos.
    """
    context = _context(context)
    scene = context.scene
    obj = target_obj if target_obj is not None else _target_object(context)
    sources = []
    for mat in _target_materials(_collect_target_meshes(obj)):
        nt = getattr(mat, "node_tree", None)
        if nt is None:
            continue
        src = _surface_source(nt)
        kind = src.node.type if src is not None else ""
        if kind in ('BSDF_PRINCIPLED', 'MIX_SHADER'):
            sources.append((mat, nt, src.node.inputs["Alpha" if kind == 'BSDF_PRINCIPLED' else 0]))
    if not sources:
        return {"has_opacity_data": False, "issues": []}

    if frames is None:
        first, last = _loop_range(scene, [nt for _mat, nt, _sock in sources])
        frames = list(range(first, last + 1))
    if not frames:
        return {"has_opacity_data": False, "issues": []}

    curves: list[list[float]] = [[] for _ in sources]
    with _restore_frame(scene):
        for f in frames:
            scene.frame_set(int(f))
            for vals, (_mat, nt, _sock) in zip(curves, sources):
                vals.append(_shader_opacity(_active_output(nt).inputs["Surface"]))

    issues: list[Issue] = []
    per_material = []
    for (mat, nt, sock), vals in zip(sources, curves):
        arr = np.asarray(vals, dtype=np.float64)
        diffs = np.abs(np.diff(arr))
        op_span = float(np.ptp(arr))
        loop_delta = float(abs(arr[-1] - arr[0]))
        mat_issues: list[Issue] = []

        # Pop brusco de opacidade
        for rel_i in np.where(diffs > pop_threshold)[0]:
            idx = int(rel_i) + 1
            val = float(diffs[rel_i])
            mat_issues.append(Issue(
                frame=int(frames[idx - 1]),
                frame_end=int(frames[idx]),
                kind="alpha_pop",
                category=CATEGORY_COLOR,
                bone=mat.name,
                score=min(3.5, val / max(pop_threshold, 1e-6)),
                detail=f"salto brusco de opacidade Δα={val:.3f} (limiar {pop_threshold:.3f})",
            ))

        # Loop aberto de opacidade (somente se houve animação real)
        if op_span > 0.04 and loop_delta > 0.06:
            mat_issues.append(Issue(
                frame=int(frames[0]),
                frame_end=int(frames[-1]),
                kind="alpha_loop_aberto",
                category=CATEGORY_COLOR,
                bone=mat.name,
                score=min(2.2, loop_delta / 0.12),
                detail=f"opacidade f{frames[0]}={arr[0]:.2f} vs f{frames[-1]}={arr[-1]:.2f} (loop aberto)",
                fix_ids=["fix_color_loop"],
            ))
        issues.extend(mat_issues)
        per_material.append({
            "has_alpha_animation": op_span > 1e-3,
            "material": mat.name,
            "source_mode": _opacity_source_mode(nt, sock),
            "surface_render_method": str(getattr(mat, "surface_render_method", "UNKNOWN")),
            "opacity": [round(float(x), 4) for x in arr],
            "opacity_min": round(float(np.min(arr)), 4),
            "opacity_max": round(float(np.max(arr)), 4),
            "opacity_mean": round(float(np.mean(arr)), 4),
            "peak_delta_alpha": round(float(np.max(diffs)) if diffs.size else 0.0, 4),
            "loop_delta_alpha": round(loop_delta, 4),
        })

    main = max(per_material, key=lambda m: m["opacity_max"] - m["opacity_min"])
    return {
        "schema": "arenamon.motion-lens-opacity/1.0",
        "has_opacity_data": True,
        "frames": list(frames),
        **main,
        "materials": per_material,
        "issues": [it.to_dict() for it in issues],
    }


def fix_opacity_loop(context=None, target_obj=None, blend_frames: int = 8) -> dict[str, Any]:
    """Fecha suavemente o loop das curvas de todos os materiais do alvo, em copias das Actions.

    O deslocamento do SCROLL_LOOP fica de fora: fecha-lo faria a textura voltar para tras no fim.
    """
    context = _context(context)
    obj = target_obj if target_obj is not None else _target_object(context)
    trees = [mat.node_tree for mat in _target_materials(_collect_target_meshes(obj)) if mat.node_tree is not None]
    first, last = _loop_range(context.scene, trees)
    done = [close_tree_loop(nt, first, last, blend_frames, "ML_AlphaLoop") for nt in trees]
    cloned, modified = [name for name, _count in done if name], sum(count for _name, count in done)
    refresh_frame(context.scene)
    return {"cloned_action": cloned[0] if cloned else "", "cloned_actions": cloned, "modified_curves": modified}
