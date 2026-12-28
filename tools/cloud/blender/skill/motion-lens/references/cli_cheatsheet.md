# Motion Lens 2.0 — CLI & Schema Cheatsheet

Shorthand:
- `ML` = `"$HOME/blender/5.2.2/5.2/python/bin/python3.13" -X utf8 "$HOME/.config/blender/5.2/scripts/addons/motion_lens_parts/ml.py"`
- `BL` = `"$HOME/blender/5.2.2/blender" --background --factory-startup CENA.blend --python "$HOME/.config/blender/5.2/scripts/addons/motion_lens_parts/cli.py" --`

## 1. Pure-Python Throw & Video Commands (`ml.py`, NO Blender)

```bash
ML describe                                             # Pillars, alerts, limits & origins
ML selftest                                             # Verify meter sensitivity / false positives
ML record --gestures padrao --out antes.json            # Record real Godot gestures (9 takes)
ML analyze antes.json --details --out pasta --evidence  # Measure + HTML5 evidence page
ML compare antes.json depois.json --out pasta --evidence
ML sweep --recording muitos.json                        # Worst-case check across many gestures
ML fit gravacao.json --out receita.json                 # Fit curve recipe from recording
ML play --recipe receita.json --gestures padrao --out voos.json
ML search --recipe receita.json --out candidata.json    # Propose small alert-reducing tweaks
ML journal show DIARIO.jsonl | change | verdict         # Track changes & creator words
ML video REF.mp4 [--with MEU.mp4] --out pasta           # Drawing-by-drawing rhythm & smears
```

## 2. Blender 2.0 Commands (`cli.py`, 30+ subcommands)

### Discovery & Audit
```bash
BL v2-describe
BL audit [--target NOME] [--action A | --all-actions] [--profile P] [--min-score N] [--dashboard] [--junit x.xml]
BL principles-audit [--target NOME] [--action A | --all-actions] [--only antecipacao,pausas,arcos,pose,camera] [--skip OSSOS] [--camera CAM] [--declare D.json] [--out A.json]
BL principles-describe
BL ballistics-audit [--target NOME] [--gravity 9.81] [--plan-out squash_plan.json]
BL gaze-audit [--target NOME]
BL multi-audit --target ATACANTE --defender DEFENSOR [--out m.json] [--max-alerts N]
BL export-check [--target NOME] [--strict] [--out h.json]
```

### Creation & Editing (Always Non-Destructive)
```bash
BL motion-synth --target RIG --preset idle|walk|run|jump|strike [--duration S] [--amplitude A] [--gravity 9.81] [--root-speed V] --save-blend out.blend
BL poses-extract --target RIG --out poses.json
BL breakdown --target RIG --a 1 --b 12 [--frame 6] [--bias 0.5] [--overshoot 0.0] [--arc-height 0.12] [--mirror] --save-blend out.blend
BL pose-apply --target RIG --poses poses.json --pose-frame 9 --frame 20 [--blend 0.5] [--mirror] --save-blend out.blend
BL arc-edit --target RIG --bone RightHand --frame 10 --delta 0,0,0.15 --save-blend out.blend
BL rhythm-step --target RIG --step 2 --protect 5,13 --save-blend out.blend
BL rhythm-apply-ref --target RIG --video-json video.json --save-blend out.blend
BL moving-hold --target RIG [--amplitude 0.03] [--min-hold 6] --save-blend out.blend
BL spring-bake --target RIG --bones Tail1,Tail2,Tail3 --preset cabelo_leve|capa_pesada|cauda_elastica|acessorio_rigido [--loop] [--layer] --save-blend out.blend
BL gaze-fix --target RIG [--lead 3] [--add-blinks] --save-blend out.blend
BL multi-hitstop --target ATACANTE --defender DEFENSOR --frame 10 --duration 3 --save-blend out.blend
BL space-switch --target RIG --bone RightHand --start 5 --end 12 --new-parent Prop [--create-constraint] --save-blend out.blend
BL auto-fix --target RIG [--include-principles] --max-iter 6 --save-blend out.blend
BL squash-audit --target NOME [--bone OSSO] [--pose] [--out s.json]
BL squash-create --target NOME [--strength 0.6] [--plan squash_plan.json] [--out p.json] --save-blend out.blend
BL torn-smear --target RIG --bones "Braco, Cauda=Cauda1+Cauda2" [--frames 12,19] [--min-sweep 0.4] [--seed 1] --out PASTA --save-blend out.blend
```

