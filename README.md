# S9+ Linux · SM-G9650

[简体中文](README.zh-CN.md) · [Installer design](INSTALLER.md) · [Upstream kernel](https://github.com/denialwm/linux-perpetua/tree/bdc940b883a5bd2cdf11ffcbb0ca7bb5fea84801)

**Developer preview · Kernel, private image builder and recovery tooling.** There is no public OS installer yet. Neither the GitHub source ZIP nor the checker installs Linux.

This community port boots Linux natively on the Snapdragon 845 Galaxy S9+ (`star2qltechn`). On one SM-G9650 Rev14, the reference system ran Ubuntu 24.04 ARM64 with [Denial](https://github.com/denialwm/denial) Mobile 0.7.12. The kernel ran on the phone itself. Android apps ran separately inside Droidloom.

**Only SM-G9650 is in scope.** The smaller S9, Exynos models, US, Canadian and other S9+ variants are untested and unsupported. Check the exact model before doing anything in recovery.

## What worked on the reference phone

| Area | Observed with Linux 7.4.0+s9 build 11 |
| --- | --- |
| Display and input | 1440 × 2960 at 60 Hz, touch, vibration, Adreno 630 Vulkan |
| Connectivity | 5 GHz Wi-Fi and SSH. No cellular support in this preview. |
| Audio | Both speakers and 3.5 mm headphones. Select the output manually. |
| Power | Wired and Qi charging. Charge thresholds depend on a separate userspace service. |
| Desktop | Mobile Firefox, Chinese input, manual rotation |
| Optional workloads | Docker and Droidloom ran together on the configured reference system. Neither is bundled. |

Bluetooth is disabled after UART freezes. Cameras and automatic rotation are unavailable. Automatic screen blanking was turned off to avoid severe slowdowns after wake. The reference boot arguments disable KASLR. Treat this as development hardware and keep a separate phone for calls.

## Build the kernel

Use a Linux filesystem with Git, Make, Bash, Clang/LLVM and LLD (reference Clang 21.1.8), a host C toolchain, flex, bison, bc, Perl, Python 3, OpenSSL and ELF development headers, pahole, kmod, zstd and dtc. The destination must be new. Run from this checkout.

```sh
JOBS=4 bash build.sh "$HOME/s9plus-build-01"
```

The script checks out [the pinned commit](https://github.com/denialwm/linux-perpetua/commit/bdc940b883a5bd2cdf11ffcbb0ca7bb5fea84801), applies [11 file changes](port.patch), copies [the new board and codec files](overlay/) and uses [the full configuration](kernel.config). Under the destination, look for `build/arch/arm64/boot/Image`, the board DTB under `build/arch/arm64/boot/dts/qcom/` and modules in `build/stage/lib/modules/`. Confirm the kernel release matches the module directory. The small device fragment is supplementary.

**Do not flash Image or the DTB.** A bootable installation also needs compatible boot packaging, an initramfs, a clean root filesystem, device firmware and userspace configuration. The patch was replayed against the baseline and compared with the build tree. A clean archive-based kernel rebuild completed. See [the private build guide](BUILD-RELEASE.md) for the Denial 0.7.14 desktop builder (with auto-started touchscreen session, Windows-compatible USB CDC-ACM serial console, Simplified Chinese locale/fonts and source-patched `fcitx5` Pinyin OSK integration) and hardware test gates. A [fresh SM-G9650 installation](TWRP-CHECK.md) passed write verification, first-boot Denial launch, USB serial login and Chinese input checks on one Rev14 handset; TWRP UI flashing and multi-device qualification remain pending.

## Recovery checker for developers

Run `python3 make_check.py` to produce `star2qltechn-CHECK-ONLY.zip` and its SHA-256. Inspect [the script](recovery/update-binary) first. On an already prepared test device with a working backup and compatible TWRP, select **Install → CHECK-ONLY ZIP**. Do not wipe or format anything. The script expects /sbin/sh, getprop, readlink and sysfs. It only compares recovery properties, partition links and sector counts, and reports recovery and bootloader versions. Recovery builds may report generic properties and fail the check. Stop on a mismatch. Never edit assertions to force a pass.

A pass confirms only the expected names and nonzero sizes. It cannot validate firmware, data backups, bootloader state or install safety. The checker script also ran through ADB on [one TWRP device](TWRP-CHECK.md). ZIP installation via the recovery UI remains untested.

## Reports and credits

Include model, recovery version, kernel release, steps, expected result and the first relevant error. Redact serial numbers, IMEI, MAC addresses, account details and network names. Never attach partition dumps.

Thanks to Linux and linux-msm contributors, [linux-perpetua](https://github.com/denialwm/linux-perpetua), [Denial](https://github.com/denialwm/denial), Team Win and the mobile Linux community. Independent project with no vendor or upstream endorsement.

Kernel changes and original tooling here are distributed under [GPL-2.0-only](LICENSE). Preserve applicable file notices and upstream exceptions. No vendor firmware, stock images, GApps or personal filesystem is included.
