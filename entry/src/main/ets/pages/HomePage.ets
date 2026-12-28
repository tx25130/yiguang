import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { common } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { BasicPrefetcher, SymbolGlyphModifier } from '@kit.ArkUI';
import { BlurredTitlePage, CONTENT_MAX_WIDTH, PAGE_SIDE_PADDING, TITLE_LIST_START_OFFSET } from '../components/BlurredTitlePage';
import { GlassCapsule } from '../components/GlassCapsule';
import { TitlePageTabs } from '../components/TitlePageTabs';
import { TravelPhoto, PhotoGroup, TravelDeleteOutcome, ImportOutcome, ImportPickerPreset, importFromUris, loadPhotos, savePhotos, removePhotos, showImportResult, requestMediaLocationPermission, discardImportedPhotos, buildImportPickerPreset, filterNewImportUris } from '../common/TravelLibrary';
import {
  photoGroupA11yName, photoGroupKey, photoGroupTitle, resolvePhotoGroups, themeBasisTitle
} from '../common/PhotoGrouping';
import { PhotoGroupDataSource } from '../common/PhotoGroupDataSource';
import { PhotoCard } from '../components/PhotoCard';
import { PhotoPreview, PhotoPreviewOrigin } from '../components/PhotoPreview';
import { KEY_DEFAULT_TITLE, DEFAULT_TITLE_INDEX, titleIndexFromKey } from '../common/DefaultTitle';
import { KEY_PREVIEW_BACKDROP } from '../common/PreviewBackdrop';
import { currentConfirmDialogMaterial, DEFAULT_SHEET_STYLE, KEY_SHEET_STYLE, popupMaterial } from '../common/SheetMaterial';
import { PhotoPreloader } from '../common/PhotoPreloader';
import { fullScreenFadeTransition } from '../common/TransitionTiming';
import { KEY_SHARE_IMPORT_TICK, takePendingSharedImportUris, requeueSharedImportUris } from '../common/ShareImport';
import { isHomeImportShareHintShown, markHomeImportShareHintShown } from '../common/ImportShareHint';

const INACTIVE_TITLE_OPACITY: number = 0.58;
const CARD_GAP: number = 12;
const PHOTO_GRID_COLUMNS: number = 3;
const PHOTO_GRID_GAP: number = 8;
const HEADER_ICON_SIZE: number = 20;
const PHOTO_SELECTION_SIZE: number = 16;
const PHOTO_SELECTION_INSET: number = 5;
const LOCATION_DIMENSION_INDEX: number = 1;
const DELETE_BATCH_LIMIT: number = 50;
// 滑动多选：横向位移超过此阈值且大于纵向位移才判定为滑动（vp）；未超过视为点按，走列表命中逻辑。
const SLIDE_SELECT_THRESHOLD: number = 12;

/** 命中结果：照片 + 被命中卡片的真实窗口矩形（vp，供预览飞入起点）。 */
interface PhotoHit {
  photo: TravelPhoto;
  origin: PhotoPreviewOrigin;
}
// 分享临时目录名（tempDir 下，系统清理）；照片从这里换共享 URI 供接收应用读取。
const SHARE_TMP_DIR: string = 'share_tmp';

@Component
export struct HomePage {
  @Prop bottomInset: number = 0;
  @Prop @Watch('scrollToTop') scrollTopRequest: number = 0;
  @Link @Watch('onMultiSelectingChange') multiSelecting: boolean;
  @StorageLink(KEY_DEFAULT_TITLE) defaultTitleKey: string = 'place';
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
  private libraryScrollers: Scroller[] = [new Scroller(), new Scroller(), new Scroller()];
  private tabsScroller: Scroller = new Scroller();
  private pageTabsController: TabsController = new TabsController();
  private photoGroupDataSources: PhotoGroupDataSource[] = [
    new PhotoGroupDataSource(),
    new PhotoGroupDataSource(),
    new PhotoGroupDataSource()
  ];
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
  // 图片点击展开预览（照 purapily FullImagePreview）：当前预览列表/索引/一镜到底起点矩形。
  @State private previewVisible: boolean = false;
  @State private previewPhotos: TravelPhoto[] = [];
  @State private previewIndex: number = 0;
  @State private previewOrigin: PhotoPreviewOrigin = { x: 0, y: 0, w: 0, h: 0 };

