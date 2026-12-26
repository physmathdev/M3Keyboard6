#!/bin/bash
# Build M3Keyboard6 and repack the .deb with layout/ resources and maintainer scripts.
# Theos normally copies layout/ with rsync, which is not installed on this
# machine, so the payload tree is merged into data.tar.lzma manually.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
export THEOS="${THEOS:-$HOME/TubeReplacerFix/theos}"
export GO_EASY_ON_ME=1
export PATH="$ROOT/bin:$PATH"

cd "$ROOT"
VERSION=$(awk '/^Version:/ { print $2 }' control)
DEB="packages/com.physmath.m3keyboard6_${VERSION}_iphoneos-arm.deb"

make clean >/dev/null 2>&1 || true
make package FINALPACKAGE=1

TMP=$(mktemp -d /tmp/opencode/m3keyboard6-repack.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
(
    cd "$TMP"
    ar p "$ROOT/$DEB" control.tar.gz > old_control.tar.gz
    ar p "$ROOT/$DEB" data.tar.lzma > old_data.tar.lzma
    mkdir ctrl
    tar -xzf old_control.tar.gz -C ctrl
    if [ -f "$ROOT/layout/DEBIAN/postinst" ]; then
        cp "$ROOT/layout/DEBIAN/postinst" ctrl/postinst
        chmod 0555 ctrl/postinst
    fi
    if [ -f "$ROOT/layout/DEBIAN/postrm" ]; then
        cp "$ROOT/layout/DEBIAN/postrm" ctrl/postrm
        chmod 0555 ctrl/postrm
    fi
    (cd ctrl && tar --numeric-owner --owner=0 --group=0 -czf ../control.tar.gz .)
    mkdir data
    lzma -dc old_data.tar.lzma | tar -xf - -C data
    cp -a "$ROOT/layout/Library" data/
    (cd data && tar --numeric-owner --owner=0 --group=0 -cf - . | lzma -c > ../data.tar.lzma)
    printf '2.0\n' > debian-binary
    rm -f "$ROOT/$DEB"
    ar rc "$ROOT/$DEB" debian-binary control.tar.gz data.tar.lzma
)

echo "built $ROOT/$DEB"
ar p "$DEB" data.tar.lzma | lzma -dc | tar -tvf - | sed -n '1,40p'
sha256sum "$DEB"
