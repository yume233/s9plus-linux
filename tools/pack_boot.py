#!/usr/bin/env python3
"""Pack a Samsung Galaxy S9+ (SM-G9650) v0 Android boot image from stock template.
Preserves exact header, load addresses, and 15 appended vendor DTBs, without AVB footer.
"""
import gzip
if not __debug__:
    raise SystemExit("Do not disable validation")
import hashlib
import json
from pathlib import Path
import struct
import sys
import zlib


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def appended_dtbs(kernel: bytes) -> tuple[bytes, int]:
    stream = zlib.decompressobj(31)
    stream.decompress(kernel)
    assert stream.eof, "template kernel is not complete gzip"
    tail = stream.unused_data
    assert tail, "template has no appended vendor DTBs"
    pos = count = 0
    while pos < len(tail):
        assert tail[pos:pos + 4] == b"\xd0\x0d\xfe\xed", "invalid appended DTB"
        size = struct.unpack_from(">I", tail, pos + 4)[0]
        assert 40 <= size <= len(tail) - pos, "invalid DTB size"
        pos += size
        count += 1
    return tail, count


def main():
    if len(sys.argv) != 5:
        sys.exit("Usage: pack_boot.py STOCK_BOOT IMAGE RAMDISK OUTPUT")
    template, source, ramdisk, output = map(Path, sys.argv[1:5])
    stock = template.read_bytes()
    assert stock[:8] == b"ANDROID!", "not an Android boot image"
    version = struct.unpack_from("<I", stock, 40)[0]
    assert version == 0, f"expected v0, got {version}"
    page = struct.unpack_from("<I", stock, 36)[0]
    assert page == 4096, f"expected 4096 page size, got {page}"

    old_ksize = struct.unpack_from("<I", stock, 8)[0]
    tail, dtb_count = appended_dtbs(stock[page:page + old_ksize])

    image = source.read_bytes()
    assert image[56:60] == b"ARM\x64", "not an ARM64 Image"
    payload = gzip.compress(image, compresslevel=9, mtime=0) + tail

    initrd = ramdisk.read_bytes()
    assert gzip.decompress(initrd)[:6] in (b"070701", b"070702"), "ramdisk is not gzip newc cpio"

    header = bytearray(stock[:page])
    struct.pack_into("<I", header, 8, len(payload))
    struct.pack_into("<I", header, 16, len(initrd))
    ident = hashlib.sha1()
    for data in (payload, initrd, b"", b""):
        ident.update(data)
        ident.update(struct.pack("<I", len(data)))
    header[576:608] = ident.digest() + bytes(12)

    packed = bytes(header) + payload + bytes(-len(payload) % page)
    packed += initrd + bytes(-len(initrd) % page)
    assert len(packed) <= len(stock), f"packed ({len(packed)}) exceeds boot partition ({len(stock)})"
    # Pad to exact partition size (matching stock zero-padded layout)
    padded = packed + bytes(len(stock) - len(packed))
    with output.open("xb") as dest:
        dest.write(padded)

    info = {
        "output": str(output),
        "bytes": len(padded),
        "used_bytes": len(packed),
        "kernel_payload_bytes": len(payload),
        "ramdisk_bytes": len(initrd),
        "vendor_dtbs": dtb_count,
        "sha256": sha256(padded),
        "image_sha256": sha256(image),
    }
    print(json.dumps(info, indent=2))


if __name__ == "__main__":
    main()
