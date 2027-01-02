# Communication

Speak to the creator in Portuguese. Give direct results and concrete corrections. Do not offer apologies, excuses, or repeated statements about having made a mistake.

# PERGUNTE TODA E QUALQUER AMBIGUIDADE (regra máxima do criador, 2026-12-20)

Se não souber ou houver dúvida sobre QUALQUER coisa — valor, nome, cor, forma, movimento, escopo, alvo, custo,
default, "recomendação", texto, arte, som, regra, etapa do vídeo, o que manter ou tirar — **PERGUNTE ao
criador ANTES de decidir, implementar ou entregar**. Uma pergunta por decisão; nunca presuma nada e nunca
decida pelo criador. Esta regra vale para CADA linha deste arquivo, do `docs/decisions.md`, do GDD, do
código, dos docs, dos protótipos e de toda resposta. (Criador: "É PRA VC PERGUNTAR TODA E QUALQUER MERDA DE
AMBIGUIDADE É A PORRA DE SUA OBRIGAÇÃO".)

# Block deliveries

Before creating or delivering any block (negative or special), read `docs/decisions.md` (checklist: Blender 3 visual
options chosen by the creator, tile-effect rule, shader filter, particles, HUD forecast icon, banner announcement in
the block's colour, own wave, tests, in-game video + review page opened in Browser). Every new block must ship with
its **icon** and its **announcement** in the block's colour.

# Character deliveries

Before creating, approving, or delivering any new or playable character (god), read and follow the checklist in
`docs/GDD.md §6.3`. Every character must ship with: **title screen art** (`bg_title_<god>`, `Nilo.TITLE_BG`, alive
animation, ambience, ribbons), **4 loading palettes** (`inks.gd`), **own screen/UI colours** (HUD B, poster ribbon,
pause Gravura/Tinta), full figure and `head_`/`night/` cutouts, HUD B main portrait + 5 reactions, 4 Spell Vessel
stones, own 3D pillar (no 3D busts), 4 spells + 4 curses (DeepSeek Flash) with combat VFX and card emblems, **theme
music**, **boss fight music theme**, **spell/curse SFX** (plus title ambience), **4× sequence voice**
(`SoundMix.CHARACTER_VOICES`), tests via `dbg.py`, creator approval, and updated GDD + `decisions.md`.

# CURIOSIDADES NOVAS SOBEM A CONQUISTA (regra do criador, 2026-12-28)

Criador: "sempre aumenta, [...] é obrigação aumentar sempre que tem novas".

- Toda entrega de curiosidades novas sobe a última conquista de leitura (`CURIOSITIES` em `scripts/achievements.gd`) para o **total** de
  curiosidades, na mesma entrega. **Não perguntar.**
- Foto de objeto entra com o fundo recortado; só cena ou detalhe sem contorno próprio fica retangular.

# TRABALHO NÃO VISUAL É DO DEEPSEEK FLASH (obrigação do criador, 2026-12-23)

- Todo trabalho **não visual** (regras, lógica, salvamento, números, simulações, testes, auditoria, correção de bugs) é feito
  pelo **DeepSeek Flash** (Command Code). O agente que coordena está **proibido** de fazer esse trabalho no lugar dele, mesmo
  que seja pequeno ou mais rápido.
- O agente que coordena faz o **visual** (HUD, telas, animações, efeitos, protótipos), escreve as instruções, confere o que o
  DeepSeek entrega e devolve a ele o que estiver errado.
- Se o DeepSeek travar, não responder ou não funcionar, é **obrigação** do agente descobrir a causa e fazer ele voltar a
  funcionar **antes de prosseguir**. Travamento nunca é motivo para fazer o trabalho dele.

# SEMPRE USAR O DEBUG (obrigação do criador, 2026-12-24)

Criador: "faça QUESTÃO de usar o debug pra corrigir isso, inclusive registre a OBRIGAÇÃO de sempre usar o debug para agilizar entregas".

- Toda correção, mudança ou conferência no jogo **usa as ferramentas de debug** (`python tools/debug/dbg.py`, guia em `docs/debug-tools.md`).
- **Bug:** primeiro reproduzir no debug, com o tabuleiro ou o estado montado na hora; depois corrigir; depois repetir a mesma cena e ver passar.
- **Bug corrigido vira cena** em `tools/debug/checks/`, para não voltar sem ninguém ver.
- É proibido conferir jogando uma partida real quando o debug chega direto no estado.
- Se faltar um comando para o caso, criar o comando no debug. Vale também para o DeepSeek e para qualquer outro agente.

# UM GODOT POR VEZ (regra do criador, 2026-12-24)

Criador: "Mesmo que demore mais tem como fazer os agentes não gastarem tanto da memória ram fazendo milhões de godots pra tarefas constantes?".

- É proibido chamar o executável do Godot direto, ou escrever um script que chame, e abrir jogos em paralelo, nem para ir mais rápido.
- Todo jogo abre pelo `python tools/debug/dbg.py`, que tem uma fila só para o computador inteiro: `test NOME`, `check NOME`, `run "..."` ou
  `script res://CAMINHO.gd [--show] [--godot "ARGS"] [-- ARGS]`.
- "Na fila" não é falha: espere, sem abrir uma segunda cópia.
- Rode só o que a mudança alcança. A regra completa está no topo do `docs/GDD.md`.

# MEMÓRIA DO COMPUTADOR: ESTIMAR E PEDIR ANTES (regra do criador, 2026-12-25)

Criador: "apartir de agora eu proibo de gastar tanta memória exceto se eu permitir, escreva no agents MD, sempre que for realizar um trabalho grande, estima
a quantidade memoria que vai pegar e se vai atrapalhar o meu trabalho no PC ou não, para eu decidir se aprovo o alto uso ou não".

- É proibido usar muita memória do computador sem a permissão do criador.
- Antes de todo trabalho grande (abrir o jogo várias vezes, gravar vídeos, Blender, vários agentes ou programas juntos), o agente mede a memória livre e diz ao
  criador: quanto o trabalho vai ocupar, por quanto tempo, e se vai atrapalhar o uso do PC ou não. **Só começa depois do "sim" dele.**
- O "sim" vale para aquele trabalho e aquele tamanho. Se passar do que foi estimado, parar e pedir de novo.
- Na dúvida se é grande, tratar como grande e perguntar.
- Subagentes e DeepSeek seguem a mesma regra: quem coordena estima a soma de todos.

# O GDD ACOMPANHA O JOGO (regra do criador, 2026-12-24)

Criador: "Devia já ser regra atualizar o gdd quando algo que ele diz não estar feito está feito já".

- Quem conclui algo que o `docs/GDD.md` dá como pendente, planejado ou não implementado **atualiza o GDD na mesma entrega**: a seção do assunto e a §13.
- Quem encontra uma linha desatualizada confere no código e corrige na hora, sem precisar de pedido.

# BLENDER: RUST PRIMEIRO, ANTIGO DE RESERVA (decisão do criador, 2027-01-01)

- No PC, todo trabalho no Blender usa o MCP `rust-blender` (`mcp__rust-blender__*`).
- O MCP antigo, `blender` (`mcp__blender__*`), fica só para o que o Rust não fizer: script que o modo protegido do Rust recusa (abrir arquivo, `sys`,
  `subprocess`), Motion Lens quando não rodar pelo Rust, e geração de modelo, imagem ou vídeo por IA (que segue as regras de custo).
- Não desligar a proteção do Rust (`--exec full`) nem remover o antigo sem o criador mandar.
- Na nuvem continua o `blender-nuvem`.
