import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { common } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { BasicPrefetcher, SymbolGlyphModifier, uiMaterial } from '@kit.ArkUI';
import { BlurredTitlePage, CONTENT_MAX_WIDTH, PAGE_SIDE_PADDING, TITLE_LIST_START_OFFSET } from '../components/BlurredTitlePage';
import { GlassCapsule } from '../components/GlassCapsule';
import { ScrollableTitleTabs, TitlePageTabs, TAB_PAGE_ANIMATION_DURATION } from '../components/TitlePageTabs';
import {
  TravelPhoto, PhotoGroup, TravelDeleteOutcome, ImportOutcome, ImportPickerPreset, PhotoImportTarget,
  PHOTO_DIM_TIME, PHOTO_DIM_PLACE, PHOTO_DIM_THEME, importFromUris, loadPhotos, savePhotos, removePhotos,
  showImportResult, requestMediaLocationPermission, discardImportedPhotos, buildImportPickerPreset,
  resolveImportSelection, formatDateSec
} from '../common/TravelLibrary';
import {
  PLACE_GROUP_OTHER, PLACE_GROUP_UNKNOWN, PlaceCityTarget, photoGroupA11yName, photoGroupKey,
  photoGroupTitle, placeDistrictLabel, resolveCustomImportTargets, resolvePhotoGroups,
  districtGroups, validPlaceInput, visibleGroupPhotos, reclassifyPhotos,
  themeImportLevel, themeParentLevel, themeLeafLabel, themeInputName,
  resolvePlaceCityTargets, resolvePlaceFallbackTargets, themeBasisTitle,
  PhotoFilterTarget, resolveFilterTargetPhotos, resolveTimeFilterYears, resolveTimeFilterMonths,
  resolveTimeFilterDays, isTimeFilterYearRow, resolvePlaceFilterCities, resolvePlaceFilterFallbacks,
  placeFilterDistrictGroups, resolveThemeFilterTargets, themeFilterLevel
} from '../common/PhotoGrouping';
import {
  syncTripTargets, THEME_BASIS_TRIP, THEME_BASIS_CITY, THEME_BASIS_HOLIDAY, THEME_BASIS_CUSTOM
} from '../common/ThemeRules';
import { PhotoGroupDataSource } from '../common/PhotoGroupDataSource';
import {
  CustomImportTargetDataSource, PlaceCityRow, PlaceCityRowDataSource,
  PLACE_CITY_ROW_KIND_CITY, PLACE_CITY_ROW_KIND_FALLBACK
} from '../common/CustomImportTargetDataSource';
import { PhotoCard } from '../components/PhotoCard';
import { PhotoPreview } from '../components/PhotoPreview';
import { KEY_DEFAULT_TITLE, DEFAULT_TITLE_INDEX, titleIndexFromKey } from '../common/DefaultTitle';
import {
  DEFAULT_PREVIEW_LONG_TAKE, KEY_PREVIEW_BACKDROP, KEY_PREVIEW_LONG_TAKE
} from '../common/PreviewBackdrop';
import { fullScreenFadeTransition } from '../common/TransitionTiming';
import {
  currentConfirmDialogMaterial, DEFAULT_SHEET_STYLE, KEY_SHEET_STYLE, normalizeSheetStyle, popupMaterial
} from '../common/SheetMaterial';
import { immersiveCapsuleMaterial } from '../common/ImmersiveMaterial';
import { PhotoPreloader } from '../common/PhotoPreloader';
import { KEY_SHARE_IMPORT_TICK, takePendingSharedImportUris, requeueSharedImportUris } from '../common/ShareImport';
import { isHomeImportShareHintShown, markHomeImportShareHintShown } from '../common/ImportShareHint';
import { shareAppIntro } from '../common/AppShare';

const CARD_GAP: number = 12;
const PREVIEW_TRANSITION_MS: number = 350;
const PHOTO_GRID_COLUMNS: number = 3;
const PHOTO_GRID_GAP: number = 8;
const HEADER_ICON_SIZE: number = 20;
const PHOTO_SELECTION_SIZE: number = 16;
const PHOTO_SELECTION_INSET: number = 5;
const LOCATION_DIMENSION_INDEX: number = 1;
const DELETE_BATCH_LIMIT: number = 50;
// 地点、主题各层级共用同一高度，键盘弹出时由系统压缩可滚动区域。
const IMPORT_SHEET_HEIGHT: string = '90%';
const RESTORE_AUTOMATIC: number = -2;
const SHARED_IMPORT_AUTO: number = -3;
const SHARED_IMPORT_CUSTOM: number = -4;
const CUSTOM_IMPORT_INPUT_CITY: number = 1;
const CUSTOM_IMPORT_INPUT_DISTRICT: number = 2;
const CUSTOM_IMPORT_INPUT_THEME: number = 3;
const CUSTOM_IMPORT_NAME_MAX_LENGTH: number = 20;
// 滑动多选：横向位移超过此阈值且大于纵向位移才判定为滑动（vp）；未超过视为点按，走列表命中逻辑。
const SLIDE_SELECT_THRESHOLD: number = 12;

/** 主题下同一照片可能出现多次，保留命中的分组。 */
interface PhotoHit {
  photo: TravelPhoto;
  gridId: string;
}
// 分享临时目录名（tempDir 下，系统清理）；照片从这里换共享 URI 供接收应用读取。
const SHARE_TMP_DIR: string = 'share_tmp';

@Component
export struct HomePage {
  @Prop bottomInset: number = 0;
  @Consume navigationIndicatorHeight: number;
  @Prop @Watch('scrollToTop') scrollTopRequest: number = 0;
  @Link @Watch('onMultiSelectingChange') multiSelecting: boolean;
  @StorageLink(KEY_DEFAULT_TITLE) defaultTitleKey: string = 'place';
  @StorageLink(KEY_PREVIEW_LONG_TAKE) previewLongTake: boolean = DEFAULT_PREVIEW_LONG_TAKE;
  @StorageLink(KEY_SHEET_STYLE) popupStyleKey: string = DEFAULT_SHEET_STYLE;
  /** 系统分享图片信号 tick（EntryAbility 解析 want 后递增）：首页消费待导入 URI。 */
  @StorageLink(KEY_SHARE_IMPORT_TICK) @Watch('onShareImportTickChange') shareImportTick: number = 0;
  private sharedImportRetryTimer: number = -1;
  @State private dimension: number = DEFAULT_TITLE_INDEX;
  @State private travelPhotos: TravelPhoto[] = [];
  @State private selectedPhotoIds: Set<string> = new Set<string>();
  /** 数据重载代次：仅导入/删除等刷新数据时递增并写入 LazyForEach 组 key，强制重建分组节点。 */
  @State private dataRevision: number = 0;
  @State private selectable: Map<number, TravelPhoto[]> = new Map<number, TravelPhoto[]>();
  @State private highlightedIds: Set<string> = new Set<string>();
  private focusTimer: number = -1;
  private highlightTimer: number = -1;
  @State private reclassifyIds: string[] = [];
  private pendingAutomatic: boolean = false;
  private loadingPhotos: Promise<void> | undefined = undefined;
  @State private importingPhotos: boolean = false;
  @State private deletingPhotos: boolean = false;
  @State private customImportSheetVisible: boolean = false;
  /** 图库分享导入：待处理的分享 URI 批次，以及方式选择和自定义导入流程状态。 */
  private sharedImportBatch: string[] = [];
  @State private sharedImportBatchCount: number = 0;
  @State private customImportSharing: boolean = false;
  @State private customImportShareChoice: boolean = false;
  private pendingSharedAutomatic: boolean = false;
  private pendingSharedDatePick: boolean = false;
  private customImportDatePicking: boolean = false;
  /** 当前半模态是否由「自定义筛选」打开：目标仅从已有分组中选择，选中后筛选照片。 */
  @State private customImportFiltering: boolean = false;
  /** 自定义导入面板当前阶段：-1 选择归类方式；1 地点分组；2 主题分组（时间走系统日期选择器）。 */
  @State private customImportStage: number = -1;
  /** 时间筛选层级：年份与月份；均为空显示年份，月份为空显示所选年份的月份，否则显示日期。 */
  @State private customImportTimeYear: string = '';
  @State private customImportTimeMonth: string = '';
  /** 自定义导入目标搜索关键词：过滤内置全量地点/主题分组，不改变已有分组。 */
  @State private customImportQuery: string = '';
  /** 当前搜索条件下可选目标数量，0 时显示无匹配提示。 */
  @State private customImportTargetCount: number = 0;
  private customImportAllTargets: PhotoGroup[] = [];
  private customImportDataSource: CustomImportTargetDataSource = new CustomImportTargetDataSource();
  private customImportScroller: Scroller = new Scroller();
  /** 地点一级城市：空串表示城市列表，非空表示该城市的区县列表。 */
  @State private customImportPlaceCity: string = '';
  /** 主题的依据、城市或年份，以及当前会话中可全局检索的完整目标。 */
  @State private themeBasis: string = '';
  @State private themeParent: string = '';
  private themeTargets: PhotoGroup[] = [];
  /** 自定义名称输入模式：0 关闭；1 城市；2 区县；3 当前主题层级。 */
  @State private customImportCustomMode: number = 0;
  @State private customImportCustomDraft: string = '';
  @State private tripStartDate: string = '';
  @State private tripEndDate: string = '';
  /** 城市一级界面当前匹配到的城市数（0 且有关键词时显示无匹配）。 */
  @State private customImportPlaceCityCount: number = 0;
  /** 城市一级列表实际行数（匹配城市 + 其他/未标注兜底）。 */
  @State private customImportPlaceRowCount: number = 0;
  private customImportPlaceCities: PlaceCityTarget[] = [];
  private customImportFallbackTargets: PhotoGroup[] = [];
  private customImportPlaceRowDataSource: PlaceCityRowDataSource = new PlaceCityRowDataSource();
  private customImportPlaceScroller: Scroller = new Scroller();
  private pendingCustomTarget: PhotoImportTarget | undefined = undefined;
  private customImportMaterialCache: uiMaterial.Material | undefined = undefined;
  private customImportMaterialCacheKey: string = '';
  /** 当前生效的首页筛选（会话内有效）：按目标分组解析出的照片 ID 集合。 */
  @State private customFilterActive: boolean = false;
  @State private customFilterDimension: number = -1;
  @State private customFilterName: string = '';
  @State private customFilterBasisId: string = '';
  @State private customFilterLabel: string = '';
  private customFilterPhotoIds: Set<string> = new Set<string>();
  private libraryScrollers: Scroller[] = [new Scroller(), new Scroller(), new Scroller()];
  private titleLabels: ResourceStr[] = [
    $r('app.string.time_photo_dim_time'), $r('app.string.time_photo_dim_place'), $r('app.string.time_photo_dim_theme')
  ];
  private pageTabsController: TabsController = new TabsController();
  private photoGroupDataSources: PhotoGroupDataSource[] = [
    new PhotoGroupDataSource(),
    new PhotoGroupDataSource(),
    new PhotoGroupDataSource()
  ];
  // 首次布局前按每屏 7 行估算，布局完成后按视口更新。
  private leadingPhotoCount: number = 2 * 7 * PHOTO_GRID_COLUMNS;
  private prefetchers: BasicPrefetcher[] = [
    new BasicPrefetcher(this.photoGroupDataSources[0]),
    new BasicPrefetcher(this.photoGroupDataSources[1]),
    new BasicPrefetcher(this.photoGroupDataSources[2])
  ];
  @State private mainIndex: number = DEFAULT_TITLE_INDEX;
  // 滑动多选会话状态（仅多选态生效）。
  private slideSelecting: boolean = false;
  private slideSelectLastId: string = '';
  private slideSelectTargetValue: boolean = true;
  // 触摸起点（窗口坐标）：Move 累计超过阈值才判定为滑动多选，避免与点按单选混淆。
  private slideTouchActive: boolean = false;
  private slideStartX: number = 0;
  private slideStartY: number = 0;
  private slideDirectionLocked: boolean = false;
  // 本次触摸是否已产生拖动（超过阈值）——用于区分点按与列表滚动/滑动，避免滑动误触打开预览。
  private slideTapMoved: boolean = false;
  // 对齐官方 shareTransition/template7，只有正在展开或收回的一对图片绑定同一个 ID。
  // 覆盖层留到收回结束才卸载，反向点击复用同一个窗口和图片节点。
  @State private previewVisible: boolean = false;
  @State private previewExpanded: boolean = false;
  @State private previewPhotos: TravelPhoto[] = [];
  @State private previewIndex: number = 0;
  @State private previewGeometryId: string = '';
  private previewRatio: number = 1;
  private previewKeys: string[] = [];
  private currentPreviewKey: string = '';
  @State private decodedPreviewKey: string = '';
  private pendingPreviewKey: string = '';
  private previewMotion: number = 0;

  private scrollToTop(): void {
    const source = this.photoGroupDataSources[this.dimension];
    source.cancelPrefetches();
    PhotoPreloader.getInstance().prioritize(source.leadingPhotos(this.leadingPhotoCount));
    const scroller: Scroller = this.libraryScrollers[this.dimension];
    scroller.scrollTo({ xOffset: 0, yOffset: -TITLE_LIST_START_OFFSET, animation: true });
  }

  aboutToAppear(): void {
    // 应用「默认打开标题栏」设置：首页初始落在所选影像库维度
    this.mainIndex = titleIndexFromKey(this.defaultTitleKey);
    this.dimension = this.mainIndex;
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as
      common.UIAbilityContext | undefined;
    if (ctx) {
      this.loadingPhotos = loadPhotos(ctx).then((list: TravelPhoto[]): void => {
        this.travelPhotos = list;
        this.refreshAllDataSources();
      });
    }
    // 冷启动/引导页结束后读取分享启动携带的图片 URI，避免只在 tick 变化时消费而漏掉。
    this.consumeSharedImportUris();
  }

