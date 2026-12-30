#!/bin/zsh
# Tango 构建脚本（无需 Xcode，仅 CLT）
# 用法: ./build.sh            编译到 build/Tango
#      ./build.sh app         编译并打包 build/Tango.app（ad-hoc 签名）
# 版本号唯一来源：仓库根目录 VERSION 文件（由 release.sh 维护）
set -e
cd "$(dirname "$0")"

VERSION="$(tr -d '[:space:]' < VERSION 2>/dev/null || true)"
[[ -n "$VERSION" ]] || VERSION="0.0.0"
# CFBundleVersion：有 git 提交历史时用提交数，否则回退 1
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"

# 本机 CLT 现状：默认 MacOSX.sdk 与编译器 6.2.3 不匹配，MacOSX15.4.sdk 可用；
# 若 CLT 已修复/已装 Xcode，可去掉 -sdk 参数使用默认。
SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk
[[ -d "$SDK" ]] || SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk

mkdir -p build/modulecache
swiftc -parse-as-library \
  -sdk "$SDK" \
  -target arm64-apple-macosx15.0 \
  -Xcc -fmodules-cache-path="$PWD/build/modulecache" \
  -o build/Tango \
  Sources/Tango/*.swift

if [[ "$1" == "app" ]]; then
  APP=build/Tango.app
  rm -rf "$APP" 2>/dev/null || true
  mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
  cp build/Tango "$APP/Contents/MacOS/Tango"
  # 合盖助手（本地特权 helper CLI，方案 B）
  swiftc -O \
    -sdk "$SDK" \
    -target arm64-apple-macosx15.0 \
    -Xcc -fmodules-cache-path="$PWD/build/modulecache" \
    -o build/tango-helper \
    Sources/Helper/main.swift
  codesign --force --sign - build/tango-helper 2>/dev/null || true
  cp build/tango-helper "$APP/Contents/Resources/tango-helper"
  chmod 755 "$APP/Contents/Resources/tango-helper"
  if [[ -f Resources/AppIcon.icns ]]; then
    cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
  fi
  if [[ -d Resources/Fonts ]]; then
    cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"
  fi
  if [[ -f Resources/MenuBarIcon.png ]]; then
    cp Resources/MenuBarIcon.png Resources/MenuBarIcon@2x.png "$APP/Contents/Resources/"
  fi
  cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Tango</string>
  <key>CFBundleIdentifier</key><string>app.tango.Tango</string>
  <key>CFBundleName</key><string>Tango</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>ATSApplicationFontsPath</key><string>Fonts</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>Tango · Hermès orange menu bar utility for macOS</string>
</dict>
</plist>
PLIST
  # 优先用本地稳定签名身份（TCC 授权按证书指纹记忆，重建不失效）；没有则回退 ad-hoc
  if security find-identity -p codesigning 2>/dev/null | grep -q "Tango Local Sign"; then
    codesign --force --sign "Tango Local Sign" "$APP"
  else
    codesign --force --sign - "$APP"
  fi
  echo "已打包: $APP (v${VERSION} build ${BUILD})"
else
  echo "已编译: build/Tango（直接运行即进入菜单栏模式）"
fi
