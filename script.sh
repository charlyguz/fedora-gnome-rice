#!/usr/bin/env bash
set -euo pipefail

UI_FONT_FAMILY="Cantarell"
UI_FONT_SIZE="10"

MONO_FONT_FAMILY="CaskaydiaCove Nerd Font Mono"
MONO_FONT_SIZE="10"

ICON_THEME="Papirus"
PAPIRUS_FOLDER_COLOR="teal"

CURSOR_THEME="Bibata-Modern-Ice"
CURSOR_SIZE="24"

ENABLE_KITTY="1"
KITTY_OPACITY="0.90"
KITTY_FONT_FAMILY="CaskaydiaCove Nerd Font Mono"
KITTY_FONT_SIZE="11.0"
KITTY_PADDING="10"

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
WALL_DIR="${REPO_DIR}/wallpapers"
ICON_DIR="${HOME}/.local/share/icons"
FONT_DIR="${HOME}/.local/share/fonts"

ICON_THEME_EFFECTIVE="$ICON_THEME"
CURSOR_THEME_EFFECTIVE="$CURSOR_THEME"

die(){ printf 'ERROR: %s\n' "$*" >&2; exit 1; }
have(){ command -v "$1" >/dev/null 2>&1; }
try_dnf_install(){ sudo dnf -y install "$@" >/dev/null 2>&1 || true; }

require_env() {
  [[ "${EUID:-$(id -u)}" -ne 0 ]] || die "No ejecutes esto con sudo completo. Usa: ./script.sh"
  [[ -f /etc/os-release ]] || die "No encuentro /etc/os-release"
  . /etc/os-release
  [[ "${ID:-}" == "fedora" || "${ID_LIKE:-}" == *"fedora"* ]] || die "Esto está pensado para Fedora (ID=${ID:-})"
  have gsettings || die "No existe gsettings"
  gsettings list-schemas | grep -qx "org.gnome.desktop.interface" || die "No detecto schemas de GNOME"
  have dnf || die "No existe dnf"
  have sudo || die "No existe sudo"
  [[ -d "$WALL_DIR" ]] || die "No existe carpeta wallpapers: $WALL_DIR"
}

dnf_install() { sudo dnf -y install "$@"; }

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
  curl -fsSL "https://raw.githubusercontent.com/google/fonts/main/ofl/manrope/Manrope%5Bwght%5D.ttf" -o "$FONT_DIR/Manrope[wght].ttf"
  fc-cache -f "$FONT_DIR" >/dev/null 2>&1 || true
}

resolve_font_family() {
  local want="$1"
  if fc-list | grep -qiE "(^|,| )${want}(,|:|$)"; then printf '%s' "$want"; return 0; fi
  printf '%s' ""
}

resolve_mono_family() {
  local a
  a="$(resolve_font_family "CaskaydiaCove Nerd Font Mono")"; [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  a="$(resolve_font_family "CaskaydiaCove Nerd Font")"; [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  a="$(resolve_font_family "Cascadia Mono")"; [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  a="$(resolve_font_family "JetBrains Mono")"; [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  printf '%s' "Monospace"
}

resolve_ui_family() {
  local a
  a="$(resolve_font_family "$UI_FONT_FAMILY")"; [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  a="$(resolve_font_family "Cantarell")"; [[ -n "$a" ]] && { printf '%s' "$a"; return 0; }
  printf '%s' "Sans"
}

pick_random_wallpaper() {
  find "$WALL_DIR" -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \) | shuf -n 1
}

install_papirus() {
  if [[ "$ICON_THEME" == Papirus* ]]; then
    try_dnf_install papirus-icon-theme
    try_dnf_install papirus-icon-theme-dark
    try_dnf_install papirus-icon-theme-light
  fi
}

apply_papirus_folder_color() {
  [[ -n "${PAPIRUS_FOLDER_COLOR:-}" ]] || return 0
  [[ "$ICON_THEME_EFFECTIVE" == Papirus* ]] || return 0
  have git || return 0

  (
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    git clone --depth 1 https://github.com/PapirusDevelopmentTeam/papirus-folders "$tmp/papirus-folders" >/dev/null 2>&1
    cd "$tmp/papirus-folders"
    chmod +x ./papirus-folders
    ./papirus-folders -C "$PAPIRUS_FOLDER_COLOR" -t "$ICON_THEME_EFFECTIVE" >/dev/null 2>&1 || true
  )

  nautilus -q >/dev/null 2>&1 || true
}

install_bibata_cursor() {
  mkdir -p "$ICON_DIR"

  if [[ -d "$ICON_DIR/$CURSOR_THEME" || -d "/usr/share/icons/$CURSOR_THEME" ]]; then
    CURSOR_THEME_EFFECTIVE="$CURSOR_THEME"
    return 0
  fi

  if [[ -d "$ICON_DIR/${CURSOR_THEME}-Right" || -d "/usr/share/icons/${CURSOR_THEME}-Right" ]]; then
    CURSOR_THEME_EFFECTIVE="${CURSOR_THEME}-Right"
    return 0
  fi

  local base="https://github.com/ful1e5/Bibata_Cursor/releases/latest/download"
  local installed

  installed="$(
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    if curl -fL "$base/${CURSOR_THEME}.tar.xz" -o "$tmp/bibata.tar.xz"; then :; else
      curl -fL "$base/${CURSOR_THEME}-Right.tar.xz" -o "$tmp/bibata.tar.xz"
    fi

    topdir="$(tar -tJf "$tmp/bibata.tar.xz" | head -n 1 | cut -d/ -f1)"
    tar -xJf "$tmp/bibata.tar.xz" -C "$ICON_DIR"
    printf '%s' "$topdir"
  )"

  [[ -n "${installed:-}" ]] || die "No pude instalar Bibata"
  [[ -d "$ICON_DIR/$installed" || -d "/usr/share/icons/$installed" ]] || die "No quedó instalado Bibata: $installed"
  CURSOR_THEME_EFFECTIVE="$installed"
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
  gsettings set org.gnome.desktop.interface icon-theme "${ICON_THEME_EFFECTIVE}"
  gsettings set org.gnome.desktop.interface cursor-theme "${CURSOR_THEME_EFFECTIVE}"
  gsettings set org.gnome.desktop.interface cursor-size "${CURSOR_SIZE}"
  mkdir -p "$HOME/.icons/default"
  cat >"$HOME/.icons/default/index.theme" <<EOF
[Icon Theme]
Name=Default
Inherits=${CURSOR_THEME_EFFECTIVE}
EOF
}

install_kitty() {
  [[ "$ENABLE_KITTY" == "1" ]] || return 0
  dnf_install kitty
  mkdir -p "$HOME/.config/kitty"
  cat >"$HOME/.config/kitty/kitty.conf" <<EOF
background_opacity ${KITTY_OPACITY}
dynamic_background_opacity yes
confirm_os_window_close 0
enable_audio_bell no
font_family ${KITTY_FONT_FAMILY}
font_size ${KITTY_FONT_SIZE}
window_padding_width ${KITTY_PADDING}
cursor_shape beam
tab_bar_edge top
tab_bar_style powerline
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

  install_papirus

  ICON_THEME_EFFECTIVE="$ICON_THEME"
  install_bibata_cursor

  local img
  img="$(pick_random_wallpaper)"
  [[ -n "${img:-}" ]] || die "No encontré wallpapers en $WALL_DIR"

  apply_wallpaper_gnome "$img"
  apply_fonts_gnome
  apply_icons_cursor_gnome
  apply_papirus_folder_color
  install_kitty

  printf '%s\n' "Listo."
}

main "$@"
