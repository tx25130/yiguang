import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { fileUri } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ensureStaticMapImage, getCachedStaticMapImage } from '../common/DiscoverMapCache';
import { BlurredTitlePage, TITLE_LIST_START_OFFSET, CONTENT_MAX_WIDTH, PAGE_SIDE_PADDING } from '../components/BlurredTitlePage';
import { RefreshableList } from '../components/RefreshableList';
import { TitlePageTabs } from '../components/TitlePageTabs';
import { discoverCategoryName } from '../common/DiscoverPlaces';
import { DiscoverRemoteConfig, loadDiscoverConfig } from '../common/DiscoverConfig';
import {
  DiscoverCachedViewResult, DiscoverViewLoader, DiscoverViewLoadResult, createRemoteDiscoverLoader,
  loadCachedDiscoverColumnView, loadDiscoverColumnView, loadDiscoverColumnViewWithFallback
} from '../common/DiscoverRemote';
import {
  DiscoverPlaceView, DiscoverViewApplyResult, applyDiscoverViewLoad, discoverSourceLabel
} from '../common/DiscoverView';
import {
  KEY_HERO_SWITCH_ANIMATION, DEFAULT_HERO_SWITCH_ANIMATION, heroSwitchTransition
} from '../common/HeroSwitchAnimation';

const LOG_DOMAIN: number = 0x0000;
const PERF_TAG: string = 'DiscoverPerf';
const INACTIVE_TITLE_OPACITY: number = 0.58;
// 下半网格：两列 3 行固定 6 个；间距与卡片内边距略收紧，使末行卡片停在悬浮底栏上方。
const GRID_GAP: number = 8;
const CARD_PADDING: number = 10;

@Component
export struct DiscoverPage {
  @Prop bottomInset: number = 0;
  @Prop @Watch('scrollTop') scrollTopRequest: number = 0;
  @Prop @Watch('requestColumnRefresh') refreshRequest: number = 0;
  @State private currentColumnIndex: number = 0;
  @State private columnRefreshRequests: number[] = [0, 0];
  // 每栏加载批次仅用于选取数据，网格按地点 ID 复用。
  @State private columnRevisions: number[] = [0, 0];
  // 每栏当前批次列表（@State 数组，刷新后整体替换以触发列表重建）。
  @State private columnPlaces: DiscoverPlaceView[][] = [[], []];
  // 每栏当前选中项（直接存引用，点击赋新引用即触发 hero 与选中态刷新）。
  @State private selectedPlaces: (DiscoverPlaceView | undefined)[] = [undefined, undefined];
  // 顶部图片切换动画档位（设置 → 图片切换动画）。
  @StorageLink(KEY_HERO_SWITCH_ANIMATION) heroSwitchKey: string = DEFAULT_HERO_SWITCH_ANIMATION;
  // 详情浮层：选中卡片再次点击打开（bindContentCover）。
  @State private detailVisible: boolean = false;
  @State private detailPlace: DiscoverPlaceView | undefined = undefined;
  // 静态图本地缓存：placeId → file:// URI（普通 Map，靠下方 tick 驱动重建）。
  private failedMapIds: Set<string> = new Set<string>();
  private mapRequests: Map<string, number> = new Map<string, number>();
  private mapLocalUris: Map<string, string> = new Map();
  // 渲染节拍：任一静态图 URI 到达/清除后自增，触发 heroCard/detailPage 重建。
  @State private mapRenderTick: number = 0;
  // 冷启动优先级：附近页首屏处理完成前，本城热门页的首次静态图预取暂缓入队。
  private nearbyInitialSettled: boolean = false;
  private pendingCityHotPrefetch: boolean = false;
  @State private statusBarHeight: number = 0;
  private detailScroller: Scroller = new Scroller();
  private pageTabsController: TabsController = new TabsController();
  private columnScrollers: Scroller[] = [new Scroller(), new Scroller()];
  // 每栏请求序号（防旧响应回写）。
  private columnRequests: number[] = [0, 0];
  // 有 rawfile 配置时为远程 loader，否则 undefined（走本地 View 回退）。
  private remoteLoader: DiscoverViewLoader | undefined = undefined;
  private appearAt: number = 0;

