"""Evidências: a tela de desenho, as folhas, a rota, os gráficos, o vídeo e o pacote. Python puro: não abre o Blender."""
from __future__ import annotations

from dataclasses import replace
import json
import math
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest import mock
import zlib

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))

from motion_lens_parts import models  # noqa: E402
from motion_lens_parts.throw import evidence, evidence_family, evidence_route, evidence_sheets, evidence_video, raster, synth  # noqa: E402
from motion_lens_parts.throw.analyze import analyze_track  # noqa: E402
from motion_lens_parts.throw.camera import Camera  # noqa: E402
from motion_lens_parts.throw.evidence_draw import WIDE, Labels, Shot, paint_details, placer, pose  # noqa: E402
from motion_lens_parts.throw.evidence_view import AFTER, BEFORE, JUDGE, View, alert_name, alert_text, number, passage_numbers, signed  # noqa: E402
from motion_lens_parts.throw.evidence_words import WORDS, accents  # noqa: E402
from motion_lens_parts.throw.mathx import area  # noqa: E402
from motion_lens_parts.throw.result import Take  # noqa: E402
from motion_lens_parts.throw.track import load_tracks  # noqa: E402


OLD = load_tracks(os.path.join(HERE, "dados", "giro_antigo.json"))
NOW = load_tracks(os.path.join(HERE, "dados", "giro_jogo.json"))
FFMPEG = shutil.which("ffmpeg")
FRAME = 1.0 / 60.0


def with_alerts(track, *kinds):
    """Relatório com alertas fabricados, na estrutura de `Take.issue`."""
    report = analyze_track(track)
    take = Take(track)
    known = {
        "tranco_para_tras": (models.CATEGORY_HANDOFF, "direcao", 1, 124.0, "handoff_direction_deg"),
        "troca_de_forma": (models.CATEGORY_HANDOFF, "esticao", 1, 0.29, "handoff_shape_per_frame"),
        "teletransporte": (models.CATEGORY_SCREEN, "posicao", 4, 1.47, "step_silhouettes"),
        "giro_solto": (models.CATEGORY_HANDOFF, "giro", 4, 29.0, "spin_reverse_deg"),
        "velocidade_solta_do_gesto": (models.CATEGORY_HANDOFF, "velocidade", 4, 4.8, "accel_burst"),
    }
    report.issues = []
    for kind in kinds:
        category, channel, frame, measured, limit = known[kind]
        report.issues.append(take.issue(category, kind, channel, track.release_time + frame * FRAME, measured, limit, "texto do alerta",
                                        cause="causa do alerta", change="mudanca pedida"))
    return report


