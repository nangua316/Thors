#!/bin/bash
# 打包脚本：构建 Release + 修复 LaunchAtLogin 助手的签名 + 生成 zip
# 用法：./dist.sh
set -e

cd "$(dirname "$0")"

echo "==> 构建 Release (Universal)..."
xcodebuild -project Thor.xcodeproj -scheme Thor -configuration Release \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY="-" DEVELOPMENT_TEAM="" \
  ENABLE_DEBUG_DYLIB=NO \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  build

APP="build/Build/Products/Release/Thors.app"

echo "==> 修复 LaunchAtLogin 助手签名（构建脚本未能签名它，会导致 Gatekeeper 报「已损坏」）..."
codesign --force --sign - "$APP/Contents/Library/LoginItems/LaunchAtLoginHelper.app"
codesign --force --sign - "$APP"

echo "==> 验证签名..."
codesign --verify --deep "$APP"
spctl -a "$APP" || true   # ad-hoc 签名被 spctl 拒绝是预期现象，使用者需 xattr -cr

echo "==> 打包 zip..."
xattr -cr "$APP"
rm -f ~/Desktop/Thors.zip
(cd "$(dirname "$APP")" && zip -qr ~/Desktop/Thors.zip Thors.app)

echo "✅ 完成: ~/Desktop/Thors.zip"
echo ""
echo "⚠️  给别人的使用说明（微信/网盘传输会触发 Gatekeeper）："
echo "    解压后如提示「已损坏/无法打开」，在终端执行："
echo "    xattr -cr /Applications/Thors.app"
