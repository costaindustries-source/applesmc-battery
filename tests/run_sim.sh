#!/bin/bash
# Extracts the discharge block from the driver and runs it against a simulated battery.
cd "$(dirname "$(readlink -f "$0")")" || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
F=../src/applesmc.c
{ grep -E '^#define (DISCHARGE|AUTO|LED)_' $F; sed -n '/forced discharge: begin/,/forced discharge: end/p' $F; } > "$D/estratto.h"
# CFLAGS_SIM holds several options, split on purpose
# shellcheck disable=SC2086
gcc -Wall -Wno-unused ${CFLAGS_SIM:-} -I"$D" -o "$D/sim" discharge_sim.c && "$D/sim"
