import { hdsMaterial, HdsTabs, HdsTabsController } from '@kit.UIDesignKit';
import { window } from '@kit.ArkUI';
import { levelFromKey, DEFAULT_LEVEL } from '../common/BottomBarMaterial';
import { KEY_PREVIEW_SESSION, PREVIEW_SESSION_RESTORE_DELAY_MS } from '../common/PreviewSession';
import {
  DEFAULT_SHOW_DISCOVER_TAB, KEY_SHOW_DISCOVER_TAB
} from '../common/ShowDiscoverTab';
import {
  PAGE_FADE_CURVE, PAGE_FADE_DURATION, TAB_FADE_CURVE
} from '../common/PageTransitions';
import { HomePage } from './HomePage';
import { DiscoverPage } from './DiscoverPage';
import { MinePage } from './MinePage';
import { MineTabPage } from './MineTabPage';

const TAB_BAR_HEIGHT: number = 56;
const TAB_BAR_MAX_WIDTH: number = 280;
const TAB_BAR_SIDE_MARGIN: number = 20;
const TAB_BAR_BOTTOM_MARGIN: number = 12;
const CONTENT_BOTTOM_GAP: number = 16;
const TAB_ICON_SIZE: number = 24;
const TAB_TEXT_SIZE: number = 11;
const TAB_TEXT_LINE_HEIGHT: number = 15;
const TAB_TEXT_MARGIN_TOP: number = 4;
const TAB_DOUBLE_TAP_INTERVAL: number = 450;
// 底栏切页淡出保留的最低内容透明度：避免淡到 0 出现整块空白帧。
const TAB_FADE_MIN_OPACITY: number = 0.18;
// 图片预览会话标记的 AppStorage 键：PhotoPreview 打开时置 true（递增会话号），关闭时复位 false。
// Index 监听：打开期间忽略 avoid area 事件值，会话结束后延迟重读（恢复是异步的，事件值不可靠）。
// 键与延迟常量已抽到 common/PreviewSession.ets（避免 components/PhotoPreview 反向依赖 pages/Index）。
const SMALL_SCREEN_EXTRA_MARGIN: number = 16;
const BREAKPOINT_WIDTH_SMALL: number = 320;
const BREAKPOINT_WIDTH_MEDIUM: number = 600;
const SCREEN_RATIO_THRESHOLD_LOW: number = 0.8;
const SCREEN_RATIO_THRESHOLD: number = 1.2;
const DEFAULT_RATIO: number = 1.5;

class TabItem {
  icon: Resource;
  title: Resource;

  constructor(icon: Resource, title: Resource) {
    this.icon = icon;
    this.title = title;
  }
}

@Entry
@Component
struct Index {
  @StorageLink('bottomBarMaterialLevel') bottomBarMaterialLevel: string = DEFAULT_LEVEL;
  @StorageLink(KEY_SHOW_DISCOVER_TAB) @Watch('onShowDiscoverChange') showDiscoverTab: boolean =
    DEFAULT_SHOW_DISCOVER_TAB;
  @State currentIndex: number = 0;
  @State barBottomMargin: number = TAB_BAR_BOTTOM_MARGIN;
  // 从设置等二级页面返回首页时递增，供 MinePage 重新检查是否有待播放的新信掉落动画。
  @State private routeResumeTick: number = 0;
  // 导航指示区高度（组件树 provider：MinePage/RefreshableList @Consume 消费）。
  @Provide navigationIndicatorHeight: number = 0;
  // 图片预览会话标记（AppStorage）：PhotoPreview 打开时递增置位，关闭复位 0。
  // @Watch 处理会话开始/结束：打开期间避免 avoid area 事件污染高度，结束后延迟重读最终值。
  @StorageLink(KEY_PREVIEW_SESSION) @Watch('onPreviewSessionChange') previewSession: number = 0;

  onPageShow(): void {
    this.cancelTabFade();
    this.routeResumeTick++;
  }

  onPageHide(): void {
    this.cancelTabFade();
  }

