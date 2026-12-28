# Alert Codes & Animation Principles → Action Map

Use this table to turn Motion Lens diagnostics into concrete, non-destructive edits.

## Principles (`principles/` + `principles_bridge.py` + `fixes/principles_fixes.py`)

| Alert Code | Animation Principle | Automated Fix / Command | Visual Check for Review Page |
|---|---|---|---|
| `sem_antecipacao` | Anticipation | `fix_add_anticipation` (auto in `ai-run`) | Confirm recoil reads before the fast action, without double-windup |
| `parada_morta` | Follow-through & Overlap | `fix_break_dead_stop` | Confirm damped overshoot settles smoothly at window end |
| `oscila_demais` | Timing & Weight | `fix_spacing_ease` | Check that extra bounces damped down naturally |
| `tudo_junto` | Overlapping Action | `fix_stagger_timing` | Verify torso/arms/hands/tail no longer start and stop on the same frame |
| `membros_espelhados` | Appeal / Anti-twinning | `fix_stagger_timing` (L/R 2-frame offset) | Check asymmetry reads intentional (unless declared `simetrico`) |
| `quadro_repetido` | Timing & Spacing | `fix_remove_duplicate_hold` | Ensure accidental duplicate frame in moving span is interpolated cleanly |
| `quina_no_arco` | Arcs | `fix_arc_kink` or `arc-edit` | Inspect spacing beads in SVG arc guide for smooth curvature |
| `quadro_fora_do_arco` | Arcs | `fix_arc_kink` or `arc-edit` | Verify single outlier drawing snaps back onto the curve |
| `membro_em_linha_reta` | Arcs | `fix_arc_smooth` or `breakdown --arc-height` | Confirm arc bulge matches limb pivot |
| `pausa_morta` | Moving Hold / Secondary | `fix_moving_hold` or `BL moving-hold` | Check interior drift stays subtle and endpoints stay anchored |
| `cadeia_em_bloco` / `ponta_lidera` | Follow-through | `fix_chain_overlap` or `BL spring-bake` | Verify base leads and tip drags cleanly |
| `linha_rija` | Line of Action / Staging | `fix_arc_smooth` + `visual-guides` | Inspect magenta/overlay Line of Action across key poses |
| `parte_ativa_oculta` / `outro_angulo_mais_claro` | Staging & Silhouette | Adjust camera/pose and re-run `visual-guides` | Inspect 96×96 filled silhouette and EBU R95 safe frame |

## Physics, Gaze, Multi-Target & Export Hygiene

| Alert Code | Source | Fix / Next Step |
|---|---|---|
| `flutuacao_acidental` | `ballistics.py` | Adjust airborne arc timing/gravity (or `motion-synth --preset jump --gravity ...`) |
| `queda_sem_peso` | `ballistics.py` | Soften downward curve so `g_eff` aligns with target gravity |
| `assimetria_subida_descida` | `ballistics.py` | Balance ascent vs descent parabola around apex |
| `aterrissagem_sem_absorcao` | `ballistics.py` | Pipe `squash_beats` into `BL squash-create --plan squash_plan.json` (and add crouch compression) |
| `olhar_atrasado` | `v2_blender.py` (`gaze-audit`) | `BL gaze-fix --lead 3 [--add-blinks]` (run **before** `spring-bake --layer`!) |
| `hand_prop_slip` | `multi_target.py` | Constrain or `BL space-switch` to preserve exact world grip |
| `impact_desync` | `multi_target.py` | Shift defender reaction start closer to attacker contact frame |
| `hitstop_desync` | `multi_target.py` | `BL multi-hitstop --frame F --duration N` on both rigs |
| `nla_camadas_pendentes` | `export_hygiene.py` | `BL layer-bake --clear-layers` before glTF export |
| `constraints_sem_bake` | `export_hygiene.py` | `BL space-switch` or `BL layer-bake` before glTF export |
| `escala_nao_uniforme` | `export_hygiene.py` | `fix_scale_cleaner` or keep squash as modifier/3×4 matrix in `game-pack` |
| `rotation_modes_mistos` | `export_hygiene.py` | Standardize bones to `QUATERNION` before game export |
