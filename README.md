# applesmc-battery

[![CI](https://github.com/costaindustries-source/applesmc-battery/actions/workflows/ci.yml/badge.svg)](https://github.com/costaindustries-source/applesmc-battery/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/costaindustries-source/applesmc-battery)](https://github.com/costaindustries-source/applesmc-battery/releases)
[![License: GPL-2.0](https://img.shields.io/badge/license-GPL--2.0-blue.svg)](LICENSE)
![Kernel](https://img.shields.io/badge/kernel-7.0-informational)
![Hardware](https://img.shields.io/badge/tested%20on-MacBookAir7%2C2-lightgrey)
![Status](https://img.shields.io/badge/status-experimental-orange)

Battery **charge limit** for Intel MacBooks on Linux, with the standard GNOME
"preserve battery health" option, and experimental **discharge while plugged
in**. It is a small patch to the kernel's own `applesmc` driver, built with DKMS.

> **Experimental.** Tested on one machine. It writes undocumented settings to the
> chip that manages power. Use it at your own risk.

## Features

- Charge limit stored in the SMC (`BCLM`): kept after reboot and power-off.
- Standard `charge_control_end_threshold` on `BAT0`, so UPower and GNOME can
  offer the option in *Settings > Power* (80% when preserving, 100% otherwise).
- Optional discharge to a target while the charger stays connected (`ACEN`),
  supervised by the driver itself.

## Requirements

- MacBookAir7,2 (the driver enables these features only on this model)
- A 7.0 kernel with headers, `dkms`, `make`, `gcc`
- UPower and GNOME for the graphical option (tested with UPower 1.91.1, GNOME 50)

## Install

Read [`tools/install.sh`](tools/install.sh) first: it runs as root.

```sh
git clone https://github.com/costaindustries-source/applesmc-battery.git
cd applesmc-battery
tools/install.sh check
sudo tools/install.sh install
sudo reboot
```

Remove it (limit back to 100%, stock driver restored), then reboot:

```sh
sudo tools/install.sh remove
```

## Use

Choose the option in *Settings > Power*, or use the files directly:

| File in `/sys/devices/platform/applesmc.768/` | Values | Effect |
|---|---|---|
| `charge_limit` | 50-100 | Stop charging at this percentage |
| `discharge_to` | 50-99, or 0 | Run on battery down to this percentage with the charger connected. 0 brings the charger back |

```sh
echo 80 | sudo tee /sys/devices/platform/applesmc.768/charge_limit
```

Automatic discharge to the limit is **off** by default (module parameter
`auto_discharge`).

## Safety

The discharge is supervised inside the driver, so it does not depend on a program
that may be closed or crash. The charger comes back when:

- the target is reached;
- the battery is too hot, its voltage is too low, or it cannot be read;
- the charge does not go down for 20 minutes, or 12 hours have passed;
- the system suspends or shuts down, or the driver is unloaded.

Every write to the SMC is read back. If the charger cannot be re-enabled, the
driver keeps trying and refuses to suspend.

**Known risk:** if the whole system freezes during a discharge, the driver cannot
re-enable the charger. Whether a forced power-off resets it is not known.

## What has been tested

MacBookAir7,2, Ubuntu 26.04, kernel 7.0.0-48-generic. One machine, one day.

| | Result |
|---|---|
| Set the limit, read it back | Passed |
| Charging stops with the limit set | Passed, but the stop point did not match the percentage reported by the battery (85.6% with limit 90) |
| Limit kept after reboot, power-off, suspend | Passed with the stock driver loaded |
| GNOME option: preserve and maximum charge | Passed |
| DKMS install and reboot | Passed |
| Forced discharge | Works. A longer run stopped early through the low-voltage safeguard, so reaching a target has **not** been observed |
| Automatic discharge | Simulation only |
| Suspend with this driver | **Not tested** |
| Removal with `install.sh remove`, kernel update | Simulation only / **not tested** |

## Development

```sh
tools/check.sh
```

It builds with all warnings, runs sparse, `-fanalyzer`, checkpatch, checks that
the patches rebuild the source, runs the discharge simulation with sanitizers and
tests the install script with fake commands. CI runs the same.

| Path | Content |
|---|---|
| `src/` | The patched driver |
| `upstream/` | Unmodified `applesmc.c` from Ubuntu kernel 7.0.0-48.48 |
| `patches/` | The changes, in order |
| `tools/`, `tests/`, `udev/`, `dkms.conf` | Install, checks, UPower rule, packaging |

## Related projects

[applesmc-next](https://github.com/c---/applesmc-next) offers a charge limit on
more models. If you only need a limit and it works for you, use that one. This
project keeps the stock battery module and adds the discharge.

## Contributing and support

Reports from other machines are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md).
Security problems: see [SECURITY.md](SECURITY.md).

## License and credits

[GPL-2.0-only](LICENSE), like the driver it is based on. `applesmc` is by Nicolas
Boichat, Henrik Rydberg and the Linux kernel contributors. The `ACEN` key was
found through
[BatteryOptimizer_for_Mac](https://github.com/js4jiang5/BatteryOptimizer_for_Mac);
no code was taken from it.

Developed with the help of an AI assistant (Claude). Not affiliated with Apple.
