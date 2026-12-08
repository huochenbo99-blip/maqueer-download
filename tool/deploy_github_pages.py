"""把下载页和 APK 发布到 GitHub Pages（公开仓库，只含下载页和 APK，不含源码）。

用法：
    python tool/deploy_github_pages.py

依赖：
    - 本机 git 凭据管理器里已有 GitHub token（git credential fill 能取到）
    - token 需要 repo 权限

输出：
    https://<用户名>.github.io/<仓库名>/
"""

from __future__ import annotations

import base64
import json
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPO = "maqueer-download"
BRANCH = "main"
API = "https://api.github.com"

FILES = {
    "index.html": ROOT / "docs" / "download" / "index.html",
    "privacy.html": ROOT / "docs" / "download" / "privacy.html",
    "SHA256SUMS.txt": ROOT / "docs" / "download" / "SHA256SUMS.txt",
    "麻雀儿-arm64.apk": ROOT / "麻雀儿-arm64.apk",
}


def get_token() -> str:
    inp = "protocol=https\nhost=github.com\n\n"
    out = subprocess.check_output(["git", "credential", "fill"], input=inp.encode(), stderr=subprocess.DEVNULL)
    for line in out.decode(errors="replace").splitlines():
        if line.startswith("password="):
            return line[len("password="):]
    raise RuntimeError("没有从 git 凭据管理器取到 GitHub token")


def request(method: str, path: str, token: str, data: dict | None = None, timeout: int = 600) -> tuple[int, dict | list | None]:
    url = path if path.startswith("http") else API + path
    body = None
    headers = {
        "Authorization": f"token {token}",
        "Accept": "application/vnd.github+json",
        "User-Agent": "maqueer-download-deploy",
        "X-GitHub-Api-Version": "2022-11-28",
    }
    if data is not None:
        body = json.dumps(data).encode()
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=body, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            raw = r.read()
            return r.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            payload = json.loads(raw) if raw else None
        except Exception:
            payload = raw.decode(errors="replace")
        return e.code, payload


def main() -> int:
    token = get_token()
    status, user = request("GET", "/user", token)
    if status != 200 or not isinstance(user, dict):
        print("token 无效或没有权限：", status, user)
        return 1
    owner = user["login"]
    print("GitHub 账号：", owner)

    status, repo = request("GET", f"/repos/{owner}/{REPO}", token)
    if status == 404:
        status, repo = request(
            "POST",
            "/user/repos",
            token,
            {
                "name": REPO,
                "private": False,
                "description": "麻雀儿 Android 下载页（仅安装包与页面）",
                "has_issues": False,
                "has_wiki": False,
            },
        )
        print("创建仓库：", status)
    elif status != 200:
        print("读取仓库失败：", status, repo)
        return 1
    else:
        print("仓库已存在")

    ref_status, ref = request("GET", f"/repos/{owner}/{REPO}/git/ref/heads/{BRANCH}", token)
    if ref_status != 200:
        # 空仓库无法直接创建 blob，先用 Contents API 建一个初始提交/分支
        init = base64.b64encode("# 麻雀儿下载页\n".encode()).decode()
        s, init_res = request(
            "PUT",
            f"/repos/{owner}/{REPO}/contents/README.md",
            token,
            {"message": "init", "content": init, "branch": BRANCH},
        )
        if s not in (200, 201):
            print("初始化空仓库失败：", s, init_res)
            return 1
        ref_status, ref = request("GET", f"/repos/{owner}/{REPO}/git/ref/heads/{BRANCH}", token)

    parent = None
    base_tree = None
    existing: dict[str, str] = {}
    if ref_status == 200 and isinstance(ref, dict):
        parent = ref["object"]["sha"]
        c_status, commit = request("GET", f"/repos/{owner}/{REPO}/git/commits/{parent}", token)
        if c_status == 200 and isinstance(commit, dict):
            base_tree = commit["tree"]["sha"]
            t_status, t_res = request("GET", f"/repos/{owner}/{REPO}/git/trees/{base_tree}?recursive=1", token)
            if t_status == 200 and isinstance(t_res, dict):
                existing = {e["path"]: e["sha"] for e in t_res.get("tree", []) if e.get("type") == "blob"}
        print("更新已有分支，父提交：", parent[:8])
    else:
        print("创建初始分支")

    tree = []
    for path, local in FILES.items():
        if not local.exists():
            print("缺少文件：", local)
            return 1
        # 大文件已存在时复用 blob，避免重复上传和 token 中途失效
        if path == "麻雀儿-arm64.apk" and path in existing:
            print(f"复用已上传的 {path}")
            tree.append({"path": path, "mode": "100644", "type": "blob", "sha": existing[path]})
            continue
        raw = local.read_bytes()
        print(f"上传 {path}（{len(raw)/1024/1024:.1f} MB）...")
        b64 = base64.b64encode(raw).decode()
        s, blob = request("POST", f"/repos/{owner}/{REPO}/git/blobs", token, {"content": b64, "encoding": "base64"})
        if s not in (200, 201) or not isinstance(blob, dict):
            print("blob 上传失败：", path, s, blob)
            return 1
        tree.append({"path": path, "mode": "100644", "type": "blob", "sha": blob["sha"]})

    # 禁止 Jekyll 处理，避免中文文件名被忽略
    if ".nojekyll" in existing:
        tree.append({"path": ".nojekyll", "mode": "100644", "type": "blob", "sha": existing[".nojekyll"]})
    else:
        s, blob = request("POST", f"/repos/{owner}/{REPO}/git/blobs", token, {"content": "", "encoding": "base64"})
        if s in (200, 201) and isinstance(blob, dict):
            tree.append({"path": ".nojekyll", "mode": "100644", "type": "blob", "sha": blob["sha"]})

    tree_payload: dict = {"tree": tree}
    if base_tree:
        tree_payload["base_tree"] = base_tree
    s, tree_res = request("POST", f"/repos/{owner}/{REPO}/git/trees", token, tree_payload)
    if s not in (200, 201) or not isinstance(tree_res, dict):
        print("创建 tree 失败：", s, tree_res)
        return 1

    commit_payload = {"message": "deploy maqueer download page", "tree": tree_res["sha"]}
    if parent:
        commit_payload["parents"] = [parent]
    s, commit_res = request("POST", f"/repos/{owner}/{REPO}/git/commits", token, commit_payload)
    if s not in (200, 201) or not isinstance(commit_res, dict):
        print("创建 commit 失败：", s, commit_res)
        return 1

    if parent:
        s, updated = request("PATCH", f"/repos/{owner}/{REPO}/git/refs/heads/{BRANCH}", token, {"sha": commit_res["sha"], "force": True})
    else:
        s, updated = request("POST", f"/repos/{owner}/{REPO}/git/refs", token, {"ref": f"refs/heads/{BRANCH}", "sha": commit_res["sha"]})
    if s not in (200, 201):
        print("更新分支失败：", s, updated)
        return 1

    s, pages = request("POST", f"/repos/{owner}/{REPO}/pages", token, {"source": {"branch": BRANCH, "path": "/"}})
    if s not in (200, 201, 204, 409):
        print("启用 Pages 失败：", s, pages)
        print("可以手动到仓库 Settings → Pages 开启。")
    else:
        print("Pages 已启用")

    url = f"https://{owner}.github.io/{REPO}/"
    print("\n部署完成。Pages 构建一般需要 1–2 分钟：")
    print(url)
    return 0


if __name__ == "__main__":
    sys.exit(main())
