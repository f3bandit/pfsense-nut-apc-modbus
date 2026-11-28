# pfsense-nut-apc-modbus

Reliable **ModBus-over-USB** for APC Smart-UPS units (SMC, SMT, SRT) on
**pfSense 2.9.x** (FreeBSD, amd64), such as the SMC1000-2UC.

The main build is a **drop-in apcupsd** for the pfSense **apcupsd** package:
same Services → UPS page, same dashboard card, same `apcaccess`, same shutdown
behaviour — with apcupsd's ModBus-over-USB transport replaced by a new one
written for how APC's USB gateway actually behaves. It also adds
plain-English setup help to the Services → UPS page, since apcupsd's own
settings are hard to make sense of.

Latest release: [v1.0.1](../../releases/latest).

An optional build of NUT's own `apc_modbus` driver with USB support is
included for people who use the pfSense **nut** package instead.

## Why

- **apcupsd** has had no release since 3.14.14 (May 2016). Its ModBus-over-USB
  support was added experimentally just before development stopped. Its
  transport (`ModbusUsbComm`) expects each reply to arrive right after its
  request. On pfSense 2.9.x (FreeBSD 16.0-CURRENT) the UPS's replies arrive
  late, so values land in the wrong fields (temperature showing line
  frequency, ~236 V "battery voltage", etc.) or there's no data at all.
- **libmodbus' RTU-over-USB transport** (NUT's fork) was tried first and has
  the same problem: it also expects the reply to the request it just sent.

## How the UPS's USB gateway behaves

Measured on an SMC1000-2UC (firmware UPS 18.2):

- A request goes out as a HID output report (usage ModbusRTURx, `0x90` on
  this unit); its reply comes back as an input report (ModbusRTUTx, `0x89`):
  63 bytes of MODBUS frame, no CRC.
- Replies come back **in order, but late**: a reply usually only comes out
  once one or two more requests have been sent after it. Waiting longer
  doesn't help; sending another request does.
- A read reply carries no register address, so two reads of the same size
  can't be told apart by their contents.

## What's changed in apcupsd

Only the transport. `src/drivers/modbus/ModbusUsbComm.cpp` is replaced by
`ModbusHidComm.cpp` (see `patches/apcupsd/0001-hid-modbus-transport.patch`),
which talks to the UPS directly with libusb-1.0 (FreeBSD base):

- the HID interface, its interrupt endpoints and the report IDs of the
  ModbusRTURx/ModbusRTUTx usages are read from the UPS's own descriptors, as
  NUT's `apc_modbus` driver does (defaults `0x90`/`0x89` if they can't be
  read)
- every request sent is queued until its reply arrives, and each reply is
  matched to the oldest queued request it fits (by function, byte count, or
  the echoed register for writes); requests it skipped are dropped as lost
- while waiting, small "pump" reads (3 registers at 128, a size apcupsd never
  reads) are sent to push a late reply out
- at start, and whenever the queue stops making sense, the gateway is drained
  and re-synced with reads in a shuffled mix of sizes apcupsd never uses,
  until three replies in a row match the queue exactly
- after three failed reads in a row the USB device is reopened
- a lock file (`/var/run/apcupsd-modbus-usb.lock`) keeps a second program off
  the UPS, since interleaved requests would break the ordering
- `DEVICE` in `apcupsd.conf` still selects a UPS by serial number (blank = first APC unit)

Everything else — apcupsd's register map, status/event handling, shutdown
logic, NIS server and `apcaccess` — is unchanged. The binaries only need
libraries already in the FreeBSD base.