### Non-Destructive NLA Layers
```bash
BL layer-list --target RIG
BL layer-create --target RIG --name onda --action ExtraWave [--blend COMBINE] [--influence 0.6] --save-blend out.blend
BL layer-set --target RIG --name onda [--influence 0.35] [--mute | --unmute] --save-blend out.blend
BL layer-bake --target RIG [--out-name Hero_Baked] [--clear-layers] --save-blend out.blend
BL layer-clear --target RIG [--name onda] --save-blend out.blend
```

### Audio & Beat Sync (Pure WAV, 8/16/24/32-bit PCM/float)
```bash
BL audio-beats --wav trilha.wav [--start 1] [--sigma 1.6]
BL audio-sync --wav trilha.wav --frames 7,19 [--max-shift 3]
```

### Master AI Pipeline, Visual Guides, Calibration & Export
```bash
BL ai-run --target RIG --out PASTA --save-blend candidata.blend \
  [--ref-video video.json] [--audio trilha.wav] \
  [--secondary Tail1,Tail2,Tail3 --spring-preset cauda_elastica] \
  [--defender Inimigo] [--cal ml_calibracao.json] \
  [--apply-squash] [--apply-moving-hold] [--apply-gaze] [--loop]

BL visual-guides --target RIG --out PASTA [--html]
BL calibrate-show --cal ml_calibracao.json
BL calibrate-import --cal ml_calibracao.json --verdict veredito.json
BL calibrate-confirm --cal ml_calibracao.json [--kinds a,b] [--metrics x,y]
BL game-pack --target RIG --out clip.mlpack.json [--loop] [--squash-plan p.json] [--smear-json smear.json] [--audio trilha.wav] [--cal ml_calibracao.json]
```

## 3. Core JSON Schemas

| Schema | Produced By | Key Fields |
|---|---|---|
| `motion-lens.synth/1` | `motion_synth.py` | `preset`, `loop`, `fps`, `frames`, `bones`, `contacts`, `hit_frames` |
| `motion-lens.poses/1` | `poses_tween.py` | `object`, `action`, `fps`, `frames`, `poses` |
| `motion-lens.calibracao/1` | `calibration.py` | `vereditos`, `resumo`, `suppressed_kinds`, `thresholds`, `ajustes_sugeridos` |
| `motion-lens.gamepack/1` | `game_pack.py` | `target`, `action`, `fps`, `frame_range`, `events`, `squash`, `smear`, `audio`, `audit`, `parity` |
| `motion-lens.export-hygiene/1` | `export_hygiene.py` | `status`, `ready_for_review`, `high_count`, `alertas`, `acoes_sugeridas` |
| `motion-lens.v2-describe/1` | `v2_cli.py` | `filosofia`, `regras_para_agentes`, `fluxo_recomendado`, `presets_*`, `comandos` |

## 4. Test Commands (RAM-Safe)

```bash
# Pure Python/NumPy only (~35-60 MB, < 2 s)
"$HOME/blender/5.2.2/5.2/python/bin/python3.13" -X utf8 \
  "$HOME/.config/blender/5.2/scripts/addons/motion_lens_parts/tests/run_all.py" \
  test_v2_physics_audio test_v2_calibration_review test_v2_principles_rhythm test_v2_wave2

# Serialized v2 + Blender integration (1 Blender at a time)
"$HOME/blender/5.2.2/5.2/python/bin/python3.13" -X utf8 \
  "$HOME/.config/blender/5.2/scripts/addons/motion_lens_parts/tests/run_all.py" \
  test_v2_
```
