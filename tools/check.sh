#!/bin/bash
# Static checks and tests. Loads nothing, needs no root.
# Warnings already present in the upstream driver do not count: the two are compared.
# Usage: tools/check.sh   (KDIR=... to use other kernel headers)
set -u
export LC_ALL=C
BASE=${BASE:-$(dirname "$(dirname "$(readlink -f "$0")")")}
KDIR=${KDIR:-/lib/modules/$(uname -r)/build}
T=$(mktemp -d) || exit 2; trap 'rm -rf "$T"' EXIT
failures=0; skipped=0
result() { if [ "$1" = 0 ]; then echo "OK      $2"; else echo "FAIL    $2"; failures=$((failures + 1)); fi; }
skip() { echo "SKIPPED $1"; skipped=$((skipped + 1)); }

# build a copy: $1 = source directory, $2 = name, the rest goes to make
build() {
	local v=$1 d=$T/$1-$2; shift 2
	mkdir -p "$d"; cp "$BASE/$v/applesmc.c" "$d/"; echo 'obj-m := applesmc.o' > "$d/Makefile"
	make -C "$KDIR" M="$d" "$@" modules > "$d/log" 2>&1; echo $? > "$d/ret"
	# warnings without line numbers, to compare the two
	grep -E 'applesmc\.c:[0-9]+' "$d/log" | grep -E 'warning|error' |
		sed -E 's/^.*applesmc\.c:[0-9:]+ *//' | sort > "$d/warnings"
}
# $1 = name, $2 = description, the rest goes to make
compare() {
	local n=$1 d=$2; shift 2
	build upstream "$n" "$@"; build src "$n" "$@"
	if [ "$(cat "$T/upstream-$n/ret")" != 0 ]; then skip "$d: upstream does not build either"; return; fi
	comm -13 "$T/upstream-$n/warnings" "$T/src-$n/warnings" > "$T/new"
	local r=1; if [ "$(cat "$T/src-$n/ret")" = 0 ] && [ ! -s "$T/new" ]; then r=0; fi
	result $r "$d"
	[ "$(cat "$T/src-$n/ret")" = 0 ] || tail -5 "$T/src-$n/log"
	sed 's/^/        /' "$T/new"
}

compare gcc "build with all warnings" W=1
# the kernel disables this warning: turn it back on
compare iniz "uninitialised variables" KCFLAGS="-Wuninitialized -Wmaybe-uninitialized"
if command -v sparse >/dev/null; then compare sparse "sparse: types and locking" C=2 CF=-D__CHECK_ENDIAN__; else skip sparse; fi
compare analisi "gcc -fanalyzer: code paths" KCFLAGS=-fanalyzer
P=$KDIR/scripts/checkpatch.pl
if [ -f "$P" ]; then
	for p in "$BASE"/patches/0*.patch; do
		perl "$P" --strict --no-tree --no-signoff --ignore COMMIT_MESSAGE "$p" > "$T/cp" 2>&1
		grep -q 'total: 0 errors, 0 warnings, 0 checks' "$T/cp"; r=$?
		result $r "style: $(basename "$p")"; [ $r = 0 ] || grep -A3 -E '^(ERROR|WARNING|CHECK)' "$T/cp"
	done
else skip checkpatch; fi

mkdir -p "$T/p/drivers/hwmon"; cp "$BASE/upstream/applesmc.c" "$T/p/drivers/hwmon/"; r=0
for p in "$BASE"/patches/0*.patch; do patch -s -d "$T/p" -p1 < "$p" || r=1; done
cmp -s "$T/p/drivers/hwmon/applesmc.c" "$BASE/src/applesmc.c" || r=1
result $r "patches on upstream give src/applesmc.c"

CFLAGS_SIM="-g -fsanitize=address,undefined -fno-sanitize-recover=all" "$BASE/tests/run_sim.sh" > "$T/sim" 2>&1; r=$?
result $r "discharge simulation with sanitizers"; [ $r = 0 ] || tail -15 "$T/sim"

if command -v shellcheck >/dev/null; then
	shellcheck -S warning "$BASE"/tools/*.sh "$BASE"/tests/*.sh > "$T/sh"; r=$?
	result $r "shell scripts"; [ $r = 0 ] || head -40 "$T/sh"
else skip shellcheck; fi

"$BASE/tests/test_install.sh" > "$T/inst" 2>&1; r=$?
result $r "install script, with fake commands"; [ $r = 0 ] || cat "$T/inst"

echo "failures: $failures, skipped: $skipped"
[ "$failures" = 0 ]