  private onPreviewSessionChange(_propName: string): void {
    if (this.previewSession > 0) {
      // 会话开始：无需特殊处理（打开期间事件值会被忽略）。
      return;
    }
    // 会话结束：窗口全屏恢复是异步的，事件值不可靠；延迟重读一次最终高度。
    if (this.previewSessionTimer !== -1) {
      clearTimeout(this.previewSessionTimer);
    }
    this.previewSessionTimer = setTimeout(() => {
      this.previewSessionTimer = -1;
      try {
        const indicator: window.AvoidArea = this.mainWindow?.getWindowAvoidArea(
          window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) as window.AvoidArea;
        const h: number = this.getUIContext().px2vp(indicator.bottomRect.height);
        if (h > 0) {
          this.navigationIndicatorHeight = h;
        }
      } catch (err) {
        console.info(`[Index] re-read navigation indicator after preview failed: ${JSON.stringify(err)}`);
      }
    }, PREVIEW_SESSION_RESTORE_DELAY_MS);
  }
  @State tabBarWidth: number = TAB_BAR_MAX_WIDTH;
  @State private scrollTopRequests: number[] = [0, 0, 0, 0];
  @State private refreshRequests: number[] = [0, 0, 0];
  @State private homeMultiSelecting: boolean = false;
  @State private tabContentOpacity: number = 1;
  private hdsController: HdsTabsController = new HdsTabsController();
  private tabDoubleTapTimer: number = -1;
  private tabFadeActive: boolean = false;
  private tabFadeCommitted: boolean = false;
  private tabFadeTarget: number = -1;
  private tabFadeQueuedTarget: number = -1;
  private tabFadeToken: number = 0;
  private tabFadeTimer: number = -1;
  private previewSessionTimer: number = -1;
  private mainWindow?: window.Window;
  private tabList: TabItem[] = [
    new TabItem($r('sys.symbol.house_fill'), $r('app.string.tab_home')),
    new TabItem($r('sys.symbol.compass_circle_fill'), $r('app.string.tab_discover')),
    new TabItem($r('sys.symbol.clock_fill'), $r('app.string.tab_time')),
    new TabItem($r('sys.symbol.person_crop_circle_fill'), $r('app.string.tab_mine'))
  ];
  private onWindowSizeChange: (windowSize: window.Size) => void = () => {
    this.updateLayout();
  };
  private onFreeWindowModeChange: (data: boolean) => void = () => {
    this.updateLayout();
  };
  private onAvoidAreaChange = (event: window.AvoidAreaOptions): void => {
    // 图片预览打开期间（窗口已切全屏布局）avoid area 会发布全屏态过渡值（指示区高度≈0），
    // 写入会污染 @Provide 值致底栏/标题栏错位；会话结束后由 onPreviewSessionChange 延迟重读修正。
    if (this.previewSession > 0) {
      return;
    }
    if (event.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
      this.navigationIndicatorHeight = this.getUIContext().px2vp(event.area.bottomRect.height);
    }
  };

  aboutToAppear(): void {
    this.initWindow();
  }

  aboutToDisappear(): void {
    this.cancelTabFade();
    this.clearTabDoubleTapTimer();
    if (this.previewSessionTimer !== -1) {
      clearTimeout(this.previewSessionTimer);
      this.previewSessionTimer = -1;
    }
    try {
      this.mainWindow?.off('windowSizeChange');
      this.mainWindow?.off('freeWindowModeChange');
      this.mainWindow?.off('avoidAreaChange', this.onAvoidAreaChange);
    } catch (err) {
      this.mainWindow = undefined;
    }
  }

  onBackPress(): boolean {
    if (this.currentIndex === 0 && this.homeMultiSelecting) {
      this.homeMultiSelecting = false;
      return true;
    }
    return false;
  }

  private clearTabFadeTimer(): void {
    if (this.tabFadeTimer !== -1) {
      clearTimeout(this.tabFadeTimer);
      this.tabFadeTimer = -1;
    }
  }

  private cancelTabFade(): void {
    this.tabFadeToken++;
    this.clearTabFadeTimer();
    this.tabFadeActive = false;
    this.tabFadeCommitted = false;
    this.tabFadeTarget = -1;
    this.tabFadeQueuedTarget = -1;
    this.tabContentOpacity = 1;
  }

