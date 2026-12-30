#!/sbin/sh
# SPDX-License-Identifier: GPL-2.0-only
set -eu
# @VALUES@
fd=$2
zip=$3
case "$fd" in ''|*[!0-9]*) exit 1;; esac
say() { printf 'ui_print %s\nui_print\n' "$1" >"/proc/self/fd/$fd"; }
fail() { say "STOP: $1. Stay in recovery."; exit 1; }
digest() { sha256sum "$1" | cut -d' ' -f1; }
size() { wc -c < "$1" | tr -d ' '; }
say "S9+ Linux $mode | SM-G9650 | experimental"
[ "$loader" != LAB ] || fail "Lab archive, device profile unavailable"
[ "$(getprop ro.product.model)" = SM-G9650 ] || fail "model"
[ "$(getprop ro.product.device)" = star2qltechn ] || fail "codename"
[ "$(getprop ro.bootloader)" = "$loader" ] || fail "bootloader"
[ "$(getprop ro.twrp.version)" = "$twrp" ] || fail "recovery"
grep -Eq '(^| )androidboot[.]em[.]model=SM-G9650( |$)' /proc/cmdline || fail "hardware evidence"
[ "$(cat /sys/class/power_supply/battery/capacity)" -ge 60 ] || fail "battery below 60%"
[ "$(readlink -f "$zip")" = "$zip" ] && [ -f "$zip" ] || fail "noncanonical path"
storage=$(dirname "$zip")
case "$storage" in
    /external_sd)
        grep -Eq '^/dev/block/mmcblk[0-9]+p[0-9]+ /external_sd (exfat|vfat|ext4|fuseblk) ' /proc/mounts || fail "SD mount"
        ;;
    /tmp/s9-install)
        [ "$zip" = /tmp/s9-install/input.zip ] || fail "unexpected USB input"
        grep -q '^tmpfs /tmp tmpfs ' /proc/mounts || fail "not RAM"
        [ "$(df -k "$storage" | awk 'END {print $4}')" -gt 393216 ] || fail "RAM space"
        [ "$(cat "$storage/verified-host-boot")" = "$previous" ] || fail "host backup required"
        ;;
    *) fail "use external SD or host installer";;
esac
for cmd in sha256sum cut wc tr unzip dd sync mktemp grep mount umount tar blkid e2fsck resize2fs; do
    command -v "$cmd" >/dev/null || fail "$cmd missing"
