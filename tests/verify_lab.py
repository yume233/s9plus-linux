"""Validate private LAB payloads without running any write-enabled installer."""
import hashlib
from pathlib import Path
import subprocess
import sys
from zipfile import ZipFile
from io import BytesIO
import tarfile
import zlib

if not __debug__:
    raise SystemExit("Enable assertions")
base = Path(sys.argv[1])
boot = (base/"boot.img").read_bytes()
kernel = zlib.decompress(boot[4096:],31)
assert b"samsung,star2qltechn\0" in kernel
assert b"Linux version 7.4.0+s9 " in kernel
for op in ["INSTALL-WIPES-DATA", "UPDATE"]:
    with ZipFile(base/f"LAB-LOCKED-{op}.zip") as z:
        sh = z.read("META-INF/com/google/android/update-binary")
        assert b"loader=LAB\n" in sh and b"@PAYLOAD@" not in sh
        subprocess.run(["sh","-n"],input=sh,check=True)
        check = subprocess.run(["sh","-s","--","3","1","dummy"],input=sh,capture_output=True)
        assert check.returncode == 1 and b"Lab archive" in check.stdout
        assert z.read("boot.img")==boot
        assert hashlib.sha256(boot).hexdigest().encode() in sh
        if op=="UPDATE":
            data=z.read("modules.tar")
            assert hashlib.sha256(data).hexdigest().encode() in sh
            with tarfile.open(fileobj=BytesIO(data)) as tar:
                assert "7.4.0+s9/modules.dep" in tar.getnames()
                assert all(f.name.startswith("7.4.0+s9/") and not f.issym() and ".." not in Path(f.name).parts for f in tar)
                print(sum(n.endswith(".ko.zst") for n in tar.getnames()),"modules")
        else:
            with (base/"system/root.ext4").open("rb") as raw:
                for offset in range(0,3072,64):
                    data = z.read(f"root/{offset:04}")
                    assert data==raw.read(64*1024**2)
                    assert hashlib.sha256(data).hexdigest().encode() in sh
                assert not raw.read(1)
        print(op,"payload and lock verified")
