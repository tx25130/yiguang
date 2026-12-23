import { LengthMetrics } from '@kit.ArkUI';
import { HdsNavigation, HdsNavigationTitleMode, ScrollEffectType } from '@kit.UIDesignKit';

// 与主工程 BlurredTitlePage 同款配方（复制裁剪，非 import）：
// GRADIENT_BLUR 0–20vp、blurRadius 20、标题栏高 56。
const TITLE_BAR_HEIGHT: number = 56;
const TITLE_BAR_BLUR_RADIUS: number = 20;
const BLUR_EFFECTIVE_END_OFFSET: number = 20;
const PAGE_SIDE_PADDING: number = 20;
const LIST_ITEM_HEIGHT: number = 72;
const LIST_ITEM_GAP: number = 12;
const LIST_TOP_OFFSET: number = TITLE_BAR_HEIGHT + LIST_ITEM_GAP;

@Entry
@Component
struct Tabbar_layerPage {
  @State private variant: number = 0;
  private overlayTabsController: TabsController = new TabsController();
  private nativeTabsController: TabsController = new TabsController();
  private overlayScroller: Scroller = new Scroller();
  private nativeScroller: Scroller = new Scroller();

  @Builder
  variantSwitcher() {
    Row({ space: 8 }) {
      Text($r('app.string.tabbar_layer_variant_a'))
        .fontSize(14)
        .fontWeight(this.variant === 0 ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.variant === 0 ? $r('sys.color.font_emphasize') : $r('app.color.demo_desc'))
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .backgroundColor(this.variant === 0 ? $r('app.color.demo_switch_bg_active') : Color.Transparent)
        .borderRadius(14)
        .onClick(() => {
          this.variant = 0;
        })
      Text($r('app.string.tabbar_layer_variant_b'))
        .fontSize(14)
        .fontWeight(this.variant === 1 ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.variant === 1 ? $r('sys.color.font_emphasize') : $r('app.color.demo_desc'))
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .backgroundColor(this.variant === 1 ? $r('app.color.demo_switch_bg_active') : Color.Transparent)
        .borderRadius(14)
        .onClick(() => {
          this.variant = 1;
        })
    }
    .width('100%')
    .height(TITLE_BAR_HEIGHT)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  tabLabel(label: Resource) {
    Text(label)
      .fontSize(16)
      .fontWeight(FontWeight.Medium)
  }

  @Builder
  pageList(scroller: Scroller) {
    List({ space: LIST_ITEM_GAP, scroller: scroller }) {
      ForEach([0, 1, 2, 3, 4, 5, 6, 7], (row: number) => {
        ListItem() {
          Text($r('app.string.tabbar_layer_list_row', row + 1))
            .fontSize(15)
            .fontColor($r('app.color.demo_label'))
            .width('100%')
            .height(LIST_ITEM_HEIGHT)
            .padding({ left: 16, right: 16 })
            .backgroundColor($r('app.color.demo_list_item_bg'))
            .borderRadius(12)
        }
      }, (row: number) => row.toString())
    }
    .width('100%')
    .height('100%')
    .contentStartOffset(LIST_TOP_OFFSET)
    .contentEndOffset(24)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  // 变体 A：复刻主工程 BlurredTitlePage——页签行（这里是方案切换器）是 Stack 顶层覆盖物，
  // 画在 HdsNavigation 的模糊标题栏之上；正文 Tabs 的原生 tabBar 高度为 0。
  @Builder
  variantOverlay() {
    Stack({ alignContent: Alignment.Top }) {
      HdsNavigation() {
        Tabs({ controller: this.overlayTabsController }) {
          TabContent() {
            this.pageList(this.overlayScroller)
          }
          .tabBar(this.tabLabel($r('app.string.tabbar_layer_tab_time')))
          TabContent() {
            this.pageList(this.overlayScroller)
          }
          .tabBar(this.tabLabel($r('app.string.tabbar_layer_tab_place')))
          TabContent() {
            this.pageList(this.overlayScroller)
          }
          .tabBar(this.tabLabel($r('app.string.tabbar_layer_tab_theme')))
        }
        .vertical(false)
        .barHeight(0)
        .scrollable(true)
        .width('100%')
        .height('100%')
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      }
      .bindToScrollable([this.overlayScroller])
      .titleMode(HdsNavigationTitleMode.MINI)
      .mode(NavigationMode.Stack)
      .hideBackButton(true)
      .titleBar({
        style: {
          scrollEffectOpts: {
            enableScrollEffect: true,
            scrollEffectType: ScrollEffectType.GRADIENT_BLUR,
            blurEffectiveStartOffset: LengthMetrics.vp(0),
            blurEffectiveEndOffset: LengthMetrics.vp(BLUR_EFFECTIVE_END_OFFSET)
          },
          originalStyle: {
            backgroundStyle: {
              backgroundColor: $r('app.color.demo_titlebar_bg'),
              blurRadius: TITLE_BAR_BLUR_RADIUS,
              maskExtraHeight: 0
            }
          },
          scrollEffectStyle: {
            backgroundStyle: {
              backgroundColor: $r('app.color.demo_titlebar_bg'),
              blurRadius: TITLE_BAR_BLUR_RADIUS,
              maskExtraHeight: 0
            }
          }
        }
      })
      .width('100%')
      .height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      Row() {
        this.variantSwitcher()
      }
      .width('100%')
      .height(TITLE_BAR_HEIGHT)
      .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING })
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  // 变体 B：同款模糊标题栏覆盖层，但正文页签交给 Tabs 原生顶部 tabBar（barPosition.Start）。
  // 用纯 ArkUI Navigation（非 HdsNavigation）：HdsNavigationTitleMode 无「隐藏」档
  //（SDK 枚举仅 FREE/FULL/MINI/MODAL），系统标题栏会参与遮挡，污染单一变量。
  @Builder
  variantNativeTabBar() {
    Stack({ alignContent: Alignment.Top }) {
      Navigation() {
        Tabs({ controller: this.nativeTabsController }) {
          TabContent() {
            this.pageList(this.nativeScroller)
          }
          .tabBar(this.tabLabel($r('app.string.tabbar_layer_tab_time')))
          TabContent() {
            this.pageList(this.nativeScroller)
          }
          .tabBar(this.tabLabel($r('app.string.tabbar_layer_tab_place')))
          TabContent() {
            this.pageList(this.nativeScroller)
          }
          .tabBar(this.tabLabel($r('app.string.tabbar_layer_tab_theme')))
        }
        .vertical(false)
        .barPosition(BarPosition.Start)
        .scrollable(true)
        .width('100%')
        .height('100%')
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      }
      .hideTitleBar(true)
      .mode(NavigationMode.Stack)
      .width('100%')
      .height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      // 与变体 A 同参数的半透明模糊覆盖层（纯 ArkUI 配方，仅 56vp 高），
      // 用于观察原生 tabBar 是否被它盖住、是否还能点击。
      Row() {
        this.variantSwitcher()
      }
      .width('100%')
      .height(TITLE_BAR_HEIGHT)
      .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING })
      .backgroundColor($r('app.color.demo_titlebar_bg'))
      .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  build() {
    Column() {
      if (this.variant === 0) {
        this.variantOverlay()
      } else {
        this.variantNativeTabBar()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.demo_page_bg'))
  }
}