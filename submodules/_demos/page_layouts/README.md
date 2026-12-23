# 页面布局对比

## 场景

在同一页面切换九种布局，用同一组本地示例比较窗口缩放后的排版。
模块 `demo_page_layouts` 只挂 `sample` product，入口为
`DemoPage_layoutsAbility` → `pages/Page_layoutsPage`。

## 预期效果

页面默认显示单列列表。顶部选择器可横向滑动，点击任一选项即可切换，内容超出可用高度时可以向下滚动。

| 选项 | 控件 | 宽度策略 |
|---|---|---|
| 单列 | `List`、`ListItem` | 始终单列通栏 |
| 多列 | `List.lanes()` | 小于 336vp 为 1 列，336vp 至不足 600vp 为 2 列，600vp 起为 3 列 |
| 瀑布流 | `WaterFlow`、`FlowItem` | 600vp 以下 2 列，600vp 起 3 列，卡片高度不同 |
| 栅格 | `GridRow`、`GridCol` | 336vp 以下 4 格、每卡占 4 格；336vp 起 8 格、每行 5:3；600vp 起 12 格、每行 6:3:3 |
| 分栏 | `Row`、`Column`、`Scroll` | 600vp 以下上下堆叠，600vp 起列表居左(32%)、详情居右；点选更新详情 |
| 换行 | `Flex`、`FlexWrap.Wrap` | 标签按可用宽度自然换行 |
| 层叠 | `Stack` | 主题色背板 + 底部信息面板，面板覆盖背板下部 |
| 相对 | `RelativeContainer`、`alignRules` | 左侧 96vp 色块固定，文字区锚到色块右缘与容器右边界 |
| 吸顶 | `List`、`ListItemGroup`、`StickyStyle.Header` | 按卡片顺序分两组，滚动时组标题吸顶 |

断点与分组规则集中在同页 `Page_layoutsPolicy.ets` 的纯函数中：`listLaneCount`、`waterfallColumns`、
`isWideLayout`、`stickyGroupSplit`，常量 `COMPACT_WIDTH=336`、`WIDE_WIDTH=600`。

## 依赖文档

使用 HarmonyOS API 26.0.0、ArkUI 状态管理 V1。模块登记和入口配置沿用 `docs/ai/DOC_INDEX.md` 的模块/产品/路由条目。

布局 API 见官方文档：
[List](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-container-list)、
[ListItemGroup](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-container-listitemgroup)、
[GridRow](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-container-gridrow)、
[WaterFlow](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-layout-development-waterflow)、
[层叠布局](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/arkts-layout-development-stack-layout)、
[相对布局](https://developer.huawei.com/consumer/cn/doc/doccenter-capabilities/arkts-layout-development-relative-layout)、
[页面布局场景](https://developer.huawei.com/consumer/cn/doc/best-practices/bpta-multi-device-page-layout)。

## 已知限制

示例使用固定的本地数据与浅色资源。层叠与相对布局的卡片高度为预设值；吸顶分组按 6 张卡片均分为两组。
本 demo 未接入主应用，需真机/模拟器验证时按 `docs/ai/RUNBOOK.md` §2.3 用 `aa start` 拉起。
