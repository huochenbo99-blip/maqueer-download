# iOS 云 Mac 打包说明

> Windows 不能编译 iOS。本工程已包含 `ios/` 工程和 `codemagic.yaml`，
> 用云 Mac（推荐 Codemagic）出包即可。
>
> **自用/侧载不需要**：App Store 账号、Apple Developer Program、软著、APP 备案、
> App Store Connect。只需要一个免费 Apple ID + Sideloadly。

## 方案 A：Codemagic 出「未签名 IPA」（免费，适合自己的 iPhone）

1. 把 `D:\HenauApp` 推到 Codemagic 支持的 Git 仓库：
   GitHub / GitLab / Bitbucket 任选一个。
   - 本机直连 GitHub 不稳定时，可以用 GitHub Desktop + 代理，或先推 Gitee
     再镜像到 GitHub。
2. 注册 [Codemagic](https://codemagic.io/)，Add application → 选这个仓库。
3. Codemagic 会自动读取根目录的 `codemagic.yaml`，选择 **ios-unsigned** 工作流，Start build。
   本工程使用 Flutter 的 Swift Package Manager（SPM）管理 iOS 依赖，**不需要 pod install**。
4. 构建完成后下载产物 `Maqueer-unsigned.ipa`。
5. 在 Windows 上安装到 iPhone：
   - 下载 [Sideloadly](https://sideloadly.io/) 或 AltStore；
   - 用数据线连接 iPhone，选择 IPA，输入自己的 Apple ID 签名安装；
   - 免费 Apple ID 签名的 App **7 天有效**，到期用同样方式重签即可；
   - 想长期使用，加入 Apple Developer Program（$99/年）后可签 1 年。

## 方案 B：Codemagic 出「已签名 IPA」（TestFlight / App Store）

1. 需要 Apple Developer Program 账号。
2. 在 App Store Connect 创建 App，Bundle ID 用 `com.hcb.henauApp`
   （想换 ID 就改 `ios/Runner.xcodeproj` 里的 PRODUCT_BUNDLE_IDENTIFIER）。
3. Codemagic → Team settings → Integrations → 添加 **App Store Connect API Key**。
4. 运行 `codemagic.yaml` 里的 **ios-signed** 工作流，产物 `build/ios/ipa/*.ipa`。
5. 可在 Codemagic 里配置自动上传 TestFlight，或手动用 Transporter 上传。

## 方案 C：GitHub Actions（macOS runner）

在仓库里加 `.github/workflows/ios.yml`：

```yaml
name: iOS unsigned
on: [workflow_dispatch]
jobs:
  build:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          channel: stable
      - run: flutter pub get
      - run: flutter build ios --release --no-codesign
      - run: |
          cd build/ios/iphoneos
          mkdir Payload
          cp -r Runner.app Payload/
          zip -r Maqueer-unsigned.ipa Payload
      - uses: actions/upload-artifact@v4
        with:
          name: Maqueer-unsigned-ipa
          path: build/ios/iphoneos/Maqueer-unsigned.ipa
```

## iOS 功能说明

- 教务登录、课表、成绩、考试、校园卡（余额/付款码）、快递、论坛、教师评分均可使用。
- iOS 系统不允许读取短信，快递只支持手动添加或从剪贴板识别单号/取件码；没有短信权限。
- 校园卡付款码在 iOS 上同样可用；校内导航用 Apple 地图打开。
- 首次运行需要在 Xcode/Codemagic 里配置签名；未签名 IPA 用 Sideloadly 签名安装。

## 常见问题

- 构建报 SPM 相关错误：确认 Codemagic 使用较新的 Flutter stable，或在构建前执行
  `flutter config --enable-swift-package-manager`。
- 打包报 Bundle ID 不匹配：免费签名时 Sideloadly 会自动生成描述文件；付费签名时检查
  Apple 后台的 App ID 与工程里的 Bundle ID 是否一致。
- 免费签名 7 天到期：用 Sideloadly 重新签一次即可，数据通常保留。
