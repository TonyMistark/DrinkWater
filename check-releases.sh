#!/bin/bash
# 查一个版本在两个远端上到底发了没有。
#
# 发版是两条腿：GitHub 走 gh，Gitee 走 publish-gitee.sh。只发一边的话，
# 国内用户查更新会看到「没有新版本」——这种漏发不报错，只会静默少一半人。
# 所以 make-app.sh 打完包顺手跑这个，把两边的状态摆出来。
#
# 用法：./check-releases.sh [版本，默认取 make-app.sh 里的]
# 退出码永远是 0：它是提醒，不是闸门，不能把构建整体弄失败。
set -uo pipefail
cd "$(dirname "$0")"

VERSION="${1:-}"
if [ -z "$VERSION" ]; then
    VERSION="$(sed -n 's/.*DW_VERSION:-\([0-9.]*\)}.*/\1/p' make-app.sh | head -1)"
fi

# 两个坑都在这个脚本里挡掉：
# 1. Gitee 对不存在的 tag 也回 200，正文是 `null`；GitHub 老老实实回 404。
#    所以判断靠正文里的 tag_name，不能只看状态码。
# 2. 刚建完的 release，GitHub 的 API 有几秒可见性延迟，立刻查会 404。
#    所以「没发」要复核一次，免得每次发完都假报漏发。
python3 - "$VERSION" <<'PY'
import json, sys, time, urllib.request, urllib.error

version = sys.argv[1]
tag = "v" + version
targets = [
    ("GitHub", "https://api.github.com/repos/TonyMistark/DrinkWater/releases/tags/" + tag,
     "gh release create {tag} dist/drinkwater-{version}.dmg --latest",
     "https://github.com/TonyMistark/DrinkWater/releases/tag/" + tag),
    ("Gitee", "https://gitee.com/api/v5/repos/Micestark/drink-water/releases/tags/" + tag,
     "./publish-gitee.sh {version} notes.md",
     "https://gitee.com/Micestark/drink-water/releases/tag/" + tag),
]


def probe(url):
    """返回 (状态, 说明)：状态是 yes / no / unknown。"""
    for attempt in range(2):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "drinkwater-release-check"})
            with urllib.request.urlopen(req, timeout=10) as resp:
                raw = resp.read().decode("utf-8", "replace")
            data = json.loads(raw) if raw.strip() else None
            if isinstance(data, dict) and data.get("tag_name") == tag:
                return "yes", ""
            if attempt == 0:
                time.sleep(3)          # 可能只是刚建完还没可见，再看一眼
                continue
            return "no", ""
        except urllib.error.HTTPError as e:
            if e.code == 404 and attempt == 0:
                time.sleep(3)
                continue
            if e.code == 404:
                return "no", ""
            return "unknown", "HTTP %d" % e.code
        except Exception as e:
            return "unknown", type(e).__name__
    return "unknown", ""


print("── 发布状态 " + tag)
results = {}
for name, url, hint, page in targets:
    state, detail = probe(url)
    results[name] = state
    if state == "yes":
        print("   %-7s ✓ 已发   %s" % (name, page))
    elif state == "no":
        print("   %-7s ✗ 没发   %s" % (name, hint.format(tag=tag, version=version)))
    else:
        print("   %-7s ? %s，发版后自己看一眼" % (name, detail or "查不到"))

if results.get("GitHub") == "yes" and results.get("Gitee") == "no":
    print("   ↑ 两边对不上：国内用户从 Gitee 查不到这一版，记得补发。")
elif results.get("Gitee") == "yes" and results.get("GitHub") == "no":
    print("   ↑ 两边对不上：GitHub 上还没有这一版，记得补发。")
PY
exit 0
