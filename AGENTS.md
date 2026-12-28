# AGENTS.md

## 阅读顺序（每次会话先做）
1. 读 `docs/ai/PROJECT_MAP.md`：事实源、入口链、版本、既有约定、版本决策记录。
2. 读 `docs/ai/RUNBOOK.md`：已验证命令、环境变量、报错对照表。
3. 读 `docs/ai/SCOPE.md`：业务边界、非目标、验收标准。
4. 再只读与任务直接相关的源码及其调用方；不要先全仓扫描。

`oh_modules/`、`**/build/`、`.hvigor/`、`.idea/`、`.deveco/`、`.bitfun/` 是依赖、生成物或本机配置：
与任务无关时不打开、不修改。`entry/build/` 里的产物不能证明当前源码可重建。

## 示例与文档优先（Example-First Gate，强制）
写任何**新 UI 组件 / 新页面 / 新系统 API / 新资源体系**之前，按顺序：
1. 到 `docs/ai/COMPONENT_INDEX.md` 顶部登记的『现成示例根目录』找现成示例：有 → 读该示例及调用方，复刻/裁剪，**禁止另起炉灶**。
2. 无现成示例 → 查 `docs/ai/DOC_INDEX.md`，打开对应官方文档（版本必须 **26.0.0** 且在生效范围内），照文档写。
3. 两者都没有 → **停下并向用户报告**：缺现成示例、文档未覆盖、缺什么；**不得自动生成 demo**，等用户指示。
4. 仅当用户明确要求「生成 demo」并已指定位置时，才按 `docs/ai/DEMO_PLAYBOOK.md` 在**用户指定目录**（默认 `submodules/_demos/`）生成 demo。
纯文案/颜色微调、且 `COMPONENT_INDEX` 已有示例的，可跳过本门禁。

## 整页沉浸布局（强制）

写任何**新整页 / 全屏覆盖层 / 全屏组件**（含 `bindContentCover` 浮层、新 `@Entry` 页面、新全屏组件）前与编写时，必须采用与标签页相同的上下沉浸配方，禁止自创布局：

1. **标题栏**：复用 `components/BlurredTitlePage.ets`（HdsNavigation GRADIENT_BLUR 渐变模糊，blur 从偏移 0 渐隐）。禁止自绘硬边半透明标题带——硬边会把滚动内容裁出切断线，形成上下遮挡。
2. **滚动面**：滚动组件自身加 `.expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])` 把视口扩展进状态栏与手势区；首末项用 `contentStartOffset` / `contentEndOffset` 定位（List 配置照 `components/RefreshableList.ets`）。内容可滚入标题与状态栏后方渐隐。
3. **标题行避让状态栏**：标题行容器顶对齐窗口顶，须加等于状态栏高度的 `padding top`（取法见 `pages/MinePage.ets` 的 `statusBarHeightPx` / `loadStatusBarHeight`），避免标题与状态栏图标重叠。
4. **覆盖层层级红线**：`bindContentCover` 的系统容器 `ModalPage` 被裁切在安全区，子节点 `expandSafeArea` 无法突破；页内（TabContent 里）自绘 Stack 覆盖层会被 Index 悬浮底栏压住（实机 Z-test 结论）。全屏覆盖层必须用 `bindContentCover`（窗口级），不得用页内 Stack 覆盖层。
5. **横向轮播行全出血**：可横滚的行（chips、照片条等）用 Scroll 负 margin 左右 -16vp + 内层 Row `padding 16vp`，裁切落在屏幕边；禁止把左右留白加在 List 或外层容器上裁切轮播行——切半卡片后会跟一条空白带（两侧遮挡残留）。静止时首末项保留 16vp 留白；纵向内容的左右留白放内容 Column，List 加 `clip(true)` 兜底。参考 `pages/MinePage.ets` 的 `editor()`。
6. **验证**：此类页面验证时截顶态、滚动中段、两侧三态截图，确认内容在标题/状态栏后方渐隐、无硬边切断、无上下白边、横向行裁切落在屏幕边且无空白带。

参考示例：`entry/src/main/ets/pages/MinePage.ets` 的 `letterScreen`（全屏覆盖层）与 `editor()`（横向轮播行）、`components/RefreshableList.ets` 与 `components/SettingsPageLayout.ets`（页内滚动面）。细则与踩坑见 `docs/ai/PROJECT_MAP.md` §4A、`docs/ai/RUNBOOK.md` 报错对照表。

## demo 隔离红线（强制）
- **默认不生成 demo**；仅在用户明确要求且指定位置时才生成。
- **demo 默认只生成和独立构建验证**。收到用户明确的运行要求后，再安装、启动或打开预览器。
- demo 只挂 `sample` product；`default`（主应用）product 只允许 `entry`。
- `entry/oh-package.json5` 不得依赖任何 `demo_*` / `submodules` 库；`entry/src` 不得 `import` `_demos/` 或 `demo_*`。
- 选中 demo 只允许「摘取代码」进 `entry/src/main/ets/{components,pages}`，不得反向 `file:` 引用。
- 提交前跑 `bash scripts/check-isolation.sh`，必须通过。

## 系统能力优先（图标等通用 UI，强制）
- **图标及同类通用 UI 元素默认使用系统提供的能力或资源**（如 `sys.symbol.*`、`SymbolGlyph`）；不新增自定义图标文件，也不做 `Path`/`Shape`/`Canvas` 等自绘实现。
- 确需自定义时，先说明「系统方案为何不满足」，等用户确认后再动手。
- 本条与「示例与文档优先」「demo 隔离红线」并列，**不覆盖、也不弱化**这两条。
- 既有 `sys.symbol` / `SymbolGlyph` 用法见 `docs/ai/PROJECT_MAP.md` §4A，本条不重复展开。

