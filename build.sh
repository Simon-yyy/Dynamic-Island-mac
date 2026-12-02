#!/bin/bash
# 灵动岛 macOS 构建脚本
#   用法：./build.sh            编译并启动
#         ./build.sh --no-run   只编译
#         ./build.sh --clean    清理后重编
#         ./build.sh --pack     编译并打成发布用 zip（ditto 打包，保留可执行位与符号链）
#         ./build.sh --dmg      编译并打成安装包 dmg（拖进「应用程序」即装完）
#         ./build.sh --universal  编译通用包（arm64 + x86_64 二合一，可与 --dmg/--pack 组合）
#
# 不依赖 .xcodeproj：swiftc 直接编出可执行文件，再手工组装 .app 目录结构。
# 这样避开了手写 pbxproj（无法验证，极易损坏）的风险。
#
# 重要：发布 zip 必须在这里用 ditto 打。在 Windows 上打 zip 会丢掉 +x 权限位，
# Mac 上解压出来的 app 双击无反应。

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="灵动岛"
EXEC_NAME="island"
BUILD="$ROOT/build"
APP="$BUILD/$APP_NAME.app"
MIN_MACOS="13.0"
ARCH="$(uname -m)"
DO_RUN=1
DO_PACK=0
DO_DMG=0
DO_UNIVERSAL=0

for arg in "$@"; do
  case "$arg" in
    --no-run) DO_RUN=0 ;;
    --clean)  rm -rf "$BUILD" ;;
    --pack)   DO_PACK=1; DO_RUN=0 ;;
    --dmg)    DO_DMG=1; DO_PACK=1; DO_RUN=0 ;;
    --universal) DO_UNIVERSAL=1 ;;
    *) echo "未知参数：$arg"; exit 1 ;;
  esac
done

command -v swiftc >/dev/null 2>&1 || {
  echo "找不到 swiftc。先装 Xcode 命令行工具：xcode-select --install"
  exit 1
}

echo "==> 清理"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "==> 拷贝资源"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
if compgen -G "$ROOT/Resources/*.png" > /dev/null; then
  cp "$ROOT/Resources/"*.png "$APP/Contents/Resources/"
fi

echo "==> 收集源码"
SRCS=()
while IFS= read -r -d '' f; do SRCS+=("$f"); done < <(find "$ROOT/Sources" -name '*.swift' -print0)
if [ ${#SRCS[@]} -eq 0 ]; then echo "Sources 下没有 .swift"; exit 1; fi
echo "    ${#SRCS[@]} 个文件"

SWIFTC_FLAGS=(
  -O
  -swift-version 5
  -framework AppKit
  -framework SwiftUI
  -framework IOKit
  -framework CoreLocation
  -framework CoreGraphics
  -framework Security
  -framework ServiceManagement
)

if [ "$DO_UNIVERSAL" -eq 1 ]; then
  ARCH="universal"
  echo "==> 编译通用二进制（arm64 + x86_64，macOS $MIN_MACOS+）"
  BIN_ARM64="$BUILD/${EXEC_NAME}-arm64"
  BIN_X64="$BUILD/${EXEC_NAME}-x86_64"
  swiftc "${SWIFTC_FLAGS[@]}" -target "arm64-apple-macos${MIN_MACOS}" "${SRCS[@]}" -o "$BIN_ARM64"
  swiftc "${SWIFTC_FLAGS[@]}" -target "x86_64-apple-macos${MIN_MACOS}" "${SRCS[@]}" -o "$BIN_X64"
  lipo -create "$BIN_ARM64" "$BIN_X64" -output "$APP/Contents/MacOS/$EXEC_NAME"
  rm -f "$BIN_ARM64" "$BIN_X64"
else
  echo "==> 编译（${ARCH}，macOS ${MIN_MACOS}+）"
  swiftc \
    "${SWIFTC_FLAGS[@]}" \
    -target "${ARCH}-apple-macos${MIN_MACOS}" \
    "${SRCS[@]}" \
    -o "$APP/Contents/MacOS/$EXEC_NAME"
fi

echo "==> 签名（ad-hoc，自己用足够）"
codesign --force --deep --sign - "$APP" 2>/dev/null || echo "    codesign 跳过"

echo "==> 完成：$APP"
du -sh "$APP" 2>/dev/null || true

if [ "$DO_PACK" -eq 1 ]; then
  VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist" 2>/dev/null || echo 0.0.0)"
  ZIP="$BUILD/island-mac-$VER.zip"
  rm -f "$ZIP"
  echo "==> 打包（ditto，保留可执行位）：$ZIP"
  ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
  echo "==> 发布包就绪：$ZIP"
  echo "    下一步（回到 Windows 仓库）："
  echo "    .\\publish.ps1 -Platform both -Version <win版本> -MacZip \"$ZIP\" -MacVersion $VER -MacNotes \"...\""
  shasum -a 256 "$ZIP" 2>/dev/null || true
fi

# 安装包：dmg 里放 .app + 「应用程序」快捷方式，用户拖一下就装好。
# 没买 Apple 开发者证书（99 刀/年）时 app 只能是 ad-hoc 签名，从网上下载会被
# Gatekeeper 拦「已损坏」——所以 dmg 里再放一个「首次打开.command」清隔离属性。
if [ "$DO_DMG" -eq 1 ]; then
  VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist" 2>/dev/null || echo 0.0.0)"
  DMG="$BUILD/island-mac-$VER-$ARCH.dmg"
  STAGE="$BUILD/dmg-stage"
  rm -rf "$STAGE"; mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/应用程序"

  cat > "$STAGE/首次打开.command" <<'EOS'
#!/bin/bash
# 从网络下载的 app 会被 Gatekeeper 标记，双击提示「已损坏，无法打开」。
# 这个脚本只做一件事：去掉那个下载标记，然后打开 app。不联网、不改系统设置。
cd "$(dirname "$0")"
APP="/Applications/灵动岛.app"
if [ ! -d "$APP" ]; then
  APP="$(cd "$(dirname "$0")" && pwd)/灵动岛.app"
fi
xattr -dr com.apple.quarantine "$APP" 2>/dev/null
open "$APP"
EOS
  chmod +x "$STAGE/首次打开.command"

  cat > "$STAGE/安装说明.txt" <<EOS
灵动岛 ${VER}（${ARCH}）
==============================

安装：
  1. 把「灵动岛」拖到左边的「应用程序」文件夹（或双击后拖）。
  2. 第一次打开如果提示「已损坏，无法打开」或「无法验证开发者」：
     · 双击本包里的「首次打开.command」，它会去掉下载标记并启动；
     · 或者右键 app → 打开 → 再点「打开」。
  3. 开机自启在 app 设置页里开。

说明：
  这份是 ad-hoc 签名（没有 Apple 开发者证书），所以系统会提示一次，
  不是病毒，也不会弹窗骚扰。想要彻底没提示，只能走 Apple 公证（需付费证书）。
EOS

  rm -f "$DMG"
  echo "==> 打 dmg：$DMG"
  hdiutil create -volname "$APP_NAME $VER" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
  rm -rf "$STAGE"
  echo "==> 安装包就绪：$DMG"
  shasum -a 256 "$DMG" 2>/dev/null || true
fi

if [ "$DO_RUN" -eq 1 ]; then
  echo "==> 启动"
  pkill -x "$EXEC_NAME" 2>/dev/null || true
  open "$APP"
fi
