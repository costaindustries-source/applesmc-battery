#!/bin/bash
# Runs tools/install.sh with fake commands and directories. Does not touch the system.
cd "$(dirname "$(readlink -f "$0")")/.." || exit 1
failures=0
run() {   # $1 name, $2 fault, $3 action, $4 expected text, $5 installed (yes/no)
	local T out got=no
	T=$(mktemp -d); mkdir -p "$T"/{bin,tools,udev,src,smc,usr,etc,lib,dmi}
	cp udev/61-applesmc-battery.rules "$T/udev/"; cp dkms.conf "$T/"
	cp src/applesmc.c src/Makefile "$T/src/"
	echo MacBookAir7,2 > "$T/dmi/n"; echo 80 > "$T/smc/charge_limit"; echo 0 > "$T/smc/discharge_to"; : > "$T/lib/Makefile"
	sed -e "s|/sys/devices/platform/applesmc.768|$T/smc|" -e "s|/sys/class/dmi/id/product_name|$T/dmi/n|" \
	    -e "s|/usr/src/|$T/usr/|" -e "s|/etc/udev/rules.d/|$T/etc/|" -e "s|/var/lib/upower/|$T/etc/|" \
	    -e "s|/lib/modules/\$K/build/Makefile|$T/lib/Makefile|" -e "s|^export PATH=|export PATH=$T/bin:|" \
	    -e 's|\[ "$(id -u)" = 0 \]|true|' tools/install.sh > "$T/tools/install.sh"
	chmod +x "$T/tools/install.sh"
	cat > "$T/bin/fake" <<F
#!/bin/bash
T=$T; G=$2; n=\$(basename "\$0")
case \$n in
uname) echo 7.0.0-48-generic ;;
dkms) case \$1 in
	status) [ -e \$T/dkms ] && echo x ;;
	add) : > \$T/dkms ;;
	build) [ \$G = build ] && exit 1 ;;
	remove) rm -f \$T/dkms ;;
	esac ;;
modinfo) [ \$G = priority ] && echo /lib/modules/x/kernel/a.ko || echo /lib/modules/x/updates/dkms/a.ko ;;
esac
exit 0
F
	chmod +x "$T/bin/fake"
	for c in uname dkms modinfo udevadm; do ln -s fake "$T/bin/$c"; done
	[ "$3" = remove ] && "$T/tools/install.sh" install > /dev/null 2>&1
	out=$("$T/tools/install.sh" "$3" 2>&1)
	[ -e "$T/dkms" ] && [ -e "$T/etc/61-applesmc-battery.rules" ] && got=yes
	if [ "$5" = no ] && { [ -e "$T/dkms" ] || [ -e "$T/etc/61-applesmc-battery.rules" ] || [ -e "$T/usr/applesmc-battery-0.1" ]; }; then got=leftovers; fi
	[ "$3" = remove ] && [ "$(cat "$T/smc/charge_limit")" != 100 ] && got=limit
	if grep -q "$4" <<< "$out" && [ $got = "$5" ]; then echo "OK      $1"
	else echo "FAIL    $1 ($got)"; echo "$out" | tail -6; failures=$((failures + 1)); fi
	rm -rf "$T"
}
run "successful install"        no       install "INSTALLED"    yes
run "build failure"             build    install "DKMS failed"  no
run "stock driver would win"    priority install "stock driver" no
run "removal"                   no       remove  "REMOVED"      no
echo "failures: $failures"; [ $failures = 0 ]
