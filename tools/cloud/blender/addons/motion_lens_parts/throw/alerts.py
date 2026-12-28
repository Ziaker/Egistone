"""Glossário dos alertas de arremesso: o que cada um quer dizer, para quem lê o relatório sem ler o código."""
from __future__ import annotations

from ..models import (
    CATEGORY_ARCS_OVERLAP,
    CATEGORY_CONTACTS_WEIGHT,
    CATEGORY_CONTRACT,
    CATEGORY_HANDOFF,
    CATEGORY_RIG_HYGIENE,
    CATEGORY_SCREEN,
    CATEGORY_SPIN,
    CATEGORY_TIMING,
)


# kind -> (pilar, o que quer dizer). O teste `test_throw_ai.py` cobra que nenhum alerta fique de fora e que nenhum sobre
ALERTS: dict[str, tuple[str, str]] = {
    # ------------------------------------------------------------------ continuidade do gesto
    "tranco_para_tras": (CATEGORY_HANDOFF, "solta, a carta volta contra o gesto do jogador antes de ir"),
    "quebra_de_direcao": (CATEGORY_HANDOFF, "o voo larga cedo demais o rumo em que o jogador puxou"),
    "velocidade_solta_do_gesto": (CATEGORY_HANDOFF, "a velocidade do comeco do voo nao tem relacao com a forca do gesto"),
    "pulo_de_posicao": (CATEGORY_HANDOFF, "a carta muda de lugar de repente no instante de soltar"),
    "tranco_de_aceleracao": (CATEGORY_HANDOFF, "o ritmo da um degrau logo depois de soltar"),
    "giro_solto": (CATEGORY_HANDOFF, "a carta se enrola para um lado e so depois gira para o outro, ou desfaz o giro que tinha na mao"),
    "inclinacao_solta": (CATEGORY_HANDOFF, "a carta vinha inclinando para um lado na mao e, solta, inclina de volta para o outro"),
    "tranco_no_giro": (CATEGORY_HANDOFF, "a velocidade do giro muda de repente ao soltar"),
    "pulo_de_rotacao": (CATEGORY_HANDOFF, "a carta muda de angulo de repente no instante de soltar"),
    "troca_de_forma": (CATEGORY_HANDOFF, "tamanho, esticao ou curvatura trocam de valor em um quadro"),
    "forma_muda_rapido": (CATEGORY_HANDOFF, "tamanho, esticao ou curvatura passam do limite por quadro, mas crescendo aos poucos"),
    "atraso_do_dedo": (CATEGORY_HANDOFF, "a carta segue o dedo com atraso demais durante o arraste"),
    # ------------------------------------------------------------------ leitura na tela
    "teletransporte": (CATEGORY_SCREEN, "duas poses seguidas ficam separadas e nada as liga: o olho perde a carta"),
    "passo_grande": (CATEGORY_SCREEN, "aviso: um passo maior que quase uma carta, mas as poses ainda se tocam"),
    "teletransporte_a_30_fps": (CATEGORY_SCREEN, "aviso: as poses so se separam em aparelho que roda a 30 quadros por segundo"),
    # ------------------------------------------------------------------ trajetória
    "quina": (CATEGORY_ARCS_OVERLAP, "a rota muda de rumo de uma vez, sem frear antes"),
    "lado_errado": (CATEGORY_ARCS_OVERLAP, "a volta sai pelo lado contrario ao do gesto (ou ao do slot, quando o gesto nao e lateral)"),
    # ------------------------------------------------------------------ ritmo
    "arranco": (CATEGORY_TIMING, "ja em movimento, a carta dispara de um quadro para o outro"),
    "freada_brusca": (CATEGORY_TIMING, "a carta perde a velocidade de uma vez no meio do voo"),
    "pico_isolado": (CATEGORY_TIMING, "um quadro sozinho corre muito mais que os vizinhos"),
    "pico_de_velocidade": (CATEGORY_TIMING, "o momento mais rapido foge demais da media do voo"),
    # ------------------------------------------------------------------ giro
    "sentido_errado": (CATEGORY_SPIN, "aviso: o giro vai para o lado contrario ao do gesto (ou ao do slot, quando o gesto nao e lateral)"),
    "giro_pula": (CATEGORY_SPIN, "a rotacao pula em um quadro no meio do voo, como quando o slerp troca de caminho"),
    "giro_volta": (CATEGORY_SPIN, "o giro anda para tras no meio do voo"),
    "giro_para": (CATEGORY_SPIN, "o giro quase some entre dois trechos girando"),
    "giro_sem_curva": (CATEGORY_SPIN, "o giro arranca ou freia de uma vez, em dois quadros"),
    "eixo_pula": (CATEGORY_SPIN, "o eixo da rotacao muda de um quadro para o outro"),
    "ilusao_da_roda": (CATEGORY_SPIN, "o giro por quadro e tanto que a carta parece parada ou girando ao contrario"),
    # ------------------------------------------------------------------ pouso
    "para_no_ar": (CATEGORY_CONTACTS_WEIGHT, "a carta quase para no ar antes de mergulhar no slot"),
    "paira_no_ar": (CATEGORY_CONTACTS_WEIGHT, "o centro da carta quase nao sai do lugar no alto da rota, enquanto ela segue girando"),
    "chega_freando": (CATEGORY_CONTACTS_WEIGHT, "a carta encosta no slot mais devagar do que vinha, em vez de acelerar ate o contato"),
    "escorrega": (CATEGORY_CONTACTS_WEIGHT, "a carta anda na mesa depois de encostar"),
    "gira_no_slot": (CATEGORY_CONTACTS_WEIGHT, "a carta ainda gira depois de encostar"),
    "pose_final_errada": (CATEGORY_CONTACTS_WEIGHT, "a ultima pose nao e a do slot"),
    # ------------------------------------------------------------------ contrato
    "contrato_janela": (CATEGORY_CONTRACT, "uma fase comecou ou acabou fora da janela que o contrato pede"),
    "contrato_deformacao": (CATEGORY_CONTRACT, "o achatamento ou esticao que o contrato promete nao aparece"),
    "contrato_pose": (CATEGORY_CONTRACT, "a pose final nao e a que o contrato declara"),
    # ------------------------------------------------------------------ higiene dos dados
    "matriz_espelhada": (CATEGORY_RIG_HYGIENE, "a matriz da carta esta do avesso em um eixo: tamanho negativo"),
    "tamanho_zero": (CATEGORY_RIG_HYGIENE, "a carta fica sem tamanho em algum quadro"),
    "quadro_repetido": (CATEGORY_RIG_HYGIENE, "a carta congela em pleno voo: um quadro igual ao anterior"),
    "buraco_no_tempo": (CATEGORY_RIG_HYGIENE, "falta quadro na gravacao, e o que se mede ali e palpite"),
    "tela_nao_bate": (CATEGORY_RIG_HYGIENE, "o px gravado nao e onde a camera ve a carta"),
    "deformacao_fora_da_janela": (CATEGORY_RIG_HYGIENE, "a carta deforma em um momento que o contrato nao declara"),
}
