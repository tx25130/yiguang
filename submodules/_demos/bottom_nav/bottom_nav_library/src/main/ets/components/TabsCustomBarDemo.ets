@Component
export struct TabsCustomBarDemo {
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

  @Builder
  customTabBar(index: number, icon: Resource, title: Resource) {
    Column({ space: 4 }) {
      Image(icon)
        .width(24)
        .height(24)
        .fillColor(this.currentIndex === index ? $r('app.color.nav_selected') : $r('app.color.nav_normal'))
      Text(title)
        .fontSize(10)
        .fontColor(this.currentIndex === index ? $r('app.color.nav_selected') : $r('app.color.nav_normal'))
    }
    .width('100%')
    .height(52)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.currentIndex = index;
      this.tabsController.changeIndex(index);
    })
  }

  build() {
    Column() {
      Tabs({ barPosition: BarPosition.End, controller: this.tabsController }) {
        TabContent() {
          this.pageContent($r('app.string.nav_demo_home_content'))
        }
        .tabBar(this.customTabBar(0, $r('app.media.ic_home'), $r('app.string.nav_demo_home')))

        TabContent() {
          this.pageContent($r('app.string.nav_demo_discover_content'))
        }
        .tabBar(this.customTabBar(1, $r('app.media.ic_search'), $r('app.string.nav_demo_discover')))

        TabContent() {
          this.pageContent($r('app.string.nav_demo_mine_content'))
        }
        .tabBar(this.customTabBar(2, $r('app.media.ic_mine'), $r('app.string.nav_demo_mine')))
      }
      .barMode(BarMode.Fixed)
      .barHeight(52)
      .backgroundColor($r('app.color.nav_bar_bg'))
      .onChange((index: number) => {
        this.currentIndex = index;
      })
    }
    .width('100%')
    .height('100%')
  }
}
