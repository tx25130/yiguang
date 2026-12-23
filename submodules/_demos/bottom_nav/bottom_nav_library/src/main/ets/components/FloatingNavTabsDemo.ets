import { FloatingDemoList } from './FloatingDemoList';

@Component
export struct FloatingNavTabsDemo {
  @State currentIndex: number = 0;
  private tabsController: TabsController = new TabsController();
  private barWidthStyle: FloatingTabBarWidth = {
    smallBarWidth: 240,
    mediumBarWidth: 280,
    largeBarWidth: 320
  };
  private floatingStyle: FloatingTabBarStyle = {};

  aboutToAppear(): void {
    this.floatingStyle = {
      barWidth: this.barWidthStyle,
      barSideMargin: 16,
      barBottomMargin: 24,
      maskColor: Color.Transparent,
      maskHeight: 1
    };
  }

  build() {
    Tabs({ barPosition: BarPosition.End, controller: this.tabsController }) {
      TabContent() {
        FloatingDemoList({ sectionTitle: 'Tabs 悬浮样式' })
      }
      .tabBar(new BottomTabBarStyle($r('app.media.ic_home'), $r('app.string.floating_tab_home')))

      TabContent() {
        FloatingDemoList({ sectionTitle: 'Tabs 悬浮样式' })
      }
      .tabBar(new BottomTabBarStyle($r('app.media.ic_search'), $r('app.string.floating_tab_discover')))

      TabContent() {
        FloatingDemoList({ sectionTitle: 'Tabs 悬浮样式' })
      }
      .tabBar(new BottomTabBarStyle($r('app.media.ic_mine'), $r('app.string.floating_tab_mine')))
    }
    .barMode(BarMode.Fixed)
    .vertical(false)
    .barOverlap(true)
    .barFloatingStyle(this.floatingStyle)
    .onChange((index: number) => {
      this.currentIndex = index;
    })
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.floating_page_bg'))
  }
}
