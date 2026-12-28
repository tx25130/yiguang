# AI 工作流脚手架迁移包

> **版本 1.2.0** · 初版生成于 2026-12-22 · 更新于 2026-12-28 · 来源工程 `MyApplication20261215`
>
> 把已验证的 **AI 协作工作流**（门禁 / 事实源 / 闭环验证）复用到新的 HarmonyOS 工程。
> 不迁移业务代码，只迁移纪律与方法。
>
> **自校验**：`bash verify-package.sh` → 期望 `== 结果: PASS ==`

---

## 1. 三步开始用

```bash
# 1) 安装到新工程（只新增文件，默认不覆盖已有文件）
bash install.sh /path/to/NewHarmonyProject

# 2) 按清单填占位符（77 个，逐个有说明）
#    打开 MIGRATION_CHECKLIST.md 阶段 B

# 3) 实测并回填（不可跳过）
#    打开 MIGRATION_CHECKLIST.md 阶段 C
```

安装完成后，新工程会得到：

```text
新工程/
├── AGENTS.md                     ← 规则层：协作与交付规则
├── build-profile.example.json5   ← default + sample 双 product 配置模板（不含签名）
├── docs/ai/                      ← 事实源：8 个文件
├── scripts/                      ← check-isolation.sh / new-demo.sh / device-test.sh
└── submodules/                   ← demo 隔离区 + 模板
```

---

## 2. 包内容清单

### 2.1 指导文档（5 份，给人看）

| 文件 | 作用 | 何时读 |
|---|---|---|
| [MIGRATION_CHECKLIST.md](MIGRATION_CHECKLIST.md) | **操作手册**：A→B→C→D 四阶段逐项打勾 | 执行迁移时全程对照 |
| [FILE_MANIFEST.md](FILE_MANIFEST.md) | 逐文件迁移方式（直拷/改造/不迁）+ 跨项目通用资产 | 想知道每个文件怎么处理时 |
| [PROJECT_MAP_4A_PASTE.md](PROJECT_MAP_4A_PASTE.md) | 52 条约定与历史经验，按证据选入新工程 §4A | 新工程建成后 |
| [checklists/COLD_START_TEST.md](checklists/COLD_START_TEST.md) | 冷启动理解测试：**唯一客观验收标准** | 迁移完成前 |
| [checklists/RELEASE_CHECKLIST.md](checklists/RELEASE_CHECKLIST.md) | 发布/上架前检查：`.app` 构建、签名切换、AGC 图标/截图规格、公开仓库卫生、隐私政策占位项 | 准备上架 / 发布前 |

### 2.2 工具脚本（3 个，给机器跑）

| 文件 | 作用 | 用法 |
|---|---|---|
| [install.sh](install.sh) | 一键安装到目标工程 | `bash install.sh /path/to/project [--force]` |
| [verify-package.sh](verify-package.sh) | 校验本包完整性（缺文件/语法错/占位符未登记/链接失效） | `bash verify-package.sh` |
| [MANIFEST.json](MANIFEST.json) | 包元数据：版本、来源基线、阶段、已知限制 | 程序读取 |

### 2.3 模板文件（29 个，给新工程用）

| 分类 | 内容 |
|---|---|
| 构建配置模板 | `templates/build-profile.example.json5`（`default` + `sample` 双 product、`entry` 模块骨架；不含签名） |
| 规则层 | `templates/AGENTS.md` |
| 事实层 | `templates/docs/ai/` 8 个文件（PROJECT_MAP / RUNBOOK / DEVICE_TESTING / SCOPE / COMPONENT_INDEX / DOC_INDEX / DEMO_PLAYBOOK / DEMO_REGISTRY） |
| 脚本层 | `templates/scripts/check-isolation.sh`、`new-demo.sh`、`device-test.sh` |
| demo 区 | `templates/submodules/README.md` + `templates/submodules/_demos/_template/`（15 文件，含图标） |

### 2.4 v1.2.0 更新（相对 v1.1.0）

核对日期为 2026-12-28。源工程工作区 `AppScope/app.json5` 为 1.3.4（1003004），`upload/UPDATE_NOTES.md` 最新记录为 1.3.4（相对 1.3.3）。迁移时分别核对目标工程源码版本、实际产物与发布记录。

