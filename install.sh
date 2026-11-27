#!/bin/sh
# Installs the USB-capable apc_modbus driver over the one shipped with
# pfSense's NUT package, and locks the package so updates don't replace it.
# Run as root on the pfSense box from the extracted release folder.

set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
DRV=/usr/local/libexec/nut

[ "$(id -u)" -eq 0 ] || { echo "run as root"; exit 1; }
[ -d "$DRV" ] || { echo "$DRV not found - install the nut package in pfSense first"; exit 1; }
[ -f "$HERE/apc_modbus" ] || { echo "apc_modbus not found next to install.sh"; exit 1; }

if [ -f "$DRV/apc_modbus" ] && [ ! -f "$DRV/apc_modbus.orig" ]; then
    cp -p "$DRV/apc_modbus" "$DRV/apc_modbus.orig"
    echo "saved stock driver as $DRV/apc_modbus.orig"
fi

install -m 555 "$HERE/apc_modbus" "$DRV/apc_modbus"
pkg lock -y nut >/dev/null 2>&1 || true

echo "installed:"
"$DRV/apc_modbus" -V 2>&1 | head -2
echo
echo "test read (up to 40s):"
timeout 40 "$DRV/apc_modbus" -s test -u root -x port=auto -d 1 2>&1 \
    | grep -E 'battery\.(charge|voltage|date|runtime)|input\.(voltage|frequency)|ups\.(model|status|temperature|serial)|output\.voltage\.nominal|rror|ail' \
    || echo "no data returned"
