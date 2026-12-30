#!/bin/zsh
# Tango 发布脚本：升版本 → 提交 → 打 tag → 构建 → 打包 zip → 推送 GitHub 并创建 Release
#
# 用法:
#   ./release.sh 1.0.1 "修复截图闪退"      # 指定版本号 + 备注
#   ./release.sh --bump patch              # 当前版本自动 +1（patch/minor/major）
#
# 前置：gh CLI 已安装并登录（gh auth login），远程 origin 已指向 GitHub 仓库。
set -e
cd "$(dirname "$0")"

# ---------- 1. 计算版本 ----------
CUR="$(tr -d '[:space:]' < VERSION 2>/dev/null || echo 0.0.0)"
if [[ "$1" == "--bump" ]]; then
  PART="${2:-patch}"
  IFS=. read -r MA MI PA <<< "$CUR"
  case "$PART" in
    major) MA=$((MA+1)); MI=0; PA=0 ;;
    minor) MI=$((MI+1)); PA=0 ;;
    patch) PA=$((PA+1)) ;;
    *) echo "用法: $0 --bump patch|minor|major"; exit 1 ;;
  esac
  VER="$MA.$MI.$PA"
else
  VER="${1:-}"
fi
[[ "$VER" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || { echo "用法: $0 <x.y.z> [备注]  或  $0 --bump patch|minor|major"; exit 1; }
NOTES="${2:-Tango $VER}"
TAG="v$VER"

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "✗ 不是 git 仓库，先 git init 并配置 origin"; exit 1; }
git remote get-url origin >/dev/null 2>&1 || { echo "✗ 未配置 origin 远程仓库：git remote add origin <url>"; exit 1; }
if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
  echo "✗ 标签 $TAG 已存在"; exit 1
fi

# ---------- 2. 写版本、提交、打 tag ----------
echo "$VER" > VERSION
git add -A
git commit -m "release: $TAG — $NOTES" >/dev/null || echo "（无新变更，复用当前提交）"
git tag -a "$TAG" -m "$NOTES"

# ---------- 3. 构建 + 打包 ----------
./build.sh app
mkdir -p dist
ZIP="dist/Tango-$VER.zip"
rm -f "$ZIP"
ditto -c -k --keepParent build/Tango.app "$ZIP"
SHASUM="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
echo "已打包: $ZIP  (sha256: $SHASUM)"

# ---------- 4. 推送 + GitHub Release ----------
if ! command -v gh >/dev/null 2>&1 || ! gh auth status >/dev/null 2>&1; then
  echo ""
  echo "⚠️  gh CLI 未登录，已停在本地。完成以下步骤即可发布："
  echo "  1) gh auth login"
  echo "  2) git push origin HEAD --tags"
  echo "  3) gh release create $TAG $ZIP --title \"Tango $VER\" --notes \"$NOTES\""
  exit 0
fi

# 推送（网络不通时不报错退出：保留本地提交/tag/zip，稍后再推）
if ! git push origin HEAD || ! git push origin "$TAG"; then
  echo ""
  echo "⚠️  推送 GitHub 失败（网络不通）。本地提交与 tag $TAG 已就绪，稍后执行："
  echo "    git push origin HEAD v$VER"
  echo "    gh release create $TAG $ZIP --title \"Tango $VER\" --notes \"$NOTES\""
  exit 0
fi
gh release create "$TAG" "$ZIP" \
  --title "Tango $VER" \
  --notes "$NOTES" \
  --notes "SHA-256: \`$SHASUM\`" 2>/dev/null || gh release upload "$TAG" "$ZIP" --clobber
echo "✅ 已发布: $(gh release view "$TAG" --json url -q .url 2>/dev/null)"
