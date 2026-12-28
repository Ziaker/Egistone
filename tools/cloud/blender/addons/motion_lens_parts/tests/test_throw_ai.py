"""Testes da camada para IA: comando único, autodescrição, comparação, varredura, autoteste e diário. Python puro."""
from __future__ import annotations

import ast
import contextlib
import fnmatch
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PARTS = os.path.dirname(HERE)
sys.path.insert(0, os.path.dirname(PARTS))

from motion_lens_parts import ml as ml_module  # noqa: E402
from motion_lens_parts.models import CATEGORY_HANDOFF  # noqa: E402
from motion_lens_parts.throw import compare, gestures, journal, selftest, sweep  # noqa: E402
from motion_lens_parts.throw.alerts import ALERTS  # noqa: E402
from motion_lens_parts.throw.analyze import analyze_track  # noqa: E402
from motion_lens_parts.throw.gestures import save_gestures, standard_gestures  # noqa: E402
from motion_lens_parts.throw.limits import LIMITS, resolve_limits  # noqa: E402
from motion_lens_parts.throw.synth import make_throw  # noqa: E402
from motion_lens_parts.throw.track import MotionTrack, load_tracks, save_tracks  # noqa: E402

OLD = os.path.join(HERE, "dados", "giro_antigo.json")
NEW = os.path.join(HERE, "dados", "giro_jogo.json")
RECIPE = os.path.join(PARTS, "docs", "giro_do_jogo.json")
SIX = {"tranco_para_tras", "velocidade_solta_do_gesto", "teletransporte", "troca_de_forma", "lado_errado", "giro_solto"}


def ml(*args: str) -> tuple[int, str, str]:
    """Roda como a IA roda: processo separado, de uma pasta qualquer."""
    done = subprocess.run(
        [sys.executable, os.path.join(PARTS, "ml.py"), *args], cwd=tempfile.gettempdir(), capture_output=True, text=True, encoding="utf-8", timeout=600,
    )
    return done.returncode, done.stdout, done.stderr


def emitted_kinds() -> set[str]:
    """Todo `kind` escrito nos analisadores: o argumento de `take.issue(...)` e de `warn(...)`, direto, em escolha
    `a if x else b`, em laço sobre pares (`for kind, ... in (("a", ...), ...)`) ou montado (`f"teletransporte_a_{fps}_fps"`)."""
    out: set[str] = set()
    folder = os.path.join(PARTS, "throw")
    for name in os.listdir(folder):
        if not name.endswith(".py"):
            continue
        with open(os.path.join(folder, name), "r", encoding="utf-8") as handle:
            tree = ast.parse(handle.read())
        loops = {
            node.target.elts[0].id: [pair.elts[0].value for pair in node.iter.elts]
            for node in ast.walk(tree)
            if isinstance(node, ast.For) and isinstance(node.target, ast.Tuple) and isinstance(node.target.elts[0], ast.Name)
            and isinstance(node.iter, ast.Tuple) and all(isinstance(p, ast.Tuple) and isinstance(p.elts[0], ast.Constant) for p in node.iter.elts)
        }
        for node in ast.walk(tree):
            place = {"issue": 1, "warn": 0}.get(node.func.attr) if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute) else None
            if place is None or len(node.args) <= place:
                continue
            kind = node.args[place]
            if isinstance(kind, ast.JoinedStr):
                shape = "".join(v.value if isinstance(v, ast.Constant) else "*" for v in kind.values)
                out |= set(fnmatch.filter(ALERTS, shape)) or {shape}
            elif isinstance(kind, ast.Name):
                out |= set(loops.get(kind.id, ()))
            else:
                out |= {n.value for n in ast.walk(kind) if isinstance(n, ast.Constant) and isinstance(n.value, str)}
    return out


