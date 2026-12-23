import { LengthMetrics, window } from '@kit.ArkUI';
import { HdsNavigation, HdsNavigationTitleMode, ScrollEffectType } from '@kit.UIDesignKit';

export const TITLE_BAR_HEIGHT: number = 56;
export const TITLE_LIST_START_OFFSET: number = TITLE_BAR_HEIGHT + 12;
export const CONTENT_MAX_WIDTH: number = 680;
export const PAGE_SIDE_PADDING: number = 20;
const TITLE_BAR_BLUR_RADIUS: number = 20;

@Component
export struct BlurredTitlePage {
  @Prop title: ResourceStr = '';
  @Prop titleBarHeight: number = TITLE_BAR_HEIGHT;
  @Prop statusBarContentColor: string = '';
  // 全屏覆盖层（bindContentCover）内页面自顶绘制时，标题行需额外让出状态栏高度。
  @Prop titleTopInset: number = 0;
  scrollers: Scroller[] = [];
  @BuilderParam titleContent: () => void = this.pageTitle;
  @BuilderParam pageContent: () => void;

  @Builder
  pageTitle() {
    Text(this.title)
      .fontSize(28)
      .fontWeight(FontWeight.Bold)
      .fontColor($r('app.color.floating_card_text'))
      .margin({ top: 8 })
  }

  private getStatusBarStyle(): window.SystemBarStyle | undefined {
    return this.statusBarContentColor ? { statusBarContentColor: this.statusBarContentColor } : undefined;
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      HdsNavigation() {
        this.pageContent()
      }
      .bindToScrollable(this.scrollers)
      .systemBarStyle(this.getStatusBarStyle(), this.getStatusBarStyle())
      .titleMode(HdsNavigationTitleMode.MINI)
      .mode(NavigationMode.Stack)
      .hideBackButton(true)
      .titleBar({
        style: {
          scrollEffectOpts: {
            enableScrollEffect: true,
            scrollEffectType: ScrollEffectType.GRADIENT_BLUR,
            blurEffectiveStartOffset: LengthMetrics.vp(0),
            blurEffectiveEndOffset: LengthMetrics.vp(20)
          },
          originalStyle: {
            backgroundStyle: {
              backgroundColor: $r('app.color.home_titlebar_bg'),
              blurRadius: TITLE_BAR_BLUR_RADIUS,
              maskExtraHeight: 0
            }
          },
          scrollEffectStyle: {
            backgroundStyle: {
              backgroundColor: $r('app.color.home_titlebar_bg'),
              blurRadius: TITLE_BAR_BLUR_RADIUS,
              maskExtraHeight: 0
            }
          }
        }
      })
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.floating_page_bg'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      Row() {
        this.titleContent()
      }
      .width('100%')
      .height(this.titleBarHeight + this.titleTopInset)
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING, top: this.titleTopInset })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.floating_page_bg'))
  }
}
