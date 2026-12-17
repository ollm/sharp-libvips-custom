#!/usr/bin/env bash
set -e

PLATFORM=$1

# Include shared patch-common.sh for shared patching logic
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/patch-common.sh"

# Platform-specific patching
case ${PLATFORM} in
  win32*)
    # Windows
    BUILD_FILE="build/win.sh"
    HASH="e6a5035"

    # Exit early if already patched
    grep -q 'ollm/build-win64-mxe-custom' "$BUILD_FILE" && exit 0

    # Switch from 'libvips/build-win64-mxe' to 'ollm/build-win64-mxe-custom'
    sed -i.bak 's|libvips/build-win64-mxe|ollm/build-win64-mxe-custom|' "$BUILD_FILE"
    sed -i.bak "s|\${VERSION_VIPS}|${HASH}|g" "$BUILD_FILE"
    sed -i.bak "s|\${VERSION_VIPS_SHORT}|${HASH}|g" "$BUILD_FILE"

    # Temporarily, v${VERSION_VIPS} to v${VERSION_VIPS}-4
    # sed -i.bak 's|v${VERSION_VIPS}|v${VERSION_VIPS}-4|g' "$BUILD_FILE"

    # Change hash to version
    sed -i.bak "s|v${HASH}|v\${VERSION_VIPS}|" "$BUILD_FILE"

    rm -f "${BUILD_FILE}.bak"

    # Validate
    grep -q 'ollm/build-win64-mxe-custom' "$BUILD_FILE" || exit 1
    ;;
  dev-wasm32)
    BUILD_FILE="build/wasm.sh"
    # TEMPORARY - START: Remove when upstream provides a wasm-vips tag for libvips 8.18.8.
    WASM_VIPS_REF="4c22ba3f0772725e24644a5c66f013b719f7db70"

    if grep -Fq 'VERSION_WASM_VIPS="${1:-master}"' "$BUILD_FILE"; then
      sed -i.bak "s|VERSION_WASM_VIPS=\"\${1:-master}\"|VERSION_WASM_VIPS=\"\${1:-${WASM_VIPS_REF}}\"|" "$BUILD_FILE"
      rm -f "${BUILD_FILE}.bak"
    elif grep -Fq 'VERSION_WASM_VIPS="${WASM_VIPS_REF:-${1:-master}}"' "$BUILD_FILE"; then
      sed -i.bak "s|VERSION_WASM_VIPS=\"\${WASM_VIPS_REF:-\${1:-master}}\"|VERSION_WASM_VIPS=\"\${1:-${WASM_VIPS_REF}}\"|" "$BUILD_FILE"
      rm -f "${BUILD_FILE}.bak"
    fi
    grep -Fq "VERSION_WASM_VIPS=\"\${1:-${WASM_VIPS_REF}}\"" "$BUILD_FILE" || {
      echo "Expected wasm-vips version setting not found in $BUILD_FILE" >&2
      exit 1
    }

    if grep -Fq 'git clone -b ${VERSION_WASM_VIPS} --depth 1 https://github.com/kleisauke/wasm-vips.git "${DIR}"' "$BUILD_FILE"; then
      sed -i.bak 's|git clone -b ${VERSION_WASM_VIPS} --depth 1 https://github.com/kleisauke/wasm-vips.git "${DIR}"|# TEMPORARY - START\n# sharp-custom: fetch pinned wasm-vips ref\n  git init "${DIR}"\n  git -C "${DIR}" remote add origin https://github.com/kleisauke/wasm-vips.git\n  git -C "${DIR}" fetch --depth 1 origin "${VERSION_WASM_VIPS}"\n  git -C "${DIR}" checkout --detach FETCH_HEAD\n# TEMPORARY - END|' "$BUILD_FILE"
      rm -f "${BUILD_FILE}.bak"
    fi
    grep -Fq '# sharp-custom: fetch pinned wasm-vips ref' "$BUILD_FILE" || {
      echo "Expected wasm-vips clone command not found in $BUILD_FILE" >&2
      exit 1
    }
    # TEMPORARY - END

    # Exit early if already patched
    grep -q 'patch-wasm-vips.sh' "$BUILD_FILE" && exit 0

    # Enable JXL
    sed -i.bak 's/ --disable-jxl//' "$BUILD_FILE"

    # Patch downloaded wasm-vips
    sed -i.bak '/# Check libvips versions match/i\
bash ../custom/patch-wasm-vips.sh "$DIR"
' "$BUILD_FILE"

    rm -f "${BUILD_FILE}.bak"

    # Validate
    grep -q 'bash ../custom/patch-wasm-vips.sh "$DIR"' "$BUILD_FILE" || exit 1
    ! grep -q -- '--disable-jxl' "$BUILD_FILE" || exit 1
    grep -q -- '--enable-libvips-cpp' "$BUILD_FILE" || exit 1
    ;;
  *)
    # Linux and macOS
    BUILD_FILE="build/posix.sh"

    if [[ ${PLATFORM} == linux-* || ${PLATFORM} == linuxmusl-* ]] && ! grep -q 'sharp-custom: isolate GLib symbols' "$BUILD_FILE"; then
      grep -Fq 'cd ${DEPS}/vips' "$BUILD_FILE" || {
        echo "Expected libvips source directory command not found in $BUILD_FILE" >&2
        exit 1
      }
      grep -Fq 'printf "{local:g_param_spec_types;};" > vips.map' "$BUILD_FILE" || {
        echo "Expected libvips symbol-map command not found in $BUILD_FILE" >&2
        exit 1
      }
      sed -i.bak 's|printf "{local:g_param_spec_types;};" > vips.map|printf "{global: vips_*; _Z*; local: *;};" > vips.map|' "$BUILD_FILE"
      awk '
      /cd \$\{DEPS\}\/vips/ {
        print
        print "bash ${PACKAGE}/custom/extra/patch-libvips-source.sh ${DEPS}/vips"
        print "# sharp-custom: isolate GLib symbols"
        next
      }
      { print }
      ' "$BUILD_FILE" > /tmp/posix.sh.tmp && mv /tmp/posix.sh.tmp "$BUILD_FILE"
      rm -f "${BUILD_FILE}.bak"
      grep -Fq 'printf "{global: vips_*; _Z*; local: *;};" > vips.map' "$BUILD_FILE" || exit 1
      grep -q 'sharp-custom: isolate GLib symbols' "$BUILD_FILE" || exit 1
    fi

    if [[ ${PLATFORM} == linux-* || ${PLATFORM} == linuxmusl-* ]] && ! grep -q 'sharp-custom: retain GLib wrappers' "$BUILD_FILE"; then
      grep -Fq '${LINUX:+-Dcpp_link_args="$LDFLAGS -Wl,-Bsymbolic-functions -Wl,--version-script=$DEPS/vips/vips.map $EXCLUDE_LIBS"}' "$BUILD_FILE" || {
        echo "Expected libvips C++ linker arguments not found in $BUILD_FILE" >&2
        exit 1
      }
      sed -i.bak 's|\$EXCLUDE_LIBS"}|$EXCLUDE_LIBS -Wl,-u,vips_g_free -Wl,-u,vips_g_malloc -Wl,-u,vips_g_object_ref -Wl,-u,vips_g_object_unref -Wl,-u,vips_g_value_unset -Wl,-u,vips_g_signal_connect_data -Wl,-u,vips_g_log_set_handler -Wl,-u,vips_g_utf8_validate"}|' "$BUILD_FILE"
      sed -i.bak '/cpp_link_args=/i\
  # sharp-custom: retain GLib wrappers when --gc-sections is enabled
