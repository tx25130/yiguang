# reusable_components 组件速览

> 快速预览用。**只读参考/复制，禁止 import、不参与编译**；权威实现仍在 `entry/src/main/ets/`。
> 详细来源、sha256 与复制依赖见 `INDEX.md`；规则见 `README.md`。
> 最后核对：2026-12-19（16 个文件与权威源同步：BlurredTitlePage 新增 `TITLE_LIST_START_OFFSET`，RefreshableList 新增 `listStartOffset`/`onRefreshFailure`/`clip(false)`）。

## UI 组件（8 个）

### 1. BlurredTitlePage —— 渐变模糊顶栏
- **一句话**：带滚动渐变模糊的页面外壳（标题栏 + 内容槽）。
- **关键参数**：`title`(标题文本)、`titleBarHeight`(默认 56)、`scrollers`(绑定滚动)、`statusBarContentColor`(可选状态栏字色)、`titleContent`(标题区 Builder)、`pageContent`(内容区 Builder)；导出 `TITLE_BAR_HEIGHT/CONTENT_MAX_WIDTH/PAGE_SIDE_PADDING`。
- **适合**：需要统一顶栏/模糊效果的新页面。
- **文件**：`components/BlurredTitlePage.ets`

### 2. GlassCapsule —— 原生玻璃胶囊
- **一句话**：右上角操作按钮的原生玻璃胶囊容器（`Navigation.title` 作用域 + `ImmersiveMaterial`）。
- **关键参数**：`capsuleWidth`(默认 88)、`capsuleHeight`(默认 36)、`content`(按钮内容)；样式读 `immersiveStyle`（5 档）。
- **适合**：页面右上角的图标按钮组。
- **文件**：`components/GlassCapsule.ets`

### 3. RefreshableList —— 下拉刷新容器
- **一句话**：包住 List 的全高自定义下拉刷新（`Refresh` + 刷新头，支持多列与底栏/手势区留白）。
- **关键参数**：`refreshRequest`(外部触发刷新)、`bottomInset`(底栏留白)、`laneCount`(列数，默认 1)、`listItemSpacing`、`listStartOffset`、`scroller`、`onRefresh`(刷新回调)、`listItems`(列表项 Builder)；需祖先 `@Provide navigationIndicatorHeight`。
- **适合**：首页/发现页信息流、按需分栏的列表页。
- **文件**：`components/RefreshableList.ets`

### 4. FloatingTabBar —— 底部悬浮导航栏
- **一句话**：封装 `HdsTabs` 的悬浮底栏外观（沉浸材质、圆角胶囊、去底部渐变遮罩）。
- **关键参数**：`controller`、`pages`(TabContent 集合，调用方提供 `.tabBar`)、`materialLevel`、`barHeight/barWidth/barSideMargin/barBottomMargin`、`onBarClick/onChange`。
- **适合**：任何需要底部悬浮导航的页面。
- **文件**：`components/FloatingTabBar.ets`

### 5. BlankHomePage —— 首页骨架（内容已删空）
- **一句话**：渐变模糊顶栏 + 空内容区的页面模板（原首页卡片/影像库全部删除）。
- **关键参数**：`titleBarHeight`、`scrollers`、`titleContent`(可放页签/胶囊)；`pageContent` 固定为空。
- **适合**：从零搭新首页/新页面时作起点。
- **文件**：`components/BlankHomePage.ets`（内含“接回页签 + 玻璃胶囊”的注释示例）

### 6. SettingsPageLayout —— 设置页骨架
- **一句话**：设置类页面的统一外壳（返回键 + 标题 + 状态栏字色 + 列表槽）。
- **关键参数**：`title`(默认“设置”)、`listContent`(列表项 Builder)；`isDarkMode` 自动决定状态栏字色。
- **适合**：设置首页与材质二级页这类“顶栏 + 选项列表”页面。
- **文件**：`components/SettingsPageLayout.ets`

### 7. TitlePageTabs —— 标题页正文切换容器
- **一句话**：把顶部标题页签与正文原生 `Tabs` 解耦，统一使用底栏页签的曲线与 300ms 基准时长。
- **关键参数**：`controller`、`initialIndex`、`pages`(TabContent 集合)、`onPageChange`；原生页签栏高度为 0，正文保留横滑。
- **适合**：首页、发现页这类“顶部标题 + 可横滑正文”的页面。
- **文件**：`components/TitlePageTabs.ets`

### 8. PhotoCard —— 照片卡片（可复用列表项）
- **一句话**：`@Reusable` 照片卡片，支持占位图/骨架屏两档加载动画和圆形多选复选框。
- **关键参数**：`photo`(TravelPhoto)、`isSelected`、`isMultiSelecting`、`onSelect`；`loadingAnimation` 读 `AppStorage` 的照片加载动画档位。
- **适合**：相册/影像库类网格或列表；需携带 `TravelLibrary/PhotoLoadingAnimation/PhotoPreloader` 与对应颜色、文案资源。
- **文件**：`components/PhotoCard.ets`

## 工具 / 服务模块（8 个）

