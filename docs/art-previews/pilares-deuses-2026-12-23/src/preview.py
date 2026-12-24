"""Quick clay look at the sculpts (Workbench, orthographic) before painting. preview.shot('anubis', z, h, file, low=False)"""
import bpy
from math import pi
C = dict(obsidiana='2c2a4c', ouro='c98f3c', linho='e6d6b4', fogo='54c8ff', hora='54c8ff', capa='7a3a66', tunica='2f6257', pelo='3a2c34', orelha='8a5443', olho='f0b040', nariz='100c12',
         coracao='b23a2a', pena='f2e8d8', fundo='181426', placa_an='1f1d3a', arenito='d99a62', manto='d2482c', sol='ff3c14', raio='f8e6c0', turquesa='2fa8a4', turquesa_p='2b9aa0', corda='dcae62',
         palha='e2b566', anil='5a4fa0', pena_t='2f9fa0', pena_r='d0603a', placa_ra='f0cf90', conta_t='2fb4ac', conta_g='e8a840', bico='f0b03c', kohl='141014')


def shot(name, z, h, out, low=False, ry=900):
    sc = bpy.context.scene
    for c in sc.collection.children:
        c.hide_render = c.name not in ((f'{name}_L', f'{name}_R') if not low else ('Jogo',))
    if low:
        for o in bpy.data.collections['Jogo'].objects:
            o.hide_render = not o.name.startswith('low_' + name)
    for m in bpy.data.materials:
        if m.name in C:
            v = [int(C[m.name][i:i + 2], 16) / 255 for i in (0, 2, 4)]
            m.diffuse_color = [x ** 2.2 for x in v] + [1]
    sc.render.engine = 'BLENDER_WORKBENCH'
    s = sc.display.shading
    s.light, s.color_type, s.show_cavity, s.show_shadows = 'STUDIO', 'MATERIAL', True, False
    sc.view_settings.view_transform = 'Standard'
    sc.render.film_transparent = False
    a = []
    for side, x in (('L', -.775), ('R', 6.775)):
        cam = bpy.data.objects.get('pv') or bpy.data.objects.new('pv', bpy.data.cameras.new('pv'))
        if cam.name not in sc.collection.objects:
            sc.collection.objects.link(cam)
        cam.data.type, cam.data.ortho_scale = 'ORTHO', max(h, 1.6)
        cam.location, cam.rotation_euler = (x, -20, z), (pi / 2, 0, 0)
        sc.camera = cam
        sc.render.resolution_y, sc.render.resolution_x, sc.render.resolution_percentage = ry, round(ry * 1.6 / h), 100
        sc.render.image_settings.file_format = 'PNG'
        sc.render.filepath = out + side + '.png'
        bpy.ops.render.render(write_still=True)
    for c in sc.collection.children:
        c.hide_render = False
