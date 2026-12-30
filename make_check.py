# SPDX-License-Identifier: GPL-2.0-only
"""Build only the non-flashing recovery layout checker."""
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile, ZipInfo

root = Path(__file__).resolve().parent
out = root / "star2qltechn-CHECK-ONLY.zip"
def entry(name):
    item = ZipInfo("META-INF/com/google/android/" + name)
    item.create_system = 3
    item.external_attr = 0o100755 << 16
    return item

with ZipFile(out, "w") as package:
    data = (root / "recovery/update-binary").read_bytes().replace(b"\r\n", b"\n")
    package.writestr(entry("update-binary"), data)
    package.writestr(entry("updater-script"), b"# Read-only layout check\n")
print(sha256(out.read_bytes()).hexdigest(), out.name)