### 9. ThemeMode —— 主题模式
- **一句话**：三态主题（system/light/dark）+ 持久化 + 状态栏联动。
- **常用 API**：`initTheme`、`saveThemeMode`、`applyThemeMode`、`syncThemeConfiguration`、`updateStatusBarColor`、`isDarkModeActive`。
- **适合**：主题切换、跟随系统、状态栏字色。
- **文件**：`common/ThemeMode.ets`

### 10. BottomBarMaterial —— 材质选项
- **一句话**：底栏/胶囊的材质档位选项、key 映射与持久化。
- **常用 API**：`HDS_LEVEL_OPTIONS`(4)、`IMMERSIVE_STYLE_OPTIONS`(5)、`materialLevelFromKey`/`levelFromKey`、`immersiveStyleFromKey`、`loadBottomBarSettings`、`saveBottomBarSetting`。
- **适合**：设置页的材质档位选择。
- **文件**：`common/BottomBarMaterial.ets`

### 11. TravelLibrary —— 旅行影像库服务
- **一句话**：相册导入 → 沙箱复制 → EXIF GPS → 索引持久化。
- **常用 API**：`importFromUris`、`loadPhotos`、`savePhotos`、`requestLocationPermission`、`formatDateSec`、`seasonOf`。
- **适合**：按时间/地点/主题分组的照片库。
- **文件**：`common/TravelLibrary.ets`

### 12. ThemeRules —— 主题分组规则
- **一句话**：按“行程 / 城市景点 / 节假日节气”依据分组，依据与标签分离、可扩展。
- **常用 API**：`ThemeBasis`、`resolveThemeGroups(photos)`、`parseCoordinates`、`THEME_BASIS_TRIP/CITY/HOLIDAY`、`UNGROUPED_LABEL`。
- **适合**：旅行照片的“主题”维度分组；同一照片可命中多个依据。
- **文件**：`common/ThemeRules.ets`

### 13. DefaultTitle —— 默认打开标题栏
- **一句话**：默认打开标题栏的 3 档（时间/地点/主题）选项、key 映射与持久化。
- **常用 API**：`DEFAULT_TITLE_OPTIONS`、`DEFAULT_TITLE_INDEX`、`titleIndexFromKey`、`isValidTitleKey`、`saveDefaultTitleSetting`、`loadDefaultTitleSetting`。
- **适合**：设置页“默认打开标题栏”选项与首页初始页签。
- **文件**：`common/DefaultTitle.ets`

### 14. PhotoLoadingAnimation —— 照片加载动画档位
- **一句话**：照片加载动画 2 档（占位图+LoadingProgress / 骨架屏）的选项与持久化。
- **常用 API**：`PHOTO_LOADING_OPTIONS`、`KEY_PHOTO_LOADING_ANIMATION`、`DEFAULT_PHOTO_LOADING_ANIMATION`、`savePhotoLoadingSetting`、`loadPhotoLoadingSetting`。
- **适合**：设置页“照片加载动画”选项与 `PhotoCard` 的加载样式。
- **文件**：`common/PhotoLoadingAnimation.ets`

### 15. PhotoGroupDataSource —— 照片分组懒加载数据源
- **一句话**：`LazyForEach` 照片分组数据源，按需挂载并支持预取，降低全量 `ForEach` 的内存峰值。
- **常用 API**：`PhotoGroupDataSource`、`notifyDataReload(groups)`、`totalCount/getData`、`prefetch/cancel`。
- **适合**：照片分组列表、长列表的分组渲染。
- **文件**：`common/PhotoGroupDataSource.ets`

### 16. PhotoPreloader —— 图片预解码缓存
- **一句话**：启动时并行预解码照片为 `PixelMap` 单例缓存，首页渲染 0 延迟。
- **常用 API**：`getInstance()`、`preload(photos, maxSize=50)`、`getCached(photoId)`、`isCached(photoId)`、`clear()`。
- **适合**：本地照片较多的列表；与 `PhotoCard` 配合使用。
- **文件**：`common/PhotoPreloader.ets`

## 怎么选（快速对照）
| 我要… | 用 |
|---|---|
| 统一顶栏 / 模糊标题 | `BlurredTitlePage` |
| 设置页骨架 | `SettingsPageLayout` |
| 底部悬浮导航栏 | `FloatingTabBar` |
| 从零搭新首页 | `BlankHomePage` |
| 右上角玻璃按钮组 | `GlassCapsule` |
| 下拉刷新列表（含多列） | `RefreshableList` |
| 顶部标题 + 正文横滑 | `TitlePageTabs` |
| 相册照片卡片 / 多选 | `PhotoCard` |
| 主题/深色切换 | `ThemeMode` |
| 材质档位设置 | `BottomBarMaterial` |
| 相册导入与分组 | `TravelLibrary` |
| 主题维度自动分组 | `ThemeRules` |
| 默认打开标题栏 | `DefaultTitle` |
| 照片加载动画档位 | `PhotoLoadingAnimation` |
| 分组列表懒加载 | `PhotoGroupDataSource` |
| 图片预解码缓存 | `PhotoPreloader` |

## 复用方式
复制对应 `.ets` 到目标模块 → 改相对 import → 遵守「组件一致性」；**不要 import 本目录**。
