#!/bin/bash
#
# Build the ntfs-3g engine from the official Tuxera sources.
#
# The result is staged (not installed) in <workdir>/stage/opt/ntfsdriver.
# scripts/install.sh then copies it into the root-owned /opt/ntfsdriver.
#
# * The source tarball is verified against a pinned SHA-256.
# * libntfs-3g is linked statically, so the engine depends only on system
#   libraries and on libfuse from macFUSE.
# * libfuse is referenced from /opt/ntfsdriver/lib (a root-owned copy) rather
#   than /usr/local/lib, which may be writable by the user on some systems.
#
# Usage: scripts/build-ntfs3g.sh <workdir>

set -euo pipefail

readonly NTFS3G_VERSION="2026.9.28"
readonly NTFS3G_SHA256="8a75293f07bf40df5701d296de32a4cb0e46d6ae135abb4f41b438df9868a390"
readonly NTFS3G_URL="https://github.com/tuxera/ntfs-3g/archive/refs/tags/${NTFS3G_VERSION}.tar.gz"
readonly PREFIX="/opt/ntfsdriver"
readonly SYSTEM_LIBFUSE="/usr/local/lib/libfuse.2.dylib"
PATCHES="$(cd "$(dirname "$0")/.." && pwd)/patches"
readonly PATCHES

WORKDIR=${1:?usage: build-ntfs3g.sh <workdir>}
mkdir -p "$WORKDIR"
WORKDIR=$(cd "$WORKDIR" && pwd)
STAGE="$WORKDIR/stage"
SRC="$WORKDIR/ntfs-3g-${NTFS3G_VERSION}"

step() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

[[ -f $SYSTEM_LIBFUSE ]] || fail "macFUSE is not installed (missing $SYSTEM_LIBFUSE)"
for tool in autoconf automake glibtoolize pkg-config; do
  command -v "$tool" >/dev/null || fail "missing build tool: $tool (brew install autoconf automake libtool pkgconf)"
done

step "Downloading ntfs-3g ${NTFS3G_VERSION}"
TARBALL="$WORKDIR/ntfs-3g-${NTFS3G_VERSION}.tar.gz"
if [[ ! -f $TARBALL ]]; then
  curl -fsSL --proto '=https' --tlsv1.2 -o "$TARBALL.part" "$NTFS3G_URL"
  mv "$TARBALL.part" "$TARBALL"
fi

step "Verifying SHA-256"
echo "${NTFS3G_SHA256}  ${TARBALL}" | shasum -a 256 -c - >/dev/null \
  || { rm -f "$TARBALL"; fail "checksum mismatch — refusing to build"; }

rm -rf "$SRC" "$STAGE"
tar -xzf "$TARBALL" -C "$WORKDIR"
cd "$SRC"

step "Applying macOS patches"
for patch_file in "$PATCHES"/*.patch; do
  [[ -f $patch_file ]] || continue
  patch -p1 -s -N <"$patch_file" || fail "could not apply $(basename "$patch_file")"
  echo "    $(basename "$patch_file")"
done

step "Configuring"
export LIBTOOLIZE=glibtoolize
./autogen.sh >/dev/null 2>&1 || fail "autogen.sh failed"
# Upstream installs mount helpers into a hard-coded /sbin, which is read-only
# on macOS. Install them under the prefix instead.
sed -i '' 's|$(DESTDIR)/sbin/|$(DESTDIR)$(sbindir)/|g' ntfsprogs/Makefile.in src/Makefile.in

export PKG_CONFIG_PATH="/usr/local/lib/pkgconfig"
./configure \
  --prefix="$PREFIX" \
  --exec-prefix="$PREFIX" \
  --mandir="$PREFIX/share/man" \
  --with-fuse=external \
  --disable-shared \
  --enable-static \
  --disable-library \
  --disable-ldconfig \
  --disable-crypto \
  --disable-dependency-tracking \
  --quiet >/dev/null || fail "configure failed (see $SRC/config.log)"

step "Compiling"
make -j"$(sysctl -n hw.ncpu)" >/dev/null 2>"$WORKDIR/build.log" || { tail -30 "$WORKDIR/build.log"; fail "build failed"; }

step "Staging"
make install DESTDIR="$STAGE" >/dev/null 2>>"$WORKDIR/build.log" || { tail -30 "$WORKDIR/build.log"; fail "staging failed"; }

# Point the engine at the root-owned copy of libfuse and re-sign it.
mkdir -p "$STAGE$PREFIX/lib"
for bin in "$STAGE$PREFIX/bin/ntfs-3g" "$STAGE$PREFIX/bin/lowntfs-3g"; do
  [[ -f $bin ]] || continue
  if otool -L "$bin" | grep -q "$SYSTEM_LIBFUSE"; then
    install_name_tool -change "$SYSTEM_LIBFUSE" "$PREFIX/lib/libfuse.2.dylib" "$bin"
  fi
  codesign --force --sign - "$bin" >/dev/null 2>&1
done

# Sanity check: the engine must not depend on anything under /opt/homebrew
# or /usr/local, both of which can be user-writable.
for bin in "$STAGE$PREFIX"/bin/* "$STAGE$PREFIX"/sbin/*; do
  [[ -f $bin && ! -L $bin ]] || continue
  if otool -L "$bin" 2>/dev/null | tail -n +2 | grep -Eq '/opt/homebrew|/usr/local'; then
    otool -L "$bin"
    fail "$(basename "$bin") links against a user-writable location"
  fi
done

step "ntfs-3g ${NTFS3G_VERSION} staged in $STAGE$PREFIX"
