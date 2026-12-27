#!/bin/bash
# Install or remove the driver with DKMS. Takes effect after a reboot.
#   tools/install.sh check           checks only
#   sudo tools/install.sh install    build with DKMS and add the udev rule, or
#                                    upgrade an older version
#   sudo tools/install.sh remove     limit back to 100 and stock driver
#   sudo tools/install.sh remove --keep-limit
#                                    remove even if the limit cannot be reset
# It loads and unloads no module.
set -u
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C

DIR=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
NAME=applesmc-battery
VER=0.2.1
SRC=/usr/src/$NAME-$VER
RULE=/etc/udev/rules.d/61-applesmc-battery.rules
SMC=/sys/devices/platform/applesmc.768
STATE=/var/lib/upower/charging-threshold-status
K=$(uname -r)
OLD=
OLD_KERNELS=
ALL=   # kernels being changed

say()  { echo "$*"; }
fail() { say "ERROR: $*"; return 1; }

check() {
	[ "$(cat /sys/class/dmi/id/product_name)" = MacBookAir7,2 ] || { fail "only MacBookAir7,2 has been tested"; return 1; }
	case $K in 7.0.*) ;; *) fail "a 7.0 kernel is needed, this is $K"; return 1 ;; esac
	command -v dkms >/dev/null || { fail "dkms is not installed"; return 1; }
	[ -e "/lib/modules/$K/build/Makefile" ] || { fail "kernel headers are missing"; return 1; }
	say "Checks passed."
}

versions() {   # versions known to DKMS, one per line
	dkms status "$NAME" 2>/dev/null | sed -n "s|^$NAME/\([^,: ]*\).*|\1|p" | sort -u
}

kernels() {   # kernels where version $1 is installed, one per line
	dkms status "$NAME/$1" 2>/dev/null | sed -n 's|^[^,]*, \([^,]*\), [^:]*: installed.*|\1|p' | sort -u
}

drop_dkms() {   # $1 version
	if [ -n "$(dkms status "$NAME/$1" 2>/dev/null)" ]; then
		dkms remove "$NAME/$1" --all || return 1
	fi
	rm -rf "/usr/src/$NAME-${1:?}"
}

# The boot image has its own copy of the driver, loaded before the disk one.
boot_images() {   # $@ kernels
	local k r=0
	command -v update-initramfs >/dev/null || { say "WARNING: rebuild the boot images (initramfs) yourself, or the driver in them stays in use."; return 0; }
	for k in "$@"; do
		[ ! -e "/boot/initrd.img-$k" ] || update-initramfs -u -k "$k" || r=1
	done
	return $r
}

undo() {
	local k
	trap '' INT TERM HUP
	say "Undoing the installation: $*"
	drop_dkms "$VER"
	if [ -z "$OLD" ]; then
		rm -f "$RULE"
	else   # removing the new version has put the stock driver back
		for k in $OLD_KERNELS; do
			[ "$(readlink "/var/lib/dkms/$NAME/kernel-$k-$(uname -m)")" = "$OLD/$k/$(uname -m)" ] && continue
			dkms install "$NAME/$OLD" -k "$k" --force || say "WARNING: version $OLD not restored for $k"
		done
		say "Version $OLD is still the installed one."
	fi
	# shellcheck disable=SC2086 # one word per kernel
	[ -z "$ALL" ] || boot_images $ALL || say "WARNING: boot images not rebuilt, run: update-initramfs -u -k all"
	udevadm control --reload
	exit 1
}

install_driver() {
	local k
	check || exit 1
	[ ! -e "$SRC" ] && [ -z "$(dkms status "$NAME/$VER" 2>/dev/null)" ] || { fail "version $VER is already installed"; exit 1; }
	OLD=$(versions); OLD_KERNELS=
	case $OLD in *[[:space:]]*) fail "several versions installed: run 'remove' first"; exit 1 ;; esac
	[ -z "$OLD" ] || OLD_KERNELS=$(kernels "$OLD")
	# every kernel that has the old version, or it would lose the driver
	ALL=$(printf '%s\n' "$K" $OLD_KERNELS | sort -u)
	[ -z "$OLD" ] || say "Upgrading from version $OLD."
	trap 'undo "interrupted"' INT TERM HUP
	install -d -m 755 "$SRC" || undo "cannot create $SRC"
	install -m 644 "$DIR/src/applesmc.c" "$DIR/src/Makefile" "$DIR/dkms.conf" "$SRC/" || undo "copy failed"
	dkms add "$NAME/$VER" || undo "DKMS failed"
	# build for all before installing anything
	for k in $ALL; do dkms build "$NAME/$VER" -k "$k" || undo "DKMS failed"; done
	for k in $ALL; do
		dkms install "$NAME/$VER" -k "$k" --force || undo "DKMS failed"
		case "$(modinfo -k "$k" -n applesmc)" in
		*/updates/dkms/*) ;;
		*) undo "the stock driver would still be loaded" ;;
		esac
	done
	install -m 644 "$DIR/udev/61-applesmc-battery.rules" "$RULE" || undo "cannot copy the udev rule"
	udevadm control --reload
	# shellcheck disable=SC2086
	boot_images $ALL || undo "cannot rebuild the boot images"
	trap - INT TERM HUP
	if [ -n "$OLD" ]; then
		drop_dkms "$OLD" || say "WARNING: version $OLD is still known to DKMS, but not in use."
	fi
	say "INSTALLED version $VER. Reboot to use it."
}

remove_driver() {
	local v k=
	if [ -e "$SMC/discharge_to" ]; then
		echo 0 > "$SMC/discharge_to" || { fail "charger not re-enabled: nothing removed"; exit 1; }
	fi
	if [ -e "$SMC/charge_limit" ]; then
		echo 100 > "$SMC/charge_limit" || { fail "limit not reset to 100: nothing removed"; exit 1; }
		say "Limit stored in the SMC: $(cat "$SMC/charge_limit")%."
	elif [ "${1:-}" = --keep-limit ]; then
		say "WARNING: the limit stored in the SMC is unchanged and stays active."
	else
		fail "the running driver cannot reset the limit, which would stay active: nothing removed."
		say "Boot a 7.0 kernel that uses this driver and try again, or add --keep-limit."
		exit 1
	fi
	rm -f "$RULE" "$STATE"
	udevadm control --reload
	for v in $(versions); do k="$k $(kernels "$v")"; done
	for v in $(versions); do
		drop_dkms "$v" || { fail "DKMS removal failed"; exit 1; }
	done
	# shellcheck disable=SC2086
	boot_images $k || { fail "driver removed, but still in the boot images: run update-initramfs -u -k all"; exit 1; }
	say "REMOVED. Reboot to go back to the stock driver."
}

case "${1:-}" in
check) check ;;
install|remove)
	[ "$(id -u)" = 0 ] || { echo "Run with sudo."; exit 1; }
	"${1}_driver" "${2:-}" ;;
*) sed -n '2,9p' "$0"; exit 1 ;;
esac
