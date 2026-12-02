#!/bin/bash
# 双击这个文件：编译 → 出 dmg 安装包 → 自动打开 build 文件夹。
# 第一次运行会问要不要装 Xcode 命令行工具，点「安装」等它装完再双击一次即可。
cd "$(dirname "$0")" || exit 1

if ! command -v swiftc >/dev/null 2>&1; then
  echo "缺少 Swift 编译器，正在打开安装窗口……"
  xcode-select --install 2>/dev/null
  echo
  echo "装完（大约 5～15 分钟）后，再双击一次本文件。"
  read -r -p "按回车关闭…" _
  exit 0
fi

chmod +x build.sh
bash build.sh --clean --dmg

echo
echo "==> 打开产物目录"
open build 2>/dev/null || true
echo
echo "把 build 里的 island-mac-*.dmg 发给要装的人，双击挂载后拖进「应用程序」即可。"
read -r -p "按回车关闭…" _
