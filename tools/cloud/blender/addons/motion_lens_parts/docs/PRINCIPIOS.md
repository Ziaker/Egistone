# Princípios de animação

Mede, em qualquer animação de ossos ou de objeto, o que o squash & stretch não cobre. Só lê: não muda chaves, malha nem cena.
`BL` = `blender --background --factory-startup cena.blend --python motion_lens_parts/cli.py --`.

```
BL principles-audit [--target NOME] [--action A | --all-actions] [--only antecipacao,pausas,arcos,pose,camera] [--skip OSSOS]
                    [--camera NOME] [--declare D.json] [--max-alerts N] [--out A.json] [--save-clips PASTA]
BL principles-describe                                       cada limite, com a unidade e o porquê
```

No painel: Motion Lens > Princípios de animação. O número de cada linha leva ao quadro.

## O que ela acusa

| Medida | Alertas |
|---|---|
| `antecipacao` | `sem_antecipacao`: ação rápida sai de uma pose parada. `parada_morta`: tudo para junto e nada passa do ponto. `oscila_demais`: não assenta. `cadeia_em_bloco`: cauda ou capa vai como um bastão. `ponta_lidera`: a ponta puxa a base. `padrao_mecanico` (aviso) |
| `pausas` | `pausa_morta`, `pausa_invisivel`, `clipe_parado`: nada se mexe. `quadro_repetido`: um quadro igual no meio do movimento. `tudo_junto` (aviso): todas as partes começam e param no mesmo instante. `secundaria_domina`, `acento_escondido`: só com as partes declaradas |
| `arcos` | `quina_no_arco`: o caminho quebra sem frear. `quadro_fora_do_arco`: um desenho sai do caminho e volta. `serrilha_na_rota`: treme enquanto avança. `membro_em_linha_reta` |
| `pose` | `linha_rija`: o corpo fica reto e em pé enquanto os membros agem. `poses_timidas`, `poses_repetidas`: falta contraste. `membros_espelhados`: os dois lados fazem o mesmo, juntos |
| `camera` | `parte_ativa_oculta`: a ação fica atrás do corpo. `parte_ativa_na_massa`: some dentro do contorno dele. `outro_angulo_mais_claro`: diz quanto girar. `parte_ativa_cortada`, `parte_ativa_na_borda`: sai do quadro. `acao_na_profundidade`: o caminho vai na direção da câmera |

`alerta` pesa em `--max-alerts`; `aviso` só informa. `nao_avaliado` diz o que não deu para medir e por quê: leia antes de concluir que
está tudo certo. `intencionais` são pausas e recuos que fazem parte da ação.

## Diga o que é de propósito

`--declare` aceita um arquivo ou o próprio JSON; o contrato da cena guarda o mesmo em `principios`.

```json
{"acao": true, "ciclo": false, "mecanico": false, "contatos": [0.62], "simetrico": ["LeftArm", "RightArm"],
 "principal": "RightArm", "secundaria": "Tail", "pausas": [[0.6, 1.1]], "passivas": ["Tail"], "poses_chave": [1, 18, 24]}
```

- `acao`: golpe, lançamento ou pulo; cobra linha de ação e contraste. `mecanico`: robô ou máquina; retas e paradas secas valem.
- `contatos` e `pausas` em segundos desde o começo do clipe; `poses_chave` em quadros da cena.
- As partes têm o nome da corrente (`LeftArm`, `Tail`, `Chain_Copa`) ou de um osso. `correntes` do resultado lista todas.

## Limites do que ela vê

- A câmera é a da cena. Se o jogo enquadra de outro jeito, ponha essa câmera ou use `--camera`; com câmera livre, declare `camera_livre`.
- Com `--action` ou `--all-actions`, o osso que a Action medida não mexe fica em repouso, como no exportador glTF. No fim, a Action e a pose voltam.
- Um clipe que já começa em movimento não mostra a antecipação: meça com a animação anterior junto.
- Os limites marcados sem fonte saíram de bonecos de teste. A ferramenta mede; quem aprova é o criador.
- Ela não troca a leitura de espaçamento do `audit`: um salto grande entre dois quadros é dele.

## De onde vêm as regras

- Lasseter 1987, [Principles of Traditional Animation Applied to 3D Computer Animation](https://www.ics.uci.edu/~fowlkes/class/ics162/exercises/lasseter.pdf): antecipação, continuidade, ação secundária, encenação, membros gêmeos.
- Lasseter 1994, [Tricks to Animating Characters with a Computer](https://education.siggraph.org/static/HyperGraph/animation/character_animation/principles/lasseter_s94.htm), e Animation Mentor, [moving hold](https://www.animationmentor.com/blog/why-all-animators-need-to-master-the-moving-hold/): pausa morta e pausa viva.
- Animation Mentor, [arcos](https://www.animationmentor.com/blog/arc-the-12-basic-principles-of-animation/), e AnimSchool, [um quadro fora do arco](https://blog.animschool.edu/tag/arcs/).
- Brian LeMay, [ordem em que as partes quebram](https://brianlemay.com/Pages/animationschool/animation/1stsemesteranimation/successivebreaking.html) e [linha de ação](https://brianlemay.com/Drawingcourse/LineofAction.html).
- Animation Mentor, [twinning](https://newsletters.animationmentor.com/newsletter/0307/feature_geek.html); Coleman 2008, [Staggered Poses](https://research.cs.wisc.edu/graphics/Papers/Gleicher/Mocap/splayedSca08Final.pdf).
- Assa 2008, [Motion Overview of Human Actions](https://cgvsl-ncku.github.io/Motion_Overview/paperfinal.pdf), e [EBU R 95](https://tech.ebu.ch/docs/r/r095.pdf): ângulo mais claro e margem de segurança do quadro.
