# reusable_components/INDEX（参考快照清单）

最后核对：2026-12-19 12:58（同步 BottomBarMaterial label 放宽为 ResourceStr；共 16 个文件：BlurredTitlePage 新增 `TITLE_LIST_START_OFFSET`、RefreshableList `listStartOffset`/`onRefreshFailure`/`clip(false)`；sha256 已与权威源对齐）

> 只读参考/复制，**不 import、不参与编译**。权威来源为 `entry/src/main/ets/`。

| 快照文件 | 权威来源 | 用途 | sha256(前16) |
|---|---|---|---|
| `reusable_components/components/BlurredTitlePage.ets` | `entry/src/main/ets/components/BlurredTitlePage.ets` | 渐变模糊顶栏（HdsNavigation + titleContent/pageContent，可选状态栏字色；导出 `TITLE_BAR_HEIGHT/CONTENT_MAX_WIDTH/PAGE_SIDE_PADDING/TITLE_LIST_START_OFFSET`） | `13a218dd97afcf16` |
| `reusable_components/components/GlassCapsule.ets` | `entry/src/main/ets/components/GlassCapsule.ets` | 原生玻璃胶囊（Navigation title 作用域 + ImmersiveMaterial） | `c6cfd4e5fb8b703a` |
| `reusable_components/components/SettingsPageLayout.ets` | `entry/src/main/ets/components/SettingsPageLayout.ets` | 设置页骨架（返回键 + 标题 + 状态栏字色 + 列表） | `5b92190a2be962c4` |
| `reusable_components/components/RefreshableList.ets` | `entry/src/main/ets/components/RefreshableList.ets` | 全高下拉刷新容器（Refresh + 自定义刷新头；`lanes` 多列、`listStartOffset`、`onRefreshFailure`、`clip(false)`、`bottomInset`/手势区留白、底栏双击触发） | `6fac692fd6f18919` |
| `reusable_components/components/TitlePageTabs.ets` | `entry/src/main/ets/components/TitlePageTabs.ets` | 标题页正文切换容器（原生 Tabs，共享底栏页签曲线与 300ms 基准时长） | `46a85f7d88304223` |
| `reusable_components/components/PhotoCard.ets` | `entry/src/main/ets/components/PhotoCard.ets` | `@Reusable` 照片卡片（占位图/骨架屏两档加载动画 + 多选圆形复选框） | `9faa9e2df06c7fed` |
| `reusable_components/components/FloatingTabBar.ets` | `entry/src/main/ets/pages/Index.ets`（提炼） | 底部悬浮导航栏外壳（HdsTabs + barFloatingStyle + gradientMask） | `dfd9b972723995e3` |
| `reusable_components/components/BlankHomePage.ets` | `entry/src/main/ets/pages/HomePage.ets`（删内容） | 首页骨架：渐变模糊顶栏 + 空内容区 | `cf47fabe68a956d5` |
| `reusable_components/common/ThemeMode.ets` | `entry/src/main/ets/common/ThemeMode.ets` | 主题三态 + preferences 持久化 + 状态栏联动 | `20a7ebae66ea0086` |
| `reusable_components/common/BottomBarMaterial.ets` | `entry/src/main/ets/common/BottomBarMaterial.ets` | 底栏 HDS 4 档 / 沉浸样式 5 档的选项、映射与持久化 | `588eb6f322696aa1` |
| `reusable_components/common/TravelLibrary.ets` | `entry/src/main/ets/common/TravelLibrary.ets` | 旅行照片导入/EXIF/分组/持久化 | `5840579b9a653c65` |
| `reusable_components/common/ThemeRules.ets` | `entry/src/main/ets/common/ThemeRules.ets` | 主题分组规则（依据/标签分离，行程/城市景点/节假日节气） | `20a4c0794b7a0166` |
| `reusable_components/common/DefaultTitle.ets` | `entry/src/main/ets/common/DefaultTitle.ets` | 默认打开标题栏 3 档（时间/地点/主题）选项、key 映射与持久化 | `394df12a72014ce3` |
| `reusable_components/common/PhotoLoadingAnimation.ets` | `entry/src/main/ets/common/PhotoLoadingAnimation.ets` | 照片加载动画 2 档（占位图 / 骨架屏）选项与持久化 | `7caca19600580343` |
| `reusable_components/common/PhotoGroupDataSource.ets` | `entry/src/main/ets/common/PhotoGroupDataSource.ets` | `LazyForEach` 照片分组数据源（`IDataSourcePrefetching`，按需挂载/预取） | `8103fccbcd542bd2` |
| `reusable_components/common/PhotoPreloader.ets` | `entry/src/main/ets/common/PhotoPreloader.ets` | 图片预解码单例（PixelMap 缓存，启动时并行预解码，默认上限 50） | `2ffc3aaba087de79` |

## 复制依赖提示

- `RefreshableList` 需祖先提供 `@Provide navigationIndicatorHeight`，并与 `BlurredTitlePage.ets` 同目录（使用其 `TITLE_BAR_HEIGHT/CONTENT_MAX_WIDTH/PAGE_SIDE_PADDING` 常量）；列表项通过 `listItems` Builder 传入。
- `PhotoCard` 依赖 `common/TravelLibrary.ets`、`common/PhotoLoadingAnimation.ets`、`common/PhotoPreloader.ets`，以及资源 `app.color.photo_placeholder_bg`、`app.color.photo_skeleton_bg`、`app.string.home_photo`；复制到新模块时需一并携带。
- `ThemeRules` 依赖 `common/TravelLibrary.ets` 的 `TravelPhoto/PhotoGroup`。
- `FloatingTabBar.ets` / `BlankHomePage.ets` 是从 `pages/Index.ets` / `pages/HomePage.ets` 提炼的模板，文件头已写明用法，不参与 `sync.sh` 自动覆盖。

## 复用步骤
1. 复制对应 `.ets` 到目标模块的 `src/main/ets/...`；
2. 按新位置调整相对 import（并补齐上节列出的依赖文件/资源）；
3. 遵循 `AGENTS.md`「组件一致性（强制）」；
4. entry 变更后执行 `bash reusable_components/sync.sh` 并更新本表。
