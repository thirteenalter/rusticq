#!/bin/sh
# RusticQ safe menu action helper. No arbitrary commands or user-provided shell strings.
set -eu
case "${1:-}" in
  dock-browser)
    exec xdg-open 'https://www.google.com'
    ;;
  dock-files|file-home)
    if command -v folio >/dev/null 2>&1; then exec folio "$HOME"; fi
    exec xdg-open "$HOME"
    ;;
  app-editor)
    exec xdg-open "$HOME/.config/hypr/bindings.lua"
    ;;
  file-downloads|file-config|file-folder)
    case "$1" in
      file-downloads) target="$HOME/Downloads" ;;
      file-config) target="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)" ;;
      file-folder) [ "$#" -eq 2 ] || exit 2; target="$2" ;;
    esac
    if command -v folio >/dev/null 2>&1; then exec folio "$target"; fi
    exec xdg-open "$target"
    ;;
  shell-terminal|shell-monitor)
    if command -v xdg-terminal-exec >/dev/null 2>&1; then
      if [ "$1" = shell-terminal ]; then exec xdg-terminal-exec; fi
      if command -v btop >/dev/null 2>&1; then exec xdg-terminal-exec -e btop; fi
      if command -v htop >/dev/null 2>&1; then exec xdg-terminal-exec -e htop; fi
    fi
    term=""
    for candidate in ghostty kitty foot alacritty wezterm konsole xterm; do
      if command -v "$candidate" >/dev/null 2>&1; then term=$candidate; break; fi
    done
    [ -n "$term" ] || { echo "No supported terminal installed" >&2; exit 1; }
    if [ "$1" = shell-terminal ]; then exec "$term"; fi
    monitor=""
    if command -v btop >/dev/null 2>&1; then monitor=btop
    elif command -v htop >/dev/null 2>&1; then monitor=htop
    else echo "Install btop or htop" >&2; exit 1; fi
    case "$term" in
      ghostty|kitty|foot|alacritty|konsole|xterm) exec "$term" -e "$monitor" ;;
      wezterm) exec "$term" start -- "$monitor" ;;
    esac
    ;;
  *) echo "Unknown action" >&2; exit 2 ;;
esac
