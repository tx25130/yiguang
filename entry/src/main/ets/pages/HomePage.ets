import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { common } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { BasicPrefetcher, SymbolGlyphModifier, uiMaterial } from '@kit.ArkUI';
import { BlurredTitlePage, CONTENT_MAX_WIDTH, PAGE_SIDE_PADDING, TITLE_LIST_START_OFFSET } from '../components/BlurredTitlePage';
import { GlassCapsule } from '../components/GlassCapsule';
import { ScrollableTitleTabs, TitlePageTabs } from '../components/TitlePageTabs';
import {
  TravelPhoto, PhotoGroup, TravelDeleteOutcome, ImportOutcome, ImportPickerPreset, PhotoImportTarget,
  PHOTO_DIM_TIME, PHOTO_DIM_PLACE, PHOTO_DIM_THEME, importFromUris, loadPhotos, savePhotos, removePhotos,
  showImportResult, requestMediaLocationPermission, discardImportedPhotos, buildImportPickerPreset,
  filterNewImportUris, formatDateSec, belongsToPhotoDimension
} from '../common/TravelLibrary';
import {
  photoGroupA11yName, photoGroupKey, photoGroupTitle, resolvePhotoGroups, themeBasisTitle
} from '../common/PhotoGrouping';
import { PhotoGroupDataSource } from '../common/PhotoGroupDataSource';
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

