import { ComponentContent } from '@kit.ArkUI';
import { CONTENT_MAX_WIDTH, PAGE_SIDE_PADDING, TITLE_BAR_HEIGHT } from './BlurredTitlePage';

const REFRESH_DURATION: number = 1200;
const REFRESH_OFFSET: number = 64;
const HEADER_HEIGHT: number = 56;
const INDICATOR_SIZE: number = 24;
// The header slides behind the title bar. Reveal it once the indicator clears the title.
const HEADER_REVEAL_OFFSET: number = TITLE_BAR_HEIGHT - (HEADER_HEIGHT - INDICATOR_SIZE) / 2;

class RefreshHeaderParams {
  isVisible: boolean = false;
}

@Builder
function refreshHeader(params: RefreshHeaderParams) {
  Row({ space: 8 }) {
    LoadingProgress()
      .width(INDICATOR_SIZE)
      .height(INDICATOR_SIZE)
  }
  .width('100%')
  .height(HEADER_HEIGHT)
  .justifyContent(FlexAlign.Center)
  .translate({ y: TITLE_BAR_HEIGHT })
  .visibility(params.isVisible ? Visibility.Visible : Visibility.Hidden)
}

@Component
export struct RefreshableList {
  @Prop @Watch('startFromTab') refreshRequest: number = 0;
  @Consume navigationIndicatorHeight: number;
  @Prop bottomInset: number = 0;
  @Prop laneCount: number = 1;
  @State private isRefreshing: boolean = false;
  listItemSpacing: number = 0;
  @Prop listStartOffset: number = 0;
  // 列表末尾额外留白（如避开侧边浮动按钮遮挡末项）。
  @Prop endOffsetExtra: number = 0;
  scroller: Scroller = new Scroller();
  onRefresh: () => void = () => {};
  // 可选：异步刷新协议（接入真实网络/定位数据时优先传入）；刷新头保持到 Promise 结束，
  // 失败（reject 或 throw）时调用 onRefreshFailure 并收起。未传入时走同步 onRefresh。
  onRefreshAsync: (() => Promise<void>) | undefined = undefined;
  // 为 false 时关闭下拉刷新并忽略 refreshRequest 触发（如时光页）。
  refreshEnabled: boolean = true;
  // 可选：数据更新失败时回调（如 Toast 提示）；未传入时失败静默收起刷新头。
  onRefreshFailure: () => void = () => {};
  @BuilderParam listItems: () => void;
  private header?: ComponentContent<RefreshHeaderParams>;
  private headerParams: RefreshHeaderParams = new RefreshHeaderParams();
  private refreshTimer: number = -1;

  aboutToAppear(): void {
    this.header = new ComponentContent(this.getUIContext(), wrapBuilder(refreshHeader),
      this.headerParams);
  }

  aboutToDisappear(): void {
    if (this.refreshTimer !== -1) {
      clearTimeout(this.refreshTimer);
      this.refreshTimer = -1;
    }
    this.header?.dispose();
  }

  private startFromTab(): void {
    if (!this.refreshEnabled || this.isRefreshing || this.refreshTimer !== -1) {
      return;
    }
    this.scroller.scrollEdge(Edge.Top);
    this.isRefreshing = true;
  }

  private finishAfterAnimation(): void {
    if (this.refreshTimer !== -1) {
      return;
    }
    this.refreshTimer = setTimeout(() => {
      this.refreshTimer = -1;
      const asyncRefresh: (() => Promise<void>) | undefined = this.onRefreshAsync;
      if (asyncRefresh !== undefined) {
        try {
          asyncRefresh().then(() => {
            this.isRefreshing = false;
          }).catch(() => {
            // 异步刷新失败也要收起刷新头，并通知使用方（避免停留在加载态）。
            this.onRefreshFailure();
            this.isRefreshing = false;
          });
        } catch (err) {
          this.onRefreshFailure();
          this.isRefreshing = false;
        }
        return;
      }
      try {
        this.onRefresh();
      } catch (err) {
        // 数据更新失败也要收起刷新头，并通知使用方（避免停留在加载态）。
        this.onRefreshFailure();
      }
      this.isRefreshing = false;
    }, REFRESH_DURATION);
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Refresh({ refreshing: $$this.isRefreshing, refreshingContent: this.header }) {
        Stack() {
          List({ space: this.listItemSpacing, scroller: this.scroller }) {
            this.listItems()
          }
          .lanes(this.laneCount, this.listItemSpacing)
          .width('100%')
          .height('100%')
          .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
          .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING })
          .contentStartOffset(this.listStartOffset)
          // Keep the viewport full height during refresh and reserve space only at the end.
          .contentEndOffset(this.bottomInset + this.navigationIndicatorHeight + this.endOffsetExtra)
          .scrollBar(BarState.Off)
          // 系统弹簧边界回弹；空列表/短列表也允许上拉/下拉到边界有反馈。
          .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
        }
        .width('100%')
        .height('100%')
      }
      .width('100%')
      .refreshOffset(REFRESH_OFFSET)
      .pullToRefresh(this.refreshEnabled)
      .onOffsetChange((offset: number) => {
        const isVisible = this.refreshEnabled && offset >= HEADER_REVEAL_OFFSET;
        if (this.headerParams.isVisible !== isVisible) {
          this.headerParams.isVisible = isVisible;
          this.header?.update(this.headerParams);
        }
      })
      .onRefreshing(() => this.finishAfterAnimation())
      .height(`calc(100% + ${this.navigationIndicatorHeight}vp)`)
      // Let the list draw behind the status bar without changing the refresh viewport.
      .clip(false)
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
