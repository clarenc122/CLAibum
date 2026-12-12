#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

export PATH="/usr/local/bin:/opt/homebrew/bin:$PATH"

clear
print "================================================"
print "      CLAibum 一键推送更新给所有用户"
print "================================================"
print ""

CURRENT_VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist 2>/dev/null || echo '0.1.14')"
NEXT_VER="$(python3 -c '
import sys
parts = [int(x) for x in sys.argv[1].split(".")]
while len(parts) < 3: parts.append(0)
parts[2] += 1
print(".".join(str(x) for x in parts))
' "$CURRENT_VER")"

print "当前版本: v${CURRENT_VER}"
NEW_VER=""
vared -p "请输入要发布的新版本号（直接按回车默认 ${NEXT_VER}）: " NEW_VER
NEW_VER="${NEW_VER:-$NEXT_VER}"

NOTES=""
vared -p "请输入更新说明（直接按回车使用默认说明）: " NOTES
NOTES="${NOTES:-CLAibum v${NEW_VER} 体验优化与问题修复}"

print ""
print "即将开始自动编译、打包并推送 v${NEW_VER} 给所有用户..."
print ""

./publish-release.sh "$NEW_VER" "$NOTES"

print ""
print "================================================"
print "  推送成功！所有已安装 CLAibum 的用户将自动收到更新！"
print "================================================"
print ""
read -k 1 "?按任意键关闭窗口..."