The apcupsd source is the
[apcupsd-modbus-hardening](https://github.com/seba1337/apcupsd-modbus-hardening)
fork of 3.14.14 (pinned commit), which also fixes a deadlock on real power
failure and a crash on shutdown in upstream apcupsd. The FreeBSD ports patches
for apcupsd are applied on top.

## Install (apcupsd)

1. In pfSense, have the **apcupsd** package installed and configured with
   **UPS Cable: usb**, **UPS Type: modbus** and **Device** left blank
   (Services → UPS), and ModBus turned on at the UPS itself (after install,
   the help on that page explains how for each model). If the **nut** package
   is installed, remove it — only one program may talk to the UPS.
2. Download `pfsense-apcupsd-modbus.tar.gz` from [Releases](../../releases)
   and upload it (**Diagnostics → Command Prompt → Upload File**; it lands in
   `/tmp`).
3. From an `sh` shell on pfSense (SSH → option 8, then type `sh`):

   ```sh
   cd /tmp && tar xzf pfsense-apcupsd-modbus.tar.gz && sh apcupsd-modbus/install.sh
   ```

   Upgrading from an earlier release is the same command.

   This stops every running apcupsd, saves the stock binaries as
   `apcupsd.orig` / `apcaccess.orig` (a stock binary put back by a pfSense
   upgrade replaces the old backup), installs the new ones, locks the apcupsd
   package so pfSense updates don't overwrite them, restarts the service and
   prints the UPS values after the first full read.

The dashboard card and Services → UPS page keep working as before, and the
Services → UPS page gains plain-English help: a quick-setup table (which UPS
Cable, UPS Type and Device for each kind of UPS), how to turn ModBus on at
the UPS, how to check it's working, and help on every field. Only the help
text changes (`gui/apcupsd-help.php`); the stock page is kept as
`/usr/local/pkg/apcupsd.xml.orig`.

### Before upgrading pfSense

Run `pkg unlock apcupsd` before a pfSense upgrade, upgrade, then re-run
`install.sh` (rebuild first if the new pfSense moves to a different FreeBSD
base).

### Uninstall

```sh
sh /tmp/apcupsd-modbus/uninstall.sh
```

Restores the stock binaries and Services → UPS page, unlocks the package and
restarts the service.

## Optional: NUT `apc_modbus` with USB

For the pfSense **nut** package instead of apcupsd. Build with `BUILD_NUT=1`
(see below), upload `pfsense-nut-apc-modbus.tar.gz`, then:

```sh
cd /tmp && tar xzf pfsense-nut-apc-modbus.tar.gz && sh nut-apcmodbus/install.sh
```

It replaces `/usr/local/libexec/nut/apc_modbus` (stock saved as
`apc_modbus.orig`), locks the nut package and runs a test read. Configure the
UPS with:

```
driver = apc_modbus
port = auto
```

`sh nut-apcmodbus/uninstall.sh` restores the stock driver.

## Build from source

Cross-compiled from a Linux host — no FreeBSD machine needed.

```sh
sudo apt install clang lld llvm autoconf automake libtool pkg-config git curl xz-utils make patch
./build.sh               # apcupsd
BUILD_NUT=1 ./build.sh   # apcupsd + NUT apc_modbus (also builds libmodbus)
```

Output goes to `out/`. Set `FREEBSD_BASE_TXZ=/path/to/base.txz` to reuse an
already-downloaded FreeBSD base archive.

### Pinned sources

| Component | Version |
|---|---|
| apcupsd | apcupsd-modbus-hardening `d472e0b` (3.14.14 based) |
| libmodbus (NUT fork, NUT build only) | `rtu_usb` `e70f8c4` |
| NUT (optional) | `v2.8.5` `0e051f9` |
| FreeBSD sysroot | 15.0-RELEASE base |

## Hardware

Tested on an APC Smart-UPS SMC1000-2UC (firmware UPS 18.2) on pfSense CE
2.9.2-RELEASE (FreeBSD 16.0-CURRENT). Its ModBus is the front panel's
Communication Protocol setting, `cP.1` (on by default).

Other APC models with ModBus over USB (SMT with UPS firmware 9.0 or later,
SRT) use the same registers, and the USB layout is read from each UPS, so
they should work too, but haven't been tested yet. SMX units have no ModBus
over USB or serial: use apcupsd's plain `usb` type for them. Reports from
other models are welcome.

Tested on the SMC1000-2UC:

- reads: every `apcaccess` field (status, voltages, load, power, charge,
  runtime, temperature, battery and manufacturing dates, serial, firmware)
- the pfSense dashboard card and the NIS server (port 3551)
- writes: battery date set and read back; self-test started and passed;
  alarm test
- the USB lock keeping a second program off the UPS
- stop/start of the service, and `uninstall.sh` / `install.sh` from the
  release package
- v1.0.1: the USB layout read from the UPS itself, the Services → UPS help
  added and removed by install/uninstall

## Credits

- **pfSense port, HID MODBUS transport for apcupsd, build:** f3bandit
- **apcupsd:** Kern Sibbald, Adam Kropelin (original ModBus driver) and the
  apcupsd contributors
- **apcupsd ModBus hardening fork:** seba1337
- **libmodbus and its RTU-over-USB transport (NUT build):** Stéphane Raimbault and the
  libmodbus contributors; USB transport from the
  [Network UPS Tools libmodbus fork](https://github.com/networkupstools/libmodbus/tree/rtu_usb)
- **`apc_modbus` driver and NUT:** the [Network UPS Tools](https://github.com/networkupstools/nut)
  project and its contributors
- **FreeBSD port patches:** the FreeBSD ports maintainers

## License

apcupsd and NUT are GPL-2.0 (see `LICENSE` and `licenses/nut-COPYING.txt`).
libmodbus is LGPL-2.1-or-later (see `licenses/libmodbus-LGPL-2.1.txt`).
The patches, build and install scripts in this repository are GPL-2.0.
