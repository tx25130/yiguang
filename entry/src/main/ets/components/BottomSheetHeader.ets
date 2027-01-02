export const BOTTOM_SHEET_SIDE_PADDING: number = 16;
export const BOTTOM_SHEET_HEADER_GAP: number = 12;

/** 留白加在滚动内容末尾，让滚动视口延伸到底边。 */
export function bottomSheetContentEndOffset(navigationIndicatorHeight: number): number {
  return Math.max(24, navigationIndicatorHeight + 8);
}

/** 固定在面板顶部的标题和说明。 */
@Component
export struct BottomSheetHeader {
  @Prop heading: ResourceStr = '';
  @Prop detail: ResourceStr = '';

  build() {
    Column({ space: 6 }) {
      Text(this.heading)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.floating_card_text'))
        .width('100%')
      if (this.detail !== '') {
        Text(this.detail)
          .fontSize(13)
          .lineHeight(19)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
      }
    }
    .width('100%')
    .padding({ top: 12 })
    .alignItems(HorizontalAlign.Start)
  }
}

/** 滚动层铺满面板，首项留位由固定区域的实际高度决定。 */
@Component
export struct BottomSheetScrollLayout {
  @BuilderParam sheetHeader: () => void;
  @BuilderParam sheetContent: () => void;
  onContentInsetChange: (inset: number) => void = (): void => {};
  @State private headerExtent: number = 0;
  @State private viewportExtent: number = 0;

  private headerBlur(): LinearGradientBlurOptions {
    const end: number = Math.max(0.01, Math.min(1, this.headerExtent / this.viewportExtent));
    return { fractionStops: [[1, 0], [1, end * 0.55], [0, end]], direction: GradientDirection.Bottom };
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.headerExtent > 0 && this.viewportExtent > 0) {
        Stack({ alignContent: Alignment.TopStart }) {
          this.sheetContent()
        }
        .width('100%')
        .height('100%')
        .linearGradientBlur(24, this.headerBlur())
      }
      Column({ space: BOTTOM_SHEET_HEADER_GAP }) {
        this.sheetHeader()
      }
      .width('100%')
      .padding({ left: BOTTOM_SHEET_SIDE_PADDING, right: BOTTOM_SHEET_SIDE_PADDING, bottom: BOTTOM_SHEET_HEADER_GAP })
      .hitTestBehavior(HitTestMode.Transparent)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        const extent: number = Number(newArea.height);
        if (extent > 0 && extent !== this.headerExtent) {
          this.onContentInsetChange(extent);
          this.headerExtent = extent;
        }
      })
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.viewportExtent = Number(newArea.height);
    })
  }
}
