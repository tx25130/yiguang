# 迁移操作清单

> 按 A → B → C → D 顺序执行。**C 阶段（实测）不可跳过**，否则工作流的「验证」一环是空的。
>
> 每完成一项勾掉一个 `[ ]`。全部勾完 + 冷启动测试通过 = 迁移完成。

---

## 阶段 A：建立骨架（约 10 分钟，无需设备）

### A1. 一键安装（推荐）

```bash
cd <迁移包所在目录>
bash verify-package.sh                    # 先确认包本身完整
bash install.sh <新工程根目录>             # 安装（只新增，不覆盖已有文件）
```

`install.sh` 会：建目录 → 拷 29 个文件 → 给 `.sh` 加可执行权限 → 建 `submodules/_archive/`
→ 自动跑一次 `check-isolation.sh` 健康检查 → 打印后续步骤。

- [ ] 包自校验 PASS（`verify-package.sh`）
- [ ] 全新安装显示 `新增: 29   跳过: 0   失败: 0`。升级时核对新增与跳过合计 29，另查隔离结果
- [ ] 从 v1.1.0 升级时保留目标工程的真实记录。默认安装会补充 `DEVICE_TESTING.md` 和 `device-test.sh`，对照模板合并已跳过的文件，尤其是发布规则、入口分支与多设备验收。`--force` 会覆盖同名文件

> **不覆盖是默认行为**，避免冲掉你已改过的文档。重复安装会全部 `[SKIP]`。

### A1.5 安装的 29 个文件逐项核对表

> `install.sh` 一次装 29 个文件，这条清单供你**核对装了什么、每个是什么性质**。
> 三档迁移方式说明：
>
> | 记号 | 含义 | 你要做什么 |
> |---|---|---|
> | 🟢 直拷 | 换工程即可用，无需改内容 | 无 |
> | 🟡 已改造 | 模板已在源工程基础上做过通用化改造 | 无（但要知道它和源工程不同） |
> | 🔵 需填占位 | 有 `<<...>>` 占位符，必须替换 | 阶段 B 逐个填 |

**规则层（1 个）**

| 文件 | 方式 | 说明 |
|---|---|---|
| `AGENTS.md` | 🔵 需填占位 | 按目标工程替换 SDK 版本、Ability/页面名、UI 组件路径 |

**事实层（8 个，均在 `docs/ai/`）**

| 文件 | 方式 | 说明 |
|---|---|---|
| `PROJECT_MAP.md` | 🔵 需填占位 | §1/§3/§4A/§5/§6 保留结构；**§2 入口链必须全节重写** |
| `RUNBOOK.md` | 🔵 需填占位 | 保留骨架；**所有绝对路径必须重测**（C 阶段） |
| `DEVICE_TESTING.md` | 🔵 需填占位 | 真机测试阶段、取证和数据恢复，按实际设备和套件重测 |
| `SCOPE.md` | 🔵 需填占位 | 框架保留，业务内容全换 |
| `COMPONENT_INDEX.md` | 🔵 需填占位 | 结构保留，条目清空重填 |
| `DOC_INDEX.md` | 🔵 需填占位 | 版本铁律保留，索引表重填 |
| `DEMO_PLAYBOOK.md` | 🔵 需填占位 | 流程可原样用，改 bundle 名与设备序列号 |
| `DEMO_REGISTRY.md` | 🟢 直拷 | 台账初始为空，状态机定义通用 |

**脚本层（3 个，均在 `scripts/`）**

| 文件 | 方式 | 说明 |
|---|---|---|
| `check-isolation.sh` | 🟡 已改造 | 源版本硬编码本机 node 路径且无 demo 时误报 FAIL；模板已改为：自动探测 node、`MAIN_MODULE`/`DEMO_ROOT` 可配、无 demo 视为初始态 PASS |
| `device-test.sh` | 🟡 已改造 | 复用包名和 Ability 占位符，工具链、目标设备由环境传入，套件显式列出 |
| `new-demo.sh` | 🟡 已改造 | 同样去掉硬编码 node 路径；`DEMO_ROOT` 可配；新增禁止 `_` 开头 slug |

**构建配置模板（1 个）**

