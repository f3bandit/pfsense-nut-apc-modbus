#!/bin/sh
# Restores the stock apcupsd/apcaccess and Services > UPS page, and unlocks
# the apcupsd package.

set -eu

SBIN=/usr/local/sbin
RC=/usr/local/etc/rc.d/apcupsd.sh

[ "$(id -u)" -eq 0 ] || { echo "run as root"; exit 1; }

[ -x "$RC" ] && "$RC" stop >/dev/null 2>&1 || true
pkill -x apcupsd >/dev/null 2>&1 || true
sleep 2
rm -f /var/run/apcupsd.pid

for f in apcupsd apcaccess; do
    if [ -f "$SBIN/$f.orig" ]; then
        mv -f "$SBIN/$f.orig" "$SBIN/$f"
        echo "stock $f restored"
    else
        echo "no saved stock $f found; reinstall the apcupsd package to restore it"
    fi
done
pkg unlock -y apcupsd >/dev/null 2>&1 || true
[ -f "$(dirname "$0")/apcupsd-help.php" ] && php -f "$(dirname "$0")/apcupsd-help.php" restore || true

[ -x "$RC" ] && "$RC" start || true
