# pfsense-nut-apc-modbus

Reliable **ModBus-over-USB** for APC Smart-UPS units on **pfSense 2.9.x**
(FreeBSD, amd64), such as the SMC1000-2UC.

The main build is a **drop-in apcupsd** for the pfSense **apcupsd** package:
same Services → UPS page, same dashboard card, same `apcaccess`, same shutdown
behaviour — with apcupsd's fragile homemade USB transport replaced by the
maintained RTU-over-USB transport from Network UPS Tools' `libmodbus` fork.

An optional build of NUT's own `apc_modbus` driver with USB support is
included for people who use the pfSense **nut** package instead.

## Why

- **apcupsd** has had no release since 3.14.14 (May 2016). Its ModBus-over-USB
  support was added experimentally just before development stopped. Its
  transport (`ModbusUsbComm`) pairs USB HID reports with requests by hand and
  falls out of sync when replies arrive late — which they do on pfSense 2.9.x
  (FreeBSD 16.0-CURRENT). The result is values landing in the wrong fields
  (temperature showing line frequency, ~236 V "battery voltage", etc.) or no
  data at all.
- **NUT's `libmodbus` fork** (`rtu_usb` branch) has a maintained ModBus-over-USB
  transport used by NUT's `apc_modbus` driver on Linux. FreeBSD's packages
  don't include it, so it isn't available on pfSense out of the box.

## What's changed in apcupsd

Only the transport. `src/drivers/modbus/ModbusUsbComm.cpp` is replaced by
`LibModbusUsbComm.cpp` (see `patches/apcupsd/0001-libmodbus-usb-transport.patch`),
which implements apcupsd's existing `ModbusComm` interface on top of
`libmodbus`:

- request/response framing, CRC and reply matching done by libmodbus
- 3 s response timeout (APC USB replies can take well over a second)
- Modbus RTU inter-frame delay between requests
- retries, and a reconnect — which resets the USB device — on persistent failure
- `DEVICE` in `apcupsd.conf` still selects a UPS by serial number (blank = first APC unit)

Everything else — apcupsd's register map, status/event handling, shutdown
logic, NIS server and `apcaccess` — is unchanged. libmodbus is linked
statically; the binaries only need libraries already in the FreeBSD base.

The apcupsd source is the
[apcupsd-modbus-hardening](https://github.com/seba1337/apcupsd-modbus-hardening)
fork of 3.14.14 (pinned commit), which also fixes a deadlock on real power
failure and a crash on shutdown in upstream apcupsd. The FreeBSD ports patches
for apcupsd are applied on top.

## Install (apcupsd)

1. In pfSense, have the **apcupsd** package installed and configured with
   **UPS Type: ModBus** and **Cable: USB** (Services → UPS). If the **nut**
   package is installed, remove it — only one program may talk to the UPS.
2. Download `pfsense-apcupsd-modbus.tar.gz` from [Releases](../../releases)
   and upload it (**Diagnostics → Command Prompt → Upload File**; it lands in
   `/tmp`).
3. From an `sh` shell on pfSense (SSH → option 8, then type `sh`):

   ```sh
   cd /tmp && tar xzf pfsense-apcupsd-modbus.tar.gz && sh apcupsd-modbus/install.sh
   ```

   This stops apcupsd, saves the stock binaries as `apcupsd.orig` /
   `apcaccess.orig`, installs the new ones, locks the apcupsd package so
   pfSense updates don't overwrite them, restarts the service and prints the
   UPS values after the first full read.

The dashboard card and Services → UPS page keep working as before.

### Before upgrading pfSense

Run `pkg unlock apcupsd` before a pfSense upgrade, upgrade, then re-run
`install.sh` (rebuild first if the new pfSense moves to a different FreeBSD
base).

### Uninstall

```sh
sh /tmp/apcupsd-modbus/uninstall.sh
```

Restores the stock binaries, unlocks the package and restarts the service.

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
BUILD_NUT=1 ./build.sh   # apcupsd + NUT apc_modbus
```

Output goes to `out/`. Set `FREEBSD_BASE_TXZ=/path/to/base.txz` to reuse an
already-downloaded FreeBSD base archive.

### Pinned sources

| Component | Version |
|---|---|
| apcupsd | apcupsd-modbus-hardening `d472e0b` (3.14.14 based) |
| libmodbus (NUT fork) | `rtu_usb` `e70f8c4` |
| NUT (optional) | `v2.8.5` `0e051f9` |
| FreeBSD sysroot | 15.0-RELEASE base |

## Target hardware

- APC Smart-UPS SMC1000-2UC (firmware UPS 18.2) on pfSense CE 2.9.2-RELEASE
  (FreeBSD 16.0-CURRENT)

Schneider does not officially list ModBus support for SMC units, but the
SMC1000-2UC exposes it (front panel setting `cP.1`).

Hardware testing is in progress; a release will be published once it is
confirmed working.

## Credits

- **pfSense port, libmodbus transport for apcupsd, build:** f3bandit
- **apcupsd:** Kern Sibbald, Adam Kropelin (original ModBus driver) and the
  apcupsd contributors
- **apcupsd ModBus hardening fork:** seba1337
- **libmodbus and its RTU-over-USB transport:** Stéphane Raimbault and the
  libmodbus contributors; USB transport from the
  [Network UPS Tools libmodbus fork](https://github.com/networkupstools/libmodbus/tree/rtu_usb)
- **`apc_modbus` driver and NUT:** the [Network UPS Tools](https://github.com/networkupstools/nut)
  project and its contributors
- **FreeBSD port patches:** the FreeBSD ports maintainers

## License

apcupsd and NUT are GPL-2.0 (see `LICENSE` and `licenses/nut-COPYING.txt`).
libmodbus is LGPL-2.1-or-later (see `licenses/libmodbus-LGPL-2.1.txt`).
The patches, build and install scripts in this repository are GPL-2.0.
