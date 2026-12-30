# SPDX-License-Identifier: GPL-2.0-only
import gzip
import hashlib
import sys
from pathlib import Path

busy = Path(sys.argv[1]).read_bytes()
if hashlib.sha256(busy).hexdigest() != "4f4db88a0875e654b472f4e4c40078c64ff9d8eee484501fc2f314619b1b2971":
    raise SystemExit("Unexpected ARM64 BusyBox")
archive = bytearray()

def add(name, mode, data=b""):
    fields = [len(archive)+1, mode, 0, 0, 1, 0, len(data), 0, 0, 0, 0, len(name)+1, 0]
    archive.extend(("070701" + "".join(f"{v:08x}" for v in fields) + name + "\0").encode())
    archive.extend(bytes(-len(archive) % 4))
    archive.extend(data)
    archive.extend(bytes(-len(archive) % 4))

for directory in ("bin", "dev", "proc", "sys", "newroot"):
    add(directory, 0o40755)
add("bin/busybox", 0o100755, busy)
for app in "sh mount grep blkid switch_root uname sleep cat mkdir ln umount sync".split():
    add("bin/"+app, 0o120777, b"busybox")
add("usb-login", 0o100755, Path(__file__).with_name("usb-login").read_bytes())
add("init", 0o100755, Path(__file__).with_name("init").read_bytes())
add("TRAILER!!!", 0)
with open(sys.argv[2], "xb") as f:
    f.write(gzip.compress(archive, mtime=0))
