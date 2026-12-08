#!/usr/bin/env python3
"""在 Gitee 创建 Release 并上传 APK。

用法：
    GITEE_TOKEN=xxxx python tool/upload_gitee_release.py 1.6.3

token 只从环境变量读取，不写入任何文件。
"""
import json
import os
import sys
import urllib.request
import uuid

OWNER = "hcb0007"
REPO = "maqueer-download"
API = f"https://gitee.com/api/v5/repos/{OWNER}/{REPO}"


def api(method: str, path: str, token: str, data=None, content_type=None, timeout=300):
    req = urllib.request.Request(API + path, method=method)
    body = None
    if data is not None:
        if content_type == "multipart":
            body, ctype = data
            req.add_header("Content-Type", ctype)
        else:
            body = json.dumps(data, ensure_ascii=False).encode()
            req.add_header("Content-Type", "application/json;charset=UTF-8")
    req.add_header("Authorization", f"token {token}")
    resp = urllib.request.urlopen(req, data=body, timeout=timeout)
    raw = resp.read()
    return json.loads(raw) if raw else {}


def multipart(filepath: str):
    boundary = uuid.uuid4().hex
    name = os.path.basename(filepath)
    with open(filepath, "rb") as f:
        content = f.read()
    body = (
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="file"; filename="{name}"\r\n'
        f"Content-Type: application/octet-stream\r\n\r\n"
    ).encode() + content + f"\r\n--{boundary}--\r\n".encode()
    return body, f"multipart/form-data; boundary={boundary}"


def main():
    version = sys.argv[1] if len(sys.argv) > 1 else "1.6.3"
    token = os.environ.get("GITEE_TOKEN", "").strip()
    if not token:
        sys.exit("请先设置 GITEE_TOKEN 环境变量")

    notes = open(f"docs/release-notes-{version}.md", encoding="utf-8").read()
    tag = f"v{version}"

    release = api("POST", "/releases", token, {
        "access_token": token,
        "tag_name": tag,
        "name": f"麻雀儿 {tag}",
        "body": notes,
        "target_commitish": "master",
    })
    rid = release["id"]
    print(f"Release 创建成功：id={rid} tag={tag}")

    for path in (f"maqueer-v{version}-arm64.apk", f"maqueer-v{version}-universal.apk"):
        result = api("POST", f"/releases/{rid}/attach_files?access_token={token}", token,
                     data=multipart(path), content_type="multipart")
        print(f"已上传 {path}：{result.get('browser_download_url', result)}")


if __name__ == "__main__":
    main()
