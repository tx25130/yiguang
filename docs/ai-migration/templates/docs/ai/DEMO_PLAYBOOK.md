# DEMO_PLAYBOOK（demo 生成 / 选择 / 接入流程）

> **模板说明**：本文件定义 demo 的完整生命周期。
> 核心纪律：**默认不生成 demo**；只有在用户明确要求且指定位置时才生成。
>
> demo 的存在的意义：给「不熟悉的 UI 方案」提供一个可运行、可对比、可挑选的隔离实验场，
> 选定后再把代码摘进主工程。**不是**为了让 AI 自由发挥。

最后核对：<<DATE>>（初始化）

---

## 0. 总原则

1. **默认不生成 demo。** AI 遇到「不熟悉的组件」时的正确反应是：
   查 `COMPONENT_INDEX.md` → 查 `DOC_INDEX.md` → 都没有则**停下报告**。
   demo 是用户主动要求的产物，不是 AI 的默认输出。
2. demo **只生成和独立构建验证**。收到用户明确的运行要求后，才安装/启动/打开预览器。
3. demo 只挂 `sample` product，**永不进入 `default`**。
4. demo 的代码只能**摘取**进主工程，不能**引用**（禁止 `file:` 依赖、禁止 import）。
5. 每次 demo 操作后跑 `bash scripts/check-isolation.sh`，必须 PASS。

---

## 1. 何时才生成 demo（仅用户显式触发）

| 情形 | 是否生成 demo |
|---|---|
| 用户说「生成一个 demo / 做个样例 / 我想看看几种方案」并指定位置 | ✅ 生成 |
| AI 自己发现某组件不熟，想先试试 | ❌ **不生成**，停下报告缺什么 |
| 用户说「实现一个 XX 页面」 | ❌ 不生成，直接按门禁实现 |
| 用户说「不确定用哪种方案」 | ⚠️ 先问用户是否要 demo，得到明确同意才生成 |

触发语句示例（用户原话）：
- 「生成一个 demo 试试」
- 「在 `submodules/_demos` 下做个 XX 样例」
- 「我想对比三种写法」

---

## 2. 生成粒度与命名

| 项 | 规范 | 示例 |
|---|---|---|
| 目录名 | `snake_case`，小写字母/数字/下划线 | `top_tab_motion` |
| 模块名 | `demo_<slug>` | `demo_top_tab_motion` |
| Ability 名 | `Demo<Slug>Ability` | `DemoTop_tab_motionAbility` |
| 首页 | `pages/<Slug>Page.ets` | `pages/Top_tab_motionPage.ets` |
| 附加页 | 以 `<Slug>` 为前缀 | `pages/Bottom_navBasicPage.ets` |
| 配套 HAR | `<slug>_library`（不带 `demo_` 前缀，只被同目录 demo 依赖） | `top_nav_library` |
| product | 只挂 `sample` | `applyToProducts: ["sample"]` |

> 这些规范不是风格问题：`scripts/check-isolation.sh` 断言 5 会**实际校验**目录名与模块名，
> 不符合就 FAIL。

---

## 3. 生成步骤

```bash
# 1. 生成脚手架（自动复制 _template、替换占位符、登记到 build-profile.json5）
bash scripts/new-demo.sh <slug>

# 2. 编辑页面实现
#    submodules/_demos/<slug>/src/main/ets/pages/<Slug>Page.ets

# 3. 独立构建验证（不安装、不启动）
$HVIGORW --mode module -p product=sample -p module=demo_<slug>@default \
  -p buildMode=debug assembleHap --no-daemon; echo "exit=$?"

# 4. 隔离自检
bash scripts/check-isolation.sh

# 5. 登记到 DEMO_REGISTRY.md
```

成功判据：构建 `exit=0`、`BUILD SUCCESSFUL`、
产物 `submodules/_demos/<slug>/build/sample/outputs/default/demo_<slug>-default-signed.hap` 时间戳更新，
且隔离自检 PASS。

> 前置：根 `build-profile.json5` 必须同时含 `default` 与 `sample` 两个 product（模板见 `build-profile.example.json5`，
> 说明见迁移包 `MIGRATION_CHECKLIST.md` §A4）；缺 `sample` 时隔离自检会 FAIL。

