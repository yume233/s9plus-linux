"""Install an owner-built SM-G9650 package from TWRP RAM. No reboot."""
# SPDX-License-Identifier: GPL-2.0-only
import argparse
import hashlib
from pathlib import Path
import re
import subprocess as sp
import tempfile
from zipfile import ZipFile

RAM = "/tmp/s9-install"
ZIP = RAM + "/input.zip"
META = "META-INF/com/google/android/update-binary"


def require(ok, why):
    if not ok:
        raise RuntimeError(why)


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def inspect(archive):
    with ZipFile(archive) as z:
        require(len(z.namelist()) == len(set(z.namelist())), "duplicate entry")
        runner = z.read(META)
        fields = dict(re.findall(r"^(loader|twrp|sectors|previous|mode|newboot)=([a-zA-Z0-9_+.-]+)$",
                                 runner.decode(), re.M))
        require(fields["mode"] == "INSTALL-WIPES-DATA" and fields["loader"] != "LAB", "private install only")
        require(re.fullmatch("[0-9a-f]{64}", fields["previous"]), "invalid boot hash")
        require(hashlib.sha256(z.read("boot.img")).hexdigest() == fields["newboot"], "invalid boot")
        require(z.testzip() is None, "bad CRC")
    return fields, runner


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("archive", type=Path)
    ap.add_argument("--adb", default="adb")
    ap.add_argument("--rollback", type=Path)
    ap.add_argument("--confirm", help="Without this, only stage files in recovery RAM")
    args = ap.parse_args()
    adb = [args.adb, "-d"]

    def sh(cmd):
        return sp.check_output(adb + ["shell", "-T", cmd], text=True).strip()

    def push(path, remote):
        sp.run(adb + ["push", str(path), remote], check=True)
        require(sh("sha256sum " + remote).split()[0] == digest(path), "RAM transfer mismatch")

    require(args.archive.name == "PRIVATE-INSTALL-WIPES-DATA.zip", "use an owner-built private archive")
    h = digest(args.archive)
    manifest = (args.archive.parent / "SHA256SUMS").read_text().splitlines()
    require(h + "  " + args.archive.name in manifest, "archive hash mismatch")
    f, runner = inspect(args.archive)
    for key, value in {"ro.product.model": "SM-G9650", "ro.product.device": "star2qltechn",
                       "ro.bootloader": f["loader"], "ro.twrp.version": f["twrp"]}.items():
        require(sh("getprop " + key) == value, "profile mismatch: " + key)
    require(sh("cat /sys/class/block/sda29/size") == f["sectors"], "userdata size")
    require(sh("sha256sum /dev/block/sda20").split()[0] == f["previous"], "prior boot")
    require("tmpfs /tmp tmpfs " in sh("cat /proc/mounts"), "TWRP tmpfs missing")
    require(sh("mkdir -p " + RAM + " && readlink -f " + RAM) == RAM, "bad directory")
    require(sh("test ! -L " + ZIP + " && test ! -L " + RAM + "/run && echo ok") == "ok", "unsafe RAM links")
    if sh("sha256sum " + ZIP + " 2>/dev/null | cut -d' ' -f1") != h:
        require(int(sh("df -k /tmp | awk 'END {print $4}'")) * 1024 > args.archive.stat().st_size + 512*1024**2, "RAM space")
        push(args.archive, ZIP)
    with tempfile.TemporaryDirectory() as temp:
        local = Path(temp) / "run"
        local.write_bytes(runner)
        push(local, RAM + "/run")
    require(sh("sh -n " + RAM + "/run && echo ok") == "ok", "recovery shell syntax")
    print("RAM stage verified", flush=True)
    if args.confirm is None:
        return
    require(args.confirm == "ERASE-SM-G9650-" + h[:12], "explicit wipe confirmation required")
    require(args.rollback, "off-device backup required")
    require((args.rollback / "verified.txt").is_file(), "verify your system archive before install")
    verified = (args.rollback / "SHA256SUMS").read_text().splitlines()
    for name in ("boot.img", "system.tar.zst"):
        src = args.rollback / name
        require(src.is_file() and src.stat().st_size > 0, "missing backup")
        actual = digest(src)
        require(actual + "  " + name in verified, "invalid rollback copy")
        if name == "boot.img":
            require(actual == f["previous"], "wrong backup")
    require(sh("cat /sys/class/power_supply/battery/capacity").isdigit() and
            int(sh("cat /sys/class/power_supply/battery/capacity")) >= 60, "battery")
    dev = sh("cat /sys/class/block/sda29/dev")
    require(re.fullmatch(r"[0-9]+:[0-9]+", dev), "bad device")
    for point in ("/sdcard", "/data"):
        mounts = [line.split() for line in sh("cat /proc/self/mountinfo").splitlines()]
        if any(m[2] == dev and m[4] == point for m in mounts):
            require(sh("umount " + point + " && echo ok") == "ok", "cannot unmount " + point)
    require(" " + dev + " " not in sh("cat /proc/self/mountinfo"), "userdata busy")
    with tempfile.TemporaryDirectory() as temp:
        for name, value in [("verified-host-boot", f["previous"]), ("s9-confirm.txt", f["mode"] + " " + f["previous"])]:
            local = Path(temp) / name
            local.write_text(value,encoding="ascii")
            require(sh("test ! -e " + RAM + "/" + name + " && echo ok") == "ok", "stale confirmation")
            push(local, RAM + "/" + name)
    print("Starting verified fresh installation. All userdata will be replaced.", flush=True)
    cmd = ("cd " + RAM + " && set -o pipefail && sh ./run 3 1 " + ZIP +
           " 2>&1 | tee install.log; rc=$?; echo $rc >result; exit $rc")
    sp.run(adb + ["shell", "-T", cmd],check=True)
    require(sh("cat " + RAM + "/result") == "0", "read recovery log")
    require(sh("sha256sum /dev/block/sda20").split()[0] == f["newboot"], "boot readback failed")
    print("Boot verified. Inspect before reboot.")


if __name__ == "__main__":
    main()
