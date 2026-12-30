#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=bdc940b883a5bd2cdf11ffcbb0ca7bb5fea84801
work=${1:?Pass a new, unused build directory on a Linux filesystem}
export KBUILD_BUILD_USER=s9linux KBUILD_BUILD_HOST=builder
mkdir -- "$work"
cd "$work"
out="$PWD/build"
git clone --filter=blob:none --no-checkout https://github.com/denialwm/linux-perpetua.git linux
cd linux
git checkout --detach "$base"
git apply --check "$here/port.patch"
git apply "$here/port.patch"
cp -R "$here/overlay/." .
mkdir "$out"
cp "$here/kernel.config" "$out/.config"
opts=(ARCH=arm64 LLVM=1 LOCALVERSION=+s9 O="$out")
make "${opts[@]}" olddefconfig
grep -qx 'CONFIG_BUILTIN_DTB_NAME="qcom/sdm845-samsung-star2qltechn"' "$out/.config"
grep -qx '# CONFIG_BT_HCIUART is not set' "$out/.config"
make "${opts[@]}" -j"${JOBS:-4}" Image qcom/sdm845-samsung-star2qltechn.dtb modules
make "${opts[@]}" INSTALL_MOD_PATH="$out/stage" INSTALL_MOD_STRIP=1 modules_install
make -s "${opts[@]}" kernelrelease
