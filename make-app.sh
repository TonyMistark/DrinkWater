#!/bin/zsh
# DrinkWater.app 构建脚本
# 用法：./make-app.sh [输出目录，默认 ./dist]

set -euo pipefail
cd "$(dirname "$0")"

OUT_DIR="${1:-dist}"
APP_NAME="DrinkWater"
DISPLAY_NAME="喝水提醒"
BUNDLE_ID="cn.ice.drinkwater.app"
VERSION="${DW_VERSION:-0.3.10}"

# 所有中间产物都放临时目录，结束（含失败）时整目录清掉：
# 输出目录里只留最终 dmg。
WORK="$(mktemp -d "${TMPDIR:-/tmp}/drinkwater-build.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

echo "── 1/4 release 编译…"
swift build -c release --disable-sandbox --product "$APP_NAME"
BIN=".build/release/$APP_NAME"

echo "── 2/4 组装 $APP_NAME.app（临时目录）…"
APP="$WORK/$APP_NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"

ICON="Assets/AppIcon.icns"
if [[ -f "$ICON" ]]; then
    cp "$ICON" "$APP/Contents/Resources/"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>     <string>$DISPLAY_NAME</string>
    <key>CFBundleIdentifier</key>      <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>         <string>$VERSION</string>
    <key>CFBundleShortVersionString</key> <string>$VERSION</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleExecutable</key>      <string>$APP_NAME</string>
    <key>LSMinimumSystemVersion</key>  <string>13.0</string>
    <key>LSApplicationCategoryType</key> <string>public.app-category.healthcare-fitness</string>
    <!-- Dock 入口常驻：顶栏项异常时也能从 Dock 打开面板 -->
    <key>LSUIElement</key>             <false/>
    <!-- 单实例交给 App 自己判断（见 SingleInstance）。不能用
         LSMultipleInstancesProhibited：同 bundle id 的旧实例还活着时，
         系统会拦住新进程、把点击转给旧实例，用户只看到「闪一下」。
         下面这个键标记本构建支持 show-panel 交接，旧版没有。 -->
    <key>DWHandoffListener</key>       <string>2</string>
    <key>NSHighResolutionCapable</key> <true/>
    <key>NSSupportsAutomaticTermination</key> <false/>
    <key>NSSupportsSuddenTermination</key>   <false/>
    <!-- 允许连接自建的 http 推送服务（ntfy / 内网 Webhook） -->
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key> <true/>
    </dict>
</dict>
</plist>
PLIST

if [[ -f "$ICON" ]]; then
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" >/dev/null
fi

echo "── 3/4 签名…"
IDENTITY="${DW_SIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
    IDENTITY=$(security find-identity -v -p codesigning | grep -oE '"[^"]+"' | head -1 | tr -d '"') || true
fi
if [[ -n "$IDENTITY" && "$IDENTITY" != "-" ]]; then
    codesign --force --options runtime --sign "$IDENTITY" "$APP"
    echo "   已用 $IDENTITY 签名"
else
    codesign --force --sign - "$APP"
    echo "   ad-hoc 签名"
fi

# 注册到 LaunchServices 的步骤已去掉：app 只存在于临时目录，
# 装上之后系统会在首次启动时按真实路径注册。

echo "── 4/4 校验并生成 dmg…"
codesign --verify --verbose "$APP" 2>&1 | tail -1

DMG="$OUT_DIR/drinkwater-$VERSION.dmg"
mkdir -p "$OUT_DIR"
# 输出目录只放 dmg：清掉旧脚本留下的 .app、索引标记和 Finder 杂项。
rm -rf "$OUT_DIR/$APP_NAME.app" "$OUT_DIR/.metadata_never_index" "$OUT_DIR/.DS_Store"
rm -f "$DMG"

# 标准拖拽安装布局：左边 DrinkWater.app，右边指向 /Applications 的符号链接。
# 窗口尺寸、图标位置、图标大小来自 Assets/DmgLayout.DS_Store——
# 它只按文件名记录（DrinkWater.app / Applications），换版本不用重新生成。
STAGE="$WORK/dmg"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applications"
cp Assets/DmgLayout.DS_Store "$STAGE/.DS_Store"

hdiutil create -volname "$DISPLAY_NAME $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
echo ""
echo "✓ 完成：${DMG}（版本 ${VERSION}）"
echo ""

# 发版要两条腿都走：GitHub 用 gh，Gitee 用 publish-gitee.sh。漏发一边不会报错，
# 只会让那一半用户查更新时看不到新版本，所以打完包顺手把两边状态摆出来。
# 这个检查永远返回 0，断网也不影响构建。
./check-releases.sh "$VERSION" || true