class Describe(unittest.TestCase):
    def test_json_covers_everything(self) -> None:
        code, out, _err = ml("describe", "--json")
        self.assertEqual(code, 0)
        data = json.loads(out)
        self.assertEqual({item["name"] for item in data["limits"]}, set(LIMITS))
        self.assertTrue({"describe", "guide", "analyze", "compare", "evidence", "record", "sweep", "search", "selftest", "journal"} <= set(data["commands"]))
        for item in data["commands"].values():
            self.assertTrue(item["help"])

    def test_what_is_said_of_limits_pillars_and_defaults(self) -> None:
        data = json.loads(ml("describe", "--json")[1])
        self.assertFalse(any(item["confirmed"] for item in data["limits"]))          # o criador ainda vai confirmar todos
        self.assertIsNone(data["pillars"]["rig_hygiene"]["not_evaluated_when"])
        args = {(name, a["name"]): a["default"] for name, item in data["commands"].items() for a in item["arguments"]}
        self.assertEqual((args["record", "--fps"], args["sweep", "--gestures"], args["search", "--reach"], args["journal", "--last"]), (60, "rapido", 0.30, 8))
        text = ml("describe")[1]
        self.assertIn("criador, valor inicial, falta o criador confirmar", text)
        self.assertIn("Sempre avaliado", text)
        self.assertNotIn("quando sempre", text)
        self.assertIn("(se faltar: 60)", ml("record", "--help")[1])

    def test_every_alert_is_explained(self) -> None:
        kinds = emitted_kinds()
        self.assertTrue(SIX <= kinds)
        self.assertEqual(kinds - set(ALERTS), set(), "alerta emitido sem explicacao em alerts.py")
        self.assertEqual(set(ALERTS) - kinds, set(), "alerta explicado que ninguem emite")