  private scrollToTop(): void {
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

  private async openImportPicker(): Promise<void> {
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
      // 打开图库选择器前读取影像库：已记录 sourceUri 的照片作为预选，便于辨认已导入项。
      const existing: TravelPhoto[] = await loadPhotos(ctx, true);
      const preset: ImportPickerPreset = buildImportPickerPreset(existing);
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
      const mediaLocationGranted: boolean = await requestMediaLocationPermission(ctx);
      await this.importUris(ctx, newUris, true, !mediaLocationGranted);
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
    mediaLocationDenied: boolean = false): Promise<void> {
    if (showProgress) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_import_in_progress') });
    }
    await this.loadingPhotos;
    const current: TravelPhoto[] = await loadPhotos(ctx, true);
    const outcome: ImportOutcome = await importFromUris(ctx, uris, current);
    const addedCount: number = outcome.added.length;
    if (addedCount > 0) {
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
      // 新导入照片在缓存剩余容量内预解码（上限 50，不重复解码）。
      PhotoPreloader.getInstance().preload(outcome.added, 50);
      this.goToTab(0);
    } else if (outcome.backfilledSourceUri) {
      // 重选旧照片回填了 sourceUri：无新增时也持久化，下次打开选择器可预选。
      try {
        await savePhotos(ctx, current);
      } catch {
        // 回填失败不影响本次重复提示，下次重选仍可再回填。
      }
    }
    showImportResult(this.getUIContext(), ctx, outcome, mediaLocationDenied, (failed: string[]): void => {
      this.retryFailedImports(failed, mediaLocationDenied);
    });
  }

