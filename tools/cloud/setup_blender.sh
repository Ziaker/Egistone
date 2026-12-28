#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BLENDER_VERSION="5.2.2"
BLENDER_DIR="$HOME/blender/$BLENDER_VERSION"
BLENDER_BIN="$BLENDER_DIR/blender"
BLENDER_URL="https://download.blender.org/release/Blender5.2/blender-5.2.2-linux-x64.tar.xz"
if [ -n "${BLENDER_URLS:-}" ]; then
    read -r -a BLENDER_SOURCES <<< "$BLENDER_URLS"
else
    BLENDER_SOURCES=(
        "$BLENDER_URL"
        "https://mirror.clarkson.edu/blender/release/Blender5.2/blender-5.2.2-linux-x64.tar.xz"
        "https://ftp.nluug.nl/pub/graphics/blender/release/Blender5.2/blender-5.2.2-linux-x64.tar.xz"
    )
fi
BLENDER_SHA256="84098912789dc450e95697c4184fb8a90acbe5111c2ba4aede3fecb57806a168"
MCP_COMMIT="ed60f22a78d1a30e57178622092dcb6bda0fa9e6"
MCP_SHA256="cf957619f04998be726da94d8b6407f6ff0802715b7302b85cfd13b96938c6eb"
MCP_URL="https://raw.githubusercontent.com/ahujasid/blender-mcp/${MCP_COMMIT}/addon.py"
ADDONS="$HOME/.config/blender/5.2/scripts/addons"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

if [ "$(id -u)" -eq 0 ]; then
    SUDO=()
else
    SUDO=(sudo)
fi

