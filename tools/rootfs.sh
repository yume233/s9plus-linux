#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
[[ $EUID == 0 && $# == 3 ]] || { echo "rootfs.sh NEW_DIR CACHE STATIC_QEMU"; exit 2; }
here=$(dirname "$(realpath "$0")")
r=$(realpath -m "$1"); cache=$(realpath "$2"); qemu=$(realpath "$3")
mkdir "$r"
cd "$cache"
sha256sum -c <<'HASH'
a91d5a93010193712d346d761372b7c9db6dfcf093893161c64ca107f05914f2  base-arm64.tar.gz
702e1243b20844c034a23b5f6285c4acd55f11e0a5827f8446e0516632549bbb  denial-flutter-engine_0.7.14-1_arm64.deb
d59c0efa6c1a758b9e551ea13bece36ad19c77a4d17031bf9fe02980ed4e4418  denial_0.7.14-1_arm64.deb
HASH
tar xzf base-arm64.tar.gz -C "$r"
cp denial{_,-flutter-engine_}0.7.14-1_arm64.deb "$r/tmp/"
install -m 755 "$here/patch_fcitx5_waylandim.sh" "$r/tmp/patch_fcitx5_waylandim.sh"
cd "$r"
rm -f etc/resolv.conf
cp /etc/resolv.conf etc/
mkdir -p etc/ssl/certs
cp /etc/ssl/certs/ca-certificates.crt etc/ssl/certs/
: > etc/apt/sources.list
cat > etc/apt/sources.list.d/ubuntu.sources <<EOF
Types: deb
URIs: https://ports.ubuntu.com/ubuntu-ports
Suites: noble noble-updates noble-security
Components: main universe
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF
printf '#!/bin/sh\nexit 101\n' > usr/sbin/policy-rc.d
chmod 755 usr/sbin/policy-rc.d
reg=/proc/sys/fs/binfmt_misc
tag=s9build$$
if ! chroot . /bin/true 2>/dev/null; then
  printf '%s' ":$tag:M::\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\xb7\x00:\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:$qemu:F" > "$reg/register"
  trap 'echo -1 > "$reg/$tag"' EXIT
fi
unshare -m --propagation private bash -e <<'HOST'
mount -t proc proc proc
mount -t tmpfs tmpfs dev
for f in null zero random urandom tty; do touch dev/$f; mount --bind /dev/$f dev/$f; done
mkdir dev/pts dev/shm
mount -t devpts -o newinstance devpts dev/pts
ln -s pts/ptmx dev/ptmx
ln -s /proc/self/fd dev/fd
chroot . /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LANG=C DEBIAN_FRONTEND=noninteractive /bin/sh -e <<'ARM'
dpkg --print-architecture
apt-get -o Acquire::Languages=none -o Acquire::Retries=3 update --error-on=any
apt-get -y --no-install-recommends -o Acquire::Retries=3 install /tmp/denial*.deb systemd-sysv udev dbus-user-session sudo kmod ca-certificates file e2fsprogs network-manager wpasupplicant iproute2 seatd foot mesa-vulkan-drivers libgl1-mesa-dri pipewire-audio wireplumber alsa-ucm-conf alsa-utils fonts-dejavu-core fonts-noto-cjk locales language-pack-zh-hans fcitx5 fcitx5-pinyin fcitx5-modules fcitx5-frontend-gtk3 fcitx5-frontend-gtk4 fcitx5-frontend-qt5 systemd-resolved systemd-timesyncd
sed -i -E 's/^# *(en_US\.UTF-8|zh_CN\.UTF-8)/\1/' /etc/locale.gen
locale-gen
printf 'LANG=zh_CN.UTF-8\nLANGUAGE=zh_CN:zh:en_US:en\n' > /etc/default/locale
printf 'Asia/Shanghai\n' > /etc/timezone
ln -snf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime
mkdir -p /etc/fonts
cat > /etc/fonts/local.conf <<'FONTCONF'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
  <alias>
    <family>sans-serif</family>
    <prefer>
      <family>Noto Sans CJK SC</family>
      <family>DejaVu Sans</family>
    </prefer>
  </alias>
  <alias>
    <family>serif</family>
    <prefer>
      <family>Noto Serif CJK SC</family>
      <family>DejaVu Serif</family>
    </prefer>
  </alias>
  <alias>
    <family>monospace</family>
    <prefer>
      <family>DejaVu Sans Mono</family>
      <family>Noto Sans Mono CJK SC</family>
    </prefer>
  </alias>
</fontconfig>
FONTCONF
fc-cache -f
/bin/sh /tmp/patch_fcitx5_waylandim.sh
# Check installed assets only. No GPU is available under QEMU.
DENIAL_DRM_DEVICE=/dev/null DENIAL_SHELL_PROFILE=mobile denial-session --check
apt-get clean
dpkg --audit
ARM
HOST
rm -f usr/sbin/policy-rc.d tmp/denial*.deb tmp/patch_fcitx5_waylandim.sh etc/resolv.conf var/lib/dbus/machine-id var/lib/systemd/random-seed
ln -s /run/systemd/resolve/stub-resolv.conf etc/resolv.conf
: > etc/machine-id
echo star2qltechn > etc/hostname
mkdir -p etc/netplan
printf "network:\n  version: 2\n  renderer: NetworkManager\n" > etc/netplan/01-s9.yaml
chmod 600 etc/netplan/01-s9.yaml
printf '127.0.0.1 localhost\n127.0.1.1 star2qltechn\n' > etc/hosts
echo 'LABEL=s9linux / ext4 defaults,noatime,errors=remount-ro 0 1' > etc/fstab
test -x usr/lib/systemd/systemd
test -x usr/bin/denial-session
echo ROOTFS_READY
