import { NavigationTitleDemo, TopTabsDemo, HdsNavigationBlurDemo } from 'top_nav_library';

@Entry
@Component
struct Top_navPage {
  @State schemeIndex: number = 0;

  @Builder
  schemeItem(index: number, label: Resource) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.schemeIndex === index ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.schemeIndex === index ? Color.White : $r('app.color.top_nav_selector_text'))
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(36)
      .borderRadius(18)
      .backgroundColor(this.schemeIndex === index ? $r('app.color.top_nav_selector_active') : $r('app.color.top_nav_selector_bg'))
      .onClick(() => {
        this.schemeIndex = index;
      })
  }

  build() {
    Column() {
      Text($r('app.string.top_nav_page_title'))
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.top_nav_title'))
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 4 })

      Text($r('app.string.top_nav_page_desc'))
        .fontSize(12)
        .fontColor($r('app.color.top_nav_desc'))
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 12 })

      Row({ space: 8 }) {
        this.schemeItem(0, $r('app.string.top_nav_scheme_navigation'))
        this.schemeItem(1, $r('app.string.top_nav_scheme_tabs'))
        this.schemeItem(2, $r('app.string.top_nav_scheme_hds'))
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 8 })

      if (this.schemeIndex === 0) {
        Text($r('app.string.top_nav_note_navigation'))
          .fontSize(11)
          .fontColor($r('app.color.top_nav_desc'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })
      } else if (this.schemeIndex === 1) {
        Text($r('app.string.top_nav_note_tabs'))
          .fontSize(11)
          .fontColor($r('app.color.top_nav_desc'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })
      } else {
        Text($r('app.string.top_nav_note_hds'))
          .fontSize(11)
          .fontColor($r('app.color.top_nav_desc'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })
      }

      Column() {
        if (this.schemeIndex === 0) {
          NavigationTitleDemo()
        } else if (this.schemeIndex === 1) {
          TopTabsDemo()
        } else {
          HdsNavigationBlurDemo()
        }
      }
      .width('100%')
      .layoutWeight(1)
      .borderRadius({ topLeft: 16, topRight: 16 })
      .clip(true)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.top_nav_page_bg'))
  }
}
