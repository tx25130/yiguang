import { hdsMaterial, HdsTabs, HdsTabsController } from '@kit.UIDesignKit';
import { window } from '@kit.ArkUI';
import { levelFromKey, DEFAULT_LEVEL } from '../common/BottomBarMaterial';
import { KEY_PREVIEW_SESSION, PREVIEW_SESSION_RESTORE_DELAY_MS } from '../common/PreviewSession';
import {
  DEFAULT_SHOW_DISCOVER_TAB, KEY_SHOW_DISCOVER_TAB
} from '../common/ShowDiscoverTab';
import { TAB_PAGE_ANIMATION_DURATION } from '../components/TitlePageTabs';
import { KEY_SHARE_IMPORT_TICK } from '../common/ShareImport';
import { KEY_OPEN_FILE_IMPORT_TICK } from '../common/OpenFileImport';
import { KEY_WIDGET_NAV_TICK, KEY_WIDGET_TIME_HANDLED_TICK } from '../common/WidgetRoute';
import { KEY_REMINDER_MAILBOX_NAV_TICK, KEY_REMINDER_TIME_HANDLED_TICK } from '../common/ReminderRoute';
import { consumeOpenFirstLaunchLetter } from '../common/FirstLaunchLetter';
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
const TAB_DOUBLE_TAP_INTERVAL: number = 350;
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
  /** 页面处于前台；退后台或二级页覆盖时关闭碰一碰分享监听。 */
  @State private appPageVisible: boolean = true;
  // 导航指示区高度（组件树 provider：MinePage/RefreshableList @Consume 消费）。
  @Provide navigationIndicatorHeight: number = 0;
  // 图片预览会话标记（AppStorage）：PhotoPreview 打开时递增置位，关闭复位 0。
  // @Watch 处理会话开始/结束：打开期间避免 avoid area 事件污染高度，结束后延迟重读最终值。
  @StorageLink(KEY_PREVIEW_SESSION) @Watch('onPreviewSessionChange') previewSession: number = 0;
  /** 系统分享图片到达时切回首页，方便看到导入结果。 */
  @StorageLink(KEY_SHARE_IMPORT_TICK) @Watch('onShareImportTickChange') shareImportTick: number = 0;
  /** 文件管理器「打开方式」传入驿光文件时切到时光页，由 MinePage 消费导入/恢复。 */
  @StorageLink(KEY_OPEN_FILE_IMPORT_TICK) @Watch('onOpenFileImportTickChange') openFileImportTick: number = 0;
  /** 桌面卡片点击信号：切到时光页签，MinePage 再切到日历栏。 */
  @StorageLink(KEY_WIDGET_NAV_TICK) @Watch('onWidgetNavTickChange') widgetNavTick: number = 0;
  /** 信件到达代理通知点击信号：切到时光页签，MinePage 再切到信箱栏。 */
  @StorageLink(KEY_REMINDER_MAILBOX_NAV_TICK) @Watch('onReminderMailboxNavTickChange')
  reminderMailboxNavTick: number = 0;

  onShareImportTickChange(): void {
    if (this.currentIndex !== 0) {
      this.currentIndex = 0;
      try {
        this.hdsController.changeIndex(0);
      } catch (err) {
        console.info(`[Index] switch home for shared images failed: ${JSON.stringify(err)}`);
      }
    }
  }

  private onOpenFileImportTickChange(): void {
    const target: number = this.timeTabIndex();
    this.clearTabDoubleTapTimer();
    if (this.currentIndex !== target) {
      this.currentIndex = target;
    }
    try {
      this.hdsController.changeIndex(target);
    } catch (err) {
      console.info(`[Index] switch time for opened file failed: ${JSON.stringify(err)}`);
    }
  }

  private onWidgetNavTickChange(): void {
    this.handleWidgetOpenFromCard();
  }

  private onReminderMailboxNavTickChange(): void {
    this.handleOpenReminderMailbox();
  }

  /** 点击信件到达代理通知后切到时光页签；同一次请求只处理一次。 */
  private handleOpenReminderMailbox(): void {
    if (this.reminderMailboxNavTick <= 0) {
      return;
    }
    const handled: number = AppStorage.get<number>(KEY_REMINDER_TIME_HANDLED_TICK) ?? 0;
    if (this.reminderMailboxNavTick <= handled) {
      return;
    }
    AppStorage.setOrCreate<number>(KEY_REMINDER_TIME_HANDLED_TICK, this.reminderMailboxNavTick);
    const target: number = this.timeTabIndex();
    this.clearTabDoubleTapTimer();
    if (this.currentIndex !== target) {
      this.currentIndex = target;
    }
    try {
      this.hdsController.changeIndex(target);
    } catch (err) {
      // 首次构建前 controller 尚未绑定：currentIndex 已置为目标页签，首帧即显示时光页。
      console.info(`[Index] switch time for reminder failed: ${JSON.stringify(err)}`);
    }
  }

  /** 点击桌面卡片后切到时光页签；同一次请求只处理一次。 */
  private handleWidgetOpenFromCard(): void {
    if (this.widgetNavTick <= 0) {
      return;
    }
    const handled: number = AppStorage.get<number>(KEY_WIDGET_TIME_HANDLED_TICK) ?? 0;
    if (this.widgetNavTick <= handled) {
      return;
    }
    AppStorage.setOrCreate<number>(KEY_WIDGET_TIME_HANDLED_TICK, this.widgetNavTick);
    const target: number = this.timeTabIndex();
    this.clearTabDoubleTapTimer();
    if (this.currentIndex !== target) {
      this.currentIndex = target;
    }
    try {
      this.hdsController.changeIndex(target);
    } catch (err) {
      // 首次构建前 controller 尚未绑定：currentIndex 已置为目标页签，首帧即显示时光页。
      console.info(`[Index] switch time for widget failed: ${JSON.stringify(err)}`);
    }
  }

  onPageShow(): void {
    this.appPageVisible = true;
    this.routeResumeTick++;
    this.handleWidgetOpenFromCard();
    this.handleOpenReminderMailbox();
  }

  onPageHide(): void {
    this.appPageVisible = false;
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
  @State private timeMailboxSelecting: boolean = false;
  private hdsController: HdsTabsController = new HdsTabsController();
  private tabDoubleTapTimer: number = -1;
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
    this.handleFirstLaunchOpenMailbox();
    this.handleWidgetOpenFromCard();
    this.handleOpenReminderMailbox();
    if (this.openFileImportTick > 0) {
      this.onOpenFileImportTickChange();
    }
    this.initWindow();
  }

  /** 首次启动引导完成后切到「时光 → 信箱」，让已抵达说明信自动播放掉落动画。 */
  private handleFirstLaunchOpenMailbox(): void {
    if (!consumeOpenFirstLaunchLetter()) {
      return;
    }
    const target: number = this.timeTabIndex();
    this.clearTabDoubleTapTimer();
    this.currentIndex = target;
    try {
      this.hdsController.changeIndex(target);
    } catch (err) {
      // 首次构建前 controller 尚未绑定：currentIndex 已置为目标页签，首帧即显示时光页。
      console.info(`[Index] switch time for first launch letter failed: ${JSON.stringify(err)}`);
    }
  }

  aboutToDisappear(): void {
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
    if (this.currentIndex === this.timeTabIndex() && this.timeMailboxSelecting) {
      this.timeMailboxSelecting = false;
      return true;
    }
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

  /** 当前布局下该页签是否支持双击刷新（仅发现页；首页、时光与「我的」不刷新）。 */
  private canRefreshTab(index: number): boolean {
    return this.showDiscoverTab && index === 1;
  }

  /** 发现页签显隐切换后，把当前页签下标从旧布局映射到新布局。 */
  private onShowDiscoverChange(): void {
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
   * 底栏点击：单击当前页签回顶；350ms 内双击刷新发现页/时光页；首页（index 0）双击刷新已禁用，
   * 避免首页无刷新能力却递增无效请求（HomePage 不再接收 refreshRequest）。
   */
  private handleTabBarClick(index: number): void {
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
        }

        TabContent() {
          MinePage({
            bottomInset: TAB_BAR_HEIGHT + this.barBottomMargin + CONTENT_BOTTOM_GAP,
            scrollTopRequest: this.scrollTopRequests[this.timeTabIndex()],
            pageActive: this.currentIndex === this.timeTabIndex(),
            routeResumeTick: this.routeResumeTick,
            appVisible: this.appPageVisible,
            mailboxSelecting: $timeMailboxSelecting
          })
        }
        .tabBar(this.buildTabBar(this.tabList[2], 'time'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

        TabContent() {
          MineTabPage({
            bottomInset: TAB_BAR_HEIGHT + this.barBottomMargin + CONTENT_BOTTOM_GAP
          })
        }
        .tabBar(this.buildTabBar(this.tabList[3], 'mine'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      }
      .vertical(false)
      .barPosition(BarPosition.End)
      .barOverlap(true)
      .barHeight(TAB_BAR_HEIGHT)
      .barWidth(this.tabBarWidth)
      .scrollable(false)
      .animationDuration(TAB_PAGE_ANIMATION_DURATION)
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
}