  aboutToDisappear(): void {
    // 分享批次还在等待选择导入方式或目标时，放回全局队列，首页重新出现后继续提示。
    if (this.sharedImportBatch.length > 0) {
      requeueSharedImportUris(this.sharedImportBatch);
      this.clearSharedImportState();
      this.customImportSheetVisible = false;
      this.customImportStage = -1;
      this.resetCustomImportTargets();
    }
    this.clearImportFocus();
    this.photoGroupDataSources.forEach((source: PhotoGroupDataSource) => source.cancelPrefetches());
    this.pendingPreviewKey = '';
    this.previewMotion++;
    if (this.sharedImportRetryTimer !== -1) {
      clearTimeout(this.sharedImportRetryTimer);
      this.sharedImportRetryTimer = -1;
    }
  }

  private onShareImportTickChange(): void {
    this.consumeSharedImportUris();
  }

  private consumeSharedImportUris(): void {
    const uris: string[] = takePendingSharedImportUris();
    if (uris.length === 0) {
      return;
    }
    if (this.importingPhotos || this.deletingPhotos || this.pendingSharedAutomatic ||
      this.pendingCustomTarget !== undefined) {
      // 正在导入/删除或刚选定目标、刚选择自动导入时，先放回队列，等当前操作开始后再消费。
      requeueSharedImportUris(uris);
      this.scheduleConsumeSharedImportUris();
      return;
    }
    if (this.customImportSharing && this.sharedImportBatch.length > 0) {
      // 分享导入面板打开期间再次收到分享：并入同一批次，统一按本次选择的方式导入。
      this.sharedImportBatch = this.sharedImportBatch.concat(uris);
      this.sharedImportBatchCount = this.sharedImportBatch.length;
      return;
    }
    if (this.customImportSheetVisible || this.customImportDatePicking) {
      // 其他导入/筛选/日期选择正在使用半模态时，延后展示分享导入方式选择。
      requeueSharedImportUris(uris);
      this.scheduleConsumeSharedImportUris();
      return;
    }
    this.sharedImportBatch = uris.slice();
    this.sharedImportBatchCount = uris.length;
    this.openSharedImportChoice();
  }

  private scheduleConsumeSharedImportUris(): void {
    if (this.sharedImportRetryTimer !== -1) {
      return;
    }
    this.sharedImportRetryTimer = setTimeout(() => {
      this.sharedImportRetryTimer = -1;
      this.consumeSharedImportUris();
    }, 300);
  }

  private prepareSharedImportView(): void {
    // 收起可能残留的预览/多选态，确保导入方式选择或导入结果能直接在首页看到。
    if (this.previewVisible) {
      this.previewMotion++;
      this.previewGeometryId = '';
      this.previewExpanded = false;
      this.previewVisible = false;
    }
    if (this.multiSelecting) {
      this.multiSelecting = false;
    }
  }

  private openSharedImportChoice(): void {
    this.reclassifyIds = [];
    this.pendingAutomatic = false;
    this.customImportFiltering = false;
    this.customImportSharing = true;
    this.customImportShareChoice = true;
    this.customImportStage = -1;
    this.resetCustomImportTargets();
    this.pendingCustomTarget = undefined;
    this.pendingSharedAutomatic = false;
    this.pendingSharedDatePick = false;
    this.prepareSharedImportView();
    this.customImportSheetVisible = true;
  }

  private clearSharedImportState(): void {
    this.sharedImportBatch = [];
    this.sharedImportBatchCount = 0;
    this.customImportSharing = false;
    this.customImportShareChoice = false;
    this.pendingSharedAutomatic = false;
    this.pendingSharedDatePick = false;
  }

  /** 取得当前分享批次后开始导入；调用前已确定自动分组或自定义目标。 */
  private startSharedImport(target?: PhotoImportTarget): void {
    const uris: string[] = this.sharedImportBatch.slice();
    this.clearSharedImportState();
    if (uris.length === 0) {
      return;
    }
    void this.importSharedUris(uris, target);
  }

