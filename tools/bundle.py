"""Build local TWRP archives. With no prequalified profile both stop on entry."""
# SPDX-License-Identifier: GPL-2.0-only
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
import argparse
import json
import re
import tarfile
import io

M = 1024**2
BASE = Path(__file__).resolve().parents[1]
META = "META-INF/com/google/android/"


def checked(condition, msg):
    if not condition:
        raise ValueError(msg)


def profile(path):
    if not path:
        return dict(loader="LAB", twrp="unverified", sectors=0, previous="unverified")
    p = json.loads(path.read_text())
    checked(set(p) == {"loader", "twrp", "sectors", "previous"}, "profile keys")
    checked(re.fullmatch(r"G9650[A-Za-z0-9]{4,24}", p["loader"]), "bootloader")
    checked(re.fullmatch(r"[0-9][A-Za-z0-9._+-]{2,48}", p["twrp"]), "TWRP")
    checked(type(p["sectors"]) is int and 16*1024**2 < p["sectors"] < 1024**3, "sectors")
    checked(re.fullmatch("[a-f0-9]{64}", p["previous"]), "current boot hash")
    return p


def modules(directory):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w", format=tarfile.GNU_FORMAT) as tar:
        for f in sorted(directory.rglob("*")):
            if f.name == "build" and f.is_symlink():
                continue
            checked(not f.is_symlink() and (f.is_file() or f.is_dir()), "unsafe module")
            checked(re.fullmatch(r"[A-Za-z0-9._+/-]+", f.relative_to(directory.parent).as_posix()), "module path")
            tar.add(f, arcname=f.relative_to(directory.parent), recursive=False)
    return buf.getvalue()


def make(out, boot, directory, root=None, device=None):
    values = profile(device)
    mode = "INSTALL-WIPES-DATA" if root else "UPDATE"
    release = directory.name
    checked(re.fullmatch(r"7\.4\.0\+s9[A-Za-z0-9._+-]*", release), "kernel release")
    checked((directory / "modules.dep").stat().st_size, "module metadata")
    image = boot.read_bytes()
    checked(len(image) == 64*M and image.startswith(b"ANDROID!"), "boot format")
    import zlib
    kernel = zlib.decompress(image[4096:], 31)
    checked(b"Linux version " + release.encode() + b" " in kernel, "kernel/module mismatch")
    checked(b"samsung,star2qltechn\0" in kernel, "missing board")
    values.update(mode=mode, release=release, newboot=sha256(image).hexdigest())
    if root:
        checked(root.stat().st_size == 3072*M, "expected 3 GiB ext4")
        with root.open("rb") as f:
            f.seek(1024+56)
            checked(f.read(2) == b"\x53\xef", "ext4 magic")
            if device:
                f.seek(1024+92)
                compat = int.from_bytes(f.read(4), "little")
                incompat = int.from_bytes(f.read(4), "little")
                checked(not (compat & 0x1000 or incompat & 0x2000), "Rebuild ext4 for legacy TWRP")
            f.seek(1024+120)
            checked(f.read(16).rstrip(b"\0") == b"s9linux", "filesystem label")
    dest = out / (("LAB-LOCKED-" if not device else "PRIVATE-") + mode + ".zip")
    commands = []
    with ZipFile(dest, "x", ZIP_DEFLATED, compresslevel=3) as z:
        z.writestr("boot.img", image)
        if root:
            with root.open("rb") as f:
                for offset in range(0, 3072, 64):
                    data = f.read(64*M)
                    checked(len(data) == 64*M, "short read")
                    name = f"root/{offset:04}"
                    z.writestr(name, data)
                    commands.append(f'    block {name} {len(data)} {sha256(data).hexdigest()} {offset} "$data"')
        else:
            data = modules(directory)
            checked(len(data) < 64*M, "module archive too large")
            z.writestr("modules.tar", data)
            commands.append(f"    part modules.tar {len(data)} {sha256(data).hexdigest()}")
        runner = (BASE / "recovery/runner.sh").read_text()
        settings = "\n".join(f"{key}={val}" for key, val in values.items())
        runner = runner.replace("# @VALUES@", settings).replace("# @PAYLOAD@", "\n".join(commands))
        entry = ZipInfo(META+"update-binary")
        entry.create_system = 3
        entry.external_attr = 0o100755 << 16
        z.writestr(entry, runner)
        z.writestr(META+"updater-script", "# SM-G9650 only\n")
    checked(dest.stat().st_size < 2048*M, "archive too large")
    with ZipFile(dest) as z:
        checked(z.testzip() is None, "CRC")
    with dest.open("rb") as src:
        h = sha256()
        for chunk in iter(lambda: src.read(M), b""):
            h.update(chunk)
    print(h.hexdigest(), dest.name, sep="  ", flush=True)


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("output", type=Path)
    ap.add_argument("boot", type=Path)
    ap.add_argument("modules", type=Path)
    ap.add_argument("--root", type=Path)
    ap.add_argument("--profile", type=Path)
    args = ap.parse_args()
    make(args.output, args.boot, args.modules, args.root, args.profile)
