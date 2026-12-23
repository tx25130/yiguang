import { HdsNavigation, HdsNavigationTitleMode, ScrollEffectType } from '@kit.UIDesignKit';

@Component
export struct HdsNavigationBlurDemo {
  private scroller: Scroller = new Scroller();
  private rows: number[] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20];

  build() {
    HdsNavigation() {
      List({ space: 12, scroller: this.scroller }) {
        ForEach(this.rows, (row: number) => {
          ListItem() {
            Row() {
              Text($r('app.string.top_nav_card_content', row))
                .fontSize(15)
                .fontColor($r('app.color.top_nav_card_text'))
            }
            .width('100%')
            .height(88)
            .padding({ left: 16 })
            .borderRadius(16)
            .backgroundColor($r('app.color.top_nav_card_bg'))
          }
        }, (row: number) => row.toString())
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 24 })
      .clip(false)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    }
    .titleBar({
      enableComponentSafeArea: true,
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.COMMON_BLUR
        }
      },
      content: {
        title: {
          mainTitle: $r('app.string.top_nav_hds_title')
        }
      }
    })
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
    .bindToScrollable([this.scroller])
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.top_nav_page_bg'))
  }
}
