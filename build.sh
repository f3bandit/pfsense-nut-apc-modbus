#!/bin/sh
# Cross-builds the NUT apc_modbus driver with ModBus-over-USB support
# for pfSense 2.9.x (FreeBSD, amd64) from a Linux host.
#
# Host requirements (Debian/Ubuntu package names):
#   clang lld llvm autoconf automake libtool pkg-config git curl xz-utils make patch
#
# Output: out/apc_modbus  (+ out/pfsense-nut-apc-modbus.tar.gz)
#
# Optional environment overrides:
#   FREEBSD_BASE_TXZ   path to an already-downloaded FreeBSD base.txz
#   JOBS               parallel make jobs (default: nproc)

set -eu

FREEBSD_REL="15.0-RELEASE"
FREEBSD_TRIPLE="x86_64-unknown-freebsd15.0"
NUT_TAG="v2.8.5"
NUT_COMMIT="0e051f9f6853e9ae0087b388b70840c9651a5eed"
LIBMODBUS_BRANCH="rtu_usb"
LIBMODBUS_COMMIT="e70f8c4a2ea91b30eafa0c8c68b99e2a69e5a1e8"

TOP="$(cd "$(dirname "$0")" && pwd)"
WORK="$TOP/build"
OUT="$TOP/out"
SYSROOT="$WORK/sysroot"
STAGE="$WORK/stage/usr/local"
TOOLS="$WORK/tools"
PCDIR="$WORK/pc"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"

mkdir -p "$WORK" "$OUT" "$SYSROOT" "$TOOLS" "$PCDIR"

# --- FreeBSD sysroot (headers + base libraries) -----------------------------
if [ ! -f "$SYSROOT/usr/include/libusb.h" ]; then
    BASE="${FREEBSD_BASE_TXZ:-$WORK/base.txz}"
    if [ ! -f "$BASE" ]; then
        echo ">> downloading FreeBSD $FREEBSD_REL base.txz"
        curl -fL -o "$BASE" "https://download.freebsd.org/releases/amd64/$FREEBSD_REL/base.txz"
    fi
    echo ">> extracting sysroot"
    tar -xf "$BASE" -C "$SYSROOT" ./usr/include ./usr/lib ./lib 2>/dev/null || true
fi

# --- host shims so autoconf targets FreeBSD, not the Linux build host -------
cat > "$TOOLS/uname" <<'EOF'
#!/bin/sh
case "$1" in
  -s) echo FreeBSD ;;
  -r) echo 15.0-RELEASE ;;
  -m|-p) echo amd64 ;;
  *) /usr/bin/uname "$@" ;;
esac
EOF
cat > "$TOOLS/pkg-config" <<EOF
#!/bin/sh
PKG_CONFIG_LIBDIR="$PCDIR" PKG_CONFIG_PATH= exec /usr/bin/pkg-config "\$@"
EOF
chmod +x "$TOOLS/uname" "$TOOLS/pkg-config"

cat > "$PCDIR/libusb-1.0.pc" <<EOF
Name: libusb-1.0
Description: FreeBSD base libusb
Version: 1.0.26
Libs: -lusb
Cflags:
EOF
cat > "$PCDIR/libmodbus.pc" <<EOF
Name: libmodbus
Description: NUT libmodbus fork with RTU-over-USB
Version: 3.1.11
Libs: $STAGE/lib/libmodbus.a -lusb
Cflags: -I$STAGE/include/modbus
EOF

export PATH="$TOOLS:$PATH"
T="--target=$FREEBSD_TRIPLE --sysroot=$SYSROOT"
export CC="clang $T"
export CXX="clang++ $T -stdlib=libc++"
export LDFLAGS="-fuse-ld=lld"
export CPPFLAGS="-I$SYSROOT/usr/include"
HOSTARGS="--host=$FREEBSD_TRIPLE --build=$(/usr/bin/uname -m)-pc-linux-gnu"

# --- libmodbus (NUT fork, rtu_usb branch), static --------------------------
if [ ! -f "$STAGE/lib/libmodbus.a" ]; then
    echo ">> building libmodbus ($LIBMODBUS_BRANCH @ $LIBMODBUS_COMMIT)"
    rm -rf "$WORK/libmodbus"
    git clone -q -b "$LIBMODBUS_BRANCH" https://github.com/networkupstools/libmodbus.git "$WORK/libmodbus"
    git -C "$WORK/libmodbus" checkout -q "$LIBMODBUS_COMMIT"
    (
        cd "$WORK/libmodbus"
        autoreconf -fi >/dev/null 2>&1
        # libusb is found via the -lusb fallback; hide pkg-config for this step
        PKG_CONFIG_LIBDIR=/nonexistent ./configure $HOSTARGS --prefix=/usr/local \
            --enable-static --disable-shared --disable-tests --with-libusb \
            CFLAGS="-O2 -fPIC" > "$WORK/libmodbus-configure.log"
        grep -q 'RTU USB:.*yes' "$WORK/libmodbus-configure.log" \
            || { echo "libmodbus configure did not enable RTU USB support"; exit 1; }
        make -j"$JOBS" >/dev/null
        make install DESTDIR="$WORK/stage" >/dev/null
    )
fi

# --- NUT apc_modbus driver ---------------------------------------------------
echo ">> building NUT $NUT_TAG apc_modbus"
rm -rf "$WORK/nut"
git clone -q --depth 1 -b "$NUT_TAG" https://github.com/networkupstools/nut.git "$WORK/nut"
[ "$(git -C "$WORK/nut" rev-parse HEAD)" = "$NUT_COMMIT" ] || { echo "unexpected NUT commit"; exit 1; }
(
    cd "$WORK/nut"
    patch -s -p0 < "$TOP/patches/patch-drivers_main.h"
    ./autogen.sh >/dev/null 2>&1
    ./configure $HOSTARGS --prefix=/usr/local \
        --sysconfdir=/usr/local/etc/nut --localstatedir=/var/db/nut \
        --datadir=/usr/local/etc/nut --with-drvpath=/usr/local/libexec/nut \
        --with-statepath=/var/db/nut --with-altpidpath=/var/db/nut --with-pidpath=/var/db/nut \
        --with-user=nut --with-group=nut \
        --with-drivers=apc_modbus --with-usb=libusb-1.0 --with-modbus \
        --without-snmp --without-neon --without-powerman --without-ipmi --without-cgi \
        --without-ssl --without-wrap --without-avahi --without-nut-scanner --without-docs \
        --without-dev --without-python --without-python2 --without-python3 --without-libltdl \
        > "$WORK/nut-configure.log" 2>&1
    grep -q 'Modbus drivers with RTU USB support:.*yes' "$WORK/nut-configure.log" \
        || { echo "NUT configure did not enable ModBus RTU USB support"; exit 1; }
    make -j"$JOBS" -C common >/dev/null
    make -j"$JOBS" -C drivers apc_modbus >/dev/null
)

cp "$WORK/nut/drivers/apc_modbus" "$OUT/apc_modbus"
llvm-strip "$OUT/apc_modbus"

mkdir -p "$WORK/pkg/nut-apcmodbus"
cp "$OUT/apc_modbus" "$TOP/install.sh" "$WORK/pkg/nut-apcmodbus/"
tar -czf "$OUT/pfsense-nut-apc-modbus.tar.gz" -C "$WORK/pkg" nut-apcmodbus

echo ">> done"
file "$OUT/apc_modbus"
sha256sum "$OUT/apc_modbus" "$OUT/pfsense-nut-apc-modbus.tar.gz"
