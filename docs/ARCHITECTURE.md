# MyApplication20261215 架构分析（初学者版）

> 依据：实际读取仓库源码与配置整理（最后核对 2026-12-21：审查修复批次——备份 `submodules/_archive/entry_backup_review_20261221_084525`，详见 `docs/ai/REVIEW_FIXES_2026-12-21.md`。当前底栏为首页/发现/时光；首页为「时间/地点/主题」旅行影像库（单一 3 页 `TitlePageTabs`，无四栏目）；发现为「附近/本城市热门」两列本地推荐 + 详情浮层（无收藏）；时光为信箱/信纸/日历/收藏；设置首页七个入口（含图片切换动画/信箱布局/说明）；`PhotoPreloader` 支持去重/驱逐/代次保护，导入/删除/分享异步 I/O，`PhotoPreview` 原图预览，`RefreshableList` 支持可选 `onRefreshAsync`；缓存 `DiscoverFavorites.ets` 已删除）。
> 发现页数据源（2026-12-21 首屏优化核对）：`DiscoverPage` 启动先经 `common/DiscoverConfig.ets` 读取 rawfile `discover_config.json`（由 `scripts/gen-discover-config.sh` 从 `local.properties` 生成并 gitignore）；首屏先同步读 `common/DiscoverCache.ets`（preferences `discover_cache`，地点 TTL 5 分钟/城市 TTL 30 分钟）立即展示，新鲜期内不自动刷新，过期则后台远程刷新、失败保留缓存，无缓存时按原逻辑回退本地 `common/DiscoverPlaces.ets`；下拉/底栏双击刷新仍始终请求远程，失败保留旧列表并 Toast `discover_refresh_failed`。有配置经 `common/DiscoverRemote.ets` 走百度 Place API 2.0：附近用 `common/DiscoverLocation.ets`（定位权限会话内申请一次且并发共享；优先系统最后已知定位 10 分钟内，否则 `PRIORITY_LOCATING_SPEED` 3s 超时；内存坐标缓存 2 分钟 + 并发共享定位；WGS84→BD09），本城热门用 `common/DiscoverSort.ets` 排序；`BAIDU_CITY` 未配置时经 `common/DiscoverGeocode.ets` 以定位坐标调百度逆地理编码取城市（会话+磁盘缓存，失败不缓存）；逆地理与 Place API 的 HTTP 超时为 connect 3s/read 5s；远程每栏成功排序后写缓存。已接入 `INTERNET`/`APPROXIMATELY_LOCATION`/`LOCATION` 权限（`reason_location`）。`DiscoverConfigTest`、`DiscoverSortTest`、`DiscoverGeocodeTest`、`DiscoverCacheTest` 均已注册，Pura X View 实机 4/4、5/5、7/7、5/5 通过；`DiscoverPerf` 埋点日志不输出 AK/完整 URL/坐标。
> 事实以 `docs/ai/PROJECT_MAP.md` 为准；本文用于帮初学者快速建立"目录在讲什么、代码怎么跑起来"的直觉。
> 标注说明：`[现状]`=仓库当前真实存在；`[待确认]`=代码里无法确认、需另行核实。

## 0. AI 协作架构

> 目标：AI 构建时先查本地示例/文档、不靠猜；遇到不熟的组件在 `submodules/_demos/` 生成可运行 demo，挑选后再接入。

| 层次 | 落点 | 作用 |
|---|---|---|
| 示例索引 | `docs/ai/COMPONENT_INDEX.md` | 本地已有实现/示例清单 |
| 文档索引 | `docs/ai/DOC_INDEX.md` + `docs/vendor/harmonyos/26.0.0/` | 官方文档（版本+生效范围） |
| 门禁 | `AGENTS.md`「示例与文档优先」「demo 隔离红线」 | 强制先查后写 |
| demo 流程 | `docs/ai/DEMO_PLAYBOOK.md`、`DEMO_REGISTRY.md`、`submodules/_demos/` | 生成→选择→接入 |
| 构建隔离 | product `sample`（demo）/ `default`（仅 entry） | 防误打包 |
| 自动校验 | `scripts/check-isolation.sh` | 隔离红线自检 |

---

## 1. 架构总览

这个项目是 **HarmonyOS（鸿蒙）Stage 模型**应用，用 **ArkTS 语言 + ArkUI 界面框架**编写，SDK 与构建模型版本都是 **26.0.0**。

用大白话说：鸿蒙应用像一栋**精装公寓**——`UIAbility` 是"前台接待"（应用入口，负责开门、布置房间），`页面（Page）` 是"房间"，`组件（Component）` 是"家具"，`resources` 是"装修材料库"（颜色、文字、图片）。用户进门后先由接待（Ability）把你领到某个房间（Page），房间里摆放着各种家具（组件）。

一个关键区别：鸿蒙不是"网页刷新"，而是 Ability **一次性 `loadContent` 加载一个页面**，页面内部再用 `@State` 这类状态变量让界面"局部换内容"——类似房间里的灯，你按开关它就变，不需要重新装修整个房间。

当前仓库里的可运行/可复用单元 `[现状]`：

