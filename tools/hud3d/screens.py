# Telas 3D das HUDs. Requer hud_kit.py ja executado no mesmo namespace.
import random, mathutils
IMG = r'C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone\tools\hud3d\img'
SY = {'ankh': 'turq', 'eye': 'lapis', 'scarab': 'mal', 'sun': 'rose', 'pyr': 'ocre', 'lotus': 'vio'}


def pose(cx=1.4, cz=1.0, dist=None, tx=0.0, tz=0.0):
    cam = bpy.data.objects['Camera']
    d = dist or abs(cam.location.y) if cam.location.y else 32
    cam.location = (cx, -32, cz)
    dirv = mathutils.Vector((tx, 0, tz)) - cam.location
    cam.rotation_mode = 'XYZ'
    cam.rotation_euler = dirv.to_track_quat('-Z', 'Y').to_euler()


def G(kind, cx, cy, s, col='gypsum', lay=0.2, name=None):
    """Glifo: Tripo para ankh/escaravelho, primitivas para os demais."""
    if col == 'gypsum': col = 'carve'
    if kind in ('scarab', 'eye') and s < 100: return prim(kind, cx, cy, s, col=col, lay=lay)
    if kind == 'ankh': return tripo(name or 'Ankh', 'ankh', cx, cy, s * 0.62, col=col, lay=lay, h=s)
    if kind == 'scarab':
        import os
        key = 'scarab2' if os.path.exists(os.path.join(MODELS, 'scarab2.glb')) else 'scarab'
        return tripo(name or 'Escaravelho', key, cx, cy, s, col=col, lay=lay, h=s)
    if kind == 'eye': return tripo(name or 'Olho', 'eye', cx, cy, s, col=col, lay=lay, h=s * 0.8)
    return prim(kind, cx, cy, s, col=col, lay=lay)


def pillar(name, x, y, w, h, col='stone'):
    o = slab(name, x, y, w, h, d=0.5, col=col, lay=-0.3, bevel=0.1)
    rnd = random.Random(len(name) + x)
    yy = y + 20
    while yy < y + h - 60:
        bh = rnd.randint(26, 64)
        slab(name + 'Estrato%d' % yy, x + rnd.randint(-4, 6), yy, w - rnd.randint(0, 10), bh, d=0.12, col=rnd.choice(['sand', 'stone', 'ocre']), lay=rnd.choice([0.06, 0.09, 0.12]), bevel=0.03)
        yy += bh + rnd.randint(8, 30)
    return o


def header(title, coins=True):
    disc('Voltar', 16, 16, 72, d=0.22, col='gypsum')
    label('VoltarS', '<', 52, 50, 44, align='CENTER', lay=0.28)
    label('Titulo', title, 108, 52, 40, lay=0.25)
    if coins:
        slab('Moedas', 520, 20, 180, 56, d=0.2, col='gold', rot=1); label('MoedasN', '1.240', 610, 48, 28, align='CENTER', lay=0.3)


def btn(name, txt, x, y, w, h, col='ocre', rot=0.0, lay=0.0):
    slab(name, x, y, w, h, d=0.28, col=col, rot=rot, lay=lay, bevel=0.07)
    label(name + 'L', txt, x + w / 2, y + h / 2, 30, align='CENTER', lay=lay + 0.34)


