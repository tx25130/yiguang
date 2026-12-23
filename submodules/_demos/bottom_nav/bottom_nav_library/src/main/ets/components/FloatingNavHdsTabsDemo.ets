import { FloatingDemoList } from './FloatingDemoList';
import {
  HdsBarWidthRangeOptions,
  HdsTabs,
  HdsTabsController,
  HdsTabsFloatingStyle,
  HdsTabsMiniBar
} from '@kit.UIDesignKit';

@Component
export struct FloatingNavHdsTabsDemo {
  @State currentIndex: number = 0;
  private hdsController: HdsTabsController = new HdsTabsController();
  private barWidthStyle: HdsBarWidthRangeOptions = {
    smallWidth: 240,
    mediumWidth: 280,
    largeWidth: 320
  };
  private miniBarStyle: HdsTabsMiniBar = {
    miniBarBuilder: (): void => {
      this.buildMiniBar();
    },
    enableMiniBarBackground: false
  };
  private floatingStyle: HdsTabsFloatingStyle = {};

  aboutToAppear(): void {
    this.floatingStyle = {
      barWidth: this.barWidthStyle,
      barBottomMargin: 24,
      miniBar: this.miniBarStyle
    };
  }

  @Builder
  buildMiniBar() {
    Row({ space: 8 }) {
      Image($r('app.media.ic_search'))
        .width(20)
        .height(20)
        .fillColor($r('app.color.floating_normal'))
      Text($r('app.string.floating_mini_hint'))
        .fontSize(12)
        .fontColor($r('app.color.floating_normal'))
    }
    .width('100%')
    .height('100%')
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }

  build() {
    HdsTabs({ controller: this.hdsController }) {
      TabContent() {
        FloatingDemoList({ sectionTitle: 'HdsTabs 悬浮样式 + 迷你栏' })
      }
      .tabBar(new BottomTabBarStyle($r('app.media.ic_home'), $r('app.string.floating_tab_home')))

      TabContent() {
        FloatingDemoList({ sectionTitle: 'HdsTabs 悬浮样式 + 迷你栏' })
      }
      .tabBar(new BottomTabBarStyle($r('app.media.ic_search'), $r('app.string.floating_tab_discover')))

      TabContent() {
        FloatingDemoList({ sectionTitle: 'HdsTabs 悬浮样式 + 迷你栏' })
      }
      .tabBar(new BottomTabBarStyle($r('app.media.ic_mine'), $r('app.string.floating_tab_mine')))
    }
    .vertical(false)
    .barPosition(BarPosition.End)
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