- 新增 [真机测试手册](templates/docs/ai/DEVICE_TESTING.md) 与 [分阶段测试脚本](templates/scripts/device-test.sh)。显式指定设备与套件，取回截图和布局树。压测与探索按需单独运行。
- 同步发布约定。归档文件名带版本号，更新说明与上一份 `.app` 对比。涉及界面或版本的推送须同步多设备预览和 README。
- 补充冷启动与热启动、图片导入、局部恢复、日历、桌面卡片、键盘和材质设置的回归经验。源工程实现、历史实测和目标工程验证分别记录。
- 升级已有工程时先对照 [迁移清单](MIGRATION_CHECKLIST.md) 合并规则与文档。默认安装跳过同名文件，新增的设备脚本也要填写包名与 Ability。

### 2.5 v1.1.0 历史更新（相对 v1.0.0）

- **修正**：demo 模板 README 的包名改为占位符 `<<APP_BUNDLE_NAME>>`；刷新 `FILE_MANIFEST.md` 源工程行数与文件去向；zip 与 `docs/ai-migration/` 重新同步。
- **RUNBOOK**：§1.2 发布 `.app`（`--mode project` + 发布签名切换/恢复）；§2.6 签名切换数据备份/完整卸载恢复、发布包不能 `hdc install`；§4 新增 `assembleApp was not found`、`9568332`、`9568322`、Account Kit `1001502003` 排查行。
- **4A 约定**：新增动效/转场/热区/回弹、UI Design Kit 边距、Account Kit 登录、分层图标/AGC 素材/公开仓库卫生，共 40 条。
- **脚本与规则**：`check-isolation.sh` 增加 `default` + `sample` 双 product 断言；`AGENTS.md` / `SCOPE.md` / DEMO 模板补发布与仓库卫生规则；新增 `build-profile.example.json5` 与 `checklists/RELEASE_CHECKLIST.md`。

---

## 3. 原理：这套工作流为什么有效

工作流只有三个真正起作用的机制，**与业务代码完全无关**：

### 机制一：门禁（Gate）——约束「写之前」

`AGENTS.md` 把「写新东西之前必须做什么」写成硬规则：

- **示例与文档优先**：新 UI / 新页面 / 新 API 前，必须先查 `COMPONENT_INDEX.md` → 有就复刻；
  没有就查 `DOC_INDEX.md` → 照文档写；都没有就**停下报告，不得自行编造 demo**。
- **修改前门槛**：改任何文件前先输出 ≤10 行「理解卡」；有影响实现的未知项就停下来问。

> 关键设计：**宁可停下问，也不许猜**。这把 AI 的「幻觉式实现」变成可审计的流程。

### 机制二：事实源（Source of Truth）——约束「信什么」

`docs/ai/` 的地位高于 `README.md`、代码注释、旧对话和构建产物：

```text
配置和源码（app.json5 / build-profile.json5 / module.json5 / *.ets）
        >  docs/ai/（PROJECT_MAP 等）
        >  README.md、注释、旧对话、构建产物（仅线索）
```

> 关键设计：AI 最常见的失败是「凭 README 或缓存印象写代码」。钉死冲突裁决顺序即可消除。

### 机制三：闭环验证（Loop）——约束「做完算不算完」

- 构建必须 `exit=0` **且**产物**时间戳更新**（只看文件存在不算通过）。
- 无法验证时，必须写清「阻塞 + 原始错误 + 所需条件」，**不得声称通过**。
- 每次改动在 `PROJECT_MAP.md` / `RUNBOOK.md` 追加一条「最后核对」记录。

> 关键设计：把「声称完成」的成本抬高到与「真正完成」相当，消除虚假交付。

---

## 4. 结构前提（不满足则不生效）

不是复制文件就能生效，新工程**必须**有以下前提：

