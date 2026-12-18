#!/bin/sh
# Local-only Wayland screen capture, no network action.
set -eu
mode=${1:-}
pictures="${XDG_PICTURES_DIR:-}"
if [ -z "$pictures" ] && command -v xdg-user-dir >/dev/null 2>&1; then
  pictures=$(xdg-user-dir PICTURES) || pictures=""
fi
folder="${RUSTICQ_SCREENSHOT_DIR:-${OMASNAP_SCREENSHOT_DIR:-${pictures:-${HOME:?}/Pictures}/Screenshots}}"
case "$mode" in
  full|region)
    if [ "${RUSTICQ_CAPTURE_BACKEND:-omasnap}" != grim ] && command -v omasnap >/dev/null 2>&1; then
      export OMASNAP_SCREENSHOT_DIR="$folder"
      if [ "$mode" = full ]; then exec omasnap fullscreen; fi
      exec omasnap region
    fi
    command -v grim >/dev/null 2>&1 || { printf '%s\n' 'RusticQ: grim is required' >&2; exit 127; }
    if [ "$mode" = region ]; then
      command -v slurp >/dev/null 2>&1 || { printf '%s\n' 'RusticQ: slurp is required' >&2; exit 127; }
      geometry=$(slurp) || exit 1
      [ -n "$geometry" ] || exit 1
    fi
    mkdir -p "$folder"
    output="$folder/rustiq-$(date +%Y%m%d-%H%M%S).png"
    if [ "$mode" = region ]; then grim -g "$geometry" "$output"; else grim "$output"; fi
    printf '%s\n' "Saved $output"
    ;;
  folder)
    mkdir -p "$folder"
    exec sh "$(dirname -- "$0")/rustiq-menu-action.sh" file-folder "$folder"
    ;;
  *) printf '%s\n' 'Usage: rustiq-capture.sh full|region|folder' >&2; exit 2 ;;
esac
