#!/bin/sh
# Restores the stock apc_modbus driver and unlocks the nut package.

set -eu

DRV=/usr/local/libexec/nut

[ "$(id -u)" -eq 0 ] || { echo "run as root"; exit 1; }

if [ -f "$DRV/apc_modbus.orig" ]; then
    mv -f "$DRV/apc_modbus.orig" "$DRV/apc_modbus"
    echo "stock driver restored"
else
    echo "no saved stock driver found; reinstall the nut package to restore it"
fi
pkg unlock -y nut >/dev/null 2>&1 || true
