import { TopNavDemoList } from './TopNavDemoList';

@Component
export struct TopTabsDemo {
  @State currentIndex: number = 0;

  build() {
    Tabs({ barPosition: BarPosition.Start }) {
      TabContent() {
        TopNavDemoList({ sectionTitle: $r('app.string.top_nav_tab_follow_hint') })
      }
      .tabBar($r('app.string.top_nav_tab_follow'))

      TabContent() {
        TopNavDemoList({ sectionTitle: $r('app.string.top_nav_tab_video_hint') })
      }
      .tabBar($r('app.string.top_nav_tab_video'))

      TabContent() {
        TopNavDemoList({ sectionTitle: $r('app.string.top_nav_tab_digital_hint') })
      }
      .tabBar($r('app.string.top_nav_tab_digital'))
    }
    .vertical(false)
    .scrollable(true)
    .barMode(BarMode.Fixed)
    .onChange((index: number) => {
      this.currentIndex = index;
    })
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.top_nav_page_bg'))
  }
}
