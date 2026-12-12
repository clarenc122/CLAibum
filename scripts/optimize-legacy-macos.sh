#!/usr/bin/env bash
set -euo pipefail

# CLAibum / MELT — 老机性能与特效简化自动检测脚本
# 规则：当 macOS 主版本号为 13、14、15、16 时自动开启简化特效；其他版本保持完整特效。

DOMAIN="com.melt.music"
MODE="auto"

usage() {
  cat <<'EOF'
用法: ./scripts/optimize-legacy-macos.sh [--auto | --simplify | --full | --status]

选项:
  --auto       (默认) 自动检测 macOS 版本：13 / 14 / 15 / 16 开启简化特效，其他版本保持完整特效
  --simplify   强制开启简化特效（适合老款 Mac / 核显机型）
  --full       强制使用完整特效
  --status     仅查看当前系统版本与生效的特效配置，不修改设置
  -h, --help   显示帮助信息
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --auto)
      MODE="auto"
      shift
      ;;
    --simplify|--legacy)
      MODE="simplified"
      shift
      ;;
    --full)
      MODE="full"
      shift
      ;;
    --status)
      MODE="status"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "未知参数: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

OS_VERSION="$(sw_vers -productVersion 2>/dev/null || echo "0.0")"
OS_MAJOR="${OS_VERSION%%.*}"
if ! [[ "$OS_MAJOR" =~ ^[0-9]+$ ]]; then
  OS_MAJOR=0
fi

IS_LEGACY=0
if (( OS_MAJOR >= 13 && OS_MAJOR <= 16 )); then
  IS_LEGACY=1
fi

read_default() {
  defaults read "$DOMAIN" "$1" 2>/dev/null || echo "(未设置)"
}

if [[ "$MODE" == "status" ]]; then
  CURRENT_MODE="$(read_default "crystal.legacyPerfMode")"
  echo "系统版本: macOS ${OS_VERSION} (主版本 ${OS_MAJOR})"
  if (( IS_LEGACY == 1 )); then
    echo "自动判定: 属于 macOS 13–16 老机优化区间 → 建议简化特效"
  else
    echo "自动判定: 非 macOS 13–16 区间 → 保持完整特效"
  fi
  echo "当前模式 (crystal.legacyPerfMode): ${CURRENT_MODE}"
  echo "粒子风格 (crystal.particleStyle): $(read_default "crystal.particleStyle")"
  echo "背景模糊 (crystal.bgBlur): $(read_default "crystal.bgBlur")"
  echo "3D 光环 (vinyl3DShowRings): $(read_default "vinyl3DShowRings")"
  echo "3D 粒子 (vinyl3DParticles): $(read_default "vinyl3DParticles")"
  echo "开屏模式 (ignitionMode): $(read_default "ignitionMode")"
  exit 0
fi

APPLY_SIMPLIFIED=0
if [[ "$MODE" == "simplified" ]]; then
  APPLY_SIMPLIFIED=1
elif [[ "$MODE" == "full" ]]; then
  APPLY_SIMPLIFIED=0
else
  APPLY_SIMPLIFIED="$IS_LEGACY"
fi

defaults write "$DOMAIN" "crystal.legacyPerfMode" -string "$MODE"

if (( APPLY_SIMPLIFIED == 1 )); then
  defaults write "$DOMAIN" "crystal.particleStyle" -string "off"
  defaults write "$DOMAIN" "crystal.particleAudioReactive" -bool false
  defaults write "$DOMAIN" "crystal.bgBlur" -int 4
  defaults write "$DOMAIN" "vinyl3DShowRings" -bool false
  defaults write "$DOMAIN" "vinyl3DParticles" -bool false
  defaults write "$DOMAIN" "ignitionMode" -string "lite"
  echo "[CLAibum] 检测到 macOS ${OS_VERSION}，已应用「简化特效」配置 (模式: ${MODE})。"
  echo "  • 关闭 60fps 粒子特效与音频响应"
  echo "  • 降低毛玻璃模糊与背景光晕开销"
  echo "  • 关闭 3D 黑胶悬浮粒子与轨道光环（保留封面与黑胶主体）"
  echo "  • 开屏动画切换为轻量模式 (lite)"
else
  defaults write "$DOMAIN" "crystal.particleStyle" -string "starlight"
  defaults write "$DOMAIN" "crystal.particleAudioReactive" -bool true
  defaults write "$DOMAIN" "crystal.bgBlur" -int 12
  defaults write "$DOMAIN" "vinyl3DShowRings" -bool true
  defaults write "$DOMAIN" "vinyl3DParticles" -bool true
  defaults write "$DOMAIN" "ignitionMode" -string "full"
  echo "[CLAibum] 检测到 macOS ${OS_VERSION}，已保持「完整特效」配置 (模式: ${MODE})。"
fi

echo "提示：如 CLAibum 正在运行，请重启应用或在「设置 → 通用与启动 → 老机性能与特效简化」中点击刷新生效。"
