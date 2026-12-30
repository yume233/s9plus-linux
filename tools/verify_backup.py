"""Read a complete GNU tar/zstd Linux rollback archive without extracting it."""
# SPDX-License-Identifier: GPL-2.0-only
import hashlib
from pathlib import Path, PurePosixPath
import sys
import tarfile
import zstandard

if not __debug__ or len(sys.argv) != 2:
    sys.exit("verify_backup.py ROLLBACK_DIRECTORY (requires zstandard)")
p = Path(sys.argv[1])
manifest = (p/'SHA256SUMS').read_text().splitlines()
for name in ('boot.img', 'system.tar.zst'):
    with (p/name).open('rb') as stream:
        checksum = hashlib.file_digest(stream, "sha256").hexdigest()
    if checksum + "  " + name not in manifest:
        sys.exit("Hash mismatch: " + name)
required={'etc/denial-boot-ready','usr/lib/systemd/systemd','etc/passwd','usr/bin/denial-session','home'}
count=0
size=0
with (p/'system.tar.zst').open('rb') as fp,zstandard.ZstdDecompressor().stream_reader(fp) as s:
 with tarfile.open(fileobj=s,mode='r|',bufsize=1024*1024) as tar:
  for item in tar:
   n=item.name.removeprefix('./')
   assert not n.startswith('/') and '..' not in PurePosixPath(n).parts
   required.discard(n)
   count+=1;size+=item.size
   tar.members.clear()
 while s.read(1024*1024): pass
print('Entries',count,'logical bytes',size,'missing',required)
assert not required and count>10000
(p/'verified.txt').write_text(f'Entries: {count}, logical bytes: {size}. Zstd and tar verified.\n')
