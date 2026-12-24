import { curves } from '@kit.ArkUI';

export const TAB_PAGE_ANIMATION_DURATION: number = 300;
// The nested Tabs finish about 20 ms earlier than the floating HdsTabs on device.
const TITLE_PAGE_DURATION_OFFSET: number = 20;
const TAB_PAGE_CLICK_CURVE = curves.cubicBezierCurve(0.2, 0.0, 0.1, 1.0);

@Component
export struct TitlePageTabs {
  controller: TabsController = new TabsController();
  /** 当前页签索引：@Prop 随父组件状态同步；普通成员在子组件因其它 prop 重建时会保留旧初始值导致跳页。 */
  @Prop initialIndex: number = 0;
  /** 正文横滑开关：首页多选态置 false 禁用页间横滑（点页签切换不受影响）。 */
  @Prop scrollEnabled: boolean = true;
  @BuilderParam pages: () => void;
  onPageChange: (index: number) => void = () => {};

  build() {
    Tabs({ controller: this.controller, index: this.initialIndex }) {
      this.pages()
    }
    .vertical(false)
    .barPosition(BarPosition.End)
    .barOverlap(true)
    // The page header renders the tab labels above the content.
    .barHeight(0)
    .scrollable(this.scrollEnabled)
    .animationDuration(TAB_PAGE_ANIMATION_DURATION + TITLE_PAGE_DURATION_OFFSET)
    .animationCurve(TAB_PAGE_CLICK_CURVE)
    .onChange(this.onPageChange)
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
