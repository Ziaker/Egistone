# Ler o ritmo de um vídeo de referência

Dá um vídeo e recebe a ficha de tempos dele: quanto dura cada desenho, onde o movimento se repete, em que desenhos há rasgo, borrão,
salto ou clarão, e onde ele segura a pose. Serve para copiar o ritmo de uma referência sem contar quadro no olho, e para conferir
se a cópia ficou no mesmo tempo. Precisa do ffmpeg no PATH.

## No Blender
Painel **Motion Lens > Comparacao DTW, Video & Baseline > Ler video de referencia**. Escolha o arquivo. Ele abre uma página com o vídeo, a linha do
tempo e cada desenho para clicar, e põe marcas na linha do tempo a partir do quadro atual: `REF 1`, `REF 2`, `REF 4 rasgo`..., já na taxa
da cena. Se o movimento se repete, as marcas são as de uma volta, e `REF volta` é onde ela fecha. Ler de novo troca só as marcas `REF`, e
**Limpar auxiliares de cena** as tira. Nada mais da cena muda.

## Na linha de comando
```
ML video referencia.mp4 --out pasta                       página, video.json e resumo
ML video referencia.mp4 --with meu.mp4 --out pasta        a referência contra o seu
ML video referencia.mp4 --from 2 --to 6 --area 40,60,500,466
```
Sem `--area`, mede a parte da imagem que mais se mexe em cada tomada. Se outra parte também se mexe (um vídeo com dois painéis), o texto
diz qual `--area` usar. Cada leitura vai até 60 s.

## O que ele chama de quê
- **Desenho**: uma imagem diferente da anterior. Tudo se conta em desenhos, e por isso uma volta em câmera lenta é a mesma volta.
- **Ciclo**: de quantos em quantos desenhos o movimento se repete. Só aparece se a repetição foi vista por pelo menos meia volta.
- **Rasgo**: não se parece com nenhum vizinho e tem 1,2 vez o contorno deles, ou mais: lascas, cópias, riscos.
- **Borrão macio**: não se parece com nenhum vizinho e tem menos contorno: desfoque de movimento.
- **Salto**: não se parece com nenhum vizinho, mas o contorno é o mesmo: a peça foi longe sem smear.
- **Clarão, quadro escuro, pose parada, tremor**: a luz pula e volta; o desenho dura três vezes os outros; a câmera vai e volta.

## Limites
- Ele mede a imagem, não entende a cena: não sabe o que é braço nem quem bateu em quem.
- `speed` é para onde os pedaços da imagem foram, até 11% da largura da área por desenho. Mais que isso, ou num rasgo, vem vazio.
- Duas coisas que se mexem na mesma área se misturam. Separe com `--area`.
- Em **Forma do ritmo**, 100% quer dizer que a imagem acelera e segura nos mesmos momentos. Não quer dizer que as poses são iguais nem que ficou bom.
