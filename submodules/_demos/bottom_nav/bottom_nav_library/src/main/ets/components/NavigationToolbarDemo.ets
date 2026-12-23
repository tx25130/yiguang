@Component
export struct NavigationToolbarDemo {
  @State currentIndex: number = 0;
  private pathStack: NavPathStack = new NavPathStack();

  @Builder
  pageContent() {
    Column() {
      if (this.currentIndex === 0) {
        Text($r('app.string.nav_demo_home_content'))
          .fontSize(16)
          .fontColor($r('app.color.nav_page_text'))
      } else if (this.currentIndex === 1) {
        Text($r('app.string.nav_demo_discover_content'))
          .fontSize(16)
          .fontColor($r('app.color.nav_page_text'))
      } else {
        Text($r('app.string.nav_demo_mine_content'))
          .fontSize(16)
          .fontColor($r('app.color.nav_page_text'))
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.nav_page_bg'))
  }

  build() {
    Column() {
      Navigation(this.pathStack) {
        this.pageContent()
      }
      .title($r('app.string.nav_demo_navigation_title'))
      .titleMode(NavigationTitleMode.Mini)
      .hideBackButton(true)
      .mode(NavigationMode.Stack)
      .hideToolBar(false)
      .toolbarConfiguration([
        {
          value: $r('app.string.nav_demo_home'),
          icon: $r('app.media.ic_home'),
          action: () => {
            this.currentIndex = 0;
          }
        },
        {
          value: $r('app.string.nav_demo_discover'),
          icon: $r('app.media.ic_search'),
          action: () => {
            this.currentIndex = 1;
          }
        },
        {
          value: $r('app.string.nav_demo_mine'),
          icon: $r('app.media.ic_mine'),
          action: () => {
            this.currentIndex = 2;
          }
        }
      ])
    }
    .width('100%')
    .height('100%')
  }
}