| 文件 | 方式 | 说明 |
|---|---|---|
| `build-profile.example.json5` | 🔵 需填占位 | `default` + `sample` 双 product 与 `entry` 模块骨架，不含签名；复制为 `build-profile.json5` 后按新工程改 SDK 版本（两处）并配置本机签名 |

**demo 隔离区（1 + 15 个）**

| 文件 | 方式 | 说明 |
|---|---|---|
| `submodules/README.md` | 🔵 需填占位 | demo 区职责与隔离规则；需改基准 demo 名 |
| `submodules/_demos/_template/`（15 个文件） | 🟢 直拷 | 含 `<Slug>`/`<slug>` 尖括号占位符，由 `new-demo.sh` 自动替换，**不要手工改** |

**`install.sh` 额外创建**

| 项 | 说明 |
|---|---|
| `submodules/_archive/`（空目录） | `check-isolation.sh` 断言它存在，缺了会 FAIL |

核对命令：

```bash
cd <新工程根目录>
find AGENTS.md build-profile.example.json5 docs/ai scripts submodules -type f | wc -l   # 29（+ 你原有的文件）
find submodules/_demos/_template -type f | wc -l            # 15
```

- [ ] 逐项核对上表，确认 29 个文件全部到位
- [ ] 核对三个脚本的移植配置：

```bash
# 改造版含 DEMO_ROOT（check-isolation 3 处、new-demo 8 处）；源版为 0
grep -c 'DEMO_ROOT' scripts/check-isolation.sh scripts/new-demo.sh
# 改造版不含硬编码本机路径；源版 check-isolation.sh 含 1 处 /storage/Users
grep -c '/storage/Users' scripts/check-isolation.sh scripts/new-demo.sh scripts/device-test.sh
```

> **关于「直拷」的两个例外，值得单独知道**：
> 1. **`kickoff-check.md` 不在 29 个文件里** —— 它的提示词是通用方法论，但已整合进
>    `checklists/COLD_START_TEST.md`（在迁移包内，不需要装进新工程）。
> 2. **`submodules/_archive/` 的旧备份不迁** —— 旧工程 20+ 个备份目录与业务强绑定，
>    新工程只需这个**空目录**存在即可。

### A1-备选. 手工安装（想逐文件核对时）

```bash
SRC="<迁移包>/templates"
DST="<新工程根目录>"
mkdir -p "$DST"/{docs/ai,scripts,submodules/_demos,submodules/_archive}

cp "$SRC/AGENTS.md"                      "$DST/AGENTS.md"
cp "$SRC/build-profile.example.json5"     "$DST/"
cp "$SRC/docs/ai/"*.md                   "$DST/docs/ai/"
cp "$SRC/scripts/check-isolation.sh"     "$DST/scripts/"
cp "$SRC/scripts/device-test.sh"         "$DST/scripts/"
cp "$SRC/scripts/new-demo.sh"            "$DST/scripts/"
cp "$SRC/submodules/README.md"           "$DST/submodules/"
cp -R "$SRC/submodules/_demos/_template" "$DST/submodules/_demos/"
chmod +x "$DST/scripts/"*.sh
```

- [ ] `AGENTS.md`
- [ ] `build-profile.example.json5`（根目录，不含签名）
- [ ] `docs/ai/` 八个文件（PROJECT_MAP / RUNBOOK / DEVICE_TESTING / SCOPE / COMPONENT_INDEX / DOC_INDEX / DEMO_PLAYBOOK / DEMO_REGISTRY）
- [ ] `scripts/check-isolation.sh`（**已 chmod +x**）
- [ ] `scripts/device-test.sh`（**已 chmod +x**）
- [ ] `scripts/new-demo.sh`（**已 chmod +x**）
- [ ] `submodules/README.md`
- [ ] `submodules/_demos/_template/`（含 15 个文件，见下）
- [ ] `submodules/_archive/`（空目录，**`check-isolation.sh` 断言它会存在**）

### A2. 确认安装结果

```bash
cd <新工程根目录>
find AGENTS.md build-profile.example.json5 docs/ai scripts submodules -type f | wc -l   # 应为 29 + 你原有的文件
bash scripts/check-isolation.sh
```

