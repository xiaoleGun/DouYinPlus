#!/usr/bin/env python3
"""Inspect cryptid/platform and insert LC_LOAD_DYLIB into 64-bit Mach-O or arm64 Fat slices."""

from __future__ import annotations

import argparse
import os
import struct
import sys
from pathlib import Path
from typing import List, Optional, Tuple

MH_MAGIC_64 = 0xFEEDFACF
FAT_MAGIC = 0xCAFEBABE
FAT_CIGAM = 0xBEBAFECA
FAT_MAGIC_64 = 0xCAFEBABF
FAT_CIGAM_64 = 0xBFBAFECA

CPU_TYPE_ARM64 = 0x0100000C
CPU_TYPE_X86_64 = 0x01000007

LC_LOAD_DYLIB = 0x0000000C
LC_CODE_SIGNATURE = 0x0000001D
LC_SEGMENT_64 = 0x00000019
LC_ENCRYPTION_INFO = 0x00000021
LC_ENCRYPTION_INFO_64 = 0x0000002C
LC_BUILD_VERSION = 0x00000032
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_REEXPORT_DYLIB = 0x8000001F
LC_LOAD_UPWARD_DYLIB = 0x80000023

DYLIB_COMMANDS = {
    LC_LOAD_DYLIB,
    LC_LOAD_WEAK_DYLIB,
    LC_REEXPORT_DYLIB,
    LC_LOAD_UPWARD_DYLIB,
}

PLATFORM_NAMES = {
    1: "macOS",
    2: "iOS",
    3: "tvOS",
    4: "watchOS",
    6: "MacCatalyst",
    7: "iOSSimulator",
    11: "visionOS",
}


class MachOError(RuntimeError):
    """Raised when Mach-O parsing or patching cannot proceed safely."""


def _align8(value: int) -> int:
    return (value + 7) & ~7


def _read_cstr(blob: bytes) -> str:
    nul = blob.find(b"\x00")
    if nul != -1:
        blob = blob[:nul]
    return blob.decode("utf-8", errors="replace")


def _find_arm64_slice_range(data: bytes) -> Tuple[int, int, str]:
    if len(data) < 32:
        raise MachOError("File too small to be a Mach-O binary")

    be_magic = struct.unpack_from(">I", data, 0)[0]
    le_magic = struct.unpack_from("<I", data, 0)[0]

    if le_magic == MH_MAGIC_64:
        return 0, len(data), "thin-64"

    if be_magic in (FAT_MAGIC, FAT_MAGIC_64):
        nfat = struct.unpack_from(">I", data, 4)[0]
        is_64 = be_magic == FAT_MAGIC_64
        entry_fmt = ">2I2Q2I" if is_64 else ">5I"
        entry_size = struct.calcsize(entry_fmt)
        off = 8
        for _ in range(nfat):
            fields = struct.unpack_from(entry_fmt, data, off)
            cputype = fields[0]
            slice_off = fields[2]
            slice_size = fields[3]
            if cputype == CPU_TYPE_ARM64:
                return slice_off, slice_size, "fat-arm64"
            off += entry_size
        raise MachOError("Universal Mach-O does not contain an arm64 slice")

    raise MachOError(f"Unsupported Mach-O magic: 0x{le_magic:08x}")