const CARD_GAP: number = 12;
const PREVIEW_TRANSITION_MS: number = 350;
const PHOTO_GRID_COLUMNS: number = 3;
const PHOTO_GRID_GAP: number = 8;
const HEADER_ICON_SIZE: number = 20;
const PHOTO_SELECTION_SIZE: number = 16;
const PHOTO_SELECTION_INSET: number = 5;
const LOCATION_DIMENSION_INDEX: number = 1;
const DELETE_BATCH_LIMIT: number = 50;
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
  private loadingPhotos: Promise<void> | undefined = undefined;
  @State private importingPhotos: boolean = false;
  @State private deletingPhotos: boolean = false;
  @State private customImportSheetVisible: boolean = false;
  /** 自定义导入面板当前阶段：-1 选择归类方式；1 地点分组；2 主题分组（时间走系统日期选择器）。 */
  @State private customImportStage: number = -1;
  private pendingCustomTarget: PhotoImportTarget | undefined = undefined;
  private customImportMaterialCache: uiMaterial.Material | undefined = undefined;
  private customImportMaterialCacheKey: string = '';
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
    if (this.importingPhotos || this.deletingPhotos) {
      // 正在导入/删除时先放回队列，短暂等待后再消费，避免打断当前操作。
      requeueSharedImportUris(uris);
      this.scheduleConsumeSharedImportUris();
      return;
    }
    this.importSharedUris(uris);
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

  /** 导入系统分享进来的图片 URI：走既有去重/EXIF/持久化流程并提示汇总。 */
  private async importSharedUris(uris: string[]): Promise<void> {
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
      // 收起可能残留的预览/多选态，确保导入结果能在首页直接看到。
      if (this.previewVisible) {
        this.previewMotion++;
        this.previewGeometryId = '';
        this.previewExpanded = false;
        this.previewVisible = false;
      }
      if (this.multiSelecting) {
        this.multiSelecting = false;
      }
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_in_progress') });
      await this.loadingPhotos;
      const current: TravelPhoto[] = await loadPhotos(ctx, true);
      const newUris: string[] = filterNewImportUris(uris, current);
      if (newUris.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_all_duplicates') });
        return;
      }
      const mediaLocationGranted: boolean = await requestMediaLocationPermission(ctx);
      await this.importUris(ctx, newUris, false, !mediaLocationGranted);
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
    this.dataRevision++;
    for (let dim = 0; dim < 3; dim++) {
      this.photoGroupDataSources[dim].notifyDataReload(this.groups(dim));
    }
    this.pinLeadingPhotos();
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

  private chooseCustomImportDimension(): void {
    if (this.importingPhotos || this.deletingPhotos) return;
    this.customImportStage = -1;
    this.pendingCustomTarget = undefined;
    this.customImportSheetVisible = true;
  }

  private chooseCustomImportOption(dimension: number): void {
    if (!this.customImportSheetVisible) return;
    if (dimension === PHOTO_DIM_TIME) {
      // 不等待半模态收起动画结束：同步关闭面板并直接拉起日期选择器，避免两段系统动画串行等待。
      this.customImportSheetVisible = false;
      this.chooseCustomImportDate();
      return;
    }
    this.customImportStage = dimension;
  }

  private customImportTargetGroups(): PhotoGroup[] {
    return this.customImportStage < 0 ? [] : this.groups(this.customImportStage);
  }

  private selectCustomImportTarget(dimension: number, group: PhotoGroup): void {
    this.pendingCustomTarget = { dimension, name: group.name, basisId: group.basisId };
    this.customImportSheetVisible = false;
  }

  /** 面板收起后承接地点/主题目标分组：进入系统相册。 */
  private onCustomImportSheetDisappear(): void {
    this.customImportStage = -1;
    const target: PhotoImportTarget | undefined = this.pendingCustomTarget;
    this.pendingCustomTarget = undefined;
    if (target !== undefined) {
      void this.openImportPicker(target);
    }
  }

  private chooseCustomImportDate(): void {
    let target: PhotoImportTarget | undefined;
    this.getUIContext().showDatePickerDialog({
      selected: new Date(),
      start: new Date(1900, 0, 1),
      end: new Date(2100, 11, 31),
      systemMaterial: popupMaterial(this.popupStyleKey),
      onDateAccept: (date: Date): void => {
        target = { dimension: PHOTO_DIM_TIME, name: formatDateSec(date.getTime() / 1000), basisId: '' };
      },
      onDidDisappear: (): void => {
        if (target !== undefined) void this.openImportPicker(target);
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
      const newUris: string[] = filterNewImportUris(result.photoUris, existing);
      if (newUris.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_all_duplicates') });
        return;
      }
      // 选好照片后再申请媒体位置权限，避免首次点导入就先弹权限框；拒绝不阻断导入，只在汇总中提示。
      const mediaLocationDenied: boolean = target === undefined && !(await requestMediaLocationPermission(ctx));
      await this.importUris(ctx, newUris, true, mediaLocationDenied, target);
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
    mediaLocationDenied: boolean = false, target?: PhotoImportTarget): Promise<void> {
    if (showProgress) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_in_progress') });
    }
    await this.loadingPhotos;
    const current: TravelPhoto[] = await loadPhotos(ctx, true);
    const outcome: ImportOutcome = await importFromUris(ctx, uris, current);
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
        await savePhotos(ctx, nextList);
      } catch {
        await discardImportedPhotos(outcome.added);
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_save_failed') });
        return;
      }
      this.travelPhotos = nextList;
      this.refreshAllDataSources();
      // 新导入的照片共用同一预解码队列，优先处理已固定的首屏。
      PhotoPreloader.getInstance().preload(outcome.added, 50);
      if (target !== undefined) this.multiSelecting = false;
      this.goToTab(target?.dimension ?? PHOTO_DIM_TIME);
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
    const seen: Set<string> = new Set<string>();
    const groups: PhotoGroup[] = this.groups(this.dimension);
    for (const group of groups) {
      for (const photo of group.photos) {
        if (result.length >= limit) {
          return result;
        }
        if (this.selectedPhotoIds.has(photo.id) && !seen.has(photo.id)) {
          seen.add(photo.id);
          result.push(photo.id);
        }
      }
    }
    // 兜底：极少数跨维度选中项未出现在当前维度分组时，按影像库顺序补足。
    for (const photo of this.travelPhotos) {
      if (result.length >= limit) {
        break;
      }
      if (this.selectedPhotoIds.has(photo.id) && !seen.has(photo.id)) {
        seen.add(photo.id);
        result.push(photo.id);
      }
    }
    return result;
  }

  private onDeletePhotosAction(): void {
    const ids: string[] = Array.from(this.selectedPhotoIds);
    if (ids.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_delete_no_selection') });
      return;
    }
    if (ids.length > DELETE_BATCH_LIMIT) {
      // 超过单次删除上限：保留当前页从上到下的前 50 张选中，提示后让用户再次点删除确认。
      const topIds: string[] = this.topSelectedPhotoIds(DELETE_BATCH_LIMIT);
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
    const selected: TravelPhoto[] = this.travelPhotos.filter((photo: TravelPhoto): boolean =>
      this.selectedPhotoIds.has(photo.id));
    // 当前维度分组：照片 id → 分组名（跨维度选中时分组可能不同，按各自分组描述）。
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

  /** 通过系统分享面板分享应用介绍和下载链接。 */
  private shareApp(): void {
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as
      common.UIAbilityContext | undefined;
    if (!ctx) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_share_failed') });
      return;
    }
    const record: systemShare.SharedRecord = {
      utd: uniformTypeDescriptor.UniformDataType.PLAIN_TEXT,
      content: ctx.resourceManager.getStringSync($r('app.string.home_share_text').id),
      title: ctx.resourceManager.getStringSync($r('app.string.EntryAbility_label').id)
    };
    const shareData: systemShare.SharedData = new systemShare.SharedData(record);
    const controller: systemShare.ShareController = new systemShare.ShareController(shareData);
    controller.show(ctx, {
      selectionMode: systemShare.SelectionMode.SINGLE,
      previewMode: systemShare.SharePreviewMode.DEFAULT
    }).catch((err: BusinessError) => {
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
    return this.travelPhotos.filter((photo: TravelPhoto): boolean => belongsToPhotoDimension(photo, dimension));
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
          Text($r('app.string.home_empty_import_hint'))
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

  /** 有选中照片时分享照片，否则分享应用市场链接。 */
  private onShareMenuAction(): void {
    if (this.multiSelecting && this.selectedPhotoIds.size > 0) {
      this.shareSelectedPhotos();
    } else {
      this.shareApp();
    }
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

  /** 首页右上角多功能按钮的系统菜单内容：首页设置与分享。 */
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
        content: $r('app.string.home_share'),
        symbolStartIcon: this.menuIcon($r('sys.symbol.share'))
      })
        .contentFont({ size: 14 })
        .onClick((): void => {
          this.onShareMenuAction();
        })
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

  private applyTabIndex(index: number): void {
    if (this.dimension !== index) {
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
      // 中间按钮：多选态为删除，非多选态为导入。
      if (this.multiSelecting) {
        this.headerButton($r('sys.symbol.trash'), $r('app.string.home_delete_photos'), (): void => {
          this.onDeletePhotosAction();
        })
      } else {
        this.headerButton($r('sys.symbol.plus'), $r('app.string.home_import_photos'), (): void => {
          this.importPhotos();
        })
      }
      // 右侧多功能按钮：系统菜单承载设置、自定义导入和分享。
      this.moreButton()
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
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      systemMaterial: this.customImportSheetMaterial(),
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
  customImportGroupRow(group: PhotoGroup, dimension: number) {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        if (dimension === PHOTO_DIM_THEME && group.basisId.length > 0) {
          Text(themeBasisTitle(group.basisId))
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
        }
        Text(photoGroupTitle(group, dimension))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text($r('app.string.home_custom_import_group_count', group.photos.length))
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))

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
    .onClick((): void => this.selectCustomImportTarget(dimension, group))
  }

  /** 底部手势区避让高度：放进滚动内容尾部，列表本身贴屏幕底边（同写信页影像库）。 */
  private customImportBottomInset(): number {
    return Math.max(24, this.navigationIndicatorHeight + 8);
  }

  @Builder
  customImportDimensionStage() {
    Column({ space: 12 }) {
      Column({ space: 6 }) {
        Text($r('app.string.home_custom_import'))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.floating_card_text'))
        Text($r('app.string.home_custom_import_hint'))
          .fontSize(13)
          .lineHeight(19)
          .fontColor($r('sys.color.font_secondary'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Column({ space: 8 }) {
        this.customImportOption(PHOTO_DIM_TIME, $r('app.string.time_photo_dim_time'),
          $r('app.string.home_custom_import_time_desc'), $r('sys.symbol.clock'))
        this.customImportOption(PHOTO_DIM_PLACE, $r('app.string.time_photo_dim_place'),
          $r('app.string.home_custom_import_place_desc'), $r('sys.symbol.location_north_up_right'))
        this.customImportOption(PHOTO_DIM_THEME, $r('app.string.time_photo_dim_theme'),
          $r('app.string.home_custom_import_theme_desc'), $r('sys.symbol.folder'))
      }
      .width('100%')
    }
    .width('100%')
    .padding({ bottom: this.customImportBottomInset() })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  customImportTargetStage(dimension: number) {
    Column({ space: 2 }) {
      Text(dimension === PHOTO_DIM_PLACE ? $r('app.string.home_custom_import_choose_place') :
        $r('app.string.home_custom_import_choose_theme'))
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.floating_card_text'))
      Text($r('app.string.home_custom_import_target_hint'))
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)

    if (this.customImportTargetGroups().length === 0) {
      Column() {
        Column({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.picture'))
            .fontSize(28)
            .fontColor([$r('sys.color.icon_secondary')])
          Text($r('app.string.home_custom_import_no_groups'))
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
    } else {
      Scroll() {
        Column({ space: 8 }) {
          ForEach(this.customImportTargetGroups(), (group: PhotoGroup, index: number) => {
            this.customImportGroupRow(group, dimension)
          }, (group: PhotoGroup, index: number): string =>
            `${dimension}:${photoGroupKey(group, index)}`)
        }
        .width('100%')
        .padding({ bottom: this.customImportBottomInset() })
      }
      .width('100%')
      .constraintSize({ maxHeight: 360 + this.customImportBottomInset() })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    }
  }

  @Builder
  customImportSheet() {
    Column({ space: 12 }) {
      ForEach([this.customImportStage], (stage: number) => {
        if (stage < 0) {
          this.customImportDimensionStage()
        } else {
          this.customImportTargetStage(stage)
        }
      }, (stage: number): string => stage.toString())
    }
    .width('100%')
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
