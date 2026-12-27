#!/bin/sh
# Install the driver with DKMS so it is rebuilt on kernel updates and loaded
# at boot. Run as root from the source directory.
set -e
cd "$(dirname "$0")"
VER=$(sed -n 's/^PACKAGE_VERSION="\(.*\)"/\1/p' dkms.conf)

command -v dkms >/dev/null || { echo "dkms is not installed"; exit 1; }

# Build in a scratch copy before touching anything: a source that does not
# compile must leave the installed driver as it is.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp Makefile *.c *.h "$tmp"/
if ! make -C "$tmp" KDIR=/lib/modules/"$(uname -r)"/build >"$tmp"/build.log 2>&1; then
	cat "$tmp"/build.log
	echo "build failed; nothing was changed"
	exit 1
fi

# Unbind first: PipeWire/WirePlumber keep the ALSA device open, which
# otherwise makes rmmod fail.
if lsmod | grep -q '^hd60s '; then
	for i in /sys/bus/usb/drivers/hd60s/*:*; do
		[ -e "$i" ] && basename "$i" > /sys/bus/usb/drivers/hd60s/unbind
	done
	# They close it a moment after the unbind, and hold a reference on the
	# module until then.
	for n in $(seq 1 20); do
		[ "$(cat /sys/module/hd60s/refcnt)" = 0 ] && break
		sleep 0.25
	done
	rmmod hd60s
fi

dkms remove hd60s/"$VER" --all 2>/dev/null || true
rm -rf /usr/src/hd60s-"$VER"
mkdir -p /usr/src/hd60s-"$VER"
cp Makefile dkms.conf *.c *.h LICENSE.txt /usr/src/hd60s-"$VER"/
dkms install hd60s/"$VER"
# udev loads the module by its USB alias. The modules-load.d entry that earlier
# versions wrote also pulled it into host-only initramfs images.
rm -f /etc/modules-load.d/hd60s.conf
modprobe hd60s
dkms status hd60s