| 单元 | 类型 | 作用 | 入口 | 打包范围 |
| :--- | :--- | :--- | :--- | :--- |
| `entry` | HAP（主应用） | 应用主体：首页/发现/时光三个页签 + 两级设置页与说明页 | `EntryAbility` → `pages/Index`（另有路由页 `pages/SettingsPage` / `pages/MaterialSettingsPage` / `pages/NotesSettingsPage`） | product `default` |
| `entry_test` | feature（ohosTest） | 设备侧测试（hypium） | `ActsAbilityTest` | 随 `default` 测试构建 |
| `demo_bottom_nav` | feature HAP（样例） | 底部导航对比样例，可独立运行 | `DemoBottom_navAbility` → `pages/Bottom_navPage` | product `sample` |
| `bottom_nav_library` | HAR（组件库） | 被 `demo_bottom_nav` 复用的底部导航组件 | `Index.ets` 统一导出 | 随 demo |
| `demo_top_nav` | feature HAP（样例） | 顶部导航三方案对比，可独立运行 | `DemoTop_navAbility` → `pages/Top_navPage` | product `sample` |
| `top_nav_library` | HAR（组件库） | 被 `demo_top_nav` 复用的顶部导航组件 | `Index.ets` 统一导出 | 随 demo |
| `demo_top_tab_motion` | feature HAP（候选 demo） | 顶部标题动效三方案（已采纳"标题渐变"） | `DemoTop_tab_motionAbility` → `pages/Top_tab_motionPage` | product `sample` |
| `demo_refreshcompare` | feature HAP（候选 demo） | 下拉刷新两方案（已采纳方案 B） | `DemoRefreshcompareAbility` → `pages/RefreshcomparePage` | product `sample` |
| `demo_page_layouts` | feature HAP（候选 demo） | 页面布局九格式对比（单列/多列/瀑布流/栅格/分栏/换行/层叠/相对/吸顶） | `DemoPage_layoutsAbility` → `pages/Page_layoutsPage` | product `sample` |
| `demo_tabbar_layer` | feature HAP（候选 demo） | 模糊标题栏层 vs Tabs 原生 tabBar 层级验证 | `DemoTabbar_layerAbility` → `pages/Tabbar_layerPage` | product `sample` |

> `[现状]` 主工程 `entry` **零运行期依赖**，不依赖任何 demo/submodule（`entry/oh-package.json5` 的 `dependencies` 为空）。

---

## 2. 工程根目录介绍及解读

先看完整根目录长什么样（只画有意义的项，生成物合并展示）：

```
MyApplication20261215/
├── AppScope/                   应用全局配置（包名、版本、应用名、图标）
├── entry/                      主应用模块（HAP）：EntryAbility → pages/Index
├── submodules/
│   ├── _demos/
│   │   ├── _template/                新 demo 脚手架模板
│   │   ├── bottom_nav/               参考示例：底部导航
│   │   │   ├── demo_bottom_nav/      样例（feature HAP，可独立运行）
│   │   │   └── bottom_nav_library/   组件库（HAR）
│   │   ├── top_nav/                  参考示例：顶部导航
│   │   │   ├── demo_top_nav/         样例（feature HAP）
│   │   │   └── top_nav_library/      组件库（HAR）
│   │   ├── top_tab_motion/           候选 demo：标题动效三方案（已采纳）
│   │   ├── refreshcompare/           候选 demo：下拉刷新两方案（已采纳）
│   │   ├── page_layouts/             候选 demo：页面布局九格式（未真机运行）
│   │   └── tabbar_layer/             候选 demo：模糊标题栏层 vs 原生 tabBar（Mate 80 实机已验证）
│   ├── _archive/
│   │   ├── entry_backup_2026-12-18_03-54-02/   entry 无 build 备份（不含 build/，不参与构建）
│   │   └── entry_backup_review_20261221_084525/ 2026-12-21 审查修复前 entry 备份（不参与构建）
├── docs/
│   ├── ai/                     项目事实源（PROJECT_MAP / RUNBOOK / SCOPE / 索引 / 台账）
│   ├── assets/                 文档用图（如 purax-entry-run.jpeg 真机截图）
│   ├── vendor/harmonyos/26.0.0/  官方文档快照目录（含 _TEMPLATE.md）
│   └── ARCHITECTURE.md         本文档
├── reusable_components/        可复用组件参考快照（只读复制、禁止 import、不参与编译）
├── _collab_eval/               多智能体协作评测沙箱（非产品代码，见 §7）
├── scripts/                    check-isolation.sh / new-demo.sh
├── hvigor/                     Hvigor 构建模型配置（modelVersion 等）
├── oh_modules/                 第三方依赖（ohpm 生成，别手改）
├── .hvigor/ .idea/ .deveco/ .bitfun/   本机/工具生成物（别手改）
├── build-profile.json5         工程级构建配置（product、SDK、模块清单、签名）
├── oh-package.json5            工程级依赖清单（测试框架）
├── oh-package-lock.json5       依赖版本锁定（自动生成）
├── hvigorfile.ts               工程级构建任务入口
├── code-linter.json5           代码检查规则
├── local.properties            本机路径配置（不入库）
├── README.md                   文档导航入口
└── AGENTS.md                   协作与修改规则
```

逐项解释（每个都是"这是啥 → 有什么用 → 💡 新手提示"）：