- [ ] 文件数符合预期
- [ ] `check-isolation.sh` 输出 `== 结果: PASS ==`
  （若报缺 `sample` product，属正常，按 A4 补）

### A3. 确认 `_template` 完整

```bash
find submodules/_demos/_template -type f | sort
```

应包含：

```text
build-profile.json5
hvigorfile.ts
obfuscation-rules.txt
oh-package.json5
README.md
src/main/module.json5
src/main/ets/entryability/Demo<Slug>Ability.ets
src/main/ets/pages/<Slug>Page.ets
src/main/resources/base/element/color.json
src/main/resources/base/element/string.json
src/main/resources/base/profile/main_pages.json
src/main/resources/base/media/{background,foreground,startIcon}.png
src/main/resources/base/media/layered_image.json
```

- [ ] 文件齐全，且 `Demo<Slug>Ability.ets` / `<Slug>Page.ets` 的**尖括号占位符未被提前替换**

### A4. 确认 `build-profile.json5` 有双 product

这是**最容易漏、后果最严重**的一项——缺了它整套 demo 隔离机制失效。

- [ ] 可从 `build-profile.example.json5` 复制为 `build-profile.json5`（需按新工程改 SDK 版本并配置签名）；已有工程按下面参考结构补 `sample`
- [ ] `products` 中同时有 `default` 与 `sample`
- [ ] `default` 的模块只有 `entry`
- [ ] 若已有 demo 模块，其 `applyToProducts` 只含 `sample`

参考结构：

```json5
"products": [
  { "name": "default", "signingConfig": "default", "targetSdkVersion": "<<SDK_VERSION>>",
    "compatibleSdkVersion": "<<SDK_VERSION>>", "runtimeOS": "HarmonyOS" },
  { "name": "sample",  "signingConfig": "default", "targetSdkVersion": "<<SDK_VERSION>>",
    "compatibleSdkVersion": "<<SDK_VERSION>>", "runtimeOS": "HarmonyOS" }
]
```

### A5. 补完 sample product 后复跑隔离自检

A2 已跑过一次自检（那时可能因缺 `sample` product 或还没建 demo 而为 PASS/警告）。
补完 A4 的 `sample` product 后**再跑一次**确认：

```bash
export NODE_HOME=<你的 node bin>; export PATH="$NODE_HOME:$PATH"
bash scripts/check-isolation.sh
```

- [ ] 输出 `== 结果: PASS ==`

> 若仍 FAIL：按输出逐条修，**不要跳过**。
> 常见原因：缺 `submodules/_archive/`、`build-profile.json5` 缺 `sample` product、
> 非 entry 模块的 `applyToProducts` 写了 `default`。

**阶段 A 完成标志**：`check-isolation.sh` 输出 `== 结果: PASS ==`，且新工程已具备
`AGENTS.md` + `docs/ai/`（8 文件）+ `scripts/`（3 脚本）+ `submodules/`（README + 模板 + _archive）。

---

## 阶段 B：替换占位符（约 20 分钟，无需设备）

### B1. 找出所有未替换的占位符

```bash
grep -rno '<<[A-Z0-9_]*>>' AGENTS.md docs/ai scripts submodules/README.md submodules/_demos/_template/README.md | grep -v '<<UPPER_SNAKE>>' | sort -u
```

- [ ] 已运行，并保存了待替换清单

### B2. 全局替换表

> **从真实配置读取值，不要凭印象填。** 取值命令见每行「取值方式」。

| 占位符 | 含义 | 取值方式 |
|---|---|---|
| `<<SDK_VERSION>>` | SDK/modelVersion | `grep -n 'SdkVersion' build-profile.json5` |
| `<<BLOCKED_SDK_VERSION>>` | 已验证不可构建的版本 | 保留旧结论或改写（见 PROJECT_MAP §5） |
| `<<BLOCKED_REASON>>` | 不可构建的原因 | 同上 |
| `<<APP_BUNDLE_NAME>>` | 应用包名 | `grep -n 'bundleName' AppScope/app.json5` |
| `<<ABILITY_NAME>>` | 主 Ability 名 | `grep -n '"name"' entry/src/main/module.json5` |
| `<<ABILITY_FILE>>` | Ability 源文件名（含扩展名） | `grep -n 'srcEntry' entry/src/main/module.json5` |
| `<<ENTRY_PAGE>>` | 首屏页面名 | 跟踪 Ability 的 `loadContent` 参数及其分支 |
| `<<ENTRY_STRUCT>>` | 首屏 struct 名 | 读该页面 `.ets` |
| `<<DATE>>` | 今天日期 | `date +%F` |
| `<<TEST_SUITE>>` | 测试套件名 | `grep -rn "describe(" entry/src/ohosTest/ets/test/` |