  private startTabFade(target: number): void {
    if (this.tabFadeActive || target < 0 || target >= this.tabList.length || target === this.currentIndex) {
      return;
    }
    this.clearTabDoubleTapTimer();
    this.tabFadeActive = true;
    this.tabFadeCommitted = false;
    this.tabFadeTarget = target;
    this.tabFadeQueuedTarget = -1;
    const token: number = ++this.tabFadeToken;
    this.getUIContext().animateTo({
      curve: TAB_FADE_CURVE,
      onFinish: () => {
        if (token !== this.tabFadeToken) {
          return;
        }
        this.commitTabFade(token);
      }
    }, () => {
      // 只淡到较低透明度后立即切页，避免整页空白帧。
      this.tabContentOpacity = TAB_FADE_MIN_OPACITY;
    });
  }

  private commitTabFade(token: number): void {
    const target: number = this.tabFadeTarget;
    if (target < 0 || token !== this.tabFadeToken) {
      return;
    }
    this.tabFadeCommitted = true;
    this.currentIndex = target;
    try {
      this.hdsController.changeIndex(target);
    } catch (err) {
      // 状态已更新为目标下标时，忽略控制器重复切换异常。
    }
    this.clearTabFadeTimer();
    this.tabFadeTimer = setTimeout(() => {
      this.tabFadeTimer = -1;
      if (token !== this.tabFadeToken) {
        return;
      }
      this.getUIContext().animateTo({
        curve: TAB_FADE_CURVE,
        onFinish: () => {
          if (token !== this.tabFadeToken) {
            return;
          }
          this.tabFadeActive = false;
          this.tabFadeCommitted = false;
          this.tabFadeTarget = -1;
          const queued: number = this.tabFadeQueuedTarget;
          this.tabFadeQueuedTarget = -1;
          if (queued !== -1 && queued !== this.currentIndex) {
            this.startTabFade(queued);
          }
        }
      }, () => {
        this.tabContentOpacity = 1;
      });
    }, 16);
  }

  private onTabContentWillChange(currentIndex: number, comingIndex: number): boolean {
    if (comingIndex < 0 || comingIndex >= this.tabList.length) {
      return false;
    }
    if (comingIndex === this.currentIndex) {
      return true;
    }
    if (this.tabFadeActive) {
      if (!this.tabFadeCommitted) {
        // 淡出阶段连续点按：直接改目标，切页时使用最新目标。
        this.tabFadeTarget = comingIndex;
      } else {
        // 淡入阶段点按：记录最新目标，淡入结束后立即继续下一次切换。
        this.tabFadeQueuedTarget = comingIndex;
      }
      return false;
    }
    if (comingIndex === currentIndex) {
      return true;
    }
    this.startTabFade(comingIndex);
    return false;
  }

  private clearTabDoubleTapTimer(): void {
    if (this.tabDoubleTapTimer !== -1) {
      clearTimeout(this.tabDoubleTapTimer);
      this.tabDoubleTapTimer = -1;
    }
  }

  /** 时光页在当前可见页签中的显示下标：显示发现页时 2，隐藏时 1。 */
  private timeTabIndex(): number {
    return this.showDiscoverTab ? 2 : 1;
  }

  /** 「我的」页在当前可见页签中的显示下标：显示发现页时 3，隐藏时 2。 */
  private mineTabIndex(): number {
    return this.showDiscoverTab ? 3 : 2;
  }

  /** 当前布局下该页签是否支持双击刷新（发现/时光，首页与「我的」不刷新）。 */
  private canRefreshTab(index: number): boolean {
    if (this.showDiscoverTab) {
      return index === 1 || index === 2;
    }
    return index === 1;
  }

