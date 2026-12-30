#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
[[ $EUID == 0 && $# == 5 ]] || { echo 'image.sh CLEAN_ROOT MODULE_STAGE FIRMWARE_DIR DEST_DIR NEW_PASSWORD_FILE'; exit 2; }
here=$(dirname "$(realpath "$0")")
r=$(realpath "$1"); modules=$(realpath "$2"); fw=$(realpath "$3"); out=$(realpath -m "$4"); key=$(realpath -m "$5")
[[ "$r" != / && -x "$r/usr/bin/denial-session" && -L "$r/sbin/init" && ! -e "$r/usr/sbin/policy-rc.d" && ! -e "$key" && ! -e "$out" ]]
[[ "$key" != "$r/"* && "$key" != "$out/"* ]]
mkdir "$out"
cd "$r"
[[ ! -e home/mobile && ! -e etc/denial-boot-ready ]]
test ! -s etc/machine-id
test -f "$fw/brcm/brcmfmac4361-pcie.bin"
test -d "$modules/lib/modules/7.4.0+s9"
mkdir -p usr/lib/modules usr/lib/firmware
cp -a "$modules/lib/modules/." usr/lib/modules/
cp -R "$fw/." usr/lib/firmware/
find usr/lib/modules -name build -type l -delete
depmod -b "$r" 7.4.0+s9
install -m755 "$here/usb-login" usr/local/sbin/s9-usb-login
cat > etc/systemd/system/s9-usb.service <<'EOF'
[Unit]
Description=S9 USB serial port
After=sys-kernel-config.mount
Wants=sys-kernel-config.mount
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/s9-usb-login
Restart=on-failure
RestartSec=5
EOF
cat > etc/systemd/system/s9-desktop.service <<'EOF'
[Unit]
Description=Start local touch desktop after authenticated request
Conflicts=getty@tty1.service
After=systemd-user-sessions.service getty@tty1.service
[Service]
User=mobile
PAMName=login
WorkingDirectory=/home/mobile
TTYPath=/dev/tty1
StandardInput=tty-force
StandardOutput=journal
StandardError=journal
TTYReset=yes
TTYVHangup=yes
UtmpIdentifier=tty1
Environment=XDG_SESSION_TYPE=wayland
Environment=DENIAL_SHELL_PROFILE=mobile
ExecStart=/usr/bin/denial-session
[Install]
WantedBy=multi-user.target
EOF
mkdir -p etc/systemd/system/multi-user.target.wants
ln -sf ../s9-usb.service etc/systemd/system/multi-user.target.wants/
test -f usr/lib/systemd/system/serial-getty@.service
mkdir -p etc/systemd/system/getty.target.wants
ln -sf /usr/lib/systemd/system/serial-getty@.service etc/systemd/system/getty.target.wants/serial-getty@ttyGS0.service
ln -sf /usr/lib/systemd/system/NetworkManager.service etc/systemd/system/multi-user.target.wants/NetworkManager.service
ln -sf /usr/lib/systemd/system/systemd-resolved.service etc/systemd/system/sysinit.target.wants/systemd-resolved.service
ln -sf /dev/null etc/systemd/system/bluetooth.service
# Use native shadow tools against a directory prefix without running target binaries.
useradd -P "$r" -m -U -u 1000 -s /bin/bash -G sudo,video,audio,render,input mobile
(umask 077; set -C; openssl rand -hex 12 > "$key")
usermod -P "$r" -p "$(openssl passwd -6 -stdin < "$key")" mobile
sed -i '/^mobile:/s/^\([^:]*:[^:]*:\)[^:]*/\10/' etc/shadow
mkdir -p home/mobile/.config/denial
echo '{"appearance":{"appsRealGlass":false},"power":{"idleDpmsEnabled":false}}' > home/mobile/.config/denial/settings.json
chown -R 1000:1000 home/mobile
echo 'Use sudo systemctl start s9-desktop to start the touchscreen session.' > etc/motd
install -Dm644 "$here/audio/HiFi.conf" usr/share/alsa/ucm2/Qualcomm/sdm845/Samsung-Galaxy-S9-HiFi.conf
mkdir -p usr/share/alsa/ucm2/conf.d/sdm845
printf 'Syntax 4\nSectionUseCase."HiFi" {\n File "/Qualcomm/sdm845/Samsung-Galaxy-S9-HiFi.conf"\n Comment "HiFi"\n}\n' > usr/share/alsa/ucm2/Qualcomm/sdm845/Samsung-Galaxy-S9.conf
ln -sf ../../Qualcomm/sdm845/Samsung-Galaxy-S9.conf "usr/share/alsa/ucm2/conf.d/sdm845/Samsung Galaxy S9.conf"
install -Dm644 "$here/audio/52-speaker.lua" etc/wireplumber/main.lua.d/52-star2qltechn-speaker.lua
install -Dm644 "$here/audio/51-alsa.lua" etc/wireplumber/main.lua.d/51-sdm845-alsa.lua
echo 's9linux-v1' > etc/denial-boot-ready
find var/lib/apt/lists -type f -delete
find var/log -type f -exec truncate -s0 {} +
dpkg-query --admindir="$r/var/lib/dpkg" -W > "$out/packages.tsv"
truncate -s 3072M "$out/root.ext4"
# TWRP 3.7.0_9-0 ships e2fsprogs 1.43.3. Avoid newer host defaults.
mkfs.ext4 -q -F -O ^orphan_file,^metadata_csum_seed -L s9linux -d "$r" "$out/root.ext4"
e2fsck -fn "$out/root.ext4"
