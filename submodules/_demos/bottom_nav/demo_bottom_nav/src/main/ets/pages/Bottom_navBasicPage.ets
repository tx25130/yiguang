import { TabsCustomBarDemo, TabsSystemBarDemo, NavigationToolbarDemo } from 'bottom_nav_library';

@Entry
@Component
struct Bottom_navBasicPage {
  build() {
    Column() {
      Text($r('app.string.nav_demo_page_title'))
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.nav_demo_label'))
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 4 })

      Text($r('app.string.nav_demo_page_desc'))
        .fontSize(12)
        .fontColor($r('app.color.nav_demo_desc'))
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 12 })

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 8 }) {
            Text($r('app.string.nav_demo_custom_label'))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.nav_demo_label'))
              .width('100%')
            Column() {
              TabsCustomBarDemo()
            }
            .width('100%')
            .height(400)
            .borderRadius(12)
            .clip(true)
          }
          .width('100%')

          Column({ space: 8 }) {
            Text($r('app.string.nav_demo_system_label'))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.nav_demo_label'))
              .width('100%')
            Column() {
              TabsSystemBarDemo()
            }
            .width('100%')
            .height(400)
            .borderRadius(12)
            .clip(true)
          }
          .width('100%')

          Column({ space: 8 }) {
            Text($r('app.string.nav_demo_navigation_label'))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.nav_demo_label'))
              .width('100%')
            Column() {
              NavigationToolbarDemo()
            }
            .width('100%')
            .height(400)
            .borderRadius(12)
            .clip(true)
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.nav_demo_page_bg'))
  }
}