def build_game():
    clear_hud(); random.seed(4)
    pillar('PilarE', 0, 180, 116, 1020); pillar('PilarD', 604, 180, 116, 1020)
    slab('RetratoMoldura', 14, 12, 124, 124, d=0.18, col='gypsum', rot=-2)
    photo('RetratoRa', IMG + r'\por2.png', 22, 20, 108, 108, lay=0.2)
    label('Nome', 'RÁ', 150, 62, 60); label('Titulo', 'Deus do Sol', 152, 108, 21)
    slab('Pontos', 272, 16, 200, 120, d=0.24, col='gypsum', rot=1)
    label('PontosL', 'PONTOS', 290, 44, 20, lay=0.3); label('PontosN', '12.480', 290, 96, 50, lay=0.3)
    slab('Fase', 490, 16, 214, 120, d=0.24, col='gypsum', rot=-1)
    label('FaseL', 'FASE 3', 506, 44, 24, lay=0.3)
    disc('SolFase', 560, 70, 44, d=0.2, col='rose', lay=0.3)
    disc('Pausa', 648, 24, 48, d=0.22, col='ocre', lay=0.3)
    slab('Pausa1', 662, 38, 7, 22, d=0.1, col='stone', lay=0.5); slab('Pausa2', 676, 38, 7, 22, d=0.1, col='stone', lay=0.5)
    slab('Apep', 490, 148, 214, 40, d=0.2, col='grey', rot=0.5); label('ApepL', 'APEP x2', 530, 168, 22, lay=0.3)
    slab('Mumia', 490, 196, 214, 40, d=0.2, col='rose', rot=-0.5); label('MumiaL', 'MÚMIA x1', 530, 216, 22, lay=0.3)
    for i, g in enumerate(('scarab', 'ankh', 'lotus', 'eye', '')):
        disc('Rel%d' % i, 156 + i * 60, 150, 52, d=0.18, col='gypsum' if g else 'grey')
        if g: G(g, 156 + i * 60 + 26, 176, 34, col=SY[g], lay=0.22, name='RelG%d' % i)
    for i, g in enumerate(('scarab', 'sun', 'pyr', 'eye')):
        y = 320 + i * 200
        disc('Fei%d' % i, 14, y, 88, d=0.3, col='ocre'); G(g, 58, y + 44, 56, col='gypsum', lay=0.3, name='FeiG%d' % i)
    rows = ['ankh,scarab,sun,scarab,eye,pyr', 'pyr,eye,lotus,lotus,sun,ankh', 'sun,sun,eye,ankh,pyr,scarab', 'lotus,ankh,pyr,eye,eye,sun',
            'scarab,sun,scarab,lotus,ankh,ankh', 'eye,pyr,lotus,sun,scarab,pyr', 'ankh,lotus,eye,scarab,pyr,lotus']
    for r, row in enumerate(rows):
        for c, g in enumerate(row.split(',')):
            x = 128 + c * 78; y = 600 + r * 78
            lift = (r == 1 and c == 2)
            slab('T%d_%d' % (r, c), x, y, 72, 72, d=0.36, col=SY[g], lay=0.35 if lift else 0.0, rot=-4 if lift else 0, bevel=0.04)
            G(g, x + 36, y + 36, 46, col='gypsum', lay=0.36 + (0.35 if lift else 0), name='TG%d_%d' % (r, c))
    # cartucho de poder (Tripo) sobre laje
    slab('Poder', 120, 1190, 480, 76, d=0.28, col='gold', bevel=0.08)
    tripo('Cartucho', 'cartouche', 360, 1228, 470, col='gypsum', lay=0.3, h=72)
    label('PoderL', 'PODER', 360, 1228, 34, align='CENTER', lay=0.6)
    pose()


def build_pause():
    build_game()
    slab('Veu', 0, 0, 720, 1280, d=0.05, col='stone', lay=0.7)
    slab('Folha', 90, 250, 540, 790, d=0.4, col='gypsum', lay=0.8, rot=-1, bevel=0.09)
    label('PausaT', 'PAUSA', 360, 330, 90, align='CENTER', lay=1.25)
    ys = (420, 540, 660, 780, 900)
    for i, (t, c) in enumerate((('Continuar', 'gold'), ('Poderes', 'ocre'), ('Ajustes', 'ocre'), ('Recomeçar', 'ocre'), ('Sair para o menu', 'rose'))):
        btn('P%d' % i, t, 160, ys[i], 400, 96, col=c, rot=(-1) ** i * 0.8, lay=1.25)
    pose(1.0, 0.6)


def build_title():
    clear_hud()
    slab('Ceu', 0, 0, 720, 1280, d=0.1, col='turq', lay=-0.6)
    label('Egi', 'EGI', 60, 180, 150, lay=0.3); label('Stone', 'STONE', 60, 320, 150, lay=0.3)
    photo('Ra', IMG + r'\fig2.png', 350, 440, 380, None, lay=0.35)
    label('Sub', 'Pedras gravadas', 64, 430, 30, lay=0.3); label('Sub2', 'em um deserto', 64, 470, 30, lay=0.3); label('Sub3', 'que respira', 64, 510, 30, lay=0.3)
    btn('Jornada', 'JORNADA', 40, 780, 320, 104, col='gold', rot=-2)
    btn('Infinito', 'INFINITO', 76, 910, 320, 104, col='ocre', rot=1.5)
    btn('Desafio', 'DESAFIO DIÁRIO', 44, 1040, 340, 104, col='turq', rot=-1)
    for i, (g, t) in enumerate((('scarab', 'DEUSES'), ('sun', 'CONQ.'), ('eye', 'ALTAR'), ('pyr', 'AJUSTES'))):
        x = 60 + i * 160
        disc('Nav%d' % i, x, 1170, 92, d=0.25, col='gypsum'); G(g, x + 46, 1216, 56, col=SY[g], lay=0.3, name='NavG%d' % i)
    slab('Moedas', 520, 20, 180, 56, d=0.2, col='gold', rot=1); label('MoedasN', '1.240', 610, 48, 28, align='CENTER', lay=0.3)
    pose(1.2, 0.4)


