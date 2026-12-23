import { TopNavDemoList } from './TopNavDemoList';

@Component
struct NavigationDetailContent {
  build() {
    NavDestination() {
      Column({ space: 12 }) {
        Text($r('app.string.top_nav_detail_content'))
          .fontSize(15)
          .fontColor($r('app.color.top_nav_page_text'))
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title($r('app.string.top_nav_detail_title'))
    .backgroundColor($r('app.color.top_nav_page_bg'))
  }
}

@Component
export struct NavigationTitleDemo {
  navPathStack: NavPathStack = new NavPathStack();

  @Builder
  pageMap(name: string) {
    if (name === 'detailPage') {
      NavigationDetailContent()
    }
  }

  build() {
    Navigation(this.navPathStack) {
      Column() {
        Button($r('app.string.top_nav_push_button'))
          .type(ButtonType.Capsule)
          .width('80%')
          .height(40)
          .margin({ top: 16 })
          .onClick(() => {
            this.navPathStack.pushPathByName('detailPage', '');
          })

        TopNavDemoList({ sectionTitle: $r('app.string.top_nav_nav_home_hint') })
          .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
    }
    .title($r('app.string.top_nav_nav_title'))
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Auto)
    .navDestination(this.pageMap)
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.top_nav_page_bg'))
  }
}
