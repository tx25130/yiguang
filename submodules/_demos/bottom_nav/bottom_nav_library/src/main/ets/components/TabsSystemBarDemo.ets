@Component
export struct TabsSystemBarDemo {
  @State currentIndex: number = 0;
  private tabsController: TabsController = new TabsController();

  @Builder
  pageContent(content: Resource) {
    Column() {
      Text(content)
        .fontSize(16)
        .fontColor($r('app.color.nav_page_text'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.nav_page_bg'))
  }

  build() {
    Column() {
      Tabs({ barPosition: BarPosition.End, controller: this.tabsController }) {
        TabContent() {
          this.pageContent($r('app.string.nav_demo_home_content'))
        }
        .tabBar(new BottomTabBarStyle($r('app.media.ic_home'), $r('app.string.nav_demo_home')))

        TabContent() {
          this.pageContent($r('app.string.nav_demo_discover_content'))
        }
        .tabBar(new BottomTabBarStyle($r('app.media.ic_search'), $r('app.string.nav_demo_discover')))

        TabContent() {
          this.pageContent($r('app.string.nav_demo_mine_content'))
        }
        .tabBar(new BottomTabBarStyle($r('app.media.ic_mine'), $r('app.string.nav_demo_mine')))
      }
      .barMode(BarMode.Fixed)
      .barHeight(56)
      .onChange((index: number) => {
        this.currentIndex = index;
      })
    }
    .width('100%')
    .height('100%')
  }
}