  /** 发现页签显隐切换后，把当前页签下标从旧布局映射到新布局。 */
  private onShowDiscoverChange(): void {
    this.cancelTabFade();
    let next: number = this.currentIndex;
    if (this.showDiscoverTab) {
      if (this.currentIndex === 1) {
        next = 2;
      } else if (this.currentIndex === 2) {
        next = 3;
      }
    } else {
      if (this.currentIndex === 1) {
        next = 0;
      } else if (this.currentIndex === 2) {
        next = 1;
      } else if (this.currentIndex === 3) {
        next = 2;
      }
    }
    if (next !== this.currentIndex) {
      this.currentIndex = next;
      try {
        this.hdsController.changeIndex(next);
      } catch (err) {
        // 页签重建期间切换失败时，下一次布局仍以 currentIndex 为准。
      }
    }
  }

  /**
   * 底栏点击：单击当前页签回顶；450ms 内双击刷新发现页/时光页；首页（index 0）双击刷新已禁用，
   * 避免首页无刷新能力却递增无效请求（HomePage 不再接收 refreshRequest）。
   */
  private handleTabBarClick(index: number): void {
    if (this.tabFadeActive) {
      this.clearTabDoubleTapTimer();
      return;
    }
    if (index !== this.currentIndex) {
      this.clearTabDoubleTapTimer();
      return;
    }
    if (this.tabDoubleTapTimer !== -1) {
      this.clearTabDoubleTapTimer();
      if (this.canRefreshTab(index) && index < this.refreshRequests.length) {
        this.refreshRequests[index]++;
      }
      return;
    }
    this.scrollTopRequests[index]++;
    this.tabDoubleTapTimer = setTimeout(() => {
      this.tabDoubleTapTimer = -1;
    }, TAB_DOUBLE_TAP_INTERVAL);
  }

