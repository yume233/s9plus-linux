# s9plus-linux

[简体中文](README.zh-CN.md) · [Build guide](BUILD-RELEASE.md) · [USB installer](USB-INSTALL.md) · [Installer notes](INSTALLER.md) · [Device test log](TWRP-CHECK.md)

Native Linux 7.4 port for the Snapdragon 845 Samsung Galaxy S9+ (**SM-G9650** / `star2qltechn`), plus the scripts I use to build a bootable Ubuntu 24.04 ARM64 + [Denial](https://github.com/denialwm/denial) Mobile image and flash it through TWRP.

This repo only contains source code, kernel patches, DTS/codec files, audio UCM rules, and build/recovery scripts. There are no prebuilt ROMs, vendor firmware blobs, or stock boot images here—you pull those from your own phone.

> **Heads-up:** Only tested on my SM-G9650 Rev14 (China/HK Snapdragon 845). Exynos S9+, smaller S9, and US/Canadian variants are not covered. Do not flash GitHub's source ZIP or a raw kernel `Image` in TWRP, and back up your data before touching partitions—a fresh install replaces `userdata` and `boot`.

## Hardware status

Tested on SM-G9650 Rev14 running `7.4.0+s9` (based on [linux-perpetua](https://github.com/denialwm/linux-perpetua/tree/bdc940b883a5bd2cdf11ffcbb0ca7bb5fea84801)):

| Component | Status | Notes |
| --- | --- | --- |
| Display & touch | Working | 1440×2960 @ 60 Hz, touch, vibration, Adreno 630 Vulkan/Mesa |
| Desktop & IME | Working | Denial Mobile 0.7.14 auto-starts on `tty1`, Simplified Chinese locale/fonts, source-patched `fcitx5` Pinyin |
| USB console | Working | ConfigFS CDC-ACM serial login (`115200 8N1`, works out of the box on Windows `usbser.sys`) |
| Wi-Fi | Working | 5 GHz Wi-Fi via `brcmfmac` + NetworkManager |
| Audio | Working | Stereo speakers (MAX98512) and 3.5 mm jack (switch output manually) |
| Charging | Working | Wired and Qi wireless charging |
| Bluetooth | Disabled | Causes UART lockups right now, masked in systemd |
| Cellular / Camera / Auto-rotate | Not working | No modem/RIL, camera, or sensor rotation yet |

A couple of quirks worth knowing: DPMS idle blanking is disabled by default because waking the panel can tank frame rate, and the boot cmdline currently keeps `nokaslr`. On my older 0.7.12 setup, Docker and Droidloom (Android app container) also ran fine alongside the desktop, though the clean builder here intentionally keeps the base image minimal.

## Repo layout

- `port.patch`, `overlay/`, `kernel.config`, `build.sh` — kernel port (board DTS, MAX98512 codec driver, Wi-Fi/audio/charging fixes)
- `tools/` — Ubuntu 24.04 ARM64 rootfs builder, `fcitx5` Wayland IM patch script, boot/initramfs packer, USB serial gadget setup, and TWRP USB RAM installer
- `recovery/`, `make_check.py`, `tests/` — read-only TWRP layout checker, flash runner, and offline tests

## Building the kernel

Run on a native Linux filesystem (or WSL2 ext4, not `/mnt/c`) with Git, Make, Clang/LLVM + LLD (built with Clang 21.1.8), flex, bison, bc, Perl, Python 3, OpenSSL/libelf headers, pahole, kmod, zstd, and dtc:

```sh
JOBS=4 bash build.sh "$HOME/s9plus-build-01"
```

The target directory must not exist yet. `build.sh` checks out the pinned `linux-perpetua` commit, applies `port.patch`, copies `overlay/`, and builds with `kernel.config`. Outputs land in `build/arch/arm64/boot/` (`Image` + `sdm845-samsung-star2qltechn.dtb`) and `build/stage/lib/modules/`.

To assemble a complete local rootfs, `boot.img`, and flashable package using your own extracted stock boot template and firmware, see [BUILD-RELEASE.md](BUILD-RELEASE.md) and [USB-INSTALL.md](USB-INSTALL.md).

## Read-only TWRP checker

If you have an SM-G9650 with TWRP and just want to inspect partition layout without modifying anything:

```sh
python3 make_check.py
```

This generates `star2qltechn-CHECK-ONLY.zip` (see [recovery/update-binary](recovery/update-binary)). It only checks model/device properties, `by-name` symlinks, and partition sector counts—it never mounts or writes anything. So far I've run it through ADB in TWRP 3.7.0_9-0; flashing directly from the TWRP touchscreen UI is still untested (see [TWRP-CHECK.md](TWRP-CHECK.md)).

## Credits & license

Built on top of Linux, linux-msm, [linux-perpetua](https://github.com/denialwm/linux-perpetua), [Denial](https://github.com/denialwm/denial), and TWRP.

Kernel patches and original scripts in this repository are licensed under [GPL-2.0-only](LICENSE). No proprietary firmware, stock Android images, or GApps are included.
