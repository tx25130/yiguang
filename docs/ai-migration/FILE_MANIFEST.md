# 文件迁移清单

> 逐文件说明：**直拷 / 改造后迁 / 不迁**，以及改造时具体改什么。
> 对照源工程 `MyApplication20261215`（核对 2026-12-28）。

---

## 0. 迁移包自身文件（不是从源工程迁的，是打包产物）

| 文件 | 作用 | 性质 |
|---|---|---|
| `README.md` | 包总索引：三步开始用、内容清单、三机制原理、成本、误区 | 包文档 |
| `MIGRATION_CHECKLIST.md` | **操作手册**：A→B→C→D 四阶段 + 77 个占位符替换表 | 包文档 |
| `FILE_MANIFEST.md` | 本文件：逐文件迁移方式 + 通用资产 | 包文档 |
| `PROJECT_MAP_4A_PASTE.md` | 52 条约定与历史经验（含源码核对与历史实测），粘进新工程 `PROJECT_MAP.md` §4A | 包文档 |
| `checklists/COLD_START_TEST.md` | 冷启动理解测试（唯一客观验收标准） | 包文档 |
| `checklists/RELEASE_CHECKLIST.md` | 发布/上架前检查：`.app` 构建、签名切换、AGC 图标/截图规格、公开仓库卫生、隐私政策占位项 | 包文档 |
| `install.sh` | 一键安装到目标工程（不覆盖已有文件） | 包工具 |
| `verify-package.sh` | 校验本包完整性（缺文件/语法错/占位符未登记/链接失效） | 包工具 |
| `MANIFEST.json` | 包元数据：版本 1.2.0、来源基线、阶段、已知限制 | 包元数据 |

---

## 0.5 两个视角的对应关系（本文件 vs 迁移清单）

> 本文件与 `MIGRATION_CHECKLIST.md` **互补，不重复**：
>
> | 视角 | 文件 | 回答的问题 | 何时看 |
> |---|---|---|---|
> | **源工程视角** | 本文件（FILE_MANIFEST） | 「源工程里这个文件**该不该迁**、怎么迁？」 | 想知道某个源文件命运时 |
> | **使用视角** | `MIGRATION_CHECKLIST.md` §A1.5 | 「装到新工程后**装了什么**、每个要做什么？」 | 安装完成后核对时 |
>
> 两处对同一批文件的结论**必须一致**。术语对照：
>
> | 本文件用词 | 清单 §A1.5 记号 | 含义 |
> |---|---|---|
> | 直拷 | 🟢 | 换工程即可用，无需改内容 |
> | 改造后迁（✅ 已做） | 🟡 已改造 | 模板已做过通用化改造，直接用改造版 |
> | 改造后迁（待填占位符） | 🔵 需填占位 | 有 `<<...>>`，阶段 B 必须替换 |
> | 不迁 | （不出现） | 不进新工程 |
>
> **一致性校验**（改任一份后跑一次）：
>
> ```bash
> # 两处声称的模板文件总数应一致
> echo "本文件声称: $(grep -oE '\*\*[0-9]+ 个文件\*\*' FILE_MANIFEST.md | head -1)"
> echo "实际文件数: $(find templates/submodules/_demos/_template -type f | wc -l)"
> ```

### 0.5.1 源文件 → 新工程路径 速查

| 源路径 | 新工程路径 | 方式 | 清单位置 |
|---|---|---|---|
| `AGENTS.md` | `AGENTS.md` | 🔵 需填占位 | A1.5 规则层 |
| `docs/ai/PROJECT_MAP.md` | `docs/ai/PROJECT_MAP.md` | 🔵 需填占位（§2 全重写） | A1.5 事实层 |
| `docs/ai/RUNBOOK.md` | `docs/ai/RUNBOOK.md` | 🔵 需填占位（路径全重测） | A1.5 事实层 |
| `docs/ai/SCOPE.md` | `docs/ai/SCOPE.md` | 🔵 需填占位（业务全换） | A1.5 事实层 |
| `docs/ai/COMPONENT_INDEX.md` | `docs/ai/COMPONENT_INDEX.md` | 🔵 需填占位（条目重填） | A1.5 事实层 |
| `docs/ai/DOC_INDEX.md` | `docs/ai/DOC_INDEX.md` | 🔵 需填占位（索引重填） | A1.5 事实层 |
| `docs/ai/DEMO_PLAYBOOK.md` | `docs/ai/DEMO_PLAYBOOK.md` | 🔵 需填占位 | A1.5 事实层 |
| `docs/ai/DEMO_REGISTRY.md` | `docs/ai/DEMO_REGISTRY.md` | 🟢 直拷 | A1.5 事实层 |
| `docs/ai/DEVICE_TESTING.md` | `docs/ai/DEVICE_TESTING.md` | 🔵 需填占位 | A1.5 事实层 |
| `docs/ai/kickoff-check.md` | **不进新工程** | 已整合进包内 `checklists/COLD_START_TEST.md` | — |
| `scripts/check-isolation.sh` | `scripts/check-isolation.sh` | 🟡 已改造 | A1.5 脚本层 |
| `scripts/device-test.sh` | `scripts/device-test.sh` | 🟡 已改造 | A1.5 脚本层 |
| `scripts/new-demo.sh` | `scripts/new-demo.sh` | 🟡 已改造 | A1.5 脚本层 |
| `scripts/gen-discover-config.sh` | **不迁** | 业务专属（百度 AK） | — |
| `build-profile.example.json5` | `build-profile.example.json5` | 🟡 已改造 | A1.5 构建配置模板 |
| `submodules/README.md` | `submodules/README.md` | 🔵 需填占位 | A1.5 demo 区 |
| `submodules/_demos/_template/` | `submodules/_demos/_template/` | 🟢 直拷（15 文件；README 中 `<<APP_BUNDLE_NAME>>` 阶段 B 替换） | A1.5 demo 区 |
| `submodules/_archive/`（20+ 备份） | `submodules/_archive/`（**空目录**） | 只建目录，内容不迁 | A1.5 额外创建 |