以下占位符**留待阶段 C 实测后填写**（**不要提前编造**）：

| 占位符 | 何时填 |
|---|---|
| `<<NODE_HOME>>` `<<DEVECO_SDK_HOME>>` `<<HVIGORW>>` | C1 环境自检时确认 |
| `<<PROJECT_ROOT>>` | C1 |
| `<<DEVICE_MODEL>>` `<<DEVICE_SERIAL>>` `<<OS_VERSION>>` | C2 连设备后 |
| `<<VERIFIED_TIME>>` `<<VERIFIED_RESULT>>` `<<VERIFIED_DURATION>>` | C1/C2/C3 实测后 |

### B3. 业务内容替换（需要你自己判断的部分）

| 文件 | 要替换的内容 |
|---|---|
| `SCOPE.md` | `<<PRODUCT_ONE_LINER>>`、功能表、`<<PHASE_GOAL>>`、本期不做、验收标准 |
| `PROJECT_MAP.md` §2 | **入口链全节重写**（这是最需要认真填的一节） |
| `PROJECT_MAP.md` §4A | 初始可留空，随开发累积（**不要编造约定**） |
| `COMPONENT_INDEX.md` | §0 现成示例根目录、§1 主工程已有组件 |
| `DOC_INDEX.md` | §3 索引表（只登记**用过并验证有效**的文档） |
| `DEMO_REGISTRY.md` | 初始可为空 |
| `AGENTS.md` | `<<TITLE_BAR_COMPONENT>>` `<<REFRESH_LIST_COMPONENT>>` 等 UI 路径 |

> **若新工程还没有对应的 UI 组件**：把 `AGENTS.md`「整页沉浸布局」整节**删掉**或标注
> 「待首次实现后补充」。
> ❌ 不要保留指向不存在文件的路径——AI 会尝试读取然后失败。

### B3.1 完整占位符总表（按文件归类，逐个填完）

> 下表覆盖模板中出现的**全部**占位符。填完用 B4 的命令确认清零。

**`AGENTS.md`**

| 占位符 | 填什么 |
|---|---|
| `<<SDK_VERSION>>` | SDK/modelVersion，如 `26.0.0` |
| `<<BLOCKED_SDK_VERSION>>` | 已证实不可构建的版本，如 `26.0.1` |
| `<<ABILITY_NAME>>` | 主 Ability 名，如 `EntryAbility` |
| `<<ENTRY_PAGE>>` | 首屏页面名（不含 `.ets`） |
| `<<COVER_API>>` | 全屏覆盖层 API，如 `bindContentCover` |
| `<<TITLE_BAR_COMPONENT>>` | 顶栏组件路径，如 `components/BlurredTitlePage.ets` |
| `<<REFRESH_LIST_COMPONENT>>` | 列表组件路径 |
| `<<SETTINGS_LAYOUT_COMPONENT>>` | 设置页布局组件路径 |
| `<<STATUS_BAR_SAMPLE>>` | 示范取状态栏高度的页面路径 |
| `<<IMMERSIVE_PAGE_SAMPLE>>` | 沉浸页示例路径 |
| `<<CAROUSEL_SAMPLE>>` | 横向轮播行示例路径 |
| `<<PAGE_SIDE_PADDING>>` | 页面左右留白常量值，如 `16` |

**`PROJECT_MAP.md`**

