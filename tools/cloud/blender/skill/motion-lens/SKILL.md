---
name: motion-lens
description: >-
  Use this skill whenever the user asks to create, edit, polish, audit, compare,
  exaggerate, add smear/squash/secondary physics, sync to audio or reference video,
  check export hygiene, or package 3D character or thrown-object (Godot) animations
  with Motion Lens 2.0 in Blender 5.2. Trigger on mentions of Motion Lens, ml.py,
  cli.py, ai-run, torn smear, squash & stretch, animation principles audit, glTF/Godot
  animation export packs (.mlpack.json), or AI-first animation review pages.
---

# Motion Lens 2.0 — Agent Runbook

**Core contract:** The AI executes creation, editing, optimization, auditing, and packaging headlessly. The creator **never touches Blender** — they only open `revisao_criador.html` (or evidence page) and approve, reject, or flag false positives (`veredito.json`).

> **Hard rule:** Motion Lens measures and prepares candidates. It never approves visuals. **Never** write "aprovado", "validado", "bom" or "ficou ótimo" about an animation's look.

---

## Verified Local Paths

- **Addon root:** `$HOME/.config/blender/5.2/scripts/addons/motion_lens_parts`
- **Blender executable:** `$HOME/blender/5.2.2/blender`
- **Bundled Python (NumPy, no Blender GUI):** `$HOME/blender/5.2.2/5.2/python/bin/python3.13`
- **Shorthand:**
  - `ML` = `"$HOME/blender/5.2.2/5.2/python/bin/python3.13" -X utf8 "<addon>/ml.py"`
  - `BL` = `"$HOME/blender/5.2.2/blender" --background --factory-startup [CENA.blend] --python "<addon>/cli.py" --`
- **Official source docs** (never guess limits — read live if unsure):
  - `BL v2-describe` (all 30 v2 CLI commands, presets, rules)
  - `ML describe` / `ML guide` (throw/projectile analyzer & Godot recipe flow)
  - `<addon>/docs/AGENTES_MOTION_LENS.md` (full v2 manual)

---

## Preflight & Non-Negotiable Safety Rules

1. **Check RAM first** (run `free -m`). On machines with low free RAM (< 1.5 GB), run **at most 1 Blender process at a time** — pure-Python `ml.py` and `test_v2_*.py` suites use only ~35–60 MB.
2. **Always pass `--factory-startup`** to `BL` so the installed addon and CLI copy never collide.
3. **Never overwrite the open `.blend`** with `--save-blend`, and never mutate the source Action destructively (`use_fake_user = True` on originals; work on derived copies or `ML_Layer_*` NLA layers).
4. **Never change thresholds silently.** Calibration suggestions from `veredito.json` stay `confirmed: false` until the creator explicitly authorizes `calibrate-confirm`.
5. **Know the exit-code difference:**
   - `ml.py`: `0` = no alerts, `1` = alerts found (or regression in `compare`), `2` = contract violation, `3` = runtime/usage error.
   - `cli.py`: `0` = OK, `1` = quality gate/strict check/parity failed, `2` = contract violation, `3` = runtime/usage error.
6. **Never scan `docs/art-previews/`** blindly (hundreds of MB of old preview media).

---

## Decision Matrix: Which Tool to Run