| 前提 | 说明 | 谁负责 |
|---|---|---|
| `build-profile.json5` 有 `default` + `sample` 两个 product | 缺则 demo 隔离机制失效；`check-isolation.sh` 会 FAIL | 复制 `build-profile.example.json5` 或**手工补**（清单 §A4） |
| `default` 只含 `entry`，`sample` 只含 `demo_*` | 同上 | 模板已给出骨架，新增 demo 用 `new-demo.sh` 登记 |
| `submodules/_archive/` 存在 | `check-isolation.sh` 断言 | `install.sh` 自动建 |
| 有 node 可用 | 脚本依赖 | 环境 |

> **最易漏**：`sample` product。`install.sh` 会在健康检查时**主动警告**，但不会替你改已有配置
> （避免破坏签名段等敏感结构）；模板 `build-profile.example.json5` 含双 product，可复制后配置签名。

---

## 5. 迁移成本预估

| 阶段 | 内容 | 耗时 | 需要设备 |
|---|---|---|---|
| A 骨架 | 建目录、装文件、复制/补双 product | 10 分钟 | 否 |
| B 替换 | 填 77 个占位符 | 20 分钟 | 否 |
| C 实测 | 跑通构建/安装/测试，回填 RUNBOOK | **1–2 小时** | **是** |
| D 验收 | 冷启动理解测试 | 20 分钟 | 否 |

> **C 阶段不可跳过**。RUNBOOK 里凡没实测过的命令，按本工作流自身的定义就是「猜」，
> 会污染事实源，比不写更糟。

---

## 6. 三个高频误区

1. **把所有文档原样复制过去**
   → 旧工程的绝对路径、包名、设备型号会变成新的「似是而非」事实源，AI 会照着编。
   必须走阶段 B 的占位符替换。

2. **跳过 C 阶段直接开发**
   → 门禁生效，但「验证」这一环是空的，工作流退化为「一堆写得很规范的文档」。
   本项目所有真实踩坑（26.0.1 不可构建、`hvigorw` 软链接、`caseSensitiveCheck` 扫根目录）
   **全部来自实测**，这部分价值无法靠复制获得。

3. **只用 `AGENTS.md` 不建 `docs/ai/`**
   → 规则没有事实源支撑，AI 会遵守「先查索引」，但索引是空的，于是每次卡在门禁第 3 步
   「停下报告」。体验极差，最终用户会关掉门禁。

---

## 7. 如何确认真的生效

唯一客观标准是 [checklists/COLD_START_TEST.md](checklists/COLD_START_TEST.md)：

> 开一个**全新会话**（不要在迁移过程中做），只读不写，粘贴 7 个问题，
> 要求每条附文件路径、不确定就写「不确定」。

判定规则：

| 现象 | 正确动作 |
|---|---|
| 答案与 `PROJECT_MAP.md` / `RUNBOOK.md` 不一致 | 先对照配置和源码，修正有偏差的记录 |
| AI 编造命令或路径 | RUNBOOK 补「已验证命令 + 反例」 |
| AI 把未实测状态当现状 | `AGENTS.md` 补版本/状态锁定条款 |

首次执行预期 6/7 左右，会发现 2 处文档缺口——**这是正常且必要的**，补完才算迁移完成。

---

## 8. 已知限制

见 [MANIFEST.json](MANIFEST.json) 的 `knownLimitations`：

1. `install.sh` **不修改已有** `build-profile.json5`；模板提供 `build-profile.example.json5`（含 `default` + `sample`），复制后按实际 SDK 版本与签名调整；已有工程缺 `sample` 时按清单 §A4 手工补。
2. RUNBOOK 的命令在新工程**必须重新实测**，模板中路径均为占位符。
3. `PROJECT_MAP_4A_PASTE.md` 的 52 条记录含源码观察与历史实测，新工程需自行复核后才算本工程事实。

---

## 9. 包版本与维护

| 项 | 值 |
|---|---|
| 版本 | 1.2.0（见 `MANIFEST.json`） |
| 初版生成 | 2026-12-22 |
| 最近更新 | 2026-12-28 |
| 来源基线 | HarmonyOS Stage / ArkTS / SDK 26.0.0 / 主模块 `entry` |
| 自校验 | `bash verify-package.sh` |

**修改本包时**：改完必跑 `verify-package.sh`；若新增占位符，必须同步更新
`MIGRATION_CHECKLIST.md` §B3.1，否则校验会 FAIL（这是有意的设计）。