| 占位符 | 填什么 |
|---|---|
| `<<DATE>>` | 今天日期 `date +%F` |
| `<<APP_BUNDLE_NAME>>` | 包名 |
| `<<ABILITY_NAME>>` / `<<ABILITY_FILE>>` | 主 Ability 名 / 源文件名（含扩展名） |
| `<<ENTRY_PAGE>>` / `<<ENTRY_STRUCT>>` | 首屏页面名 / struct 名 |
| `<<SDK_VERSION>>` | SDK 版本 |
| `<<DEVICE_MODEL>>` | 调试设备型号 |
| `<<ROUTE_PAGE_1>>` / `<<ROUTE_ENTRY_1>>` | 路由页名 / 进入方式（无则写「暂无」） |
| `<<YOUR_CONVENTION>>` / `<<EVIDENCE_PATH>>` | 约定描述 / 证据路径（**成对填**） |
| `<<NEW_RULE>>` / `<<EXPECTED_EVIDENCE>>` | 待落地规则 / 落地后的预期证据 |
| `<<BLOCKED_SDK_VERSION>>` / `<<BLOCKED_REASON>>` | 不可构建版本 / 原因 |
| `<<YOUR_NON_PRODUCT_DIR>>` `<<NATURE>>` | 新工程自己的非产品目录 / 其性质 |
| `<<SLUG>>` `<<YYYYMMDD>>` | 备份目录命名用 |

**`RUNBOOK.md`**

| 占位符 | 填什么 |
|---|---|
| `<<DATE>>` | 今天日期 |
| `<<NODE_HOME>>` `<<DEVECO_SDK_HOME>>` `<<HVIGORW>>` | 环境绝对路径（C1 实测确认） |
| `<<PROJECT_ROOT>>` | 工程根绝对路径 |
| `<<DEVICE_SERIAL>>` `<<DEVICE_MODEL>>` `<<OS_VERSION>>` | 设备信息（C3 实测） |
| `<<ABILITY_NAME>>` `<<APP_BUNDLE_NAME>>` | Ability 名 / 包名 |
| `<<TEST_SUITE>>` `<<N>>` | 测试套件名 / 用例数（C4 实测） |
| `<<VERIFIED_TIME>>` `<<VERIFIED_RESULT>>` `<<VERIFIED_DURATION>>` | 实测时间/结果/耗时 |
| `<<YOUR_ERROR>>` `<<CAUSE>>` `<<FIX>>` | 新增报错行（现象/原因/处理） |
| `<<PASTE_RECORDS_HERE>>` | 历史核对记录（初始留空即可） |

**`SCOPE.md`**

| 占位符 | 填什么 |
|---|---|
| `<<DATE>>` `<<SDK_VERSION>>` | 日期 / SDK 版本 |
| `<<PRODUCT_ONE_LINER>>` | 一句话产品定位（**不要用脚手架默认文案**） |
| `<<FEATURE_1>>` `<<FEATURE_1_ENTRY>>` `<<FEATURE_2>>` `<<FEATURE_2_ENTRY>>` | 功能与入口 |
| `<<STATUS>>` | `已完成` / `进行中` / `本期不做` |
| `<<PHASE_GOAL>>` | 阶段目标（可验证状态） |
| `<<NOT_DOING_3>>` `<<REASON_3>>` | 第三条不做项 / 理由 |
| `<<ACCEPTANCE_1>>` `<<ACCEPTANCE_2>>` | 可客观判定的验收标准 |

**`COMPONENT_INDEX.md`**

| 占位符 | 填什么 |
|---|---|
| `<<DATE>>` | 今天日期 |
| `<<EXAMPLE_ROOT_1>>` `<<NATURE_1>>` `<<DESC_1>>` | 现成示例根目录 / 性质 / 说明 |
| `<<COMPONENT_NAME>>` `<<FILE>>` `<<PURPOSE>>` | 组件名 / 文件名 / 用途 |
| `<<COMMON_NAME>>` | common 能力名 |
| `<<ENTRY_PAGE>>` | 首屏页面名 |
| `<<DEMO_SLUG>>` `<<TOPIC>>` `<<STATE>>` | demo 目录 / 主题 / 状态 |

**`DOC_INDEX.md`**

