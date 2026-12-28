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
- Charger LED that follows the limit (`BFCL`): green when the charge is within 5
  points of it, instead of amber for ever.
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

To upgrade, run the same `install` from the new version, then reboot. If anything
fails, the version already installed stays in place.

Remove it (limit back to 100%, stock driver restored), then reboot:

```sh
sudo tools/install.sh remove
```

Do this from a kernel that is running this driver: the limit is stored in the SMC
and only this driver can reset it. Otherwise the script stops and removes nothing
(`remove --keep-limit` goes on and leaves the limit active).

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
- no reading changes for 2 minutes: the kernel's battery driver on this Mac
  repeats the last values when it cannot read new ones;
- the charge does not go down for 20 minutes, or 12 hours have passed;
- the charger is disconnected;
- the system suspends or shuts down, or the driver is unloaded.

Every write to the SMC is read back. If the charger cannot be re-enabled, the
driver keeps trying and refuses to suspend. It cannot refuse a shutdown or being
unloaded: there it insists for about 5 seconds, then logs an error and gives up.
When it loads, it brings back a charger that was left disabled.

Without a charger connected none of this applies: the SMC reports it as disabled
and turns it on again by itself when it is connected (measured on one Mac).

**The percentage may be wrong.** `discharge_to` relies on the battery's own gauge.
On the test Mac, whose gauge reports more capacity than the design value, it fell
by about 450 mAh while about 35 mAh were used. The voltage and temperature
safeguards do not depend on it.

**Known risk:** if the whole system freezes during a discharge, the driver cannot
re-enable the charger. Whether a forced power-off resets it is not known.

## What has been tested

One MacBookAir7,2, Ubuntu 26.04, kernels 7.0.0-48 and 7.0.0-56.

| | Result |
|---|---|
| Set the limit, read it back | Passed |
| Charging stops with the limit set | Passed, but the stop point did not match the percentage reported by the battery (85.6% with limit 90; 75.6% with limit 80 after a discharge) |
| Limit kept after reboot, power-off, suspend | Passed with the stock driver loaded |
| GNOME option: preserve and maximum charge | Passed |
| DKMS install, reboot, automatic rebuild for a 7.0 kernel update | Passed |
| Forced discharge | Passed: stopped at a 76% target after one minute, and the charger came back. Two longer runs (13 and 37 minutes) were ended by the low-voltage safeguard before their target |
| Driver unloaded during a discharge | Passed, the charger came back |
| Recovery from SMC errors, or from a charger found disabled at load | Simulation only |
| Automatic discharge | Simulation only |
| No charger: driver load, discharge refused, charger unplugged during a discharge and connected again | Passed |
| Charger LED | Passed: green at the limit, amber while charging to 100% |
| Suspend with this driver | Passed: real S3 suspend for 3 minutes, plugged in; limit and charge unchanged. Without the charger only device suspend and resume (`pm_test`). Hours of sleep, or suspend during a discharge: **not tested** |
| Upgrade with `install.sh`, boot images included | Passed on two kernels |
| Removal with `install.sh` | Real DKMS on private directories, not yet on the running system |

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
