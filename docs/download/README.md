# 麻雀儿 Android 下载页

## 最快：局域网（备案前自用/宿舍/办公室）

1. 双击项目根目录的 `启动下载页.bat`。
2. 电脑和手机连同一个 Wi-Fi。
3. 手机浏览器打开 bat 窗口里显示的地址，例如：

   ```
   http://192.168.1.5:8080/docs/download/
   ```

4. 页面里点“下载 arm64 版”即可。

注意：
- Windows 防火墙弹窗要允许 Python 访问专用网络。
- 电脑不能关机，关了 bat 窗口链接就失效。
- 只适合同一局域网；外网/流量访问不了。

## 公网：把同一份页面放到静态托管

`docs/download/` 里需要放这些文件：

```
index.html
version.json        # 版本号、日期、两个 APK 的 Release 下载地址/SHA256/大小
SHA256SUMS.txt
privacy.html
icon.png
qr.png（可选）
```

页面会优先读取 `version.json`，按钮直接指向 GitHub Release 里的安装包；
读不到清单时才回退到同目录的 APK 文件。

## GitHub Releases 发布（推荐）

仓库：`https://github.com/huochenbo99-blip/maqueer-download`（公开，Pages 已开启）

```bash
GITHUB_TOKEN=ghp_xxx python tool/publish_github_release.py \
  --version 1.4.0 --notes docs/release-notes-1.4.0.md
```

脚本会：
1. 创建/更新 tag `v1.4.0` 的 Release；
2. 上传 `麻雀儿-arm64.apk`、`麻雀儿.apk`；
3. 生成 `version.json`、`SHA256SUMS.txt` 并更新到仓库根目录（Pages 自动重新构建）；
4. App 的「检查更新」从 GitHub Releases API 读取，API 不可达时回退到 Pages 的 `version.json`。

token 只从环境变量读，不写入任何文件；用完建议在 GitHub 设置里撤销。

可选平台：

### GitHub Pages

1. 新建仓库，把 `docs/download/` 的内容放到仓库根目录（或 `docs/` 文件夹）。
2. Settings → Pages → Deploy from a branch → 选分支和目录。
3. 地址形如 `https://<用户名>.github.io/<仓库名>/`。
4. 单个 APK 建议不超过 100MB；arm64 版约 21MB，通用版约 59MB。

### Netlify Drop（最快拿到公网网址）

1. 双击项目根目录的 `制作下载包.bat`，生成 `docs/download.zip`。
2. 打开 https://app.netlify.com/drop。
3. 把 `docs/download.zip` 拖进页面，等待上传完成。
4. 得到一个 `https://xxxx.netlify.app` 网址，手机/电脑都能打开。
5. 页面提示 Claim 时，用邮箱注册即可长期保留；不注册的临时网址可能过期。
6. 国内访问 Netlify 速度一般；如果主要在校内用，优先局域网方案。

### 阿里云 OSS / 腾讯云 COS

1. 新建 Bucket，读写权限设为“公共读”。
2. 开启静态网站托管，默认首页 `index.html`。
3. 上传 `docs/download/` 里的文件。
4. 用 Bucket 的默认域名访问（自定义域名需要备案；默认域名可直接用）。

### Gitee Pages

1. 新建公开仓库，上传 `docs/download/` 内容。
2. 服务 → Gitee Pages → 部署。
3. 地址形如 `https://<用户名>.gitee.io/<仓库名>/`。
4. Gitee Pages 需要实名认证，部分功能可能要求付费/审核。

## 合规提醒

- 公开网址分发 APK 在监管口径下属于“互联网信息服务”，严格来说仍需 APP 备案；
- 备案前建议只做局域网/小范围分享，不要公开传播；
- 页面已标注“个人自用版”，不要用于商业分发；
- 每次重新打包 APK 后，同步更新 `SHA256SUMS.txt` 和页面里的版本号/哈希。