| 占位符 | 填什么 |
|---|---|
| `<<DATE>>` `<<SDK_VERSION>>` `<<DEVECO_SDK_HOME>>` | 日期 / 版本 / SDK 路径 |
| `<<PLATFORM>>` | 平台名，如 `harmonyos` |
| `<<TOPIC>>` `<<LOCATION>>` `<<NOTE>>` | 主题 / 位置 / 备注（§3.1 用） |
| `<<COMPONENT_TOPIC>>` | ArkUI 组件主题（§3.2） |
| `<<KIT_TOPIC>>` | 系统能力主题（§3.3） |
| `<<YOUR_PITFALL>>` `<<DETAIL>>` | 新增陷阱 / 说明 |

**`DEMO_PLAYBOOK.md`**

| 占位符 | 填什么 |
|---|---|
| `<<DATE>>` `<<DEVICE_SERIAL>>` `<<APP_BUNDLE_NAME>>` | 日期 / 设备序列号 / 包名 |

**`DEMO_REGISTRY.md`**

| 占位符 | 填什么 |
|---|---|
| `<<DATE>>` | 今天日期 |
| `<<SLUG>>` `<<TOPIC>>` `<<NOTE>>` | demo 目录 / 主题 / 备注 |
| `<<REF_SLUG>>` `<<REF_PATH>>` `<<REF_TOPIC>>` `<<REF_DESC>>` | 长期参考示例四要素 |

**`submodules/README.md`**

| 占位符 | 填什么 |
|---|---|
| `<<DATE>>` `<<BASELINE_DEMO>>` | 日期 / 命名校验的基准 demo 名 |
| `<<APP_BUNDLE_NAME>>` | demo 模板 README 中 `aa start` 命令的包名（模板已安装，阶段 B 一并替换） |

**真机回归与 demo 模板**

- `scripts/device-test.sh` 复用 `<<APP_BUNDLE_NAME>>` 和 `<<ABILITY_NAME>>`，按目标配置填写。同步核对模块名、测试模块和产物路径。
- `docs/ai/DEVICE_TESTING.md` 复用 `<<DATE>>`、`<<DEVICE_SERIAL>>`、`<<TEST_SUITE>>`。每次连接重新选设备。
- `submodules/_demos/_template/README.md` 需替换 `<<APP_BUNDLE_NAME>>`。保留单尖括号的 `<slug>` 与 `<Slug>` 供生成脚本使用。

**说明性占位符（不用填，属文档自述）**

`<<UPPER_SNAKE>>`（占位符格式说明）——出现在 `AGENTS.md` 的说明句里，保留即可。

### B4. 替换后自检

