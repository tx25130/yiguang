# entry/src/main/ets/components

最后核对：2026-12-19

本目录收纳**从 demo 提升上来的可复用 UI 组件**（`@Component`，非 `@Entry`）。

约定：
- 文件名用 PascalCase，如 `FloatingTabBar.ets`。
- 组件不在此处自行 `@Entry`；页面级代码仍放 `entry/src/main/ets/pages/` 并登记 `main_pages.json`。
- 从 `submodules/_demos/<slug>/` 摘取代码时，只复制「选中」的实现，不引入对 demo 模块的依赖（禁止 `import 'demo_*'`）。
- 提升完成后在 `docs/ai/COMPONENT_INDEX.md §1` 登记一行，并在 `docs/ai/DEMO_REGISTRY.md` 标记 `adopted`。

> 说明：本 README 仅作目录说明，不参与 ArkTS 编译。
