#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GODOT_VERSION="4.7.2"
GODOT_DIR="$HOME/godot"
GODOT_BIN="$GODOT_DIR/Godot_v${GODOT_VERSION}-stable_linux.x86_64"
GODOT_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

if [ "$(id -u)" -eq 0 ]; then
    SUDO=()
else
    SUDO=(sudo)
fi

PKGS=(
    unzip curl xvfb xauth mesa-vulkan-drivers libgl1-mesa-dri libxcursor1
    libxinerama1 libxrandr2 libxi6 libasound2t64 fontconfig ffmpeg
)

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
                echo "aviso: pacotes nao instalados: ${failed[*]} (as ferramentas headless continuam sem eles)" >&2
            fi
        fi
    fi
fi

for tool in curl unzip; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "erro: $tool nao esta instalado e e necessario" >&2
        exit 1
    fi
done

mkdir -p "$GODOT_DIR"
if [ ! -x "$GODOT_BIN" ]; then
    echo "baixando Godot ${GODOT_VERSION}..."
    zip="$tmp/godot.zip"
    curl -fsSL -o "$zip" "$GODOT_URL"
    if ! unzip -tq "$zip" >/dev/null; then
        echo "erro: o zip do Godot nao abre: $GODOT_URL" >&2
        exit 1
    fi
    mkdir -p "$tmp/godot"
    unzip -q "$zip" -d "$tmp/godot"
    found="$(find "$tmp/godot" -maxdepth 2 -type f -name "Godot_v${GODOT_VERSION}-stable_linux.x86_64" -print -quit)"
    if [ -z "$found" ]; then
        echo "erro: binario do Godot nao encontrado no zip" >&2
        exit 1
    fi
    cp "$found" "$GODOT_BIN"
    chmod +x "$GODOT_BIN"
fi

cd "$ROOT"

fingerprint() {
    local out
    if out="$(git ls-files -s -- assets prototypes locale project.godot 2>/dev/null)"; then
        printf '%s' "$out" | sha1sum | cut -d' ' -f1
    else
        printf '%s' "sem_git"
    fi
}

import_mark="$ROOT/.godot/cloud_import_ok"
want_fp="$(fingerprint)"
have_fp="$(cat "$import_mark" 2>/dev/null || true)"

if [ "$want_fp" != "$have_fp" ]; then
    echo "importando o projeto..."
    rm -f "$import_mark"
    log="$tmp/import.log"
    status=0
    "$GODOT_BIN" --headless --path . --import >"$log" 2>&1 || status=$?
    if grep -q "SCRIPT ERROR" "$log"; then
        grep "SCRIPT ERROR" "$log" >&2 || true
        echo "erro: erros de script na importacao" >&2
        exit 1
    fi
    if [ "$status" -ne 0 ]; then
        tail -n 40 "$log" >&2 || true
        echo "erro: a importacao do projeto falhou (codigo $status)" >&2
        exit 1
    fi
    mkdir -p "$ROOT/.godot"
    printf '%s\n' "$want_fp" >"$import_mark"
fi

echo "pronto: Godot ${GODOT_VERSION} em ${GODOT_BIN}"
