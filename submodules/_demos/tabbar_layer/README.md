# demo tabbar_layer

最后核对：2026-12-19

- 场景：验证「HdsNavigation 模糊标题栏那一层」能否由 Tabs 原生 tabBar 承载——即主工程标题页签为什么必须用 Stack 覆盖层自绘，而不能直接用原生 tabBar。
- 预期效果：变体 A 中覆盖层页签清晰、可点、位于模糊标题栏之上；变体 B 中原生顶部 tabBar 要么被模糊覆盖层盖住（发糊/被染色），要么点击被覆盖层拦截，要么被挤到标题栏下方——两者至少一项与 A 不同。
- 依赖文档：`docs/ai/DOC_INDEX.md` 中「HdsNavigation / 渐变模糊」相关行；结构复刻自本工程 `entry/src/main/ets/components/BlurredTitlePage.ets`（复制裁剪，非 import）。
- 已知限制：变体 B 用纯 ArkUI `Navigation`（`hideTitleBar`）而非 `HdsNavigation`——SDK 的 `HdsNavigationTitleMode` 枚举只有 FREE/FULL/MINI/MODAL，无「隐藏」档，系统标题栏会参与遮挡、污染「tabBar 被模糊层盖住」这一单一变量。因此 B 的模糊层是自绘 `backgroundBlurStyle(COMPONENT_THIN)` + 半透明底色，与 HdsNavigation 的 GRADIENT_BLUR 观感略有差异，但层级关系一致。

## 运行

```bash
$HVIGORW --mode module -p product=sample -p module=demo_tabbar_layer@default -p buildMode=debug assembleHap --no-daemon
hdc install -r submodules/_demos/tabbar_layer/build/sample/outputs/default/demo_tabbar_layer-default-signed.hap
hdc shell aa start -a DemoTabbar_layerAbility -b com.tx.yiguang
```

## 变体

| 变体 | 入口 | 说明 |
|---|---|---|
| A | `pages/Tabbar_layerPage`（默认，顶部切到 A） | 复刻 BlurredTitlePage：HdsNavigation GRADIENT_BLUR 标题栏 + Stack 顶层覆盖层放页签/切换器，正文 Tabs 原生 tabBar 高度 0 |
| B | 同一页顶部切到 B | 同款模糊覆盖层，但正文页签用 Tabs 原生顶部 tabBar（barPosition.Start），观察其层级与可点性 |

## 观察要点

1. 变体 B 下，原生 tabBar（时间/地点/主题）相对 56vp 模糊覆盖层的位置：在其上方、被盖住、还是被推到下方。
2. 变体 B 下点击被覆盖层遮挡区域的 tabBar，是否能切页（覆盖层是否吃掉点击事件）。
3. 滚动列表到标题栏下方，对比两变体模糊覆盖的观感差异（A 为 HdsNavigation GRADIENT_BLUR，B 为自绘 COMPONENT_THIN）。

## 实机验证结论（2026-12-19，Mate 80 / SGT-AL50，1280×2832）

**结论：原生 tabBar 无法「住进」模糊标题栏那一层，主工程标题页签必须用 Stack 覆盖层自绘（维持现状）。**

三重证据：

1. **视觉（`screenshot_b.jpeg`）**：变体 B 下原生 tabBar 的「时间/地点/主题」与覆盖层切换器「A 覆盖层/B 原生tabBar」**挤在同一条 56vp 顶部带里，文字直接重叠穿插**——原生 tabBar 不能居于模糊标题栏之上独立成行，只能与覆盖层争抢同一块区域。
2. **布局树（`uitest dumpLayout`）**：原生 `TabBar` 节点 `[0,137][1280,332]`（高≈49vp），覆盖层切换器 Text `y 185–284`——**两者 y 区间完全重叠**，证实同带冲突。变体 A 中正文 Tabs 的 `barHeight(0)`，页签行作为 Stack 顶层覆盖物独立于模糊层之上，无冲突（`screenshot_a.jpeg`）。
3. **可点性（`uitest uiInput click` + 截图）**：点击落在覆盖层矩形内的「主题」(1065,234) 能穿透覆盖层触发原生 tabBar 切页（高亮从「时间」迁到「主题」）——覆盖层无背景色区域不拦截命中测试。即「能点到」但「层级冲突无解」：即便点击可达，原生 tabBar 仍无法在模糊标题栏层之上独立排版。

> 可点性是副作用而非能力：覆盖层只为放切换器，恰好没挡住下方 tabBar 的命中；真实主工程里标题栏还要放玻璃胶囊等可交互件，覆盖层会更大，冲突更明显。