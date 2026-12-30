#!/usr/bin/env python3
"""Squash Qualcomm split MDT + bXX firmware into single ELF .mbn (pil-squasher)."""
import struct
import sys
from pathlib import Path


def squash(mdt_path: Path, out_path: Path):
    mdt = mdt_path.read_bytes()
    assert mdt[:4] == b"\x7fELF", f"Not ELF: {mdt_path}"
    ei_class = mdt[4]
    is_64 = (ei_class == 2)
    if is_64:
        e_phoff, = struct.unpack_from("<Q", mdt, 32)
        e_phentsize, e_phnum = struct.unpack_from("<HH", mdt, 54)
    else:
        e_phoff, = struct.unpack_from("<I", mdt, 28)
        e_phentsize, e_phnum = struct.unpack_from("<HH", mdt, 42)

    stem = mdt_path.with_suffix("")
    # Determine output buffer size
    max_end = len(mdt)
    segs = []
    for i in range(e_phnum):
        off = e_phoff + i * e_phentsize
        if is_64:
            p_type, p_flags, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_align = struct.unpack_from("<IIQQQQQQ", mdt, off)
        else:
            p_type, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_flags, p_align = struct.unpack_from("<IIIIIIII", mdt, off)
        segs.append((i, p_type, p_flags, p_offset, p_filesz))
        if p_filesz > 0:
            max_end = max(max_end, p_offset + p_filesz)

    if max_end > 64 * 1024**2:
        raise ValueError("Unexpected firmware size")
    out = bytearray(max_end)
    out[:len(mdt)] = mdt
    for i, p_type, p_flags, p_offset, p_filesz in segs:
        if p_filesz == 0:
            continue
        bfile = Path(f"{stem}.b{i:02d}")
        if not bfile.exists() and p_offset + p_filesz > len(mdt):
            raise ValueError(f"Missing {bfile.name}")
        if bfile.exists():
            data = bfile.read_bytes()
            assert len(data) == p_filesz, f"{bfile}: len {len(data)} != p_filesz {p_filesz}"
            out[p_offset:p_offset + p_filesz] = data

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(bytes(out))
    print(f"Squashed {mdt_path.name} -> {out_path} ({len(out)} bytes, {e_phnum} phdrs)")


if __name__ == "__main__":
    from shutil import copyfile
    if not __debug__ or len(sys.argv) != 3:
        sys.exit("firmware.py EXTRACTED_VENDOR_TREE NEW_FIRMWARE_DIR")
    src, dest = map(Path, sys.argv[1:])
    dest.mkdir(parents=True)
    board = dest / "qcom/sdm845/Samsung/starqltechn"
    for name in ("ipa_fws", "slpi", "a630_zap"):
        squash(src / "image" / (name+".mdt"), board / (name+".mbn"))
    for name in ("a630_gmu.bin", "a630_sqe.fw"):
        copyfile(src / "vendor_fw" / name, dest / "qcom" / name)
    (dest / "brcm").mkdir()
    for name, ext in [("bcmdhd_sta.bin_b2", "bin"), ("bcmdhd_clm.blob", "clm_blob"),
                      ("nvram.txt_murata_r020_b2", "txt")]:
        copyfile(src / "wifi" / name, dest / "brcm" / ("brcmfmac4361-pcie."+ext))
    for name in ("adsp.mbn", "adspr.jsn", "adspua.jsn"):
        copyfile(src / "audio" / name, board / name)
    for name in ("regulatory.db", "regulatory.db.p7s"):
        copyfile(src / "audio" / name, dest / name)
