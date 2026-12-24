# submodules —— demo 与参考示例区

> **模板说明**：本文件定义 `submodules/` 的职责边界。
> AI 读到这个文件后应该明确：这里的东西**可以读、可以复刻，但不能被主工程引用**。

最后核对：<<DATE>>（初始化）

---

## 1. 职责

`submodules/` 存放**不进入正式包**的内容：

| 子目录 | 职责 | 参与构建 |
|---|---|---|
| `_demos/` | 候选 demo：可独立运行、可对比方案、供用户挑选 | 仅 `sample` product |
| `_demos/_template/` | demo 脚手架模板（不是 demo 本身） | 否 |
| `_archive/` | 改动前备份、已归档 demo | 否 |

---

## 2. 隔离规则（强制）

```text
✅ submodules/_demos/*  →  只挂 product `sample`
✅ 选中 demo 后          →  摘取代码到 entry/src/main/ets/{components,pages}
❌ entry/oh-package.json5 →  不得依赖 demo_* / submodules
❌ entry/src              →  不得 import _demos/ 或 demo_*
❌ default product        →  只允许 entry
```

自检命令：

```bash
bash scripts/check-isolation.sh   # 期望：== 结果: PASS ==
```

这条脚本会实际断言 5 项（product 归属、依赖、import、目录存在性、命名规范），
任何一项不满足就 FAIL。**提交前必须 PASS。**

---

## 3. 命名规范

| 项 | 规范 | 校验方 |
|---|---|---|
| 目录名 | `snake_case`（小写字母/数字/下划线，且不以 `_` 开头） | `check-isolation.sh` 断言 5 / `new-demo.sh` |
| 模块名 | `demo_<slug>` | `check-isolation.sh` 断言 5 |
| 模块 `srcPath` | 位于 `submodules/_demos/<slug>/` 下（可再嵌套一层，如 `<slug>/demo_<slug>`） | `check-isolation.sh` 断言 5 |
| Ability 名 | `Demo<Slug>Ability` | 约定 |
| 首页 | `pages/<Slug>Page.ets` | 约定 |
| 附加页 | `pages/<Slug>XxxPage.ets`（以 `<Slug>` 开头，避免多个 demo 同 bundle 重名） | 约定 |
| 路由/资源 key | 路由以 `<slug>` 作前缀；资源 key 不强制前缀但不得与 entry 或在装 demo 冲突 | 约定 |
| 配套 HAR | `<slug>_library`（不带 `demo_` 前缀），只被同目录的 demo HAP 依赖 | 约定 |
| 模块登记 | 根 `build-profile.json5` 的 `modules` 中 `srcPath` 指向实际目录，`applyToProducts` 只写 `sample` | `check-isolation.sh` 断言 1 |

基准示例：`submodules/_demos/<<BASELINE_DEMO>>/`（校验脚本以此类推）。

---

## 4. 生成与使用

```bash
bash scripts/new-demo.sh <slug>      # 生成脚手架 + 自动登记到 build-profile.json5
```

详细流程见 `docs/ai/DEMO_PLAYBOOK.md`，台账见 `docs/ai/DEMO_REGISTRY.md`。

**默认行为**：生成 + 独立构建验证。
**不默认**：安装、启动、打开预览器——需用户明确要求。

---

## 5. 归档

- 归档目标：`submodules/_archive/`
- 已归档 demo **不得**作为实现参考（可能已过期或已被证明不可行）
- 归档时保留 README，写清结论与归档原因
- `_archive/` 不参与构建与打包

---

## 6. 常见误区

| 误区 | 正确做法 |
|---|---|
| 「demo 能跑，直接引用它」 | 只能摘取代码，不能引用 |
| 「把 demo 挂到 default 就没那么麻烦」 | 绝对禁止；`check-isolation.sh` 会 FAIL |
| 「归档了就可以删了」 | 保留 README 结论，避免重复踩坑 |
| 「AI 觉得组件不熟就自己建 demo」 | 停下报告；demo 仅用户明确要求时生成 |
| 「demo 构建通过就等于可用」 | 还需用户挑选 + 摘取 + 按主工程约定适配 |
