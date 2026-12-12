#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

export PATH="/usr/local/bin:/opt/homebrew/bin:$PATH"

usage() {
  cat <<'EOF'
用法 / Usage:
  ./publish-release.sh <版本号> [更新说明]

示例 / Example:
  ./publish-release.sh 0.1.15 "修复在线播放延迟，新增自动推送更新与一键升级"

说明:
  1. 自动递增 Info.plist 版本号与 Build 号
  2. 重新编译 WebUI 与 macOS 客户端并运行 verify.sh 验收测试
  3. 打包 .zip（应用内一键热更新）与 .dmg（完整安装包）及 SHA256SUMS.txt
  4. 自动打 Git 标签 v<版本号> 并推送到 GitHub Release，所有已安装用户将在下次启动或 2 小时内自动收到更新弹窗

认证方式（二选一）:
  A) 安装并登录 GitHub CLI:  brew install gh && gh auth login
  B) 配置 GitHub Token:      mkdir -p ~/.config/claibum && echo "ghp_你的Token" > ~/.config/claibum/github_token && chmod 600 ~/.config/claibum/github_token
     或临时指定环境变量:     GITHUB_TOKEN="ghp_你的Token" ./publish-release.sh 0.1.15 "更新说明"
EOF
}

if [[ $# -lt 1 || "$1" == "-h" || "$1" == "--help" ]]; then
  usage
  exit 0
fi

RAW_VERSION="$1"
VERSION="${RAW_VERSION#v}"
VERSION="${VERSION#V}"
if [[ ! "$VERSION" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]]; then
  print -u2 "错误: 版本号格式必须为 X.Y.Z（例如 0.1.15），当前输入: $RAW_VERSION"
  exit 1
fi

NOTES="${2:-CLAibum v${VERSION} 常规更新与体验优化。}"
TAG="v${VERSION}"
REPO="${GITHUB_REPO:-clarenc122/CLAibum}"
APP_NAME="${APP_NAME:-CLAibum}"
OUT_DIR="${OUT_DIR:-dist-release}"

# 读取本地保存的 Token（若环境变量未设置）
if [[ -z "${GITHUB_TOKEN:-}" && -f "$HOME/.config/claibum/github_token" ]]; then
  GITHUB_TOKEN="$(tr -d '[:space:]' < "$HOME/.config/claibum/github_token")"
  export GITHUB_TOKEN
fi

CURRENT_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Info.plist 2>/dev/null || echo '1')"
NEXT_BUILD=$((CURRENT_BUILD + 1))

print "==> [1/5] 更新版本号: v${VERSION} (Build ${NEXT_BUILD})"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" Info.plist
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${NEXT_BUILD}" Info.plist

print "==> [2/5] 编译 WebUI + macOS 应用并生成发布包 (.zip + .dmg)"
APP_NAME="$APP_NAME" OUT_DIR="$OUT_DIR" ./package-release.sh --rebuild-webui

print "==> [3/5] 提交版本信息并推送 Git 标签 ${TAG}"
git add Info.plist
if ! git diff --cached --quiet; then
  git commit -m "release: ${TAG}"
fi
if git rev-parse "$TAG" >/dev/null 2>&1; then
  git tag -f "$TAG"
else
  git tag "$TAG"
fi

CURRENT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
ORIGIN_URL="$(git remote get-url origin 2>/dev/null || echo '')"
if [[ -n "${GITHUB_TOKEN:-}" && "$ORIGIN_URL" == https://github.com/* ]]; then
  AUTH_B64="$(printf 'x-access-token:%s' "$GITHUB_TOKEN" | base64 | tr -d '\r\n')"
  git -c "http.https://github.com/.extraheader=AUTHORIZATION: basic ${AUTH_B64}" push origin "$CURRENT_BRANCH"
  git -c "http.https://github.com/.extraheader=AUTHORIZATION: basic ${AUTH_B64}" push -f origin "$TAG"
else
  git push origin "$CURRENT_BRANCH"
  git push -f origin "$TAG"
fi

ASSETS=("$OUT_DIR"/*.zip(N) "$OUT_DIR"/*.dmg(N) "$OUT_DIR/SHA256SUMS.txt"(N))

print "==> [4/5] 发布 GitHub Release (${REPO} @ ${TAG})"
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
  if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
    gh release edit "$TAG" --repo "$REPO" --title "$APP_NAME $TAG" --notes "$NOTES"
    gh release upload "$TAG" --repo "$REPO" --clobber "${ASSETS[@]}"
  else
    gh release create "$TAG" --repo "$REPO" --title "$APP_NAME $TAG" --notes "$NOTES" "${ASSETS[@]}"
  fi
  RELEASE_URL="https://github.com/${REPO}/releases/tag/${TAG}"
elif [[ -n "${GITHUB_TOKEN:-}" ]]; then
  PAYLOAD="$(python3 - "$TAG" "$APP_NAME $TAG" "$NOTES" <<'PY'
import json, sys
print(json.dumps({
    "tag_name": sys.argv[1],
    "name": sys.argv[2],
    "body": sys.argv[3],
    "draft": False,
    "prerelease": False
}))
PY
)"

  RESP_FILE="$(mktemp "${TMPDIR:-/tmp}/claibum-gh-resp.XXXXXX.json")"
  HTTP_CODE="$(curl -sS -o "$RESP_FILE" -w "%{http_code}" \
    -X POST \
    -H "Accept: application/vnd.github+json" \
    -H "Authorization: Bearer ${GITHUB_TOKEN}" \
    -H "X-GitHub-Api-Version: 2022-11-28" \
    "https://api.github.com/repos/${REPO}/releases" \
    -d "$PAYLOAD")"

  if [[ "$HTTP_CODE" == "422" ]]; then
    # Release 已存在，改为获取现有 Release ID
    HTTP_CODE="$(curl -sS -o "$RESP_FILE" -w "%{http_code}" \
      -H "Accept: application/vnd.github+json" \
      -H "Authorization: Bearer ${GITHUB_TOKEN}" \
      -H "X-GitHub-Api-Version: 2022-11-28" \
      "https://api.github.com/repos/${REPO}/releases/tags/${TAG}")"
  fi

  if [[ "$HTTP_CODE" -lt 200 || "$HTTP_CODE" -ge 300 ]]; then
    print -u2 "错误: GitHub Release API 请求失败 (HTTP $HTTP_CODE):"
    cat "$RESP_FILE" >&2
    rm -f "$RESP_FILE"
    exit 1
  fi

  RELEASE_ID="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["id"])' "$RESP_FILE")"
  RELEASE_URL="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("html_url",""))' "$RESP_FILE")"
  rm -f "$RESP_FILE"

  for FILE_PATH in "${ASSETS[@]}"; do
    [[ -f "$FILE_PATH" ]] || continue
    FILE_NAME="$(basename "$FILE_PATH")"
    print "    上传附件: ${FILE_NAME} ..."
    case "$FILE_NAME" in
      *.zip) MIME="application/zip" ;;
      *.dmg) MIME="application/octet-stream" ;;
      *) MIME="text/plain" ;;
    esac
    UP_CODE="$(curl -sS -o /dev/null -w "%{http_code}" \
      -X POST \
      -H "Accept: application/vnd.github+json" \
      -H "Authorization: Bearer ${GITHUB_TOKEN}" \
      -H "X-GitHub-Api-Version: 2022-11-28" \
      -H "Content-Type: ${MIME}" \
      --data-binary "@${FILE_PATH}" \
      "https://uploads.github.com/repos/${REPO}/releases/${RELEASE_ID}/assets?name=${FILE_NAME}")"
    if [[ "$UP_CODE" -lt 200 || "$UP_CODE" -ge 300 ]]; then
      print -u2 "警告: 上传 ${FILE_NAME} 返回 HTTP ${UP_CODE}（如果同名附件已存在可先在网页删除后重试）"
    fi
  done
else
  print -u2 ""
  print -u2 "本地构建、打包与 Git Tag (${TAG}) 推送均已完成，但未检测到 GitHub CLI (gh) 或 GITHUB_TOKEN，因此尚未创建 GitHub Release。"
  print -u2 "打包文件位置: $(pwd)/${OUT_DIR}"
  print -u2 ""
  print -u2 "请任选以下方式完成最后一步自动推送："
  print -u2 "  方式 1（推荐，一次配置永久生效）:"
  print -u2 "    mkdir -p ~/.config/claibum && echo '你的GitHub_PAT' > ~/.config/claibum/github_token && chmod 600 ~/.config/claibum/github_token"
  print -u2 "    然后重新运行: ./publish-release.sh ${VERSION} \"${NOTES}\""
  print -u2 "  方式 2（安装 GitHub CLI）:"
  print -u2 "    brew install gh && gh auth login"
  exit 2
fi

print "==> [5/5] 发布完成！"
print "    Release 页面: ${RELEASE_URL}"
print "    所有已安装 CLAibum 的用户将在启动后 4 秒或运行中每 2 小时自动检测到 ${TAG}，并可一键下载升级重启。"
