#!/bin/sh
# install.sh — instalador del CLI `sf` de Atlas SharingForge (plan "CLI
# instalable", Fase 1 / Ruta B).
#
#   curl -fsSL https://raw.githubusercontent.com/SebaGxT/sf-cli/main/install.sh | sh
#
# Qué hace: verifica Node >= 20, descarga el ÚLTIMO release (`sf-cli.tgz`,
# nombre fijo), comprueba el SHA256, extrae a ~/.local/share/atlas-sharingforge,
# crea el shim `sf` en ~/.local/bin y, si hace falta, agrega ese directorio al
# PATH de bash/zsh/fish. Los comandos del cliente NO necesitan dependencias
# (son HTTP puro); `sf serve` las pide con un mensaje claro si faltan.
#
# Variables (para pruebas/instalación personalizada):
#   SF_INSTALL_DIR  directorio de instalación (default ~/.local/share/atlas-sharingforge)
#   SF_BIN_DIR      dónde va el shim sf (default ~/.local/bin; con override NO se toca el PATH)
# Desinstalar:  sh install.sh --uninstall
set -eu

REPO="SebaGxT/sf-cli"
BASE="${SF_INSTALL_DIR:-$HOME/.local/share/atlas-sharingforge}"
BIN_DIR="${SF_BIN_DIR:-$HOME/.local/bin}"
MARCADOR="# atlas-sharingforge-cli: PATH"

# ── desinstalar ──────────────────────────────────────────────────────────────
if [ "${1:-}" = "--uninstall" ]; then
  rm -f "$BIN_DIR/sf"
  rm -rf "$BASE"
  echo "✓ CLI desinstalado ($BASE y $BIN_DIR/sf)."
  exit 0
fi

# ── node >= 20 ───────────────────────────────────────────────────────────────
if ! command -v node >/dev/null 2>&1; then
  echo "✗ Se necesita Node.js >= 20. Instalalo desde https://nodejs.org" >&2
  exit 1
fi
if ! node -e 'process.exit(parseInt(process.versions.node, 10) >= 20 ? 0 : 1)'; then
  echo "✗ Node.js >= 20 requerido (tenés $(node -v))." >&2
  exit 1
fi

# ── descargar el último release (nombre de asset FIJO) ──────────────────────
command -v curl >/dev/null 2>&1 || { echo "✗ hace falta curl" >&2; exit 1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# SF_URL permite apuntar a otra fuente (pruebas con un servidor local);
# por defecto, el último release de GitHub (nombre de asset FIJO).
URL="${SF_URL:-https://github.com/$REPO/releases/latest/download/sf-cli.tgz}"
echo "↓ $URL"
curl -fsSL "$URL" -o "$TMP/sf-cli.tgz"
if curl -fsSL "$URL.sha256" -o "$TMP/sf-cli.tgz.sha256" 2>/dev/null; then
  if command -v sha256sum >/dev/null 2>&1; then
    (cd "$TMP" && sha256sum -c sf-cli.tgz.sha256 >/dev/null)
  elif command -v shasum >/dev/null 2>&1; then
    (cd "$TMP" && shasum -a 256 -c sf-cli.tgz.sha256 >/dev/null)
  fi
  echo "✓ checksum verificado"
else
  echo "⚠ sin archivo de checksum — se instala sin verificar (red de confianza)" >&2
fi

# ── extraer + shim ───────────────────────────────────────────────────────────
rm -rf "$BASE"
mkdir -p "$BASE"
tar -xzf "$TMP/sf-cli.tgz" -C "$BASE"
[ -f "$BASE/package/bin/sf.mjs" ] || { echo "✗ el tarball no trae package/bin/sf.mjs" >&2; exit 1; }

mkdir -p "$BIN_DIR"
cat > "$BIN_DIR/sf" <<EOF
#!/bin/sh
# shim de atlas-sharingforge-cli — generado por install.sh
exec node "$BASE/package/bin/sf.mjs" "\$@"
EOF
chmod +x "$BIN_DIR/sf"

# ── PATH (solo con los directorios por defecto) ──────────────────────────────
if [ -z "${SF_BIN_DIR:-}" ]; then
  case ":$PATH:" in
    *":$BIN_DIR:"*) : ;;
    *)
      for rc in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.profile"; do
        if [ -f "$rc" ] || [ "$rc" = "$HOME/.bashrc" ]; then
          if ! grep -qs "$MARCADOR" "$rc" 2>/dev/null; then
            printf '\n%s\nexport PATH="%s:$PATH"\n' "$MARCADOR" "$BIN_DIR" >> "$rc"
            echo "· PATH: agregado $BIN_DIR a $rc (abrí una terminal nueva o hacé source)"
          fi
        fi
      done
      ;;
  esac
fi

# ── verificar ────────────────────────────────────────────────────────────────
"$BIN_DIR/sf" --version
echo "✓ instalado. Probá: sf help"
