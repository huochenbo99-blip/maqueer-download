"""发布麻雀儿新版本到 GitHub Releases，并更新 GitHub Pages 的 version.json。

用法：
    set GITHUB_TOKEN=ghp_xxx
    python tool/publish_github_release.py --version 1.4.0 --notes docs/release-notes-1.4.0.md

默认上传：
    麻雀儿-arm64.apk      -> maqueer-v<ver>-arm64.apk
    麻雀儿.apk            -> maqueer-v<ver>-universal.apk
    docs/download/index.html
    docs/download/privacy.html

脚本不会把 token 写入任何文件。仓库必须是公开仓库，Pages 源为 main 分支根目录。
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OWNER = "huochenbo99-blip"
REPO = "maqueer-download"
API = "https://api.github.com"
UPLOADS = "https://uploads.github.com"


def token() -> str:
    value = os.environ.get("GITHUB_TOKEN", "").strip()
    if not value:
        raise SystemExit("请先设置环境变量 GITHUB_TOKEN")
    return value


def request(method: str, url: str, token_value: str, data: bytes | None = None,
            content_type: str = "application/json", timeout: int = 600) -> tuple[int, dict | list | None]:
    headers = {
        "Authorization": f"Bearer {token_value}",
        "Accept": "application/vnd.github+json",
        "User-Agent": "maqueer-publish",
        "X-GitHub-Api-Version": "2022-11-28",
    }
    if data is not None:
        headers["Content-Type"] = content_type
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            body = resp.read()
            return resp.status, (json.loads(body) if body else None)
    except urllib.error.HTTPError as e:
        body = e.read()
        try:
            parsed = json.loads(body) if body else None
        except Exception:
            parsed = {"raw": body.decode(errors="replace")[:500]}
        return e.code, parsed


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def ensure_release(tok: str, version: str, notes: str) -> dict:
    tag = f"v{version}"
    status, existing = request("GET", f"{API}/repos/{OWNER}/{REPO}/releases/tags/{tag}", tok)
    if status == 200 and isinstance(existing, dict):
        print(f"Release {tag} 已存在，更新说明")
        payload = json.dumps({"body": notes, "name": tag}).encode()
        status, updated = request(
            "PATCH", f"{API}/repos/{OWNER}/{REPO}/releases/{existing['id']}", tok, payload
        )
        if status != 200:
            raise SystemExit(f"更新 Release 失败：{status} {updated}")
        return updated
    payload = json.dumps({
        "tag_name": tag,
        "name": tag,
        "body": notes,
        "target_commitish": "main",
        "draft": False,
        "prerelease": False,
    }).encode()
    status, created = request("POST", f"{API}/repos/{OWNER}/{REPO}/releases", tok, payload)
    if status not in (200, 201) or not isinstance(created, dict):
        raise SystemExit(f"创建 Release 失败：{status} {created}")
    print(f"已创建 Release {tag}")
    return created


def delete_asset(tok: str, asset_id: int) -> None:
    request("DELETE", f"{API}/repos/{OWNER}/{REPO}/releases/assets/{asset_id}", tok)


def upload_asset(tok: str, release: dict, path: Path, name: str, content_type: str) -> dict:
    for asset in release.get("assets", []):
        if asset.get("name") == name:
            print(f"  删除旧 asset {name}")
            delete_asset(tok, asset["id"])
    url = f"{UPLOADS}/repos/{OWNER}/{REPO}/releases/{release['id']}/assets?name={urllib.parse.quote(name)}"
    with path.open("rb") as f:
        data = f.read()
    status, result = request("POST", url, tok, data, content_type=content_type)
    if status not in (200, 201) or not isinstance(result, dict):
        raise SystemExit(f"上传 {name} 失败：{status} {result}")
    print(f"  已上传 {name}（{path.stat().st_size / 1024 / 1024:.1f} MB）")
    return result


def put_repo_file(tok: str, path: str, content: bytes, message: str) -> None:
    url = f"{API}/repos/{OWNER}/{REPO}/contents/{urllib.parse.quote(path)}"
    status, existing = request("GET", url, tok)
    payload: dict = {
        "message": message,
        "content": base64.b64encode(content).decode(),
        "branch": "main",
    }
    if status == 200 and isinstance(existing, dict) and existing.get("sha"):
        payload["sha"] = existing["sha"]
    status, result = request("PUT", url, tok, json.dumps(payload).encode())
    if status not in (200, 201):
        raise SystemExit(f"更新 {path} 失败：{status} {result}")
    print(f"  已更新 Pages 文件 {path}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", required=True, help="例如 1.4.0")
    parser.add_argument("--notes", default="", help="Release 说明 Markdown 文件")
    parser.add_argument("--arm64", default="麻雀儿-arm64.apk")
    parser.add_argument("--universal", default="麻雀儿.apk")
    args = parser.parse_args()

    tok = token()
    version = args.version.lstrip("v")
    tag = f"v{version}"
    notes = Path(args.notes).read_text(encoding="utf-8") if args.notes else f"麻雀儿 v{version}"
    arm64 = ROOT / args.arm64
    universal = ROOT / args.universal
    for p in (arm64, universal):
        if not p.exists():
            raise SystemExit(f"缺少安装包：{p}")

    release = ensure_release(tok, version, notes)
    arm64_name = f"maqueer-v{version}-arm64.apk"
    universal_name = f"maqueer-v{version}-universal.apk"
    upload_asset(tok, release, arm64, arm64_name, "application/vnd.android.package-archive")
    upload_asset(tok, release, universal, universal_name, "application/vnd.android.package-archive")

    base = f"https://github.com/{OWNER}/{REPO}/releases/download/{tag}"
    manifest = {
        "version": version,
        "date": date.today().isoformat(),
        "notes": notes,
        "page_url": release.get("html_url") or f"https://github.com/{OWNER}/{REPO}/releases/latest",
        "assets": {
            "arm64": {
                "url": f"{base}/{arm64_name}",
                "sha256": sha256_of(arm64),
                "size": arm64.stat().st_size,
            },
            "universal": {
                "url": f"{base}/{universal_name}",
                "sha256": sha256_of(universal),
                "size": universal.stat().st_size,
            },
        },
    }
    manifest_bytes = json.dumps(manifest, ensure_ascii=False, indent=2).encode()
    (ROOT / "docs" / "download" / "version.json").write_bytes(manifest_bytes)
    sums = (
        f"{manifest['assets']['arm64']['sha256']}  {arm64_name}\n"
        f"{manifest['assets']['universal']['sha256']}  {universal_name}\n"
    ).encode()
    (ROOT / "docs" / "download" / "SHA256SUMS.txt").write_bytes(sums)

    put_repo_file(tok, "version.json", manifest_bytes, f"release: v{version} manifest")
    put_repo_file(tok, "SHA256SUMS.txt", sums, f"release: v{version} sha256")
    for name in ("index.html", "privacy.html"):
        src = ROOT / "docs" / "download" / name
        if src.exists():
            put_repo_file(tok, name, src.read_bytes(), f"release: v{version} download page")

    print()
    print(f"完成：{release.get('html_url')}")
    print(f"Pages：https://{OWNER}.github.io/{REPO}/")
    return 0


if __name__ == "__main__":
    sys.exit(main())