> **两个易错点**：
> 1. `kickoff-check.md` **不进 29 个文件** —— 它的提示词是通用方法论，但已并入包内的
>    `checklists/COLD_START_TEST.md`，不需要装进新工程。
> 2. `submodules/_archive/` 只需**空目录**存在（`check-isolation.sh` 断言），
>    源工程那 20+ 个业务备份目录**一个都不要带过去**。

---

## 1. 规则层与事实层（必迁）

| 源文件 | 行数 | 方式 | 改造点 |
|---|---|---|---|
| `AGENTS.md` | 98 | **改造后迁** | 已模板化 → `templates/AGENTS.md`。替换 SDK 版本、Ability/页面名、UI 组件路径；同步版本归档、更新说明、多端预览和真机取证规则 |
| `docs/ai/PROJECT_MAP.md` | 818 | **改造后迁** | §1/§3/§4A/§5/§6 保留结构；**§2 入口链全节重写**；删除全部历史「最后核对」条目（那是旧工程日志） |
| `docs/ai/RUNBOOK.md` | 772 | **改造后迁** | 保留 §0/§1/§2/§3/§4 骨架；**所有绝对路径重测**；删除旧工程专属报错行与历史记录 |
| `docs/ai/SCOPE.md` | 423 | **改造后迁** | 业务内容全换；「本期不做」「硬边界」「验收标准」的结构与写法保留 |
| `docs/ai/COMPONENT_INDEX.md` | 519 | **改造后迁** | 结构保留，条目清空重填（源工程登记的 PuraPily/BalaBala/云上太学等外部工程**不要迁**） |
| `docs/ai/DOC_INDEX.md` | 83 | **改造后迁** | 版本铁律保留，索引表重填 |
| `docs/ai/DEMO_PLAYBOOK.md` | 86 | **改造后迁** | 流程可原样用；改 bundle 名与设备序列号 |
| `docs/ai/DEMO_REGISTRY.md` | 42 | **改造后迁** | 台账清空；状态机定义保留 |
| `docs/ai/DEVICE_TESTING.md` | 209 | **改造后迁** | 环境按新工程重配，手册按阶段记录测试与恢复 |
| `docs/ai/kickoff-check.md` | 35 | **改造后迁** | 保留七项验收结构，补充启动分支与设备选择（这是通用方法论）；记录表清空 → 已整合进 `checklists/COLD_START_TEST.md` |
| `submodules/README.md` | — | **改造后迁** | 改基准 demo 名；隔离规则保留；补附加页/HAR `<slug>_library`/srcPath 登记规则 |
| `build-profile.example.json5` | — | **模板化** | 源工程示例去项目模块后保留 `default` + `sample` 双 product 与 `entry` 骨架，作为 `templates/build-profile.example.json5` |

---

## 2. 脚本层（必迁）

| 源文件 | 方式 | 改造点 |
|---|---|---|
| `scripts/check-isolation.sh` | **改造后迁** | ✅ 已做：去硬编码 node 路径；主模块名/根目录可配；无 demo 时视为初始态 PASS；强制校验 `app.products` 同时含 `default` 与 `sample` |
| `scripts/device-test.sh` | **改造后迁** | 已改造为显式 SERIAL、指定套件和独立取证目录，随机操作单独运行 |
| `scripts/new-demo.sh` | **改造后迁** | ✅ 已做：去硬编码 node 路径；`DEMO_ROOT` 可配；禁止 `_` 开头 slug |
| `scripts/gen-discover-config.sh` | ❌ **不迁** | 业务专属（百度 AK 生成） |

