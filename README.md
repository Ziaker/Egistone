# Egistone — protótipo

Puzzle de troca de blocos com tema egípcio, feito em Godot 4.7, para celular em modo retrato.

## Como jogar
- Arraste um bloco para o lado para trocá-lo de lugar. Linhas de 3 ou mais símbolos iguais somem.
- Blocos que caem e formam um novo trio geram uma **chain**. Limpar 4 ou mais de uma vez gera um **combo**.
- A pilha sobe sem parar. Se encostar no topo, você tem 1,6 s para se salvar antes de perder.
- Quando um trio some, os blocos de cima flutuam 0,25 s antes de cair: dá tempo de encaixar outro bloco embaixo e montar chains de propósito.
- Combos e chains congelam a pilha por alguns segundos (barra azul "PILHA PARADA").
- Swipe para cima num dos pilares sobe a pilha uma fileira na hora (+1 ponto).
- Matches carregam o poder do deus; quando a barra enche, toque nela para usar.
- A cada 25–40 s um item do deus cai do céu: toque nele antes que chegue na pilha. Cada deus tem 3 itens que agem no tabuleiro (ver `docs/ajustes-v2.md`).
- A fase sobe por pontos (500, depois +50% a cada fase): a pilha acelera e você escolhe 1 entre 3 relíquias. Pode trocar as opções 1 vez de graça e mais 2 vezes por anúncio.
- Botão II pausa (o jogo também pausa sozinho se o app sair de foco).
- Ao perder, dá para continuar 1 vez por anúncio. As moedas ganhas servem para girar o Altar de Thoth no menu e desbloquear relíquias.

## Rodar
Abra a pasta no Godot 4.7 e aperte F5, ou rode:

    godot --path .

## Testes
    godot --headless --path . -s res://tests/test_board.gd        # 62 testes de lógica
    godot --path . --resolution 540x960 -- --capture --fresh      # fluxo completo + capturas em captures/

## Ainda simulado
- Os anúncios (`scripts/ads.gd`) são uma tela de 2 s. A troca por AdMob/AppLovin fica para quando houver export Android.
- A arte é desenhada em código (`scripts/ui.gd`, `scripts/art.gd`).