```bash
# 1) 不应再有未替换的占位符（C 阶段占位符除外）
grep -rno '<<[A-Z0-9_]*>>' AGENTS.md docs/ai scripts submodules/README.md submodules/_demos/_template/README.md | grep -v '<<UPPER_SNAKE>>' | sort -u

# 2) COMPONENT_INDEX 登记的路径必须真实存在（已排除占位符示例，避免误报）
grep -oE '`entry/src/[^`]+`' docs/ai/COMPONENT_INDEX.md \
  | tr -d '`' | grep -v '<<' | grep -vE '^entry/src/\[|Xxx\.' | sort -u \
  | while read -r p; do
      [ -e "$p" ] && echo "ok   $p" || echo "缺失 $p"
    done
```

- [ ] 占位符已清零（或仅剩 C 阶段待填项）
- [ ] `COMPONENT_INDEX` 无「缺失」行

---

## 阶段 C：实测回填（1–2 小时，**必须连设备**）

> 这一阶段不能跳过。RUNBOOK 里没实测的命令按本工作流自身的定义就是「猜」，
> 会污染事实源，比不写更糟。

### C1. 环境自检

```bash
export NODE_HOME=<node bin>
export DEVECO_SDK_HOME=<sdk 目录>
export HVIGORW=<hvigorw 绝对路径>

[ -x "$NODE_HOME/node" ] && echo "node ok" || echo "NODE_HOME 失效"
[ -d "$DEVECO_SDK_HOME/default" ] && echo "sdk ok" || echo "SDK 失效"
[ -x "$HVIGORW" ] && echo "hvigorw ok" || echo "hvigorw 失效"
```

- [ ] 三项全 ok，回填 RUNBOOK §0
- [ ] 根目录已 `git init` 或记录「未初始化 Git」（这是 PROJECT_MAP 应记录的事实）

### C2. 构建实测

```bash
cd <新工程根>
$HVIGORW --mode module -p product=default -p module=entry@default \
  -p buildMode=debug assembleHap --no-daemon; echo "exit=$?"
```

- [ ] `exit=0` 且 `BUILD SUCCESSFUL`
- [ ] 产物时间戳更新
- [ ] 回填 RUNBOOK §1.1

### C3. 安装启动实测

```bash
hdc list targets
export SERIAL='<<DEVICE_SERIAL>>'
devecocli run --skip-build --module entry --ability <<ABILITY_NAME>> --device "$SERIAL"
hdc -t "$SERIAL" shell aa dump -l | grep -A6 '<<APP_BUNDLE_NAME>>:entry'
```

- [ ] `App installed successfully`
- [ ] `start ability successfully`
- [ ] `aa dump -l` 显示 `state #FOREGROUND`
- [ ] 回填 RUNBOOK §2.5、§5

### C4. 测试实测

```bash
$HVIGORW --mode module -p product=default -p module=entry@ohosTest -p buildMode=debug assembleHap
hdc -t "$SERIAL" install -r entry/build/default/outputs/ohosTest/entry-ohosTest-signed.hap
hdc -t "$SERIAL" shell aa test -b <<APP_BUNDLE_NAME>> -m entry_test \
  -s unittest OpenHarmonyTestRunner -s class <<TEST_SUITE>> -w 60
```

- [ ] `Tests run: N, Failure: 0, Error: 0, Pass: N`
- [ ] `TestFinished-ResultCode: 0`
- [ ] 回填 RUNBOOK §3.1，并按 `docs/ai/DEVICE_TESTING.md` 记录目标设备、实际套件、界面证据和数据恢复情况。可用 `bash scripts/device-test.sh all '<<TEST_SUITE>>'` 执行指定套件的完整流程。

### C5. 把真实踩坑写进报错对照表

- [ ] RUNBOOK §4 已按**实际遇到的报错**增删（删掉新工程碰不到的，补上新增的）
- [ ] 每条格式为「现象 → 原因 → 处理」，处理动作具体到能照做

### C6. 补 PROJECT_MAP §4A

- [ ] 至少登记 **3 条**有文件路径证据的约定
- [ ] 每条路径都真实存在

---

## 阶段 D：验收（约 20 分钟，无需设备）

### D1. 冷启动理解测试

按 [checklists/COLD_START_TEST.md](checklists/COLD_START_TEST.md) 执行：

- [ ] **开全新会话**（不是当前会话）
- [ ] 粘贴 7 个问题
- [ ] 评分 ≥6/7，且第 4 项（约定带真实路径）通过

### D2. 按判定规则修复

- [ ] 答案不一致的项，**改文档**（不是调提示词）
- [ ] 补完后**重跑一次**确认

### D3. 最终确认

在新工程根目录执行：

```bash
# 1) 隔离自检
bash scripts/check-isolation.sh              # 期望 == 结果: PASS ==

# 2) 核对测试脚本入口
bash scripts/device-test.sh --help

# 3) 仅排除模板中保留的格式说明
grep -rno '<<[A-Z0-9_]*>>' AGENTS.md docs/ai scripts submodules/README.md submodules/_demos/_template/README.md | grep -v '<<UPPER_SNAKE>>'
```

- [ ] 隔离自检 PASS，测试脚本帮助可读，实际测试结果已回填
- [ ] 所有待填项已处理，冷启动测试 ≥6/7 且第 4 项通过，缺口已复测
- [ ] 仅当用户明确要求并指定位置时验证 demo 生成，按 `DEMO_PLAYBOOK.md` 独立构建并复查隔离
- [ ] 发布 / 上架时对照 [发布清单](checklists/RELEASE_CHECKLIST.md) 检查版本归档、更新说明与多设备预览

---

## 附：回滚方法

按安装输出逐项复核本次新增文件，保留 `[SKIP]` 文件和所有原有目录。对覆盖或手动合并的文件，从迁移前备份逐项恢复并保留同期业务改动。手工调整过双 product 或 demo 登记时，单独核对 `build-profile.json5` 差异。恢复后重跑项目原有验证。
