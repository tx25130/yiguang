// 候选 demo 入口页。在这里实现 1–3 个变体（可用 @State 切换），供用户挑选。
@Entry
@Component
struct <Slug>Page {
  build() {
    Column({ space: 12 }) {
      Text($r('app.string.demo_page_title'))
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.demo_label'))
        .width('100%')

      Text('TODO: 在此实现候选方案（可提供多个变体切换）')
        .fontSize(14)
        .fontColor($r('app.color.demo_desc'))
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(16)
    .backgroundColor($r('app.color.demo_page_bg'))
  }
}
