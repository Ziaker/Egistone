# Manual de Agentes — Motion Lens 2.0

Este documento explica **para que serve cada melhoria do Motion Lens 2.0**, **quando usar**, **quando NÃO usar**, e **como qualquer agente de IA deve encadear os comandos** para produzir animações e entregá-las prontas para o criador apenas **aprovar ou reprovar**.

> **Regra de ouro:** a ferramenta cria o blocking, edita em cópias/camadas, mede, audita, empacota e gera a página de revisão. **Ela nunca aprova nada.** Nunca escreva que uma animação ficou "aprovada", "validada" ou "boa".

Prefácio de comando:
```bash
BL="blender --background --factory-startup CENA.blend --python motion_lens_parts/cli.py --"
```
Descoberta rápida em JSON (sem precisar abrir este arquivo):
```bash
blender --background --factory-startup --python motion_lens_parts/cli.py -- v2-describe
```

---

## Regras obrigatórias para agentes

1. **Não destrutivo sempre:** nunca apague ou sobrescreva a Action original (`use_fake_user = True`) nem passe o `.blend` aberto em `--save-blend`.
2. **RAM segura:** em máquinas com pouca RAM livre, execute **no máximo 1 processo do Blender por vez**. Os testes puros (`test_v2_physics_audio.py`, `test_v2_calibration_review.py`, `test_v2_principles_rhythm.py`, `test_v2_wave2.py`) rodam apenas em Python/NumPy (~35–60 MB).
3. **Sem auto-aprovação:** toda entrega visual deve gerar `revisao_criador.html` (`ai-run`) ou guias SVG (`visual-guides`) para julgamento humano.
4. **Calibração exige confirmação:** `calibrate-import` grava sugestões com `confirmed: false`. Só rode `calibrate-confirm` quando o criador confirmar explicitamente que aqueles limites representam o estilo do jogo.
5. **Códigos de saída:** `0` = OK / dentro dos critérios; `1` = alerta/paridade/gate falhou; `2` = contrato violado; `3` = erro de uso ou execução.

---

## Playbook completo (do zero até o Godot)

```text
1. Rig sem Action?         -> motion-synth (gera blocking base fisicamente coerente)
2. Ajustes finos / edição? -> breakdown | pose-apply | arc-edit | rhythm-step | rhythm-apply-ref | moving-hold | space-switch | multi-hitstop
3. Polir + auditar tudo?   -> ai-run (gera candidata.blend + ai_run_summary.json + revisao_criador.html)
4. Criador julga           -> envia revisao_criador.html, recebe veredito.json
5. Aprender estilo         -> calibrate-import (+ calibrate-confirm quando autorizado)
6. Antes de exportar glTF  -> export-check --strict (e layer-bake --clear-ml-layers se houver camadas ML pendentes)
7. Metadados pro Godot     -> game-pack --out NOME.mlpack.json
```

---

## Catálogo de módulos e comandos (para que servem e como usar)

### 1. Pipeline autônomo — `ai_pipeline.py` · `ai-run`
- **Para que serve:** executa o ciclo inteiro em um só comando — snapshot antes, otimizador em loop fechado, corretores de princípios com rollback, ritmo de vídeo/moving hold, olhar, física secundária em camada NLA, áudio/batidas, squash balístico, snapshot depois, guias SVG e página HTML5 de aprovação.
- **Quando usar:** sempre que o objetivo for melhorar uma Action pronta e entregar uma candidata comparada ao original.
- **Quando não usar:** se você ainda não tem uma Action no alvo (use `motion-synth` antes) ou se quer só medir sem editar (use `audit` / `principles-audit` / `ballistics-audit`).
- **Exemplo:**
  ```bash
  $BL ai-run --target Hero --out PASTA --save-blend candidata.blend \
    --secondary-bones Tail1,Tail2,Tail3 --spring-preset cauda_elastica \
    --apply-moving-hold --apply-gaze --apply-squash --calibration ml_calibracao.json
  ```

### 2. Blocking procedural do zero — `motion_synth.py` · `motion-synth`
- **Para que serve:** gera uma Action base completa (`idle`, `walk`, `run`, `jump`, `strike`) respeitando contra-rotação quadril↔peito, balanço oposto de braços, antecipação, *hit-stop* e parábola gravitacional exata em `jump`.
- **Quando usar:** rig parado/em T-pose ou para prototipar rapidamente um novo movimento antes do refinamento no `ai-run`.
- **Quando não usar:** quando já existe animação feita à mão ou mocap aprovado pelo criador (ele sempre cria uma Action nova, mas evite trocar sem motivo).
- **Exemplo:**
  ```bash
  $BL motion-synth --target Hero --preset jump --gravity 9.81 --duration 1.25 --save-blend hero_jump.blend
  ```