def build_gods():
    clear_hud(); header('DEUSES', coins=False)
    slab('Fundo', 0, 0, 720, 1280, d=0.1, col='vio', lay=-0.6)
    photo('Anubis', IMG + r'\fig1.png', -40, 150, 500, None, lay=0.3)
    slab('Mold', 490, 140, 200, 200, d=0.2, col='gypsum', rot=-2); photo('Por', IMG + r'\por1.png', 500, 150, 180, 180, lay=0.3)
    label('Nome', 'ANÚBIS', 490, 420, 56, lay=0.3); label('Tit', 'Guardião dos Mortos', 490, 466, 24, lay=0.3)
    for i, (t, c) in enumerate((('Poder: pesa o coração', 'vio'), ('Passivo: pedras duram', 'gold'), ('Região: Necrópole', 'turq'))):
        slab('Cap%d' % i, 490, 522 + i * 56, 16, 16, d=0.08, col=c, lay=0.0).visible_shadow = False; label('CapT%d' % i, t, 516, 530 + i * 56, 19, lay=0.3)
    for i, c in enumerate(('rose', 'mal', 'vio', 'lapis', 'vio', 'gold', 'blood', 'turq')):
        disc('Sel%d' % i, 40 + i * 82, 1000, 66, d=0.2, col=c)
    btn('Jogar', 'JOGAR COM ANÚBIS', 100, 1110, 520, 110, col='gold')
    pose(1.0, 0.8)


def build_journey():
    clear_hud(); header('JORNADA')
    for i in range(30):
        r, c = divmod(i, 5); cc = 4 - c if r % 2 else c
        x = 24 + cc * 134; y = 200 + r * 150
        col = 'turq' if i == 26 else 'gold' if i == 25 else 'ocre' if i < 13 else 'gypsum'
        slab('Casa%d' % i, x, y, 120, 130, d=0.3, col=col, bevel=0.06)
        label('Num%d' % i, str(i + 1), x + 16, y + 20, 20, lay=0.35)
        if i == 25: G('ankh', x + 60, y + 70, 70, col='gold', lay=0.36, name='CasaG')
    G('scarab', 24 + 3 * 134 + 60, 200 + 2 * 150 + 65, 80, col='mal', lay=0.6, name='Peca')
    btn('Cont', 'CONTINUAR', 380, 1150, 320, 96, col='gold')
    pose(1.2, 0.6)


def build_ach():
    clear_hud(); header('CONQUISTAS')
    kinds = ['sun', 'scarab', 'ankh', 'eye', 'lotus', 'pyr', 'sun']
    for i in range(15):
        r, c = divmod(i, 3); x = 30 + c * 220; y = 200 + r * 200; u = i < 7
        slab('Ach%d' % i, x, y, 200, 180, d=0.3, col='gypsum' if u else 'grey', bevel=0.07)
        if u: G(kinds[i], x + 100, y + 80, 84, col=SY[kinds[i]], lay=0.32, name='AchG%d' % i)
        else: disc('Lock%d' % i, x + 70, y + 50, 60, d=0.15, col='grey', lay=0.3)
    pose(1.2, 0.6)


def build_altar():
    clear_hud(); header('ALTAR DE THOTH')
    disc('Altar', 200, 160, 320, d=0.5, col='turq'); G('scarab', 360, 320, 200, col='gold', lay=0.5, name='AltarG')
    btn('Girar', 'GIRAR O ALTAR (50 OURO)', 60, 520, 600, 100, col='gold')
    rel = ['ankh', 'eye', 'lotus', 'scarab', 'sun', 'pyr', 'ankh', None, None, None, None, None]
    for i, g in enumerate(rel):
        r, c = divmod(i, 4); x = 50 + c * 160; y = 700 + r * 170
        disc('Rel%d' % i, x, y, 130, d=0.25, col='gypsum' if g else 'grey')
        if g: G(g, x + 65, y + 65, 80, col=SY[g], lay=0.3, name='RelG%d' % i)
    pose(1.2, 0.6)