def decoded(path, size):
    """A imagem lida por outro programa: prova que o arquivo vale fora daqui."""
    raw = subprocess.run([FFMPEG, "-loglevel", "error", "-i", path, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.uint8).reshape(-1, size[1], size[0], 3)


class Folder(unittest.TestCase):
    """Cada teste grava em uma pasta própria, apagada no fim."""

    def setUp(self):
        self._dir = tempfile.TemporaryDirectory()
        self.addCleanup(self._dir.cleanup)

    def out(self, name):
        return os.path.join(self._dir.name, name)

    def check(self, path, least=300):
        width, height = raster.png_size(path)
        self.assertLessEqual(max(width, height), WIDE)
        self.assertGreater(min(width, height), least)
        self.assertGreater(len(np.unique(raster.read_png(path).reshape(-1, 3), axis=0)), 50)


class Png(Folder):
    def test_ida_e_volta(self):
        rng = np.random.default_rng(1)
        image = rng.integers(0, 256, (37, 53, 3), dtype=np.uint8)
        raster.write_png(self.out("a.png"), image)
        self.assertTrue(np.array_equal(raster.read_png(self.out("a.png")), image))
        self.assertEqual(raster.png_size(self.out("a.png")), (53, 37))
        if FFMPEG:
            self.assertTrue(np.array_equal(decoded(self.out("a.png"), (53, 37))[0], image))

    def test_le_todos_os_filtros_e_formatos(self):
        rng = np.random.default_rng(2)
        for color, step in ((0, 1), (2, 3), (4, 2), (6, 4)):
            image = np.cumsum(rng.integers(0, 9, (11, 14, step)), axis=1).astype(np.uint8)
            rows = b"".join(self._filtered(image, y, y % 5, step) for y in range(11))
            with open(self.out("f.png"), "wb") as handle:
                handle.write(raster.PNG_HEAD + raster._chunk(b"IHDR", struct.pack(">IIBBBBB", 14, 11, 8, color, 0, 0, 0))
                             + raster._chunk(b"IDAT", zlib.compress(rows)) + raster._chunk(b"IEND", b""))
            want = np.repeat(image[..., :1], 3, axis=2) if step < 3 else image[..., :3]
            self.assertTrue(np.array_equal(raster.read_png(self.out("f.png")), want), f"tipo {color}")

    @staticmethod
    def _filtered(image, y, kind, step):
        row = image[y].ravel().astype(int)
        up = image[y - 1].ravel().astype(int) if y else np.zeros_like(row)
        left = np.concatenate((np.zeros(step, dtype=int), row[:-step]))
        corner = np.concatenate((np.zeros(step, dtype=int), up[:-step]))
        guess = left + up - corner
        a, b, c = abs(guess - left), abs(guess - up), abs(guess - corner)
        paeth = np.where((a <= b) & (a <= c), left, np.where(b <= c, up, corner))
        rest = row - [np.zeros_like(row), left, up, (left + up) // 2, paeth][kind]
        return bytes([kind]) + (rest % 256).astype(np.uint8).tobytes()

    def test_arquivo_estragado_e_erro_claro(self):
        raster.write_png(self.out("a.png"), np.zeros((4, 4, 3), dtype=np.uint8))
        with open(self.out("a.png"), "r+b") as handle:
            handle.seek(45)
            handle.write(b"\xff")
        with self.assertRaisesRegex(ValueError, "corrompido"):
            raster.read_png(self.out("a.png"))
        with open(self.out("b.png"), "wb") as handle:
            handle.write(b"isto nao e uma imagem")
        with self.assertRaisesRegex(ValueError, "nao e um PNG"):
            raster.read_png(self.out("b.png"))

    def test_png_animado(self):
        frames = [np.zeros((30, 40, 3), dtype=np.uint8) for _ in range(4)]
        for k, frame in enumerate(frames[1:3], 1):
            frame[5 * k:5 * k + 6, 3 * k:3 * k + 9] = (200, 40 * k, 7)
        frames[3][:] = frames[2]                            # quadro repetido também tem de voltar
        times = [1 / 60, 1 / 60, 0.6, 0.25]
        raster.write_apng(self.out("a.png"), zip(frames, times))
        back = raster.read_frames(self.out("a.png"))
        self.assertEqual(len(back), 4)
        for (image, seconds), want, wait in zip(back, frames, times):
            self.assertTrue(np.array_equal(image, want))
            self.assertAlmostEqual(seconds, wait, delta=0.0006)
        self.assertTrue(np.array_equal(raster.read_png(self.out("a.png")), frames[0]))
        if FFMPEG:
            self.assertTrue(np.array_equal(decoded(self.out("a.png"), (40, 30))[0], frames[0]))


class Drawing(unittest.TestCase):
    def test_formas_tem_o_tamanho_pedido(self):
        def ink(draw):
            canvas = raster.Canvas(120, 90)
            draw(canvas)
            return canvas.rgb[..., 0].astype(float) / 255.0

        white = (255, 255, 255)
        self.assertAlmostEqual(ink(lambda c: c.disc((60, 45), 20, white)).sum(), math.pi * 400, delta=8)
        self.assertAlmostEqual(ink(lambda c: c.polygon([[10.3, 10], [90, 20], [80, 70.6], [20, 60]], white)).sum(),
                               area(np.array([[10.3, 10], [90, 20], [80, 70.6], [20, 60]])), delta=20)
        self.assertAlmostEqual(ink(lambda c: c.rect(10.25, 5.5, 50.5, 25, white)).sum(), 40.25 * 19.5, delta=2)
        self.assertAlmostEqual(ink(lambda c: c.line([[10, 45], [110, 45]], 4, white)).sum(), 400 + math.pi * 4, delta=6)

    def test_linha_transparente_nao_escurece_na_emenda(self):
        canvas = raster.Canvas(80, 40)
        canvas.line([[10, 20], [40, 20], [70, 20], [40, 20]], 6, (200, 200, 200), 0.5)
        self.assertEqual(int(canvas.rgb.max()), 100)

    def test_vizinhos_sem_emenda(self):
        canvas = raster.Canvas(60, 40)
        canvas.patches([[[10, 5], [50, 5], [50, 17.4], [10, 17.4]], [[10, 17.4], [50, 17.4], [50, 35], [10, 35]]], [(90, 90, 90), (90, 90, 90)])
        self.assertTrue(np.all(canvas.rgb[8:32, 14:46] == 90))

    def test_fora_da_tela_nao_quebra(self):
        canvas = raster.Canvas(40, 30, (9, 9, 9))
        for x, y in ((-500, 10), (500, 10), (10, -500), (10, 500)):
            canvas.disc((x, y), 8, (255, 0, 0))
            canvas.text(x, y, "fora", 12, (255, 0, 0), halo=(0, 0, 0))
            canvas.line([[x, y], [x + 5, y]], 2, (255, 0, 0))
            canvas.polygon([[x, y], [x + 5, y], [x, y + 5]], (255, 0, 0))
        self.assertTrue(np.all(canvas.rgb == 9))
        canvas.text(-10, 12, "metade", 12, (255, 0, 0))
        canvas.disc((40, 30), 9, (255, 0, 0))
        self.assertTrue(np.any(canvas.rgb != 9))

    def test_fonte_tem_o_portugues_inteiro(self):
        letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
        accents = "ÁÀÂÃÉÊÍÓÔÕÚÜÇáàâãéêíóôõúüç"
        signs = ".,:;!?'\"()[]+-–*/=<>%&_|°²×±≤≥→←↑↓º"
        box = [p.tolist() for p in raster._glyph("一")[0]]
        seen = {}
        for char in letters + accents + signs:
            shape = [p.tolist() for p in raster._glyph(char)[0]]
            self.assertNotEqual(shape, box, f"sem desenho: {char}")
            seen.setdefault(str(shape), []).append(char)
        self.assertEqual([chars for chars in seen.values() if len(chars) > 1], [["°", "º"]])
        self.assertTrue(len(box))

    def test_texto_cabe_onde_foi_medido(self):
        for size in (11, 12.5, 18):
            for bold in (False, True):
                text = "Direção muda 124° no voo+1 (gjpqy), ÂÇÕ"
                width = raster.text_width(text, size, bold)
                canvas = raster.Canvas(int(width) + 40, 60)
                canvas.text(20, 36, text, size, (255, 255, 255), bold=bold)
                rows, cols = np.nonzero(canvas.rgb[..., 0] > 60)
                self.assertGreaterEqual(cols.min(), 18)
                self.assertLessEqual(cols.max(), 20 + width + 1.5)
                capital = raster.Canvas(40, 60)
                capital.text(10, 36, "H", size, (255, 255, 255), bold=bold)
                tall = np.nonzero(capital.rgb[..., 0].max(axis=1) > 100)[0]
                self.assertAlmostEqual(tall[-1] - tall[0] + 1, size, delta=1.0)

    def test_quebra_de_linha(self):
        text = "A janela acompanha a carta, sempre na mesma escala; a miniatura mostra a tela inteira"
        lines = raster.wrap(text, 12, 200)
        self.assertEqual(" ".join(lines), text)
        self.assertTrue(all(raster.text_width(line, 12) <= 200 for line in lines))


class Card(unittest.TestCase):
    """A carta desenhada tem de estar onde a câmera do jogo a põe."""

    def shot(self, view, i, scale=1.0):
        canvas = raster.Canvas(900, 900)
        return Shot(canvas, view.track.px[i], scale)

    @staticmethod
    def paint(shot, view, i):
        shot.canvas.stamp(pose(shot, view, i))
        paint_details(shot, view, i)

    def test_centro_no_pixel_gravado(self):
        for tracks in (OLD, NOW):
            for name in ("Giro_rapido_0", "Giro_calmo_2", "Giro_medio_1"):
                view = View(tracks[name])
                tr = view.track
                for i in range(view.start, len(tr)):
                    shot = self.shot(view, i)
                    flat = replace(tr, bend=None)
                    at = placer(shot, flat, i)([0.0, 0.0])
                    self.assertLess(float(np.linalg.norm(at - 450.0)), 0.01, f"{name} {i}")

    def test_o_que_foi_pintado_cobre_a_silhueta(self):
        view = View(NOW["Giro_rapido_2"])
        for i in range(view.start, view.contact + 1, 2):
            shot = self.shot(view, i)
            self.paint(shot, view, i)
            painted = shot.canvas.rgb.max(axis=2) > 20
            rows, cols = np.nonzero(painted)
            outline = shot.at(view.track.silhouettes[i])
            for got, want in ((cols.min(), outline[:, 0].min()), (cols.max() + 1, outline[:, 0].max()), (rows.min(), outline[:, 1].min()),
                              (rows.max() + 1, outline[:, 1].max())):
                self.assertAlmostEqual(got, want, delta=2.6)

    def test_frente_verso_e_canto(self):
        def color(view, i, uv):
            shot = self.shot(view, i, 2.0)
            self.paint(shot, view, i)
            x, y = placer(shot, view.track, i)(uv)
            return int(shot.canvas.rgb[int(y), int(x)].sum())

        view = View(NOW["Giro_calmo_1"])
        hand, slot = view.track.cut - 1, len(view.track) - 1
        self.assertGreater(view.face(hand), 0.5)            # na mão, de frente
        self.assertLess(view.face(slot), -0.4)              # no slot, de costas
        middle, corner, other = (0.6, 0.0), (-0.9, 0.9), (0.9, 0.9)
        self.assertGreater(color(view, hand, middle), 500)
        self.assertLess(color(view, hand, corner), 300)
        self.assertGreater(color(view, hand, other), 500)
        self.assertLess(color(view, slot, middle), 330)
        self.assertGreater(color(view, slot, corner), 450)  # o mesmo canto da carta, agora visto por trás
        self.assertLess(color(view, slot, other), 330)
        # De frente, o canto do número fica no alto, à esquerda
        x, y = placer(self.shot(view, hand), view.track, hand)(corner)
        self.assertLess(x, 450.0)
        self.assertLess(y, 450.0)


class Images(Folder):
    def test_folha_traz_todos_os_quadros(self):
        for tracks, name in ((OLD, "Giro_rapido_0"), (NOW, "Giro_calmo_2")):
            track = tracks[name]
            contact = Take(track).contact
            with mock.patch.object(evidence_sheets, "_paint_step", wraps=evidence_sheets._paint_step) as step:
                files = evidence.write_sheet(track, self.out("folha.png"), with_alerts(track, "tranco_para_tras", "troca_de_forma", "teletransporte", "giro_solto"))
            drawn = [call.args[2] for call in step.call_args_list]
            self.assertEqual(drawn, list(range(max(track.cut - 8, 0), contact + 1)))
            self.assertEqual(files, [self.out("folha_1.png"), self.out("folha_2.png")])
            for file in files:
                self.check(file)

    def test_carta_e_fantasma_cabem_na_janela(self):
        for track in (OLD["Giro_calmo_2"], NOW["Giro_rapido_0"]):
            view = View(track)
            side = evidence_sheets._span(view, view.start, view.contact)
            for i in range(view.start, view.contact + 1):
                low, high = evidence_sheets._window(view, i, side)
                for k in (i, max(i - 1, 0)):
                    self.assertTrue(np.all(view.track.silhouettes[k] >= low) and np.all(view.track.silhouettes[k] <= high))

    def test_alerta_marca_o_quadro_certo(self):
        track = OLD["Giro_rapido_1"]
        view = View(track, with_alerts(track, "tranco_para_tras", "teletransporte"))
        marked = [view.flight(i) for i in range(len(view.track)) if view.alerts_at(i)]
        self.assertEqual(marked, [1, 4])
        self.assertEqual(alert_text(view.alerts_at(view.track.cut)[0]), "Tranco para trás: 124 graus (limite 20)")
        report = with_alerts(track, "troca_de_forma", "velocidade_solta_do_gesto")
        self.assertEqual([alert_text(i) for i in report.issues],
                         ["Troca de forma, esticão: 29% por quadro (limite 3%)", "Velocidade solta do gesto: 4,8x o gesto (limite 3)"])
        self.assertEqual(alert_name({"kind": "pulo_de_posicao", "bone": "posicao"}), "Pulo de posição")

    def test_rota_sem_rotulo_por_cima_de_rotulo(self):
        class Spy(Labels):
            def __init__(self, *args):
                super().__init__(*args)
                made.append(self)

        for name in ("Giro_rapido_0", "Giro_calmo_2"):
            made = []
            with mock.patch.object(evidence_route, "Labels", Spy):
                self.check(evidence.write_route(NOW[name], self.out("rota.png"), OLD[name], with_alerts(NOW[name], "tranco_para_tras", "teletransporte")))
            route, close = made
            self.assertGreater(len(route.boxes), 30, name)
            self.assertGreater(len(close.boxes), 2, name)
            for labels in made:
                for k, a in enumerate(labels.boxes):
                    self.assertTrue(0 <= a[0] and 0 <= a[1] and a[2] <= labels.canvas.width and a[3] <= labels.canvas.height)
                    for b in labels.boxes[k + 1:]:
                        self.assertFalse(a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3])

    def test_graficos(self):
        report = with_alerts(OLD["Giro_rapido_0"], "tranco_para_tras", "troca_de_forma", "teletransporte", "giro_solto", "velocidade_solta_do_gesto")
        self.check(evidence.write_graphs(OLD["Giro_rapido_0"], self.out("g.png"), None, report))
        self.check(evidence.write_graphs(NOW["Giro_calmo_2"], self.out("g.png"), OLD["Giro_calmo_2"]))

    def test_comparacao_alinha_pelo_instante_de_soltar(self):
        with mock.patch.object(evidence_sheets, "_compare_cell", wraps=evidence_sheets._compare_cell) as cell:
            files = evidence.write_compare(OLD["Giro_medio_1"], NOW["Giro_medio_1"], self.out("c.png"))
        self.assertEqual(len(files), 2)
        for file in files:
            self.check(file)
        flights = [(call.args[3].look.name, call.args[3].flight(call.args[4])) for call in cell.call_args_list]
        self.assertEqual(flights[0::2], [("Antes", k) for k in range(-3, 25)])
        self.assertEqual(flights[1::2], [("Depois", k) for k in range(-3, 25)])


class Family(Folder):
    def test_um_quadro_por_slot_e_versao(self):
        with mock.patch.object(evidence_family, "_paint_routes", wraps=evidence_family._paint_routes) as routes:
            path = evidence.write_family(NOW, self.out("c.png"), OLD)
        self.check(path)
        cells = [(call.args[2].name, [view.track.name for view in call.args[1]]) for call in routes.call_args_list]
        self.assertEqual(cells, [(look, [f"Giro_{force}_{slot}" for force in ("calmo", "medio", "rapido")]) for look in ("Antes", "Depois") for slot in range(3)])

    def test_muitos_gestos_viram_cinco_espalhados_pela_forca(self):
        many = {f"g{k}": synth.make_throw(gesture=(0.0, -300.0 * k), name=f"g{k}") for k in range(12)}
        with mock.patch.object(evidence_family, "_paint_table", wraps=evidence_family._paint_table) as table:
            self.check(evidence.write_family(many, self.out("c.png")))
        views = table.call_args.args[4]
        speeds = [view.take.gesture_speed for view in views]
        self.assertEqual(len(views), evidence_family.MOST)
        self.assertEqual(speeds, sorted(speeds))
        self.assertGreater(speeds[-1], 3000.0)              # o mais forte e o parado nunca ficam de fora
        self.assertLess(speeds[0], 100.0)

    def test_um_gesto_por_slot_nao_tem_conjunto(self):
        self.assertIsNone(evidence.write_family({n: NOW[n] for n in ("Giro_calmo_0", "Giro_calmo_1")}, self.out("c.png")))
        self.assertFalse(os.path.exists(self.out("c.png")))


class Words(unittest.TestCase):
    def test_e_com_e_sem_acento(self):
        for text, want in (
            ("Nao e um pulo de um quadro so: a mudanca vem crescendo", "Não é um pulo de um quadro só: a mudança vem crescendo"),
            ("a media do voo e 82, e nos vizinhos 30 e 40", "a média do voo é 82, e nos vizinhos 30 e 40"),
            ("O giro e feito de dois pedacos, e nao de um", "O giro é feito de dois pedaços, e não de um"),
            ("esta gravacao tem 30; o lado esta preso ao slot", "esta gravação tem 30; o lado está preso ao slot"),
            ("nao da para saber o ritmo da mao", "não dá para saber o ritmo da mão"),
            ("Parta da rotacao e chegue a do voo", "Parta da rotação e chegue à do voo"),
            ("pilar NAO_AVALIADO em Giro_medio_1, canal esticao", "pilar NAO_AVALIADO em Giro_medio_1, canal esticão"),
            ("Direção já com acento, px/s2", "Direção já com acento, px/s²"),
        ):
            self.assertEqual(accents(text), want)
            self.assertEqual(accents(want), want)

    def test_nenhum_alerta_mostra_palavra_sem_acento(self):
        """Terminações que em português sempre levam acento: pega o texto novo cuja palavra falta em `WORDS`."""
        bare = re.compile(r"\b\w*(?:cao|coes|soes|ancia|encia|avel|ivel|oria|ario|orio)\b", re.I)
        for name, track in OLD.items():
            for issue in analyze_track(track).issues:
                meta = issue.metadata
                for text in (alert_text(issue), accents(" ".join((issue.detail, meta["cause"], meta["change"])))):
                    left = {w.lower() for w in bare.findall(text) if w.lower() != "trajetória"}
                    self.assertFalse(left, f"{name}: {text}")
        self.assertTrue(all(plain != right for plain, right in WORDS.items()))


class Numbers(unittest.TestCase):
    def test_numero_escrito(self):
        for value, digits, want in ((-0.04, 1, "0,0"), (-0.05, 2, "-0,05"), (0.0, 2, "0,00"), (-12.34, 0, "-12"), (1.474, None, "1,47"), (-0.0, None, "0")):
            self.assertEqual(number(value, digits), want)
        self.assertEqual([signed(v) for v in (-0.2, 0.0, 0.5, -0.5, 1.6, -46.2)], ["0", "0", "0", "0", "+2", "-46"])

    def test_tabela_do_criador(self):
        """Os números que o criador mediu nas gravações antigas, no pedido dele."""
        table = {
            "Giro_rapido_0": (3338, -98, 3056, 138, 15995), "Giro_rapido_1": (3311, -84, 3044, 138, 11657),
            "Giro_rapido_2": (3483, -70, 3029, 41, 16431), "Giro_calmo_0": (0, None, 2907, 138, 17190), "Giro_calmo_2": (0, None, 2907, 41, 19628),
        }
        for name, (speed, angle, first, turn, peak) in table.items():
            n = passage_numbers(OLD[name])
            self.assertAlmostEqual(n["release_speed_px_s"], speed, delta=2.0, msg=name)
            self.assertAlmostEqual(n["first_speed_px_s"], first, delta=2.0, msg=name)
            self.assertAlmostEqual(n["first_direction_deg"], turn, delta=1.0, msg=name)
            self.assertAlmostEqual(n["peak_speed_px_s"], peak, delta=2.0, msg=name)
            if angle is None:
                for key in ("release_direction_deg", "gesture_direction_deg", "direction_change_deg", "speed_ratio"):
                    self.assertIsNone(n[key], key)
            else:
                self.assertAlmostEqual(n["release_direction_deg"], angle, delta=1.0, msg=name)

    def test_maior_passo(self):
        n = passage_numbers(OLD["Giro_calmo_2"])
        self.assertAlmostEqual(n["biggest_step_px"], 327, delta=1)
        self.assertEqual(n["biggest_step_frame"], 5)

    def test_sem_arraste_nao_inventa(self):
        track = OLD["Giro_rapido_0"]
        part = slice(track.cut, None)
        n = passage_numbers(replace(track, t=track.t[part], pos=track.pos[part], base=track.base[part], px=track.px[part], corpo=track.corpo[part],
                                             bend=track.bend[part], finger=None, cut=0))
        for key in ("release_speed_px_s", "gesture_speed_px_s", "direction_change_deg", "speed_ratio", "stretch_release", "bend_release", "spin_release_deg_frame"):
            self.assertIsNone(n[key], key)


class Movies(Folder):
    def times(self, track):
        """Quantos quadros o vídeo tem de ter: o trecho normal, o trecho à metade e as duas pausas."""
        film = evidence_video.Film([track], ["x"], [AFTER], None, evidence_video.WIDTH)
        span = film.lead + film.end
        hold = round(evidence_video.HOLD_S * evidence_video.FPS)
        return sum(math.ceil(span * evidence_video.FPS / speed - 1e-6) + hold for speed in (1.0, 0.5))

    def test_slow_motion_never_leaves_the_recorded_way(self) -> None:
        """No teletransporte o vídeo lento liga as duas poses gravadas: a carta não pode aparecer onde nunca esteve."""
        from motion_lens_parts.throw.track import load_tracks
        for name, track in load_tracks(os.path.join(HERE, "dados", "giro_antigo.json")).items():
            slow, real = View(track, None, fps=240.0).track, np.asarray(track.px)
            for k in range(track.cut, len(track) - 1):
                between = np.asarray(slow.px)[(slow.t >= track.t[k] - 1e-6) & (slow.t <= track.t[k + 1] + 1e-6)]
                lo, hi = np.minimum(real[k], real[k + 1]) - 25.0, np.maximum(real[k], real[k + 1]) + 25.0
                self.assertTrue(np.all((between >= lo) & (between <= hi)), (name, k + 1 - track.cut, between.round(), lo, hi))

    def test_says_why_there_is_no_heading(self) -> None:
        from motion_lens_parts.throw.track import load_tracks
        held = load_tracks(os.path.join(HERE, "dados", "giro_solto_da_mao.json"))
        self.assertEqual(View(held["Giro_calmo_0"]).held_still, "o gesto parou antes de soltar")
        self.assertTrue(View(held["Giro_medio_0"]).resting)
        self.assertIn("o dedo puxava", View(held["Giro_medio_0"]).held_still)

    def test_says_when_the_camera_changed(self) -> None:
        from motion_lens_parts.throw.evidence_route import _moved
        from motion_lens_parts.throw.track import load_tracks
        old, held = (load_tracks(os.path.join(HERE, "dados", name))["Giro_rapido_0"] for name in ("giro_antigo.json", "giro_solto_da_mao.json"))
        self.assertTrue(_moved(held, old))
        self.assertFalse(_moved(held, held))
        self.assertFalse(_moved(held, None))

    @unittest.skipUnless(FFMPEG, "sem ffmpeg")
    def test_mp4(self):
        track = NOW["Giro_rapido_1"]
        path, kind = evidence.write_video([OLD["Giro_rapido_1"], track], self.out("v.mp4"), speeds=(1.0, 0.5))
        self.assertEqual(kind, "mp4")
        info = subprocess.run([FFMPEG, "-i", path, "-f", "null", "-"], capture_output=True, text=True, encoding="utf-8").stderr
        self.assertRegex(info, r"Video: h264 .*yuv420p")
        self.assertRegex(info, r"60 fps")
        self.assertEqual(int(re.findall(r"frame=\s*(\d+)", info)[-1]), self.times(track))
        # Um quadro decodificado é o quadro desenhado: posição, cor e nada trocado
        film = evidence_video.Film([OLD["Giro_rapido_1"], track], ["Antes", "Depois"], [BEFORE, AFTER], None, evidence_video.WIDTH)
        want = next(rgb.copy() for k, (rgb, _s) in enumerate(film.frames((1.0,))) if k == 12)
        got = decoded(path, (film.back.width, film.back.height))[12]
        self.assertLess(float(np.abs(got.astype(int) - want.astype(int)).mean()), 4.0)

    def test_sem_ffmpeg_vira_png_animado(self):
        track = NOW["Giro_rapido_0"]
        with mock.patch.object(evidence_video.shutil, "which", return_value=None):
            path, kind = evidence.write_video(track, self.out("v.mp4"), speeds=(1.0, 0.5))
        self.assertEqual((kind, os.path.basename(path)), ("apng", "v.png"))
        frames = raster.read_frames(path)
        film = evidence_video.Film([track], ["x"], [AFTER], None, evidence_video.WIDTH // 2)
        span = film.lead + film.end
        self.assertAlmostEqual(sum(s for _f, s in frames), span + span / 0.5 + 2 * evidence_video.HOLD_S, delta=0.15)
        self.assertGreater(len(frames), 60)

    def test_ffmpeg_que_falha_vira_png_animado(self):
        # O próprio Python no lugar do ffmpeg: ele recusa os argumentos e sai com erro no meio da escrita
        with mock.patch.object(evidence_video.shutil, "which", return_value=sys.executable):
            path, kind = evidence.write_video(NOW["Giro_rapido_0"], self.out("v.mp4"), speeds=(1.0,))
        self.assertEqual(kind, "apng")
        self.assertGreater(len(raster.read_frames(path)), 30)


class Odd(Folder):
    """Gravações incompletas ou diferentes: nada quebra, e a imagem diz o que faltou."""

    def everything(self, track, expect):
        view = View(track)
        self.assertTrue(any(expect in note for note in view.notes), view.notes)
        files = evidence.write_sheet(track, self.out("s.png")) + [evidence.write_route(track, self.out("r.png")), evidence.write_graphs(track, self.out("g.png"))]
        files += evidence.write_compare(track, track, self.out("c.png"))
        for file in files:
            self.assertLessEqual(max(raster.png_size(file)), WIDE)
        passage_numbers(track)
        return view

    def test_sem_dedo(self):
        self.everything(replace(NOW["Giro_rapido_0"], finger=None), "dedo")

    def test_sem_camera(self):
        view = self.everything(replace(NOW["Giro_rapido_0"], camera=None, px=None), "câmera")
        px, screen = view.track.px, view.track.camera.screen
        self.assertTrue(np.all(px > 0.0) and np.all(px < np.array(screen)))    # o movimento inteiro cabe na vista automática

    def test_sem_arraste(self):
        track = NOW["Giro_rapido_0"]
        part = slice(track.cut, None)
        self.everything(replace(track, t=track.t[part], pos=track.pos[part], base=track.base[part], px=track.px[part], corpo=track.corpo[part],
                                bend=track.bend[part], finger=None, cut=0), "arraste")

    def test_gravada_a_240(self):
        track = synth.make_throw(fps=240.0, gesture=(900.0, -2500.0))
        view = self.everything(track, "240")
        self.assertAlmostEqual(view.track.fps, 60.0, delta=0.01)
        self.assertAlmostEqual(view.track.release_time, track.release_time, delta=1e-9)

    def test_gravada_a_30(self):
        track = NOW["Giro_rapido_0"].resampled(30.0)
        self.assertEqual(len(evidence.write_sheet(track, self.out("s.png"))), 1)
        evidence.write_compare(track, track, self.out("c.png"))

    def test_objeto_qualquer_com_camera_em_movimento(self):
        track = synth.make_throw()
        n = len(track)
        cam = track.camera
        moving = Camera(cam.origin + np.column_stack((np.linspace(0.0, 0.4, n), np.zeros(n), np.zeros(n))), np.repeat(cam.basis[None], n, axis=0), cam.half, cam.screen)
        box = np.array([[x, y, z] for x in (-0.5, 0.5) for y in (-0.7, 0.7) for z in (-0.2, 0.2)])
        odd = replace(track, camera=moving, px=None, outline=box, bend=None, corpo=None, trails=[[[[500.0, 900.0], [520.0, 1000.0]]]] * n)
        evidence.write_sheet(odd, self.out("s.png"))
        evidence.write_route(odd, self.out("r.png"))
        evidence.write_graphs(odd, self.out("g.png"))
        with mock.patch.object(evidence_video.shutil, "which", return_value=None):
            evidence.write_video(odd, self.out("v.mp4"), speeds=(1.0,))


class Pack(Folder):
    def test_pacote_completo(self):
        names = ("Giro_rapido_0", "Giro_calmo_2")
        folder = self.out("pacote")
        manifest = evidence.write_pack({n: NOW[n] for n in names}, folder, before={names[0]: OLD[names[0]]})
        with open(os.path.join(folder, "manifest.json"), encoding="utf-8") as handle:
            text = handle.read()
        self.assertEqual(json.loads(text), json.loads(json.dumps(manifest)))
        listed = {f["path"] for f in manifest["files"]}
        self.assertEqual(listed | {"manifest.json", "index.html"}, set(os.listdir(folder)))
        for item in manifest["files"]:
            path = os.path.join(folder, item["path"])
            self.assertEqual(item["bytes"], os.path.getsize(path))
            self.assertGreater(item["width"], 300)
            self.assertTrue(item["shows"] and item["how_to_read"])
            if path.endswith(".png"):
                self.assertEqual((item["width"], item["height"]), raster.png_size(path))
        kinds = {n: sorted(f["kind"] for f in manifest["files"] if f["track"] == n) for n in names}
        self.assertEqual(kinds[names[0]], ["compare", "compare", "graphs", "route", "sheet", "sheet", "sheet", "sheet", "video"])
        self.assertEqual(kinds[names[1]], ["graphs", "route", "sheet", "sheet", "video"])
        self.assertEqual(manifest["without_before"], [names[1]])
        self.assertEqual(manifest["tracks"][names[0]]["label"], "Rápido, esquerda")
        self.assertIn("before", manifest["tracks"][names[0]])

        with open(os.path.join(folder, "index.html"), encoding="utf-8") as handle:
            page = handle.read()
        for path in listed:
            self.assertIn(f'"{path}', page)
        self.assertIn('lang="pt-BR"', page)
        self.assertIn("width=device-width", page)
        self.assertIn(JUDGE, page)
        self.assertNotRegex(page, r"(?:src|href)=\"(?:https?:)?//")     # nada de rede
        for word in ("aprovad", "validad"):
            self.assertNotIn(word, (page + text).lower())

    def test_conjunto_fala_por_nomes_de_gente(self):
        names = ("Giro_calmo_0", "Giro_rapido_0")
        open(self.out("v.mp4"), "wb").close()
        with (mock.patch.object(evidence, "make_video", return_value=(self.out("v.mp4"), "mp4", 2, 2)),
              mock.patch.object(evidence, "write_compare", return_value=[]), mock.patch.object(evidence, "write_sheet", return_value=[])):
            evidence.write_pack({n: NOW[n] for n in names}, self._dir.name, before={n: OLD[n] for n in names})
        with open(self.out("index.html"), encoding="utf-8") as handle:
            part = re.sub("<[^>]*>", " ", handle.read().split('<section id="conjunto">')[1].split("</section>")[0])
        self.assertIn('Giro, slot da esquerda: o lado da rota ignora o gesto', part)
        self.assertIn('em "Rápido, esquerda" o gesto ia para a esquerda', part)
        self.assertNotRegex(part, r"slot \d|Giro_|\d\.\d")

    def test_aviso_nao_entra_nas_imagens(self):
        track = OLD["Giro_rapido_1"]
        report = with_alerts(track, "teletransporte", "tranco_para_tras")
        report.issues[0].severity = "INFO"
        report.issues[0].metadata["reflex_of"] = "tranco_para_tras"
        self.assertEqual([a.kind for a in View(track, report).alerts], ["tranco_para_tras"])

    def test_usa_os_relatorios_recebidos(self):
        name = "Giro_rapido_1"
        track = NOW[name]
        with mock.patch.object(evidence, "make_video", return_value=(self.out("v.mp4"), "mp4", 2, 2)):
            open(self.out("v.mp4"), "wb").close()
            manifest = evidence.write_pack({name: track}, self._dir.name, {name: with_alerts(track, "teletransporte")}, title="Título meu & <seu>")
        alerts = manifest["tracks"][name]["after"]["alerts"]
        self.assertEqual([a["kind"] for a in alerts], ["teletransporte"])
        with open(self.out("index.html"), encoding="utf-8") as handle:
            page = handle.read()
        self.assertIn("Título meu &amp; &lt;seu&gt;", page)
        self.assertIn("Teletransporte: 1,47 silhueta (limite 1)", page)
        self.assertIn("mudança pedida", page)


class Honest(unittest.TestCase):
    """O que a auditoria achou: número que não era o que o nome dizia, régua trocada sem aviso e arquivo por cima de arquivo."""

    def test_the_biggest_step_in_widths_is_the_biggest(self) -> None:
        for some in (OLD, NOW):
            for name, track in some.items():
                view = View(track, analyze_track(track))
                n = passage_numbers(track, analyze_track(track))
                every = {view.flight(i): view.widths(i) for i in range(track.cut, view.contact + 1)}
                self.assertAlmostEqual(n["biggest_step_widths"], max(every.values()), places=4, msg=name)
                self.assertAlmostEqual(every[n["biggest_step_widths_frame"]], n["biggest_step_widths"], places=4, msg=name)

    def test_the_ratio_comes_out_of_the_numbers_beside_it(self) -> None:
        for name, track in NOW.items():
            n = passage_numbers(track, analyze_track(track))
            if n["speed_ratio"] is not None:
                self.assertAlmostEqual(n["first_speed_px_s"] / n["reference_speed_px_s"], n["speed_ratio"], delta=0.02, msg=name)

    def test_names_that_look_alike_keep_their_files(self) -> None:
        from motion_lens_parts.throw.evidence import _stems

        stems = _stems(["Pedra boa", "Pedra_boa", "pedra boa", "Conjunto", "Pedra_boa_2"])
        self.assertEqual(len({s.lower() for s in stems.values()}), 5)
        self.assertNotIn("conjunto", {s.lower() for s in stems.values()})
        self.assertEqual(stems["Pedra boa"], "Pedra_boa")

    def test_a_changed_limit_is_on_the_page(self) -> None:
        from motion_lens_parts.throw import evidence_graphs
        from motion_lens_parts.throw.evidence_page import _changed

        track = NOW["Giro_calmo_1"]
        names = [evidence_graphs._limit_name(View(track, analyze_track(track, limits))) for limits in (None, {"handoff_shape_per_frame": 1.0}, {"step_widths": 2.0})]
        self.assertEqual(names, ["limite do criador", "limite trocado nesta medida", "limite do criador"])
        self.assertEqual(_changed([]), "")
        self.assertIn("Limites trocados nesta medida: 1", _changed(["handoff_shape_per_frame 0.03 -> 1 (limite do criador)"]))

    def test_a_comparison_counts_the_alerts_of_both_sides(self) -> None:
        """A imagem só marca os alertas do depois: sem a conta do antes, quem a vê sozinha pensa que ele não tinha nenhum."""
        from motion_lens_parts.throw.evidence_graphs import write_graphs
        from motion_lens_parts.throw.evidence_route import write_route
        from motion_lens_parts.throw.raster import Canvas

        old, new = OLD["Giro_rapido_0"], NOW["Giro_rapido_0"]
        before, after = analyze_track(old), analyze_track(new)
        draw = Canvas.text
        with tempfile.TemporaryDirectory() as folder:
            for write in (write_route, write_graphs):
                said: list[str] = []

                def text(canvas, x, y, words, *args, **options):
                    said.append(words)
                    return draw(canvas, x, y, words, *args, **options)

                with mock.patch.object(Canvas, "text", text):
                    write(new, os.path.join(folder, "x.png"), old, after, other_report=before)
                self.assertRegex(" ".join(said), rf"[Oo] antes tinha {len(before.alerts)}\b")

    def test_what_breaks_a_limit_without_weight_is_drawn(self) -> None:
        from motion_lens_parts.throw.evidence_graphs import _alert_notes

        track = synth.make_throw(name="A_x_1", gesture=(0.0, -3300.0), defects={"recoil": 250.0})
        view = View(track, analyze_track(track))
        notes = _alert_notes(view, (-100.0, 450.0))
        quiet = [label for each in notes.values() for _x, _left, label, _row, is_quiet in each if is_quiet]
        self.assertTrue(any("Velocidade solta do gesto" in label and "reflexo de tranco para trás" in label for label in quiet), quiet)


if __name__ == "__main__":
    unittest.main(verbosity=2)
