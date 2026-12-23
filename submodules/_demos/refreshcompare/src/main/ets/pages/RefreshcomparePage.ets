import { SwipeRefresherV2 } from '@ohos.arkui.advanced.SwipeRefresherV2';
import { ComponentContent } from '@kit.ArkUI';

class RefreshParams {
  statusText: string = '下拉刷新';

  constructor(statusText: string) {
    this.statusText = statusText;
  }
}

@Builder
function customRefreshingContent(params: RefreshParams) {
  Row({ space: 8 }) {
    LoadingProgress()
      .width(24)
      .height(24)
    Text(params.statusText)
      .fontSize(14)
      .fontColor('#666666')
  }
  .width('100%')
  .height(56)
  .justifyContent(FlexAlign.Center)
}

@Entry
@ComponentV2
struct RefreshcomparePage {
  // ===== 方案 A：SwipeRefresherV2（API 26，系统加载提示组件）=====
  @Local swipeLoading: boolean = false;
  @Local swipeCount: number = 0;

  // ===== 方案 B：Refresh + refreshingContent（API 12+，自定义下拉刷新头，推荐）=====
  @Local isRefreshing: boolean = false;
  @Local refreshCount: number = 0;
  @Local items: number[] = [1, 2, 3, 4, 5, 6];
  private params: RefreshParams = new RefreshParams('下拉刷新');
  private contentNode?: ComponentContent<Object>;

  aboutToAppear(): void {
    this.contentNode = new ComponentContent(this.getUIContext(), wrapBuilder(customRefreshingContent), this.params);
  }

  private startSwipeLoad(): void {
    if (this.swipeLoading) {
      return;
    }
    this.swipeLoading = true;
    setTimeout(() => {
      this.swipeLoading = false;
      this.swipeCount += 1;
    }, 1200);
  }

  private mapState(state: RefreshStatus): string {
    if (state === RefreshStatus.Drag) {
      return '下拉中…';
    } else if (state === RefreshStatus.OverDrag) {
      return '松开立即刷新';
    } else if (state === RefreshStatus.Refresh) {
      return '正在刷新…';
    } else if (state === RefreshStatus.Done) {
      return '刷新完成';
    }
    return '下拉刷新';
  }

  @Builder
  sectionTitle(text: string) {
    Text(text)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .width('100%')
      .margin({ top: 8 })
  }

  build() {
    Column({ space: 10 }) {
      Text('下拉刷新方案对比')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .width('100%')

      // ===== 方案 A：SwipeRefresherV2 =====
      this.sectionTitle('方案 A：SwipeRefresherV2（系统加载提示）')
      SwipeRefresherV2({ content: '正在加载…', isLoading: this.swipeLoading })
      Row({ space: 12 }) {
        Button('开始加载').onClick(() => this.startSwipeLoad())
        Button('停止').onClick(() => {
          this.swipeLoading = false;
        })
      }
      .width('100%')
      Text('已触发加载：' + this.swipeCount + ' 次')
        .fontSize(13)
        .fontColor('#666666')
        .width('100%')

      Divider().margin({ top: 6, bottom: 6 })

      // ===== 方案 B：Refresh + refreshingContent =====
      this.sectionTitle('方案 B：Refresh + refreshingContent（自定义下拉刷新头）')
      Refresh({ refreshing: !!this.isRefreshing, refreshingContent: this.contentNode }) {
        List({ space: 8 }) {
          ForEach(this.items, (item: number) => {
            ListItem() {
              Text('内容行 ' + item)
                .fontSize(15)
                .width('100%')
                .padding(12)
                .backgroundColor('#F1F3F5')
                .borderRadius(10)
            }
          }, (item: number) => item.toString())
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
      }
      .refreshOffset(64)
      .pullToRefresh(true)
      .layoutWeight(1)
      .onStateChange((state: RefreshStatus) => {
        this.params.statusText = this.mapState(state);
        this.contentNode?.update(this.params);
      })
      .onRefreshing(() => {
        setTimeout(() => {
          this.isRefreshing = false;
          this.refreshCount += 1;
          this.items.push(this.items.length + 1);
          this.params.statusText = '下拉刷新';
          this.contentNode?.update(this.params);
        }, 1200);
      })
      Text('已完成刷新：' + this.refreshCount + ' 次（下拉上方列表触发）')
        .fontSize(13)
        .fontColor('#666666')
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
  }
}