  /** 导入系统分享进来的图片 URI：走既有去重/EXIF/持久化流程并提示汇总。 */
  private async importSharedUris(uris: string[], target?: PhotoImportTarget): Promise<void> {
    if (uris.length === 0) {
      return;
    }
    this.importingPhotos = true;
    try {
      const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as
        common.UIAbilityContext | undefined;
      if (!ctx) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_failed') });
        return;
      }
      this.prepareSharedImportView();
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_in_progress') });
      await this.loadingPhotos;
      const current: TravelPhoto[] = await loadPhotos(ctx, true);
      const selection = resolveImportSelection(uris, current, []);
      if (selection.newUris.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_all_duplicates') });
        return;
      }
      const mediaLocationGranted: boolean = await requestMediaLocationPermission(ctx);
      await this.importUris(ctx, selection.newUris, false, !mediaLocationGranted, target, selection.duplicates);
    } catch {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_failed') });
    } finally {
      this.importingPhotos = false;
    }
  }

  /**
   * 刷新三个维度的照片分组数据源，通知 LazyForEach 重新加载。
   */
  private refreshAllDataSources(): void {
    this.clearImportFocus();
    this.refreshCustomFilterPhotoIds();
    this.dataRevision++;
    const selectable = new Map<number, TravelPhoto[]>();
    for (let dim = 0; dim < 3; dim++) {
      const groups = this.groups(dim);
      selectable.set(dim, visibleGroupPhotos(groups));
      this.photoGroupDataSources[dim].notifyDataReload(groups);
    }
    this.selectable = selectable;
    this.pinLeadingPhotos();
  }

  /** 当前筛选条件对应的照片 ID；删除等数据变化后重新解析，避免沿用旧集合。 */
  private refreshCustomFilterPhotoIds(): void {
    const ids: Set<string> = new Set<string>();
    if (this.customFilterActive) {
      const target: PhotoFilterTarget = {
        dimension: this.customFilterDimension, name: this.customFilterName, basisId: this.customFilterBasisId
      };
      for (const photo of resolveFilterTargetPhotos(this.travelPhotos, target)) ids.add(photo.id);
    }
    this.customFilterPhotoIds = ids;
  }

  private resetCustomFilterState(): void {
    this.customFilterActive = false;
    this.customFilterDimension = -1;
    this.customFilterName = '';
    this.customFilterBasisId = '';
    this.customFilterLabel = '';
    this.customFilterPhotoIds = new Set<string>();
  }

  private customFilterTargetLabel(target: PhotoImportTarget): string {
    if (target.dimension === PHOTO_DIM_PLACE) {
      const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as
        common.UIAbilityContext | undefined;
      if (ctx !== undefined && target.name === PLACE_GROUP_OTHER) {
        return ctx.resourceManager.getStringSync($r('app.string.home_place_other').id);
      }
      if (ctx !== undefined && target.name === PLACE_GROUP_UNKNOWN) {
        return ctx.resourceManager.getStringSync($r('app.string.home_place_unknown').id);
      }
    }
    return target.name;
  }

  /** 筛选面板收起后按已有分组解析照片并生效；目标已被删除或不存在时保留原筛选。 */
  private applyCustomFilter(target: PhotoImportTarget): void {
    const matched: TravelPhoto[] = resolveFilterTargetPhotos(this.travelPhotos, target);
    if (matched.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_custom_filter_no_match') });
      return;
    }
    this.customFilterActive = true;
    this.customFilterDimension = target.dimension;
    this.customFilterName = target.name;
    this.customFilterBasisId = target.basisId;
    this.customFilterLabel = this.customFilterTargetLabel(target);
    this.goToTab(target.dimension);
    this.refreshAllDataSources();
    this.getUIContext().getPromptAction().showToast({
      message: $r('app.string.home_custom_filter_applied', this.customFilterLabel)
    });
  }

  private clearCustomFilter(): void {
    if (!this.customFilterActive) return;
    this.resetCustomFilterState();
    this.refreshAllDataSources();
    this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_custom_filter_cleared') });
  }

  private clearImportFocus(): void {
    clearTimeout(this.focusTimer);
    clearTimeout(this.highlightTimer);
    this.focusTimer = -1;
    this.highlightTimer = -1;
    this.highlightedIds = new Set<string>();
  }

  /** 切页与数据刷新完成后定位首个命中分组，再将大组内的目标行移入视口。 */
  private focusImported(dim: number, ids: Set<string>): void {
    const switched = this.dimension !== dim;
    this.goToTab(dim);
    const source = this.photoGroupDataSources[dim];
    this.focusTimer = setTimeout(() => {
      if (this.dimension !== dim) return;
      for (let index = 0; index < source.totalCount(); index++) {
        const group = source.getData(index);
        const position = group.photos.findIndex((photo: TravelPhoto): boolean => ids.has(photo.id));
        if (position < 0) continue;
        const scroller = this.libraryScrollers[dim];
        try {
          scroller.scrollToIndex(index, false, ScrollAlign.START);
        } catch {
          return;
        }
        this.highlightedIds = ids;
        this.highlightTimer = setTimeout(() => this.clearImportFocus(), 2200);
        const row = Math.floor(position / PHOTO_GRID_COLUMNS);
        if (row > 0) {
          this.focusTimer = setTimeout(() => {
            if (this.dimension !== dim) return;
            try {
              const ui = this.getUIContext();
              const rect = ui.getComponentUtils().getRectangleById(this.gridDomId(dim, group));
              const list = ui.getComponentUtils().getRectangleById('home-library-' + dim);
              const pitch = (ui.px2vp(rect.size.width) + PHOTO_GRID_GAP) / PHOTO_GRID_COLUMNS;
              const top = ui.px2vp(rect.windowOffset.y - list.windowOffset.y) + row * pitch;
              if (rect.size.width > 0 && list.size.height > 0 &&
                top + pitch > ui.px2vp(list.size.height) - this.bottomInset) {
                scroller.scrollBy(0, top - TITLE_LIST_START_OFFSET);
              }
            } catch {
              // 页面离开时网格可能已经卸载。
            }
          }, 64);
        }
        return;
      }
    }, switched ? TAB_PAGE_ANIMATION_DURATION + 64 : 64);
  }

  private pinLeadingPhotos(): void {
    const leading = this.photoGroupDataSources[this.dimension].leadingPhotos(this.leadingPhotoCount);
    for (let dim = 0; dim < this.photoGroupDataSources.length; dim++) {
      if (dim !== this.dimension) {
        leading.push(...this.photoGroupDataSources[dim].leadingPhotos(this.leadingPhotoCount));
      }
    }
    PhotoPreloader.getInstance().pinLeading(leading);
  }

  private updatePhotoViewport(area: Area): void {
    const width = Number(area.width) - 2 * PAGE_SIDE_PADDING;
    const height = Number(area.height);
    if (!(width > 0 && height > 0)) return;
    const rowHeight = (width + PHOTO_GRID_GAP) / PHOTO_GRID_COLUMNS;
    // 依据实际卡片行高估算两屏，上限 16 行，给滚动和写信面板留出 LRU 空间。
    const count = Math.min(16, Math.ceil(2 * height / rowHeight)) * PHOTO_GRID_COLUMNS;
    if (count !== this.leadingPhotoCount) {
      this.leadingPhotoCount = count;
      this.pinLeadingPhotos();
    }
  }

  private async importPhotos(): Promise<void> {
    if (this.importingPhotos || this.deletingPhotos) {
      return;
    }
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as
      common.UIAbilityContext | undefined;
    if (ctx && !isHomeImportShareHintShown(ctx)) {
      markHomeImportShareHintShown(ctx);
      this.getUIContext().showAlertDialog({
        title: $r('app.string.home_import_share_hint_title'),
        message: $r('app.string.home_import_share_hint_message'),
        systemMaterial: currentConfirmDialogMaterial(),
        primaryButton: { value: $r('app.string.time_cancel'), action: (): void => {} },
        secondaryButton: {
          value: $r('app.string.home_import_share_hint_continue'),
          action: (): void => {
            this.openImportPicker();
          }
        }
      });
      return;
    }
    await this.openImportPicker();
  }

  private chooseCustomImportDimension(reclassify: boolean = false): void {
    if (this.importingPhotos || this.deletingPhotos) return;
    if (reclassify && this.selectedPhotoIds.size === 0) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_reclassify_empty') });
      return;
    }
    this.reclassifyIds = reclassify ? this.topSelectedPhotoIds(this.selectedPhotoIds.size) : [];
    this.pendingAutomatic = false;
    this.customImportFiltering = false;
    this.customImportSharing = false;
    this.customImportShareChoice = false;
    this.pendingSharedAutomatic = false;
    this.pendingSharedDatePick = false;
    this.customImportStage = -1;
    this.resetCustomImportTargets();
    this.pendingCustomTarget = undefined;
    this.customImportSheetVisible = true;
  }

  /** 「更多 → 自定义筛选」入口：复用自定义导入的面板与浏览，但只读已有分组。 */
  private openCustomFilter(): void {
    if (this.importingPhotos || this.deletingPhotos) return;
    this.reclassifyIds = [];
    this.pendingAutomatic = false;
    this.customImportFiltering = true;
    this.customImportSharing = false;
    this.customImportShareChoice = false;
    this.pendingSharedAutomatic = false;
    this.pendingSharedDatePick = false;
    this.customImportStage = -1;
    this.resetCustomImportTargets();
    this.pendingCustomTarget = undefined;
    this.customImportSheetVisible = true;
  }

  private chooseCustomImportOption(dimension: number): void {
    if (!this.customImportSheetVisible) return;
    if (this.customImportShareChoice) {
      if (dimension === SHARED_IMPORT_AUTO) {
        this.pendingSharedAutomatic = true;
        this.customImportSheetVisible = false;
      } else if (dimension === SHARED_IMPORT_CUSTOM) {
        this.customImportShareChoice = false;
        this.customImportStage = -1;
      }
      return;
    }
    if (dimension === RESTORE_AUTOMATIC) {
      this.pendingAutomatic = true;
      this.customImportSheetVisible = false;
      return;
    }
    if (dimension === PHOTO_DIM_TIME && !this.customImportFiltering) {
      if (this.customImportSharing) {
        this.pendingSharedDatePick = true;
      }
      // 不等待半模态收起动画结束：同步关闭面板并直接拉起日期选择器，避免两段系统动画串行等待。
      this.customImportSheetVisible = false;
      this.chooseCustomImportDate(this.reclassifyIds.slice());
      return;
    }
    this.customImportQuery = '';
    this.customImportStage = dimension;
    this.customImportPlaceCity = '';
    this.customImportCustomMode = 0;
    this.customImportCustomDraft = '';
    this.customImportTimeYear = '';
    this.customImportTimeMonth = '';
    this.refreshCustomImportTargets();
  }

  /** 目标列表 = 规则内置全量地点/主题分组 + 已有分组；地点按城市/区县两级解析。 */
  private refreshCustomImportTargets(): void {
    if (this.customImportStage < 0) {
      this.resetCustomImportTargets();
      return;
    }
    if (this.customImportStage === PHOTO_DIM_PLACE) {
      this.refreshPlaceImportTargets();
      return;
    }
    if (this.customImportStage === PHOTO_DIM_TIME) {
      if (this.customImportFiltering) this.showTimeFilterLevel();
      return;
    }
    this.themeTargets = this.customImportFiltering ?
      resolveThemeFilterTargets(this.travelPhotos) :
      resolveCustomImportTargets(this.travelPhotos, PHOTO_DIM_THEME);
    this.showThemeLevel('', '');
  }

  /** 时间筛选：年 → 月 → 日逐级浏览；年/月只作导航，日和非日期既有分组才是筛选条件。 */
  private showTimeFilterLevel(): void {
    this.customImportQuery = '';
    this.cancelCustomImportInput();
    if (this.customImportTimeYear === '') {
      this.customImportAllTargets = resolveTimeFilterYears(this.travelPhotos);
    } else if (this.customImportTimeMonth === '') {
      this.customImportAllTargets = resolveTimeFilterMonths(this.travelPhotos, this.customImportTimeYear);
    } else {
      this.customImportAllTargets = resolveTimeFilterDays(this.travelPhotos,
        this.customImportTimeYear, this.customImportTimeMonth);
    }
    this.applyCustomImportFilter();
  }

  private showThemeLevel(basis: string, parent: string): void {
    this.themeBasis = basis;
    this.themeParent = parent;
    this.customImportQuery = '';
    this.cancelCustomImportInput();
    this.customImportAllTargets = this.customImportFiltering ?
      themeFilterLevel(this.themeTargets, basis, parent) :
      themeImportLevel(this.themeTargets, basis, parent);
    this.applyCustomImportFilter();
  }

  private backToThemeLevel(): void {
    this.showThemeLevel(this.themeParent === '' ? '' : this.themeBasis, '');
  }

  /** 系统返回：地点/主题子级逐级回上一级，自定义名称输入先回到原列表；根级返回 false 交给弹窗关闭。 */
  private handleCustomImportBack(): boolean {
    if (!this.customImportSheetVisible || this.customImportStage < 0) {
      return false;
    }
    if (this.customImportCustomMode !== 0) {
      this.cancelCustomImportInput();
      return true;
    }
    if (this.customImportStage === PHOTO_DIM_TIME) {
      if (this.customImportTimeMonth !== '') {
        this.customImportTimeMonth = '';
        this.showTimeFilterLevel();
      } else if (this.customImportTimeYear !== '') {
        this.customImportTimeYear = '';
        this.showTimeFilterLevel();
      } else {
        this.returnToCustomImportDimensions();
      }
      return true;
    }
    if (this.customImportStage === PHOTO_DIM_PLACE) {
      if (this.customImportPlaceCity.length > 0) {
        this.backToPlaceCities();
      } else {
        this.returnToCustomImportDimensions();
      }
      return true;
    }
    if (this.customImportStage === PHOTO_DIM_THEME) {
      if (this.themeBasis === '') {
        this.returnToCustomImportDimensions();
      } else {
        this.backToThemeLevel();
      }
      return true;
    }
    return false;
  }

  /** 回到自定义导入维度选择页（收起当前目标层级，保留重新归类上下文）。 */
  private returnToCustomImportDimensions(): void {
    this.customImportStage = -1;
    this.resetCustomImportTargets();
    this.pendingCustomTarget = undefined;
  }

  private isThemeSearch(): boolean {
    return this.customImportStage === PHOTO_DIM_THEME && this.themeBasis === '' &&
      this.customImportQuery.trim().length > 0;
  }

  private chooseGroupRow(group: PhotoGroup): void {
    if (this.customImportStage === PHOTO_DIM_TIME) {
      this.chooseTimeFilterRow(group);
      return;
    }
    if (this.customImportStage === PHOTO_DIM_THEME && !this.isThemeSearch()) {
      if (this.themeBasis === '') {
        this.showThemeLevel(group.basisId, '');
        return;
      }
      if (themeParentLevel(this.themeBasis, this.themeParent)) {
        this.showThemeLevel(this.themeBasis, group.name);
        return;
      }
    }
    this.selectCustomImportTarget(this.customImportStage, group);
  }

  private chooseTimeFilterRow(group: PhotoGroup): void {
    if (this.customImportTimeYear === '') {
      if (isTimeFilterYearRow(group.name)) {
        this.customImportTimeYear = group.name;
        this.customImportTimeMonth = '';
        this.showTimeFilterLevel();
      } else {
        this.selectCustomImportTarget(PHOTO_DIM_TIME, group);
      }
      return;
    }
    if (this.customImportTimeMonth === '') {
      this.customImportTimeMonth = group.name;
      this.showTimeFilterLevel();
      return;
    }
    this.selectCustomImportTarget(PHOTO_DIM_TIME, group);
  }

  /** 地点目标刷新：城市为空时加载一级城市列表；否则加载所选城市的二级区县列表。 */
  private refreshPlaceImportTargets(): void {
    this.customImportPlaceCities = this.customImportFiltering ?
      resolvePlaceFilterCities(this.travelPhotos) :
      resolvePlaceCityTargets(this.travelPhotos);
    this.customImportFallbackTargets = this.customImportFiltering ?
      resolvePlaceFilterFallbacks(this.travelPhotos) :
      resolvePlaceFallbackTargets(this.travelPhotos);
    if (this.customImportPlaceCity.length === 0) {
      this.applyPlaceCityFilter();
      return;
    }
    this.customImportAllTargets = this.customImportFiltering ?
      placeFilterDistrictGroups(this.customImportPlaceCity, this.customImportPlaceCities) :
      districtGroups(this.customImportPlaceCity, this.customImportPlaceCities);
    this.applyCustomImportFilter();
  }

  /** 一级城市列表过滤：按城市名搜索；有关键词时不显示其他/未标注兜底，避免干扰搜索。 */
  private applyPlaceCityFilter(): void {
    const query: string = this.customImportQuery.trim().toLowerCase();
    const matched: PlaceCityTarget[] = query.length === 0 ? this.customImportPlaceCities :
      this.customImportPlaceCities.filter((city: PlaceCityTarget): boolean =>
        city.city.toLowerCase().includes(query));
    this.customImportPlaceCityCount = matched.length;
    const rows: PlaceCityRow[] = [];
    for (const city of matched) {
      rows.push(new PlaceCityRow(PLACE_CITY_ROW_KIND_CITY, city.city, city.photoCount));
    }
    if (query.length === 0) {
      for (const fallback of this.customImportFallbackTargets) {
        rows.push(new PlaceCityRow(PLACE_CITY_ROW_KIND_FALLBACK, fallback.name, fallback.photos.length));
      }
    }
    this.customImportPlaceRowCount = rows.length;
    this.customImportPlaceRowDataSource.setRows(rows);
  }

  private customImportSearchText(group: PhotoGroup, dimension: number,
    context: common.UIAbilityContext | undefined): string {
    if (dimension === PHOTO_DIM_PLACE) {
      const city: string = this.customImportPlaceCity;
      const district: string = placeDistrictLabel(city, group.name);
      const label = district === '' && context !== undefined ?
        context.resourceManager.getStringSync($r('app.string.home_custom_import_whole_city').id) : district;
      return (city + ' ' + label + ' ' + group.name).toLowerCase();
    }
    const name: string = photoGroupA11yName(group, dimension, context);
    if (dimension !== PHOTO_DIM_THEME) {
      return name.toLowerCase();
    }
    const title: ResourceStr = themeBasisTitle(group.basisId);
    let basis: string = '';
    if (typeof title === 'string') {
      basis = title;
    } else if (context !== undefined) {
      basis = context.resourceManager.getStringSync(title.id);
    }
    return (basis + ' ' + name).toLowerCase();
  }

  private applyCustomImportFilter(): void {
    if (this.customImportStage < 0) {
      return;
    }
    if (this.customImportStage === PHOTO_DIM_PLACE && this.customImportPlaceCity.length === 0) {
      this.applyPlaceCityFilter();
      return;
    }
    const dimension: number = this.customImportStage;
    const query: string = this.customImportQuery.trim().toLowerCase();
    const context: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as
      common.UIAbilityContext | undefined;
    // 主题首页搜索直接显示最终目标，不把导航节点当成可导入分组。
    const source = this.isThemeSearch() ? this.themeTargets : this.customImportAllTargets;
    let filtered: PhotoGroup[] = source;
    if (query.length > 0) {
      filtered = source.filter((group: PhotoGroup): boolean =>
        this.customImportSearchText(group, dimension, context).includes(query));
    }
    this.customImportTargetCount = filtered.length;
    this.customImportDataSource.setGroups(filtered);
  }

  private resetCustomImportTargets(): void {
    this.themeBasis = '';
    this.themeParent = '';
    this.themeTargets = [];
    this.customImportQuery = '';
    this.customImportAllTargets = [];
    this.customImportTargetCount = 0;
    this.customImportDataSource.setGroups([]);
    this.customImportPlaceCity = '';
    this.cancelCustomImportInput();
    this.customImportPlaceCityCount = 0;
    this.customImportPlaceRowCount = 0;
    this.customImportPlaceCities = [];
    this.customImportFallbackTargets = [];
    this.customImportPlaceRowDataSource.setRows([]);
    this.customImportTimeYear = '';
    this.customImportTimeMonth = '';
  }

  /** 进入城市二级界面；自定义新建城市不在已知城市列表中，按「全市」目标处理。 */
  private enterPlaceCity(city: string): void {
    this.customImportPlaceCity = city;
    this.customImportQuery = '';
    this.customImportCustomMode = 0;
    this.customImportCustomDraft = '';
    this.refreshPlaceImportTargets();
    try {
      this.customImportScroller.scrollToIndex(0);
    } catch {
      // 列表尚未挂载时忽略回到顶部。
    }
  }

  private backToPlaceCities(): void {
    this.customImportPlaceCity = '';
    this.customImportQuery = '';
    this.customImportCustomMode = 0;
    this.customImportCustomDraft = '';
    this.customImportAllTargets = [];
    this.customImportTargetCount = 0;
    this.customImportDataSource.setGroups([]);
    this.refreshPlaceImportTargets();
    try {
      this.customImportPlaceScroller.scrollToIndex(0);
    } catch {
      // 列表尚未挂载时忽略回到顶部。
    }
  }

  private openCustomImportInput(mode: number): void {
    this.customImportCustomMode = mode;
    this.customImportCustomDraft = '';
    this.tripStartDate = '';
    this.tripEndDate = '';
  }

  private cancelCustomImportInput(): void {
    this.openCustomImportInput(0);
  }

  private editingTrip(): boolean {
    return this.customImportCustomMode === CUSTOM_IMPORT_INPUT_THEME && this.themeBasis === THEME_BASIS_TRIP;
  }

  /** 日期字符串仅在本地日历中来回转换，避免按 UTC 解释后偏移一天。 */
  private chooseTripDate(starting: boolean): void {
    const current = starting ? this.tripStartDate : this.tripEndDate;
    const initial = current || (starting ? this.tripEndDate : this.tripStartDate);
    this.getUIContext().showDatePickerDialog({
      selected: initial ? new Date(initial + 'T12:00:00') : new Date(),
      start: !starting && this.tripStartDate ? new Date(this.tripStartDate + 'T00:00:00') : new Date(1900, 0, 1),
      end: new Date(2100, 11, 31),
      systemMaterial: popupMaterial(this.popupStyleKey),
      onDateAccept: (value: Date): void => {
        if (!this.editingTrip() || !this.customImportSheetVisible) return;
        const day = formatDateSec(value.getTime() / 1000);
        if (starting) {
          this.tripStartDate = day;
          if (this.tripEndDate && this.tripEndDate < day) this.tripEndDate = '';
        } else {
          this.tripEndDate = day;
        }
      }
    });
  }

  private confirmCustomImportInput(): void {
    if (!this.customImportSheetVisible || this.customImportCustomMode === 0) return;
    if (this.editingTrip() && (!this.tripStartDate || !this.tripEndDate || this.tripEndDate < this.tripStartDate)) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_theme_trip_dates_required') });
      return;
    }
    const name: string = this.customImportCustomDraft.trim();
    if (name.length === 0) {
      this.getUIContext().getPromptAction().showToast({
        message: $r('app.string.home_custom_import_custom_empty')
      });
      return;
    }
    if (this.customImportCustomMode === CUSTOM_IMPORT_INPUT_THEME) {
      const targetName = themeInputName(this.themeBasis, this.themeParent, name,
        this.tripStartDate, this.tripEndDate);
      if (!targetName) {
        this.getUIContext().getPromptAction().showToast({
          message: this.themeInputError()
        });
        return;
      }
      if (themeParentLevel(this.themeBasis, this.themeParent)) {
        this.showThemeLevel(this.themeBasis, targetName);
      } else {
        this.selectCustomImportTarget(PHOTO_DIM_THEME, {
          name: targetName, basisId: this.themeBasis, photos: [], showBasisHeader: false
        });
      }
      return;
    }
    const resources = this.getUIContext().getHostContext()?.resourceManager;
    if (!validPlaceInput(name) || name === resources?.getStringSync($r('app.string.home_place_unknown').id) ||
      name === resources?.getStringSync($r('app.string.home_place_other').id) ||
      name === resources?.getStringSync($r('app.string.home_custom_import_whole_city').id)) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_custom_import_invalid_name') });
      return;
    }
    const mode: number = this.customImportCustomMode;
    this.customImportCustomMode = 0;
    this.customImportCustomDraft = '';
    if (mode === CUSTOM_IMPORT_INPUT_CITY) {
      this.enterPlaceCity(name);
      return;
    }
    if (mode === CUSTOM_IMPORT_INPUT_DISTRICT) {
      const city: string = this.customImportPlaceCity;
      if (city.length === 0) {
        return;
      }
      this.selectCustomImportTarget(PHOTO_DIM_PLACE, {
        name: city + '·' + name,
        photos: [],
        basisId: '',
        showBasisHeader: false
      });
    }
  }

  private customImportCurrentListCount(): number {
    return this.customImportStage === PHOTO_DIM_PLACE && this.customImportPlaceCity.length === 0 ?
      this.customImportPlaceRowCount : this.customImportTargetCount;
  }

  private customImportCurrentScroller(): Scroller {
    return this.customImportStage === PHOTO_DIM_PLACE && this.customImportPlaceCity.length === 0 ?
      this.customImportPlaceScroller : this.customImportScroller;
  }

  private selectCustomImportTarget(dimension: number, group: PhotoGroup): void {
    if (!this.customImportSheetVisible) return;
    this.pendingCustomTarget = { dimension, name: group.name, basisId: group.basisId };
    this.customImportSheetVisible = false;
  }

  /** 收起后按本次入口分流，取消不写入，重新归类不打开相册。 */
  private onCustomImportSheetDisappear(): void {
    const wasFiltering: boolean = this.customImportFiltering;
    const wasSharing: boolean = this.customImportSharing;
    const autoShared: boolean = this.pendingSharedAutomatic;
    const sharedDatePick: boolean = this.pendingSharedDatePick;
    this.customImportFiltering = false;
    this.pendingSharedAutomatic = false;
    this.pendingSharedDatePick = false;
    this.customImportShareChoice = false;
    this.customImportStage = -1;
    this.resetCustomImportTargets();
    const target: PhotoImportTarget | undefined = this.pendingCustomTarget;
    this.pendingCustomTarget = undefined;
    if (wasFiltering) {
      this.customImportSharing = false;
      if (target !== undefined) this.applyCustomFilter(target);
      return;
    }
    if (wasSharing && sharedDatePick) {
      // 自定义时间由系统日期选择器继续完成，保留分享批次和分享流程状态。
      return;
    }
    if (wasSharing) {
      this.customImportSharing = false;
      if (autoShared) {
        this.startSharedImport();
      } else if (target !== undefined) {
        this.startSharedImport(target);
      } else {
        this.clearSharedImportState();
      }
      return;
    }
    const ids = this.reclassifyIds.slice();
    const automatic = this.pendingAutomatic;
    this.pendingAutomatic = false;
    this.reclassifyIds = [];
    if (automatic && ids.length > 0) {
      void this.applyClassification(ids);
    } else if (target !== undefined) {
      this.acceptCustomTarget(ids, target);
    }
  }

  private acceptCustomTarget(ids: string[], target: PhotoImportTarget): void {
    if (ids.length > 0) {
      void this.applyClassification(ids, target);
    } else if (this.customImportSharing) {
      this.startSharedImport(target);
    } else {
      void this.openImportPicker(target);
    }
  }

  private async applyClassification(ids: string[], target?: PhotoImportTarget): Promise<void> {
    if (this.importingPhotos || this.deletingPhotos || !this.multiSelecting ||
      ids.length !== this.selectedPhotoIds.size || !ids.every((id: string): boolean => this.selectedPhotoIds.has(id))) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_reclassify_changed') });
      return;
    }
    this.importingPhotos = true;
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const current = await loadPhotos(ctx, true);
      const selected = new Set<string>(ids);
      const next = reclassifyPhotos(current, selected, target);
      await savePhotos(ctx, next);
      this.multiSelecting = false;
      this.resetCustomFilterState();
      this.travelPhotos = next;
      this.refreshAllDataSources();
      this.focusImported(target?.dimension ?? PHOTO_DIM_TIME, selected);
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_reclassify_done', ids.length) });
    } catch {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_reclassify_failed') });
    } finally {
      this.importingPhotos = false;
    }
  }

  private chooseCustomImportDate(ids: string[]): void {
    let target: PhotoImportTarget | undefined;
    this.customImportDatePicking = true;
    this.getUIContext().showDatePickerDialog({
      selected: new Date(),
      start: new Date(1900, 0, 1),
      end: new Date(2100, 11, 31),
      systemMaterial: popupMaterial(this.popupStyleKey),
      onDateAccept: (date: Date): void => {
        target = { dimension: PHOTO_DIM_TIME, name: formatDateSec(date.getTime() / 1000), basisId: '' };
      },
      onDidDisappear: (): void => {
        this.customImportDatePicking = false;
        if (target !== undefined) {
          this.acceptCustomTarget(ids, target);
        } else if (this.customImportSharing) {
          this.clearSharedImportState();
        }
      }
    });
  }

  /** 半模态材质与胶囊/弹窗同源；bindSheet 每次渲染都会重算 options，缓存避免材质层抖动。 */
  private customImportSheetMaterial(): uiMaterial.Material {
    const style: string = normalizeSheetStyle(this.popupStyleKey);
    const key: string = `custom-import-${style}`;
    if (this.customImportMaterialCache === undefined || this.customImportMaterialCacheKey !== key) {
      this.customImportMaterialCache = immersiveCapsuleMaterial(style, undefined, false);
      this.customImportMaterialCacheKey = key;
    }
    return this.customImportMaterialCache;
  }

  private async openImportPicker(target?: PhotoImportTarget): Promise<void> {
    if (this.importingPhotos || this.deletingPhotos) {
      return;
    }
    this.importingPhotos = true;
    try {
      const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as
        common.UIAbilityContext | undefined;
      if (!ctx) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_failed') });
        return;
      }
      // 普通导入标记已导入项。自定义导入从空选开始，由用户明确选择本批照片。
      const existing: TravelPhoto[] = await loadPhotos(ctx, true);
      const preset: ImportPickerPreset = buildImportPickerPreset(target === undefined ? existing : []);
      const options: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = preset.maxSelectNumber;
      if (preset.uris.length > 0) {
        options.preselectedUris = preset.uris;
      }
      const result: photoAccessHelper.PhotoSelectResult = await new photoAccessHelper.PhotoViewPicker().select(options);
      if (result.photoUris.length === 0) {
        // 用户取消系统相册选择：静默返回，不误报「导入失败」。
        return;
      }
      // 预选照片会原样随 photoUris 返回：先过滤已记录 sourceUri 的项，只把新选择送进导入流程。
      const selection = resolveImportSelection(result.photoUris, existing, preset.uris);
      if (selection.newUris.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_all_duplicates') });
        return;
      }
      // 选好照片后再申请媒体位置权限，避免首次点导入就先弹权限框；拒绝不阻断导入，只在汇总中提示。
      const mediaLocationDenied: boolean = !(await requestMediaLocationPermission(ctx));
      await this.importUris(ctx, selection.newUris, true, mediaLocationDenied, target, selection.duplicates);
    } catch {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_failed') });
    } finally {
      this.importingPhotos = false;
    }
  }

  /**
   * 导入给定 uri 集合并合并结果：去重与失败清单由 importFromUris 给出。
   * showProgress 为 true 时先弹「正在导入…」轻提示；失败>0 弹汇总对话框可重试失败项；
   * 无失败时 toast 汇总（全部重复提示「所选照片均已导入」，有新增也提示汇总）。
   * mediaLocationDenied=true 时在汇总文案中提示「照片地点将显示为未标注地点」。
   */
  private async importUris(ctx: common.UIAbilityContext, uris: string[], showProgress: boolean,
    mediaLocationDenied: boolean = false, target?: PhotoImportTarget, skipped: number = 0): Promise<void> {
    if (showProgress) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_in_progress') });
    }
    await this.loadingPhotos;
    const current: TravelPhoto[] = await loadPhotos(ctx, true);
    const outcome: ImportOutcome = await importFromUris(ctx, uris, current);
    outcome.duplicates += skipped;
    const addedCount: number = outcome.added.length;
    if (addedCount > 0) {
      if (target !== undefined) {
        for (const photo of outcome.added) {
          photo.importTarget = target;
        }
      }
      const nextList: TravelPhoto[] = current.concat(outcome.added);
      try {
        // 先持久化成功，再更新内存状态；失败则清理本次新增沙箱副本，避免孤儿文件。
        syncTripTargets(current, nextList);
        await savePhotos(ctx, nextList);
      } catch {
        await discardImportedPhotos(outcome.added);
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_save_failed') });
        return;
      }
      // 新导入照片必须可见：有活动筛选时清除筛选，回到完整首页。
      this.resetCustomFilterState();
      this.travelPhotos = nextList;
      this.refreshAllDataSources();
      // 新导入的照片共用同一预解码队列，优先处理已固定的首屏。
      PhotoPreloader.getInstance().preload(outcome.added, 50);
      if (target !== undefined) this.multiSelecting = false;
      this.focusImported(target?.dimension ?? PHOTO_DIM_TIME,
        new Set<string>(outcome.added.map((photo: TravelPhoto): string => photo.id)));
    } else if (outcome.backfilledSourceUri) {
      // 重选旧照片回填了 sourceUri：无新增时也持久化，下次打开选择器可预选。
      try {
        await savePhotos(ctx, current);
      } catch {
        // 回填失败不影响本次重复提示，下次重选仍可再回填。
      }
    }
    showImportResult(this.getUIContext(), ctx, outcome, mediaLocationDenied, (failed: string[]): void => {
      this.retryFailedImports(failed, mediaLocationDenied, target);
    });
  }

  /** 重试上次导入失败的项并合并结果；重试中再次出现失败会再次弹出汇总对话框。 */
  private async retryFailedImports(uris: string[], denied: boolean, target?: PhotoImportTarget): Promise<void> {
    if (this.importingPhotos || this.deletingPhotos || uris.length === 0) {
      return;
    }
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as
      common.UIAbilityContext | undefined;
    if (!ctx) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_failed') });
      return;
    }
    this.importingPhotos = true;
    try {
      await this.importUris(ctx, uris, true, denied, target);
    } catch {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_failed') });
    } finally {
      this.importingPhotos = false;
    }
  }

  /** 按当前维度从上到下的视觉顺序（分组顺序 → 组内顺序，去重）取已选中的前 limit 个 ID。 */
  private topSelectedPhotoIds(limit: number): string[] {
    const result: string[] = [];
    for (const photo of this.photosForSelection(this.dimension)) {
      if (this.selectedPhotoIds.has(photo.id)) result.push(photo.id);
      if (result.length >= limit) break;
    }
    return result;
  }

  private onDeletePhotosAction(): void {
    const ids = this.topSelectedPhotoIds(DELETE_BATCH_LIMIT + 1);
    if (ids.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_delete_no_selection') });
      return;
    }
    if (ids.length > DELETE_BATCH_LIMIT) {
      // 超过单次删除上限：保留当前页从上到下的前 50 张选中，提示后让用户再次点删除确认。
      const topIds = ids.slice(0, DELETE_BATCH_LIMIT);
      this.selectedPhotoIds = new Set<string>(topIds);
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_delete_batch_limit') });
      return;
    }
    this.checkPhotoDeletion(ids);
  }

  // 首次预检和确认共用同一入口：信件附图已独立存档，删除首页照片不再读取或保护信件引用；确认集合变化时重新确认，绝不扩大原选择。
  private async checkPhotoDeletion(ids: string[], confirmed?: string[]): Promise<void> {
    if (this.deletingPhotos || this.importingPhotos) return;
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (!ctx) return;
    this.deletingPhotos = true;
    let checked: boolean = false;
    try {
      await this.loadingPhotos;
      const current: TravelPhoto[] = await loadPhotos(ctx, true);
      const selected: Set<string> = new Set<string>(ids);
      const removingIds: string[] = current
        .filter((p: TravelPhoto): boolean => selected.has(p.id))
        .map((p: TravelPhoto): string => p.id);
      const count: number = removingIds.length;
      if (count !== ids.length) {
        this.travelPhotos = current;
        this.selectedPhotoIds = new Set<string>();
        this.refreshAllDataSources();
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_delete_changed') });
        return;
      }
      if (count === 0) {
        return;
      }
      if (!confirmed || confirmed.length !== count ||
        !confirmed.every((id: string): boolean => removingIds.includes(id))) {
        this.getUIContext().showAlertDialog({
          title: $r('app.string.home_delete_photos_title'),
          message: $r('app.string.home_delete_photos_message', count),
          systemMaterial: currentConfirmDialogMaterial(),
          primaryButton: { value: $r('app.string.time_cancel'), action: (): void => {} },
          secondaryButton: { value: $r('app.string.home_delete_photos_confirm'), action: (): void => {
            this.checkPhotoDeletion(ids, removingIds);
          } }
        });
        return;
      }
      checked = true;
      syncTripTargets(current, current.filter((photo: TravelPhoto): boolean => !selected.has(photo.id)));
      const outcome: TravelDeleteOutcome = await removePhotos(ctx, current, removingIds);
      // 索引已持久化成功，移除缓存并作废在途解码。
      PhotoPreloader.getInstance().evictMany(removingIds);
      this.travelPhotos = outcome.nextList;
      this.selectedPhotoIds = new Set<string>();
      this.refreshAllDataSources();
      if (outcome.fileFailedCount === 0) {
        this.getUIContext().getPromptAction().showToast({
          message: $r('app.string.home_deleted_count', outcome.removedCount)
        });
      } else {
        this.getUIContext().getPromptAction().showToast({
          message: $r('app.string.home_delete_partial',
            outcome.removedCount - outcome.fileFailedCount, outcome.fileFailedCount)
        });
      }
    } catch {
      this.getUIContext().getPromptAction().showToast({
        message: checked ? $r('app.string.home_delete_save_failed') : $r('app.string.home_delete_check_failed')
      });
    } finally {
      this.deletingPhotos = false;
    }
  }

  private groups(dim: number): PhotoGroup[] {
    if (this.customFilterActive) {
      const filtered: TravelPhoto[] = this.travelPhotos.filter((photo: TravelPhoto): boolean =>
        this.customFilterPhotoIds.has(photo.id));
      return resolvePhotoGroups(filtered, dim);
    }
    return resolvePhotoGroups(this.travelPhotos, dim);
  }

  /** 圈选圆无障碍文案里的分组名字符串：兜底分组与标题一致走资源字符串。 */
  private groupA11yName(group: PhotoGroup, dim: number): string {
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as
      common.UIAbilityContext | undefined;
    return photoGroupA11yName(group, dim, ctx);
  }

  private onMultiSelectingChange(): void {
    if (!this.multiSelecting) {
      this.selectedPhotoIds = new Set<string>();
    }
    // 退出多选时复位滑动会话，避免残留状态影响下一次进入。
    this.slideSelecting = false;
    this.slideSelectLastId = '';
  }

  /** 系统图库式滑动多选（onTouch 事件流实现）：List 内建滚动会抢消费 PanGesture，
   *  故不依赖手势识别，直接用可达的触摸流——Down 记起点、Move 超阈值锁横向后逐卡命中、Up 结束。
   *  点按（未超阈值）与辅助操作共用 activatePhoto，二者不冲突。 */
  private onSlideTouch(event: TouchEvent, dim: number): void {
    // List 统一处理指针点按与滑选；子卡焦点/非指针辅助激活走 activatePhoto，不依赖触点数组。
    const touch: TouchObject | undefined = event.touches[0] ?? event.changedTouches[0];
    if (event.type === TouchType.Cancel || event.touches.length > 1) {
      this.resetPhotoTouch();
      return;
    }
    if (event.type === TouchType.Down) {
      this.resetPhotoTouch();
      if (!touch) return;
      this.slideStartX = touch.windowX;
      this.slideStartY = touch.windowY;
      this.slideTouchActive = true;
      return;
    }
    if (!this.slideTouchActive) return;
    if (event.type === TouchType.Move) {
      if (!touch) return;
      const x: number = touch.windowX;
      const y: number = touch.windowY;
      // 任一方向位移超过阈值即视为拖动（列表滚动/滑动多选），不再当作点按。
      if (!this.slideTapMoved &&
        (Math.abs(x - this.slideStartX) > SLIDE_SELECT_THRESHOLD ||
          Math.abs(y - this.slideStartY) > SLIDE_SELECT_THRESHOLD)) {
        this.slideTapMoved = true;
      }
      if (!this.multiSelecting) {
        // 非多选态：不处理滑动多选，仅保留上面的点按判定标记。
        return;
      }
      if (!this.slideDirectionLocked) {
        // 横向位移先于纵向且超过阈值才判定为滑动多选；否则放行给列表滚动/点按。
        if (Math.abs(x - this.slideStartX) > SLIDE_SELECT_THRESHOLD &&
          Math.abs(x - this.slideStartX) > Math.abs(y - this.slideStartY)) {
          this.slideDirectionLocked = true;
          this.slideSelecting = true;
          const startHit: PhotoHit | undefined = this.hitPhotoAt(dim, this.slideStartX, this.slideStartY);
          if (startHit !== undefined) {
            this.slideSelectLastId = startHit.photo.id;
            // 起点已选中则本次滑动为取消方向，否则为选中方向。
            this.slideSelectTargetValue = !this.selectedPhotoIds.has(startHit.photo.id);
            this.setPhotosSelected([startHit.photo], this.slideSelectTargetValue);
          }
        }
        return;
      }
      if (!this.slideSelecting) {
        return;
      }
      const hit: PhotoHit | undefined = this.hitPhotoAt(dim, x, y);
      if (hit === undefined || hit.photo.id === this.slideSelectLastId) {
        return;
      }
      this.slideSelectLastId = hit.photo.id;
      this.setPhotosSelected([hit.photo], this.slideSelectTargetValue);
      return;
    }
    if (event.type === TouchType.Up) {
      // Up 最后位置位移超阈值（含 Move 未派发的情况）不触发点按；无触点也继续收尾。
      if (touch !== undefined &&
        (Math.abs(touch.windowX - this.slideStartX) > SLIDE_SELECT_THRESHOLD ||
          Math.abs(touch.windowY - this.slideStartY) > SLIDE_SELECT_THRESHOLD)) {
        this.slideTapMoved = true;
      }
      const shouldTap: boolean = this.slideTouchActive && !this.slideTapMoved &&
        !this.slideDirectionLocked && !this.slideSelecting;
      this.resetPhotoTouch();
      if (shouldTap) {
        const hit: PhotoHit | undefined = this.hitPhotoAt(dim, this.slideStartX, this.slideStartY);
        if (hit !== undefined) {
          this.activatePhoto(dim, hit.photo, hit.gridId);
        }
      }
      return;
    }
  }

  private resetPhotoTouch(): void {
    this.slideTouchActive = false;
    this.slideTapMoved = false;
    this.slideSelecting = false;
    this.slideDirectionLocked = false;
    this.slideSelectLastId = '';
  }

  private activatePhoto(dim: number, photo: TravelPhoto, gridId: string): void {
    // 供 List 点按与焦点/辅助激活共用：多选态切换选中，否则打开预览。
    if (this.multiSelecting) {
      this.setPhotosSelected([photo], !this.selectedPhotoIds.has(photo.id));
    } else {
      void this.openPreview(dim, photo, gridId);
    }
  }

  // 共享元素的终点是图片本身。只读文件头获取比例，不在点击时解码整张原图。
  private async readPreviewRatio(path: string): Promise<number> {
    try {
      const source: image.ImageSource = image.createImageSource(path);
      try {
        const info: image.ImageInfo = await source.getImageInfo();
        if (info.size.width > 0 && info.size.height > 0) return info.size.width / info.size.height;
      } finally {
        await source.release();
      }
    } catch {
      // 损坏的文件交给预览层显示原有的不可用提示。
    }
    return 1;
  }

  private previewKey(gridId: string, photo: TravelPhoto): string {
    return gridId + ':' + photo.id;
  }

  private matchesPreview(key: string, dim: number, group: PhotoGroup, photo: TravelPhoto): boolean {
    return key !== '' && key === this.previewKey(this.gridDomId(dim, group), photo);
  }

  private async openPreview(dim: number, photo: TravelPhoto, gridId: string): Promise<void> {
    const key: string = this.previewKey(gridId, photo);
    // 极快的第二次按下可能还命中列表，或第一次仍在读取原图尺寸。
    if (this.previewVisible) {
      if (key === this.currentPreviewKey) this.setPreviewExpanded(!this.previewExpanded);
      return;
    }
    if (key === this.pendingPreviewKey) {
      this.pendingPreviewKey = '';
      this.previewMotion++;
      return;
    }
    const sequence: TravelPhoto[] = [];
    const keys: string[] = [];
    for (const group of this.groups(dim)) {
      const groupId: string = this.gridDomId(dim, group);
      for (const item of group.photos) {
        sequence.push(item);
        keys.push(this.previewKey(groupId, item));
      }
    }
    const index: number = keys.indexOf(key);
    if (index < 0) return;
    this.pendingPreviewKey = key;
    const request: number = ++this.previewMotion;
    const revision: number = this.dataRevision;
    // 普通预览沿用居中缩放和整层淡入淡出，无需读取尺寸或绑定共享元素。
    const ratio: number = this.previewLongTake ? await this.readPreviewRatio(photo.path) : 0;
    if (request !== this.previewMotion) return;
    this.pendingPreviewKey = '';
    if (revision !== this.dataRevision || this.multiSelecting ||
      dim !== this.dimension || this.importingPhotos) return;
    this.previewRatio = ratio;
    this.previewPhotos = sequence;
    this.previewKeys = keys;
    this.previewIndex = index;
    this.currentPreviewKey = key;
    this.decodedPreviewKey = '';
    this.setPreviewExpanded(true);
  }

  private setPreviewExpanded(expanded: boolean): void {
    if (this.previewExpanded === expanded) return;
    if (!this.previewLongTake) {
      this.previewExpanded = expanded;
      this.previewVisible = expanded;
      return;
    }
    const motion: number = ++this.previewMotion;
    this.previewGeometryId = this.currentPreviewKey;
    this.getUIContext().animateTo({
      duration: PREVIEW_TRANSITION_MS,
      curve: Curve.Friction,
      onFinish: (): void => {
        // 快速点按反向播放时，旧回调不能解绑下一次转场。
        if (motion !== this.previewMotion) return;
        this.previewGeometryId = '';
        if (!expanded) this.previewVisible = false;
      }
    }, () => {
      if (expanded) this.previewVisible = true;
      this.previewExpanded = expanded;
    });
  }

  /** 网格 DOM id：按维度 + 依据 + 分组名做稳定 ASCII hash（不随列表索引变化，导入重排后仍指向同一网格）。 */
  private gridDomId(dim: number, group: PhotoGroup): string {
    const source: string = `${dim}:${group.basisId}:${group.name}`;
    let hash: number = 2166136261;
    for (let i: number = 0; i < source.length; i++) {
      hash ^= source.charCodeAt(i);
      hash = Math.imul(hash, 16777619);
    }
    return `home-grid-${dim}-${(hash >>> 0).toString(16)}`;
  }

  /** 按窗口坐标命中照片：实时读取当前可见网格的窗口矩形（随滚动/导入重排自动准确），
   *  按 Grid 的 3 列 + 8vp 行列间距精确换算；落在间距/空白或空网格返回 undefined。 */
  private hitPhotoAt(dim: number, x: number, y: number): PhotoHit | undefined {
    const uiContext: UIContext = this.getUIContext();
    const xPx: number = uiContext.vp2px(x);
    const yPx: number = uiContext.vp2px(y);
    const gapPx: number = uiContext.vp2px(PHOTO_GRID_GAP);
    const groups: PhotoGroup[] = this.groups(dim);
    for (const group of groups) {
      let gridX: number = 0;
      let gridY: number = 0;
      let gridWidth: number = 0;
      let gridHeight: number = 0;
      try {
        const rect = uiContext.getComponentUtils().getRectangleById(this.gridDomId(dim, group));
        gridX = rect.windowOffset.x;
        gridY = rect.windowOffset.y;
        gridWidth = rect.size.width;
        gridHeight = rect.size.height;
      } catch {
        continue;
      }
      if (gridWidth <= 0 || gridHeight <= 0) {
        continue;
      }
      if (xPx < gridX || xPx > gridX + gridWidth || yPx < gridY || yPx > gridY + gridHeight) {
        continue;
      }
      const cardPx: number = (gridWidth - (PHOTO_GRID_COLUMNS - 1) * gapPx) / PHOTO_GRID_COLUMNS;
      if (cardPx <= 0) {
        continue;
      }
      const stridePx: number = cardPx + gapPx;
      const relX: number = xPx - gridX;
      const relY: number = yPx - gridY;
      const col: number = Math.floor(relX / stridePx);
      const row: number = Math.floor(relY / stridePx);
      if (col < 0 || col >= PHOTO_GRID_COLUMNS || row < 0) {
        continue;
      }
      // 落在卡片之间的 8vp 间隙内不误命中相邻卡片。
      if (relX - col * stridePx > cardPx || relY - row * stridePx > cardPx) {
        return undefined;
      }
      const index: number = row * PHOTO_GRID_COLUMNS + col;
      if (index >= group.photos.length) {
        return undefined;
      }
      return { photo: group.photos[index], gridId: this.gridDomId(dim, group) };
    }
    return undefined;
  }

  private arePhotosSelected(photos: TravelPhoto[]): boolean {
    return photos.length > 0 && photos.every((photo: TravelPhoto): boolean => this.selectedPhotoIds.has(photo.id));
  }

  private setPhotosSelected(photos: TravelPhoto[], selected: boolean): void {
    if (!this.multiSelecting || photos.length === 0) {
      return;
    }
    const next: Set<string> = new Set<string>(this.selectedPhotoIds);
    for (const photo of photos) {
      if (selected) {
        next.add(photo.id);
      } else {
        next.delete(photo.id);
      }
    }
    this.selectedPhotoIds = next;
  }

  /** 多选态分享选中照片：沙箱文件拷 tempDir 换共享 URI，批量 IMAGE 记录，
   *  每条 description 承载该照片在当前维度的分组信息（照 GesturesShare 官方示例 getShareRecord）。 */
  private async shareSelectedPhotos(): Promise<void> {
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as
      common.UIAbilityContext | undefined;
    if (!ctx) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_share_failed') });
      return;
    }
    const selected: TravelPhoto[] = this.photosForSelection(this.dimension).filter((photo: TravelPhoto): boolean =>
      this.selectedPhotoIds.has(photo.id));
    // 当前维度分组：照片 id → 分组名。
    const groupNames: Map<string, string> = this.groupNamesByPhotoId();
    const tmpDir: string = `${ctx.tempDir}/${SHARE_TMP_DIR}`;
    try {
      if (!(await fileIo.access(tmpDir))) {
        await fileIo.mkdir(tmpDir, true);
      }
    } catch {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_share_failed') });
      return;
    }
    // SharedData 构造须传首条记录，后续 addRecord（SDK 无无参构造）。
    let shareData: systemShare.SharedData | undefined = undefined;
    for (const photo of selected) {
      try {
        // 沙箱 path 对其它应用不可读：拷到 tempDir 后换共享 URI（官方示例同款 fileUri.getUriFromPath）。
        const slash: number = photo.path.lastIndexOf('/');
        const dot: number = photo.path.lastIndexOf('.');
        const suffix: string = dot > slash ? photo.path.substring(dot) : '.jpg';
        const tmpPath: string = `${tmpDir}/${photo.id}${suffix}`;
        if (!(await fileIo.access(tmpPath))) {
          await fileIo.copyFile(photo.path, tmpPath);
        }
        const record: systemShare.SharedRecord = {
          utd: uniformTypeDescriptor.UniformDataType.IMAGE,
          uri: fileUri.getUriFromPath(tmpPath),
          title: groupNames.get(photo.id) ?? photo.takenDate,
          description: this.shareDescription(photo, groupNames.get(photo.id) ?? '')
        };
        if (shareData === undefined) {
          shareData = new systemShare.SharedData(record);
        } else {
          shareData.addRecord(record);
        }
      } catch {
        console.info(`[HomePage] shareSelectedPhotos copy failed: ${photo.path}`);
      }
    }
    if (shareData === undefined) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_share_failed') });
      return;
    }
    const controller: systemShare.ShareController = new systemShare.ShareController(shareData);
    controller.show(ctx, {
      selectionMode: systemShare.SelectionMode.BATCH,
      previewMode: systemShare.SharePreviewMode.DETAIL
    }).catch((err: BusinessError) => {
      console.info(`[HomePage] shareSelectedPhotos failed: code=${err.code}, message=${err.message}`);
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_share_failed') });
    });
  }

  /** 当前维度下 照片 id → 分组名（兜底分组已映射为可读资源字符串）。 */
  private groupNamesByPhotoId(): Map<string, string> {
    const map: Map<string, string> = new Map<string, string>();
    for (const group of this.groups(this.dimension)) {
      const name: string = this.groupA11yName(group, this.dimension);
      for (const photo of group.photos) {
        map.set(photo.id, name);
      }
    }
    return map;
  }

  /** 分享描述：分组名 + 拍摄日期（分组信息随 description 进分享面板，接收方是否展示由对方决定）。 */
  private shareDescription(photo: TravelPhoto, groupName: string): string {
    const datePart: string = photo.takenDate === '' ? '' : ` ${photo.takenDate}`;
    return groupName === '' ? datePart.trim() : `${groupName}${datePart}`;
  }

  /** 通过系统分享面板分享应用介绍和下载链接（多选态未选照片时使用）。 */
  private shareApp(): void {
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as
      common.UIAbilityContext | undefined;
    if (!ctx) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_share_failed') });
      return;
    }
    shareAppIntro(ctx).catch((err: BusinessError) => {
      console.info(`[HomePage] shareApp failed: code=${err.code}, message=${err.message}`);
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_share_failed') });
    });
  }

  private onPhotoSelectionAction(): void {
    if (!this.multiSelecting) {
      this.multiSelecting = true;
      return;
    }
    const photos: TravelPhoto[] = this.photosForSelection(this.dimension);
    this.setPhotosSelected(photos, !this.arePhotosSelected(photos));
  }

  private photosForSelection(dimension: number): TravelPhoto[] {
    return this.selectable.get(dimension) ?? [];
  }

  @Builder
  photoSelectionCircle(photos: TravelPhoto[], label: Resource, isThumbnail: boolean) {
    // Checkbox 仅作视觉展示（HitTestMode.None），点击由外层 Stack 承担：
    // 避免状态变化导致 .select() 程序化翻转时触发 Checkbox.onChange，反向清空/覆盖本组选择。
    Stack() {
      Checkbox()
        .shape(CheckBoxShape.CIRCLE)
        .select(this.arePhotosSelected(photos))
        .unselectedColor(isThumbnail ? $r('sys.color.icon_on_primary') : $r('sys.color.icon_secondary'))
        .width(PHOTO_SELECTION_SIZE)
        .height(PHOTO_SELECTION_SIZE)
        .borderRadius(PHOTO_SELECTION_SIZE / 2)
        .backgroundColor(isThumbnail ? $r('sys.color.ohos_id_color_mask_light') : Color.Transparent)
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
    }
    .width(PHOTO_SELECTION_SIZE)
    .height(PHOTO_SELECTION_SIZE)
    .margin({ right: isThumbnail ? PHOTO_SELECTION_INSET : 0, bottom: isThumbnail ? PHOTO_SELECTION_INSET : 0 })
    .hitTestBehavior(isThumbnail ? HitTestMode.None : HitTestMode.Default)
    .accessibilityLevel(isThumbnail ? 'no' : 'auto')
    .accessibilityText(label)
    .onClick(() => {
      if (!isThumbnail) {
        this.setPhotosSelected(photos, !this.arePhotosSelected(photos));
      }
    })
  }

  @Builder
  dimensionPage(dim: number) {
    List({ space: CARD_GAP, scroller: this.libraryScrollers[dim] }) {
      if (this.photosForSelection(dim).length === 0) {
        ListItem() {
          Text(this.customFilterActive ? $r('app.string.home_custom_filter_empty') :
            $r('app.string.home_empty_import_hint'))
            .fontSize(15)
            .fontColor($r('sys.color.font_secondary'))
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ top: 16, bottom: 16 })
        }
      } else {
        LazyForEach(this.photoGroupDataSources[dim], (group: PhotoGroup) => {
          ListItem() {
            Column({ space: 8 }) {
              if (group.showBasisHeader) {
                Text(themeBasisTitle(group.basisId))
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_secondary'))
                  .width('100%')
                  .padding({ top: 14 })
              }
              Row() {
                Text(photoGroupTitle(group, dim))
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.floating_card_text'))

                if (this.multiSelecting) {
                  Blank()
                  this.photoSelectionCircle(group.photos, $r('app.string.home_select_photo_group', this.groupA11yName(group, dim)), false)
                }
              }
              .width('100%')

              Grid() {
                ForEach(group.photos, (photo: TravelPhoto, position: number) => {
                  GridItem() {
                    PhotoCard({
                      photo: photo,
                      isSelected: this.selectedPhotoIds.has(photo.id),
                      isMultiSelecting: this.multiSelecting,
                      positionInGroup: position,
                      geometryId: this.matchesPreview(this.previewGeometryId, dim, group, photo) ?
                        this.previewGeometryId : '',
                      onSelect: (p: TravelPhoto): void => this.activatePhoto(dim, p, this.gridDomId(dim, group))
                    })
                  }
                  .border({ width: this.highlightedIds.has(photo.id) ? 2 : 0,
                    color: $r('sys.color.icon_emphasize'), radius: 8 })
                  // 解码后由预览图独占画面，反向时保留网格槽位，直到收回完成才恢复缩略图。
                  .opacity(this.previewVisible && this.matchesPreview(this.decodedPreviewKey, dim, group, photo) ? 0 : 1)
                }, (photo: TravelPhoto): string => photo.id)
              }
              .id(this.gridDomId(dim, group))
              .columnsTemplate('1fr 1fr 1fr')
              .columnsGap(PHOTO_GRID_GAP)
              .rowsGap(PHOTO_GRID_GAP)
              .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
        }, (group: PhotoGroup, index: number): string => `${photoGroupKey(group, index)}:${this.dataRevision}`)
      }
    }
    .width('100%')
    .height('100%')
    .id('home-library-' + dim)
    .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING })
    .contentStartOffset(TITLE_LIST_START_OFFSET)
    .contentEndOffset(this.bottomInset)
    .cachedCount(6)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .onAreaChange((_oldArea: Area, newArea: Area) => this.updatePhotoViewport(newArea))
    .onScrollIndex((start: number, end: number) => {
      this.photoGroupDataSources[dim].setFirstVisible(start);
      this.prefetchers[dim].visibleAreaChanged(start, end);
    })
    // 系统图库式滑动多选：List 内建滚动会抢消费 PanGesture（实机诊断：priorityGesture 的 Pan 不触发、
    // onTouch 触摸流可达），故用 onTouch 事件流实现——Down 记起点、Move 超阈值锁横向后逐卡命中、Up 结束。
    .onTouch((event: TouchEvent): void => this.onSlideTouch(event, dim))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  /** 系统菜单项图标：按现有工具栏图标规格 20vp 统一大小。 */
  private menuIcon(symbol: Resource): SymbolGlyphModifier {
    const icon: SymbolGlyphModifier = new SymbolGlyphModifier(symbol);
    icon.fontSize(20);
    return icon;
  }

  /** 打开首页相关二级设置页（与「设置」页原入口共用 MaterialSettingsPage）。 */
  private openHomeSetting(settingKey: string): void {
    this.getUIContext().getRouter().pushUrl({
      url: 'pages/MaterialSettingsPage',
      params: { settingKey: settingKey }
    }).catch((err: BusinessError) => {
      console.info(`[HomePage] openHomeSetting failed: code=${err.code}, message=${err.message}`);
    });
  }

  /** 首页右上角多功能按钮的系统菜单内容：首页设置与自定义导入。 */
  @Builder
  moreMenuContent() {
    Menu() {
      MenuItem({
        content: $r('app.string.settings_default_title'),
        symbolStartIcon: this.menuIcon($r('sys.symbol.rectangle_grid_1x2'))
      })
        .contentFont({ size: 14 })
        .onClick((): void => {
          this.openHomeSetting(KEY_DEFAULT_TITLE);
        })
      MenuItem({
        content: $r('app.string.settings_preview_backdrop'),
        symbolStartIcon: this.menuIcon($r('sys.symbol.picture_fill'))
      })
        .contentFont({ size: 14 })
        .onClick((): void => {
          this.openHomeSetting(KEY_PREVIEW_BACKDROP);
        })
      MenuItem({
        content: $r('app.string.home_preview_long_take'),
        symbolStartIcon: this.menuIcon($r('sys.symbol.play_fill'))
      })
        .contentFont({ size: 14 })
        .onClick((): void => {
          this.openHomeSetting(KEY_PREVIEW_LONG_TAKE);
        })
      MenuItem({
        content: $r('app.string.home_custom_import'),
        symbolStartIcon: this.menuIcon($r('sys.symbol.plus'))
      })
        .contentFont({ size: 14 })
        .onClick((): void => this.chooseCustomImportDimension())
      MenuItem({
        content: $r('app.string.home_custom_filter'),
        symbolStartIcon: this.menuIcon($r('sys.symbol.magnifyingglass'))
      })
        .contentFont({ size: 14 })
        .onClick((): void => this.openCustomFilter())
      if (this.customFilterActive) {
        MenuItem({
          content: $r('app.string.home_custom_filter_clear'),
          symbolStartIcon: this.menuIcon($r('sys.symbol.arrow_counterclockwise'))
        })
          .contentFont({ size: 14 })
          .onClick((): void => this.clearCustomFilter())
      }
    }
  }

  /** 首页右上角多功能按钮：系统 ohos_ic_public_more 图标 + 系统菜单弹窗承载分享等功能。 */
  @Builder
  moreButton() {
    Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      Image($r('sys.media.ohos_ic_public_more'))
        .width(HEADER_ICON_SIZE)
        .height(HEADER_ICON_SIZE)
        .fillColor($r('sys.color.icon_emphasize'))
    }
    .width(40)
    .height(40)
    .padding(0)
    .enabled(!this.importingPhotos && !this.deletingPhotos)
    .opacity(!this.importingPhotos && !this.deletingPhotos ? 1 : 0.4)
    .accessibilityText($r('app.string.home_more_actions'))
    .bindMenu(this.moreMenuContent(), {
      placement: Placement.BottomRight,
      systemMaterial: popupMaterial(this.popupStyleKey)
    })
  }

  @Builder
  headerButton(icon: Resource, a11y: Resource, cb: () => void) {
    Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      SymbolGlyph(icon)
        .fontSize(HEADER_ICON_SIZE)
        .fontColor([$r('sys.color.icon_emphasize')])
    }
    .width(40)
    .height(40)
    .padding(0)
    // 直接在 Builder 内读状态：@Builder 实参按值传递，外部传 enabled 会在导入结束状态回落时不刷新。
    .enabled(!this.importingPhotos && !this.deletingPhotos)
    .opacity(!this.importingPhotos && !this.deletingPhotos ? 1 : 0.4)
    .accessibilityText(a11y)
    .onClick(cb)
  }

  /** 多选态分享按钮：有选中照片时分享选中照片，未选中时分享应用介绍和下载链接。 */
  @Builder
  selectionShareButton() {
    Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      SymbolGlyph($r('sys.symbol.share'))
        .fontSize(HEADER_ICON_SIZE)
        .fontColor([$r('sys.color.icon_emphasize')])
    }
    .width(40)
    .height(40)
    .padding(0)
    .enabled(!this.importingPhotos && !this.deletingPhotos)
    .opacity(!this.importingPhotos && !this.deletingPhotos ? 1 : 0.4)
    .accessibilityText($r('app.string.home_share'))
    .onClick((): void => {
      if (this.selectedPhotoIds.size > 0) {
        this.shareSelectedPhotos();
      } else {
        this.shareApp();
      }
    })
  }

  private applyTabIndex(index: number): void {
    if (this.dimension !== index) {
      if (this.multiSelecting) {
        this.selectedPhotoIds = new Set<string>();
        this.resetPhotoTouch();
      }
      this.clearImportFocus();
      const source = this.photoGroupDataSources[index];
      PhotoPreloader.getInstance().prioritize(source.leadingPhotos(this.leadingPhotoCount));
    }
    this.mainIndex = index;
    this.dimension = index;
  }

  private goToTab(index: number): void {
    // 先同步当前页签状态：TitlePageTabs.initialIndex 为 @Prop，父组件因数据刷新（如导入）重渲染时
    // 必须已经指向目标页签，否则 Tabs 会被旧的 index 值拉回原页。
    this.applyTabIndex(index);
    try {
      this.pageTabsController.changeIndex(index);
    } catch (err) {
      console.info(`[HomePage] goToTab changeIndex failed: ${JSON.stringify(err)}`);
    }
  }

  @Builder
  headerContent() {
    ScrollableTitleTabs({
      labels: this.titleLabels,
      activeIndex: this.mainIndex,
      onSelect: (index: number): void => this.goToTab(index),
      actions: (): void => this.headerActions()
    })
  }

  @Builder
  headerActions() {
    GlassCapsule({
      capsuleWidth: 120,
      capsuleHeight: 40,
      content: (): void => this.capsuleActions()
    })
  }

  @Builder
  capsuleActions() {
    Row() {
      if (!this.multiSelecting) {
        this.headerButton($r('sys.symbol.checkmark_square'), $r('app.string.home_multi_select'),
          (): void => this.onPhotoSelectionAction())
      } else if (this.arePhotosSelected(this.photosForSelection(this.dimension))) {
        this.headerButton($r('sys.symbol.checkmark_circle_fill'), $r('app.string.home_deselect_all_photos'),
          (): void => this.onPhotoSelectionAction())
      } else {
        this.headerButton($r('sys.symbol.checkmark_square_on_square'), $r('app.string.home_select_all_photos'),
          (): void => this.onPhotoSelectionAction())
      }
      // 多选态提供删除，非多选态为导入。
      if (this.multiSelecting) {
        this.headerButton($r('sys.symbol.trash'), $r('app.string.home_delete_photos'), (): void => {
          this.onDeletePhotosAction();
        })
      } else {
        this.headerButton($r('sys.symbol.plus'), $r('app.string.home_import_photos'), (): void => {
          this.importPhotos();
        })
      }
      // 右侧按钮：多选态为分享，非多选态为系统菜单（首页设置与自定义导入）。
      if (this.multiSelecting) {
        this.selectionShareButton()
      } else {
        this.moreButton()
      }
    }
    .height('100%')
    .padding({ left: 0, right: 0 })
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  titlePages() {
    TabContent() {
      this.dimensionPage(0)
    }
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    TabContent() {
      this.dimensionPage(1)
    }
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    TabContent() {
      this.dimensionPage(2)
    }
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  pageBody() {
    TitlePageTabs({
      controller: this.pageTabsController,
      // @Prop 单向同步当前页签：多选切换 scrollEnabled 触发子组件重建时，Tabs index 仍保持当前页而非旧初始值。
      initialIndex: this.mainIndex,
      // 多选态禁用正文横滑：滑动留给网格滑动多选（点页签切换不受影响）。
      scrollEnabled: !this.multiSelecting,
      pages: (): void => this.titlePages(),
      onPageChange: (index: number): void => this.applyTabIndex(index)
    })
  }

  build() {
    // bindContentCover（图片预览）与 bindSheet（自定义导入）不能挂同一节点，拆成内层承载预览、外层承载半模态。
    Stack() {
      BlurredTitlePage({
        scrollers: this.libraryScrollers,
        titleContent: (): void => this.headerContent(),
        pageContent: (): void => this.pageBody()
      })
      // 共享图片独立转场时关闭整层淡入淡出。
      .bindContentCover($$this.previewVisible, this.previewContent(), {
        transition: this.previewLongTake ? TransitionEffect.IDENTITY : fullScreenFadeTransition(),
        onWillDismiss: (): void => this.setPreviewExpanded(false),
        onDisappear: (): void => {
          if (!this.previewVisible) {
            this.previewPhotos = [];
            this.previewKeys = [];
            this.currentPreviewKey = '';
            this.decodedPreviewKey = '';
          }
        }
      })
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.customImportSheetVisible, this.customImportSheet(), {
      height: this.customImportStage < 0 ? SheetSize.FIT_CONTENT : IMPORT_SHEET_HEIGHT,
      keyboardAvoidMode: SheetKeyboardAvoidMode.RESIZE_ONLY,
      dragBar: true,
      showClose: false,
      systemMaterial: this.customImportSheetMaterial(),
      onWillDismiss: (action: DismissSheetAction): void => {
        // 系统返回先逐级返回；仅在维度选择根页或非返回原因时允许关闭半模态。
        if (action.reason === DismissReason.PRESS_BACK && this.handleCustomImportBack()) {
          return;
        }
        action.dismiss();
      },
      onDisappear: (): void => this.onCustomImportSheetDisappear()
    })
  }

  @Builder
  customImportOption(dimension: number, title: Resource, detail: Resource, icon: Resource) {
    Row({ space: 12 }) {
      Column() {
        SymbolGlyph(icon)
          .fontSize(20)
          .fontColor([$r('sys.color.icon_emphasize')])
      }
      .width(36)
      .height(36)
      .borderRadius(10)
      .backgroundColor($r('app.color.discover_selected_card_bg'))
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Column({ space: 2 }) {
        Text(title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
        Text(detail)
          .fontSize(12)
          .lineHeight(17)
          .fontColor($r('sys.color.font_secondary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('sys.color.icon_secondary')])
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .onClick((): void => this.chooseCustomImportOption(dimension))
  }

  @Builder
  sharedImportChoiceStage() {
    Column({ space: 12 }) {
      Column({ space: 6 }) {
        Text($r('app.string.home_share_import_choose_mode'))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.floating_card_text'))
        Text($r('app.string.home_share_import_mode_hint', this.sharedImportBatchCount))
          .fontSize(13)
          .lineHeight(19)
          .fontColor($r('sys.color.font_secondary'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Column({ space: 8 }) {
        this.customImportOption(SHARED_IMPORT_AUTO, $r('app.string.home_share_import_auto'),
          $r('app.string.home_share_import_auto_desc'), $r('sys.symbol.layer'))
        this.customImportOption(SHARED_IMPORT_CUSTOM, $r('app.string.home_share_import_custom'),
          $r('app.string.home_share_import_custom_desc'), $r('sys.symbol.plus'))
      }
      .width('100%')
    }
    .width('100%')
    .padding({ bottom: this.customImportBottomInset() })
    .alignItems(HorizontalAlign.Start)
  }

  private importRowTitle(group: PhotoGroup): ResourceStr {
    if (this.customImportStage === PHOTO_DIM_TIME) return group.name;
    if (this.customImportStage === PHOTO_DIM_PLACE) return this.placeDistrictTitle(group.name);
    if (this.themeBasis === '' && !this.isThemeSearch()) return themeBasisTitle(group.basisId);
    return themeLeafLabel(group, this.themeParent);
  }

  private filterTimeTitle(): Resource {
    if (this.customImportTimeYear === '') return $r('app.string.home_custom_filter_choose_year');
    if (this.customImportTimeMonth === '') return $r('app.string.home_custom_filter_choose_month');
    return $r('app.string.home_custom_filter_choose_day');
  }

  private filterTimeHint(): Resource {
    if (this.customImportTimeYear === '') return $r('app.string.home_custom_filter_choose_year_hint');
    if (this.customImportTimeMonth === '') return $r('app.string.home_custom_filter_choose_month_hint');
    return $r('app.string.home_custom_filter_target_hint');
  }

  private themeLevelTitle(): ResourceStr {
    if (this.themeBasis === '') return $r('app.string.home_custom_import_choose_theme');
    if (this.themeBasis === THEME_BASIS_TRIP) return $r('app.string.home_theme_choose_trip');
    if (this.themeBasis === THEME_BASIS_CUSTOM) return $r('app.string.home_theme_choose_custom');
    if (this.themeBasis === THEME_BASIS_CITY) {
      return this.themeParent === '' ? $r('app.string.home_custom_import_choose_place') :
        $r('app.string.home_theme_choose_spot', this.themeParent);
    }
    return this.themeParent === '' ? $r('app.string.home_theme_choose_year') :
      $r('app.string.home_theme_choose_holiday', this.themeParent);
  }

  private themeLevelHint(): Resource {
    if (this.themeBasis === '') {
      return this.customImportFiltering ? $r('app.string.home_custom_filter_hint') :
        $r('app.string.home_theme_basis_hint');
    }
    if (themeParentLevel(this.themeBasis, this.themeParent)) {
      return this.themeBasis === THEME_BASIS_CITY ? $r('app.string.home_theme_city_hint') :
        $r('app.string.home_theme_year_hint');
    }
    if (this.customImportFiltering) return $r('app.string.home_custom_filter_target_hint');
    if (this.customImportSharing) return $r('app.string.home_share_import_target_hint');
    return this.reclassifyIds.length > 0 ? $r('app.string.home_reclassify_target') :
      $r('app.string.home_custom_import_target_hint');
  }

  private inputTitle(mode: number): Resource {
    if (mode === CUSTOM_IMPORT_INPUT_CITY) return $r('app.string.home_custom_import_custom_city');
    if (mode === CUSTOM_IMPORT_INPUT_DISTRICT) return $r('app.string.home_custom_import_custom_district');
    if (this.themeBasis === THEME_BASIS_TRIP) return $r('app.string.home_theme_custom_trip');
    if (this.themeBasis === THEME_BASIS_CUSTOM) return $r('app.string.home_theme_create_custom');
    if (this.themeBasis === THEME_BASIS_CITY) {
      return this.themeParent === '' ? $r('app.string.home_custom_import_custom_city') :
        $r('app.string.home_theme_custom_spot');
    }
    return this.themeParent === '' ? $r('app.string.home_theme_custom_year') :
      $r('app.string.home_theme_custom_holiday');
  }

  private inputHint(mode: number, editing: boolean): Resource {
    if (mode === CUSTOM_IMPORT_INPUT_CITY) {
      return editing ? $r('app.string.home_custom_import_custom_city_input_hint') :
        $r('app.string.home_custom_import_custom_city_desc');
    }
    if (mode === CUSTOM_IMPORT_INPUT_DISTRICT) {
      if (!editing) return $r('app.string.home_custom_import_custom_district_desc', this.customImportPlaceCity);
      return this.reclassifyIds.length > 0 ? $r('app.string.home_reclassify_district_input', this.customImportPlaceCity) :
        $r('app.string.home_custom_import_custom_district_input_hint', this.customImportPlaceCity);
    }
    if (this.themeBasis === THEME_BASIS_TRIP) {
      return editing ? $r('app.string.home_theme_trip_hint') : $r('app.string.home_theme_trip_input');
    }
    if (this.themeBasis === THEME_BASIS_CUSTOM) {
      return $r('app.string.home_theme_custom_hint');
    }
    if (this.themeBasis === THEME_BASIS_CITY) {
      return this.themeParent === '' ? $r('app.string.home_theme_city_input') :
        $r('app.string.home_theme_spot_input', this.themeParent);
    }
    return this.themeParent === '' ? $r('app.string.home_theme_year_input') :
      $r('app.string.home_theme_holiday_input', this.themeParent);
  }

  private inputPlaceholder(): Resource {
    if (this.customImportCustomMode === CUSTOM_IMPORT_INPUT_CITY) return $r('app.string.home_custom_import_custom_placeholder_city');
    if (this.customImportCustomMode === CUSTOM_IMPORT_INPUT_DISTRICT) return $r('app.string.home_custom_import_custom_placeholder_district');
    if (this.themeBasis === THEME_BASIS_TRIP) return $r('app.string.home_theme_trip_placeholder');
    if (this.themeBasis === THEME_BASIS_CUSTOM) return $r('app.string.home_theme_custom_placeholder');
    if (this.themeBasis === THEME_BASIS_CITY) {
      return this.themeParent === '' ? $r('app.string.home_custom_import_custom_placeholder_city') :
        $r('app.string.home_theme_spot_placeholder');
    }
    return this.themeParent === '' ? $r('app.string.home_theme_year_placeholder') :
      $r('app.string.home_theme_holiday_placeholder');
  }

  private themeInputError(): Resource {
    if (this.themeBasis === THEME_BASIS_CUSTOM) return $r('app.string.home_theme_custom_invalid_name');
    if (this.themeBasis === THEME_BASIS_HOLIDAY && this.themeParent === '') {
      return $r('app.string.home_theme_invalid_year');
    }
    return this.editingTrip() ? $r('app.string.home_theme_trip_invalid') : $r('app.string.home_theme_invalid_name');
  }

  /** 底部手势区避让高度：放进滚动内容尾部，列表本身贴屏幕底边（同写信页影像库）。 */
  private customImportBottomInset(): number {
    return Math.max(24, this.navigationIndicatorHeight + 8);
  }

  private placeDistrictTitle(name: string): ResourceStr {
    const label: string = placeDistrictLabel(this.customImportPlaceCity, name);
    return label.length > 0 ? label : $r('app.string.home_custom_import_whole_city');
  }

  private customImportSearchPlaceholder(): Resource {
    if (this.customImportStage === PHOTO_DIM_TIME) {
      if (this.customImportTimeYear === '') return $r('app.string.home_custom_filter_search_year');
      if (this.customImportTimeMonth === '') return $r('app.string.home_custom_filter_search_month');
      return $r('app.string.home_custom_filter_search_day');
    }
    if (this.customImportStage === PHOTO_DIM_PLACE) {
      return this.customImportPlaceCity.length > 0 ? $r('app.string.home_custom_import_search_district') :
        $r('app.string.home_custom_import_search_place');
    }
    if (this.themeBasis === THEME_BASIS_CITY) {
      return this.themeParent === '' ? $r('app.string.home_custom_import_search_place') : $r('app.string.home_theme_search_spot');
    }
    if (this.themeBasis === THEME_BASIS_HOLIDAY) {
      return this.themeParent === '' ? $r('app.string.home_theme_search_year') : $r('app.string.home_theme_search_holiday');
    }
    if (this.themeBasis === THEME_BASIS_TRIP) return $r('app.string.home_theme_search_trip');
    return $r('app.string.home_custom_import_search_theme');
  }

  private customImportEmptyMessage(): Resource {
    if (this.customImportFiltering && this.customImportQuery.trim() === '') {
      return $r('app.string.home_custom_filter_no_groups');
    }
    if (this.customImportStage === PHOTO_DIM_THEME && this.customImportQuery.trim() === '') {
      return $r('app.string.home_theme_no_groups');
    }
    return $r('app.string.home_custom_import_no_match');
  }

  @Builder
  customImportEmptyState() {
    Column() {
      Column({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.picture'))
          .fontSize(28)
          .fontColor([$r('sys.color.icon_secondary')])
        Text(this.customImportEmptyMessage())
          .fontSize(13)
          .lineHeight(19)
          .fontColor($r('sys.color.font_secondary'))
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 24, bottom: 24 })
      .borderRadius($r('sys.float.corner_radius_level8'))
      .backgroundColor($r('app.color.floating_card_bg'))
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .padding({ bottom: this.customImportBottomInset() })
  }

  @Builder
  customImportPlaceCityRow(row: PlaceCityRow) {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        Text(row.kind === PLACE_CITY_ROW_KIND_CITY ? row.name :
          (row.name === PLACE_GROUP_UNKNOWN ? $r('app.string.home_place_unknown') :
            $r('app.string.home_place_other')))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (row.photoCount > 0) {
        Text($r('app.string.home_custom_import_group_count', row.photoCount))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
      }

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('sys.color.icon_secondary')])
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 12, bottom: 12 })
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .onClick((): void => {
      if (row.kind === PLACE_CITY_ROW_KIND_CITY) {
        this.enterPlaceCity(row.name);
      } else {
        this.selectCustomImportTarget(PHOTO_DIM_PLACE, {
          name: row.name,
          photos: [],
          basisId: '',
          showBasisHeader: false
        });
      }
    })
  }

  @Builder
  customImportGroupRow(group: PhotoGroup) {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        if (this.isThemeSearch()) {
          Text(themeBasisTitle(group.basisId))
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
        }
        Text(this.importRowTitle(group))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (group.photos.length > 0) {
        Text($r('app.string.home_custom_import_group_count', group.photos.length))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
      }

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('sys.color.icon_secondary')])
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 12, bottom: 12 })
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .onClick((): void => this.chooseGroupRow(group))
  }

  @Builder
  customImportInputRow(mode: number) {
    Row({ space: 12 }) {
      Column() {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(20)
          .fontColor([$r('sys.color.icon_emphasize')])
      }
      .width(36)
      .height(36)
      .borderRadius(10)
      .backgroundColor($r('app.color.discover_selected_card_bg'))
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Column({ space: 2 }) {
        Text(this.inputTitle(mode))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
        Text(this.inputHint(mode, false))
          .fontSize(12)
          .lineHeight(17)
          .fontColor($r('sys.color.font_secondary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('sys.color.icon_secondary')])
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .onClick((): void => this.openCustomImportInput(mode))
  }

  @Builder
  customImportDimensionStage() {
    Column({ space: 12 }) {
      Column({ space: 6 }) {
        Text(this.reclassifyIds.length > 0 ? $r('app.string.home_reclassify') :
          (this.customImportFiltering ? $r('app.string.home_custom_filter') : $r('app.string.home_custom_import')))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.floating_card_text'))
        Text(this.reclassifyIds.length > 0 ? $r('app.string.home_reclassify_hint', this.reclassifyIds.length) :
          (this.customImportFiltering ? $r('app.string.home_custom_filter_hint') :
            (this.customImportSharing ?
              $r('app.string.home_share_import_dimension_hint', this.sharedImportBatchCount) :
              $r('app.string.home_custom_import_hint'))))
          .fontSize(13)
          .lineHeight(19)
          .fontColor($r('sys.color.font_secondary'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Column({ space: 8 }) {
        if (this.reclassifyIds.length > 0) {
          this.customImportOption(RESTORE_AUTOMATIC, $r('app.string.home_reclassify_auto'),
            $r('app.string.home_reclassify_auto_desc'), $r('sys.symbol.checkmark_square'))
        }
        this.customImportOption(PHOTO_DIM_TIME, $r('app.string.time_photo_dim_time'),
          this.customImportFiltering ? $r('app.string.home_custom_filter_time_desc') :
            $r('app.string.home_custom_import_time_desc'), $r('sys.symbol.clock'))
        this.customImportOption(PHOTO_DIM_PLACE, $r('app.string.time_photo_dim_place'),
          this.customImportFiltering ? $r('app.string.home_custom_filter_place_desc') :
            $r('app.string.home_custom_import_place_desc'), $r('sys.symbol.location_north_up_right'))
        this.customImportOption(PHOTO_DIM_THEME, $r('app.string.time_photo_dim_theme'),
          this.customImportFiltering ? $r('app.string.home_custom_filter_theme_desc') :
            $r('app.string.home_custom_import_theme_desc'), $r('sys.symbol.folder'))
      }
      .width('100%')
    }
    .width('100%')
    .padding({ bottom: this.customImportBottomInset() })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  customImportSearchField() {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.magnifyingglass'))
        .fontSize(18)
        .fontColor([$r('sys.color.icon_secondary')])
      TextInput({
        text: this.customImportQuery,
        placeholder: this.customImportSearchPlaceholder()
      })
        .fontSize(15)
        .fontColor($r('app.color.floating_card_text'))
        .placeholderColor($r('sys.color.font_secondary'))
        .backgroundColor(Color.Transparent)
        .borderRadius(0)
        .padding(0)
        .height(40)
        .layoutWeight(1)
        .onChange((value: string): void => {
          if (this.customImportQuery === value) {
            return;
          }
          const hadList: boolean = this.customImportCurrentListCount() > 0;
          this.customImportQuery = value;
          this.applyCustomImportFilter();
          // 列表已挂载时回到顶部；从空态重新出现的新列表天然从首项开始。
          if (hadList && this.customImportCurrentListCount() > 0) {
            try {
              this.customImportCurrentScroller().scrollToIndex(0);
            } catch {
              // 列表已切换/未挂载时忽略回到顶部。
            }
          }
        })
    }
    .width('100%')
    .height(44)
    .padding({ left: 14, right: 14 })
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  customImportGroupList() {
    if (this.customImportTargetCount === 0) {
      this.customImportEmptyState()
    } else {
      List({ space: 8, scroller: this.customImportScroller }) {
        LazyForEach(this.customImportDataSource, (group: PhotoGroup, index: number) => {
          ListItem() {
            this.customImportGroupRow(group)
          }
        }, (group: PhotoGroup, index: number): string =>
          `${this.customImportStage}:${group.basisId}:${group.name}:${index}:${this.customImportQuery}`)
      }
      .width('100%')
      .layoutWeight(1)
      .cachedCount(6)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .contentEndOffset(this.customImportBottomInset())
    }
  }

  /** 地点一级界面：城市列表 + 其他/未标注兜底 + 自定义城市。 */
  @Builder
  customImportPlaceCityStage() {
    Column({ space: 12 }) {
      Column({ space: 6 }) {
        Text($r('app.string.home_custom_import_choose_place'))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.floating_card_text'))
        Text(this.customImportFiltering ? $r('app.string.home_custom_filter_place_city_hint') :
          (this.customImportSharing ? $r('app.string.home_share_import_place_city_hint') :
            $r('app.string.home_custom_import_place_city_hint')))
          .fontSize(12)
          .lineHeight(17)
          .fontColor($r('sys.color.font_secondary'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      this.customImportSearchField()
      if (!this.customImportFiltering) {
        this.customImportInputRow(CUSTOM_IMPORT_INPUT_CITY)
      }

      if (this.customImportFiltering ? this.customImportPlaceRowCount === 0 :
        (this.customImportPlaceCityCount === 0 && this.customImportQuery.trim().length > 0)) {
        this.customImportEmptyState()
      } else {
        List({ space: 8, scroller: this.customImportPlaceScroller }) {
          LazyForEach(this.customImportPlaceRowDataSource, (row: PlaceCityRow, index: number) => {
            ListItem() {
              this.customImportPlaceCityRow(row)
            }
          }, (row: PlaceCityRow, index: number): string =>
            `${row.kind}:${row.name}:${index}:${this.customImportQuery}`)
        }
        .width('100%')
        .layoutWeight(1)
        .cachedCount(6)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .contentEndOffset(this.customImportBottomInset())
      }
    }
    .height('100%')
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 地点区县与主题的分层导航共用列表、输入和搜索。 */
  @Builder
  customImportTargetStage(dimension: number) {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text(dimension === PHOTO_DIM_PLACE ? $r('app.string.home_custom_import_choose_district') :
            (dimension === PHOTO_DIM_TIME && this.customImportFiltering ? this.filterTimeTitle() :
              this.themeLevelTitle()))
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.floating_card_text'))
          Text(dimension === PHOTO_DIM_THEME ? this.themeLevelHint() :
            (dimension === PHOTO_DIM_TIME && this.customImportFiltering ? this.filterTimeHint() :
              (this.customImportFiltering ?
                $r('app.string.home_custom_filter_place_district_hint', this.customImportPlaceCity) :
                (this.customImportSharing ?
                  $r('app.string.home_share_import_place_district_hint', this.customImportPlaceCity) :
                  (this.reclassifyIds.length > 0 ?
                    $r('app.string.home_reclassify_district', this.customImportPlaceCity) :
                    $r('app.string.home_custom_import_place_district_hint', this.customImportPlaceCity))))))
            .fontSize(12)
            .lineHeight(17)
            .fontColor($r('sys.color.font_secondary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      this.customImportSearchField()
      if (!this.customImportFiltering) {
        if (dimension === PHOTO_DIM_PLACE) {
          this.customImportInputRow(CUSTOM_IMPORT_INPUT_DISTRICT)
        } else if (this.themeBasis !== '') {
          this.customImportInputRow(CUSTOM_IMPORT_INPUT_THEME)
        }
      }
      this.customImportGroupList()
    }
    .height('100%')
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tripDateRow(starting: boolean, label: Resource) {
    Row({ space: 12 }) {
      Text(label)
        .fontSize(16)
        .fontColor($r('app.color.floating_card_text'))
      Blank()
      // Builder 的按值参数不会随弹窗回调刷新，直接读取日期状态。
      Text((starting ? this.tripStartDate : this.tripEndDate) || $r('app.string.home_theme_trip_pick_date'))
        .fontSize(14)
        .fontColor($r('sys.color.font_secondary'))
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('sys.color.font_secondary')])
    }
    .width('100%')
    .padding(16)
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .onClick((): void => this.chooseTripDate(starting))
  }

  /** 地点和主题共用的自定义名称输入界面：输入框内联确定，键盘弹出时操作仍可见。 */
  @Builder
  customImportCustomStage() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text(this.inputTitle(this.customImportCustomMode))
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.floating_card_text'))
            .width('100%')
          Text(this.inputHint(this.customImportCustomMode, true))
            .fontSize(12)
            .lineHeight(17)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.editingTrip()) {
        this.tripDateRow(true, $r('app.string.home_theme_trip_start'))
        this.tripDateRow(false, $r('app.string.home_theme_trip_end'))
      }

      Row({ space: 8 }) {
        Row() {
          TextInput({
            text: this.customImportCustomDraft,
            placeholder: this.inputPlaceholder()
          })
            .maxLength(CUSTOM_IMPORT_NAME_MAX_LENGTH)
            .enterKeyType(EnterKeyType.Done)
            .height(44)
            .fontSize(16)
            .fontColor($r('app.color.floating_card_text'))
            .placeholderColor($r('sys.color.font_secondary'))
            .backgroundColor(Color.Transparent)
            .borderRadius(0)
            .padding(0)
            .layoutWeight(1)
            .onChange((value: string): void => {
              this.customImportCustomDraft = value;
            })
            .onSubmit((): void => this.confirmCustomImportInput())
        }
        .layoutWeight(1)
        .height(48)
        .padding({ left: 14, right: 10 })
        .borderRadius($r('sys.float.corner_radius_level8'))
        .backgroundColor($r('app.color.floating_card_bg'))
        .alignItems(VerticalAlign.Center)

        Button($r('app.string.home_custom_import_custom_confirm'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .height(44)
          .padding({ left: 14, right: 14 })
          .onClick((): void => this.confirmCustomImportInput())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ bottom: this.customImportBottomInset() })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  customImportSheet() {
    Column({ space: 12 }) {
      ForEach([this.customImportStage], (stage: number) => {
        if (this.customImportShareChoice) {
          this.sharedImportChoiceStage()
        } else if (this.customImportCustomMode !== 0) {
          Scroll() {
            this.customImportCustomStage()
          }
          .width('100%')
          .height('100%')
          .align(Alignment.Top)
          .scrollBar(BarState.Off)
        } else if (stage < 0) {
          this.customImportDimensionStage()
        } else if (stage === PHOTO_DIM_PLACE && this.customImportPlaceCity.length === 0) {
          this.customImportPlaceCityStage()
        } else {
          this.customImportTargetStage(stage)
        }
      }, (stage: number): string =>
        `${stage}:${this.customImportPlaceCity}:${this.themeBasis}:${this.themeParent}:${this.customImportCustomMode}` +
        `:${this.customImportFiltering ? 1 : 0}:${this.customImportTimeYear}:${this.customImportTimeMonth}` +
        `:${this.customImportSharing ? 1 : 0}:${this.customImportShareChoice ? 1 : 0}:${this.sharedImportBatchCount}`)
    }
    .width('100%')
    .height(this.customImportStage < 0 ? 'auto' : '100%')
    // 参照写信页影像库：不设底部操作栏，滚动列表直接贴到屏幕底边；安全内边距放到滚动内容尾部（放在外层会把列表截在底部上方）。
    .padding({ left: 16, right: 16, top: 12, bottom: 0 })
    .alignItems(HorizontalAlign.Start)
  }

  /** 预览全屏内容：渲染 PhotoPreview（build 即全屏预览 UI，由 bindContentCover 承载）。 */
  @Builder
  previewContent() {
    PhotoPreview({
      isShow: this.previewExpanded,
      photos: this.previewPhotos,
      initialIndex: this.previewIndex,
      initialRatio: this.previewRatio,
      geometryId: this.previewGeometryId,
      onIndexChange: (index: number): void => {
        this.previewGeometryId = '';
        this.currentPreviewKey = this.previewKeys[index] ?? '';
        this.decodedPreviewKey = '';
      },
      onImageReady: (): void => {
        if (this.previewLongTake) this.decodedPreviewKey = this.currentPreviewKey;
      },
      onPreviewDisappear: (): void => this.setPreviewExpanded(!this.previewExpanded)
    })
  }
}
