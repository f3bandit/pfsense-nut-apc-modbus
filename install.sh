#!/bin/sh
# Installs the ModBus-USB build of apcupsd/apcaccess over the ones from
# pfSense's apcupsd package, and locks the package so updates don't replace
# them. Adds plain-English help to the Services > UPS page; the settings,
# dashboard widget and config are untouched.
# Run as root on the pfSense box from the extracted release folder.

set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
SBIN=/usr/local/sbin
RC=/usr/local/etc/rc.d/apcupsd.sh

[ "$(id -u)" -eq 0 ] || { echo "run as root"; exit 1; }
[ -x "$SBIN/apcupsd" ] || { echo "$SBIN/apcupsd not found - install the apcupsd package in pfSense first"; exit 1; }
[ -f "$HERE/apcupsd" ] && [ -f "$HERE/apcaccess" ] || { echo "apcupsd/apcaccess not found next to install.sh"; exit 1; }

# Stop every running copy, whatever started it.
[ -x "$RC" ] && "$RC" stop >/dev/null 2>&1 || true
i=0
while pgrep -x apcupsd >/dev/null 2>&1; do
    pkill -x apcupsd || true
    i=$((i + 1))
    [ $i -ge 10 ] && { echo "apcupsd will not stop - aborting"; exit 1; }
    sleep 1
done
rm -f /var/run/apcupsd.pid

# Back up the stock binaries. Only this build contains the lock path, so a
# binary without it is stock -- including a newer stock one put back by a
# pfSense upgrade, which then replaces the old backup.
if ! grep -q "apcupsd-modbus-usb.lock" "$SBIN/apcupsd" 2>/dev/null; then
    for f in apcupsd apcaccess; do
        cp -p "$SBIN/$f" "$SBIN/$f.orig"
        echo "saved stock $f as $SBIN/$f.orig"
    done
fi
for f in apcupsd apcaccess; do
    install -m 555 "$HERE/$f" "$SBIN/$f"
done
pkg lock -y apcupsd >/dev/null 2>&1 || true
echo "installed ModBus-USB apcupsd; apcupsd package locked"

# Plain-English help on Services > UPS (help text only; settings untouched)
if [ -f "$HERE/apcupsd-help.php" ]; then
    php -f "$HERE/apcupsd-help.php" apply || echo "Services > UPS help not added (the service itself is fine)"
fi

if [ -x "$RC" ]; then
    "$RC" start
else
    "$SBIN/apcupsd"
fi

echo "waiting for the first full read (up to 90s)..."
i=0
while [ $i -lt 90 ]; do
    if "$SBIN/apcaccess" 2>/dev/null | grep -Eq '^STATUS +: +[A-Z]'; then
        "$SBIN/apcaccess" | grep -E '^(MODEL|STATUS|LINEV|LOADPCT|BCHARGE|TIMELEFT|BATTV|ITEMP|LINEFREQ|NOMOUTV|NOMAPNT|NOMPOWER|BATTDATE) '
        exit 0
    fi
    sleep 2
    i=$((i + 2))
done
echo "no data yet - check: grep apcupsd /var/log/system.log | tail"
