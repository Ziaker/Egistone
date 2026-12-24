# Implementar os pilares 01 Nilômetro, 02 Naos e 03 Canopos no Egistone

Implemente no jogo em produção os três pares de pilares 3D aprovados pelo criador em 2026-12-23: **01 Nilômetro**, **02 Naos** e **03 Canopos**, incluindo o **sapo Heqet** e o **leão deitado** refeitos à mão. Fale comigo em português. Não faça commit nem push.

Leia `AGENTS.md`, `docs/GDD.md §3`, `docs/decisions.md §27` e `docs/art-references.md`. As referências aprovadas estão em:
- `docs/art-previews/pilares-hud-2026-12-22/index.html` e `pilares-hud.blend`
- `docs/art-previews/pilares-hud-2026-12-22/esculturas/index.html` e `esculturas/bichos.blend` (versões finais do leão e do sapo)
- `prototypes/pilares-hud/` (protótipo isolado com os GLBs e texturas exportados)

Preserve os arquivos de referência e o trabalho existente no repositório (inclusive alterações de outros agentes).

## O que deve ser preservado

- **01 Nilômetro** (`nilometro.glb`, 9.894 tris/pilar): 4 bacias de magia com água que sobe conforme a carga; placa de conquista onde a água desce e entalha o nome; régua do Nilo que molha até a alça do slider; **rã Heqet** refeita à mão na base.
- **02 Naos** (`naos.glb`, ≤ 9.900 tris/pilar): 4 capelas de ouro que acendem conforme a carga; nome batido na folha de ouro na conquista; amuletos que acendem com a alça do slider; **chacal Anúbis** na base (preservado sem alteração).
- **03 Canopos** (`canopos.glb`, 9.894 tris/pilar): 4 vasos que se iluminam por dentro conforme a carga; lamparina que revela o nome pintado na conquista; coluna que se ilumina até a alça do slider; **leão deitado** refeito à mão na base.
- **Contrato do HUD** (`docs/art-previews/pilares-hud-2026-12-22/src/kit.py`): lado esquerdo encaixa exatamente as 4 cartas de magia e os pontos de nível; lado direito encaixa a placa de conquista, trilho do slider, alça e legenda `SUBIR`. Nenhum vértice invade `X: 0..6`.
- **Teto geométrico:** manter ≤ 10.000 triângulos por pilar e texturas empacotadas leves (`albedo`, `normal`, `fx`).

## Integração e validação

1. Copie/mova os assets finais de `prototypes/pilares-hud/assets/` para o local oficial do projeto e ligue os 3 pares ao sistema de pilares existente em `scripts/game_3d.gd` (e shaders/loaders associados), sem quebrar os pilares atuais.
2. Adicione a entrada de cada um dos 3 novos pilares em `LOOKS` de `scripts/ui/wall_carving.gd` (exigido por `docs/decisions.md` e testado por `tests/test_wall_carving.gd`) e garanta que as 888 conquistas caibam nas três placas em PT e EN.
3. Preserve o funcionamento das **Amarras de Linho**, pausa, movimento ambiente desligado, ciclo dia/noite, luta de boss e adaptação para telas altas (`720 × 1600`, 20:9) sem cobrir os capitéis (`tests/test_tall_screen.gd`).
4. **Antes de decidir economia/desbloqueio/interface do Altar ou sorteio aleatório**, pergunte ao criador (uma pergunta por decisão) conforme `AGENTS.md`.
5. Rode os testes existentes relevantes (`test_wall_carving.gd`, `test_tall_screen.gd`, `test_boss_fight.gd` e novos testes para os 3 pilares), capture screenshots in-game em `720 × 1280` e `720 × 1600` (dia, noite, magias carregando/prontas/seladas, slider empurrado e conquista), grave um vídeo curto de verificação e abra a página de revisão no navegador.
6. Atualize `docs/GDD.md` e `docs/decisions.md` conforme o que realmente entrou em produção.
