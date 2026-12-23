# demo refreshcompare — 下拉刷新两方案对比

最后核对：2026-12-17

- 场景：对比两种下拉/加载刷新方案在同一页面上的观感与交互
- 预期效果：
  - 方案 A `SwipeRefresherV2`（API 26，系统加载提示组件）：点「开始加载」显示系统加载动画，1.2s 后结束
  - 方案 B `Refresh` + `refreshingContent`（API 12+，自定义下拉刷新头）：在上方列表下拉，刷新头显示 `LoadingProgress` + 状态文案，完成后追加一行
- 依赖文档：`docs/ai/DOC_INDEX.md` 中「SwipeRefresher / Refresh 下拉刷新」相关行
- 已知限制：`SwipeRefresherV2` 仅是"加载状态提示"组件（`content`/`isLoading`），本身不承载下拉手势；`Refresh` 才是手势容器

## 覆盖的组件 / API

| 方案 | 导入 | 关键 API |
|---|---|---|
| A | `import { SwipeRefresherV2 } from '@ohos.arkui.advanced.SwipeRefresherV2'` | `SwipeRefresherV2({ content, isLoading })`（API 26，状态管理 V2） |
| B | `import { ComponentContent } from '@kit.ArkUI'` | `Refresh({ refreshing: !!this.isRefreshing, refreshingContent })`、`.onStateChange`、`.onRefreshing`、`.refreshOffset`、`.pullToRefresh` |

## 运行

```bash
$HVIGORW --mode module -p product=sample -p module=demo_refreshcompare@default -p buildMode=debug assembleHap --no-daemon
hdc install -r submodules/_demos/refreshcompare/build/sample/outputs/default/demo_refreshcompare-default-signed.hap
hdc shell aa start -a DemoRefreshcompareAbility -b com.tx.yiguang
```

> 入口页：`submodules/_demos/refreshcompare/src/main/ets/pages/RefreshcomparePage.ets`（`@Entry @ComponentV2`）
