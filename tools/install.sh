#!/bin/bash
# Install or remove the driver with DKMS. Takes effect after a reboot.
#   tools/install.sh check           checks only
#   sudo tools/install.sh install    build with DKMS and add the udev rule
#   sudo tools/install.sh remove     limit back to 100 and stock driver
# It loads and unloads no module.
set -u
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C

DIR=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
NAME=applesmc-battery
VER=0.1
SRC=/usr/src/$NAME-$VER
RULE=/etc/udev/rules.d/61-applesmc-battery.rules
SMC=/sys/devices/platform/applesmc.768
STATE=/var/lib/upower/charging-threshold-status
K=$(uname -r)

say()  { echo "$*"; }
fail() { say "ERROR: $*"; return 1; }

check() {
	[ "$(cat /sys/class/dmi/id/product_name)" = MacBookAir7,2 ] || { fail "only MacBookAir7,2 has been tested"; return 1; }
	case $K in 7.0.*) ;; *) fail "a 7.0 kernel is needed, this is $K"; return 1 ;; esac
	command -v dkms >/dev/null || { fail "dkms is not installed"; return 1; }
	[ -e "/lib/modules/$K/build/Makefile" ] || { fail "kernel headers are missing"; return 1; }
	say "Checks passed."
}

drop_dkms() {
	if [ -n "$(dkms status "$NAME/$VER" 2>/dev/null)" ]; then
		dkms remove "$NAME/$VER" --all || return 1
	fi
	rm -rf "${SRC:?}"
}

undo() {
	say "Undoing the installation: $*"
	rm -f "$RULE"
	drop_dkms
	udevadm control --reload
	exit 1
}

install_driver() {
	check || exit 1
	[ ! -e "$SRC" ] && [ -z "$(dkms status "$NAME/$VER" 2>/dev/null)" ] || { fail "already installed: run 'remove' first"; exit 1; }
	trap 'undo "interrupted"' INT TERM HUP
	install -d -m 755 "$SRC" || undo "cannot create $SRC"
	install -m 644 "$DIR/src/applesmc.c" "$DIR/src/Makefile" "$DIR/dkms.conf" "$SRC/" || undo "copy failed"
	dkms add "$NAME/$VER" && dkms build "$NAME/$VER" -k "$K" && dkms install "$NAME/$VER" -k "$K" || undo "DKMS failed"
	case "$(modinfo -k "$K" -n applesmc)" in
	*/updates/dkms/*) ;;
	*) undo "the stock driver would still be loaded" ;;
	esac
	install -m 644 "$DIR/udev/61-applesmc-battery.rules" "$RULE" || undo "cannot copy the udev rule"
	udevadm control --reload
	trap - INT TERM HUP
	say "INSTALLED. Reboot to use it."
}

remove_driver() {
	if [ -e "$SMC/discharge_to" ]; then
		echo 0 > "$SMC/discharge_to" || { fail "charger not re-enabled: nothing removed"; exit 1; }
	fi
	if [ -e "$SMC/charge_limit" ]; then
		echo 100 > "$SMC/charge_limit" && say "Limit stored in the SMC: $(cat "$SMC/charge_limit")%."
	else
		say "WARNING: the running driver has no limit control, the SMC value is unchanged."
	fi
	rm -f "$RULE" "$STATE"
	udevadm control --reload
	drop_dkms || { fail "DKMS removal failed"; exit 1; }
	say "REMOVED. Reboot to go back to the stock driver."
}

case "${1:-}" in
check) check ;;
install|remove)
	[ "$(id -u)" = 0 ] || { echo "Run with sudo."; exit 1; }
	"${1}_driver" ;;
*) sed -n '2,6p' "$0"; exit 1 ;;
esac
