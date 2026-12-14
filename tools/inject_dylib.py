#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""往 arm64 Mach-O 里插入 LC_LOAD_DYLIB（复用文件头留白，不搬任何 section）

用法:
  python inject_dylib.py --exe Payload/Runner.app/Runner \
      --dylib @executable_path/Frameworks/libgate.dylib [--out Runner.patched]

原理:
  1. 解析 mach_header_64，取出 ncmds / sizeofcmds；
  2. 载入命令区结束于 32+sizeofcmds，第一个 section 的 fileoff（通常是 __TEXT,__text）
     之前是链接器预留的 headerpad —— 只要它够放下一条 dylib 命令，就直接写进去，
     ncmds +1、sizeofcmds +size，其余偏移一律不动（无 section 搬迁，零风险）；
  3. 留白不够才回退到「整体后移 __TEXT 首 section」的重型方案（本包用不上）。
"""

import argparse
import struct
import sys

MH_MAGIC_64 = 0xFEEDFACF
LC_SEGMENT_64 = 0x19
LC_LOAD_DYLIB = 0xC
LC_LOAD_DYLIB_REQ = 0x8000001C
LC_CODE_SIGNATURE = 0x1D
LC_REQ_DYLD = 0x80000000


def align8(n):
    return (n + 7) & ~7


def parse(b):
    magic = struct.unpack("<I", b[:4])[0]
    if magic != MH_MAGIC_64:
        raise SystemExit("不是 arm64/x86_64 的 64 位 Mach-O（magic=%08x）" % magic)
    cputype, cpusub, ftype, ncmds, sizeofcmds, flags, _ = struct.unpack("<iiIIIII", b[4:32])
    cmds = []
    off = 32
    for _i in range(ncmds):
        cmd, cmdsize = struct.unpack("<II", b[off:off + 8])
        cmds.append((off, cmd, cmdsize))
        off += cmdsize
    return dict(cputype=cputype, cpusub=cpusub, ftype=ftype, ncmds=ncmds,
                sizeofcmds=sizeofcmds, flags=flags, cmds=cmds, lc_end=32 + sizeofcmds)


def first_section_fileoff(b, info):
    for off, cmd, cmdsize in info["cmds"]:
        if cmd != LC_SEGMENT_64:
            continue
        segname = b[off + 8:off + 24].rstrip(b"\x00").decode("latin1")
        nsects = struct.unpack("<I", b[off + 64:off + 68])[0]
        if nsects == 0:
            continue
        so = off + 72
        saddr, ssize, sfoff = struct.unpack("<QQI", b[so + 32:so + 52])
        if sfoff > 0:
            return segname, b[so:so + 16].rstrip(b"\x00").decode("latin1"), sfoff
    return None, None, None


def build_cmd(path):
    raw = path.encode("utf-8") + b"\x00"
    size = align8(24 + len(raw))
    cmd = struct.pack("<IIIIII", LC_LOAD_DYLIB_REQ, size, 24, 2, 0x10000, 0x10000)
    body = cmd + raw
    return body + b"\x00" * (size - len(body))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--exe", required=True)
    ap.add_argument("--dylib", required=True, help="dylib 的 install name，如 @executable_path/Frameworks/libgate.dylib")
    ap.add_argument("--out")
    a = ap.parse_args()

    b = bytearray(open(a.exe, "rb").read())
    info = parse(b)
    seg, sect, foff = first_section_fileoff(b, info)
    pad = (foff - info["lc_end"]) if foff else 0
    print("mach-o: ncmds=%d sizeofcmds=%d lc_end=%d first_section=%s,%s @%d pad=%d"
          % (info["ncmds"], info["sizeofcmds"], info["lc_end"], seg, sect, foff or -1, pad))

    # 已经插过就不重复插
    for off, cmd, cmdsize in info["cmds"]:
        if cmd in (LC_LOAD_DYLIB, LC_LOAD_DYLIB_REQ):
            noff = struct.unpack("<I", b[off + 8:off + 12])[0]
            p = bytes(b[off + noff:off + cmdsize]).split(b"\x00")[0].decode("utf-8", "replace")
            if p == a.dylib:
                print("已存在同路径 LC_LOAD_DYLIB，跳过")
                if a.out:
                    open(a.out, "wb").write(bytes(b))
                return

    newcmd = build_cmd(a.dylib)
    if pad < len(newcmd):
        raise SystemExit("headerpad 不够（%d < %d），需走 section 搬迁方案" % (pad, len(newcmd)))

    # 写进留白
    b[info["lc_end"]:info["lc_end"] + len(newcmd)] = newcmd
    struct.pack_into("<I", b, 16, info["ncmds"] + 1)
    struct.pack_into("<I", b, 20, info["sizeofcmds"] + len(newcmd))

    # 回读校验
    info2 = parse(b)
    assert info2["ncmds"] == info["ncmds"] + 1
    last_off, last_cmd, last_size = info2["cmds"][-1]
    noff = struct.unpack("<I", b[last_off + 8:last_off + 12])[0]
    got = bytes(b[last_off + noff:last_off + last_size]).split(b"\x00")[0].decode()
    assert last_cmd == LC_LOAD_DYLIB_REQ and got == a.dylib, (hex(last_cmd), got)
    assert info2["lc_end"] <= foff

    out = a.out or a.exe
    open(out, "wb").write(bytes(b))
    print("injected %s size=%d lc_end=%d (pad left %d) -> %s"
          % (a.dylib, len(newcmd), info2["lc_end"], foff - info2["lc_end"], out))


if __name__ == "__main__":
    main()
