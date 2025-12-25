#!/usr/bin/env bash
set -euo pipefail

UI_FONT_FAMILY="Cantarell"
UI_FONT_SIZE="10"
MONO_FONT_FAMILY="CaskaydiaCove Nerd Font Mono"
MONO_FONT_SIZE="10"
ICON_THEME="Tela-circle"
CURSOR_THEME="Bibata-Modern-Ice"
CURSOR_SIZE="24"

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
WALL_DIR="${REPO_DIR}/wallpapers"
ICON_DIR="${HOME}/.local/share/icons"
FONT_DIR="${HOME}/.local/share/fonts"

die(){ printf 'ERROR: %s\n' "$*" >&2; exit 1; }
have(){ command -v "$1" >/dev/null 2>&1; }

require_env() {
  [[ -f /etc/os-release ]] || die "No encuentro /etc/os-release"
  . /etc/os-release
  [[ "${ID:-}" == "fedora" || "${ID_LIKE:-}" == *"fedora"* ]] || die "Esto está pensado para Fedora (ID=${ID:-})"
  local d="${XDG_CURRENT_DESKTOP:-}"
  d="$(echo "$d" | tr '[:upper:]' '[:lower:]')"
  [[ "$d" == *"gnome"* ]] || die "Esto está pensado para GNOME (XDG_CURRENT_DESKTOP=${XDG_CURRENT_DESKTOP:-})"
  have gsettings || die "No existe gsettings"
  have dnf || die "No existe dnf"
  have sudo || die "No existe sudo"
  [[ -d "$WALL_DIR" ]] || die "No existe carpeta wallpapers: $WALL_DIR"
}

dnf_install() {
  sudo dnf -y install "$@"
}

pkg_for_ui() {
  case "$UI_FONT_FAMILY" in
    Inter) echo "rsms-inter-fonts" ;;
    "IBM Plex Sans") echo "ibm-plex-sans-fonts" ;;
    "Noto Sans") echo "google-noto-sans-fonts" ;;
    Cantarell) echo "abattis-cantarell-fonts" ;;
    Manrope) echo "" ;;
    *) echo "" ;;
  esac
}

pkg_for_mono() {
  case "$MONO_FONT_FAMILY" in
    "JetBrains Mono") echo "jetbrains-mono-fonts" ;;
    "CaskaydiaCove Nerd Font Mono"|"CaskaydiaCove Nerd Font") echo "cascadia-code-nf-fonts" ;;
    *) echo "" ;;
  esac
}

install_manrope_userlocal() {
  [[ "$UI_FONT_FAMILY" == "Manrope" ]] || return 0
  mkdir -p "$FONT_DIR"
  curl -fsSL "https://raw.githubusercontent.com/google/fonts/main/ofl/manrope/Manrope%5Bwght%5D.ttf" \
    -o "$FONT_DIR/Manrope[wght].ttf"
  fc-cache -f "$FONT_DIR" >/dev/null 2>&1 || true
}

resolve_font_family() {
  local want="$1"
  if fc-list | grep -qiE "(^|,| )${want}(,|:|$)"; then
    printf '%s' "$want"
    return 0
  fi
  printf '%s' ""
}

