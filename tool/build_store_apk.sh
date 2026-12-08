#!/usr/bin/env bash
# 构建商店提交版 APK：把开发者、联系邮箱、APP 备案号注入包内。
# 用法：
#   ./tool/build_store_apk.sh "张三" "maqueer@example.com" "豫ICP备2026xxxxxx号-2A"
set -euo pipefail

DEVELOPER="${1:-待填写（开发者名称）}"
CONTACT="${2:-待填写（联系邮箱）}"
RECORD="${3:-待填写（APP备案号）}"

export PATH="/d/flutter/bin:$PATH"
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
export ANDROID_HOME="C:/Users/HCB/AppData/Local/Android/Sdk"

cd "$(dirname "$0")/.."

flutter build apk --release \
  --dart-define=APP_DEVELOPER="$DEVELOPER" \
  --dart-define=APP_CONTACT="$CONTACT" \
  --dart-define=APP_RECORD="$RECORD"

flutter build apk --release --split-per-abi \
  --dart-define=APP_DEVELOPER="$DEVELOPER" \
  --dart-define=APP_CONTACT="$CONTACT" \
  --dart-define=APP_RECORD="$RECORD"

echo
echo "产物："
echo "  build/app/outputs/flutter-apk/app-release.apk"
echo "  build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"
echo
echo "提交前请安装到手机，打开「我的 → 关于」确认开发者信息已显示。"