def _parse_macho_64(slice_bytes: bytes) -> dict:
    if len(slice_bytes) < 32:
        raise MachOError("Slice too small for mach_header_64")
    magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved = struct.unpack_from(
        "<8I", slice_bytes, 0
    )
    if magic != MH_MAGIC_64:
        raise MachOError(f"Selected slice is not 64-bit little-endian Mach-O (magic=0x{magic:08x})")
    if 32 + sizeofcmds > len(slice_bytes):
        raise MachOError("Load commands extend past end of Mach-O slice")

    commands: List[Tuple[int, int, int]] = []  # (offset, cmd, cmdsize)
    dylibs: List[str] = []
    cryptid: Optional[int] = None
    platforms: List[str] = []
    min_section_off = len(slice_bytes)

    cursor = 32
    for _ in range(ncmds):
        if cursor + 8 > 32 + sizeofcmds:
            raise MachOError("Truncated load command table")
        cmd, cmdsize = struct.unpack_from("<2I", slice_bytes, cursor)
        if cmdsize < 8 or cursor + cmdsize > 32 + sizeofcmds:
            raise MachOError(f"Invalid load command size {cmdsize} at offset {cursor}")
        commands.append((cursor, cmd, cmdsize))

        if cmd in DYLIB_COMMANDS and cmdsize >= 24:
            name_off = struct.unpack_from("<I", slice_bytes, cursor + 8)[0]
            if 24 <= name_off < cmdsize:
                dylibs.append(_read_cstr(slice_bytes[cursor + name_off : cursor + cmdsize]))
        elif cmd == LC_ENCRYPTION_INFO_64 and cmdsize >= 24:
            _, _, _, _, cid, _ = struct.unpack_from("<6I", slice_bytes, cursor)
            cryptid = cid
        elif cmd == LC_ENCRYPTION_INFO and cmdsize >= 20:
            _, _, _, _, cid = struct.unpack_from("<5I", slice_bytes, cursor)
            cryptid = cid
        elif cmd == LC_BUILD_VERSION and cmdsize >= 24:
            _, _, platform, minos, sdk, _ = struct.unpack_from("<6I", slice_bytes, cursor)
            pname = PLATFORM_NAMES.get(platform, f"platform({platform})")
            minos_str = f"{(minos >> 16) & 0xFFFF}.{(minos >> 8) & 0xFF}.{minos & 0xFF}"
            platforms.append(f"{pname}>={minos_str}")
        elif cmd == LC_SEGMENT_64 and cmdsize >= 72:
            segname = _read_cstr(slice_bytes[cursor + 8 : cursor + 24])
            _, _, _, _, _, fileoff, filesize, _, _, nsects, _ = struct.unpack_from(
                "<2I16s4Q4I", slice_bytes, cursor
            )
            if segname != "__TEXT" and fileoff > 0 and filesize > 0:
                min_section_off = min(min_section_off, fileoff)
            sect_off = cursor + 72
            for _s in range(nsects):
                if sect_off + 80 > cursor + cmdsize:
                    break
                # section_64: sectname[16], segname[16], addr(Q), size(Q), offset(I)...
                sect_size, sect_fileoff = struct.unpack_from("<QI", slice_bytes, sect_off + 40)
                if sect_size > 0 and sect_fileoff > 0:
                    min_section_off = min(min_section_off, sect_fileoff)
                sect_off += 80

        cursor += cmdsize

    return {
        "cputype": cputype,
        "cpusubtype": cpusubtype,
        "filetype": filetype,
        "ncmds": ncmds,
        "sizeofcmds": sizeofcmds,
        "commands": commands,
        "dylibs": dylibs,
        "cryptid": 0 if cryptid is None else cryptid,
        "has_encryption_cmd": cryptid is not None,
        "platforms": platforms,
        "min_section_off": min_section_off,
    }


def inspect_binary(path: Path) -> int:
    data = path.read_bytes()
    slice_off, slice_size, kind = _find_arm64_slice_range(data)
    info = _parse_macho_64(data[slice_off : slice_off + slice_size])
    plat = ", ".join(info["platforms"]) if info["platforms"] else "unknown"
    arch = "arm64" if info["cputype"] == CPU_TYPE_ARM64 else f"0x{info['cputype']:x}"
    print(
        f"{path}: kind={kind} arch={arch} platform={plat} "
        f"cryptid={info['cryptid']} dylibs={len(info['dylibs'])}"
    )
    if info["cryptid"] != 0:
        print(
            f"ERROR: {path} is FairPlay encrypted (cryptid={info['cryptid']}). "
            "Decrypt the IPA on a jailbroken/trollstore device first.",
            file=sys.stderr,
        )
        return 2
    return 0


