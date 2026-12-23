@Component
export struct TopNavDemoList {
  sectionTitle: ResourceStr = '';
  private rows: number[] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12];

  build() {
    List({ space: 12 }) {
      ListItem() {
        Text(this.sectionTitle)
          .fontSize(13)
          .fontColor($r('app.color.top_nav_hint'))
          .width('100%')
      }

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
    .scrollBar(BarState.Off)
  }
}
