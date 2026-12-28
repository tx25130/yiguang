# PROJECT_MAP

> **模板说明**：§1 / §3 / §4A / §5 / §6 是**方法**，保留结构后按新工程填充；
> §2 入口链**必须**按新工程重填。所有 `<<...>>` 占位符必须替换。
> 本文件是 `docs/ai/` 的核心，AI 每次会话第一个读它。

最后核对：<<DATE>>（初始化：从迁移包建立，尚未经过任何代码改动验证）

---

## 1. 事实源（冲突时以配置和源码为准）

按以下优先级裁决冲突，**顺序不可颠倒**：

| 优先级 | 来源 | 说明 |
|---|---|---|
| 1（最高） | 配置文件与源码 | 见下表「具体读哪个文件」 |
| 2 | `docs/ai/`（本文件、RUNBOOK、SCOPE 等） | 人工维护的事实汇总，滞后于代码时以代码为准 |
| 3 | `README.md` | 仅作导航入口，**不承载事实** |
| 4 | 代码注释、旧对话记录、构建产物 | 仅作线索，不作证据 |

| 想确认什么 | 读哪个文件 |
|---|---|
| 包名、版本、应用名、图标 | `AppScope/app.json5` |
| product、SDK 版本、模块清单 | `build-profile.json5` |
| Ability、设备类型、权限 | `entry/src/main/module.json5` |
| 页面清单 | `entry/src/main/resources/base/profile/main_pages.json` |
| 依赖 | 各模块 `oh-package.json5` |
| Hvigor 模型版本 | `hvigor/hvigor-config.json5` |

> 脚手架默认文案 `"description": "Please describe the basic information."` **不是**项目描述，
> 不得据此推断业务。

---

## 2. 入口链（必须按新工程重填）

### 2.1 完整链路

```text
<<APP_BUNDLE_NAME>>
  AppScope/app.json5            bundleName / versionName / versionCode / icon
    ↓
build-profile.json5             products: default（只含 entry）/ sample（只含 demo_*）
    ↓
entry/src/main/module.json5     mainElement → 对应 abilities 项 <<ABILITY_NAME>>
                                srcEntry = ./ets/entryability/<<ABILITY_FILE>>
                                skills: entity.system.home + action.system.home
    ↓
<<ABILITY_FILE>>                onWindowStageCreate → loadContent('pages/<<ENTRY_PAGE>>')
    ↓
main_pages.json                 pages/<<ENTRY_PAGE>>
    ↓
pages/<<ENTRY_PAGE>>.ets        @Entry @Component struct <<ENTRY_STRUCT>>
```

根据实际分支展开 `loadContent` 选页条件（首次引导、再次启动等）。对外部分享和桌面卡片，分别跟踪 `onCreate`、`onNewWant`、页面就绪前的待处理数据、二级页返回和目标页签选中结果。若有服务卡片，另列 `extensionAbilities`、卡片配置、更新回调与点击路由。

### 2.2 路由页（非 loadContent 首屏）

| 页面 | 文件 | 进入方式 |
|---|---|---|
| <<ROUTE_PAGE_1>> | `pages/<<ROUTE_PAGE_1>>.ets` | <<ROUTE_ENTRY_1>> |

> 若新工程还没有路由页，保留本节标题并写「暂无」，不要删除——后续新增时要往这里补。

记录功能的实际入口和调用方。菜单、弹窗、设置页之间迁移入口时，核对旧入口、保存键、重启加载、恢复默认范围及备份兼容性。

### 2.3 验证入口链的最快方法

```bash
grep -n 'bundleName' AppScope/app.json5
grep -n '"name"' build-profile.json5
grep -n 'srcEntry\|loadContent\|pages/\|onNewWant\|extensionAbilities' entry/src/main/module.json5 \
  entry/src/main/ets/entryability/<<ABILITY_FILE>> \
  entry/src/main/resources/base/profile/main_pages.json
```

三者（`main_pages.json` 登记 ↔ `loadContent` 指向 ↔ 文件实际存在）必须一致。

---

## 3. 技术栈与版本（全部有文件依据）

