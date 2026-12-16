#!/bin/bash
# 把 dist 里打好的安装包发到 Gitee Release。
#
# GitHub 那边用 gh（`gh release create v0.3.7 …`），Gitee 没有 CLI，走 API：
# 建 release → 传 dmg 附件。发版时两条都跑一遍，两边的版本才对得上。
#
# 用法：
#   ./publish-gitee.sh 0.3.7 [notes.md]
#   GITEE_TOKEN=xxxx ./publish-gitee.sh 0.3.7 [notes.md]   # 想临时换个令牌时
#
# 令牌在 Gitee 网页生成：设置 › 私人令牌 › 生成新令牌，勾上 projects。
# 不写进仓库、也不落文件：不给环境变量时就去本机钥匙串取
# （Gitee 网页登录存下的那条，服务名 gitee.com、账户 Micestark）。
set -euo pipefail

export DMG_NAME="drinkwater-${1}.dmg"
VERSION="${1:?用法: GITEE_TOKEN=... ./publish-gitee.sh <版本，如 0.3.7> [notes.md]}"
NOTES="${2:-}"
OWNER="Micestark"
REPO="drink-water"
TAG="v${VERSION}"
DMG="dist/drinkwater-${VERSION}.dmg"
API="https://gitee.com/api/v5/repos/${OWNER}/${REPO}"

[ -f "$DMG" ] || { echo "✗ 找不到 ${DMG}，先跑 ./make-app.sh"; exit 1; }

# 没给环境变量就从钥匙串里取，省得每次手动带令牌（也免得它出现在 shell 历史里）
if [ -z "${GITEE_TOKEN:-}" ]; then
    GITEE_TOKEN="$(security find-internet-password -s gitee.com -w 2>/dev/null || true)"
fi
[ -n "${GITEE_TOKEN:-}" ] || { echo "✗ 缺 GITEE_TOKEN：钥匙串里没有 gitee.com 这条，也没给环境变量"; exit 1; }

if [ -n "$NOTES" ] && [ -f "$NOTES" ]; then
    BODY="$(cat "$NOTES")"
else
    BODY="drinkwater-${VERSION}.dmg"
fi

echo "── 1/2 找或建 release ${TAG}…"
RELEASE_ID="$(
    curl -s -m 20 -G "${API}/releases/tags/${TAG}" --data-urlencode "access_token=${GITEE_TOKEN}" \
    | python3 -c 'import json,sys
try:
    data = json.load(sys.stdin)
except Exception:
    print("")
    raise SystemExit
print(data.get("id", "") if isinstance(data, dict) else "")'
)"

if [ -z "$RELEASE_ID" ]; then
    RELEASE_ID="$(
        curl -s -m 30 -X POST "${API}/releases" \
            --data-urlencode "access_token=${GITEE_TOKEN}" \
            --data-urlencode "tag_name=${TAG}" \
            --data-urlencode "name=v${VERSION}" \
            --data-urlencode "body=${BODY}" \
            --data-urlencode "target_commitish=main" \
        | python3 -c 'import json,sys
try:
    data = json.load(sys.stdin)
except Exception:
    print("")
    raise SystemExit
if isinstance(data, dict) and data.get("id"):
    print(data["id"])
else:
    print("", file=sys.stderr); print(json.dumps(data, ensure_ascii=False)[:400], file=sys.stderr)
    print("")'
    )"
fi
[ -n "$RELEASE_ID" ] || { echo "✗ 建 release 失败（令牌范围不对？tag ${TAG} 没推到 Gitee？）"; exit 1; }
echo "   release id=${RELEASE_ID}"

# 已经挂过同名 dmg 就别再传：Gitee 不去重，重传会在页面上堆出两条一样的
ALREADY="$(
    curl -s -m 20 -G "${API}/releases/tags/${TAG}" --data-urlencode "access_token=${GITEE_TOKEN}" \
    | python3 -c 'import json,sys,os
name = os.environ["DMG_NAME"]
try:
    data = json.load(sys.stdin)
except Exception:
    print(""); raise SystemExit
names = [a.get("name") for a in (data or {}).get("assets", [])]
print("yes" if name in names else "")'
)"
if [ "$ALREADY" = "yes" ]; then
    echo "── 2/2 ${TAG} 上已有 ${DMG##*/}，跳过上传"
    echo "✓ https://gitee.com/${OWNER}/${REPO}/releases/tag/${TAG}"
    exit 0
fi

echo "── 2/2 传附件 ${DMG}（$(du -h "$DMG" | cut -f1)）…"
curl -s --fail-with-body -m 300 -X POST "${API}/releases/${RELEASE_ID}/attach_files" \
    -F "access_token=${GITEE_TOKEN}" \
    -F "file=@${DMG}" \
| python3 -c 'import json,sys
raw = sys.stdin.read()
try:
    data = json.loads(raw)
except Exception:
    print("✗ 上传返回看不懂：", raw[:300]); raise SystemExit(1)
url = (data or {}).get("browser_download_url")
if not url:
    print("✗ 上传失败：", json.dumps(data, ensure_ascii=False)[:400]); raise SystemExit(1)
print("✓ https://gitee.com/Micestark/drink-water/releases/tag/v'"${VERSION}"'")
print("  " + url)'
