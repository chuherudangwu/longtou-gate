#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 libgate.dylib 注入宿主 ipa，输出带卡密门的新 ipa

用法:
  python pack_ipa.py --base 原包.ipa --dylib libgate.dylib --out 输出.ipa
                   [--install-name @executable_path/Frameworks/libgate.dylib]
"""

import argparse
import os
import shutil
import subprocess
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True)
    ap.add_argument("--dylib", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--install-name", default="@executable_path/Frameworks/libgate.dylib")
    ap.add_argument("--workdir", default=None)
    a = ap.parse_args()

    work = a.workdir or os.path.join(os.path.dirname(os.path.abspath(a.out)), "_pack")
    if os.path.isdir(work):
        shutil.rmtree(work)
    os.makedirs(work)

    with zipfile.ZipFile(a.base) as z:
        z.extractall(work)

    payload = os.path.join(work, "Payload")
    app = [d for d in os.listdir(payload) if d.endswith(".app")][0]
    appdir = os.path.join(payload, app)
    exe = os.path.join(appdir, "Runner")
    if not os.path.exists(exe):
        cand = [f for f in os.listdir(appdir)
                if os.path.isfile(os.path.join(appdir, f)) and f != "Info.plist"]
        raise SystemExit("找不到可执行文件，候选: %s" % cand)

    # 宿主里可能残留签名
    for junk in ("_CodeSignature", "embedded.mobileprovision", "CodeResources"):
        p = os.path.join(appdir, junk)
        if os.path.isdir(p):
            shutil.rmtree(p)
        elif os.path.exists(p):
            os.remove(p)

    fw = os.path.join(appdir, "Frameworks")
    os.makedirs(fw, exist_ok=True)
    dst = os.path.join(fw, os.path.basename(a.dylib))
    shutil.copy2(a.dylib, dst)
    os.chmod(dst, 0o755)
    os.chmod(exe, 0o755)

    r = subprocess.run([sys.executable, os.path.join(HERE, "inject_dylib.py"),
                        "--exe", exe, "--dylib", a.install_name],
                       capture_output=True, text=True)
    print(r.stdout.strip())
    if r.returncode != 0:
        print(r.stderr.strip())
        raise SystemExit("注入失败")

    if os.path.exists(a.out):
        os.remove(a.out)
    with zipfile.ZipFile(a.out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for root, dirs, files in os.walk(work):
            for f in files:
                p = os.path.join(root, f)
                z.write(p, os.path.relpath(p, work).replace(os.sep, "/"))
    print("ipa -> %s (%d bytes)" % (a.out, os.path.getsize(a.out)))


if __name__ == "__main__":
    main()
