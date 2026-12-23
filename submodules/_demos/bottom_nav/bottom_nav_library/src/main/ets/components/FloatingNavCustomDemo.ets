import { FloatingDemoList } from './FloatingDemoList';

@Component
export struct FloatingNavCustomDemo {
  @State currentIndex: number = 0;
  private tabsController: TabsController = new TabsController();

  @Builder
  barItem(index: number, icon: Resource, title: Resource) {
    Column({ space: 2 }) {
      Image(icon)
        .width(22)
        .height(22)
        .fillColor(this.currentIndex === index ? $r('app.color.floating_selected') : $r('app.color.floating_normal'))
      Text(title)
        .fontSize(10)
        .fontColor(this.currentIndex === index ? $r('app.color.floating_selected') : $r('app.color.floating_normal'))
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.currentIndex = index;
      this.tabsController.changeIndex(index);
    })
  }

  @Builder
  floatingBar() {
    Row() {
      this.barItem(0, $r('app.media.ic_home'), $r('app.string.floating_tab_home'))
      this.barItem(1, $r('app.media.ic_search'), $r('app.string.floating_tab_discover'))
      this.barItem(2, $r('app.media.ic_mine'), $r('app.string.floating_tab_mine'))
    }
    .width('100%')
    .height(56)
    .borderRadius(28)
    .backgroundColor($r('app.color.floating_bar_bg'))
    .shadow({ radius: 16, color: '#33000000', offsetX: 0, offsetY: 4 })
    .margin({ left: 24, right: 24, bottom: 24 })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Tabs({ barPosition: BarPosition.End, controller: this.tabsController }) {
        TabContent() {
          FloatingDemoList({ sectionTitle: 'Tabs + 自定义悬浮 PageBar' })
        }
        .tabBar('')

        TabContent() {
          FloatingDemoList({ sectionTitle: 'Tabs + 自定义悬浮 PageBar' })
        }
        .tabBar('')

        TabContent() {
          FloatingDemoList({ sectionTitle: 'Tabs + 自定义悬浮 PageBar' })
        }
        .tabBar('')
      }
      .barHeight(0)
      .scrollable(false)
      .onChange((index: number) => {
        this.currentIndex = index;
      })
      .width('100%')
      .height('100%')

      this.floatingBar()
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.floating_page_bg'))
  }
}
