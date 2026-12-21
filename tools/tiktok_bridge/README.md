# Ponte TikTok do Egistone

Servidor WebSocket local (`ws://127.0.0.1:8765`) que traduz presentes de uma live do TikTok para o formato
esperado pelo `LiveBridge` do Godot (`scripts/live/live_bridge.gd`).

## mock_bridge (sem dependências)

Simula uma sequência de presentes para testar o jogo sem conexão real:

```bash
node tools/tiktok_bridge/mock_bridge.mjs --mock --port=8765 --token=SEGREDO
```

No Godot (live MVP):

```bash
Godot_v4.7.2-stable_win64.exe --path . -- --live --live-ws=ws://127.0.0.1:8765 --live-token=SEGREDO
```

## tiktok_bridge (ponte real)

Requer o pacote `tiktok-live-connector` instalado nesta pasta:

```bash
cd tools/tiktok_bridge
npm install tiktok-live-connector
node tiktok_bridge.mjs --user=@conta --port=8765 --token=SEGREDO
```

Opções:

- `--user=@conta` (ou env `TIKTOK_USER`): conta da live (o `@` é opcional).
- `--port=8765` (opcional): porta local; use a mesma em `--live-ws=ws://127.0.0.1:8765`.
- `--token=...` (ou env `LIVE_TOKEN`): token opcional repassado em cada evento; deve bater com `--live-token`.

Se `tiktok-live-connector` não estiver instalado, o script imprime a instrução de instalação e sai com código 1.
A conexão com o TikTok reconecta automaticamente com backoff exponencial de 1 s até 30 s.
Os presentes recebidos são transmitidos em JSON para todos os clientes WebSocket conectados.
