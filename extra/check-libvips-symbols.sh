#!/usr/bin/env bash
set -euo pipefail

LIBRARY="$1"
WRAPPER_HEADER="$2"
PLATFORM="${3:?Usage: check-libvips-symbols.sh LIBRARY WRAPPER_HEADER PLATFORM [ALLOW_MISSING_WRAPPERS]}"
ALLOW_MISSING_WRAPPERS="${4:-}"
SYMBOLS="$(readelf --dyn-syms --wide "$LIBRARY")"

case "$PLATFORM" in
  linux-*|linuxmusl-*) ;;
  *)
    echo "Unsupported platform for GLib ABI check: $PLATFORM" >&2
    exit 2
    ;;
esac

if [ -n "$ALLOW_MISSING_WRAPPERS" ] && { [ "$PLATFORM" != "linux-ppc64le" ] || [ "$ALLOW_MISSING_WRAPPERS" != "all" ]; }; then
  echo "Temporary GLib wrapper exception is restricted to all wrappers on linux-ppc64le" >&2
  exit 2
fi

if printf '%s\n' "$SYMBOLS" | awk '$5 == "GLOBAL" && $6 == "DEFAULT" && $8 ~ /^g_[[:alnum:]_]+$/ { found = 1 } END { exit !found }'; then
  echo "Unexpected public GLib/GObject symbol in $LIBRARY" >&2
  exit 1
fi

while IFS= read -r wrapper; do
  [ -z "$wrapper" ] && continue
  if ! printf '%s\n' "$SYMBOLS" | awk -v symbol="$wrapper" '$5 == "GLOBAL" && $6 == "DEFAULT" && $7 != "UND" && $8 == symbol { found = 1 } END { exit !found }'; then
    if [ "$PLATFORM" = "linux-ppc64le" ] && [ "$ALLOW_MISSING_WRAPPERS" = "all" ]; then
      echo "WARNING: TEMPORARY: ignoring missing $wrapper on linux-ppc64le; Sharp may fail at runtime on this unused platform" >&2
    else
      echo "Missing exported GLib wrapper $wrapper in $LIBRARY" >&2
      exit 1
    fi
  fi
done < <(grep -oE 'vips_g_[[:alnum:]_]+' "$WRAPPER_HEADER" | sort -u)

if readelf -d "$LIBRARY" | grep -Eq 'Shared library: \[lib(glib-2\.0|gobject-2\.0|gmodule-2\.0|gio-2\.0|gthread-2\.0)\.so'; then
  echo "$LIBRARY still has a dynamic GLib/GObject dependency" >&2
  exit 1
fi
