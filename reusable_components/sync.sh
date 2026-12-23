#!/usr/bin/env bash
# 从 entry 同步权威实现到本参考快照（只读参考目录，不参与编译）
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cp "$ROOT/entry/src/main/ets/components/BlurredTitlePage.ets"  "$ROOT/reusable_components/components/"
cp "$ROOT/entry/src/main/ets/components/GlassCapsule.ets"      "$ROOT/reusable_components/components/"
cp "$ROOT/entry/src/main/ets/components/SettingsPageLayout.ets" "$ROOT/reusable_components/components/"
cp "$ROOT/entry/src/main/ets/components/RefreshableList.ets"   "$ROOT/reusable_components/components/"
cp "$ROOT/entry/src/main/ets/components/TitlePageTabs.ets"     "$ROOT/reusable_components/components/"
cp "$ROOT/entry/src/main/ets/components/PhotoCard.ets"         "$ROOT/reusable_components/components/"
cp "$ROOT/entry/src/main/ets/common/ThemeMode.ets"             "$ROOT/reusable_components/common/"
cp "$ROOT/entry/src/main/ets/common/BottomBarMaterial.ets"     "$ROOT/reusable_components/common/"
cp "$ROOT/entry/src/main/ets/common/TravelLibrary.ets"         "$ROOT/reusable_components/common/"
cp "$ROOT/entry/src/main/ets/common/ThemeRules.ets"            "$ROOT/reusable_components/common/"
cp "$ROOT/entry/src/main/ets/common/DefaultTitle.ets"          "$ROOT/reusable_components/common/"
cp "$ROOT/entry/src/main/ets/common/PhotoLoadingAnimation.ets"  "$ROOT/reusable_components/common/"
cp "$ROOT/entry/src/main/ets/common/PhotoGroupDataSource.ets"  "$ROOT/reusable_components/common/"
cp "$ROOT/entry/src/main/ets/common/PhotoPreloader.ets"        "$ROOT/reusable_components/common/"
# FloatingTabBar.ets / BlankHomePage.ets 是从 Index/HomePage 提炼的模板，不随源码同步。
echo "synced $(date '+%F %T')"