| Goal | Use | Blender Needed? |
|---|---|---|
| Measure / compare / sweep / search a Godot thrown object (gesture + flight) | `ML analyze`, `ML compare`, `ML sweep`, `ML search`, `ML play`, `ML fit` | **No** |
| Read rhythm/drawings/smear bursts from a reference video | `ML video REF.mp4 [--with MEU.mp4] --out PASTA` | **No** (needs `ffmpeg`) |
| Generate base blocking from scratch on a static/T-pose rig (`idle`, `walk`, `run`, `jump`, `strike`) | `BL motion-synth --target RIG --preset <p> --save-blend out.blend` | Yes |
| Full autonomous polish + audit + HTML5 approval page | `BL ai-run --target RIG --out PASTA --save-blend candidata.blend ...` | Yes |
| Edit arcs, breakdowns, poses, timing, holds, gaze, hit-stop, space switches | `BL breakdown`, `pose-apply`, `arc-edit`, `rhythm-step`, `rhythm-apply-ref`, `moving-hold`, `gaze-fix`, `multi-hitstop`, `space-switch` | Yes |
| Add secondary spring physics (hair/cape/tail/ears, even unkeyed bones) | `BL spring-bake --target RIG --bones ... --preset ... [--loop] [--layer]` | Yes |
| Audit airborne gravity/weight + emit squash plan | `BL ballistics-audit --target RIG --plan-out squash_plan.json` | Yes |
| Apply / audit non-destructive squash & stretch | `BL squash-audit` / `BL squash-create --plan squash_plan.json` | Yes |
| Draw torn camera-oriented smear bursts | `BL torn-smear --target RIG --bones ... --out PASTA --save-blend out.blend` | Yes |
| Manage non-destructive NLA adjustment layers | `BL layer-list` / `layer-create` / `layer-set` / `layer-bake --clear-layers` / `layer-clear` | Yes |
| Check glTF/Godot export traps before exporting | `BL export-check --target RIG --strict` | Yes |
| Package contacts, hits, hit-stop, squash, smear, audio for Godot | `BL game-pack --target RIG --out clip.mlpack.json` | Yes |
| Import creator `veredito.json` / inspect calibration | `BL calibrate-show` / `calibrate-import` / `calibrate-confirm` | Yes (or Python) |

For exact flags, schemas, and examples, read [cli_cheatsheet.md](./references/cli_cheatsheet.md).
For mapping alerts/animation principles to exact fixes, read [animation_principles_map.md](./references/animation_principles_map.md).

---

## Standard AI-First Workflow (Characters)

1. **Preflight:** Run `free -m` and `BL v2-describe` if checking available presets/commands.
2. **Baseline:** If the rig has no Action, create blocking with `BL motion-synth`. Otherwise inspect with `BL audit`, `BL principles-audit`, and/or `BL ballistics-audit`.
3. **Targeted edits (if needed):** Run `breakdown`, `rhythm-apply-ref`, `rhythm-step`, `arc-edit`, `space-switch`, or `multi-hitstop` — **before** pushing base Action to NLA layers.
4. **Autonomous polish + review package:** Run `BL ai-run` with requested options (`--secondary`, `--apply-moving-hold`, `--apply-gaze`, `--apply-squash`, `--ref-video`, `--audio`, `--defender`, `--cal`). Always pass a **new** `--save-blend`.
5. **Inspect visual outputs:** Do not trust numeric score alone — inspect the generated SVG guides (`revisao_criador.html` / `visual-guides`), silhouette masks, EBU R95 safe-frame margins, Line of Action, and arc spacing beads (or PNG sheets/frames when rendered).
6. **Hand off to creator:** Deliver `revisao_criador.html` (for throws: `ML analyze ... --evidence` page) stating clearly what changed, what was checked, and what remains flagged (`nao_avaliado` included!). Wait for `veredito.json`.
7. **Calibrate & export:** After the creator responds, run `calibrate-import` (and `calibrate-confirm` **only** if authorized). Before Godot export, run `layer-bake --clear-layers` (if ML layers remain), `export-check --strict`, and `game-pack`.

---

## Critical Gotchas (Lessons Learned)

- **Layer order matters:** `spring-bake --layer` calls `nla_layers.create_layer`, which pushes the active Action onto `ML_Base` and leaves `obj.animation_data.action` as `None`. Always run Action-based tools (`gaze-fix`, `moving-hold`, `breakdown`, `rhythm-*`) **before** `spring-bake --layer` (or run `layer-bake` / `layer-clear` first).
- **Blender 5.2 Layered Actions:** `action.fcurve_ensure_for_datablock(obj, ...)` requires `action` to be assigned to `obj` first. Motion Lens 2.0's built-in modules handle this automatically; preserve that invariant if writing custom scripts.
- **High score ≠ good animation:** Always check `nao_avaliado` (missing data is neither 100 nor 0) and inspect silhouettes/arcs/sheets visually.
- **Throws & recipes:** Do not modify flight duration, turn count, style, or recipe originals silently. Use `ML sweep` (worst-case governs, not average!).
- **Tests:** Run pure-Python v2 tests fast with `run_all.py test_v2_physics_audio test_v2_calibration_review test_v2_principles_rhythm test_v2_wave2`; serialize Blender suites (`run_all.py test_v2_blender` or full `run_all.py` one suite at a time).