' "$BUILD_FILE"
      rm -f "${BUILD_FILE}.bak"
      grep -q 'sharp-custom: retain GLib wrappers' "$BUILD_FILE" || exit 1
      grep -Fq -- '-Wl,-u,vips_g_free' "$BUILD_FILE" || exit 1
      grep -Fq -- '-Wl,-u,vips_g_utf8_validate' "$BUILD_FILE" || exit 1
    fi

    if [[ ${PLATFORM} == linux-* || ${PLATFORM} == linuxmusl-* ]] && ! grep -q 'sharp-custom: verify isolated GLib ABI' "$BUILD_FILE"; then
      grep -q 'meson install -C _build --tag runtime,devel' "$BUILD_FILE" || {
        echo "Expected libvips install command not found in $BUILD_FILE" >&2
        exit 1
      }
      awk '
      /meson install -C _build --tag runtime,devel/ {
        print
        print "bash ${PACKAGE}/custom/extra/check-libvips-symbols.sh ${TARGET}/lib/${VIPS_CPP_DEP} ${PACKAGE}/custom/extra/glib_wrapper.h"
        print "# sharp-custom: verify isolated GLib ABI"
        next
      }
      { print }
      ' "$BUILD_FILE" > /tmp/posix.sh.tmp && mv /tmp/posix.sh.tmp "$BUILD_FILE"
      grep -q 'sharp-custom: verify isolated GLib ABI' "$BUILD_FILE" || exit 1
    fi

    # Exit early if already patched
    grep -q 'jpeg-xl=disabled' "$BUILD_FILE" || exit 0

    # Remplace curl retry flags
    sed -i.bak 's/--retry 3 --retry-max-time 30/--fail --show-error --retry 3 --retry-delay 2 --retry-max-time 60/g' "$BUILD_FILE"

    # Enable JXL
    sed -i.bak 's/-Djpeg-xl=disabled/-Djpeg-xl=$([ -z "${WITHOUT_HIGHWAY}" ] \&\& echo enabled || echo disabled)/' "$BUILD_FILE"

    # Enable openjpeg (JP2)
    sed -i.bak 's/-Dopenjpeg=disabled/-Dopenjpeg=enabled/' "$BUILD_FILE"

    # Enable libde265 HEVC decoder
    #sed -i.bak 's/-DWITH_LIBDE265=0/-DWITH_LIBDE265=1/' "$BUILD_FILE"

    # Enable DAV1D AV1 decoder
    sed -i.bak 's/-DWITH_X265=0/-DWITH_X265=0 -DWITH_DAV1D=1/' "$BUILD_FILE"

    # Enable high bit depth (Technically no longer necessary since https://github.com/lovell/sharp-libvips/pull/367)
    sed -i.bak 's/-DCONFIG_AV1_HIGHBITDEPTH=0/-DCONFIG_AV1_HIGHBITDEPTH=1/' "$BUILD_FILE"

    # Inject dav1d + libde265 build steps before heif build
    awk '
    /mkdir \$\{DEPS\}\/heif/ {
      print "bash ${PACKAGE}/custom/build-extra-deps.sh pre-heif"
    }
    { print }
    ' "$BUILD_FILE" > /tmp/posix.sh.tmp && mv /tmp/posix.sh.tmp "$BUILD_FILE"

    # Inject brotli + openjpeg + libjxl build steps before vips build
    awk '
    /mkdir \$\{DEPS\}\/vips/ {
      print "bash ${PACKAGE}/custom/build-extra-deps.sh pre-vips"
    }
    { print }
    ' "$BUILD_FILE" > /tmp/posix.sh.tmp && mv /tmp/posix.sh.tmp "$BUILD_FILE"

    chmod +x "$BUILD_FILE"
    rm -f "${BUILD_FILE}.bak"

    # Validate
    grep -q 'jpeg-xl=\$(' "$BUILD_FILE" || exit 1
    grep -q 'openjpeg=enabled' "$BUILD_FILE" || exit 1
    ;;
esac