#!/bin/bash
# Runs tools/install.sh with fake commands and directories. Does not touch the system.
cd "$(dirname "$(readlink -f "$0")")/.." || exit 1
failures=0
run() {   # $1 name, $2 fault, $3 action, $4 expected text, $5 version in use for each kernel or no, $6 option, $7 old
	local T out k v got=no
	T=$(mktemp -d); mkdir -p "$T"/{bin,tools,udev,src,smc,usr,etc,lib,dmi,st,dk,boot}
	cp udev/61-applesmc-battery.rules "$T/udev/"; cp dkms.conf "$T/"
	cp src/applesmc.c src/Makefile "$T/src/"
	echo MacBookAir7,2 > "$T/dmi/n"; echo 80 > "$T/smc/charge_limit"; echo 0 > "$T/smc/discharge_to"; : > "$T/lib/Makefile"
	sed -e "s|/sys/devices/platform/applesmc.768|$T/smc|" -e "s|/sys/class/dmi/id/product_name|$T/dmi/n|" \
	    -e "s|/usr/src/|$T/usr/|" -e "s|\"/boot/|\"$T/boot/|" -e "s|/var/lib/dkms/\$NAME/|$T/dk/|" -e "s|/etc/udev/rules.d/|$T/etc/|" -e "s|/var/lib/upower/|$T/etc/|" \
	    -e "s|/lib/modules/\$K/build/Makefile|$T/lib/Makefile|" -e "s|^export PATH=|export PATH=$T/bin:|" \
	    -e 's|\[ "$(id -u)" = 0 \]|true|' tools/install.sh > "$T/tools/install.sh"
	chmod +x "$T/tools/install.sh"
	cat > "$T/bin/fake" <<F
#!/bin/bash
T=$T; G=$2; n=\$(basename "\$0")
case \$n in
uname) [ "\$1" = -m ] && echo x86_64 || echo 7.0.0-48-generic ;;
dkms) # state: \$T/st/<version>/<kernel> holds built or installed, \$T/dk/kernel-* the active one
	v=\${2#*/}; k=\${4:-}
	case \$1 in
	status) cd \$T/st || exit
		for d in *; do
			[ -d "\$d" ] || continue; case \$2 in */*) [ "\$d" = "\$v" ] || continue ;; esac
			[ -n "\$(ls \$d)" ] || echo "applesmc-battery/\$d: added"
			for f in \$(ls \$d); do echo "applesmc-battery/\$d, \$f, x86_64: \$(cat \$d/\$f)"; done
		done ;;
	add) mkdir \$T/st/\$v ;;
	build) [ \$G = build ] || [ \$G\$v\$k = build20.2.17.0.0-56-generic ] && exit 1; echo built > \$T/st/\$v/\$k ;;
	install) [ \$G\$v\$k = install20.2.17.0.0-56-generic ] && exit 1
		for o in \$T/st/*/\$k; do echo built > \$o; done
		echo "installed (Original modules exist)" > \$T/st/\$v/\$k; ln -sfn \$v/\$k/x86_64 \$T/dk/kernel-\$k-x86_64 ;;
	remove) for l in \$T/dk/kernel-*; do case \$(readlink \$l) in \$v/*) rm \$l ;; esac; done; rm -r \$T/st/\$v ;;
	esac ;;
update-initramfs) l=\$(readlink \$T/dk/kernel-\$3-x86_64); l=\${l%%/*}
	[ \$G = image ] && [ "\$l" = 0.2.1 ] && exit 1
	echo "\${l:-stock}" > \$T/boot/initrd.img-\$3 ;;
modinfo) [ \$G = priority ] && echo /lib/modules/x/kernel/a.ko || echo /lib/modules/x/updates/dkms/a.ko ;;
esac
exit 0
F
	chmod +x "$T/bin/fake"
	for c in uname dkms modinfo udevadm update-initramfs; do ln -s fake "$T/bin/$c"; done
	for k in 48 56; do echo stock > "$T/boot/initrd.img-7.0.0-$k-generic"; done
	if [ "${7:-}" = old ]; then   # 0.1 installed on two kernels
		mkdir -p "$T/usr/applesmc-battery-0.1" "$T/st/0.1"; : > "$T/etc/61-applesmc-battery.rules"
		for k in 48 56; do echo built > "$T/st/0.1/7.0.0-$k-generic"; "$T/bin/dkms" install applesmc-battery/0.1 -k 7.0.0-$k-generic; echo 0.1 > "$T/boot/initrd.img-7.0.0-$k-generic"; done
	fi
	[ "$3" = remove ] && [ -z "${7:-}" ] && "$T/tools/install.sh" install > /dev/null 2>&1
	case $2 in
	nolimit) rm "$T/smc/charge_limit" ;;               # driver not running
	smc) rm "$T/smc/charge_limit"; mkdir "$T/smc/charge_limit" ;;   # every write fails
	esac
	out=$("$T/tools/install.sh" "$3" ${6:+"$6"} 2>&1)
	# the versions in use, one per kernel, and the rule
	[ -e "$T/etc/61-applesmc-battery.rules" ] && got=$(for l in "$T"/dk/kernel-*; do readlink "$l"; done | sed 's|/.*||' | xargs)
	[ "$5" = no ] && [ -n "$(find "$T"/{st,dk,usr,etc} -mindepth 1)" ] && got=leftovers
	[ "$5" != no ] && [ "$(ls "$T/st")" != "${5%% *}" ] && got="$got, extra versions"
	[ "$5" != no ] && [ "$(ls "$T/usr")" != "applesmc-battery-${5%% *}" ] && got="$got, extra sources"
	for k in 48 56; do   # the boot image must hold the driver in use
		v=$(readlink "$T/dk/kernel-7.0.0-$k-generic-x86_64"); v=${v%%/*}
		[ "$(cat "$T/boot/initrd.img-7.0.0-$k-generic")" = "${v:-stock}" ] || got="$got, old boot image"
	done
	[ "$2$3" = noremove ] && [ "$(cat "$T/smc/charge_limit")" != 100 ] && got=limit
	if grep -q "$4" <<< "$out" && [ "$got" = "$5" ]; then echo "OK      $1"
	else echo "FAIL    $1 ($got)"; echo "$out" | tail -6; failures=$((failures + 1)); fi
	rm -rf "$T"
}
run "successful install"        no       install "INSTALLED"    0.2.1
run "build failure"             build    install "DKMS failed"  no
run "stock driver would win"    priority install "stock driver" no
run "upgrade on both kernels"   no       install "INSTALLED"    "0.2.1 0.2.1" "" old
run "upgrade, build failure"    build    install "0.1 is still" "0.1 0.1" "" old
run "upgrade, second build fails" build2 install "0.1 is still" "0.1 0.1" "" old
run "upgrade, second install fails" install2 install "0.1 is still" "0.1 0.1" "" old
run "upgrade, stock would win"  priority install "0.1 is still" "0.1 0.1" "" old
run "upgrade, boot image fails" image   install "0.1 is still" "0.1 0.1" "" old
run "removal"                   no       remove  "REMOVED"      no
run "removal of an old version" no       remove  "REMOVED"      no "" old
run "removal, limit write fails" smc     remove  "limit not reset" 0.2.1
run "removal, driver not running" nolimit remove "nothing removed" 0.2.1
run "removal, --keep-limit"     nolimit  remove  "REMOVED"      no --keep-limit
echo "failures: $failures"; [ $failures = 0 ]