class Analyze(unittest.TestCase):
    def test_old_giro_shows_the_six_defects(self) -> None:
        code, out, _err = ml("analyze", OLD, "--json")
        self.assertEqual(code, 1)
        data = json.loads(out)
        kinds = {i["kind"] for tr in data["tracks"].values() for i in tr["issues"]}
        self.assertEqual(SIX - kinds, set())
        for tr in data["tracks"].values():
            for issue in tr["issues"]:
                self.assertIsNotNone(issue["metadata"]["measured"])
                self.assertIsNotNone(issue["frame"])

    def test_errors_are_clear(self) -> None:
        for args, word in (
            (("analyze", "nao_existe.json"), "nao_existe"),
            (("analyze", OLD, "--limit", "inventado=1"), "inventado"),
            (("analyze", OLD, "--only", "zzz"), "zzz"),
            (("analyze", OLD, "--limit", "step_widths"), "nome=valor"),
        ):
            code, out, err = ml(*args)
            self.assertEqual(code, 3, args)
            self.assertIn(word, err)
            self.assertNotIn("Traceback", err)

    def test_a_limit_that_cannot_be_is_refused(self) -> None:
        for pair, word in (("ref_frame_s=0", "ref_frame_s precisa ser maior que zero"), ("spin_symmetry=-1", "maior que zero"),
                           ("handoff_direction_deg=abc", 'handoff_direction_deg precisa de um numero, e veio "abc"'), ("step_widths=nan", "finito")):
            code, _out, err = ml("analyze", NEW, "--only", "rapido_1", "--limit", pair)
            self.assertEqual(code, 3, pair)
            self.assertIn(word, err)

    def test_a_bug_never_leaves_as_alerts(self) -> None:
        """O Python sai com 1 quando um programa quebra, e 1 aqui quer dizer que há alertas."""
        from motion_lens_parts import ml as tool

        said = io.StringIO()
        with mock.patch.object(tool, "_tracks", side_effect=ZeroDivisionError("division by zero")), contextlib.redirect_stderr(said):
            self.assertEqual(tool.main(["analyze", NEW]), 3)
        self.assertIn("ERRO da ferramenta: ZeroDivisionError", said.getvalue())

    def test_a_broken_contract_has_its_own_code(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            with open(os.path.join(PARTS, "docs", "contrato_giro.json"), encoding="utf-8") as handle:
                data = json.load(handle)
            data["pose_final"][0]["pos"][0] += 0.5
            contract = os.path.join(folder, "c.json")
            with open(contract, "w", encoding="utf-8") as handle:
                json.dump(data, handle)
            for args in (("analyze", NEW), ("sweep", "--recording", NEW), ("compare", OLD, NEW)):
                code, out, err = ml(*args, "--only", "medio_0", "--contract", contract)
                self.assertEqual(code, 2, (args, out[-600:], err))

    def test_a_changed_limit_is_told_everywhere(self) -> None:
        """Régua trocada muda o que "nenhum alerta" quer dizer: tem de aparecer no texto, no JSON, na página e no diário."""
        swap = ("--limit", "handoff_shape_per_frame=1")
        words = "handoff_shape_per_frame 0.03 -> 1 (limite do criador)"
        with tempfile.TemporaryDirectory() as folder:
            diary = os.path.join(folder, "d.jsonl")
            for args in (("analyze", NEW), ("compare", OLD, NEW), ("sweep", "--recording", NEW)):
                args = (*args, "--only", "calmo_1", *swap)
                code, out, err = ml(*args, "--journal", diary)
                self.assertNotEqual(code, 3, err)
                self.assertTrue(out.startswith(f"LIMITES TROCADOS NESTA EXECUCAO: {words}"), out[:300])
                self.assertEqual(json.loads(ml(*args, "--json")[1])["limits_changed"], [words])
            _code, out, _err = ml("journal", "show", diary)
            self.assertEqual(out.count(f"limite trocado: {words}"), 3)
            self.assertIn(os.path.abspath(NEW), out)
        self.assertNotIn("LIMITES TROCADOS", ml("analyze", NEW, "--only", "calmo_1")[1])

    def test_wrong_use_is_told(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            lost = os.path.join(folder, "nada.jsonl")
            for args, word in (
                (("analyze", NEW, "--evidence"), "--evidence precisa de --out"),
                (("play", "--recipe", RECIPE, "--gestures", "padrao", "--fps", "0", "--out", lost), "de 1 a 1000"),
                (("journal", "show", lost), "Nao existe"),
                (("journal", "change", os.path.join(folder, "d.jsonl"), "x", "--attach", lost), "nao existe"),
            ):
                code, out, err = ml(*args)
                self.assertEqual((code, out), (3, ""), args)
                self.assertIn(word, err)

    def test_fit_says_it_in_a_few_lines(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            diary = os.path.join(folder, "d.jsonl")
            code, out, err = ml("fit", NEW, "--out", os.path.join(folder, "r.json"), "--journal", diary)
            self.assertEqual(code, 0, err)
            self.assertLess(len(out.splitlines()), 15)
            self.assertIn("lugar na tela", out)
            self.assertNotIn("FORA", out)
            self.assertTrue(journal.read(diary)[0]["numeros"])

    def test_never_says_approved(self) -> None:
        for args in (("analyze", NEW, "--details"), ("compare", OLD, NEW)):
            code, out, err = ml(*args)
            self.assertIn(code, (0, 1), err)                     # um comando que cai não diz nada, e não provaria nada
            self.assertIn("nota", out)
            for word in ("aprovad", "validad", "aceitavel"):
                self.assertNotIn(word, out.lower())


class Compare(unittest.TestCase):
    def test_states(self) -> None:
        spec = {"name": "A_x_1", "gesture": (0.0, -3300.0)}
        clean = {"A_x_1": make_throw(**spec)}
        jump = {"A_x_1": make_throw(defects={"teleport": 500.0}, **spec)}
        less = {"A_x_1": make_throw(defects={"teleport": 420.0}, **spec)}
        state = lambda a, b: {i["state"] for i in compare.compare_sets(a, b)["tracks"]["A_x_1"]["alerts"] if i["kind"] == "teletransporte"}  # noqa: E731
        self.assertEqual(state(jump, clean), {compare.SOLVED})
        self.assertEqual(state(clean, jump), {compare.NEW})
        self.assertEqual(state(jump, less), {compare.BETTER})
        self.assertEqual(state(less, jump), {compare.WORSE})
        self.assertEqual(state(jump, jump), {compare.SAME})

    def test_same_complaint_with_another_name(self) -> None:
        """A troca de forma do Giro antigo virou, no de hoje, uma mudança rápida bem menor: melhorou, não é defeito novo."""
        result = compare.compare_sets(load_tracks(OLD), load_tracks(NEW))
        shape = next(a for a in result["tracks"]["Giro_rapido_1"]["alerts"] if a["channel"] == "esticao")
        self.assertEqual((shape["state"], shape["before"]["kind"], shape["after"]["kind"]), (compare.BETTER, "troca_de_forma", "forma_muda_rapido"))
        self.assertIn("troca_de_forma -> forma_muda_rapido", compare.to_text(result))

    def test_what_was_hidden_as_a_reflex_is_not_new(self) -> None:
        """Quem freia e volta para trás tem um alerta só, o do recuo. Tirar o recuo não pode fazer a freada parecer nova."""
        spec = {"name": "A_x_1", "gesture": (0.0, -3300.0)}
        back = {"A_x_1": make_throw(defects={"recoil": 250.0}, **spec)}
        slow = {"A_x_1": make_throw(defects={"speed": 0.7}, **spec)}
        report = analyze_track(back["A_x_1"])
        hidden = [i for i in report.issues if i.kind == "velocidade_solta_do_gesto"]
        self.assertEqual([i.metadata.get("reflex_of") for i in hidden], ["tranco_para_tras"])
        self.assertGreater(hidden[0].metadata["own_score"], hidden[0].score)
        states = {i["kind"]: i["state"] for i in compare.compare_sets(back, slow)["tracks"]["A_x_1"]["alerts"]}
        self.assertEqual(states["velocidade_solta_do_gesto"], compare.BETTER)
        self.assertEqual(states["tranco_para_tras"], compare.SOLVED)
        states = {i["kind"]: i["state"] for i in compare.compare_sets(slow, back)["tracks"]["A_x_1"]["alerts"]}
        self.assertEqual(states["velocidade_solta_do_gesto"], compare.WORSE)

    def test_more_of_the_same_is_worse(self) -> None:
        def jumping(*frames: int) -> dict:
            track = make_throw(name="A_x_1", gesture=(0.0, -3300.0))
            for k in frames:
                track.pos[track.cut + k, 0] += 1.5
            return {"A_x_1": track}

        result = compare.compare_sets(jumping(8), jumping(4, 8, 12))
        jumps = [i for i in result["tracks"]["A_x_1"]["alerts"] if i["kind"] == "teletransporte"]
        self.assertEqual([i["state"] for i in jumps], [compare.WORSE], result["tracks"]["A_x_1"]["alerts"])
        self.assertGreater(jumps[0]["after"]["count"], jumps[0]["before"]["count"])
        self.assertIn("vezes", compare.to_text(result))

    def test_what_only_the_set_shows_is_compared(self) -> None:
        result = compare.compare_sets(load_tracks(NEW), load_tracks(OLD))
        self.assertTrue(result["set"])
        self.assertEqual({i["state"] for i in result["set"]}, {compare.NEW})
        self.assertIn("CONJUNTO", compare.to_text(result))
        each = [i["state"] for t in result["tracks"].values() for i in t["alerts"]]
        self.assertEqual(result["count"][compare.NEW], each.count(compare.NEW) + len(result["set"]))

    def test_missing_side_is_told(self) -> None:
        old = load_tracks(OLD)
        some = {k: v for k, v in load_tracks(NEW).items() if "calmo" not in k}
        result = compare.compare_sets(old, some)
        self.assertEqual(result["only_before"], ["Giro_calmo_0", "Giro_calmo_1", "Giro_calmo_2"])
        self.assertIn("Giro_calmo_0", compare.to_text(result))
        with self.assertRaises(ValueError):
            compare.compare_sets(old, {"outra": next(iter(some.values()))})


class Sweep(unittest.TestCase):
    def test_worst_comes_first(self) -> None:
        tracks = {f"Bom_x_{i}": make_throw(name=f"Bom_x_{i}", slot=i) for i in range(3)}
        tracks["Ruim_x_1"] = make_throw(name="Ruim_x_1", defects={"direction": 140.0})
        data = sweep.sweep(tracks)
        self.assertEqual(data["worst"][0]["name"], "Ruim_x_1")
        self.assertEqual([r["name"] for r in data["exceptions"]], ["Ruim_x_1"])
        self.assertEqual(data["with_alerts"], 1)
        self.assertLess(data["final_pose"]["max_error_m"], 1e-9)
        json.dumps(data)
        self.assertIn("Ruim_x_1", sweep.to_text(data))


    def test_every_creator_limit_broken_is_listed(self) -> None:
        """As medidas dizem quem quebra; a lista tem de trazer os mesmos, também quando o alerta tem outro nome ou é reflexo."""
        limits, tracks = resolve_limits(), {}
        for when, path in (("antigo", OLD), ("hoje", NEW)):
            for name, track in load_tracks(path).items():
                track.name = f"{when} {name}"
                tracks[track.name] = track
        listed = {r["name"]: {i["limit_name"] for i in r["creator_limits_broken"]} for r in sweep.sweep(tracks)["rows"]}
        spins = tilts = 0
        for name, track in tracks.items():
            m, got = analyze_track(track).measures[CATEGORY_HANDOFF], listed[name]
            ratio = m["speed_ratio"]
            self.assertEqual((m["direction_change_deg"] or 0.0) > limits["handoff_direction_deg"], "handoff_direction_deg" in got, name)
            if ratio is not None:
                self.assertEqual(ratio > limits["handoff_speed_max"], "handoff_speed_max" in got, name)
                self.assertEqual(ratio < limits["handoff_speed_min"], "handoff_speed_min" in got, name)
            if m["windup_deg"] > limits["spin_reverse_deg"] and m["windup_until_s"] < limits["spin_reverse_window_s"]:
                spins += 1
                self.assertIn("spin_reverse_window_s", got, name)
            if m["tilt_against_hand_deg"] > limits["spin_reverse_deg"]:
                tilts += 1
                self.assertIn("spin_reverse_window_s", got, name)
        self.assertGreater(min(spins, tilts), 0)

    def test_gestures_with_a_recording_is_a_mistake(self) -> None:
        code, _out, err = ml("sweep", "--recording", NEW, "--gestures", "completo")
        self.assertEqual(code, 3)
        self.assertIn("--gestures so vale com --recipe", err)

    def test_a_final_place_without_rotation(self) -> None:
        track = make_throw(name="A_x_1")
        track.end_base = None
        said = sweep.to_text(sweep.sweep([track]))
        self.assertRegex(said, r"Pose final: erro maximo \S+ m em 1 lancamentos")


class SelfTest(unittest.TestCase):
    def test_the_tool_can_be_trusted(self) -> None:
        data = selftest.run(quick=True)
        self.assertEqual(data["false_alarms"], [], selftest.to_text(data))
        self.assertEqual(data["missed"], [], selftest.to_text(data))
        self.assertLessEqual(data["fps_spread"], 3.0)

    def test_a_loose_limit_is_noticed(self) -> None:
        """Afrouxar um limite até ele não pegar nada tem de aparecer no autoteste."""
        data = selftest.run(quick=True, limits={"handoff_direction_deg": 179.0, "recoil_widths": 9.0})
        self.assertIn("direction", data["missed"])
        self.assertFalse(data["trustworthy"])


class Journal(unittest.TestCase):
    def test_grows_and_keeps_the_creators_words(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "sub", "diario.jsonl")
            self.assertIn("vazio", journal.summary(path))
            journal.add(path, journal.CHANGE, "volta mais larga no slot 0", {"px": 40})
            words = 'ficou "bem" melhor, mas a carta ainda some no alto'
            journal.add(path, journal.VERDICT, words)
            journal.add(path, journal.CHANGE, "carta maior no alto")
            entries = journal.read(path)
            self.assertEqual([e["n"] for e in entries], [1, 2, 3])
            self.assertEqual(entries[1]["texto"], words)
            self.assertEqual([e["n"] for e in journal.pending(entries)], [3])
            self.assertIn(words, journal.summary(path))
            with self.assertRaises(ValueError):
                journal.add(path, "opiniao", "x")

    def test_analyze_writes_to_it(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            path, track = os.path.join(folder, "d.jsonl"), os.path.join(folder, "t.json")
            save_tracks(track, {"A_x_1": make_throw(name="A_x_1")})
            code, _out, err = ml("analyze", track, "--journal", path)
            self.assertEqual(code, 0, err)
            self.assertEqual(len(journal.read(path)), 1)


class Commands(unittest.TestCase):
    """Os comandos de `ml.py` de ponta a ponta: código de saída, arquivo gravado e o que sai na tela."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.home = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.home.cleanup)
        cls.clean, cls.bad = cls.at("limpo.json"), cls.at("ruim.json")
        spec = {"name": "A_x_1", "gesture": (0.0, -3300.0)}
        save_tracks(cls.clean, {"A_x_1": make_throw(**spec)})
        save_tracks(cls.bad, {"A_x_1": make_throw(defects={"direction": 140.0}, **spec)})
        save_gestures(cls.at("gestos.json"), standard_gestures("padrao"))

    @classmethod
    def at(cls, *names: str) -> str:
        return os.path.join(cls.home.name, *names)

    def run_ml(self, code: int, *args: str) -> str:
        got, out, err = ml(*args)
        self.assertEqual(got, code, f"{args}\n{out[-600:]}\n{err[-600:]}")
        self.assertNotIn("Traceback", err)
        return err if code == 3 else out

    def written(self, code: int, *args: str) -> dict:
        """O JSON da saída padrão."""
        return json.loads(self.run_ml(code, *args, "--json"))

    def test_analyze_exit_codes(self) -> None:
        contract = self.at("contrato.json")
        for window, code in (([0.0, 0.9], 0), ([0.0, 0.1], 2)):
            with open(contract, "w", encoding="utf-8") as handle:
                json.dump({"formato": "motion-lens.contrato", "versao": 1, "fases": {"voo": window}}, handle)
            self.run_ml(code, "analyze", self.clean, "--contract", contract)
        self.run_ml(1, "analyze", self.bad, "--fail-on", "ALTO")
        for grave, code in (("BAIXO", 1), ("ALTO", 0)):                    # o Giro de hoje só passa de leve no esticão
            self.run_ml(code, "analyze", NEW, "--only", "rapido_1", "--fail-on", grave)

    def test_wrong_usage_is_an_error_and_not_a_broken_contract(self) -> None:
        for args in ((), ("inventado",), ("analyze",), ("analyze", self.clean, "--fail-on", "PESSIMO"), ("sweep",), ("play", "--recipe", "x.json")):
            self.assertIn("ERRO:", self.run_ml(3, *args))

    def test_analyze_details_and_missing_data(self) -> None:
        text = self.run_ml(1, "analyze", self.bad, "--details")
        self.assertRegex(text, r"\n +causa: \w")
        self.assertRegex(text, r"\n +mude: \w")
        flight = load_tracks(self.clean)["A_x_1"]
        save_tracks(self.at("so_voo.json"), {"A_x_1": MotionTrack("A_x_1", flight.t[flight.cut:], flight.pos[flight.cut:], flight.base[flight.cut:])})
        self.assertIn("sem dados: ", ml("analyze", self.at("so_voo.json"))[1])

    def test_analyze_writes_the_files(self) -> None:
        out = self.at("medida")
        said = self.written(1, "analyze", self.bad, "--out", out, "--evidence")
        with open(os.path.join(out, "analise.json"), encoding="utf-8") as handle:
            self.assertEqual(json.load(handle), said)
        self.assertTrue([name for name in os.listdir(out) if name.endswith(".html")])

    def test_compare_exit_codes_and_files(self) -> None:
        self.assertIn("1 novos", self.run_ml(1, "compare", self.clean, self.bad))
        self.run_ml(0, "compare", self.bad, self.bad)
        out = self.at("comparado")
        self.assertIn("1 resolvidos", self.run_ml(0, "compare", self.bad, self.clean, "--out", out, "--evidence"))
        self.assertLess({"comparacao.json"}, set(os.listdir(out)))

    def test_evidence(self) -> None:
        out = self.at("imagens")
        pack = self.written(0, "evidence", self.clean, "--before", self.bad, "--out", out, "--title", "Um titulo so meu")
        self.assertTrue(pack["files"])
        for item in pack["files"]:
            self.assertGreater(os.path.getsize(os.path.join(out, item["path"])), 0, item["path"])
        with open(os.path.join(out, pack["page"]), encoding="utf-8") as handle:
            self.assertIn("Um titulo so meu", handle.read())
        contract = self.at("curto.json")
        with open(contract, "w", encoding="utf-8") as handle:
            json.dump({"formato": "motion-lens.contrato", "versao": 1, "fases": {"voo": [0.0, 0.1]}}, handle)
        with open(os.path.join(out, self.written(0, "evidence", self.clean, "--contract", contract, "--out", out)["page"]), encoding="utf-8") as handle:
            self.assertIn("janela", handle.read())

    def test_play_then_fit_then_play_again(self) -> None:
        """A receita vira gravação, a gravação vira receita, e a segunda voa igual à primeira."""
        first, recipe, second = self.at("voo1.json"), self.at("receita.json"), self.at("voo2.json")
        self.assertEqual(len(self.written(0, "play", "--recipe", RECIPE, "--gestures", self.at("gestos.json"), "--out", first)["tracks"]), 9)
        self.written(0, "fit", first, "--out", recipe, "--name", "Outra")
        self.run_ml(0, "play", "--recipe", recipe, "--gestures", "padrao", "--out", second)
        a, b = load_tracks(first), load_tracks(second)
        self.assertEqual(list(a), list(b))
        for name in a:
            self.assertLess(float(np.abs(a[name].pos - b[name].pos).max()), 0.02, name)
        self.assertEqual(len(self.written(0, "play", "--recipe", RECIPE, "--gestures", "padrao", "--slot", "2", "--fps", "30", "--out", first)["tracks"]), 3)
        self.assertAlmostEqual(next(iter(load_tracks(first).values())).fps, 30.0, places=3)

    def test_sweep(self) -> None:
        out = self.at("varrido")
        data = self.written(1, "sweep", "--recording", self.bad, "--out", out, "--evidence", "--show", "1")
        self.assertEqual((data["throws"], data["with_alerts"]), (1, 1))
        self.assertNotIn("rows", data)
        with open(os.path.join(out, "varredura.json"), encoding="utf-8") as handle:
            self.assertEqual(len(json.load(handle)["rows"]), 1)
        self.run_ml(0, "sweep", "--recording", self.clean)
        self.assertEqual(json.loads(ml("sweep", "--recipe", RECIPE, "--gestures", "padrao", "--json")[1])["throws"], 9)

    def test_search_never_overwrites_the_recipe(self) -> None:
        recipe, out = self.at("minha.json"), self.at("candidata.json")
        shutil.copyfile(RECIPE, recipe)
        self.assertIn("outro nome", self.run_ml(3, "search", "--recipe", recipe, "--out", os.path.join(self.home.name, ".", "minha.json")))
        code, text, err = ml("search", "--recipe", recipe, "--out", out, "--gestures", "padrao", "--slot", "1", "--knob", "slots.1.calmo.esticao", "--seconds", "3", "--json")
        self.assertIn(code, (0, 1), err)
        self.assertEqual(json.loads(text)["file"], os.path.abspath(out))
        self.assertTrue(os.path.isfile(out))
        with open(recipe, "rb") as mine, open(RECIPE, "rb") as original:
            self.assertEqual(mine.read(), original.read())

    def test_journal_and_guide(self) -> None:
        path, words = self.at("diario.jsonl"), 'ficou "bom", mas lento'
        self.run_ml(0, "journal", "change", path, "volta maior", "--attach", self.clean)
        self.assertEqual(self.written(0, "journal", "verdict", path, words)["texto"], words)
        self.assertEqual([e["tipo"] for e in self.written(0, "journal", "show", path)["entries"]], [journal.CHANGE, journal.VERDICT])
        last = self.run_ml(0, "journal", "show", path, "--last", "1")
        self.assertIn("#2 ", last)
        self.assertNotIn("#1 ", last)
        self.assertIn("sem texto", self.run_ml(3, "journal", "change", path))
        self.assertIn("ml.py", self.run_ml(0, "guide"))

    def test_record_says_what_is_missing(self) -> None:
        for args, word in (
            (("--game", self.at("nao_tem")), "--game"), (("--game", self.home.name, "--godot", self.at("nada.exe")), "--godot"),
            (("--gestures", self.at("sumiu.json")), "sumiu.json"), (("--gestures", "padrao", "--only", "zzz"), "zzz"),
        ):
            self.assertIn(word, self.run_ml(3, "record", "--out", self.at("gravado.json"), *args))
        self.assertFalse(os.path.exists(self.at("gravado.json")))

    def test_results_that_need_no_process(self) -> None:
        """O que demora ou depende de outro programa entra de mentira: aqui só interessa o que `main` faz com o resultado."""
        said = io.StringIO()
        good = {"detection": {}, "missed": [], "clean_throws": 1, "false_alarms": [], "fps_spread": 0.0, "fps_spread_limit": 3.0,
                "fps_spread_with_defects": {"60_120": 0.0, "60_30": 0.0}, "trustworthy": True}
        with contextlib.redirect_stdout(said), contextlib.redirect_stderr(said):
            for trust, code in ((True, 0), (False, 1)):
                with mock.patch.object(selftest, "run", return_value={**good, "trustworthy": trust}):
                    self.assertEqual(ml_module.main(["selftest"]), code)
            late = subprocess.TimeoutExpired(["godot"], 7.0)
            with mock.patch.object(gestures, "record_game", side_effect=late), mock.patch.object(ml_module, "_machine", return_value="x"):
                self.assertEqual(ml_module.main(["record", "--out", self.at("gravado.json"), "--gestures", "padrao"]), 3)
        self.assertIn("passou de 7 s", said.getvalue())


if __name__ == "__main__":
    unittest.main(verbosity=2)
