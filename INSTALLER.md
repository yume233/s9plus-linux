# Recovery installer design · proposed, untested

The checker and [private builder](BUILD-RELEASE.md) are available. INSTALL and UPDATE default to lab archives that refuse device access. Signing and real-device qualification remain pending. Do not use the development boot image as a public release. The reference system mounts an ext4 root on userdata and checks for /etc/denial-boot-ready and /sbin/init. A boot image alone cannot convert Android into Linux.

| Package | Audience | Intended changes |
| --- | --- | --- |
| CHECK-ONLY | Developers with existing recovery | Print layout information only |
| INSTALL-WIPES-DATA | First installation on a backed-up spare phone | Replace userdata and boot. Erases Android apps, photos and internal storage. |
| UPDATE | Verified existing Linux installations | Stage matching modules, check free space, replace boot last. No format. |

## Proposed release contract

1. A desktop builder verifies a signed release manifest and hashes, imports the owner's compatible stock boot template and firmware locally, and builds a clean ARM64 filesystem. Never distribute the development phone's userdata. Generate unique accounts, machine ID and SSH keys at first boot. Disable unauthenticated USB shells, autologin and remote access by default.
2. Package a recovery runner, a signed manifest for published inputs, local payload hashes and lengths, target model, supported bootloader and recovery builds, allowed partition sizes, required free space, kernel release and rootfs schema. Local outputs need their own checksums. Never present them as maintainer-signed.
3. Store the package and verified off-device backups outside userdata. Prefer removable storage after testing that recovery can read it throughout the operation. Abort if the package, staging or backup path resolves to the partition being replaced. Reject unsupported encryption, unexpected mounts, symlinks, ambiguous labels, missing tools, low battery or unknown hardware. Require independent hardware evidence beyond recovery properties. Never select a target by raw number alone.
4. Verify all payloads before writing. Require a separate explicit wipe confirmation for first install. If the recovery cannot safely collect confirmation, use a desktop confirmation step before creating the destructive package. Never switch UPDATE to INSTALL on error.
5. Check boot image bounds, device-tree handoff and module compatibility. For a fresh install, create and validate the ext4 filesystem and required firmware, init, modules and marker first. For updates, preserve the previous module set and reject same-release module collisions. Write boot last. Read back and verify the exact written lengths, sync and report results. On failure stop in recovery without rebooting. Recovery, DTBO, vbmeta, EFS, radio and calibration partitions are outside the write set.
6. Test recovery from interruption before release. Restoring boot alone cannot recover erased userdata. Restore matching boot and data from the same device using a verified recovery procedure. A stock reinstall may restore the OS while personal data remains lost.

## Acceptance tests

Record hardware revision, storage size, firmware and TWRP version. Test a clean install, first boot offline, module loading, Wi-Fi, audio, charging and reboot. Exercise upgrade and rollback. Negative cases include the wrong model, swapped labels, truncated archives, corrupt chunks, stale modules, insufficient space and missing external storage. Simulate interruption in disposable fixtures before testing on a spare device. Publish the exact passing matrix and remaining limitations with each release.

Recovery protocol reference: [Team Win installer](https://github.com/TeamWin/android_bootable_recovery/blob/android-12.1/twrpinstall/twinstall.cpp).
