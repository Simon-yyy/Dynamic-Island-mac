#!/bin/bash
# 灵动岛 macOS 一键安装
#   用法：在解压出来的目录里执行   bash 安装.command
#   （zip 传过来会丢可执行位，所以双击打不开时用上面这行，或先 chmod +x 安装.command）
#
# 做四件事：检查编译工具 → 编译 → 装到「应用程序」→ 启动

cd "$(dirname "$0")" || exit 1
APP_NAME="灵动岛"
DEST="/Applications/$APP_NAME.app"

echo "== 1/4 检查编译工具 =="
if ! command -v swiftc >/dev/null 2>&1; then
  echo "没有找到 swiftc。"
  echo "现在打开安装窗口，按提示装完（约 1～2GB），装好后重新运行本脚本。"
  xcode-select --install 2>/dev/null
  exit 1
fi
echo "    swiftc：$(command -v swiftc)"

echo "== 2/4 编译 =="
bash build.sh --no-run || { echo "编译失败，把上面的报错发给开发者。"; exit 1; }

BUILT="build/$APP_NAME.app"
[ -d "$BUILT" ] || { echo "没找到产物 $BUILT"; exit 1; }

echo "== 3/4 安装到 /Applications =="
if [ -w /Applications ]; then
  pkill -x island 2>/dev/null
  sleep 0.5
  rm -rf "$DEST"
  /usr/bin/ditto "$BUILT" "$DEST"
  /usr/bin/xattr -dr com.apple.quarantine "$DEST" 2>/dev/null
  echo "    已装到 $DEST"
  TARGET="$DEST"
else
  echo "    /Applications 不可写，改为装到 ~/Applications"
  mkdir -p "$HOME/Applications"
  pkill -x island 2>/dev/null
  sleep 0.5
  rm -rf "$HOME/Applications/$APP_NAME.app"
  /usr/bin/ditto "$BUILT" "$HOME/Applications/$APP_NAME.app"
  /usr/bin/xattr -dr com.apple.quarantine "$HOME/Applications/$APP_NAME.app" 2>/dev/null
  TARGET="$HOME/Applications/$APP_NAME.app"
fi

echo "== 4/4 启动 =="
open "$TARGET"
echo
echo "完成。胶囊会出现在菜单栏正下方；想让它开机自启，展开面板 →「设置」→ 打开「随系统启动」。"
echo "日志：~/Library/Application Support/DynamicIsland/logs/"
