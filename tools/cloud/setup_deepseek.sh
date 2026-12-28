#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
NODE_VERSION="22.24.0"
REQUIRED_NODE_MAJOR=22
NODE_DIR="$HOME/.local/node"
NODE_FILE="node-v${NODE_VERSION}-linux-x64.tar.xz"
NODE_URL="https://nodejs.org/dist/v${NODE_VERSION}/${NODE_FILE}"
NODE_SHASUMS_URL="https://nodejs.org/dist/v${NODE_VERSION}/SHASUMS256.txt"
CC_VERSION="1.100.3"
DS_WATCH="$HOME/.claude/tools/ds-watch.mjs"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

if [ "$(id -u)" -eq 0 ]; then
    SUDO=()
else
    SUDO=(sudo)
fi

PKGS=(curl xz-utils ca-certificates)

if command -v apt-get >/dev/null 2>&1; then
    missing=()
    for pkg in "${PKGS[@]}"; do
        if [ "$(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null || true)" != "install ok installed" ]; then
            missing+=("$pkg")
        fi
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        echo "instalando pacotes do apt: ${missing[*]}"
        if ! "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get update; then
            echo "aviso: apt-get update falhou; continuando mesmo assim" >&2
        fi
        if ! "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y "${missing[@]}"; then
            echo "aviso: apt falhou ao instalar em conjunto; tentando um por um" >&2
            failed=()
            for pkg in "${missing[@]}"; do
                if ! "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y "$pkg"; then
                    echo "aviso: apt nao conseguiu instalar $pkg" >&2
                    failed+=("$pkg")
                fi
            done
            if [ "${#failed[@]}" -gt 0 ]; then
                echo "aviso: pacotes nao instalados: ${failed[*]}" >&2
            fi
        fi
    fi
fi

for tool in curl tar xz sha256sum; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "erro: $tool nao esta instalado e e necessario" >&2
        exit 1
    fi
done

export PATH="$HOME/.local/bin:$PATH"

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

if ! node_is_ok; then
    echo "baixando Node ${NODE_VERSION}..."
    archive="$tmp/$NODE_FILE"
    shasums="$tmp/SHASUMS256.txt"
    if ! curl -fsSL --retry 3 -o "$archive" "$NODE_URL"; then
        echo "erro: nao consegui baixar o Node; nodejs.org precisa estar nos dominios permitidos do ambiente da nuvem" >&2
        exit 1
    fi
    if ! curl -fsSL --retry 3 -o "$shasums" "$NODE_SHASUMS_URL"; then
        echo "erro: nao consegui baixar o SHASUMS256.txt do Node ${NODE_VERSION}" >&2
        exit 1
    fi
    expected="$(awk -v f="$NODE_FILE" '$2 == f { print $1; exit }' "$shasums")"
    actual="$(sha256sum "$archive" | awk '{print $1}')"
    if [ -z "$expected" ] || [ "$expected" != "$actual" ]; then
        echo "erro: sha256 do Node ${NODE_VERSION} nao confere com o SHASUMS256.txt" >&2
        exit 1
    fi
    mkdir -p "$tmp/node"
    if ! tar -xJf "$archive" -C "$tmp/node"; then
        echo "erro: nao consegui extrair o arquivo do Node" >&2
        exit 1
    fi
    src="$tmp/node/node-v${NODE_VERSION}-linux-x64"
    if [ ! -x "$src/bin/node" ]; then
        echo "erro: binario do Node nao encontrado no pacote" >&2
        exit 1
    fi
    rm -rf "$NODE_DIR"
    mkdir -p "$(dirname "$NODE_DIR")"
    mv "$src" "$NODE_DIR"
    mkdir -p "$HOME/.local/bin"
    ln -sf "$NODE_DIR/bin/node" "$HOME/.local/bin/node"
    ln -sf "$NODE_DIR/bin/npm" "$HOME/.local/bin/npm"
    ln -sf "$NODE_DIR/bin/npx" "$HOME/.local/bin/npx"
fi

if ! command -v node >/dev/null 2>&1; then
    echo "erro: node nao encontrado depois da instalacao" >&2
    exit 1
fi
if ! command -v npm >/dev/null 2>&1; then
    echo "erro: npm nao encontrado depois da instalacao" >&2
    exit 1
fi

if ! npm list -g --depth=0 command-code 2>/dev/null | grep -Fq "command-code@${CC_VERSION}"; then
    echo "instalando command-code ${CC_VERSION}..."
    prefix="$(npm prefix -g)"
    if [ -w "$prefix" ]; then
        npm install -g "command-code@${CC_VERSION}"
    else
        "${SUDO[@]}" npm install -g "command-code@${CC_VERSION}"
    fi
fi

prefix="$(npm prefix -g)"
if [ -x "$prefix/bin/command-code" ] && [ "$prefix/bin" != "$HOME/.local/bin" ]; then
    mkdir -p "$HOME/.local/bin"
    ln -sf "$prefix/bin/command-code" "$HOME/.local/bin/command-code"
fi

mkdir -p "$(dirname "$DS_WATCH")"
cp -f "$ROOT/tools/cloud/ds-watch.mjs" "$DS_WATCH"

if [ -z "${COMMAND_CODE_API_KEY:-}" ]; then
    echo "aviso: COMMAND_CODE_API_KEY nao esta definida" >&2
    echo "aviso: adicione COMMAND_CODE_API_KEY nas variaveis de ambiente do ambiente da nuvem e inclua api.commandcode.ai nos dominios permitidos" >&2
fi

node_path="$(command -v node)"
ready="pronto: Node $(node --version) em ${node_path}, command-code ${CC_VERSION}, ds-watch.mjs em ${DS_WATCH}"
case "$node_path" in
    "$HOME/.local/bin/"*) ready="$ready; coloque $HOME/.local/bin primeiro no PATH (export PATH=\"\$HOME/.local/bin:\$PATH\")" ;;
esac
echo "$ready"