| 项 | 值 | 依据文件 |
|---|---|---|
| 系统 / 模型 | HarmonyOS Stage | `entry/src/main/module.json5` |
| 语言 / UI 框架 | ArkTS / ArkUI | 源码 `.ets` |
| SDK | <<SDK_VERSION>> | `build-profile.json5` → `targetSdkVersion` / `compatibleSdkVersion` |
| modelVersion | <<SDK_VERSION>>（**两处必须一致**） | `hvigor/hvigor-config.json5` + `oh-package.json5` |
| 主模块 | `entry`（product `default` 只含它） | `build-profile.json5` → `modules` |
| 包名 | <<APP_BUNDLE_NAME>> | `AppScope/app.json5` |
| 测试模块 | `entry_test`（ohosTest） | `build-profile.json5` |
| 测试框架 | @ohos/hypium + @ohos/hamock | `oh-package.json5` → `devDependencies` |
| 设备目标 | <<DEVICE_MODEL>> | RUNBOOK §5 |

**版本一致性检查（每次改版本前跑）**：

```bash
grep -n 'modelVersion' hvigor/hvigor-config.json5 oh-package.json5
grep -n 'SdkVersion' build-profile.json5
```

三处版本不一致是最常见的构建失败原因，见 RUNBOOK §4 报错对照表。

---

## 4A 已有约定（均有代码证据）

> **这一节是本文件最有价值的部分**：把「仓库里事实上已有的做法」显式化，
> 让 AI 复刻而不是自创。每新增一条，必须带**文件路径**作为证据。
>
> 收集方法见 §4D。初始为空是正常的，随开发逐步积累。

### 4A.1 状态与生命周期

| 约定 | 证据路径 |
|---|---|
| 页面用 `@Entry @Component struct`，局部状态用 `@State` | `pages/<<ENTRY_PAGE>>.ets` |
| <<YOUR_CONVENTION>> | <<EVIDENCE_PATH>> |

### 4A.2 资源与文案

| 约定 | 证据路径 |
|---|---|
| 文案走 `resources/base/element/string.json` 的 `$r('app.string.xxx')` | <<EVIDENCE_PATH>> |
| 颜色走 `resources/base|dark/element/color.json` | <<EVIDENCE_PATH>> |
| 不支持 `$r` 的场景（如 `@Builder` 实参）用显式字符串 | <<EVIDENCE_PATH>> |

### 4A.3 日志

| 约定 | 证据路径 |
|---|---|
| `hilog` 使用统一 domain 与 tag | <<EVIDENCE_PATH>> |

### 4A.4 UI 与沉浸布局

| 约定 | 证据路径 |
|---|---|
| 整页沉浸配方见 `AGENTS.md`「整页沉浸布局」 | `<<IMMERSIVE_PAGE_SAMPLE>>` |
| 横向轮播行全出血（负 margin + 内层 padding） | `<<CAROUSEL_SAMPLE>>` |
| 图标一律 `sys.symbol.*` + `SymbolGlyph` | <<EVIDENCE_PATH>> |
| 页面左右留白统一常量（如 `PAGE_SIDE_PADDING`） | <<EVIDENCE_PATH>> |

### 4A.5 待补充

> 新增约定时按下面格式追加，**禁止写没有证据路径的约定**：
> `| 约定描述 | 证据文件路径 |`

---

## 4B 本阶段新规则（代码中还没有先例）

> 与 §4A 区分：§4A 是「已经这么做了」，§4B 是「决定要这么做但代码里还没有」。
> 两者混在一起会让 AI 以为新规则已有实现可以复刻。

| 新规则 | 状态 | 落地后应更新的证据 |
|---|---|---|
| <<NEW_RULE>> | 待落地 | <<EXPECTED_EVIDENCE>> |

---

## 4C demo 区与构建隔离（强制）

| 约束 | 落点 |
|---|---|
| `default` product 只含 `entry` | `build-profile.json5` → `products[0]` |
| `sample` product 只含 `demo_*` | `build-profile.json5` → `products[1]` |
| `entry` 零运行期依赖 | `entry/oh-package.json5` → `dependencies: {}` |
| `entry/src` 不 import `_demos/` | `scripts/check-isolation.sh` 断言 3 |
| demo 目录命名 `snake_case`，模块名 `demo_<slug>` | `scripts/check-isolation.sh` 断言 5 |