### 3. Princípios integrados ao Auto-Fix — `principles_bridge.py` + `fixes/principles_fixes.py`
- **Para que serve:** converte alertas de `principles/` em `Issue` reais com `fix_ids` e score exponencial compatível com `scoring.py`, e disponibiliza 6 corretores reversíveis:
  - `fix_add_anticipation` (`sem_antecipacao`)
  - `fix_break_dead_stop` (`parada_morta`)
  - `fix_stagger_timing` (`tudo_junto`, `membros_espelhados`)
  - `fix_remove_duplicate_hold` (`quadro_repetido`)
  - `fix_arc_kink` (`quina_no_arco`, `quadro_fora_do_arco`)
  - `fix_moving_hold` (`pausa_morta`)
- **Como usar:** automaticamente acionado pelo `ai-run` (com rollback transacional se piorar nota ou alertas ALTOS) ou via `fixes.apply_single_fix(...)` em Python (passe `issue_id` do `principles_bridge` ou o próprio `Issue` em `issue=`).

### 4. Poses-chave e breakdown em arco — `rhythm_math.py` + `poses_tween.py`
- **Para que serve:**
  - `poses-extract`: extrai poses-chave para JSON (`motion-lens.poses/1`).
  - `breakdown`: cria pose intermediária em **arco** (radial ao pai ou elevação perpendicular), com `bias`, `overshoot` e `mirror`.
  - `pose-apply`: mistura uma pose salva em qualquer quadro (`blend` em `[0, 1]` ou `>1` para exagero).
- **Quando usar:** para corrigir `membro_em_linha_reta`, criar transições mais expressivas ou reaproveitar poses entre Actions.
- **Exemplo:**
  ```bash
  $BL poses-extract --target Hero --out poses.json
  $BL breakdown --target Hero --frame-a 1 --frame-b 12 --target-frame 6 --bias 0.55 --arc-height 0.14 --save-blend brk.blend
  ```

### 5. Ritmo em "desenhos" e *Moving Hold* — `rhythm_editor.py`
- **Para que serve:**
  - `rhythm-step`: converte a Action para *on 1s / 2s / 3s* (`CONSTANT`), protegendo quadros de contato/impacto (`--protected`).
  - `rhythm-apply-ref`: redistribui keyframes pelos intervalos reais de `video.json` (saída de `ml.py video`).
  - `moving-hold`: substitui trechos congelados (`pausa_morta`) por deriva sutil com extremos exatamente zerados (sem salto na borda).
- **Quando usar:** ao estilizar em 2s/3s, seguir o tempo de uma referência ou dar vida a pausas mortas.

### 6. Ação secundária física (mola) — `secondary_spring.py` + `v2_blender.py` · `spring-bake`
- **Para que serve:** simula e assa física de mola amortecida em ossos de cabelo, capa, cauda, orelha ou acessórios (mesmo sem keyframes!), com presets `cabelo_leve`, `capa_pesada`, `cauda_elastica` e `acessorio_rigido`.
- **Diferenciais:** modo `--loop` faz *warm-up* para fechar a emenda do ciclo; trava `max_energy_ratio` evita que a secundária roube foco da ação principal (`secundaria_domina`); `--use-layer` grava em camada NLA ajustável.
- **Exemplo:**
  ```bash
  $BL spring-bake --target Hero --bones Tail1,Tail2,Tail3 --preset cauda_elastica --loop --use-layer --save-blend hero_spring.blend
  ```

### 7. Balística e peso real — `ballistics.py` + `v2_blender.py` · `ballistics-audit`
- **Para que serve:** detecta intervalos aéreos, ajusta parábola do COM para a gravidade configurada (`g_eff` em subida vs descida), acusa `flutuacao_acidental`, `queda_sem_peso`, `assimetria_subida_descida` e `aterrissagem_sem_absorcao`, e exporta `squash_beats` diretamente no esquema `--plan` do `squash-create`.
- **Quando usar:** em qualquer salto, queda, arremesso de personagem ou ataque aéreo.
- **Exemplo:**
  ```bash
  $BL ballistics-audit --target Hero --gravity 9.81 --plan-out squash_plan.json
  $BL squash-create --target Hero --plan squash_plan.json --save-blend hero_sq.blend
  ```

### 8. Áudio/batidas e olhar (*eye/head-lead*) — `audio_beats.py` + `v2_blender.py`
- **Para que serve:**
  - `audio-beats`: lê `.wav` (8/16/24/32-bit PCM/float, zero libs externas) e marca batidas `AUD N` na timeline.
  - `audio-sync`: alinha lista de quadros de impacto/acento às batidas mais próximas dentro de `--max-shift`.
  - `gaze-audit` / `gaze-fix`: verifica se cabeça/olhos antecipam a ação do tronco/membro (`olhar_atrasado`), adianta em `lead_frames` e pode inserir piscadas em picos de giro.