---

## 4. 独立构建与按需运行

### 4.1 仅构建（默认行为）

见 §3 第 3 步。**默认到此为止**，不安装不启动。

### 4.2 运行（仅在用户明确要求后）

demo 是**同 bundle 下的 feature 模块**，其 Ability 未配置桌面启动入口
（无 `entity.system.home` skills），所以：

> **demo 没有桌面图标。** 桌面图标只会打开主应用 `EntryAbility`。
> demo 必须用 `aa start -a Demo<Slug>Ability -b <bundleName>` 拉起。

```bash
SERIAL=<<DEVICE_SERIAL>>          # hdc list targets 取实际值
HAP=submodules/_demos/<slug>/build/sample/outputs/default/demo_<slug>-default-signed.hap

# 1) 安装 demo HAP（要求主应用已安装，且包名/版本/签名匹配）
hdc -t "$SERIAL" install -r "$HAP"

# 2) 用 aa start 拉起 demo 的 Ability（这是唯一启动入口）
hdc -t "$SERIAL" shell aa start -a Demo<Slug>Ability -b <<APP_BUNDLE_NAME>>

# 3) 核对前台
hdc -t "$SERIAL" shell aa dump -l | grep -A6 'demo_<slug>'
```

成功判据：`install bundle successfully`、`start ability successfully`，
`aa dump -l` 中 `Demo<Slug>Ability` 为 `state #FOREGROUND`。

### 4.3 常见构建问题

- 切换 product 构建时，Hvigor 可能清理另一产品的产物 → 遇到「本地 HAP 包不存在」时，
  确认 product 后重新构建，并核对上面的签名 HAP 路径。
- 若 IDE 部署 feature demo 报 `Metadata validation failed`，可用模拟器的本地多 HAP 安装功能，
  把主应用 HAP 与该 demo 签名 HAP 同时安装。两包的包名、版本、签名须匹配。

---

## 5. 用户挑选

demo 构建完成后，向用户呈现：

1. 各方案的**差异点**（一张对比表，不要只给截图）
2. 每个方案的**取舍**（性能 / 实现复杂度 / 视觉一致性）
3. 明确询问「选哪个」

**不得替用户做选择，也不得把多个方案都并进主工程。**

---

## 6. 选中后并入主工程（promote）

demo 的代码只能**摘取**，不能**引用**：

```text
✅ 允许：把 demo 里的 @Builder / struct 复制进
        entry/src/main/ets/{components,pages}/，按主工程约定裁剪

❌ 禁止：entry/oh-package.json5 加 file: 依赖
❌ 禁止：entry/src 里 import '_demos/...' 或 'demo_...'
❌ 禁止：把 demo 模块挂到 default product
```

并入时要做的事：

1. 按 `AGENTS.md`「组件一致性」检查：是否已有同名/同功能组件？有就合并，不新建平行实现。
2. 文案与颜色迁到 `resources/base|dark/element`，不留硬编码。
3. 图标改 `sys.symbol.*`（如果 demo 用了自定义图标）。
4. 登记到 `COMPONENT_INDEX.md` §1（主工程已有实现）。
5. 更新 `DEMO_REGISTRY.md` 状态为 `已采纳`。
6. 构建 `exit=0` + 隔离自检 PASS + 设备实机核对。

**并入后 demo 保留多久？** 见 `submodules/README.md` 的归档规则：确认主工程实现稳定后，
把 demo 移到 `submodules/_archive/`，状态改 `已归档`。

---

## 7. 隔离红线（同 `AGENTS.md`）

- demo 只挂 `sample` product；`default` product 只允许 `entry`
- `entry/oh-package.json5` 不得依赖任何 `demo_*` / `submodules` 库
- `entry/src` 不得 `import` `_demos/` 或 `demo_*`
- 禁止反向 `file:` 引用
- 提交前 `bash scripts/check-isolation.sh` 必须 PASS

---

## 8. 可选强化（默认不做）

以下项**默认不启用**，需要时再按用户要求加：

- demo 内加多方案 Tab 切换对比
- demo 自动截图归档到 `docs/assets/`
- demo 构建纳入 CI

> 理由：这些都会增加维护成本，而在 demo 生命周期很短的场景下收益有限。