自检命令：`bash scripts/check-isolation.sh`，期望最后一行 `== 结果: PASS ==`。

---

## 4D 如何收集新约定（方法，不随项目变）

每次做完一个改动，问自己三个问题，任一为「是」就往 §4A 追加一行：

1. 这个做法**将来还会再用**吗？（一次性 hack 不记）
2. 有**具体文件路径**能作为证据吗？（无证据不记）
3. 如果不写下来，下一个 AI 会话**很可能做错**吗？（不会做错就不必记）

反面例子（不要记）：
- ❌「使用 ArkTS 编写」——太宽泛，无行动指导
- ❌「注意性能」——无证据、不可验证
- ❌「改了 MinePage 的 padding」——一次性改动，不是约定

正面例子（要记）：
- ✅「`@Builder` 实参按值传递，状态变化不刷新；只传静态参数（kind/width），文案图标在构建函数内按 active 现取」→ 证据 `pages/MinePage.ets` 的 `dockIcon/dockText`
- ✅「`List` 内建滚动会抢消费触摸流，`priorityGesture` 绑的 `PanGesture` 不触发；滑动交互改用 `List.onTouch` 事件流」→ 实机验证结论

---

## 5. 版本决策记录（不要重复踩坑）

> 记录「试过但不行」的版本与结论。**没有这一节，AI 会反复尝试同一个不可行的版本。**

| 版本 | 结论 | 原因 | 记录日期 |
|---|---|---|---|
| <<BLOCKED_SDK_VERSION>> | **不可构建** | <<BLOCKED_REASON>> | <<DATE>> |
| <<SDK_VERSION>> | 当前基线，已验证可构建 | RUNBOOK §1 实测 `exit=0` | <<DATE>> |

**铁律**：
- 不得把版本声明改回已标记「不可构建」的版本。
- 不得修改工具链内的版本表来「适配」——那是掩盖问题。
- 需要非常规版本时，先报告「必须安装对应 DevEco Studio / CLI」这个前置条件。

---

## 6. 非产品代码、备份与孤立文件

> 目的：让 AI 明确知道哪些目录**不是产品代码**，避免误改、误依赖、误当证据。

| 路径 | 性质 | 是否参与构建 |
|---|---|---|
| `submodules/_demos/` | 候选 demo，只挂 `sample` | 仅 `sample` |
| `submodules/_archive/` | 改动前备份 | 否 |
| `oh_modules/`、`**/build/`、`.hvigor/` | 依赖与生成物 | 产物，非源码 |
| `.idea/`、`.deveco/`、`.bitfun/` | 本机 IDE 配置 | 否 |
| <<YOUR_NON_PRODUCT_DIR>> | <<NATURE>> | 否 |

**备份约定**：改动风险较高的文件前，先备份到
`submodules/_archive/entry_backup_<<SLUG>>_<<YYYYMMDD>>/`，在「最后核对」里写明备份路径与 md5。

---

### 6.1 版本和归档证据

分别登记工作区 `AppScope/app.json5`、构建产物 `pack.info`、`upload/UPDATE_NOTES.md` 最新归档和已发布标签。版本不一致时注明差异及各自依据。预览以 `README.md` 引用与 `preview_image/` 实际文件共同核对。

## 7. 维护规则（每次改动必须遵守）

1. **本文件与 RUNBOOK 的「最后核对」条目同一改动内追加**，格式：

   ```text
   最后核对：<<DATE>>（**一句话标题**：改了什么文件、为什么、怎么验证的、
   验证结果（exit=0 / 截图路径）、未验证项是什么。改动的文件清单。）
   ```

2. **新增条目放在最上面**（最新在上），保持「最后核对」行为最新记录。
3. 条目前必须有**可复核的验证结果**；没验证过就明确写「未验证 + 阻塞原因」。
4. 只追加，不删除历史条目——历史条目是「为什么现在是这样」的唯一证据。