📁 **AppScope/** — 应用"户口本"
   放整个应用统一的东西：`app.json5` 里有包名 `com.tx.yiguang`、版本号 1.2.0、应用图标和应用名；`resources/` 里是全局图标素材（`background.png`/`foreground.png`/`layered_image.json`）。
   💡 新手提示：改应用显示名或版本号看 `AppScope/app.json5`，不要在别的模块里找。

📁 **entry/** — 主应用模块（HAP）
   整个 App 的主体代码。`src/main/ets/` 下是 ArkTS 代码（Ability、页面、组件、工具函数），`src/main/resources/` 是资源，`src/ohosTest/` 是测试。详细拆解见 §2.1。
   💡 新手提示：你日常写业务代码，基本都在 `entry/src/main/ets/` 里。

📁 **submodules/_demos/** — 参考示例与候选 demo
   每个 demo 是"可独立构建/运行"的子工程，只挂 product `sample`，**不随主应用打包**。结构与命名规范见 `submodules/README.md`。
   💡 新手提示：想看"底部导航/顶部导航/刷新/标题动效怎么写"就看这里；`entry` 不依赖它们。

📁 **docs/ai/** — 项目"事实源"（重要！）
   团队约定的权威文档：`PROJECT_MAP.md`（版本/入口链/约定）、`RUNBOOK.md`（构建/运行/测试命令与报错表）、`SCOPE.md`（做什么/不做什么）、`COMPONENT_INDEX.md`/`DOC_INDEX.md`（查示例/查文档）、`DEMO_PLAYBOOK.md`/`DEMO_REGISTRY.md`（demo 流程与台账）、`kickoff-check.md`。
   💡 新手提示：遇到"版本多少、怎么跑、能不能做"，先读这里，别猜、别信旧对话。

📁 **hvigor/** — 构建工具配置
   `hvigor-config.json5` 声明构建模型版本（本项目 `26.0.0`）。它必须和根 `oh-package.json5` 的 `modelVersion` 保持一致。
   💡 新手提示：这个文件别乱改版本，改错会直接构建失败（原因见 RUNBOOK 报错表）。

📄 **build-profile.json5** — 工程"总施工图"
   定义 product（`default` / `sample`）、SDK 版本（26.0.0）、包含哪些模块（entry 与全部 demo/HAR），以及**签名配置**。
   💡 新手提示：签名里有证书路径和口令，**不要复制到文档或聊天里**。

📄 **oh-package.json5** — 工程"采购清单"
   记录用到的第三方库。本项目运行期没有第三方依赖，只有测试用的 `@ohos/hypium`、`@ohos/hamock`。
   💡 新手提示：想加依赖，改这里再 `ohpm install`；`oh-package-lock.json5` 是自动生成的锁定文件，别手改。

📄 **local.properties** — 本机路径配置
   DevEco Studio 自动生成，记录本机 SDK 路径等，**不应入库**。
   💡 新手提示：换电脑会重新生成，别把它提交到版本库。

📁 **oh_modules/ 与 .hvigor/ .idea/ .deveco/ .bitfun/** — 生成物/本机配置
   `oh_modules/` 是依赖包，`.hvigor/` 是构建缓存，`.idea/`/`.deveco/` 是 IDE 配置。都由工具生成。
   💡 新手提示：这些**不要手改**，删了会自动重建。

---

### 2.1 entry 主模块内部结构

```
entry/
├── build-profile.json5         模块级构建配置（targets：default + ohosTest；release 混淆）
├── hvigorfile.ts               本模块的构建任务入口
├── oh-package.json5            模块依赖清单（无运行期依赖）
├── obfuscation-rules.txt       代码混淆时"别改动的名单"
└── src/
    ├── main/
    │   ├── module.json5            模块声明：EntryAbility、设备类型(phone/tablet/2in1)、页面清单
    │   ├── ets/
    │   │   ├── entryability/
    │   │   │   └── EntryAbility.ets      应用生命周期入口（开窗口 + 载入 pages/Index + 初始化主题）
    │   │   ├── pages/
    │   │   │   ├── Index.ets             主壳：HdsTabs 沉浸悬浮底栏（首页/发现/时光）
    │   │   │   ├── HomePage.ets          首页：旅行影像库（时间/地点/主题，单一 3 页 Tabs）
    │   │   │   ├── DiscoverPage.ets      发现：两栏「附近 / 本城市热门」（选中图片卡 + 两列推荐网格 + 详情浮层）
    │   │   │   ├── MinePage.ets          时光：信箱/信纸/日历/收藏；顶栏胶囊（主题循环 + 设置入口）
    │   │   │   ├── SettingsPage.ets      设置首页（七入口：底栏材质/沉浸样式/照片加载动画/默认标题/图片切换动画/信箱布局/说明）
    │   │   │   ├── MaterialSettingsPage.ets  设置二级页（按路由参数显示对应档位）
    │   │   │   └── NotesSettingsPage.ets 设置说明页（只读已知问题）
    │   │   ├── components/
    │   │   │   ├── BlurredTitlePage.ets  HdsNavigation 渐变模糊顶栏（页签/设置共用）
    │   │   │   ├── GlassCapsule.ets      原生玻璃胶囊（Navigation title + ImmersiveMaterial）
    │   │   │   ├── RefreshableList.ets   Refresh 自定义刷新头（发现/时光使用，可选异步刷新协议）
    │   │   │   ├── TitlePageTabs.ets     标题页正文切换容器（原生 Tabs）
    │   │   │   ├── PhotoCard.ets         @Reusable 照片卡片（占位图/骨架屏 + 多选）
    │   │   │   ├── PhotoPreview.ets      全屏图片预览（原图 + 滑动切图 + 缩放）
    │   │   │   ├── SettingsPageLayout.ets 两级设置页共用骨架（返回键+标题+列表）
    │   │   │   └── README.md             组件目录约定
    │   │   └── common/
    │   │       ├── ThemeMode.ets         三态主题 + 持久化 + 状态栏联动
    │   │       ├── BottomBarMaterial.ets 材质档位选项/映射/持久化
    │   │       ├── TravelLibrary.ets     相册导入 → 沙箱 → EXIF GPS → 索引持久化（异步 fileIo）
    │   │       ├── ThemeRules.ets        主题分组规则（行程/城市景点/节假日节气）
    │   │       ├── DiscoverPlaces.ets    发现页本地推荐数据（本地回退数据源）
    │   │       ├── DiscoverRepository.ets 发现页本地数据出口（异步加载/本地回退/请求序号应用/选中项解析）
    │   │       ├── DiscoverConfig.ets    发现页 rawfile 远程配置解析/加载
    │   │       ├── DiscoverCache.ets     发现页每栏结果/城市 preferences 持久化缓存（TTL/解析纯函数）
    │   │       ├── DiscoverLocation.ets  发现页定位权限/定位/BD-09 转换（最后已知优先、3s 超时、内存缓存/并发共享）
    │   │       ├── DiscoverGeocode.ets   定位坐标→百度逆地理编码取城市（会话+磁盘缓存，HTTP 3s/5s）
    │   │       ├── DiscoverSort.ets      本城热门综合排序
    │   │       ├── DiscoverRemote.ets    发现页 View loader 与远程 loader（独立文件避免循环 import）
    │   │       ├── PhotoLoadingAnimation.ets 照片加载动画档位
    │   │       ├── DefaultTitle.ets      默认打开标题栏档位
    │   │       ├── HeroSwitchAnimation.ets 图片切换动画 5 档 + 转场工厂
    │   │       ├── MailboxLayout.ets     时光信箱布局 5 档
    │   │       ├── MailboxReveal.ets     新信掉落已播记录
    │   │       ├── TimeLetter.ets        本机信件模型/持久化
    │   │       ├── TimePaper.ets         信纸模板（仅 getAllPaperTemplates）
    │   │       ├── PreviewSession.ets    预览会话键与恢复延迟常量
    │   │       ├── PhotoGroupDataSource.ets LazyForEach 分组数据源
    │   │       ├── PhotoPreloader.ets    图片预解码缓存（去重/驱逐/代次保护）
    │   │       └── FormatDuration.ets    时长格式化纯函数（评测产物，当前无引用，见 §7）
    │   └── resources/
    │       ├── base/               浅色（默认）资源：color / string / float / media / profile
    │       └── dark/               深色模式资源：color
    └── ohosTest/
        ├── module.json5            测试模块声明（模块名 entry_test）
        └── ets/test/
            ├── Ability.test.ets    测试用例（describe('ActsAbilityTest')）
            ├── ThemeRules.test.ets 主题分组规则测试（describe('ThemeRulesTest')）
            ├── TravelLibrary.test.ets 旅行影像库纯函数测试（formatDateSec/seasonOf）
            ├── DiscoverRepository.test.ets 发现页数据仓库测试（12 用例）
            ├── DiscoverConfig.test.ets 发现页配置解析测试（4 用例）
            ├── DiscoverSort.test.ets 本城热门排序测试（5 用例）
            ├── DiscoverGeocode.test.ets 发现页逆地理编码测试（7 用例）
            ├── DiscoverCache.test.ets 发现页缓存解析/TTL 测试（5 用例）
            └── List.test.ets       测试用例汇总入口
```

- `module.json5`：告诉系统"这个模块叫什么、有哪些 Ability、支持什么设备、页面清单在哪"。`mainElement: EntryAbility` 表示启动入口是它。
- `pages/`：`Index.ets`、`SettingsPage.ets`、`MaterialSettingsPage.ets`、`NotesSettingsPage.ets` 是 `@Entry` 页面并登记在 `base/profile/main_pages.json`；`HomePage/DiscoverPage/MinePage` 是普通 `@Component`，由 `Index` 作为 `TabContent` 使用，**不登记页面清单**。设置两级页之间用 `router.pushUrl({url:'pages/MaterialSettingsPage', params:{settingKey}})` 传递参数，说明页用 `router.pushUrl({url:'pages/NotesSettingsPage'})`，返回用 `router.back()`。
- `components/`：从 demo 提升上来的可复用组件（非 `@Entry`）。
- `resources/base|dark`：同一份资源准备两套（浅色/深色），系统按当前主题自动挑。代码里用 `$r('app.color.xxx')` 取用。
   💡 新手提示：**文字和颜色不要硬编码**，放进 `resources/base/element/` 的 `string.json`/`color.json`，再 `$r(...)` 引用。
- `src/ohosTest/`：鸿蒙的**设备侧测试**（跑在真机/模拟器上），和普通"单元测试"目录不同。
   💡 新手提示：本工程没有 `entry/src/test`，所以不能用 `hvigorw test`，要按 RUNBOOK §3 的三步跑 ohosTest。

### 2.2 demo 子工程内部结构（以 bottom_nav 为模板）

```
submodules/_demos/bottom_nav/
├── demo_bottom_nav/                  可独立运行的样例（feature HAP）
│   └── src/main/
│       ├── module.json5              声明 DemoBottom_navAbility、pages
│       ├── ets/
│       │   ├── entryability/
│       │   │   └── DemoBottom_navAbility.ets   样例入口（载入 Bottom_navPage）
│       │   └── pages/
│       │       ├── Bottom_navPage.ets          入口页
│       │       └── Bottom_navBasicPage.ets     附加页：纵向排列展示方案
│       └── resources/base|dark/...       样例自己的文字/颜色/图标
│
└── bottom_nav_library/               组件库（HAR，被 demo 复用）
    ├── Index.ets                    库的"总出口"，对外导出组件
    ├── build-profile.json5 / hvigorfile.ts / oh-package.json5
    ├── consumer-rules.txt / obfuscation-rules.txt   混淆规则
    └── src/main/
        ├── module.json5             声明这是 har 类型
        ├── ets/components/          7 个组件（Index.ets 导出 6 个）
        └── resources/base|dark/...  组件库自己的文字/颜色/图标（含 ic_home/ic_search/ic_mine.svg）
```

💡 新手提示：`bottom_nav_library` 的 `oh-package.json5` 里 `main: "Index.ets"` 表示"别人 import 这个库时，从这个文件入口拿东西"。所以样例里一句 `import { TabsCustomBarDemo } from 'bottom_nav_library'` 就能用。

其余四个 demo 结构相同、各有自己的入口页：

| demo | 入口 Ability | 入口页 | 内容 |
|---|---|---|---|
| `demo_top_nav` | `DemoTop_navAbility` | `pages/Top_navPage` | Navigation 标题栏 / Tabs 顶部页签 / HdsNavigation 模糊三方案切换器 |
| `demo_top_tab_motion` | `DemoTop_tab_motionAbility` | `pages/Top_tab_motionPage` | 跟手下划线 / 标题渐变 / 滑动胶囊三方案对比 |
| `demo_refreshcompare` | `DemoRefreshcompareAbility` | `pages/RefreshcomparePage` | 方案 A `SwipeRefresherV2` / 方案 B `Refresh` |
| `demo_page_layouts` | `DemoPage_layoutsAbility` | `pages/Page_layoutsPage` | 九种页面布局格式（参数层 `Page_layoutsPolicy.ets`） |
| `demo_tabbar_layer` | `DemoTabbar_layerAbility` | `pages/Tabbar_layerPage` | 模糊标题栏层 vs Tabs 原生 tabBar（变体 A/B） |

---

## 3. 组件介绍

### 3.1 组件清单（主工程）

| 组件 / 单元 | 文件路径 | 类型 | 职责（大白话） |
| :--- | :--- | :--- | :--- |
| EntryAbility | `entry/src/main/ets/entryability/EntryAbility.ets` | UIAbility（入口） | "前台接待"：创建窗口、隐藏系统标题栏、载入首页、初始化主题 |
| Index | `entry/src/main/ets/pages/Index.ets` | `@Entry @Component` 页面 | 主壳：HdsTabs 沉浸悬浮底栏 + 三个页签，计算底栏留白/列数 |
| HomePage | `entry/src/main/ets/pages/HomePage.ets` | `@Component` | 首页：单行页签（时间/地点/主题）+ 单一 3 页 Tabs（`TitlePageTabs`）；旅行影像库导入/异步文件 I/O/去重/多选删除/分享/分组 + 右上角玻璃胶囊；无刷新能力 |
| DiscoverPage | `entry/src/main/ets/pages/DiscoverPage.ets` | `@Component` | 发现：两栏「附近 / 本城市热门」（选中图片卡 + 两列推荐网格；有 rawfile 配置经 `DiscoverRemote` 走百度 Place API 2.0，无配置/失败回退 `DiscoverPlaces.ets` 本地数据；首屏失败回退本地数据，刷新走 `RefreshableList.onRefreshAsync`、失败 Toast `discover_refresh_failed` 保留旧列表，每栏 `columnRequests` 请求序号防旧响应回写，选中项按 id 保留否则回退首个；选中态/详情浮层无收藏；转场由设置「图片切换动画」5 档决定 `heroSwitchTransition`；刷新由底栏双击/下拉触发，空态提示可刷新） |
| MinePage | `entry/src/main/ets/pages/MinePage.ets` | `@Component` | 时光：信箱（5 种布局 + 新信掉落动画）/信纸/日历/收藏四栏，本机写信与到期阅读；顶栏胶囊（主题循环 + 设置入口）+ 侧边浮动写信按钮 |
| SettingsPage | `entry/src/main/ets/pages/SettingsPage.ets` | `@Entry @Component` 页面 | 设置首页：`HdsListItemCard` 七个入口（底栏材质/沉浸样式/照片加载动画/默认打开标题栏/图片切换动画/信箱布局/说明），前六项进二级页并传 `settingKey` |
| MaterialSettingsPage | `entry/src/main/ets/pages/MaterialSettingsPage.ets` | `@Entry @Component` 页面 | 设置二级页：按 `settingKey` 显示底栏 HDS 4 档 / 沉浸样式 5 档 / 加载动画 2 档 / 默认标题 3 档 / 图片切换动画 5 档 / 信箱布局 5 档，选中写 preferences |
| NotesSettingsPage | `entry/src/main/ets/pages/NotesSettingsPage.ets` | `@Entry @Component` 页面 | 设置说明页：只读展示已知问题（多选仅横滑多选、未接入官方一镜到底动画、发现页暂未接入华为 Map Kit（系统能力）） |
| BlurredTitlePage | `entry/src/main/ets/components/BlurredTitlePage.ets` | `@Component` | 共用的 HdsNavigation 渐变模糊顶栏 + 内容插槽（可选状态栏字色） |
| GlassCapsule | `entry/src/main/ets/components/GlassCapsule.ets` | `@Component` | 原生玻璃胶囊：`Navigation.title` 作用域 + `systemMaterial(ImmersiveMaterial)`，不支持时回退模糊 |
| RefreshableList | `entry/src/main/ets/components/RefreshableList.ets` | `@Component` | 下拉/双击刷新容器：`Refresh` + 自定义 `LoadingProgress` 刷新头；可选 `onRefreshAsync` 异步刷新协议，失败走 `onRefreshFailure` 并收起 |
| PreviewSession | `entry/src/main/ets/common/PreviewSession.ets` | 常量（无 UI） | 图片预览会话 AppStorage 键与恢复延迟常量（避免组件反向依赖页面） |
| PhotoPreview | `entry/src/main/ets/components/PhotoPreview.ets` | `@Component` | 全屏图片预览：原图 `file://` 加载、左右滑切图、双指缩放、一镜到底飞入飞回、定时器清理 |
| TitlePageTabs | `entry/src/main/ets/components/TitlePageTabs.ets` | `@Component` | 标题页正文切换容器：原生 `Tabs`，共享底栏页签曲线与 300ms 基准时长 |
| PhotoCard | `entry/src/main/ets/components/PhotoCard.ets` | `@Reusable @Component` | 照片卡片：占位图/骨架屏两档加载动画 + 圆形多选复选框 |
| SettingsPageLayout | `entry/src/main/ets/components/SettingsPageLayout.ets` | `@Component` | 两级设置页共用骨架：返回键 + 标题 + 状态栏字色 + 列表 |
| ThemeMode | `entry/src/main/ets/common/ThemeMode.ets` | 工具（无 UI） | 三态主题 system/light/dark + preferences 持久化 + 状态栏联动 |
| BottomBarMaterial | `entry/src/main/ets/common/BottomBarMaterial.ets` | 工具（无 UI） | 底栏 HDS 4 档 / 沉浸样式 5 档的选项、key 映射与持久化 |
| TravelLibrary | `entry/src/main/ets/common/TravelLibrary.ets` | 工具（无 UI） | 相册导入 → 异步沙箱复制 → EXIF GPS/季节主题 → preferences 索引；`requestMediaLocationPermission`（媒体位置权限）；去重/清理/删除 |
| ThemeRules | `entry/src/main/ets/common/ThemeRules.ets` | 工具（无 UI） | 主题分组依据与标签（行程/城市景点/节假日节气） |
| DiscoverPlaces | `entry/src/main/ets/common/DiscoverPlaces.ets` | 工具（无 UI） | 发现页本地推荐数据（附近/本城市热门，当前经 `DiscoverRepository` 作为本地回退数据源，无网络） |
| DiscoverRepository | `entry/src/main/ets/common/DiscoverRepository.ets` | 工具（无 UI） | 发现页本地数据出口：`loadDiscoverColumn`/`loadLocalDiscoverColumn`/`loadDiscoverColumnWithFallback`/`applyDiscoverColumnLoad`/`resolveSelectedPlaceId` 等；远程 View loader 在独立 `DiscoverRemote.ets`，避免循环 import |
| DiscoverCache | `entry/src/main/ets/common/DiscoverCache.ets` | 工具（无 UI） | 发现页持久化缓存：preferences `discover_cache` 存每栏 DTO 列表（`places_v1_<col>`，`savedAt`）与城市（`city_v1`）；地点 TTL 5 分钟、城市 TTL 30 分钟；读失效/解析失败返回 null，写入失败不影响展示；纯函数 `parseCachedPlaces`/`parseCachedCity`/`isDiscoverCacheFresh` |
| DiscoverGeocode | `entry/src/main/ets/common/DiscoverGeocode.ets` | 工具（无 UI） | 本城热门城市自动获取：`buildReverseGeocodeUrl`/`parseReverseGeocodeCity`（city 空回退 province）/`fetchCityByLocation`（失败捕获返回 undefined，HTTP 超时 3s/5s）/`getOrFetchCurrentCity`（`BAIDU_CITY` 优先、会话内存按 AK 缓存 → 磁盘城市缓存 30 分钟 → 定位后逆地理编码，成功写磁盘缓存、失败不缓存） |
| PhotoLoadingAnimation | `entry/src/main/ets/common/PhotoLoadingAnimation.ets` | 工具（无 UI） | 照片加载动画 2 档选项/映射/持久化 |
| DefaultTitle | `entry/src/main/ets/common/DefaultTitle.ets` | 工具（无 UI） | 默认打开标题栏 3 档选项/映射/持久化 |
| PhotoGroupDataSource | `entry/src/main/ets/common/PhotoGroupDataSource.ets` | 工具（无 UI） | `LazyForEach` 分组数据源（预取/按需挂载） |
| PhotoPreloader | `entry/src/main/ets/common/PhotoPreloader.ets` | 工具（无 UI） | 图片预解码缓存（PixelMap 单例，默认上限 50；并发去重、容量约束、`evict/evictMany/clear` 释放与代次防回写） |
| HeroSwitchAnimation / MailboxLayout / MailboxReveal / TimeLetter / TimePaper | `entry/src/main/ets/common/` | 工具（无 UI） | 图片切换动画 5 档 / 信箱布局 5 档 / 新信掉落记录 / 本机信件 / 信纸模板（`TimePaper` 旧选择持久化导出已删除） |
| FormatDuration | `entry/src/main/ets/common/FormatDuration.ets` | 纯函数（无 UI） | 秒数→时长字符串；评测产物，当前无引用（§7） |

### 3.2 组件嵌套关系（谁包着谁）

**主应用（entry）：**

```
┌──────────────────────────────────────────────────────────────┐
│  EntryAbility.ets（入口：开窗口 + setWindowDecorVisible(false)│
│                    + initTheme 初始化主题）                     │
│  └─ loadContent('pages/Index')                                │
│      ┌──────────────────────────────────────────────────────┐ │
│      │  Index.ets（主壳）                                     │ │
│      │  └─ HdsTabs（barPosition End / barOverlap / 沉浸材质） │ │
│      │      ├─ TabContent 0 → HomePage                        │ │
│      │      │    └─ BlurredTitlePage（单行页签 + GlassCapsule）│ │
│      │      │         └─ TitlePageTabs 3 页：时间/地点/主题影像库（无刷新） │
│      │      ├─ TabContent 1 → DiscoverPage                   │ │
│      │      │    └─ BlurredTitlePage → TitlePageTabs → 2× RefreshableList │
│      │      └─ TabContent 2 → MinePage                       │ │
│      │           └─ BlurredTitlePage（右上 GlassCapsule：主题/设置）│
│      └──────────────────────────────────────────────────────┘ │
│  MinePage 齿轮 → router.pushUrl → SettingsPage                 │
│      └─ SettingsPageLayout → HdsListItemCard 七项              │
│           ├─ router.pushUrl(params) → MaterialSettingsPage     │
│           │    └─ SettingsPageLayout → 选项列表（HDS 4 / 样式 5 / 加载 2 / 标题 3 / 切换动画 5 / 信箱布局 5）│
│           └─ router.pushUrl → NotesSettingsPage（只读说明）     │
└──────────────────────────────────────────────────────────────┘
```

**样例（demo_bottom_nav + bottom_nav_library）：**

```
┌──────────────────────────────────────────────────────────────┐
│  DemoBottom_navAbility.ets（样例入口）                        │
│  └─ loadContent('pages/Bottom_navPage')                      │
│      ┌────────────────────────────────────────────────────┐  │
│      │  Bottom_navPage / Bottom_navBasicPage（样例页面）    │  │
│      │  ├─ TabsCustomBarDemo      ← bottom_nav_library    │  │
│      │  ├─ TabsSystemBarDemo      ← bottom_nav_library    │  │
│      │  ├─ NavigationToolbarDemo  ← bottom_nav_library    │  │
│      │  └─ FloatingNav*Demo ×3    ← bottom_nav_library    │  │
│      └────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────────┘
```

### 3.3 整体分层架构图（Mermaid）

```mermaid
graph TD
    subgraph L1["入口 / Ability 层（紫）"]
        EA["EntryAbility<br/>entry HAP"]
        NA["DemoBottom_navAbility<br/>sample HAP"]
        TA["DemoTop_navAbility"]
        MA["DemoTop_tab_motionAbility"]
        RA["DemoRefreshcompareAbility"]
        PA["DemoPage_layoutsAbility"]
        LA["DemoTabbar_layerAbility"]
    end
    subgraph L2["展示层（蓝）：页面 + 组件"]
        IDX["Index<br/>@Entry"]
        HP["HomePage"]
        DP["DiscoverPage"]
        MP["MinePage"]
        SP["SettingsPage<br/>@Entry"]
        MSP["MaterialSettingsPage<br/>@Entry"]
        BT["BlurredTitlePage"]
        GC["GlassCapsule"]
        RL["RefreshableList"]
        TP["TitlePageTabs"]
        PC["PhotoCard"]
        SL["SettingsPageLayout"]
        NDP["Bottom_navPage<br/>@Entry"]
        DEMOS["bottom_nav_library / top_nav_library<br/>7 + 4 个组件"]
    end
    subgraph L3["资源层（橙）：resources base/dark"]
        RES["$r('app.color / string / media')"]
    end
    EA -->|loadContent pages/Index| IDX
    IDX --> HP & DP & MP
    HP --> BT & RL & GC & TP & PC
    DP --> BT & RL & TP
    MP --> BT & GC
    MP -->|router.pushUrl| SP
    SP --> MSP
    SP --> SL
    MSP --> SL
    SL --> BT
    NA -->|loadContent| NDP
    TA --> DEMOS
    MA --> DEMOS
    RA --> DEMOS
    PA --> DEMOS
    LA --> DEMOS
    IDX --> RES
    HP --> RES
    BT --> RES
    classDef entry fill:#f3e5f5,stroke:#7b1fa2,color:#000
    classDef ui fill:#e1f5fe,stroke:#0288d1,color:#000
    classDef data fill:#fff3e0,stroke:#ef6c00,color:#000
    class EA,NA,TA,MA,RA,PA,LA entry
    class IDX,HP,DP,MP,SP,MSP,BT,GC,RL,TP,PC,SL,NDP,DEMOS ui
    class RES data
```

> `[现状]` 业务数据仍是「资源 + 本地常量 + 用户相册」为主：卡片文案来自 `resources` 常量数组，旅行影像来自用户相册导入后存本机沙箱，发现页在 rawfile 有配置时经 `common/DiscoverRemote.ets` 请求百度 Place API 2.0，每栏远程结果与城市经 `common/DiscoverCache.ets` 存 preferences（`discover_cache`）供下次首屏先展示后按需后台刷新（无配置/无缓存失败回退 `common/DiscoverPlaces.ets` 本地数据）。
> 全局状态只用 `AppStorage`（主题、材质、照片加载动画、默认标题）与 `preferences('my_app_settings')` 持久化，发现页额外用 `preferences('discover_cache')` 缓存地点/城市；**没有**数据库或第三方状态管理框架；网络仅用于发现页百度接口（`INTERNET`：Place API 2.0 与逆地理编码），定位权限 `APPROXIMATELY_LOCATION`/`LOCATION` 仅用于附近查询与未配置城市时的逆地理编码取城市。

---

## 4. 业务流程图

### 4.1 主应用启动流程

**Unicode 箭头图（通俗版）：**

```
用户点开 App
    │
    ▼
系统创建 EntryAbility → onCreate()（setColorMode=NOT_SET，打日志）
    │
    ▼
onWindowStageCreate() 拿到窗口舞台
    │
    ▼
windowStage.loadContent('pages/Index')
    │
    ├─ 失败：打印错误日志，页面空白
    │
    ▼
成功后 initTheme()（读取 preferences 的 themeMode 并应用，刷新状态栏字色）
    │
    ▼
getMainWindow() → setWindowDecorVisible(false)（隐藏系统标题栏）
    │
    ▼
Index.ets build() → HdsTabs 悬浮底栏 + 首页（默认第 1 个页签）
    │
    ▼
onForeground() → 界面显示在前台
```

**对应 Mermaid 时序图（正式版）：**

```mermaid
sequenceDiagram
    participant Sys as 系统
    participant EA as EntryAbility
    participant WS as WindowStage
    participant W as MainWindow
    participant Page as Index.ets
    Sys->>EA: 启动应用
    EA->>EA: onCreate() 设置颜色模式
    EA->>WS: onWindowStageCreate()
    WS->>Page: loadContent('pages/Index')
    Page-->>WS: 加载成功回调
    WS->>W: getMainWindow()
    W->>W: setWindowDecorVisible(false)
    EA-->>Sys: onForeground() 前台显示
```

### 4.2 底栏页签 / 双击刷新流程

`Index` 监听 `HdsTabs.onTabBarClick`：点**未选中**页签 → 只切换（清掉双击计时）；点**已选中**页签 → 第一次触发当前列表弹簧回顶，450ms 内第二次触发刷新（仅发现/时光；首页 index 0 双击不触发刷新）。

```
用户点击底栏图标
    │
    ├─ 未选中该页签 → currentIndex 变化（onChange 同步），清双击计时
    │
    └─ 已选中该页签
         ├─ 首次：scrollTopRequests[i]++ → 页面 @Watch 触发 Scroller.scrollTo(animation:true)
         └─ 450ms 内再次（仅发现/时光）：refreshRequests[i]++ → RefreshableList @Watch → scrollEdge(Top) + isRefreshing=true
                                              │
                                              ▼
                                    Refresh.onRefreshing → 1.2s 后 onRefresh / onRefreshAsync → 列表内容 revision++ 并收起
                                    （异步协议 reject/throw 时调用 onRefreshFailure 并收起刷新头）
```

```mermaid
sequenceDiagram
    participant U as 用户
    participant IDX as Index(HdsTabs)
    participant P as 当前页(Home/Discover/Mine)
    participant R as RefreshableList
    U->>IDX: 点击已选中页签
    IDX->>P: scrollTopRequest++（首次）
    P->>P: Scroller.scrollTo(-startOffset, animation)
    U->>IDX: 450ms 内第二次点击
    IDX->>P: refreshRequest++
    P->>R: refreshRequest 变化
    R->>R: scrollEdge(Top) + isRefreshing=true
    R->>R: 1.2s 后 onRefresh() 并收起
```

> 首页内部：顶部是单行横向滚动页签（仅时间/地点/主题三维度），正文是**单一 3 页 `Tabs`**（`TitlePageTabs`），
> 点页签走 `TabsController.changeIndex`，滑内容也回写索引；`onChange` 同步选中态，
> 并 `scrollTabsToActive()` 把当前页签滚到中间；标题随选中态更新（原四栏目/7 页与多列栏目列表已移除）。
> 标题页签切换使用原生 `Tabs` 曲线 `cubicBezierCurve(0.2, 0.0, 0.1, 1.0)`，时长 300ms 基准并补偿 20ms。
> 多选态 `TitlePageTabs.scrollEnabled=false` 禁用正文横滑，滑动用于 `List.onTouch` 网格滑动多选。

---

## 5. 详细解读

### 5.1 组件关系

- **Ability 是"最外层容器"**：各 Ability 相互独立，只负责"开窗口 + 选页面"。
- **页面（`@Entry`）是"房间"**：`Index`、`SettingsPage`、`MaterialSettingsPage`、各 demo 入口页是页面；`HomePage/DiscoverPage/MinePage` 不是 `@Entry`，是被 `Index` 放进 `TabContent` 的普通组件。
- **组件（`@Component`）是"家具"**：`BlurredTitlePage`、`RefreshableList` 这类可复用组件，`@BuilderParam` 让调用方塞入内容。
- **通信方式（生活类比）**：
  - 父传子：`Index` 把 `columnCount / bottomInset / scrollTopRequest / refreshRequest` 用 `@Prop` 传给三个页 → 像父母把玩具递给孩子。
  - 状态驱动刷新：`@State` 一变界面自动更新；`@Watch` 监听 `@Prop` 变化执行回顶/刷新 → 像房间的灯，按开关就亮。
  - 跨页共享：主题与材质档位放 `AppStorage`，各页用 `@StorageLink`/`@StorageProp` 订阅 → 像全屋总闸，改一处全屋生效。
  - 跨模块复用：demo 通过 `import ... from 'bottom_nav_library'` 取组件 → 像公共仓库。

### 5.2 状态管理策略

- **局部状态**：仍是组件内 `@State` / `@Prop`（单向）/ `@Watch`（监听），例如 `currentIndex`、`barBottomMargin`、`columnRefreshRequests`。
- **全局状态**：`[现状]` 用 `AppStorage` 存跨页共享值（`themeMode`/`isDarkMode`/`bottomBarMaterialLevel`/`immersiveStyle`/`photoLoadingAnimation`/`defaultTitle`/`heroSwitchAnimation`/`mailboxLayout`/`previewSession`），
  用 `@StorageLink`/`@StorageProp` 读写；落盘用 `preferences('my_app_settings')`（主题、材质、加载动画、默认标题、图片切换动画、信箱布局、`travelLibraryIndex`、`time_letters`、`mailboxRevealSeen` 等）。
  没有第三方状态管理框架。
   💡 新手提示：先用好 `@State`；只有"多个页面要读同一份数据"时才用 `AppStorage`。

### 5.3 数据流分析

当前是"资源 + 本地常量 + 用户相册"的数据流，没有网络与数据库：

```
用户操作（点页签 / 下拉 / 滑栏 / 导入照片 / 切换设置）
    │
    ▼
组件 @State / @Prop / @StorageLink 变化 → ArkUI 自动重绘对应区域
    │
    ▼
界面文字/颜色来自 resources（$r('app.string...') / $r('app.color...')）；
旅行影像经 PhotoViewPicker 导入后异步复制到 files/travel_photos，索引与设置经 preferences('my_app_settings') 持久化；
发现页首屏先展示 `preferences('discover_cache')` 缓存（5 分钟新鲜期内不自动刷新，过期后台刷新），有 rawfile 配置时经 common/DiscoverRemote.ets 请求百度 Place API 2.0，无配置/缓存且失败回退 common/DiscoverPlaces.ets 本地数据；时光信件/模板保存在本机 preferences 与资源中；无数据库
```

---

## 6. 给初学者的"避坑速记"

1. **改文件名要同步登记**：新增页面要放进 `entry/src/main/ets/pages/` 并登记到 `resources/base/profile/main_pages.json`，否则系统找不到。
2. **文字颜色别硬编码**：加到 `resources/base|dark/element/` 的 `string.json`/`color.json`，用 `$r(...)` 取。
3. **别用裸 `hvigorw`**：构建用 RUNBOOK 里的绝对路径命令。
4. **测试别用 `hvigorw test`**：本工程测试在 `entry/src/ohosTest/`，按 RUNBOOK §3 三步跑。
5. **多设备必须 `-t`**：本机同时连着 Pura X View 与 MateBook 14，`hdc` 命令一律带 `-t <serial>`。
6. **版本别乱改**：SDK / modelVersion 当前锁定 26.0.0，改错直接构建失败（原因见 `PROJECT_MAP.md` §5）。

---

## 7. 非产品代码：`_collab_eval/`

`_collab_eval/` 是**多智能体协作评测沙箱**，不属于应用功能：

- `SPEC.md`：受测任务（时长格式化纯函数）；`acceptance.py`：验收脚本；
- `evidence/`：codex 实现、审查、验收的日志与 `impl.diff`；
- `readonly/`、`_selfcheck/{good,buggy,gamer}/`：对照实现。
- 它的产出 `entry/src/main/ets/common/FormatDuration.ets` 目前**没有被任何源码或测试 import**，不在主应用功能链路里，也不影响 `entry` 构建产物。

## 8. 其他非产品目录

- `_evidence/`：多智能体协作/评测的过程证据归档（`page_layouts`、`layouts_ext*` 的 spec/impl/acceptance/review 日志与 report），不参与构建与打包。
- `.atomcode/`：本机 AI 工具记忆，非产品代码。

详见 `docs/ai/PROJECT_MAP.md` §6。

---

## 附：相关文档索引

| 文档 | 用途 |
| :--- | :--- |
| `docs/ai/PROJECT_MAP.md` | 事实源：版本、入口链、模块与约定、版本决策记录、非产品代码 |
| `docs/ai/RUNBOOK.md` | 已验证的构建/运行/测试命令、环境自检、报错对照 |
| `docs/ai/SCOPE.md` | 阶段目标、非目标、硬边界、验收标准 |
| `docs/ai/COMPONENT_INDEX.md` | 写新组件前先查的本地示例/组件索引 |
| `docs/ai/DOC_INDEX.md` | 官方文档索引（版本 + 生效范围） |
| `docs/ai/DEMO_PLAYBOOK.md` / `DEMO_REGISTRY.md` | demo 生成/选择/接入流程与台账 |
| `submodules/README.md` | demo/示例区职责、隔离规则、命名规范 |
