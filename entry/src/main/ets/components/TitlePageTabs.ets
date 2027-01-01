import { curves } from '@kit.ArkUI';

export const TAB_PAGE_ANIMATION_DURATION: number = 300;
// The nested Tabs finish about 20 ms earlier than the floating HdsTabs on device.
const TITLE_PAGE_DURATION_OFFSET: number = 20;
const TAB_PAGE_CLICK_CURVE = curves.cubicBezierCurve(0.2, 0.0, 0.1, 1.0);
const INACTIVE_TITLE_OPACITY: number = 0.58;

@Component
export struct ScrollableTitleTabs {
  labels: ResourceStr[] = [];
  /** 四按钮操作栏下缩小标题留白，保持字号和按钮热区不变。 */
  @Prop compact: boolean = false;
  @Prop @Watch('scrollToActive') activeIndex: number = 0;
  @BuilderParam actions: () => void;
  onSelect: (index: number) => void = () => {};
  private scroller: Scroller = new Scroller();

  private scrollToActive(): void {
    this.scroller.scrollToIndex(this.activeIndex, true, ScrollAlign.CENTER);
  }

  build() {
    Row() {
      List({ space: 0, scroller: this.scroller }) {
        ForEach(this.labels, (label: ResourceStr, index: number) => {
          ListItem() {
            Column() {
              Text(label)
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.activeIndex === index
                  ? $r('sys.color.font_emphasize') : $r('app.color.floating_card_text'))
                .textAlign(TextAlign.Center)
                .maxLines(1)
                .opacity(this.activeIndex === index ? 1 : INACTIVE_TITLE_OPACITY)
            }
            .height('100%')
            .constraintSize({ minWidth: this.compact ? 48 : 62 })
            .padding({ left: this.compact ? 8 : 10, right: this.compact ? 8 : 10 })
            .justifyContent(FlexAlign.Center)
            .accessibilitySelected(this.activeIndex === index)
            .onClick(() => {
              if (this.activeIndex === index) {
                this.scrollToActive();
              }
              this.onSelect(index);
            })
          }
        })
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .height('100%')
      .onAreaChange((oldArea: Area, newArea: Area) => {
        if (oldArea.width !== newArea.width) {
          this.scrollToActive();
        }
      })

      Row() {
        this.actions()
      }
      .margin({ left: 8 })
    }
    .width('100%')
    .height('100%')
    .alignItems(VerticalAlign.Center)
  }
}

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
