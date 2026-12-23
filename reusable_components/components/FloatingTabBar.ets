import { hdsMaterial, HdsTabs, HdsTabsController } from '@kit.UIDesignKit';

/**
 * 底部悬浮导航栏（参考模板，复制后使用；本目录不参与编译、禁止 import）。
 *
 * 用法：
 *   FloatingTabBar({ controller: c, materialLevel: ..., pages: (): void => {
 *     TabContent() { PageA() }.tabBar(this.item(0))
 *     TabContent() { PageB() }.tabBar(this.item(1))
 *   }})
 * 说明：TabContent 及其 .tabBar 由调用方提供；本组件只封装 HdsTabs 的
 *      悬浮栏外观（barPosition/barOverlap/barFloatingStyle/gradientMask）与事件透传。
 */
const BAR_HEIGHT: number = 56;
const BAR_MAX_WIDTH: number = 280;
const BAR_SIDE_MARGIN: number = 20;
const BAR_BOTTOM_MARGIN: number = 12;

@Component
export struct FloatingTabBar {
  @Prop barHeight: number = BAR_HEIGHT;
  @Prop barWidth: number = BAR_MAX_WIDTH;
  @Prop barSideMargin: number = BAR_SIDE_MARGIN;
  @Prop barBottomMargin: number = BAR_BOTTOM_MARGIN;
  @Prop materialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.GENTLE;
  @Prop lightColor: ResourceColor = $r('sys.color.icon_emphasize');
  controller: HdsTabsController = new HdsTabsController();
  @BuilderParam pages: () => void;
  onBarClick: (index: number) => void = () => {};
  onChange: (index: number) => void = () => {};

  build() {
    HdsTabs({ controller: this.controller }) {
      this.pages()
    }
    .vertical(false)
    .barPosition(BarPosition.End)
    .barOverlap(true)
    .barHeight(this.barHeight)
    .barWidth(this.barWidth)
    .scrollable(false)
    .barFloatingStyle({
      systemMaterialEffect: {
        materialType: hdsMaterial.MaterialType.IMMERSIVE,
        materialLevel: this.materialLevel
      },
      barSideMargin: this.barSideMargin,
      barBottomMargin: this.barBottomMargin,
      gradientMask: { maskColor: Color.Transparent, maskHeight: 0 },
      lightColor: this.lightColor
    })
    .onTabBarClick((index: number) => {
      this.onBarClick(index);
    })
    .onChange((index: number) => {
      this.onChange(index);
    })
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
