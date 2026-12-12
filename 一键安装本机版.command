#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

clear
print "================================================"
print "      CLAibum 一键安装最新版到本机应用程序"
print "================================================"
print ""

if [[ ! -d "./CLAibum.app" ]]; then
  print "未找到 CLAibum.app，正在为你编译..."
  export PATH="/usr/local/bin:/opt/homebrew/bin:$PATH"
  ./build.sh --rebuild-webui
fi

print "1. 关闭正在运行的 CLAibum..."
pkill -x MELT 2>/dev/null || true
sleep 0.5

print "2. 复制最新版到 /Applications/CLAibum.app..."
rm -rf /Applications/CLAibum.app
ditto ./CLAibum.app /Applications/CLAibum.app
xattr -dr com.apple.quarantine /Applications/CLAibum.app 2>/dev/null || true

print "3. 启动 CLAibum..."
open -a /Applications/CLAibum.app

print ""
print "安装完成！现在可以关闭这个窗口。"
print ""
read -k 1 "?按任意键关闭窗口..."
