#!/bin/sh
# Installs the libmodbus-USB build of apcupsd/apcaccess over the ones from
# pfSense's apcupsd package, and locks the package so updates don't replace
# them. The pfSense apcupsd GUI, dashboard widget and config are untouched.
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

for f in apcupsd apcaccess; do
    if [ ! -f "$SBIN/$f.orig" ]; then
        cp -p "$SBIN/$f" "$SBIN/$f.orig"
        echo "saved stock $f as $SBIN/$f.orig"
    fi
    install -m 555 "$HERE/$f" "$SBIN/$f"
done
pkg lock -y apcupsd >/dev/null 2>&1 || true
echo "installed libmodbus-USB apcupsd; apcupsd package locked"

if [ -x "$RC" ]; then
    "$RC" start
else
    "$SBIN/apcupsd"
fi

echo "waiting 60s for the first full read..."
sleep 60
"$SBIN/apcaccess" | grep -E 'STATUS|MODEL|LINEV|LOADPCT|BCHARGE|TIMELEFT|BATTV|ITEMP|LINEFREQ|NOMOUTV|NOMAPNT|BATTDATE' \
    || echo "no data yet - check: grep apcupsd /var/log/system.log | tail"