- **Quando usar:** cenas com trilha/SFX, diálogos, golpes coreografados ou atuação onde o personagem parece "cego/robótico".

### 9. Multi-alvo e *space switch* sem pop — `multi_target.py`
- **Para que serve:**
  - `multi-audit`: mede dois alvos juntos (`hand_prop_slip`, `impact_desync`, `hitstop_desync`).
  - `multi-hitstop`: insere *hit-stop* sincronizado nos dois rigs no mesmo quadro de contato.
  - `space-switch`: troca espaço de pai/constraint (`CHILD_OF` / `COPY_TRANSFORMS`) mantendo a matriz mundial exata sem pop de 1 frame. Com `--create-constraint`, cria uma constraint `CHILD_OF` persistente (`ML_ChildOf_<pai>`) caso ainda não exista uma equivalente.
- **Quando usar:** combate (atacante + defensor), pegar/soltar props e troca IK/FK/espaço de mão.
- **Otimizador com princípios:** `auto-fix --include-principles` também inclui os corretores de `principles/` no loop fechado com rollback transacional, sem alterar as notas legadas da 1.5.0.

### 10. Camadas NLA não destrutivas — `nla_layers.py`
- **Para que serve:** empilha ajustes como faixas `ML_Layer_*` com `blend_type` e `influence` (0–100%), em vez de gerar cadeias de cópias `_v1_v2_final`.
- **Comandos:** `layer-list`, `layer-create`, `layer-set`, `layer-bake` (com `--clear-ml-layers` antes de exportar!) e `layer-clear` (restaura `ML_Base` para a Action ativa).
- **Atenção no Blender 5.2:** `fcurve_ensure_for_datablock` exige que a Action esteja atribuída ao objeto antes de criar FCurves; os módulos `nla_layers.py`, `v2_blender.py` e `motion_synth.py` já garantem isso automaticamente.

### 11. Guias visuais SVG + página de aprovação — `visual_svg.py`, `visual_guides.py`, `review_page.py`
- **Para que serve:** gera SVGs leves (silhueta 96×96 em NumPy puro + margem **EBU R95** + Linha de Ação + contas de espaçamento nos arcos + barras A/B) sem abrir EEVEE/Cycles nem GPU, além da página `revisao_criador.html` 100% offline com exportação de `veredito.json`.
- **Comandos:** `visual-guides` (SVGs soltos + HTML opcional) e `arc-edit` (ajuste headless de um ponto do arco com janela suave `cos²`).

### 12. Calibração pelo criador — `calibration.py`
- **Para que serve:** fecha o ciclo com o gosto real do jogo. Importa `veredito.json`, agrupa `bom_ignorar` vs `defeito`, sugere supressão ou ajuste de limiar (`confirmed: false`), e só aplica após `calibrate-confirm`.
- **Comandos:** `calibrate-show`, `calibrate-import`, `calibrate-confirm`.

### 13. Higiene de exportação glTF/Godot — `export_hygiene.py` · `export-check`
- **Para que serve:** checa (somente leitura) riscos antes de exportar para a engine: camadas `ML_Layer_*` abertas, `use_nla` desligado com faixas, `tweak mode`, constraints ativas sem bake, escala não uniforme/não aplicada, `rotation_mode` misto, Actions sem `fake_user` e chaves fora do intervalo da cena.
- **Quando usar:** imediatamente antes de exportar `.glb` ou gerar `game-pack`. Com `--strict`, sai com código `1` se houver risco `ALTO`.

### 14. Pacote único de metadados para Godot — `game_pack.py` · `game-pack`
- **Para que serve:** consolida em um único `.mlpack.json` (`motion-lens.gamepack/1`) os eventos de pé (som/poeira), `hit_frames`, `hitstop_windows`, plano de `squash`, contornos de `smear.json`, batidas de áudio, notas e calibração — e roda `verify_pack_parity` (schema, `frame_range`, FPS e consistência entre subsistemas).
- **Quando usar:** na entrega final Blender → Godot, após aprovação do criador e `export-check` limpo.
- **Exemplo:**
  ```bash
  $BL game-pack --target Hero --out hero_jump.mlpack.json --squash-plan squash_plan.json --cal ml_calibracao.json
  ```

---

## Nota sobre API do Blender 5.2 e testes
- Para rodar só a lógica matemática (baixo uso de RAM, < 2 s):
  ```bash
  "<Blender>/5.2/python/bin/python.exe" -X utf8 motion_lens_parts/tests/run_all.py test_v2_physics_audio test_v2_calibration_review test_v2_principles_rhythm test_v2_wave2
  ```
- Para incluir a suíte de integração no Blender (1 processo por vez):
  ```bash
  "<Blender>/5.2/python/bin/python.exe" -X utf8 motion_lens_parts/tests/run_all.py test_v2_
  ```
