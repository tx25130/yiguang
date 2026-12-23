# submodules — demo / 示例区

最后核对：2026-12-19（全量核对：补 `tabbar_layer`；移除已不在仓库的 MultiPictureBeautification）

本目录是「示例与候选 demo」的集中地，**不属于主工程（entry）的打包范围**。主工程只在 `entry/`，`default` product 只含 `entry`。

## 目录职责

| 目录 | 职责 | 是否进主包 |
|---|---|---|
| `submodules/_demos/<slug>/` | 候选 demo 沙箱与导航参考示例（一次需求一个，可丢弃） | 只挂 `sample` product，不进 `default` |
| `submodules/_archive/<slug>/` | 已采纳 / 废弃 demo 的归档 | 否 |
| `submodules/_demos/bottom_nav/` | 参考示例：底部导航（`demo_bottom_nav` HAP + `bottom_nav_library` HAR） | 否（`sample` product） |
| `submodules/_demos/top_nav/` | 参考示例：顶部导航（`demo_top_nav` HAP + `top_nav_library` HAR） | 否（`sample` product） |
| `submodules/_demos/top_tab_motion/` | 候选 demo：顶部标题动效三方案（`demo_top_tab_motion`），已被主工程采纳 | 否（`sample` product） |
| `submodules/_demos/refreshcompare/` | 候选 demo：下拉刷新两方案（`demo_refreshcompare`），方案 B 已被主工程采纳 | 否（`sample` product） |
| `submodules/_demos/page_layouts/` | 候选 demo：页面布局九格式（`demo_page_layouts`；单列/多列/瀑布流/栅格/分栏/换行/层叠/相对/吸顶），构建通过，未真机运行 | 否（`sample` product） |
| `submodules/_demos/tabbar_layer/` | 候选 demo：模糊标题栏层 vs Tabs 原生 tabBar 层级验证（`demo_tabbar_layer`），Mate 80 实机已验证 | 否（`sample` product） |
| `submodules/_demos/_template/` | 新 demo 脚手架模板（`scripts/new-demo.sh` 使用，不是可运行模块） | 否 |

## 三条隔离规则（强制，`scripts/check-isolation.sh` 校验）

1. demo 模块只允许 `applyToProducts: ["sample"]`；`default` product 只含 `entry`。
2. `entry/oh-package.json5` 不得依赖任何 `demo_*` / `submodules` 库。
3. `entry/src` 不得 `import` `_demos/` 或 `demo_*`。

## 命名规范（强制，`top_tab_motion` 为基准示例）

- 目录：`submodules/_demos/<slug>`；`<slug>` 必须是 **snake_case**：小写字母/数字，单词间用单个下划线，如 `top_tab_motion`、`bottom_nav`、`top_nav`。禁止驼峰、连字符和无语义命名。
- 入口模块：`demo_<slug>`，与 slug 逐字对应（`top_tab_motion` → `demo_top_tab_motion`）。
- Ability：`Demo<Slug>Ability`，`<Slug>` 是把 slug 首字母大写的原样字符串（`top_tab_motion` → `DemoTop_tab_motionAbility`）。
- 页面：入口页 `pages/<Slug>Page`（`Top_tab_motionPage.ets`）；同一 demo 的附加页以 `<Slug>` 为前缀（如 `Bottom_navBasicPage.ets`），避免多个 demo 装进同一 bundle 时重名。
- 路由名：以 `<slug>` 作前缀；资源 key 不强制前缀，但不得与 entry 资源冲突。
- 配套 HAR 组件库：`<slug>_library`（如 `bottom_nav_library`、`top_nav_library`），不带 `demo_` 前缀，只被同目录的 demo HAP 依赖。
- 登记：入口模块同时登记到根 `build-profile.json5` 的 `modules`，`srcPath` 指向 `submodules/_demos/<slug>/<module>`，`applyToProducts` 只写 `sample`。

## 生成 / 运行一个 demo

```bash
bash scripts/new-demo.sh <slug>            # 从 _template 生成并自动登记到 sample product
export NODE_HOME=/storage/Users/currentUser/usr/local/node/24.19.0/bin
export DEVECO_SDK_HOME=/storage/Users/currentUser/usr/local/commandline-tools/26.0.0.201/sdk
export HVIGORW=/storage/Users/currentUser/usr/local/commandline-tools/26.0.0.201/hvigor/bin/hvigorw
$HVIGORW --mode module -p product=sample -p module=demo_<slug>@default -p buildMode=debug assembleHap --no-daemon
hdc install -r submodules/_demos/<slug>/build/sample/outputs/default/demo_<slug>-default-signed.hap
hdc shell aa start -a Demo<Slug>Ability -b com.tx.yiguang
```

流程细节见 `docs/ai/DEMO_PLAYBOOK.md`，demo 台账见 `docs/ai/DEMO_REGISTRY.md`。
