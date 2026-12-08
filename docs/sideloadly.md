# iOS 自用版：出包 + Sideloadly 安装

> Windows 不能本地编译 iOS。用云端 macOS 出「未签名 IPA」，再在 Windows 上用
> Sideloadly 用自己的 Apple ID 签名安装。免费 Apple ID 签名 **7 天有效**，到期重签即可。

## 0. 准备

| 需要 | 说明 |
|---|---|
| 一个 Git 仓库 | GitHub / GitLab / Gitee（Actions / Codemagic 支持） |
| 云端 macOS | 推荐 GitHub Actions（免费额度）或 Codemagic |
| Windows + iPhone + 数据线 | 安装 Apple 官方 **Apple Devices** 驱动（不要用 Microsoft Store 版） |
| Sideloadly | https://sideloadly.io/ |
| 一个 Apple ID | 免费账号即可，不需要开发者账号 |
| iPhone | iOS 15+ |

## 1. 推代码

```bash
cd D:/HenauApp
git add .
git commit -m "release: v1.5.0"
git push
```

GitHub Actions 会在 push 后自动跑 `.github/workflows/ios-unsigned.yml`：

- Actions 页面 → 对应 run → Artifacts → 下载 `Maqueer-unsigned-ipa`
- 解压得到 `Maqueer-unsigned.ipa`

也可以手动触发：Actions → iOS unsigned → Run workflow。

## 2. Sideloadly 安装

1. 安装并打开 Sideloadly，数据线连接 iPhone，解锁并点「信任此电脑」。
2. `IPA` 选择 `Maqueer-unsigned.ipa`。
3. `Apple ID` 填自己的 Apple ID。
4. 点 Start，输入 Apple ID 密码（如开了双重认证，用 App 专用密码）。
5. 完成后 iPhone：设置 → 通用 → VPN 与设备管理 → 信任你的开发者证书。
6. 打开「麻雀儿」。

## 3. 7 天到期后

- App 打不开/闪退：用 Sideloadly 选中同一个 IPA，重新 Start 一次即可。
- 覆盖安装通常保留本地数据（课表、校园卡登录状态、快递记录）。
- 免费账号同时最多签 3 个 App；不需要的先用 Sideloadly 移除。

## 4. 功能范围

- 教务登录、课表、成绩、考试、校园卡（余额/付款码/充值/账单）、快递、论坛、教师评分可用。
- iOS 不读取短信，快递用手动/粘贴单号。
- 桌面小插件仅 Android 可用；iOS 与鸿蒙暂不支持。

## 5. 常见问题

| 问题 | 处理 |
|---|---|
| 构建报 SPM 错误 | 使用较新的 Flutter stable，先执行 `flutter config --enable-swift-package-manager` |
| Sideloadly 提示证书失败 | 换一个 Apple ID，或先在 Apple ID 官网接受最新协议 |
| 提示「未受信任的开发者」 | 设置 → 通用 → VPN 与设备管理 → 信任 |
| 双重认证密码错误 | 用 Apple ID 的 App 专用密码（appleid.apple.com 生成） |
| 打开后白屏 | 首次启动需要联网；确认 Info.plist 的 ATS 配置未被改动 |

## 6. 以后要上 TestFlight / App Store

才需要 Apple Developer Program（$99/年）、App Store Connect、隐私政策 URL、截图和年龄分级；
当前自用版不需要。