def build_settings():
    clear_hud(); header('AJUSTES', coins=False)
    for i, t in enumerate(('MÚSICA', 'EFEITOS')):
        label('S%d' % i, t, 60, 220 + i * 150, 30)
        slab('Trilho%d' % i, 60, 270 + i * 150, 520, 18, d=0.14, col='grey'); slab('Nivel%d' % i, 60, 270 + i * 150, 520 * (0.7 if i == 0 else 0.45), 18, d=0.2, col='gold', lay=0.05)
        disc('Botao%d' % i, 60 + 520 * (0.7 if i == 0 else 0.45) - 24, 255 + i * 150, 50, d=0.3, col='ocre')
    for i, (t, on) in enumerate((('VIBRAÇÃO', True), ('REDUZIR MOVIMENTO', False), ('REDUZIR FLASHES', True), ('TEXTO GRANDE', False))):
        y = 560 + i * 120; label('T%d' % i, t, 60, y + 36, 30)
        slab('Cx%d' % i, 570, y, 76, 76, d=0.25, col='mal' if on else 'gypsum', bevel=0.05)
        if on: G('ankh', 608, y + 38, 56, col='gold', lay=0.3, name='Ck%d' % i)
    btn('Pt', 'PORTUGUÊS', 60, 1080, 270, 90, col='gold'); btn('En', 'ENGLISH', 360, 1080, 270, 90, col='gypsum')
    pose(1.0, 0.6)


def build_card():
    clear_hud()
    slab('Veu', 0, 0, 720, 1280, d=0.05, col='stone', lay=-0.2)
    label('T', 'OFERENDA DE RÁ', 360, 160, 64, align='CENTER', lay=0.4)
    cards = [('clock', 'CLEPSIDRA', 'ocre'), ('scarab', 'ESCARAVELHO DE OURO', 'gold'), ('ankh', 'ANKH', 'turq')]
    for i, (g, t, c) in enumerate(cards):
        x = 30 + i * 226; y = 300 + (0 if i == 1 else 40)
        slab('Carta%d' % i, x, y, 210, 620, d=0.3, col='gypsum', rot=(i - 1) * -3, lay=0.4, bevel=0.09)
        if g == 'clock': prim('hourglass', x + 105, y + 150, 150, col=c, lay=0.8)
        else: G(g, x + 105, y + 150, 150, col=c, lay=0.8, name='CartaG%d' % i)
        label('CartaT%d' % i, t if len(t) < 12 else 'ESCARAVELHO', x + 105, y + 360, 24, align='CENTER', lay=0.8)
    btn('Pular', 'PULAR', 200, 1060, 320, 96, col='ocre')
    pose(0.8, 0.6)


def build_over():
    clear_hud()
    slab('Areia', 0, 0, 720, 1280, d=0.1, col='sand', lay=-0.6)
    label('T1', 'ENGOLIDO PELAS', 360, 230, 70, align='CENTER', lay=0.3); label('T2', 'AREIAS', 360, 320, 70, align='CENTER', lay=0.3)
    slab('Placar', 120, 420, 480, 260, d=0.3, col='gypsum', rot=1)
    label('P1', 'PONTOS', 360, 470, 26, align='CENTER', lay=0.4); label('P2', '12.480', 360, 560, 96, align='CENTER', lay=0.4); label('P3', 'Recorde 18.020', 360, 640, 28, align='CENTER', lay=0.4)
    photo('Seth', IMG + r'\fig3.png', 410, 770, 290, None, lay=0.35)
    btn('Novo', 'JOGAR DE NOVO', 40, 1000, 300, 100, col='gold'); btn('Menu', 'MENU', 40, 1130, 300, 90, col='gypsum')
    pose(1.2, 0.6)


import os, time
FR = r'C:\Users\zerke\AppData\Local\Temp\claude\s\004279806281\scratchpad\frames'
STILLS = r'C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone\tools\hud3d\render'


def prep():
    os.makedirs(FR, exist_ok=True); os.makedirs(STILLS, exist_ok=True)
    for m in list(bpy.data.materials):
        if m.name.startswith(('INK', 'T_', 'L_')): bpy.data.materials.remove(m)
    setup_scene(); sc = bpy.context.scene; sc.render.image_settings.file_format = 'PNG'
    bpy.data.linestyles['GrafiteSepia'].color = INK[:3]
    sc.eevee.taa_render_samples = 16


def shoot(name, frames=30):
    sc = bpy.context.scene
    BUILD[name](); fx_quality(135, 1.9)
    sc.render.filepath = STILLS + '\\' + name + '.png'; bpy.ops.render.render(write_still=True)
    t0 = time.time()
    for i in range(frames):
        t = i / frames * 2 * math.pi
        pose(3.2 * math.sin(t), 1.6 + 1.4 * math.cos(t))
        sc.render.filepath = FR + '\\%s_%03d.png' % (name, i); bpy.ops.render.render(write_still=True)
    return time.time() - t0


SCREENS = ['game', 'pause', 'title', 'gods', 'journey', 'ach', 'altar', 'settings', 'card', 'over']
BUILD = {'game': build_game, 'pause': build_pause, 'title': build_title, 'gods': build_gods, 'journey': build_journey,
         'ach': build_ach, 'altar': build_altar, 'settings': build_settings, 'card': build_card, 'over': build_over}