## 修改前门槛
修改任何文件前，先输出不超过 10 行的「理解卡」：
- 目标与可验证的成功标准；
- 将改的文件，以及它在入口链中的位置；
- 沿用的既有约定，每项带证据路径；
- 本次明确不做的事；
- 无法从仓库确认、且会影响实现的未知项。

有影响实现的未知项就停下来问，不得先猜后写；即使被要求「直接改」，也先给这五项。

## 事实与版本
- 事实以配置和源码为准：包名/版本看 `AppScope/app.json5`；product、SDK、模块看
  `build-profile.json5`；Ability、设备、权限看 `entry/src/main/module.json5`；页面清单看
  `entry/src/main/resources/base/profile/main_pages.json`；依赖看各 `oh-package.json5`；
  Hvigor 模型版本看 `hvigor/hvigor-config.json5`。
- README、注释、旧对话、构建产物只是线索。脚手架里的 "Please describe the basic information."
  不是项目描述。`README.md` 仅作导航入口，不承载事实；与 `docs/ai/` 冲突时以 `docs/ai/` 为准。
- 当前基线：HarmonyOS Stage、ArkTS/ArkUI、主模块 `entry`（product `default` 只含它）、
  EntryAbility -> `pages/Index`、SDK 与 modelVersion 均为 **26.0.0**；demo/示例在 `submodules/`，只挂 product `sample`。
  精确值以 `docs/ai/PROJECT_MAP.md` 为准。
- 26.0.1 已被验证在本机工具链上不可构建（见 PROJECT_MAP §5）。不得把版本声明改回 26.0.1、
  不得修改工具链内的版本表来「适配」，需要 26.0.1 时先说明必须安装对应 DevEco Studio / CLI。
- 不得为通过构建而改 `modelVersion`、`targetSdkVersion`、`compatibleSdkVersion`、签名配置；
  工具链不匹配先报告阻塞。
- 不得把签名口令、证书、`local.properties` 中的本机路径写进仓库或对话；排障只报错误码和脱敏信息。

## 修改规则
- 新页面放 `entry/src/main/ets/pages/`，并登记到 `main_pages.json`。
- 页面文案与颜色放 `resources/base|dark/element`，不再新增硬编码；`Index.ets` 的 Hello World 是历史例外。
- 新测试放 `entry/src/ohosTest/ets/test/`，并在 `List.test.ets` 注册。
- 只改任务直接相关的文件；不顺手重构、升级依赖或格式化无关代码。
- 不自行新增页面、权限、网络能力、依赖、存储、账号体系或模块；需要时先说明理由和影响，等确认。
- 新组件/页面遵循「示例与文档优先」门禁；demo 严格放 `submodules/_demos/` 并挂 `sample`，不得进 `default`。
- 构建一律使用 `docs/ai/RUNBOOK.md` 中已验证的绝对路径命令，不要用裸 `hvigorw`。
- 未经用户明确要求，不删除或放宽本文件中的约束。

## 组件一致性（强制）
- **定义**：同名 / 同功能 / 同视觉语义的 UI（如页签标题、顶栏、胶囊按钮、卡片、列表项、空态、刷新头）在多处出现，即视为「相同组件」。
- **要求**：相同组件在 尺寸、字号/字重、颜色、圆角、内边距、间距、选中/悬停/按压态、动效（时长/曲线/缩放）、交互行为、无障碍文案 上必须一致；并优先抽取为同一 `@Builder` / 组件，使样式与动效参数集中在同一处定义（单一真源）。
- **实现**：改动前先查 `docs/ai/COMPONENT_INDEX.md` 与仓库既有实现；优先复用或抽成共享 `@Builder` / 组件，禁止各处各写一套、各调一套参数。
- **联动**：修改任一实例后，必须检查并同步其它出现处；交付时列出受影响位置并附一致性对比截图。
- **例外**：确需场景差异（平台/信息密度）须在 SPEC/交付说明写明理由，且差异仅限必要项，其余仍保持一致。

## 验证与交付
- 改动后至少运行 RUNBOOK 的构建命令，确认 `exit=0` 且产物时间戳更新；涉及主应用页面的改动再安装启动验证，demo 按上述运行规则执行；
  涉及测试的改动按 RUNBOOK §3 三步跑 ohosTest（不要用 `hvigorw test`）。
- 无法运行验证时，写清「阻塞 + 原始错误 + 所需条件」，不得声称通过。
- 交付时写明：改动文件、验证命令与结果、未验证项、文档更新。
- 每次构建 `.app` 并复制到 `upload/` 时，文件名必须带版本号以区分不同版本：`yiguang-release-signed-v<versionName>.app`（如 `yiguang-release-signed-v1.3.2.app`），不得继续使用无版本号的 `yiguang-release-signed.app`；不得覆盖历史版本的 `.app`。
- 每次构建 / 更新 `upload/` 下的 `.app` 后，必须在 `upload/UPDATE_NOTES.md` 顶部追加本次相对**上一个 `.app`** 的更新说明（版本号与 versionCode、包大小与 SHA-256、新增 / 修改 / 修复项、权限或能力变化、与上一包的大小对比）；未写视为未完成，且不得写入签名口令、证书或本机路径。
- 预览图（`preview_image/` 及其截图/更新操作）仅在用户明确确认需要时才运行与更新；未经确认不得因界面或版本变化自动截取预览图，也不改动 `preview_image/`（用户确认更新后，再同步 `README.md` 中的预览引用，并覆盖引导页、启动页、首页时间/地点/主题、发现、时光信箱/日历/收藏信/足迹及受影响页面）。
- 入口、目录、命令、版本、约定或边界变化时，同一改动内更新 `docs/ai/` 对应文件并更新「最后核对」日期。
