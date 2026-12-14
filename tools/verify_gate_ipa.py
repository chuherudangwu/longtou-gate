#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""交付前校验：注入式卡密门 ipa

用法:
  python verify_gate_ipa.py --ipa 输出.ipa --base 原包.ipa
"""

import argparse
import hashlib
import io
import os
import plistlib
import struct
import sys
import zipfile

LC_NAMES = {0xC: "LC_LOAD_DYLIB", 0x8000001C: "LC_LOAD_DYLIB", 0x19: "LC_SEGMENT_64",
            0x1D: "LC_CODE_SIGNATURE", 0x2C: "LC_ENCRYPTION_INFO_64"}
DYLIB_NAME = "@executable_path/Frameworks/libgate.dylib"

ok = 0
bad = []


def chk(cond, label, detail=""):
    global ok
    if cond:
        ok += 1
        print("  [OK] %-52s %s" % (label, detail))
    else:
        bad.append(label)
        print("  [!!] %-52s %s" % (label, detail))


def macho_dylibs(data):
    magic = struct.unpack("<I", data[:4])[0]
    if magic != 0xFEEDFACF:
        return None, []
    cputype, cpusub, ftype, ncmds, sizeofcmds = struct.unpack("<iiIII", data[4:24])
    out = []
    off = 32
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack("<II", data[off:off + 8])
        if cmd in (0xC, 0x8000001C):
            noff = struct.unpack("<I", data[off + 8:off + 12])[0]
            out.append(data[off + noff:off + cmdsize].split(b"\x00")[0].decode("utf-8", "replace"))
        off += cmdsize
    return dict(cputype=cputype, ftype=ftype, ncmds=ncmds, sizeofcmds=sizeofcmds), out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ipa", required=True)
    ap.add_argument("--base", required=True)
    a = ap.parse_args()

    print("\n== 包结构 ==")
    b = open(a.ipa, "rb").read()
    z = zipfile.ZipFile(io.BytesIO(b))
    chk(z.testzip() is None, "zip 完整性", "ok")
    names = z.namelist()
    apps = sorted({n.split("/")[1] for n in names if n.startswith("Payload/") and "/" in n[8:]})
    chk(len(apps) == 1, "Payload 只有一个 .app", apps)
    app = apps[0]
    print("  体积 %d 字节  MD5 %s" % (len(b), hashlib.md5(b).hexdigest()))

    exe = "Payload/%s/Runner" % app
    dylib = "Payload/%s/Frameworks/libgate.dylib" % app
    chk(exe in names, "Runner 存在", exe)
    chk(dylib in names, "Frameworks/libgate.dylib 存在", dylib)

    print("\n== Runner Mach-O ==")
    exe_b = z.read(exe)
    info, dylibs = macho_dylibs(exe_b)
    chk(info is not None, "64 位 Mach-O", info and "ncmds=%d" % info["ncmds"])
    chk(info and info["cputype"] == 0x0100000C, "架构 arm64", hex(info["cputype"]) if info else "")
    chk(DYLIB_NAME in dylibs, "已链接 libgate", str([d for d in dylibs if "libgate" in d]))
    # 宿主自带 Flutter/App/objective_c 三个框架，其内部 _CodeSignature 不会因为
    # 我们在 app 层注入 dylib 而失效（它们自身未被改动），所以只校验 app 层已剥离。
    chk(("Payload/%s/_CodeSignature/CodeResources" % app) not in names,
        "app 层无 _CodeSignature（待重签）")
    nested = sorted({n.split("/_CodeSignature/")[0] for n in names if "_CodeSignature/" in n})
    print("  保留的嵌套签名:", nested or "无")
    chk(not any(n.endswith("embedded.mobileprovision") for n in names), "无 embedded.mobileprovision")
    print("  Runner %d 字节  load 命令 %d 条" % (len(exe_b), info["ncmds"] if info else -1))

    print("\n== libgate.dylib ==")
    dy_b = z.read(dylib)
    di, dylibs2 = macho_dylibs(dy_b)
    chk(di is not None and di["ftype"] == 6, "是 dylib（MH_DYLIB）", str(di and di["ftype"]))
    chk(di and di["cputype"] == 0x0100000C, "架构 arm64", hex(di["cputype"]) if di else "")
    print("  dylib %d 字节  MD5 %s" % (len(dy_b), hashlib.md5(dy_b).hexdigest()))
    for kw in ["VMEfmqOuGuTRWTejOh", "MTRkGb6lMVUgGmBGh1vfQ7qkpRp6WUuz",
               "EC71rF95MPW7XA75N1QIAYka7WuAMNWUTSrhzcSYfZy1hwJ8",
               "123[data]456[key]789", "api2.xbzhan.com", "zd_gate_boot"]:
        chk(kw.encode() in dy_b, "dylib 内含 " + kw[:28], "")
    zh_hit = [k for k in ["卡密验证", "立即验证", "请输入卡密", "刷新公告",
                          "正在获取公告", "暂无公告", "检查更新", "验证您的卡密"]
              if k.encode("utf-8") in dy_b]
    chk(len(zh_hit) >= 5, "dylib 中文 UI 串命中数", "%d/8 %s" % (len(zh_hit), zh_hit))

    print("\n== Info.plist ==")
    pl = plistlib.loads(z.read("Payload/%s/Info.plist" % app))
    base_pl = plistlib.loads(zipfile.ZipFile(a.base).read("Payload/%s/Info.plist" % app))
    for k in ["CFBundleIdentifier", "CFBundleDisplayName", "CFBundleShortVersionString",
              "CFBundleVersion", "MinimumOSVersion"]:
        chk(pl.get(k) == base_pl.get(k), "plist 未变 " + k, str(pl.get(k)))
    chk(pl.get("UIApplicationSceneManifest") == base_pl.get("UIApplicationSceneManifest"),
        "场景配置未动（Flutter 依赖）")

    print("\n== 与源包文件清单差异 ==")
    base_names = set(zipfile.ZipFile(a.base).namelist())
    added = sorted(set(names) - base_names)
    removed = sorted(base_names - set(names))
    print("  新增:", added or "无")
    print("  删除:", removed or "无")
    chk(removed == [], "未删掉任何源文件")

    print("\n== 结果 ===")
    print("  通过 %d 项，异常 %d 项" % (ok, len(bad)))
    if bad:
        print("  异常:", bad)
        sys.exit(1)
    print("  交付前校验全部通过")


if __name__ == "__main__":
    main()
