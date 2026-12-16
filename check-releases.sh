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

# Gitee 对不存在的 tag 也回 200，正文是 `null`；GitHub 老老实实回 404。
# 所以不能只看状态码，得看解析出来的东西里有没有这个 tag。
python3 - "$VERSION" <<'PY'
import json, sys, urllib.request, urllib.error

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

print("── 发布状态 " + tag)
codes = {}
for name, url, hint, page in targets:
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "drinkwater-release-check"})
        with urllib.request.urlopen(req, timeout=10) as resp:
            raw = resp.read().decode("utf-8", "replace")
        data = json.loads(raw) if raw.strip() else None
        published = isinstance(data, dict) and data.get("tag_name") == tag
        codes[name] = "yes" if published else "no"
        if published:
            print("   %-7s ✓ 已发   %s" % (name, page))
        else:
            print("   %-7s ✗ 没发   %s" % (name, hint.format(tag=tag, version=version)))
    except urllib.error.HTTPError as e:
        if e.code == 404:
            codes[name] = "no"
            print("   %-7s ✗ 没发   %s" % (name, hint.format(tag=tag, version=version)))
        else:
            codes[name] = "?"
            print("   %-7s ? HTTP %d，发版后自己看一眼" % (name, e.code))
    except Exception as e:
        codes[name] = "?"
        print("   %-7s ? 连不上（%s），发版后自己看一眼" % (name, type(e).__name__))

if codes.get("GitHub") == "yes" and codes.get("Gitee") == "no":
    print("   ↑ 两边对不上：国内用户从 Gitee 查不到这一版，记得补发。")
elif codes.get("Gitee") == "yes" and codes.get("GitHub") == "no":
    print("   ↑ 两边对不上：GitHub 上还没有这一版，记得补发。")
PY
exit 0
