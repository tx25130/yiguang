# reusable_components（可复用组件参考快照）

> **定位**：给 AI / 开发者**读取与复制**的参考目录。
> **禁止**：任何模块 `import` 本目录；不登记 `build-profile.json5`；不参与编译/打包。
> **权威实现**：仍在 `entry/src/main/ets/{components,common}/`；本目录只是副本，便于 entry 与 submodules **各自复制**复用。

## 快速预览

先看 `OVERVIEW.md`（一页速览：名称/一句话/关键参数/适用场景）。

## 目录结构
```
reusable_components/
  components/    BlurredTitlePage.ets  GlassCapsule.ets  SettingsPageLayout.ets
                 RefreshableList.ets  TitlePageTabs.ets  PhotoCard.ets
                 FloatingTabBar.ets   BlankHomePage.ets（后两个为提炼模板）
  common/        ThemeMode.ets  BottomBarMaterial.ets  TravelLibrary.ets  ThemeRules.ets
                 DefaultTitle.ets  PhotoLoadingAnimation.ets
                 PhotoGroupDataSource.ets  PhotoPreloader.ets
  INDEX.md       组件清单（快照路径 / 权威来源 / 用途 / sha256 / 复制依赖）
  sync.sh        从 entry 同步 14 个权威实现到本目录（不含两个提炼模板）
```

## 复用方式（只复制，不 import）
1. 打开 `INDEX.md` 找到目标组件与权威来源；
2. 把对应 `.ets` 复制到目标模块（entry 或 submodule）的 `src/main/ets/...`；
3. 在目标模块内改用**目标模块的相对路径** import（原文件里的相对 import 需按新位置调整）；
4. 按 `INDEX.md`「复制依赖提示」补齐关联文件与资源；
5. 遵守「组件一致性」：同一组件多处使用时，样式/动效/交互保持一致；改一处要同步其余。

## 维护
- entry 组件变更后，执行 `bash reusable_components/sync.sh` 刷新 14 个快照文件，并更新 `INDEX.md` 的 sha256 与日期。
- `components/FloatingTabBar.ets`、`components/BlankHomePage.ets` 是从 `pages/Index.ets`、`pages/HomePage.ets` 提炼的模板，不参与自动同步；源页结构变化时人工核对。
- 本目录**不进入构建**，因此不会影响 `assembleHap`；但复制进模块的代码会参与编译。
