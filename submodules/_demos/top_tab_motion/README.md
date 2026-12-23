# 顶部标题栏动效对比

最后核对：2026-12-17

在同一组三个栏目中对比动效。使用页面上方的三个方案按钮，点选栏目标题或在卡片区左右滑动即可切换栏目。

| 方案 | 预期效果 |
|---|---|
| 跟手下划线 | 拖动时指示线随手势移动，松手后对齐当前栏目。 |
| 标题渐变 | 切换时，选中新标题逐渐提亮并轻微放大，原标题恢复常态。 |
| 滑动胶囊 | 圆角选中背景平滑滑到目标栏目，文字排列保持等宽。 |

参考 `docs/ai/COMPONENT_INDEX.md` 的首页栏目和卡片、顶部导航三方案，以及本地官方
`animationcollection` 的 `SwiperSmoothVariation.ets`。构建使用项目现有的 SDK 26.0.0。

入口为 `DemoTop_tab_motionAbility → pages/Top_tab_motionPage`。页面仅用于对比顶部标题动效，
内容卡片为示意，横向切换在首尾停止。

## 构建

按 [RUNBOOK §0](../../../docs/ai/RUNBOOK.md) 设置构建环境，再独立构建。

```bash
$HVIGORW --mode module -p product=sample -p module=demo_top_tab_motion@default -p buildMode=debug assembleHap --no-daemon
```

签名 HAP 位于 `build/sample/outputs/default/demo_top_tab_motion-default-signed.hap`。

在 DevEco Studio 里调试时先同步工程，选择 Product `sample`、模块 `demo_top_tab_motion`、
Target `default`。若切换产品后提示「本地 HAP 包不存在」，以 `sample` 重新构建。

安装与启动按 [RUNBOOK §2.3](../../../docs/ai/RUNBOOK.md) 在用户明确要求时执行。

## 模拟器联调

这个 demo 的 HAP 是 `feature`。首次在模拟器验证时，可以把主模块 `entry-default-signed.hap`
和 demo 的签名 HAP 一起部署。两者使用同一包名、版本和调试签名，模拟器镜像需支持 API 26。

如果 IDE 的 Run/Debug 部署提示 `Metadata validation failed`，可改用模拟器的本地多 HAP
安装入口。将两份 HAP 一起拖入模拟器窗口，安装后按 Ability 启动 demo。

```bash
hdc -t "$EMULATOR_TARGET" shell aa start -a DemoTop_tab_motionAbility -m demo_top_tab_motion -b com.tx.yiguang
```

`EMULATOR_TARGET` 使用 `hdc list targets` 中对应模拟器的连接标识。
