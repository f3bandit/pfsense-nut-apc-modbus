# pfsense-nut-apc-modbus

NUT `apc_modbus` driver **with ModBus-over-USB support**, built for
**pfSense 2.9.x** (FreeBSD, amd64).

Lets pfSense talk ModBus over USB to APC Smart-UPS units that speak it
(for example the SMC1000-2UC), getting the full data set — battery date,
temperatures, nominal ratings, etc. — through the actively maintained
[Network UPS Tools](https://networkupstools.org/) project instead of
apcupsd.

## Why

- **apcupsd** has had no release since 3.14.14 (May 2016). Its ModBus-over-USB
  driver was added experimentally just before development stopped and breaks
  easily when pfSense updates the FreeBSD base underneath it.
- **NUT's `apc_modbus`** is maintained, but FreeBSD's `nut` package links it
  against stock `libmodbus`, which has **no USB transport** — on pfSense it can
  only do serial or TCP.
- This project builds `apc_modbus` against NUT's own `libmodbus` fork
  (`rtu_usb` branch), statically linked, so USB works. The driver only needs
  libraries already in the FreeBSD base (`libusb`, `libc`, `libm`, `libthr`).

## Install on pfSense

1. **System → Package Manager**: remove the **apcupsd** package if installed
   (two programs must never talk to the UPS at once), then install **nut**.
2. Download `pfsense-nut-apc-modbus.tar.gz` from
   [Releases](../../releases) and upload it
   (**Diagnostics → Command Prompt → Upload File**, it lands in `/tmp`).
3. From a shell on pfSense (SSH, option 8):

   ```sh
   cd /tmp && tar xzf pfsense-nut-apc-modbus.tar.gz && sh nut-apcmodbus/install.sh
   ```

   This:
   - saves the stock driver as `/usr/local/libexec/nut/apc_modbus.orig`
   - installs the USB-capable driver
   - locks the `nut` package so pfSense updates don't overwrite it
   - prints the driver version and does a one-shot test read of the UPS

   The version line must say **`with USB support (libmodbus link type: static)`**.

4. Configure the UPS in **Services → UPS** to use the `apc_modbus` driver.
   The driver section NUT needs is:

   ```
   [ups]
       driver = apc_modbus
       port = auto
   ```

   `porttype` defaults to `usb` in this build. If you have more than one APC
   unit, add `vendorid = 051d` and `serial = <serial>` to pick the right one.

### Before upgrading pfSense

The `nut` package is locked. Before a pfSense upgrade, run
`pkg unlock nut`, upgrade, then re-run `install.sh` (rebuild first if the new
pfSense moves to a different FreeBSD base).

### Uninstall

```sh
sh /tmp/nut-apcmodbus/uninstall.sh
```

Restores the stock driver and unlocks the package.

## Build from source

Cross-compiled from a Linux host — no FreeBSD machine needed.

Debian/Ubuntu packages:

```sh
sudo apt install clang lld llvm autoconf automake libtool pkg-config git curl xz-utils make patch
```

Then:

```sh
./build.sh
```

Output goes to `out/`:

- `apc_modbus` — the driver
- `pfsense-nut-apc-modbus.tar.gz` — driver + install/uninstall scripts

Set `FREEBSD_BASE_TXZ=/path/to/base.txz` to reuse an already-downloaded
FreeBSD base archive.

### Pinned sources

| Component | Version |
|---|---|
| NUT | `v2.8.5` (`0e051f9`) |
| libmodbus (NUT fork) | `rtu_usb` (`e70f8c4`) |
| FreeBSD sysroot | 15.0-RELEASE base |

`patches/patch-drivers_main.h` is the same patch the FreeBSD ports tree
applies to NUT.

## Target hardware

- APC Smart-UPS SMC1000-2UC (firmware UPS 18.2) on pfSense CE 2.9.2-RELEASE
  (FreeBSD 16.0-CURRENT)

Hardware testing is in progress; a release will be published once it is
confirmed working.

## Credits

- **pfSense port and build:** f3bandit
- **`apc_modbus` driver and NUT:** the [Network UPS Tools](https://github.com/networkupstools/nut)
  project and its contributors
- **libmodbus and its RTU-over-USB transport:** Stéphane Raimbault and the
  libmodbus contributors; USB transport from NUT's
  [libmodbus fork](https://github.com/networkupstools/libmodbus/tree/rtu_usb)
- **FreeBSD NUT port patch:** the FreeBSD ports maintainers

## License

NUT is GPL-2.0-or-later (see `LICENSE` and `licenses/nut-COPYING.txt`).
libmodbus is LGPL-2.1-or-later (see `licenses/libmodbus-LGPL-2.1.txt`).
The build and install scripts in this repository are GPL-2.0-or-later.