resolve_mono_family() {
  local a
  a="$(resolve_font_family "CaskaydiaCove Nerd Font Mono")"
  [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  a="$(resolve_font_family "CaskaydiaCove Nerd Font")"
  [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  a="$(resolve_font_family "Cascadia Mono")"
  [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  a="$(resolve_font_family "JetBrains Mono")"
  [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  printf '%s' "Monospace"
}

resolve_ui_family() {
  local a
  a="$(resolve_font_family "$UI_FONT_FAMILY")"
  [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  a="$(resolve_font_family "Cantarell")"
  [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  printf '%s' "Sans"
}

pick_random_wallpaper() {
  find "$WALL_DIR" -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \) | shuf -n 1
}

install_tela_circle() {
  mkdir -p "$ICON_DIR"
  local name variant
  case "$ICON_THEME" in
    Tela-circle-dracula) name="Tela-circle-dracula"; variant="dracula" ;;
    Tela-circle) name="Tela-circle"; variant="standard" ;;
    *) return 0 ;;
  esac
  [[ -d "$ICON_DIR/$name" || -d "/usr/share/icons/$name" ]] && return 0
  local tmp
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  git clone --depth 1 https://github.com/vinceliuice/Tela-circle-icon-theme "$tmp/tela"
  ( cd "$tmp/tela" && chmod +x ./install.sh && ./install.sh -d "$ICON_DIR" -n "$name" -c "$variant" )
  [[ -d "$ICON_DIR/$name" ]] || die "No se instaló $name"
}

install_bibata_cursor() {
  mkdir -p "$ICON_DIR"
  [[ -d "$ICON_DIR/$CURSOR_THEME" || -d "/usr/share/icons/$CURSOR_THEME" ]] && return 0
  local url
  url="$(
    curl -fsSL -H "Accept: application/vnd.github+json" -H "User-Agent: fedora-rice" \
      "https://api.github.com/repos/ful1e5/Bibata_Cursor/releases/latest" \
    | python3 - "$CURSOR_THEME" <<'PY'
import json, sys
theme = sys.argv[1]
d = json.load(sys.stdin)
assets = [a.get("browser_download_url","") for a in d.get("assets",[])]
prefs = [f"{theme}.tar.xz", f"{theme}-Right.tar.xz"]
for p in prefs:
  for u in assets:
    if u.endswith(p):
      print(u); raise SystemExit(0)
raise SystemExit(1)
PY
  )" || die "No pude ubicar release asset para $CURSOR_THEME"
  local tmp
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  curl -fL "$url" -o "$tmp/bibata.tar.xz"
  tar -xJf "$tmp/bibata.tar.xz" -C "$ICON_DIR"
  [[ -d "$ICON_DIR/$CURSOR_THEME" ]] || die "No se extrajo $CURSOR_THEME"
}

apply_wallpaper_gnome() {
  local img="$1"
  local uri="file://$(readlink -f "$img")"
  gsettings set org.gnome.desktop.background picture-uri "$uri"
  gsettings set org.gnome.desktop.background picture-uri-dark "$uri" 2>/dev/null || true
  gsettings set org.gnome.desktop.background picture-options "zoom"
  gsettings set org.gnome.desktop.screensaver picture-uri "$uri" 2>/dev/null || true
}

apply_fonts_gnome() {
  local ui_family mono_family
  ui_family="$(resolve_ui_family)"
  mono_family="$(resolve_mono_family)"
  gsettings set org.gnome.desktop.interface font-name "${ui_family} ${UI_FONT_SIZE}"
  gsettings set org.gnome.desktop.interface document-font-name "${ui_family} ${UI_FONT_SIZE}"
  gsettings set org.gnome.desktop.interface monospace-font-name "${mono_family} ${MONO_FONT_SIZE}"
}

apply_icons_cursor_gnome() {
  gsettings set org.gnome.desktop.interface icon-theme "${ICON_THEME}"
  gsettings set org.gnome.desktop.interface cursor-theme "${CURSOR_THEME}"
  gsettings set org.gnome.desktop.interface cursor-size "${CURSOR_SIZE}"
  mkdir -p "$HOME/.icons/default"
  cat >"$HOME/.icons/default/index.theme" <<EOF
[Icon Theme]
Name=Default
Inherits=${CURSOR_THEME}
EOF
}

main() {
  require_env

  dnf_install coreutils findutils util-linux tar xz curl git fontconfig python3

  local ui_pkg mono_pkg
  ui_pkg="$(pkg_for_ui)"
  mono_pkg="$(pkg_for_mono)"
  [[ -n "$ui_pkg" ]] && dnf_install "$ui_pkg"
  [[ -n "$mono_pkg" ]] && dnf_install "$mono_pkg"

  install_manrope_userlocal
  fc-cache -f >/dev/null 2>&1 || true

  install_tela_circle
  install_bibata_cursor

  local img
  img="$(pick_random_wallpaper)"
  [[ -n "${img:-}" ]] || die "No encontré wallpapers en $WALL_DIR"

  apply_wallpaper_gnome "$img"
  apply_fonts_gnome
  apply_icons_cursor_gnome

  printf '%s\n' "Listo."
}

main "$@"