  aboutToAppear(): void {
    this.appearAt = Date.now();
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=discover_appear');
    this.loadConfigAndStart();
    this.loadStatusBarHeight();
  }

  private hostContext(): common.Context | undefined {
    return this.getUIContext().getHostContext() as common.Context | undefined;
  }

  /** 先加载 rawfile 配置：有配置则构建远程 loader，无配置/加载失败则走本地 View loader；再首屏加载两栏。 */
  private async loadConfigAndStart(): Promise<void> {
    const started: number = Date.now();
    const context: common.Context | undefined = this.hostContext();
    if (context !== undefined) {
      try {
        const config: DiscoverRemoteConfig | null = await loadDiscoverConfig(context);
        if (config !== null) {
          this.remoteLoader = createRemoteDiscoverLoader(context, config);
        }
      } catch {
        this.remoteLoader = undefined;
      }
    }
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=config ms=%{public}d hasRemote=%{public}d',
      Date.now() - started, this.remoteLoader !== undefined ? 1 : 0);
    // 冷启动先加载附近页（0），其首屏处理完成后再放行本城热门页（1）的静态图预取。
    this.loadInitialColumn(0).then(() => {
      this.markNearbyInitialSettled();
    }).catch(() => {
      this.markNearbyInitialSettled();
    });
    this.loadInitialColumn(1);
  }

  /** 附近页首屏已处理（无论成功/失败/缓存命中）：放行此前被暂缓的本城热门页静态图预取。 */
  private markNearbyInitialSettled(): void {
    if (this.nearbyInitialSettled) {
      return;
    }
    this.nearbyInitialSettled = true;
    if (this.pendingCityHotPrefetch) {
      this.pendingCityHotPrefetch = false;
      this.prefetchColumnMaps(1, false);
    }
  }

  /** 浮层标题行顶部让出状态栏高度（与 MinePage letterScreen 同源写法）。 */
  private async loadStatusBarHeight(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext();
      if (!context) return;
      const win = await window.getLastWindow(context);
      const area = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      this.statusBarHeight = this.getUIContext().px2vp(area.topRect.height);
    } catch {
      this.statusBarHeight = 0;
    }
  }

  private toast(message: Resource): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private openDetail(place: DiscoverPlaceView): void {
    // 详情打开时若该地点静态图尚未下载，立即补一次（缓存命中则无网络）。
    if (typeof place.image === 'string' && this.mapLocalUris.get(place.id) === undefined) {
      this.loadPlaceMap(place.id, place.image as string, false, this.currentColumnIndex === 0);
    }
    this.detailPlace = place;
    this.detailVisible = true;
  }

  private closeDetail(): void {
    this.detailVisible = false;
    this.detailPlace = undefined;
  }

  private scrollTop(): void {
    const index = this.currentColumnIndex;
    this.columnScrollers[index].scrollTo({ xOffset: 0, yOffset: -TITLE_LIST_START_OFFSET, animation: true });
  }

  /** 该地点静态图是否已有本地缓存 URI（读 mapRenderTick 保持 @State 依赖，URI 到达即重建）。 */
  private mapUriOf(placeId: string): string {
    const uri: string | undefined = this.mapLocalUris.get(placeId);
    return this.mapRenderTick >= 0 && uri !== undefined ? uri : '';
  }

  private markMapFailed(id: string): void {
    if (this.failedMapIds.has(id)) return;
    this.failedMapIds.add(id);
    this.mapRenderTick++;
  }

  /** 下载/读取某地点静态图缓存，失败保留旧图，无旧图时标明不可用。
   *  强制刷新前若内存无 URI，先把磁盘已有缓存补显示出来；刷新失败时保留缓存图，不变白屏。 */
  private async loadPlaceMap(placeId: string, url: string, forceReload: boolean,
    highPriority: boolean = false): Promise<void> {
    const request = (this.mapRequests.get(placeId) ?? 0) + 1;
    this.mapRequests.set(placeId, request);
    if (this.failedMapIds.delete(placeId)) this.mapRenderTick++;
    try {
      await this.resolveMap(placeId, url, forceReload, highPriority, request);
    } catch {
      if (this.mapRequests.get(placeId) === request && !this.mapLocalUris.has(placeId)) this.markMapFailed(placeId);
    }
  }

  private async resolveMap(placeId: string, url: string, forceReload: boolean,
    highPriority: boolean, request: number): Promise<void> {
    const context = this.hostContext();
    if (!context) {
      this.markMapFailed(placeId);
      return;
    }
    if (forceReload && this.mapLocalUris.get(placeId) === undefined) {
      const cachedPath: string = await getCachedStaticMapImage(context, placeId);
      if (this.mapRequests.get(placeId) !== request) return;
      if (cachedPath !== '' && this.mapLocalUris.get(placeId) === undefined) {
        this.mapLocalUris.set(placeId, fileUri.getUriFromPath(cachedPath));
        this.mapRenderTick++;
      }
    }
    const path: string = await ensureStaticMapImage(context, placeId, url, forceReload, highPriority);
    if (this.mapRequests.get(placeId) !== request) return;
    if (path === '' && !this.mapLocalUris.has(placeId)) this.markMapFailed(placeId);
    if (path !== '') {
      const uri: string = fileUri.getUriFromPath(path);
      if (this.mapLocalUris.get(placeId) !== uri) {
        this.mapLocalUris.set(placeId, uri);
        this.mapRenderTick++;
      }
    }
  }

  /** 预取某栏全部远程静态图（不 await，排队与并发上限由缓存模块统一管理）。
   *  附近页（index 0）始终高优先级；冷启动期间本城热门页首次预取暂缓到附近页首屏处理完成。 */
  private prefetchColumnMaps(index: number, forceReload: boolean): void {
    if (index === 1 && !forceReload && !this.nearbyInitialSettled) {
      this.pendingCityHotPrefetch = true;
      return;
    }
    const places: DiscoverPlaceView[] = this.columnPlaces[index];
    for (let i = 0; i < places.length; i++) {
      const place: DiscoverPlaceView = places[i];
      if (typeof place.image !== 'string' || !(place.image as string).startsWith('http')) {
        continue;
      }
      // 强制刷新也保留已展示的旧图：新版本下载成功才替换 URI，失败继续显示旧图。
      this.loadPlaceMap(place.id, place.image as string, forceReload, index === 0);
    }
  }

  private requestColumnRefresh(): void {
    this.columnRefreshRequests[this.currentColumnIndex]++;
  }

  /** 应用某栏加载结果：写入列表并按 selectedId 查找选中项对象（找不到为 undefined）。 */
  private applyColumnResult(index: number, result: DiscoverViewApplyResult): void {
    this.columnPlaces[index] = result.places;
    let next: DiscoverPlaceView | undefined = undefined;
    if (result.selectedId !== undefined) {
      next = result.places.find((place: DiscoverPlaceView): boolean => place.id === result.selectedId);
    }
    this.selectedPlaces[index] = next;
    if (this.detailVisible && this.currentColumnIndex === index && this.detailPlace !== undefined) {
      const id = this.detailPlace.id;
      const updated = result.places.find((place: DiscoverPlaceView): boolean => place.id === id);
      if (updated) this.detailPlace = updated;
    }
  }

  /** 异步加载某栏：失败直接抛错且不覆盖已有列表，由调用方处理。 */
  private async loadColumn(index: number, revision: number): Promise<void> {
    const requestId = ++this.columnRequests[index];
    const context: common.Context | undefined = this.hostContext();
    // 远程/本地 loader 失败时 await 直接向上抛错，不执行下方覆盖逻辑（保留已有列表）。
    const places: DiscoverPlaceView[] = context === undefined ? [] :
      await loadDiscoverColumnView(index, revision, context, this.remoteLoader);
    const result: DiscoverViewApplyResult = applyDiscoverViewLoad(
      this.columnPlaces[index],
      this.selectedPlaces[index]?.id,
      places,
      requestId,
      this.columnRequests[index]
    );
    if (requestId !== this.columnRequests[index]) {
      return;
    }
    this.applyColumnResult(index, result);
    // 用户刷新路径：保留已展示旧图，强制重新下载，成功后就地替换 URI。
    this.prefetchColumnMaps(index, true);
  }

  /**
   * 首屏加载某栏：有磁盘缓存先立即渲染缓存（新鲜期内不自动刷新）；
   * 缓存过期则后台远程刷新：成功替换并写回缓存，失败保留缓存（无缓存才回退本地数据）。
   */
  private async loadInitialColumn(index: number): Promise<void> {
    const started: number = Date.now();
    const revision = this.columnRevisions[index];
    const requestId = ++this.columnRequests[index];
    const context: common.Context | undefined = this.hostContext();
    let hadCache: boolean = false;
    if (context !== undefined && this.remoteLoader !== undefined) {
      const cached: DiscoverCachedViewResult | null = loadCachedDiscoverColumnView(index, context);
      if (cached !== null) {
        hadCache = true;
        const cachedResult: DiscoverViewApplyResult = applyDiscoverViewLoad(
          this.columnPlaces[index],
          this.selectedPlaces[index]?.id,
          cached.places,
          requestId,
          this.columnRequests[index]
        );
        this.applyColumnResult(index, cachedResult);
        // 缓存命中即预取本栏静态图（磁盘命中无网络，缺失的按 3 路并发排队下载）。
        this.prefetchColumnMaps(index, false);
        hilog.info(LOG_DOMAIN, PERF_TAG,
          'step=cache_hit column=%{public}d fresh=%{public}d ageMs=%{public}d sinceAppearMs=%{public}d items=%{public}d',
          index, cached.fresh ? 1 : 0, Date.now() - cached.savedAt, Date.now() - this.appearAt,
          cachedResult.places.length);
        if (cached.fresh) {
          return;
        }
      }
    }
    try {
      let loaded: DiscoverViewLoadResult;
      if (context === undefined) {
        loaded = { places: [], usedFallback: true };
      } else {
        loaded = await loadDiscoverColumnViewWithFallback(index, revision, context, this.remoteLoader);
      }
      if (requestId !== this.columnRequests[index]) {
        return;
      }
      if (hadCache && loaded.usedFallback) {
        hilog.info(LOG_DOMAIN, PERF_TAG,
          'step=first_load column=%{public}d keep_cache=1 loadMs=%{public}d sinceAppearMs=%{public}d',
          index, Date.now() - started, Date.now() - this.appearAt);
        return;
      }
      const result: DiscoverViewApplyResult = applyDiscoverViewLoad(
        this.columnPlaces[index],
        this.selectedPlaces[index]?.id,
        loaded.places,
        requestId,
        this.columnRequests[index]
      );
      this.applyColumnResult(index, result);
      // 首屏新数据应用后预取本栏静态图（队列化，最多 3 路并发）。
      this.prefetchColumnMaps(index, false);
      hilog.info(LOG_DOMAIN, PERF_TAG,
        'step=first_load column=%{public}d fallback=%{public}d loadMs=%{public}d sinceAppearMs=%{public}d items=%{public}d',
        index, loaded.usedFallback ? 1 : 0, Date.now() - started, Date.now() - this.appearAt, result.places.length);
    } catch {
      hilog.info(LOG_DOMAIN, PERF_TAG, 'step=first_load column=%{public}d result=error loadMs=%{public}d',
        index, Date.now() - started);
      // 本地回退也失败：保留现有/空列表，不覆盖已有数据。
    }
  }

  /** 当前栏选中项（可能为 undefined，表示空列表）。 */
  private selectedPlaceOf(index: number): DiscoverPlaceView | undefined {
    return this.selectedPlaces[index];
  }

  private selectPlace(index: number, place: DiscoverPlaceView): void {
    // 赋新引用触发 hero 与所有读取 selectedPlaces 处的刷新。
    this.selectedPlaces[index] = place;
  }

  private showRefreshFailed(): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.discover_refresh_failed') });
    } catch (err) {
      // Toast 不可用时静默；刷新头已收起，不会卡在加载态。
    }
  }

  @Builder
  placeImage(place: DiscoverPlaceView) {
    Stack() {
      if (this.mapRenderTick >= 0 && (this.failedMapIds.has(place.id) || !place.image)) {
        Text($r('app.string.discover_image_unavailable'))
          .fontSize(14)
          .fontColor($r('sys.color.font_secondary'))
      } else if (typeof place.image === 'string' && this.mapUriOf(place.id) === '') {
        LoadingProgress()
          .width(32)
          .height(32)
          .accessibilityText($r('app.string.discover_image_loading'))
      } else {
        Image(typeof place.image === 'string' ? this.mapUriOf(place.id) : place.image)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .onError(() => { this.markMapFailed(place.id); })
      }
    }
    .width('100%')
    .aspectRatio(16 / 9)
    .backgroundColor($r('app.color.floating_card_bg'))
    .borderRadius(16)
    .clip(true)
  }

  @Builder
  heroCard(index: number) {
    Column() {
      ForEach([this.selectedPlaces[index]], (place: DiscoverPlaceView | undefined) => {
        if (place !== undefined) {
          Column() {
            this.placeImage(place)
          }
          .width('100%')
          .transition(heroSwitchTransition(this.heroSwitchKey))
        }
      }, (place: DiscoverPlaceView | undefined): string => place ? place.id + (typeof place.image === 'string' ? place.image : '') : 'no_image')
    }
    .width('100%')
    .borderRadius(22)
    .clip(true)
  }

  private detailContentKey(place: DiscoverPlaceView): string {
    return JSON.stringify([place.id, place.source, place.savedAt.toString(), place.name, place.summary,
      place.distanceText, typeof place.image === 'string' ? place.image : '']);
  }

  @Builder
  sourceInfo(place: DiscoverPlaceView, index: number = -1) {
    Text(discoverSourceLabel(index < 0 ? place : this.latestPlace(index, place)))
      .fontSize(12)
      .fontColor($r('sys.color.font_secondary'))
      .width('100%')
  }

  /** 下半网格卡片（GridItem 内容）：类别图标 + 名称 + 摘要（两行截断）；
   *  选中态用强调色背景与描边。 */
  @Builder
  placeItem(index: number, place: DiscoverPlaceView) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Row() {
          SymbolGlyph(this.latestPlace(index, place).icon)
            .fontSize(18)
            .fontColor([$r('sys.color.icon_emphasize')])
        }
        .width(32)
        .height(32)
        .justifyContent(FlexAlign.Center)
        .borderRadius(10)
        .backgroundColor($r('app.color.home_grid_icon_bg'))

        Text(this.latestPlace(index, place).name)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if (this.selectedPlaceOf(index)?.id === place.id) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(16)
            .fontColor([$r('sys.color.icon_emphasize')])
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 6 }) {
        Text(discoverCategoryName(this.latestPlace(index, place).category))
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(this.latestPlace(index, place).distanceText)
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .textAlign(TextAlign.Start)
      }
      .width('100%')

      this.sourceInfo(place, index)
      Text(this.latestPlace(index, place).summary)
        .fontSize(13)
        .fontColor($r('sys.color.font_secondary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .textAlign(TextAlign.Start)
      if (this.selectedPlaceOf(index)?.id === place.id) {
        Text($r('app.string.discover_view_detail'))
          .fontSize(13)
          .fontColor($r('sys.color.font_emphasize'))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(CARD_PADDING)
    .borderRadius(16)
    .backgroundColor(this.selectedPlaceOf(index)?.id === place.id
      ? $r('app.color.discover_selected_card_bg')
      : $r('app.color.floating_card_bg'))
    .border({
      width: this.selectedPlaceOf(index)?.id === place.id ? 1 : 0,
      color: $r('sys.color.icon_emphasize')
    })
    .accessibilityGroup(true)
    .accessibilitySelected(this.selectedPlaceOf(index)?.id === place.id)
    .focusable(true)
    .onClick(() => {
      // 未选中时点按只选中（切换上半图）；选中卡片上再次点按才打开详情浮层。
      if (this.selectedPlaceOf(index)?.id === place.id) {
        this.openDetail(this.latestPlace(index, place));
        return;
      }
      this.selectPlace(index, this.latestPlace(index, place));
    })
  }

  /** 空列表占位：提示下拉或底栏双击刷新。 */
  @Builder
  emptyPlaceholder() {
    Column({ space: 10 }) {
      SymbolGlyph($r('sys.symbol.picture_fill'))
        .fontSize(32)
        .fontColor([$r('sys.color.font_secondary')])
      Text($r('app.string.discover_no_places'))
        .fontSize(14)
        .fontColor($r('sys.color.font_secondary'))
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 48, bottom: 48 })
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .backgroundColor($r('app.color.floating_card_bg'))
  }

  private latestPlace(index: number, initial: DiscoverPlaceView): DiscoverPlaceView {
    const places: DiscoverPlaceView[] = this.columnPlaces[index];
    for (let i: number = 0; i < places.length; i++) {
      if (places[i].id === initial.id) {
        return places[i];
      }
    }
    return initial;
  }

  @Builder
  columnItems(index: number) {
    if (this.columnPlaces[index].length === 0) {
      // 空列表：占位提示；刷新仅由底栏双击/下拉触发（内容区双击刷新已移除）。
      ListItem() {
        this.emptyPlaceholder()
      }
    } else {
      // 上半：选中项图片卡，整行展示（随选中即时刷新）。
      ListItem() {
        this.heroCard(index)
      }

      // 下半：两列网格推荐（附近 / 本城市热门，覆盖公园/博物馆/地标/景区/美食）。
      // Grid 写法与首页影像库先例一致；ListItem 内不设高度，随内容自适应。
      ListItem() {
        Grid() {
          ForEach(this.columnPlaces[index], (place: DiscoverPlaceView) => {
            GridItem() {
              this.placeItem(index, place)
            }
          }, (place: DiscoverPlaceView): string => index.toString() + '_' + place.id)
        }
        .columnsTemplate('1fr 1fr')
        .columnsGap(GRID_GAP)
        .rowsGap(GRID_GAP)
        .width('100%')
      }
    }
  }

  @Builder
  refreshableColumn(index: number) {
    RefreshableList({
      refreshRequest: this.columnRefreshRequests[index],
      bottomInset: this.bottomInset,
      listItemSpacing: 10,
      listStartOffset: TITLE_LIST_START_OFFSET,
      scroller: this.columnScrollers[index],
      onRefreshAsync: async (): Promise<void> => {
        // 先递增加载批次，再异步更新。失败时保留原网格和焦点。
        this.columnRevisions[index]++;
        await this.loadColumn(index, this.columnRevisions[index]);
      },
      onRefreshFailure: (): void => this.showRefreshFailed(),
      listItems: (): void => this.columnItems(index)
    })
  }

  @Builder
  titleTab(index: number, label: ResourceStr) {
    Column() {
      Text(label)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.currentColumnIndex === index
          ? $r('sys.color.font_emphasize')
          : $r('app.color.floating_card_text'))
        .textAlign(TextAlign.Center)
        .width('100%')
        .opacity(this.currentColumnIndex === index ? 1 : INACTIVE_TITLE_OPACITY)
    }
    .height('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .accessibilitySelected(this.currentColumnIndex === index)
    .onClick(() => {
      this.pageTabsController.changeIndex(index);
    })
  }

  @Builder
  columnTitles() {
    this.titleTab(0, $r('app.string.discover_nearby'))
    this.titleTab(1, $r('app.string.discover_city_hot'))
  }

  @Builder
  titlePages() {
    TabContent() {
      this.refreshableColumn(0)
    }
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    TabContent() {
      this.refreshableColumn(1)
    }
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  columnPager() {
    TitlePageTabs({
      controller: this.pageTabsController,
      pages: (): void => this.titlePages(),
      onPageChange: (index: number): void => {
        this.currentColumnIndex = index;
      }
    })
  }

  /** 详情浮层标题行：空标题行（关闭按钮已移除，关闭走系统返回手势/侧滑），顶部避让状态栏。 */
  @Builder
  detailTitleBar() {
    Row() {
      Blank()
    }
    .width('100%')
    .height('100%')
    .padding({ right: PAGE_SIDE_PADDING })
    .alignItems(VerticalAlign.Center)
  }

  /** 详情浮层滚动面：16:9 大图 + 名称 + 类别 + 距离/热度 + 摘要。
   *  沉浸配方与 letterScreen 一致：expandSafeArea 扩进状态栏/手势区，
   *  contentStartOffset 让开标题栏，contentEndOffset 让开手势指示区。 */
  @Builder
  detailPage() {
    // 用 ForEach + 当前项 id 作 key 重建节点，保证浮层内各 Text/Image 随 detailPlace 刷新
    //（与 heroCard 的写法一致）。
    List({ scroller: this.detailScroller }) {
      ForEach([this.detailPlace], (place: DiscoverPlaceView | undefined) => {
        ListItem() {
          Column({ space: 14 }) {
            if (place !== undefined) {
              this.placeImage(place)
              this.sourceInfo(place)
            }

            Text(place?.name)
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.floating_card_text'))
              .width('100%')

            Row({ space: 8 }) {
              Text(place ? discoverCategoryName(place.category) : '')
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
              Text(place?.distanceText)
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text(place?.summary)
              .fontSize(15)
              .fontColor($r('sys.color.font_secondary'))
              .lineHeight(24)
              .width('100%')
              .textAlign(TextAlign.Start)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          // 左右留白放在内容 Column 上，与 letterScreen 读信页一致。
          .padding({ left: 16, right: 16 })
        }
      }, (place: DiscoverPlaceView | undefined): string => place ? this.detailContentKey(place) : 'no_place')
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    .clip(true)
    .contentStartOffset(TITLE_LIST_START_OFFSET + this.statusBarHeight)
    // 全屏覆盖层下悬浮底栏不可见，底部只让开手势指示区。
    .contentEndOffset(32)
    .scrollBar(BarState.Off)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  /** 详情浮层整体：与标签页同一沉浸配方（BlurredTitlePage 渐变模糊标题栏）。 */
  @Builder
  detailScreen() {
    BlurredTitlePage({
      scrollers: [this.detailScroller],
      titleTopInset: this.statusBarHeight,
      titleContent: (): void => this.detailTitleBar(),
      pageContent: (): void => this.detailPage()
    })
  }

  build() {
    BlurredTitlePage({
      scrollers: this.columnScrollers,
      titleContent: (): void => this.columnTitles(),
      pageContent: (): void => this.columnPager()
    })
    .bindContentCover($$this.detailVisible, this.detailScreen(), {
      modalTransition: ModalTransition.DEFAULT,
      onWillDismiss: (): void => { this.closeDetail(); },
      onDisappear: (): void => { if (!this.detailVisible) { this.detailPlace = undefined; } }
    })
  }
}