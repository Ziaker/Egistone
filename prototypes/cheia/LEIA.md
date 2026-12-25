# Cheia (guardada para o futuro)

**GUARDADO a pedido do criador em 2026-12-24. Não apagar.** "guarde as ideias da cheia para outra implementação futura sobre algo futuro". Não está no
jogo nem vai no aplicativo exportado. Ainda não tem destino: quem decide onde entra é o criador.

Nasceu como uma das cinco opções da tela de pausa (`docs/decisions.md` §42). Ver: `EXPERIMENTAR.bat` abre o jogo com ela no lugar da pausa, sem usar o
save do criador. Vídeos e fotos: `docs/art-previews/pausa-2026-12-24/cheia/`.

## A ideia

O Nilo sobe e cobre o poço. O tabuleiro não some: fica debaixo d'água, borrado e ondulado, e as palavras são luz escrita na superfície.

## As ideias, uma a uma (cada uma serve sozinha em outro lugar)

| Ideia | Como é feita | Onde está |
|---|---|---|
| **A água sobe e balança** | O nível sobe em 0,95 s passando um pouco do ponto; a linha da superfície balança e acalma em 1,7 s | `cheia.gd` `enter()`, uniforms `level` e `slosh` |
| **O jogo debaixo d'água** | Uma foto do jogo parado, lida mais borrada quanto mais fundo, torcida por ondas; de dia o verde do Nilo, à noite azul com reflexo da lua | `cheia.gdshader`, uniforms `shot`, `full`, `night` |
| **Palavras de luz** | As palavras são escritas numa textura e o shader acende a água nelas; em volta de cada uma há um caminho de luz, largo no meio e fino nas pontas | `cheia.gd` `_words()`, canais vermelho, verde e azul |
| **O dedo faz anéis** | Cada toque e cada arrasto solta um anel que entorta a imagem e o brilho (até 6 ao mesmo tempo) | `ring()`, uniform `rings` |
| **Peixes que fogem** | Quatro sombras de peixe passeiam em curvas lentas e disparam para longe do dedo (raio de 330) | `_school()`, uniforms `fish` e `swim` |
| **Bolhas que saem das pedras** | O ar escapa do alto de cada coluna empilhada, na abertura e de vez em quando depois | `_bubbles()`, lista `stack` com o alto de cada coluna |
| **A água vai embora** | Na saída o nível cai em 0,7 s e o jogo aparece seco por trás | `leave()`, uniform `drain` |

## O que já se sabe

- **Preço:** a tela inteira passa por um shader com a foto do jogo; o 3D pode ficar desligado enquanto ela cobre tudo.
- **Menos movimento:** sem peixes, sem balanço e sem anéis; só esmaece.
- **Não foi feito:** Poderes e Ajustes nesta aparência.
- **Referências:** a cheia do Nilo (`docs/art-references.md` §37).

## Arquivos

`cheia.gd` e `cheia.gdshader` são a tela; `kit.gd` é a base com fontes, palavras e toques; `mount.gd` põe a tela por cima da pausa do jogo; `jogar.gd` abre.
