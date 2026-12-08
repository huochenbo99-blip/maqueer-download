"""把下载页和 APK 打成 Netlify Drop 可用的 zip。

用法：
    python tool/make_download_zip.py

输出：
    docs/download.zip

之后打开 https://app.netlify.com/drop，把 zip 拖进去，即可得到一个公网网址。
"""

from __future__ import annotations

import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "docs" / "download"
OUT = ROOT / "docs" / "download.zip"

FILES = [
    "index.html",
    "version.json",
    "privacy.html",
    "SHA256SUMS.txt",
]

APKS = [
    "麻雀儿-arm64.apk",
    "麻雀儿.apk",
]


def main() -> int:
    missing = [str(SRC / f) for f in FILES if not (SRC / f).exists()]
    missing += [str(ROOT / f) for f in APKS if not (ROOT / f).exists()]
    if missing:
        print("缺少文件：")
        for m in missing:
            print("  ", m)
        return 1

    OUT.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED) as z:
        for name in FILES:
            z.write(SRC / name, name)
        for name in APKS:
            z.write(ROOT / name, name)

    size = OUT.stat().st_size / 1024 / 1024
    print(f"已生成：{OUT}")
    print(f"大小：{size:.1f} MB")
    print("下一步：打开 https://app.netlify.com/drop，把这个 zip 拖进去。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
