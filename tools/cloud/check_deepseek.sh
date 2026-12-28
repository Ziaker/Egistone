#!/usr/bin/env bash
set -euo pipefail

if [ "${1:-}" = "--sem-chave" ]; then
    SEM_CHAVE=1
elif [ "$#" -gt 0 ]; then
    echo "uso: check_deepseek.sh [--sem-chave]" >&2
    exit 1
else
    SEM_CHAVE=0
fi

export PATH="$HOME/.local/bin:$PATH"
DS_WATCH="$HOME/.claude/tools/ds-watch.mjs"
CC_VERSION="1.100.3"
FAILED=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; FAILED=1; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

node_is_ok() {
    local v major minor
    command -v node >/dev/null 2>&1 || return 1
    v="$(node -p 'process.versions.node' 2>/dev/null || true)"
    [ -n "$v" ] || return 1
    major="${v%%.*}"
    minor="${v#*.}"
    minor="${minor%%.*}"
    case "$major" in ''|*[!0-9]*) return 1 ;; esac
    case "$minor" in ''|*[!0-9]*) return 1 ;; esac
    if [ "$major" -eq 22 ]; then
        [ "$minor" -ge 21 ]
    elif [ "$major" -ge 24 ]; then
        return 0
    else
        return 1
    fi
}

if ! node_is_ok && [ -x /opt/node24/bin/node ]; then
    mkdir -p "$HOME/.local/bin"
    ln -sf /opt/node24/bin/node "$HOME/.local/bin/node"
    ln -sf /opt/node24/bin/npm "$HOME/.local/bin/npm"
    ln -sf /opt/node24/bin/npx "$HOME/.local/bin/npx"
    hash -r
fi

if node_is_ok; then
    ok "node $(node --version)"
else
    bad "node >= 22.21 (major 22) ou >= 24 (nao 23)"
fi

cc_out="$(npm list -g --depth=0 command-code 2>/dev/null || true)"
if printf '%s\n' "$cc_out" | grep -Fq "command-code@${CC_VERSION}"; then
    ok "command-code ${CC_VERSION}"
else
    bad "command-code ${CC_VERSION}"
fi

if [ -f "$DS_WATCH" ]; then
    ok "ds-watch.mjs em $DS_WATCH"
else
    bad "ds-watch.mjs em $DS_WATCH"
fi

if [ "$SEM_CHAVE" -eq 1 ]; then
    ok "chave (ignorada com --sem-chave)"
    if [ "$FAILED" -ne 0 ]; then
        exit 1
    fi
    exit 0
fi

if [ -z "${COMMAND_CODE_API_KEY:-}" ]; then
    echo "FAIL: chave"
    exit 1
fi
ok "chave: sim"

if [ "$FAILED" -ne 0 ]; then
    exit 1
fi

brief="$tmp/brief.md"
printf 'create the file ola.txt with the single line: ola\n' > "$brief"
if (cd "$tmp" && DS_NO_POPUP=1 node "$DS_WATCH" "$brief" "$tmp/out"); then
    if [ -f "$tmp/ola.txt" ] && [ "$(cat "$tmp/ola.txt")" = "ola" ]; then
        ok "chamada real (ola.txt)"
    else
        bad "chamada real (ola.txt nao criado ou com texto errado)"
    fi
else
    bad "chamada real (ds-watch falhou)"
fi

if [ "$FAILED" -ne 0 ]; then
    exit 1
fi
exit 0
