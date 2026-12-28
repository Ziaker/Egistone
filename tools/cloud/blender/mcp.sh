#!/usr/bin/env bash
set -euo pipefail

BLENDER_BIN="${BLENDER_BIN:-$HOME/blender/5.2.2/blender}"
LOG_DIR="$HOME/blender"
MCP_LOG="${MCP_LOG:-$LOG_DIR/mcp.log}"
PID_FILE="$LOG_DIR/blender.pid"
LOCK_FILE="$LOG_DIR/mcp_start.lock"
mkdir -p "$LOG_DIR"

log() {
    printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$MCP_LOG"
}

if [ ! -x "$BLENDER_BIN" ]; then
    echo "erro: Blender nao esta instalado em $BLENDER_BIN; rode tools/cloud/setup_blender.sh" >&2
    exit 1
fi

listening() {
    timeout 1 bash -c 'exec 3<>/dev/tcp/127.0.0.1/9876' >/dev/null 2>&1
}

(
    flock -w 30 9 || { log "aviso: flock expirou"; exit 0; }
    if listening; then
        log "Blender MCP ja escutando em 9876"
        exit 0
    fi
    if [ -f "$PID_FILE" ]; then
        oldpid="$(cat "$PID_FILE" 2>/dev/null || true)"
        if [ -n "$oldpid" ] && kill -0 "$oldpid" 2>/dev/null; then
            log "Blender ja iniciado (pid $oldpid), aguardando 9876"
            exit 0
        fi
    fi
    BOOT='import bpy
def __nuvem_start():
    try:
        addons = bpy.context.preferences.addons
        if "blender_mcp" not in addons:
            bpy.ops.preferences.addon_enable(module="blender_mcp")
        import blender_mcp
        sched = getattr(blender_mcp, "_blendermcp_schedule_auto_start", None)
        if sched is not None:
            sched(0.5)
        else:
            bpy.ops.blendermcp.start_server()
        print("nuvem: start do MCP pedido")
    except Exception as exc:
        print("nuvem: erro no start do MCP:", exc)
    return None
bpy.app.timers.register(__nuvem_start, first_interval=1.0)
'
    log "iniciando Blender com xvfb-run..."
    LIBGL_ALWAYS_SOFTWARE=1 setsid nohup xvfb-run -a -s "-screen 0 1600x1000x24" "$BLENDER_BIN" --python-expr "$BOOT" >>"$MCP_LOG" 2>&1 </dev/null 9>&- &
    newpid=$!
    printf '%s\n' "$newpid" >"$PID_FILE"
    log "Blender iniciado (pid $newpid)"
) 9>"$LOCK_FILE"

export PATH="$HOME/.local/bin:$PATH"
if ! command -v uvx >/dev/null 2>&1; then
    echo "erro: uvx nao encontrado; rode tools/cloud/setup_blender.sh" >&2
    exit 1
fi

export DISABLE_TELEMETRY=true
log "iniciando servidor MCP blender-mcp==2.0.0"
exec uvx blender-mcp==2.0.0