  /** 重试上次导入失败的项并合并结果；重试中再次出现失败会再次弹出汇总对话框。 */
  private async retryFailedImports(uris: string[], denied: boolean): Promise<void> {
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
      await this.importUris(ctx, uris, true, denied);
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
      // 索引已持久化成功：同步驱逐预解码缓存，释放被删照片的 PixelMap。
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
          this.activatePhoto(dim, hit.photo, hit.origin);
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

  private activatePhoto(dim: number, photo: TravelPhoto, origin?: PhotoPreviewOrigin): void {
    // 供 List 点按与焦点/辅助激活共用：多选态切换选中，否则打开预览。
    if (this.multiSelecting) {
      this.setPhotosSelected([photo], !this.selectedPhotoIds.has(photo.id));
    } else {
      this.openPreview(dim, photo, origin);
    }
  }

  /** 打开图片预览：当前维度全部照片为预览列表，被点照片为初始项；
   *  起点矩形使用命中卡片的实时窗口矩形（拿不到时退化为 0.6 中心缩放）。 */
  private openPreview(dim: number, photo: TravelPhoto, origin?: PhotoPreviewOrigin): void {
    const sequence: TravelPhoto[] = [];
    for (const group of this.groups(dim)) {
      for (const item of group.photos) {
        sequence.push(item);
      }
    }
    const index: number = sequence.findIndex((item: TravelPhoto): boolean => item.id === photo.id);
    if (index < 0) {
      return;
    }
    this.previewPhotos = sequence;
    this.previewIndex = index;
    this.previewOrigin = origin ?? { x: 0, y: 0, w: 0, h: 0 };
    this.previewVisible = true;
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
      const cardX: number = gridX + col * stridePx;
      const cardY: number = gridY + row * stridePx;
      return {
        photo: group.photos[index],
        origin: {
          x: uiContext.px2vp(cardX),
          y: uiContext.px2vp(cardY),
          w: uiContext.px2vp(cardPx),
          h: uiContext.px2vp(cardPx)
        }
      };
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
    if (this.selectedPhotoIds.size === 0) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.home_delete_no_selection') });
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

  /** 拉起系统分享面板分享应用信息（照 hmos_sample ShareUtil 官方示例：SharedData + ShareController.show）。 */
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
      title: ctx.resourceManager.getStringSync($r('app.string.home_share').id)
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
    this.setPhotosSelected(this.travelPhotos, !this.arePhotosSelected(this.travelPhotos));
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
      if (this.travelPhotos.length === 0) {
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
                      onSelect: (p: TravelPhoto): void => this.activatePhoto(dim, p)
                    })
                  }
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
    .onScrollIndex((start: number, end: number) => {
      // 动态预加载：通知 BasicPrefetcher 当前可视区范围，触发 prefetch/cancel
      this.prefetchers[dim].visibleAreaChanged(start, end);
    })
    // 系统图库式滑动多选：List 内建滚动会抢消费 PanGesture（实机诊断：priorityGesture 的 Pan 不触发、
    // onTouch 触摸流可达），故用 onTouch 事件流实现——Down 记起点、Move 超阈值锁横向后逐卡命中、Up 结束。
    .onTouch((event: TouchEvent): void => this.onSlideTouch(event, dim))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  /** 分享入口统一由多功能菜单触发：多选态分享选中照片，非多选分享应用信息。 */
  private onShareMenuAction(): void {
    if (this.multiSelecting) {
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

  /** 首页右上角多功能按钮的系统菜单内容：首页设置（默认页签/图片预览背景）+ 分享。 */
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
  headerButton(icon: Resource, a11y: Resource, cb: () => void, useMediaIcon: boolean = false) {
    Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      if (useMediaIcon) {
        Image(icon)
          .width(HEADER_ICON_SIZE)
          .height(HEADER_ICON_SIZE)
          .fillColor($r('sys.color.icon_emphasize'))
      } else {
        SymbolGlyph(icon)
          .fontSize(HEADER_ICON_SIZE)
          .fontColor([$r('sys.color.icon_emphasize')])
      }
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

  /** 把当前选中的页签滚动到可视区中间（点页签或滑内容页都会触发）。 */
  private scrollTabsToActive(): void {
    try {
      this.tabsScroller.scrollToIndex(this.mainIndex, true, ScrollAlign.CENTER);
    } catch (err) {
      console.info(`[HomePage] scrollTabsToActive failed: ${JSON.stringify(err)}`);
    }
  }

  private applyTabIndex(index: number): void {
    this.mainIndex = index;
    this.dimension = index;
    this.scrollTabsToActive();
  }

  private goToTab(index: number): void {
    // 先同步当前页签状态：TitlePageTabs.initialIndex 为 @Prop，父组件因数据刷新（如导入）重渲染时
    // 必须已经指向目标页签，否则 Tabs 会被旧的 index 值拉回原页。
    this.mainIndex = index;
    this.dimension = index;
    try {
      this.pageTabsController.changeIndex(index);
    } catch (err) {
      console.info(`[HomePage] goToTab changeIndex failed: ${JSON.stringify(err)}`);
    }
    this.scrollTabsToActive();
  }

  @Builder
  navTab(label: ResourceStr, index: number) {
    Column() {
      Text(label)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.mainIndex === index
          ? $r('sys.color.font_emphasize') : $r('app.color.floating_card_text'))
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .opacity(this.mainIndex === index ? 1 : INACTIVE_TITLE_OPACITY)
    }
    .height('100%')
    .constraintSize({ minWidth: 62 })
    .padding({ left: 10, right: 10 })
    .justifyContent(FlexAlign.Center)
    .accessibilitySelected(this.mainIndex === index)
    .onClick(() => this.goToTab(index))
  }

  @Builder
  headerContent() {
    Row() {
      List({ space: 0, scroller: this.tabsScroller }) {
        ListItem() {
          this.navTab('时间', 0)
        }
        ListItem() {
          this.navTab('地点', 1)
        }
        ListItem() {
          this.navTab('主题', 2)
        }
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .height('100%')
      .onAppear(() => {
        this.scrollTabsToActive();
      })

      GlassCapsule({
        capsuleWidth: 120,
        capsuleHeight: 40,
        content: (): void => {
          this.capsuleActions();
        }
      })
      .margin({ left: 8 })
    }
    .width('100%')
    .height('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  capsuleActions() {
    Row() {
      if (!this.multiSelecting) {
        this.headerButton($r('sys.symbol.checkmark_square'), $r('app.string.home_multi_select'),
          (): void => this.onPhotoSelectionAction(), false)
      } else if (this.arePhotosSelected(this.travelPhotos)) {
        this.headerButton($r('sys.symbol.checkmark_circle_fill'), $r('app.string.home_deselect_all_photos'),
          (): void => this.onPhotoSelectionAction(), false)
      } else {
        this.headerButton($r('sys.media.ohos_ic_public_select_all'), $r('app.string.home_select_all_photos'),
          (): void => this.onPhotoSelectionAction(), true)
      }
      // 中间按钮：多选态为删除，非多选态为导入。
      if (this.multiSelecting) {
        this.headerButton($r('sys.symbol.trash'), $r('app.string.home_delete_photos'), (): void => {
          this.onDeletePhotosAction();
        }, false)
      } else {
        this.headerButton($r('sys.symbol.plus'), $r('app.string.home_import_photos'), (): void => {
          this.importPhotos();
        }, false)
      }
      // 右侧多功能按钮：系统菜单弹窗承载分享（多选态分享选中照片，非多选分享应用信息）。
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
    BlurredTitlePage({
      scrollers: this.libraryScrollers,
      titleContent: (): void => this.headerContent(),
      pageContent: (): void => this.pageBody()
    })
    // 图片点击展开预览（照 purapily FullImagePreview）：bindContentCover 全屏覆盖层挂在本组件（状态持有方），
    // $$this.previewVisible 在调用方合法；PhotoPreview 内部对 this.isShow 用 $$ 会 ReferenceError（实机 jscrash 归因）。
    // 单击/手势关闭经 onPreviewDisappear 翻 false；PhotoPreview 的 build 即全屏预览 UI 本身。
    .bindContentCover($$this.previewVisible, this.previewContent(), {
      transition: fullScreenFadeTransition(),
      onDisappear: (): void => {
        if (!this.previewVisible) {
          this.previewPhotos = [];
        }
      }
    })
  }

  /** 预览全屏内容：渲染 PhotoPreview（build 即全屏预览 UI，由 bindContentCover 承载）。 */
  @Builder
  previewContent() {
    PhotoPreview({
      isShow: this.previewVisible,
      photos: this.previewPhotos,
      initialIndex: this.previewIndex,
      origin: this.previewOrigin,
      onPreviewDisappear: (): void => {
        this.previewVisible = false;
      }
    })
  }
}
