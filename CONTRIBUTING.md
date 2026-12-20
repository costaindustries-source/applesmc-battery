# Contributing

## Report a result from your machine
Open a *Hardware report*. Include model (`cat /sys/class/dmi/id/product_name`),
distribution, kernel, and what you saw. Do not paste full kernel logs without
removing MAC and IP addresses.

## Send a change
1. One pull request, one subject.
2. Follow the [Linux kernel coding style](https://docs.kernel.org/process/coding-style.html).
3. Change `src/applesmc.c` and the matching file in `patches/`.
4. New behaviour needs a case in `tests/`, including its failure.
5. `tools/check.sh` must pass.
6. Say what you only built, what you simulated and what you ran on real hardware.

## Rules that are not negotiable
- On any error the charger is re-enabled.
- Every SMC write is read back.
- A new model is added only after someone tested it on that model.
- Safety thresholds change only with measured data.