> 三个脚本位于 `templates/scripts/`。设备脚本在阶段 B 填包名与 Ability，阶段 C 实测。

---

## 3. demo 脚手架（必迁）

| 源路径 | 方式 | 说明 |
|---|---|---|
| `submodules/_demos/_template/` | **直拷** | **15 个文件**，含 `<Slug>` / `<slug>` 占位符，由 `new-demo.sh` 自动替换，**不要手工改** |
| `submodules/_demos/*/`（6 个已完成 demo） | ❌ **不迁** | 业务/UI 方案专属 |
| `submodules/_archive/`（20+ 备份） | ❌ **不迁** | 但**空目录必须新建**（`check-isolation.sh` 断言） |

---

## 4. 不迁清单

| 路径 | 原因 |
|---|---|
| `entry/` 全部业务代码 | 项目专属 |
| `reusable_components/` | 只读参考快照，内容为该项目的 UI 组件 |
| `_collab_eval/`、`_evidence/` | 评测/协作过程产物 |
| `.atomcode/artifacts/`（52 个） | 本机 AI 工具缓存 |
| `tmp/`、`.idea/`、`.deveco/`、`.bitfun/`、`oh_modules/`、`**/build/` | 生成物与 IDE 配置 |
| `docs/ARCHITECTURE.md` | 该项目的架构讲解；**写法可借鉴**，内容不迁 |
| `docs/REA_CAPABILITIES.md` | 工具能力记录，与工程无关 |
| `docs/竞品分析/` | 业务调研 |
| `docs/ai/REVIEW_FIXES_*.md` | 该项目审查批次记录 |
| `preview_image/`、`upload/*.app\|*.hap` | 源工程截图/发布产物；新工程按自己的界面与版本重新生成 |
| `upload/UPDATE_NOTES.md` | 仅迁移记录格式，目标工程按自己的上一个归档包计算差异 |
| `upload/icon.png` | 源工程 AGC 上传图标；新工程由自己的分层图标导出 |
| `docs/ai-migration/` | 迁移包自身（缺省不装入新工程；`templates/` 才安装） |
| `build-profile.json5`（整份） | 含本机路径与 `signingConfigs`，**含签名口令，红线**；新工程复制 `build-profile.example.json5` 后自行配置签名，且不入公开仓库 |

---

## 5. 值得单独带走的通用资产 ⭐

这些是**跨项目复用**的踩坑结论，建议摘到新工程的 `PROJECT_MAP.md` §4A：

### 5.1 HarmonyOS UI / ArkUI（来自实机验证）

| 结论 | 价值 |
|---|---|
| 原生沉浸材质（`uiMaterial.ImmersiveMaterial` + `systemMaterial`）挂在普通 `Button` 上不渲染（实机透明），必须放在 `Navigation` title 作用域内 | 极高：浪费过大量时间 |
| 横滚行胶囊显式预留容器宽度，按钮与外层共用宽度计算。切换字号后复核留白 | 高 |
| `List` 内建滚动会抢消费触摸流，List 上 `priorityGesture` 绑的 `PanGesture` **完全不触发**；滑动交互必须用 `List.onTouch` 事件流自实现 | 极高 |
| 网格滚动或插入分组后，按控件 ID 实时读取位置，排除列间距和越界点击 | 高 |
| 预览子组件对 `this.isShow` 使用 `$$` 曾触发 `ReferenceError`。由持有显示状态的页面绑定覆盖层 | 极高 |
| `bindContentCover` 覆盖层内 `Swiper` 内建横滑收不到触摸（`onChange` 零触发），切图要用顶层 `onTouch` 实现 | 高 |
| 子组件自身有 `onClick` 会拦截触摸致父级 `List.onTouch` 收不到，需 `HitTestMode.None` 全让出 | 高 |
| `@Builder` 实参按值传递，状态变化不刷新；只传静态参数，文案/图标在构建函数内按状态现取 | 高 |
| `bindSheet` 的材质对象若每次渲染 new 一个，任意状态变化都重新下发材质导致抖动；应缓存复用。大面板材质传 `interactive:false` | 中 |
| `bindContentCover` 的 `enableSafeArea` 语义：`true` = 裁切在安全区内（默认 `false` 才是原全屏样式） | 中 |

### 5.2 工程配置与构建

