#!/bin/sh
# Runs INSIDE a throw-away ubuntu:24.04 container (see `make deb-arm64`).
# Cross-compiles the whole Linux install for arm64 and packs it as a .deb in /out.
# The binaries are checked to be AArch64 ELF files; they are not executed (the build
# machine cannot run arm64 code), so this package is BUILT, NOT RUN.
set -eu
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null
apt-get install -y -qq --no-install-recommends make gcc-aarch64-linux-gnu libc6-dev-arm64-cross binutils-aarch64-linux-gnu dpkg-dev fakeroot file libglib2.0-bin >/dev/null 2>&1
cp -r /repo /tmp/w
cd /tmp/w/os/linux
make -s clean
if ! make -s deb CC=aarch64-linux-gnu-gcc DEB_ARCH=arm64 >/tmp/build.log 2>&1; then
    tail -20 /tmp/build.log
    exit 1
fi
deb=build/emt_0.1.0_arm64.deb
dpkg-deb --info "$deb" | grep -E 'Package|Version|Architecture|Depends'
for f in usr/bin/emt usr/lib/libemt_preload.so; do
    desc=$(file -b "build/deb-root/$f")
    echo "$f: $desc" | cut -c1-110
    case $desc in
        *"ARM aarch64"*) ;;
        *) echo "FAIL: $f is not an AArch64 binary"; exit 1 ;;
    esac
done
# the highest glibc symbol version the binaries need, to check the Depends line against
need=$(aarch64-linux-gnu-objdump -T build/deb-root/usr/bin/emt build/deb-root/usr/lib/libemt_preload.so | grep -o 'GLIBC_[0-9.]*' | sort -uV | tail -1)
echo "highest glibc symbol version needed: $need"
cp "$deb" /out/
chown "$OWNER" "/out/emt_0.1.0_arm64.deb"
echo "arm64 .deb built (not run): emt_0.1.0_arm64.deb, $(stat -c %s "$deb") bytes, $(dpkg-deb -c "$deb" | grep -vc '/$') files"
