import { FloatingNavTabsDemo, FloatingNavHdsTabsDemo, FloatingNavCustomDemo } from 'bottom_nav_library';

@Entry
@Component
struct Bottom_navPage {
  @State schemeIndex: number = 0;

  @Builder
  schemeItem(index: number, label: Resource) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.schemeIndex === index ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.schemeIndex === index ? Color.White : $r('app.color.floating_selector_text'))
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(36)
      .borderRadius(18)
      .backgroundColor(this.schemeIndex === index ? $r('app.color.floating_selector_active') : $r('app.color.floating_selector_bg'))
      .onClick(() => {
        this.schemeIndex = index;
      })
  }

  build() {
    Column() {
      Text($r('app.string.floating_page_title'))
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.floating_title'))
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 4 })

      Text($r('app.string.floating_page_desc'))
        .fontSize(12)
        .fontColor($r('app.color.floating_desc'))
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 12 })

      Row({ space: 8 }) {
        this.schemeItem(0, $r('app.string.floating_scheme_tabs'))
        this.schemeItem(1, $r('app.string.floating_scheme_hds'))
        this.schemeItem(2, $r('app.string.floating_scheme_custom'))
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 8 })

      if (this.schemeIndex === 0) {
        Text($r('app.string.floating_note_tabs'))
          .fontSize(11)
          .fontColor($r('app.color.floating_desc'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })
      } else if (this.schemeIndex === 1) {
        Text($r('app.string.floating_note_hds'))
          .fontSize(11)
          .fontColor($r('app.color.floating_desc'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })
      } else {
        Text($r('app.string.floating_note_custom'))
          .fontSize(11)
          .fontColor($r('app.color.floating_desc'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })
      }

      Column() {
        if (this.schemeIndex === 0) {
          FloatingNavTabsDemo()
        } else if (this.schemeIndex === 1) {
          FloatingNavHdsTabsDemo()
        } else {
          FloatingNavCustomDemo()
        }
      }
      .width('100%')
      .layoutWeight(1)
      .borderRadius({ topLeft: 16, topRight: 16 })
      .clip(true)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.floating_page_bg'))
  }
}