| 结论 | 价值 |
|---|---|
| `strictMode.caseSensitiveCheck=true` 会扫描文件系统根目录，受限环境报 `EACCES: permission denied, scandir '/'` | 高 |
| PATH 里的 `hvigorw` 常是软链接，会报 `Couldn't find hvigorw.js`；必须用绝对路径 | 极高 |
| `modelVersion` 必须在 `hvigor/hvigor-config.json5` 与 `oh-package.json5` **两处一致** | 高 |
| 资源目录（`base/media` 等）内文件名只允许 `[a-zA-Z0-9_]`，非 ASCII 报 `11211116`；未被 `$media` 引用也会被登记 | 高 |
| `rawfile/` 不做资源名校验，但会打包进 HAP（注意体积） | 中 |
| `hvigorw test` 跑的是 `entry/src/test`，工程只有 `ohosTest` 会报 `Could not resolve ".../src/test/List.test"` | 高 |
| 设备锁屏时 `aa start` / `aa test` 报 `10106102`，开发者模式无法自动解锁；`power-shell wakeup` + 上滑后仍停在密码界面需用户手动解锁 | 中 |
| 改写设备 preferences 前必须 `aa force-stop <bundle>` 并确认进程退出，否则旧进程内存缓存继续生效 | 中 |

### 5.3 2026-12-23/24 新增实证（已并入 `PROJECT_MAP_4A_PASTE.md` 与 `RELEASE_CHECKLIST.md`）

| 结论 | 价值 |
|---|---|
| 发布 `.app` 是工程级任务，必须 `--mode project` 执行 `assembleApp`；`--mode module` 报 `assembleApp was not found`；`buildMode=release` 不自动等于发布签名，构建后恢复 `build-profile.json5` | 高 |
| 更换签名证书后 `install -r` 报 `9568332 install sign info inconsistent`：`bm uninstall -k` 无效；先 `tar` 备份应用数据 → 完整卸载 → 重装 → 恢复 preferences/沙箱文件 | 高 |
| 发布签名包不能 `hdc install` 真机（`9568322 not trusted app source`）；真机调试需调试证书 + 含设备 UDID 的调试 Profile，发布包走 AGC 测试/分发 | 高 |
| 华为账号登录 `1001502003`：查 Profile `app-identifier` = AGC APP ID、`metadata.client_id` = AGC 应用 Client ID、证书公钥指纹在 AGC 生效；hilog 看 `CheckIdentityAppId`/`check certFinger`/`appIdtf` | 高（接 Account Kit 时） |
| 不要给全部页面/底栏统一叠加自定义 opacity 淡入淡出转场（实测性能明显变差，已回退系统默认）；点击热区 ≥40×40vp、双击间隔 70–400ms；滚动边界 `EdgeEffect.Spring + alwaysEnabled:true`；全屏转场按屏幕对角线 200/250/300ms 且用可计时曲线保证下限；透明输入框去默认圆角需 `.borderRadius(0)` | 高 |
| 分层图标前景/背景 1024×1024（背景无透明、前景透明，两处资源一致）；AGC 上传图标 216×216（或 1024×1024，PNG≤3MB）；源工程手机预览 1080×1920，平板与 PC 预览 1920×1080，JPG/PNG≤5MB 或 WEBP≤200KB | 高 |

> 以上结论来自源工程实机验证。**新工程仍要重新验证**——设备、SDK、系统版本不同则结论可能变化。
> 验证后再写进新工程的 §4A。

---

### 5.4 2026-12-28 源工程对照

工作区版本取自 `AppScope/app.json5`（1.3.4 / 1003004），最新归档记录取自 `upload/UPDATE_NOTES.md`（1.3.4 相对 1.3.3）。已对照两份归档核对大小与 SHA-256。参见 `PROJECT_MAP_4A_PASTE.md` §4A.15–17，按目标工程选择适用的回归项。

## 6. 迁移后目录对照

```text
新工程/
├── AGENTS.md                                    ← templates/AGENTS.md（替换占位符）
├── build-profile.example.json5                  ← templates/build-profile.example.json5（复制为 build-profile.json5 后配签名）
├── docs/
│   └── ai/
│       ├── PROJECT_MAP.md                       ← templates/docs/ai/
│       ├── RUNBOOK.md
│       ├── DEVICE_TESTING.md
│       ├── SCOPE.md
│       ├── COMPONENT_INDEX.md
│       ├── DOC_INDEX.md
│       ├── DEMO_PLAYBOOK.md
│       └── DEMO_REGISTRY.md
├── scripts/
│   ├── check-isolation.sh                       ← templates/scripts/（chmod +x）
│   ├── device-test.sh                           ← 填写包名与 Ability
│   └── new-demo.sh                              ← templates/scripts/（chmod +x）
└── submodules/
    ├── README.md                                ← templates/submodules/
    ├── _demos/_template/                        ← 直拷（15 文件）
    └── _archive/                                ← 空目录（必须存在）
```