done
boot=/dev/block/sda20
data=/dev/block/sda29
layout() {
    node=$1
    found=no
    for d in /dev/block/by-name /dev/block/bootdevice/by-name /dev/block/platform/*/by-name /dev/block/platform/*/*/by-name; do
        for label in "$2" "$3"; do
            [ -L "$d/$label" ] || continue
            [ "$(readlink -f "$d/$label")" = "$node" ] || fail "ambiguous label"
            found=yes
        done
    done
    [ "$found" = yes ] && [ -b "$node" ] || fail "partition missing"
    sys=/sys/class/block/${node##*/}
    [ "$(cat "$sys/size")" = "$4" ] || fail "size mismatch"
    [ "$(cat "$sys/ro")" = 0 ] || fail "read only"
    for holder in "$sys"/holders/*; do [ ! -e "$holder" ] || fail "device mapper in use"; done
    dev=$(cat "$sys/dev")
    if grep -q " $dev " /proc/self/mountinfo; then fail "partition mounted"; fi
}
layout "$boot" boot BOOT 131072
layout "$data" userdata USERDATA "$sectors"
[ "$(digest "$boot")" = "$previous" ] || fail "unexpected current boot"
[ ! -e "$storage/s9-$previous.img" ] || fail "preserve previous backup first"
[ "$(cat "$storage/s9-confirm.txt")" = "$mode $previous" ] || fail "missing explicit confirmation"
tmp=$(mktemp -d /tmp/s9.XXXXXX)
mounted=no
cleanup() {
    if [ "$mounted" = yes ]; then umount "$tmp/root" || return; fi
    rm -f "$tmp/part" "$tmp/readback"
    rmdir "$tmp/root" "$tmp" 2>/dev/null || true
}
trap cleanup EXIT
mkdir "$tmp/root"
part() {
    unzip -p "$zip" "$1" > "$tmp/part" || fail "unzip $1"
    [ "$(size "$tmp/part")" = "$2" ] && [ "$(digest "$tmp/part")" = "$3" ] || fail "corrupt $1"
}
block() {
    part "$1" "$2" "$3"
    [ "$phase" = write ] || return 0
    say "Writing and verifying $1"
    dd if="$tmp/part" of="$5" bs=1048576 seek="$4" conv=notrunc || fail "write $1"
    sync
    dd if="$5" of="$tmp/readback" bs=1048576 skip="$4" count="$(($2 / 1048576))" || fail "readback"
    [ "$(digest "$tmp/readback")" = "$3" ] || fail "readback $1"
    rm -f "$tmp/readback"
}
payload() {
# @PAYLOAD@
}
phase=check
say "Checking every payload before any partition write"
payload
block boot.img 67108864 "$newboot" 0 "$boot"
if [ "$mode" = UPDATE ]; then
    blkid "$data" | grep -q 'LABEL="s9linux"' || fail "Linux volume"
    mount -t ext4 -o ro,noload "$data" "$tmp/root" || fail "read-only mount"
    mounted=yes
    [ "$(cat "$tmp/root/etc/denial-boot-ready")" = s9linux-v1 ] || fail "unknown system"
    [ ! -e "$tmp/root/usr/lib/modules/$release" ] || fail "module version collision"
    [ "$(readlink -f "$tmp/root/usr/lib/modules")" = "$tmp/root/usr/lib/modules" ] || fail "module path"
    [ "$(df -k "$tmp/root" | awk 'END {print $4}')" -gt 262144 ] || fail "insufficient space"
    umount "$tmp/root" || fail "unmount"
    mounted=no
fi
backup="$storage/s9-$previous.img"
dd if="$boot" of="$backup" bs=1048576 || fail "backup"
sync
[ "$(digest "$backup")" = "$previous" ] || fail "boot backup"
mv "$storage/s9-confirm.txt" "$storage/s9-confirm-$previous.used" || fail "confirmation"
layout "$boot" boot BOOT 131072
layout "$data" userdata USERDATA "$sectors"
[ "$(cat /sys/class/power_supply/battery/capacity)" -ge 60 ] || fail "battery"
phase=write
payload
if [ "$mode" = INSTALL-WIPES-DATA ]; then
    say "Checking and expanding ext4"
    e2fsck -fn "$data" || fail "ext4 check"
    resize2fs "$data" || fail "grow ext4"
    e2fsck -fn "$data" || fail "resized ext4"
    mount -t ext4 -o ro,noload "$data" "$tmp/root" || fail "mount new root"
    mounted=yes
else
    mount -t ext4 -o rw "$data" "$tmp/root" || fail "mount Linux"
    mounted=yes
    tar -xf "$tmp/part" -C "$tmp/root/usr/lib/modules" || fail "install modules"
fi
[ "$(cat "$tmp/root/etc/denial-boot-ready")" = s9linux-v1 ] || fail "marker"
[ -x "$tmp/root/usr/lib/systemd/systemd" ] || fail "init"
[ -s "$tmp/root/usr/lib/modules/$release/modules.dep" ] || fail "modules"
[ -s "$tmp/root/usr/lib/firmware/brcm/brcmfmac4361-pcie.bin" ] || fail "Wi-Fi"
sync
umount "$tmp/root" || fail "unmount"
mounted=no
layout "$boot" boot BOOT 131072
[ "$(digest "$boot")" = "$previous" ] || fail "boot changed"
block boot.img 67108864 "$newboot" 0 "$boot"
say "Readback passed. Keep the off-device backup. Reboot manually."