def insert_dylib(src_path: Path, dst_path: Path, dylib_path: str, weak: bool) -> int:
    raw = bytearray(src_path.read_bytes())
    slice_off, slice_size, kind = _find_arm64_slice_range(raw)
    slice_buf = bytearray(raw[slice_off : slice_off + slice_size])
    info = _parse_macho_64(slice_buf)

    if info["cryptid"] != 0:
        raise MachOError(
            f"{src_path} is FairPlay encrypted (cryptid={info['cryptid']}); cannot patch"
        )

    if dylib_path in info["dylibs"]:
        print(f"Already links {dylib_path}: {src_path}")
        if src_path != dst_path:
            dst_path.write_bytes(raw)
        return 0

    str_bytes = dylib_path.encode("utf-8") + b"\x00"
    cmd_size = _align8(24 + len(str_bytes))
    cmd_type = LC_LOAD_WEAK_DYLIB if weak else LC_LOAD_DYLIB
    dylib_cmd = (
        struct.pack("<6I", cmd_type, cmd_size, 24, 2, 0x00010000, 0x00010000)
        + str_bytes.ljust(cmd_size - 24, b"\x00")
    )

    cmds_end = 32 + info["sizeofcmds"]
    free_space = info["min_section_off"] - cmds_end
    if free_space < cmd_size:
        raise MachOError(
            f"Insufficient Mach-O header padding in {src_path} ({kind}): "
            f"need {cmd_size} bytes, only {free_space} bytes available before offset 0x{info['min_section_off']:x}"
        )

    commands = info["commands"]
    if commands and commands[-1][1] == LC_CODE_SIGNATURE:
        sig_off, _, sig_size = commands[-1]
        sig_bytes = bytes(slice_buf[sig_off : sig_off + sig_size])
        slice_buf[sig_off : sig_off + cmd_size] = dylib_cmd
        slice_buf[sig_off + cmd_size : sig_off + cmd_size + sig_size] = sig_bytes
    else:
        slice_buf[cmds_end : cmds_end + cmd_size] = dylib_cmd

    new_ncmds = info["ncmds"] + 1
    new_sizeofcmds = info["sizeofcmds"] + cmd_size
    struct.pack_into("<2I", slice_buf, 16, new_ncmds, new_sizeofcmds)

    raw[slice_off : slice_off + slice_size] = slice_buf
    tmp_path = dst_path.with_suffix(dst_path.suffix + ".tmp")
    tmp_path.write_bytes(raw)
    if src_path == dst_path:
        st = src_path.stat()
        os.chmod(tmp_path, st.st_mode)
    os.replace(tmp_path, dst_path)
    print(f"Inserted {dylib_path} into {dst_path} ({kind}, cmdsize={cmd_size})")
    return 0


def main(argv: List[str]) -> int:
    parser = argparse.ArgumentParser(description="Check cryptid or insert LC_LOAD_DYLIB into Mach-O")
    parser.add_argument("binary", help="Path to Mach-O executable or dynamic library")
    parser.add_argument("dylib", nargs="?", help="Install name to inject (e.g. @rpath/DYPlus.dylib)")
    parser.add_argument("--check", action="store_true", help="Inspect binary architecture and cryptid only")
    parser.add_argument("--weak", action="store_true", help="Use LC_LOAD_WEAK_DYLIB instead of LC_LOAD_DYLIB")
    parser.add_argument("--inplace", action="store_true", help="Modify input file in-place (default when -o omitted)")
    parser.add_argument("-o", "--output", help="Write patched binary to output path instead of modifying in-place")
    args = parser.parse_args(argv)

    target = Path(args.binary)
    if not target.is_file():
        print(f"ERROR: file not found: {target}", file=sys.stderr)
        return 1

    try:
        if args.check:
            return inspect_binary(target)
        if not args.dylib:
            parser.error("dylib path is required unless --check is set")
        out_path = Path(args.output) if args.output else target
        return insert_dylib(target, out_path, args.dylib, weak=args.weak)
    except MachOError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
