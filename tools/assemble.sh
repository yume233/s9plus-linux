#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# All work takes place on the build host. No adb, raw block targets or flashing.
set -euo pipefail
[[ $# == 5 ]] || { echo "assemble.sh KERNEL_WORK CLEAN_ROOT PRIVATE_INPUTS NEW_OUTPUT PASSWORD_FILE"; exit 2; }
top=$(dirname "$(dirname "$(realpath "$0")")")

work=$(realpath "$1"); root=$(realpath "$2"); src=$(realpath "$3")
out=$(realpath -m "$4"); secret=$(realpath -m "$5")
cd "$top"
b="$work/build"; stage="$work/stage"
if [[ ! -d "$stage" ]]; then stage="$b/stage"; fi
release=$(cat "$b/include/config/kernel.release")
test "$release" = 7.4.0+s9
test -s "$stage/lib/modules/$release/modules.dep"
image="$b/arch/arm64/boot/Image"
dtb="$b/arch/arm64/boot/dts/qcom/sdm845-samsung-star2qltechn.dtb"
mkdir "$out"
umask 022
end=$(printf '0x%x' "$((0x80128000 + $(stat -c %s "$image") - 1))")
"$work/linux/devices/handoff/test" "$dtb" "$src/backups/stock_fdt.dtb" 0x80128000 "$end" > "$out/handoff.log" 2>&1
python3 tools/firmware.py "$src/firmware/perpetua_fw" "$out/firmware"
python3 tools/ramdisk.py "$src/wsl-assets/dual-initramfs/bin/busybox" "$out/init.cpio.gz"
python3 tools/pack_boot.py "$src/backups/boot.img" "$image" "$out/init.cpio.gz" "$out/boot.img" > "$out/boot.json"
bash tools/image.sh "$root" "$stage" "$out/firmware" "$out/system" "$secret"
python3 tools/bundle.py "$out" "$out/boot.img" "$stage/lib/modules/$release" > "$out/SHA256SUMS"
python3 tools/bundle.py "$out" "$out/boot.img" "$stage/lib/modules/$release" --root "$out/system/root.ext4" >> "$out/SHA256SUMS"
cd "$out"
sha256sum boot.img init.cpio.gz system/root.ext4 system/packages.tsv >> SHA256SUMS
sha256sum -c SHA256SUMS