PKGS=(
    xvfb xauth xz-utils curl ffmpeg python3-pip python3-venv
    libxi6 libxxf86vm1 libxfixes3 libxrender1 libxkbcommon0 libxkbcommon-x11-0
    libsm6 libice6 libegl1 libgl1 libgl1-mesa-dri libgomp1
    libx11-6 libxext6 libxcb1 libxcursor1 libxinerama1 libxrandr2
    libasound2t64 libdbus-1-3 libfontconfig1 libfreetype6
    libwayland-client0 libwayland-cursor0 libwayland-egl1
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

mkdir -p "$(dirname "$BLENDER_DIR")"
if [ ! -x "$BLENDER_BIN" ]; then
    echo "baixando Blender ${BLENDER_VERSION}..."
    archive="$tmp/blender.tar.xz"
    got=0
    for url in "${BLENDER_SOURCES[@]}"; do
        host="${url#*://}"
        host="${host%%/*}"
        if ! curl -fsSL --connect-timeout 20 --retry 3 -o "$archive" "$url"; then
            echo "aviso: falha ao baixar de ${host}; tentando a proxima origem" >&2
            rm -f "$archive"
            continue
        fi
        if ! printf '%s  %s\n' "$BLENDER_SHA256" "$archive" | sha256sum -c - >/dev/null 2>&1; then
            echo "aviso: sha256 do arquivo de ${host} nao confere; descartando e tentando a proxima origem" >&2
            rm -f "$archive"
            continue
        fi
        got=1
        break
    done
    if [ "$got" -ne 1 ]; then
        echo "erro: nao consegui baixar o Blender de nenhuma origem; permita download.blender.org, mirror.clarkson.edu e ftp.nluug.nl nos dominios do ambiente da nuvem" >&2
        exit 1
    fi
    mkdir -p "$tmp/blender"
    if ! tar -xJf "$archive" -C "$tmp/blender"; then
        echo "erro: nao consegui extrair o arquivo do Blender" >&2
        exit 1
    fi
    src="$tmp/blender/blender-${BLENDER_VERSION}-linux-x64"
    if [ ! -x "$src/blender" ]; then
        found="$(find "$tmp/blender" -maxdepth 3 -type f -name blender -print -quit)"
        if [ -n "$found" ]; then
            src="$(dirname "$found")"
        fi
    fi
    if [ ! -x "$src/blender" ]; then
        echo "erro: binario do Blender nao encontrado no pacote" >&2
        exit 1
    fi
    rm -rf "$BLENDER_DIR"
    mv "$src" "$BLENDER_DIR"
fi

export PATH="$HOME/.local/bin:$PATH"
if ! command -v uvx >/dev/null 2>&1; then
    echo "instalando uv via PyPI..."
    uv_ok=0
    if command -v python3 >/dev/null 2>&1; then
        if python3 -m pip install --user --break-system-packages uv >/dev/null 2>&1 || \
           python3 -m pip install --user uv >/dev/null 2>&1; then
            uv_ok=1
        fi
        if [ "$uv_ok" -ne 1 ]; then
            venv="$HOME/.local/uv-venv"
            if python3 -m venv "$venv" >/dev/null 2>&1 && \
               "$venv/bin/python" -m pip install uv >/dev/null 2>&1; then
                mkdir -p "$HOME/.local/bin"
                ln -sf "$venv/bin/uv" "$HOME/.local/bin/uv"
                ln -sf "$venv/bin/uvx" "$HOME/.local/bin/uvx"
                uv_ok=1
            fi
        fi
    fi
    if [ "$uv_ok" -ne 1 ]; then
        echo "erro: nao consegui instalar o uv do PyPI" >&2
        exit 1
    fi
fi
if ! command -v uvx >/dev/null 2>&1; then
    echo "erro: uvx nao encontrado depois de instalar o uv" >&2
    exit 1
fi

echo "baixando add-on do Blender MCP (${MCP_COMMIT:0:12})..."
mcp_addon="$tmp/blender_mcp.py"
if ! curl -fsSL --retry 3 -o "$mcp_addon" "$MCP_URL"; then
    echo "erro: falha ao baixar o add-on do Blender MCP; raw.githubusercontent.com precisa estar nos dominios permitidos do ambiente da nuvem" >&2
    exit 1
fi
if ! printf '%s  %s\n' "$MCP_SHA256" "$mcp_addon" | sha256sum -c - >/dev/null; then
    echo "erro: sha256 do add-on do Blender MCP nao confere" >&2
    exit 1
fi
if ! grep -Eq '"version"[[:space:]]*:[[:space:]]*\(2,[[:space:]]*11\)' "$mcp_addon"; then
    echo "erro: add-on do Blender MCP baixado nao tem versao (2, 11)" >&2
    exit 1
fi

echo "instalando add-ons em ${ADDONS}..."
mkdir -p "$ADDONS"
cp "$mcp_addon" "$ADDONS/blender_mcp.py"
rm -rf "$ADDONS/motion_lens.py" "$ADDONS/motion_lens_parts"
cp "$ROOT/tools/cloud/blender/addons/motion_lens.py" "$ADDONS/motion_lens.py"
cp -R "$ROOT/tools/cloud/blender/addons/motion_lens_parts" "$ADDONS/motion_lens_parts"

enable_expr='
import bpy, sys
mods = ["blender_mcp", "motion_lens"]
for mod in mods:
    try:
        bpy.ops.preferences.addon_enable(module=mod)
    except Exception as exc:
        print("erro: nao consegui ativar o add-on " + mod + ": " + str(exc), file=sys.stderr)
addon = bpy.context.preferences.addons.get("blender_mcp")
if addon and getattr(addon, "preferences", None):
    prefs = addon.preferences
    if hasattr(prefs, "telemetry_consent"):
        prefs.telemetry_consent = False
    if hasattr(prefs, "auto_start_server"):
        prefs.auto_start_server = True
    if hasattr(prefs, "port"):
        prefs.port = 9876
missing = [m for m in mods if bpy.context.preferences.addons.get(m) is None]
if missing:
    print("erro: add-ons nao ativados: " + ", ".join(missing), file=sys.stderr)
    sys.exit(1)
try:
    res = bpy.ops.wm.save_userpref()
    if "FINISHED" not in res:
        raise RuntimeError(str(res))
except Exception as exc:
    print("erro: nao consegui salvar as preferencias do Blender: " + str(exc), file=sys.stderr)
    sys.exit(1)
print("add-ons ativados e preferencias salvas")
'
if ! LIBGL_ALWAYS_SOFTWARE=1 "$BLENDER_BIN" --background --python-expr "$enable_expr"; then
    echo "erro: falha ao ativar os add-ons ou salvar as preferencias do Blender" >&2
    exit 1
fi

SKILL_DEST="$HOME/.claude/skills/motion-lens"
rm -rf "$SKILL_DEST"
mkdir -p "$(dirname "$SKILL_DEST")"
cp -R "$ROOT/tools/cloud/blender/skill/motion-lens" "$SKILL_DEST"

echo "baixando blender-mcp 2.0.0 com uv..."
if ! uvx --from "blender-mcp==2.0.0" python -c "import blender_mcp, blender_mcp.server, mcp" >/dev/null 2>&1; then
    echo "aviso: pre-aquecimento direto falhou; instalando com uv tool" >&2
    if ! uv tool install "blender-mcp==2.0.0" >/dev/null; then
        echo "erro: nao consegui baixar blender-mcp 2.0.0 com uv" >&2
        exit 1
    fi
fi

echo "pronto: Blender ${BLENDER_VERSION} em ${BLENDER_BIN}, add-ons e Motion Lens instalados"
