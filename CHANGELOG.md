# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/). Versions before 1.0 may change behaviour.

## [Unreleased]

## [0.2.1] - 2026-12-27
Version 0.2 was never published: it refused to suspend after a boot without the
charger.

### Added
- The charger LED follows the charge limit.
- `install.sh install` upgrades an older version, and keeps it if anything fails.

### Fixed
- A charger found disabled when the driver loads is now retried until it is back.
- A discharge stops when battery readings are frozen for 2 minutes.
- Shutdown and unload insist for about 5 seconds to re-enable the charger.
- An SMC read error no longer drops battery events, nor leaves a discharge
  running after maximum charge is selected.
- Without a charger the driver does not try to discharge.
- An automatic discharge follows a changed limit.
- `install.sh` rebuilds the boot images (initramfs), which kept loading the
  driver of the previous version.
- `install.sh remove` stops if it cannot reset the limit (`--keep-limit` to go on).

## [0.1] - 2026-12-20
### Added
- Charge limit (`charge_limit`) on MacBookAir7,2.
- Forced discharge (`discharge_to`) with safeguards in the driver.
- `charge_control_end_threshold` on `BAT0` for UPower and GNOME.
- Optional automatic discharge, off by default.
- DKMS install and removal script, static checks and simulations.

[0.2.1]: https://github.com/costaindustries-source/applesmc-battery/releases/tag/v0.2.1
[0.1]: https://github.com/costaindustries-source/applesmc-battery/releases/tag/v0.1
