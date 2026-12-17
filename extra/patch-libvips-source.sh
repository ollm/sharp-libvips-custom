#!/usr/bin/env bash
set -euo pipefail

SOURCE_DIR="${1:-$PWD}"
cd "$SOURCE_DIR"

if grep -q 'sharp-custom: isolate GLib symbols' cplusplus/meson.build; then
  exit 0
fi

grep -Fq "    'VImage.cpp'," cplusplus/meson.build
grep -Fq '#include <vips/vips.h>' cplusplus/include/vips/VImage8.h
grep -Fq "    'VImage8.h'," cplusplus/include/vips/meson.build
grep -Fq 'g_object_ref(vobject)' cplusplus/include/vips/VImage8.h
grep -Fq 'g_object_ref(a.vobject)' cplusplus/include/vips/VImage8.h
grep -Fq 'g_object_unref(vobject)' cplusplus/include/vips/VImage8.h
grep -Fq 'g_value_unset(&value)' cplusplus/include/vips/VImage8.h

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cp "$SCRIPT_DIR/glib_wrapper.c" cplusplus/
cp "$SCRIPT_DIR/glib_wrapper.h" cplusplus/
cp "$SCRIPT_DIR/glib_wrapper.h" cplusplus/include/vips/

sed -i.bak "s|'VImage.cpp',|    # sharp-custom: isolate GLib symbols\\n    'glib_wrapper.c',\\n    'VImage.cpp',|" cplusplus/meson.build
sed -i.bak 's|#include <vips/vips.h>|#include <vips/vips.h>\n#include "glib_wrapper.h"|' cplusplus/include/vips/VImage8.h
sed -i.bak \
  -e 's/g_object_ref(vobject)/vips_g_object_ref(vobject)/g' \
  -e 's/g_object_ref(a.vobject)/vips_g_object_ref(a.vobject)/g' \
  -e 's/g_object_unref(vobject)/vips_g_object_unref(vobject)/g' \
  -e 's/g_value_unset(&value)/vips_g_value_unset(\&value)/g' \
  cplusplus/include/vips/VImage8.h
sed -i.bak "s|'VImage8.h',|'VImage8.h',\\n    'glib_wrapper.h',|" cplusplus/include/vips/meson.build

rm -f cplusplus/meson.build.bak cplusplus/include/vips/VImage8.h.bak \
  cplusplus/include/vips/meson.build.bak

grep -q "'glib_wrapper.c'," cplusplus/meson.build
grep -q "'glib_wrapper.h'," cplusplus/include/vips/meson.build
grep -q 'vips_g_object_ref(vobject)' cplusplus/include/vips/VImage8.h
grep -q 'vips_g_object_unref(vobject)' cplusplus/include/vips/VImage8.h
grep -q 'vips_g_value_unset(&value)' cplusplus/include/vips/VImage8.h