  private async initWindow(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext();
      if (!context) {
        return;
      }
      this.mainWindow = await window.getLastWindow(context);
      this.updateLayout();
      this.mainWindow.on('windowSizeChange', this.onWindowSizeChange);
      this.mainWindow.on('freeWindowModeChange', this.onFreeWindowModeChange);
      this.mainWindow.on('avoidAreaChange', this.onAvoidAreaChange);
      const indicator = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.navigationIndicatorHeight = this.getUIContext().px2vp(indicator.bottomRect.height);
    } catch (err) {
      this.barBottomMargin = TAB_BAR_BOTTOM_MARGIN;
    }
  }

  private updateLayout(): void {
    if (!this.mainWindow) {
      return;
    }
    try {
      const properties = this.mainWindow.getWindowProperties();
      const widthVp = this.getUIContext().px2vp(properties.windowRect.width);
      const heightVp = this.getUIContext().px2vp(properties.windowRect.height);
      const ratio = widthVp > 0 ? heightVp / widthVp : DEFAULT_RATIO;
      if (widthVp > 2 * TAB_BAR_SIDE_MARGIN) {
        this.tabBarWidth = Math.min(TAB_BAR_MAX_WIDTH, widthVp - 2 * TAB_BAR_SIDE_MARGIN);
      }
      const isSmallScreen = widthVp >= BREAKPOINT_WIDTH_SMALL && widthVp < BREAKPOINT_WIDTH_MEDIUM &&
        ratio >= SCREEN_RATIO_THRESHOLD_LOW && ratio < SCREEN_RATIO_THRESHOLD;
      const isFreeWindow = this.mainWindow.isInFreeWindowMode();
      // The root already fits inside the window's system safe area.
      this.barBottomMargin = TAB_BAR_BOTTOM_MARGIN +
        (isSmallScreen || isFreeWindow ? SMALL_SCREEN_EXTRA_MARGIN : 0);
    } catch (err) {
      this.barBottomMargin = TAB_BAR_BOTTOM_MARGIN;
    }
  }

  /**
   * 当前选中的稳定页签标识：与发现页显隐后的位置下标解耦。
   * 避免条件 TabContent 复用导致 @Builder 位置 index 参数过期、选中色不刷新。
   */
  private currentTabId(): string {
    if (this.showDiscoverTab) {
      if (this.currentIndex === 0) return 'home';
      if (this.currentIndex === 1) return 'discover';
      if (this.currentIndex === 2) return 'time';
      return 'mine';
    }
    if (this.currentIndex === 0) return 'home';
    if (this.currentIndex === 1) return 'time';
    return 'mine';
  }

  private isTabActive(tabId: string): boolean {
    return this.currentTabId() === tabId;
  }

  @Builder
  buildTabBar(item: TabItem, tabId: string) {
    Column() {
      SymbolGlyph(item.icon)
        .fontSize(TAB_ICON_SIZE)
        .fontColor(this.isTabActive(tabId) ? [$r('sys.color.icon_emphasize')] :
          [$r('sys.color.font_primary')])
      Text(item.title)
        .fontSize(TAB_TEXT_SIZE)
        .lineHeight(TAB_TEXT_LINE_HEIGHT)
        .fontColor(this.isTabActive(tabId) ? $r('sys.color.icon_emphasize') :
          $r('sys.color.font_primary'))
        .margin({ top: TAB_TEXT_MARGIN_TOP })
    }
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Column() {
      HdsTabs({ controller: this.hdsController, index: this.currentIndex }) {
        TabContent() {
          HomePage({
            bottomInset: TAB_BAR_HEIGHT + this.barBottomMargin + CONTENT_BOTTOM_GAP,
            scrollTopRequest: this.scrollTopRequests[0],
            multiSelecting: $homeMultiSelecting
          })
        }
        .tabBar(this.buildTabBar(this.tabList[0], 'home'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .opacity(this.tabContentOpacity)

        if (this.showDiscoverTab) {
          TabContent() {
            DiscoverPage({
              bottomInset: TAB_BAR_HEIGHT + this.barBottomMargin + CONTENT_BOTTOM_GAP,
              scrollTopRequest: this.scrollTopRequests[1],
              refreshRequest: this.refreshRequests[1]
            })
          }
          .tabBar(this.buildTabBar(this.tabList[1], 'discover'))
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .opacity(this.tabContentOpacity)
        }

        TabContent() {
          MinePage({
            bottomInset: TAB_BAR_HEIGHT + this.barBottomMargin + CONTENT_BOTTOM_GAP,
            scrollTopRequest: this.scrollTopRequests[this.timeTabIndex()],
            refreshRequest: this.refreshRequests[this.timeTabIndex()],
            pageActive: this.currentIndex === this.timeTabIndex(),
            routeResumeTick: this.routeResumeTick
          })
        }
        .tabBar(this.buildTabBar(this.tabList[2], 'time'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .opacity(this.tabContentOpacity)

        TabContent() {
          MineTabPage()
        }
        .tabBar(this.buildTabBar(this.tabList[3], 'mine'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .opacity(this.tabContentOpacity)
      }
      .vertical(false)
      .barPosition(BarPosition.End)
      .barOverlap(true)
      .barHeight(TAB_BAR_HEIGHT)
      .barWidth(this.tabBarWidth)
      .scrollable(false)
      // 关闭 HdsTabs 内置平移，由外层按「淡出 → 切页 → 淡入」控制内容透明度。
      .animationDuration(0)
      .barFloatingStyle({
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: levelFromKey(this.bottomBarMaterialLevel)
        },
        barSideMargin: TAB_BAR_SIDE_MARGIN,
        barBottomMargin: this.barBottomMargin,
        gradientMask: { maskColor: Color.Transparent, maskHeight: 0 },
        lightColor: $r('sys.color.icon_emphasize')
      })
      .onContentWillChange((currentIndex: number, comingIndex: number): boolean => {
        return this.onTabContentWillChange(currentIndex, comingIndex);
      })
      .onTabBarClick((index: number) => {
        this.handleTabBarClick(index);
      })
      .onChange((index: number) => {
        if (this.currentIndex !== index) {
          this.clearTabDoubleTapTimer();
          this.currentIndex = index;
        }
      })
      .width('100%')
      .height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.floating_page_bg'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  pageTransition() {
    // 未指定路由类型（如 replaceUrl）时两端同时淡入淡出；Push/Pop 只让顶层页面做透明度，减少整页合成。
    PageTransitionEnter({ type: RouteType.None, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionExit({ type: RouteType.None, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionEnter({ type: RouteType.Push, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionExit({ type: RouteType.Push, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(1)
    PageTransitionEnter({ type: RouteType.Pop, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(1)
    PageTransitionExit({ type: RouteType.Pop, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
  }
}
