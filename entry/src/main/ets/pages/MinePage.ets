import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { image } from '@kit.ImageKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { fileUri } from '@kit.CoreFileKit';
import { PhotoGroup, TravelPhoto, loadPhotos, photoLabel } from '../common/TravelLibrary';
import { PhotoPreloader } from '../common/PhotoPreloader';
import {
  PHOTO_DIM_PLACE, PHOTO_DIM_THEME, PHOTO_DIM_TIME, photoGroupKey, photoGroupTitle,
  resolvePhotoGroups, themeBasisTitle
} from '../common/PhotoGrouping';
import { KEY_HERO_SWITCH_ANIMATION, DEFAULT_HERO_SWITCH_ANIMATION, heroSwitchTransition } from '../common/HeroSwitchAnimation';
import {
  arrivedImportedLetterIds, loadMailboxRevealSeen, saveMailboxRevealSeen, withoutLetterIds
} from '../common/MailboxReveal';
import { KEY_MAILBOX_NAME, MAILBOX_NAME_MAX_LENGTH, normalizeMailboxName, saveMailboxNameSetting } from '../common/MailboxName';
import { DEFAULT_COLLECTION_TAB, KEY_COLLECTION_DEFAULT_TAB, normalizeCollectionDefaultTab } from '../common/CollectionDefault';
import {
  currentConfirmDialogMaterial, currentPopupMaterial, DEFAULT_SHEET_STYLE, KEY_SHEET_STYLE, normalizeSheetStyle
} from '../common/SheetMaterial';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { display, window, uiMaterial, SymbolGlyphModifier } from '@kit.ArkUI';
import { motion as holdingMotion } from '@kit.MultimodalAwarenessKit';
import {
  loadMailboxWriteFabPosition, saveMailboxWriteFabPosition,
  WRITE_FAB_SIDE_INSET, WRITE_FAB_SIZE, WRITE_FAB_TOP_RESERVE
} from '../common/MailboxWriteFab';
import { BlurredTitlePage, CONTENT_MAX_WIDTH, PAGE_SIDE_PADDING, TITLE_LIST_START_OFFSET } from '../components/BlurredTitlePage';
import {
  BottomSheetHeader, BottomSheetScrollLayout, BOTTOM_SHEET_SIDE_PADDING, bottomSheetContentEndOffset
} from '../components/BottomSheetHeader';
import { GlassCapsule } from '../components/GlassCapsule';
import { immersiveCapsuleMaterial } from '../common/ImmersiveMaterial';
import { PhotoPreview } from '../components/PhotoPreview';
import { RefreshableList } from '../components/RefreshableList';
import { ScrollableTitleTabs, TitlePageTabs } from '../components/TitlePageTabs';
import {
  TimeLetter, TimeMailboxStats, TimeMailboxFilter,
  calculateMailboxStats, filterLetters, saveLetters, saveLettersSnapshot,
  getStampPreview, getFootprintLetters, getLetterPhotoPaths, getLetterPhotoSourceIds,
  applyLetterPhotoSelection,
  TimeMood, getTimeMoods, formatCountdown, formatDateTime, createDraft, createReplyDraft, copyLetter, updateLetterArrival,
  getMinimumArriveTime
} from '../common/TimeLetter';
import {
  allocateLetterPhotoPath, cleanupLetterPhotoDir, copyPhotoToPath, copyUriToPath, deleteFileQuietly,
  loadLettersWithPhotoMigration, removeLetterPhotoDir
} from '../common/LetterPhotoStore';
import {
  chooseAndImportLetterSharePackage, exportLetterSharePackage, importLetterSharePackageFromUri,
  LetterShareExportResult, LetterShareImportResult
} from '../common/LetterShare';
import { shareAppIntro } from '../common/AppShare';
import { LetterKnockShareController, knockShareTargetKey } from '../common/LetterKnockShare';
import {
  BackupRestoreSession, clearPendingBackupRestoreSession, discardBackupRestore,
  prepareBackupRestoreFromUri, setPendingBackupRestoreSession
} from '../common/LocalBackup';
import {
  KEY_OPEN_FILE_IMPORT_TICK, PendingOpenFile, requeuePendingOpenFiles, takePendingOpenFiles
} from '../common/OpenFileImport';
import {
  getAllPaperTemplates, getPaperCategories, getPaperRecommendations,
  TimePaperCategory, TimePaperRecommendation, TimePaperTemplate
} from '../common/TimePaper';
import { loadSelfCard, parseSolarDate } from '../common/SelfCard';
import { fullScreenFadeTransition } from '../common/TransitionTiming';
import { syncLetterReminders } from '../common/LetterReminder';
import { FootprintTimelineDataSource } from '../common/FootprintTimelineDataSource';
import { FootprintTimelineCard } from '../components/FootprintTimelineCard';
import {
  SystemCalendarEvent, formatSystemEventTimeRange, hasWholeCalendarReadPermission,
  isCalendarReadPermissionGranted, isCalendarWritePermissionGranted, isYiguangCalendarEvent,
  loadSystemCalendarEvents, openSystemCalendarEvent,
  requestCalendarReadPermission, requestCalendarReadPermissionOnSetting,
  requestScheduleCalendarPermissions, requestWholeCalendarReadPermission, systemEventsOnDay
} from '../common/SystemCalendar';
import {
  deleteYiguangSchedule,
  KEY_SCHEDULE_CREATED_DAY,
  ScheduleEditRouteParams,
  syncSchedulesFromCalendar
} from '../common/ScheduleStore';
import { refreshHomeCardForms } from '../common/HomeCard';
import { KEY_WIDGET_NAV_TICK, KEY_WIDGET_CALENDAR_HANDLED_TICK } from '../common/WidgetRoute';
import {
  clearWritingReminderDate, KEY_REMINDER_MAILBOX_NAV_TICK, KEY_REMINDER_MAILBOX_HANDLED_TICK,
  pendingWritingReminderDate, pendingWritingReminderRecommendationId
} from '../common/ReminderRoute';

const INACTIVE_TITLE_OPACITY: number = 0.58;
const MAILBOX_COVER_ASPECT_RATIO: number = 16 / 9;
const MAILBOX_SLOT_BOTTOM_MARGIN: number = 18;
const MAILBOX_SLOT_CENTER_INSET: number = 32;
const MAILBOX_SPRITE_HEIGHT: number = 44;
const MAILBOX_PINNED_WRAPPER_HEIGHT: number = 86;
const MAILBOX_PINNED_CARD_HEIGHT: number = 76;

@Component
export struct MinePage {
  @Prop bottomInset: number = 0;
  @Consume navigationIndicatorHeight: number;
  @Prop @Watch('scrollTop') scrollTopRequest: number = 0;
  @Prop @Watch('onTabActiveChange') pageActive: boolean = false;
  @Prop @Watch('onRouteResume') routeResumeTick: number = 0;
  /** 页面处于前台（Ability 未退后台、未被二级页覆盖）；离开时注销碰一碰监听。 */
  @Prop @Watch('onKnockShareStateChange') appVisible: boolean = true;

  @State private currentColumnIndex: number = 0;
  @State @Watch('onMailboxChange') private letters: TimeLetter[] = [];
  @State @Watch('onMailboxFilterChange') private mailboxFilter: TimeMailboxFilter = 'arrived';
  @State private revealedIds: string[] = [];
  @State private pinnedAreaHeight: number = 0;
  @State private mailboxHeadHeight: number = 207;
  @State private mailboxCoverHeight: number = 207;
  @State private revealSpriteVisible: boolean = false;
  @State private revealSpriteOpacity: number = 0;
  @State private revealSpriteX: number = 0;
  @State private revealSpriteY: number = 0;
  @State private revealSpriteScale: number = 1;
  @State private revealSpriteRotate: number = 0;
  @State private revealSpriteGlow: number = 0;
  @State private revealSpriteImage: ResourceStr = $r('app.media.discover_lake_autumn');
  @State private revealSlotGlow: number = 0;
  @State private revealSlotGlowScale: number = 1;
  @State private revealRippleVisible: boolean = false;
  @State private revealRippleOpacity: number = 0;
  @State private revealRippleScale: number = 0.6;
  @State private revealAnimating: boolean = false;
  @State private revealPulseId: string = '';
  @State private revealPulseRadius: number = 0;

  private pageTabsController: TabsController = new TabsController();
  private columnScrollers: Scroller[] = [new Scroller(), new Scroller(), new Scroller()];
  private letterScroller: Scroller = new Scroller();
  private bodyController: TextAreaController = new TextAreaController();

  @StorageLink(KEY_HERO_SWITCH_ANIMATION) motion: string = DEFAULT_HERO_SWITCH_ANIMATION;
  @StorageLink(KEY_MAILBOX_NAME) mailboxName: string = '';
  @StorageLink(KEY_COLLECTION_DEFAULT_TAB) @Watch('onCollectionDefaultTabChange') collectionDefaultTab: string =
    DEFAULT_COLLECTION_TAB;
  @StorageLink(KEY_OPEN_FILE_IMPORT_TICK) @Watch('onOpenFileImportTickChange') openFileImportTick: number = 0;
  private openFileRetryTimer: number = -1;
  private openFileProcessing: boolean = false;
  @StorageLink(KEY_SHEET_STYLE) sheetStyleKey: string = DEFAULT_SHEET_STYLE;
  @State private mailboxNameSheetVisible: boolean = false;
  @State private mailboxNameDraft: string = '';
  @Link @Watch('onMailboxSelectingChange') mailboxSelecting: boolean;
  @State @Watch('onKnockShareStateChange') private selectedLetterIds: Set<string> = new Set<string>();
  @State private mailboxBusy: boolean = false;
  /** 桌面卡片点击信号：切到日历栏，同一次请求只处理一次。 */
  @StorageLink(KEY_WIDGET_NAV_TICK) @Watch('onWidgetNavTickChange') widgetNavTick: number = 0;
  /** 代理通知点击信号：切到信箱栏，同一次请求只处理一次。 */
  @StorageLink(KEY_REMINDER_MAILBOX_NAV_TICK) @Watch('onReminderMailboxNavTickChange')
  reminderMailboxNavTick: number = 0;
  @State private panelKind: string = 'paper';
  @State private paperRecommendations: TimePaperRecommendation[] = [];
  @State private activePaperRecommendation: TimePaperRecommendation | undefined = undefined;
  @State private statusBarHeight: number = 0;
  @State private now: number = Date.now();
  @State private day: number = Date.now();
  @State private systemEvents: SystemCalendarEvent[] = [];
  @State private calendarPermissionGranted: boolean = false;
  @State private calendarPermissionDenied: boolean = false;
  private calendarPermissionRequested: boolean = false;
  private calendarLoadedMonth: string = '';
  private calendarLoadSeq: number = 0;
  @State private ready: boolean = false;
  @State private closing: boolean = false;
  @State private busy: boolean = false;
  @State @Watch('onKnockShareStateChange') private visible: boolean = false;
  @State private sheet: boolean = false;
  @State private editorSheetContentInset: number = 0;
  @State private calPicked: boolean = false;
  @State @Watch('onKnockShareStateChange') private active: TimeLetter = createDraft('', '', 0, 'default', 'calm');
  @State private favoriteIconScale: number = 1;
  @State private collectionSubTab: string = DEFAULT_COLLECTION_TAB;
  @State private photos: TravelPhoto[] = [];
  @State private photoDimension: number = PHOTO_DIM_TIME;
  @State private photoThumbsTick: number = 0;
  @State private photoMultiSelect: boolean = false;
  @State private replyOriginTime: number = 0;
  @State private photoImporting: boolean = false;
  @State private letterPreviewVisible: boolean = false;
  @State private letterPreviewPhotos: TravelPhoto[] = [];
  @State private letterPreviewIndex: number = 0;
  @State private writeFabLeft: number = -1;
  @State private writeFabBottom: number = -1;
  @State private writeFabDragX: number = 0;
  @State private writeFabDragY: number = 0;
  @State private writeFabDragging: boolean = false;
  @State private viewportWidth: number = 0;
  @State private viewportHeight: number = 0;
  private writeFabDragStartLeft: number = 0;
  private writeFabDragStartBottom: number = 0;
  private writeFabLastDragEndAt: number = 0;
  private pendingGripSide: string = '';
  private gripHand: holdingMotion.HoldingHandStatus = holdingMotion.HoldingHandStatus.UNKNOWN_STATUS;
  private gripCallback: ((status: holdingMotion.HoldingHandStatus) => void) | null = null;
  private clock: number = -1;
  private autosave: number = -1;
  private pendingWrites: number = 0;
  private arrivalDirty: boolean = false;
  private writeVersion: number = 0;
  private draftEdited: boolean = false;
  private openingWritingReminder: boolean = false;
  private detached: boolean = false;
  private retryArrivalAfter: number = 0;
  private photoCopying: boolean = false;
  private pendingPhotoPaths: Set<string> = new Set<string>();
  private papers: TimePaperTemplate[] = getAllPaperTemplates();
  private paperCategories: TimePaperCategory[] = getPaperCategories();
  private moods: TimeMood[] = getTimeMoods();
  private footprintDataSource: FootprintTimelineDataSource = new FootprintTimelineDataSource();
  private titleLabels: ResourceStr[] = [
    $r('app.string.time_mailbox'), $r('app.string.time_calendar'), $r('app.string.time_collection')
  ];
  private revealSeenIds: string[] = [];
  private revealQueue: TimeLetter[] = [];
  private revealCurrent?: TimeLetter;
  private revealTimers: number[] = [];
  private keyboardHeightPx: number = 0;
  @State private editorKeyboardInset: number = 0;
  private bodyFocused: boolean = false;
  private caretRevealTimer: number = -1;
  private keyboardWindow?: window.Window;
  private keyboardHeightListener?: (height: number) => void;
  private knockShareController?: LetterKnockShareController;

  private contextForLetters(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toast(message: Resource): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  aboutToAppear(): void {
    this.detached = false;
    this.revealSeenIds = loadMailboxRevealSeen(this.contextForLetters());
    this.collectionSubTab = normalizeCollectionDefaultTab(this.collectionDefaultTab);
    this.knockShareController = new LetterKnockShareController(this.contextForLetters(), (): void => {
      if (!this.detached) {
        this.toast($r('app.string.time_letter_share_failed'));
      }
    });
    this.reload();
    this.scheduleOpenFileConsume(0);
    this.handleWidgetOpenFromCard();
    this.handleOpenReminderMailbox();
    this.loadStatusBarHeight();
    this.bindKeyboardHeight();
    this.loadWriteFabState();
    this.subscribeHoldingHand();
    this.clock = setInterval(() => this.tick(), 1000);
  }

  private onKnockShareStateChange(): void {
    this.syncLetterKnockShare();
  }

  /** 同步碰一碰分享目标：优先阅读中的已抵达信件，其次信箱多选选中的信件。 */
  private syncLetterKnockShare(): void {
    const controller: LetterKnockShareController | undefined = this.knockShareController;
    if (controller === undefined || this.detached) {
      return;
    }
    const enabled: boolean = this.pageActive && this.appVisible && !this.closing;
    controller.setEnabled(enabled);
    if (!enabled) {
      return;
    }
    if (this.visible && this.active.status === 'arrived') {
      const letter: TimeLetter = copyLetter(this.active);
      controller.updateTarget('single:' + letter.id, [letter]);
      return;
    }
    if (!this.visible && this.mailboxSelecting && this.currentColumnIndex === 0 &&
      this.selectedLetterIds.size > 0) {
      const selected: TimeLetter[] = this.letters.filter((letter: TimeLetter): boolean =>
        this.selectedLetterIds.has(letter.id));
      if (selected.length > 0) {
        controller.updateTarget('multi:' + knockShareTargetKey(selected), selected);
        return;
      }
    }
    controller.clearTarget();
  }

  private onWidgetNavTickChange(): void {
    this.handleWidgetOpenFromCard();
  }

  private onReminderMailboxNavTickChange(): void {
    this.handleOpenReminderMailbox();
  }

  /** 点击代理通知后切到信箱栏（column 0）；若首次构建前触发则同步 currentColumnIndex 使首帧生效。 */
  private handleOpenReminderMailbox(): void {
    if (this.reminderMailboxNavTick <= 0) {
      return;
    }
    const handled: number = AppStorage.get<number>(KEY_REMINDER_MAILBOX_HANDLED_TICK) ?? 0;
    if (this.reminderMailboxNavTick <= handled) {
      return;
    }
    AppStorage.setOrCreate<number>(KEY_REMINDER_MAILBOX_HANDLED_TICK, this.reminderMailboxNavTick);
    this.selectMailboxColumn();
  }

  private selectMailboxColumn(): void {
    const target: number = 0;
    const changed: boolean = this.currentColumnIndex !== target;
    this.currentColumnIndex = target;
    if (changed) {
      try {
        this.pageTabsController.changeIndex(target);
      } catch {
        // 首次构建前 controller 尚未绑定：currentColumnIndex 已置为信箱栏，initialIndex 使首帧即显示信箱。
      }
    }
    if (this.pageActive && this.ready) {
      this.checkMailboxReveal();
    }
  }

  /** 桌面卡片点击后切到日历栏；若首次构建前触发则同步 currentColumnIndex 供 initialIndex 首帧生效。 */
  private handleWidgetOpenFromCard(): void {
    if (this.widgetNavTick <= 0) {
      return;
    }
    const handled: number = AppStorage.get<number>(KEY_WIDGET_CALENDAR_HANDLED_TICK) ?? 0;
    if (this.widgetNavTick <= handled) {
      return;
    }
    AppStorage.setOrCreate<number>(KEY_WIDGET_CALENDAR_HANDLED_TICK, this.widgetNavTick);
    this.selectCalendarColumn();
  }

  private selectCalendarColumn(): void {
    const target: number = 1;
    const changed: boolean = this.currentColumnIndex !== target;
    this.currentColumnIndex = target;
    if (changed) {
      try {
        this.pageTabsController.changeIndex(target);
      } catch {
        // 首次构建前 controller 尚未绑定：currentColumnIndex 已置为日历栏，initialIndex 使首帧即显示日历。
      }
    }
    this.cancelRevealAnimation();
    if (this.pageActive && this.ready) {
      this.syncSystemCalendarEvents(true).catch(() => {});
    }
  }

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

  private listStartOffset(): number {
    return TITLE_LIST_START_OFFSET + this.statusBarHeight;
  }

  /** 监听主窗口输入法高度：键盘弹出/收起时更新可视区下边界并重新定位光标。 */
  private async bindKeyboardHeight(): Promise<void> {
    try {
      const context = this.contextForLetters();
      const win = await window.getLastWindow(context);
      if (this.detached) return;
      this.keyboardWindow = win;
      try {
        this.knockShareController?.setWindowId(win.getWindowProperties().id);
      } catch {
        // 取不到主窗口 ID 时退回无 capability 的碰一碰注册。
      }
      const listener = (height: number): void => {
        const next: number = Number.isFinite(height) && height > 0 ? Math.round(height) : 0;
        if (this.keyboardHeightPx === next) return;
        this.keyboardHeightPx = next;
        if (next > 0) {
          this.revealCaret(80);
        } else {
          this.editorKeyboardInset = 0;
        }
      };
      this.keyboardHeightListener = listener;
      win.on('keyboardHeightChange', listener);
      try {
        const area = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD);
        const h: number = area && area.bottomRect ? area.bottomRect.height : 0;
        this.keyboardHeightPx = Number.isFinite(h) && h > 0 ? h : 0;
      } catch {
        this.keyboardHeightPx = 0;
      }
    } catch {
      this.keyboardHeightPx = 0;
    }
  }

  private unbindKeyboardHeight(): void {
    const win = this.keyboardWindow;
    const listener = this.keyboardHeightListener;
    this.keyboardWindow = undefined;
    this.keyboardHeightListener = undefined;
    this.keyboardHeightPx = 0;
    if (win && listener) {
      try {
        win.off('keyboardHeightChange', listener);
      } catch {
        // 窗口已销毁时忽略解绑异常。
      }
    }
  }

  /** 把光标所在行带进写信页可视区：List 接管滚动后需显式避开输入法键盘/底部工具条。 */
  private revealCaret(delay: number = 48): void {
    if (!this.bodyFocused || this.caretRevealTimer !== -1) return;
    this.caretRevealTimer = setTimeout(() => {
      this.caretRevealTimer = -1;
      if (this.detached || !this.visible || !this.bodyFocused) return;
      try {
        const caret = this.bodyController.getCaretOffset();
        if (!caret) return;
        const ui = this.getUIContext();
        const utils = ui.getComponentUtils();
        const body = utils.getRectangleById('letterBody');
        const list = utils.getRectangleById('letterList');
        const linePx: number = ui.vp2px(28);
        const topBound: number = list.windowOffset.y + ui.vp2px(this.listStartOffset()) + ui.vp2px(8);
        const listBottom: number = list.windowOffset.y + list.size.height;
        let bottomBound: number = listBottom - ui.vp2px(16);
        if (this.keyboardHeightPx > 0) {
          let screenHeightPx: number = listBottom;
          try {
            screenHeightPx = display.getDefaultDisplaySync().height;
          } catch {
            // 获取屏幕高度失败时沿用 List 底边作为窗口底边。
          }
          const keyboardTop: number = screenHeightPx - this.keyboardHeightPx;
          const inset: number = Math.ceil(ui.px2vp(Math.max(0, listBottom - keyboardTop)));
          if (inset !== this.editorKeyboardInset) {
            // 展开到安全区的 List 可能保有键盘背后的布局高度，先放开末端滚动范围。
            this.editorKeyboardInset = inset;
            this.revealCaret();
            return;
          }
          bottomBound = Math.min(listBottom, keyboardTop) - ui.vp2px(16);
        } else {
          const dockTop: number = listBottom - ui.vp2px(70 + this.navigationIndicatorHeight);
          if (dockTop < bottomBound) {
            bottomBound = dockTop;
          }
        }
        if (bottomBound <= topBound) return;
        const caretTop: number = body.windowOffset.y + caret.y;
        const caretBottom: number = caretTop + linePx;
        if (caretBottom > bottomBound) {
          this.letterScroller.scrollBy(0, ui.px2vp(caretBottom - bottomBound));
        } else if (caretTop < topBound) {
          this.letterScroller.scrollBy(0, -ui.px2vp(topBound - caretTop));
        }
      } catch {
        // 布局未就绪时拿不到组件矩形：本次不补偿，输入照常。
      }
    }, delay);
  }

  private tick(): void {
    this.now = Date.now();
    if (!this.ready || this.detached || this.busy || this.pendingWrites > 0) return;
    const writingDate: string = pendingWritingReminderDate();
    if (writingDate.length > 0 && !this.openingWritingReminder && !this.closing && !this.photoCopying &&
      this.pageActive && this.appVisible && this.isTimePageOnTop()) {
      this.openWritingReminder(writingDate).catch((err: Error): void => {
        console.error('[MinePage] open writing reminder failed: ' + JSON.stringify(err));
        clearWritingReminderDate(writingDate);
      });
      return;
    }
    if (this.letters.some((l: TimeLetter) => l.status === 'waiting' && l.arriveAt <= this.now)) {
      this.letters = updateLetterArrival(this.letters);
      this.arrivalDirty = true;
      this.scheduleReveal(() => { this.checkMailboxReveal(); }, 60);
    }
    // 先展示到期的信。持久化失败只推迟写回，不阻断其他信件的读取。
    if (!this.arrivalDirty || this.now < this.retryArrivalAfter) return;
    this.pendingWrites++;
    saveLetters(this.contextForLetters()).then((saved: TimeLetter[] | undefined) => {
      this.pendingWrites--;
      this.arrivalDirty = !saved;
      this.retryArrivalAfter = saved ? 0 : Date.now() + 30000;
    });
  }

  aboutToDisappear(): void {
    clearInterval(this.clock);
    clearTimeout(this.autosave);
    clearTimeout(this.caretRevealTimer);
    this.caretRevealTimer = -1;
    if (this.openFileRetryTimer !== -1) {
      clearTimeout(this.openFileRetryTimer);
      this.openFileRetryTimer = -1;
    }
    this.clearRevealTimers();
    this.knockShareController?.dispose();
    this.knockShareController = undefined;
    this.unbindKeyboardHeight();
    this.unsubscribeHoldingHand();
    this.detached = true;
    if (this.visible && !this.closing && this.active.status === 'draft' && this.hasDraft(this.active)) {
      this.persist(this.active);
    }
  }

  /** 初始化写信按钮视口并读取持久化位置。 */
  private loadWriteFabState(): void {
    try {
      const context = this.contextForLetters();
      const saved = loadMailboxWriteFabPosition(context);
      if (saved.left !== undefined) this.writeFabLeft = saved.left;
      if (saved.bottom !== undefined) this.writeFabBottom = saved.bottom;
    } catch {
      // 读取失败走默认位置。
    }
    try {
      const d = display.getDefaultDisplaySync();
      const w = this.getUIContext().px2vp(d.width);
      const h = this.getUIContext().px2vp(d.height);
      if (Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0) {
        this.viewportWidth = w;
        this.viewportHeight = h;
        this.applyPendingGripSide();
      }
    } catch {
      // 首帧视口留待根容器 onAreaChange 补全。
    }
  }

  private writeFabMinBottom(): number {
    return this.bottomInset + this.navigationIndicatorHeight;
  }

  private writeFabMaxBottom(): number {
    const topReserve = this.statusBarHeight + WRITE_FAB_TOP_RESERVE;
    const maxByTop = this.viewportHeight - WRITE_FAB_SIZE - topReserve;
    return Math.max(this.writeFabMinBottom(), maxByTop);
  }

  private clampWriteFabLeft(value: number): number {
    if (this.viewportWidth <= 0) return WRITE_FAB_SIDE_INSET;
    const max = Math.max(WRITE_FAB_SIDE_INSET, this.viewportWidth - WRITE_FAB_SIZE - WRITE_FAB_SIDE_INSET);
    return Math.min(max, Math.max(WRITE_FAB_SIDE_INSET, value));
  }

  private clampWriteFabBottom(value: number): number {
    const min = this.writeFabMinBottom();
    const max = this.writeFabMaxBottom();
    if (max <= min) return min;
    return Math.min(max, Math.max(min, value));
  }

  private currentWriteFabLeft(): number {
    const left = this.writeFabLeft >= 0 ? this.writeFabLeft : this.writeFabDefaultLeft();
    return this.clampWriteFabLeft(left);
  }

  private writeFabDefaultLeft(): number {
    if (this.viewportWidth <= 0) return WRITE_FAB_SIDE_INSET;
    return Math.max(WRITE_FAB_SIDE_INSET, this.viewportWidth - WRITE_FAB_SIZE - WRITE_FAB_SIDE_INSET);
  }

  private currentWriteFabBottom(): number {
    const bottom = this.writeFabBottom >= 0 ? this.writeFabBottom : this.writeFabMinBottom();
    return this.clampWriteFabBottom(bottom);
  }

  private persistWriteFabPosition(left: number, bottom: number): void {
    try {
      saveMailboxWriteFabPosition(this.contextForLetters(), left, bottom);
    } catch {
      // 持久化失败不影响当前会话。
    }
  }

  private onRootAreaChange(newValue: Area): void {
    const w = Number(newValue.width);
    const h = Number(newValue.height);
    if (Number.isFinite(w) && w > 0) this.viewportWidth = w;
    if (Number.isFinite(h) && h > 0) this.viewportHeight = h;
    if (this.viewportWidth <= 0 || this.viewportHeight <= 0) return;
    if (this.writeFabLeft >= 0) {
      const clampedLeft = this.clampWriteFabLeft(this.writeFabLeft);
      if (clampedLeft !== this.writeFabLeft) this.writeFabLeft = clampedLeft;
    }
    if (this.writeFabBottom >= 0) {
      const clampedBottom = this.clampWriteFabBottom(this.writeFabBottom);
      if (clampedBottom !== this.writeFabBottom) this.writeFabBottom = clampedBottom;
    }
    this.applyPendingGripSide();
    if (this.gripHand === holdingMotion.HoldingHandStatus.LEFT_HAND_HELD) {
      this.applyGripSide('left');
    } else if (this.gripHand === holdingMotion.HoldingHandStatus.RIGHT_HAND_HELD) {
      this.applyGripSide('right');
    }
  }

  private startWriteFabDrag(): void {
    this.writeFabDragging = true;
    this.writeFabDragStartLeft = this.currentWriteFabLeft();
    this.writeFabDragStartBottom = this.currentWriteFabBottom();
    this.writeFabDragX = 0;
    this.writeFabDragY = 0;
  }

  private updateWriteFabDrag(event: GestureEvent): void {
    if (!this.writeFabDragging) return;
    const nextLeft = this.clampWriteFabLeft(this.writeFabDragStartLeft + event.offsetX);
    const nextBottom = this.clampWriteFabBottom(this.writeFabDragStartBottom - event.offsetY);
    this.writeFabDragX = nextLeft - this.writeFabDragStartLeft;
    this.writeFabDragY = this.writeFabDragStartBottom - nextBottom;
  }

  private endWriteFabDrag(commit: boolean): void {
    if (!this.writeFabDragging) return;
    this.writeFabDragging = false;
    // 轻微触摸抖动可能被识别为拖拽起止：没有实际位移时不写位置、不抑制随后点击。
    const moved: boolean = Math.abs(this.writeFabDragX) > 0.5 || Math.abs(this.writeFabDragY) > 0.5;
    if (commit && moved) {
      const left = this.clampWriteFabLeft(this.writeFabDragStartLeft + this.writeFabDragX);
      const bottom = this.clampWriteFabBottom(this.writeFabDragStartBottom - this.writeFabDragY);
      this.writeFabLeft = left;
      this.writeFabBottom = bottom;
      this.persistWriteFabPosition(left, bottom);
      this.writeFabLastDragEndAt = Date.now();
    }
    this.writeFabDragX = 0;
    this.writeFabDragY = 0;
  }

  private applyGripSide(side: string): void {
    if (this.viewportWidth <= 0) {
      this.pendingGripSide = side;
      return;
    }
    const target = side === 'left'
      ? WRITE_FAB_SIDE_INSET
      : this.clampWriteFabLeft(this.viewportWidth - WRITE_FAB_SIZE - WRITE_FAB_SIDE_INSET);
    const bottom = this.currentWriteFabBottom();
    if (this.writeFabLeft === target && this.writeFabBottom === bottom) return;
    const ui = this.getUIContext();
    ui.animateTo({ duration: 260, curve: Curve.FastOutSlowIn }, () => {
      this.writeFabLeft = target;
      this.writeFabBottom = bottom;
    });
    this.persistWriteFabPosition(target, bottom);
  }

  private applyPendingGripSide(): void {
    if (this.pendingGripSide === '' || this.viewportWidth <= 0) return;
    const side = this.pendingGripSide;
    this.pendingGripSide = '';
    this.applyGripSide(side);
  }

  /** 订阅智感握姿：左手握持靠左、右手握持靠右；不支持或未授权时静默保持可拖动。 */
  private subscribeHoldingHand(requestPermissionOnDenied: boolean = true): void {
    if (this.gripCallback || this.detached) return;
    if (!canIUse('SystemCapability.MultimodalAwareness.Motion')) return;
    const callback = (status: holdingMotion.HoldingHandStatus): void => {
      if (this.detached || this.writeFabDragging) return;
      if (status === holdingMotion.HoldingHandStatus.LEFT_HAND_HELD) {
        this.gripHand = status;
        this.applyGripSide('left');
      } else if (status === holdingMotion.HoldingHandStatus.RIGHT_HAND_HELD) {
        this.gripHand = status;
        this.applyGripSide('right');
      }
    };
    try {
      holdingMotion.on('holdingHandChanged', callback);
      this.gripCallback = callback;
    } catch (err) {
      this.gripCallback = null;
      const code = (err as BusinessError).code;
      // 权限未授予（201）时按需申请一次，授权成功后重试订阅；其余失败（如 801）直接静默降级。
      if (requestPermissionOnDenied && (code === 201 || code === 20100001)) {
        this.requestHoldingHandPermission();
      }
    }
  }

  private requestHoldingHandPermission(): void {
    try {
      const manager = abilityAccessCtrl.createAtManager();
      const permission: Permissions = 'ohos.permission.DETECT_GESTURE';
      manager.requestPermissionsFromUser(this.contextForLetters(), [permission])
        .then((): void => {
          if (!this.detached) this.subscribeHoldingHand(false);
        })
        .catch((): void => {
          // 用户拒绝或申请失败时不再重试，按钮维持普通可拖动。
        });
    } catch {
      // 无法发起申请时静默降级。
    }
  }

  private unsubscribeHoldingHand(): void {
    const callback = this.gripCallback;
    this.gripCallback = null;
    if (!callback) return;
    try {
      holdingMotion.off('holdingHandChanged', callback);
    } catch {
      // 页面销毁或能力不可用时忽略取消订阅异常。
    }
  }

  private async reload(): Promise<void> {
    if (this.busy || this.visible || this.pendingWrites > 0) return;
    this.busy = true;
    this.ready = false;
    try {
      this.letters = await loadLettersWithPhotoMigration(this.contextForLetters());
      this.ready = true;
      syncLetterReminders(this.contextForLetters(), this.letters).catch((err: Error) => {
        console.error('Failed to sync letter reminders: ' + JSON.stringify(err));
      });
    } catch {
      this.toast($r('app.string.time_refresh_failed'));
    } finally {
      this.busy = false;
      if (this.ready) {
        this.tick();
        this.initRevealed();
        this.checkMailboxReveal();
        if (this.pageActive && this.currentColumnIndex === 1) {
          this.syncSystemCalendarEvents(true).catch(() => {});
        }
      }
    }
  }

  private clearRevealTimers(): void {
    for (const timer of this.revealTimers) {
      clearTimeout(timer);
    }
    this.revealTimers = [];
  }

  private scheduleReveal(action: () => void, delay: number): void {
    const timer = setTimeout(() => {
      this.revealTimers = this.revealTimers.filter((id: number): boolean => id !== timer);
      action();
    }, delay);
    this.revealTimers.push(timer);
  }

  private isArrivedLetter(letter: TimeLetter): boolean {
    return letter.status === 'arrived';
  }

  /** 初始化已展示过掉落的已抵达信件（不按自然日重置；按到达时间倒序：最新在最上面）。 */
  private initRevealed(): void {
    const seenArrived: TimeLetter[] = this.letters.filter((l: TimeLetter): boolean =>
      this.isArrivedLetter(l) && this.revealSeenIds.includes(l.id));
    seenArrived.sort((a: TimeLetter, b: TimeLetter): number => b.arriveAt - a.arriveAt);
    const merged: string[] = [];
    for (const id of this.revealedIds) {
      if (seenArrived.some((l: TimeLetter): boolean => l.id === id)) merged.push(id);
    }
    for (const letter of seenArrived) {
      if (!merged.includes(letter.id)) merged.push(letter.id);
    }
    this.revealedIds = merged;
    this.syncPinnedHeight();
  }

  /** 当前在邮箱式布局中置顶展示的已播掉落已抵达信件（含已读，保持位置不跳）。 */
  private pinnedLetters(): TimeLetter[] {
    if (this.mailboxFilter !== 'arrived') return [];
    const result: TimeLetter[] = [];
    for (const id of this.revealedIds) {
      const letter = this.letters.find((l: TimeLetter): boolean => l.id === id && this.isArrivedLetter(l));
      if (letter) result.push(letter);
    }
    return result;
  }

  private syncPinnedHeight(): void {
    if (this.revealAnimating) return;
    this.pinnedAreaHeight = this.pinnedLetters().length * MAILBOX_PINNED_WRAPPER_HEIGHT;
  }

  /** 未读已抵达、尚未播放/完成掉落动画的「待开启」信件：不进入普通列表，等待动画落位置顶。 */
  private isAwaitingReveal(letter: TimeLetter): boolean {
    return this.isArrivedLetter(letter) && letter.isRead !== true &&
      !this.revealSeenIds.includes(letter.id) && !this.revealedIds.includes(letter.id);
  }

  /** 列表实际渲染的信件：排除已置顶的已抵达信件、待播掉落动画的新信以及正在/排队播放的新信。 */
  private mailboxListLetters(): TimeLetter[] {
    const filtered = this.getFilteredLetters();
    const excluded: Set<string> = new Set<string>(
      this.pinnedLetters().map((l: TimeLetter): string => l.id));
    if (this.revealAnimating && this.revealCurrent !== undefined) {
      excluded.add(this.revealCurrent.id);
    }
    for (const queued of this.revealQueue) {
      excluded.add(queued.id);
    }
    return filtered.filter((l: TimeLetter): boolean =>
      !excluded.has(l.id) && !this.isAwaitingReveal(l));
  }

  private onTabActiveChange(): void {
    if (!this.pageActive) {
      this.cancelRevealAnimation();
      this.syncLetterKnockShare();
      return;
    }
    this.checkMailboxReveal();
    this.syncLetterKnockShare();
    if (this.currentColumnIndex === 1) {
      this.syncSystemCalendarEvents(true).catch(() => {});
    }
  }

  private onRouteResume(): void {
    this.checkMailboxReveal();
    this.syncLetterKnockShare();
    this.applyCreatedScheduleDay();
    this.handleOpenReminderMailbox();
    if (this.pageActive && this.currentColumnIndex === 1) {
      this.syncSystemCalendarEvents(true).catch(() => {});
    }
  }

  /** 新建日程返回后：跳到刚创建的日期并回到日历列表顶部，保证新日程立即可见。 */
  private applyCreatedScheduleDay(): void {
    const createdDay: number = AppStorage.get<number>(KEY_SCHEDULE_CREATED_DAY) ?? 0;
    if (!Number.isFinite(createdDay) || createdDay <= 0) {
      return;
    }
    AppStorage.setOrCreate<number>(KEY_SCHEDULE_CREATED_DAY, 0);
    const d: Date = new Date(createdDay);
    this.day = new Date(d.getFullYear(), d.getMonth(), d.getDate(), 9).getTime();
    try {
      this.columnScrollers[1].scrollTo({ xOffset: 0, yOffset: -TITLE_LIST_START_OFFSET, animation: false });
    } catch {
      // 列表未就绪时忽略。
    }
  }

  /** 仅在首页路由位于栈顶时播放；设置等二级页覆盖时不提前播掉动画。
   *  RouterState.index 从 1 开始计数（栈底为 1），首页根路由恒为 1，二级页覆盖时为 2。 */
  private isTimePageOnTop(): boolean {
    try {
      const state = this.getUIContext().getRouter().getState();
      return state.index <= 1;
    } catch {
      return true;
    }
  }

  private onMailboxFilterChange(): void {
    if (this.mailboxFilter !== 'arrived') {
      this.cancelRevealAnimation();
      this.syncPinnedHeight();
      return;
    }
    this.syncPinnedHeight();
    this.checkMailboxReveal();
  }

  private resetRevealVisuals(): void {
    this.revealSpriteVisible = false;
    this.revealSpriteOpacity = 0;
    this.revealSpriteX = 0;
    this.revealSpriteGlow = 0;
    this.revealSlotGlow = 0;
    this.revealSlotGlowScale = 1;
    this.revealRippleVisible = false;
    this.revealRippleOpacity = 0;
    this.revealRippleScale = 0.6;
  }

  private cancelRevealAnimation(): void {
    this.clearRevealTimers();
    this.revealAnimating = false;
    this.revealCurrent = undefined;
    this.revealQueue = [];
    this.resetRevealVisuals();
  }

  private canPlayReveal(): boolean {
    return this.ready && this.pageActive && this.currentColumnIndex === 0 &&
      this.isTimePageOnTop() && !this.mailboxSelecting &&
      this.mailboxFilter === 'arrived' && !this.visible && !this.sheet;
  }

  /** 检查未读已抵达、且尚未播放过掉落动画的信件（不按自然日限制），按到达时间先后入队。 */
  private checkMailboxReveal(): void {
    if (!this.canPlayReveal()) return;
    const candidates: TimeLetter[] = this.letters.filter((l: TimeLetter): boolean =>
      this.isAwaitingReveal(l) &&
      (this.revealCurrent === undefined || this.revealCurrent.id !== l.id) &&
      !this.revealQueue.some((q: TimeLetter): boolean => q.id === l.id));
    candidates.sort((a: TimeLetter, b: TimeLetter): number => a.arriveAt - b.arriveAt);
    const wasEmpty = this.revealQueue.length === 0;
    for (const letter of candidates) {
      this.revealQueue.push(letter);
    }
    if (!this.revealAnimating && this.revealQueue.length > 0) {
      if (wasEmpty) {
        try {
          this.columnScrollers[0].scrollEdge(Edge.Top);
        } catch {
          // 滚动容器未就绪时忽略：列表顶部通常已可见。
        }
      }
      this.startNextReveal();
    }
  }

  private mailboxSlotCenterY(): number {
    return Math.max(MAILBOX_SPRITE_HEIGHT, this.mailboxCoverHeight - MAILBOX_SLOT_CENTER_INSET);
  }

  private startNextReveal(): void {
    if (this.revealAnimating) return;
    if (!this.canPlayReveal()) return;
    const next = this.revealQueue.shift();
    if (!next) return;
    this.revealCurrent = next;
    this.revealAnimating = true;
    this.revealSpriteImage = this.paper(next.paperId).image;
    this.resetRevealVisuals();
    this.revealSpriteVisible = true;
    this.revealSpriteScale = 0.78;
    this.revealSpriteRotate = -8;
    this.revealSlotGlowScale = 0.9;
    const slotY = this.mailboxSlotCenterY();
    const peekY = slotY - MAILBOX_SPRITE_HEIGHT / 2 - 26;
    const hoverY = slotY - MAILBOX_SPRITE_HEIGHT / 2 - 68;
    const landY = this.mailboxHeadHeight + 10 + MAILBOX_PINNED_CARD_HEIGHT / 2 - MAILBOX_SPRITE_HEIGHT / 2 + 6;
    this.revealSpriteY = slotY - MAILBOX_SPRITE_HEIGHT / 2 + 6;

    // 1. 投递口光晕缓缓亮起（呼吸蓄势）
    this.scheduleReveal(() => {
      this.getUIContext().animateTo({ duration: 420, curve: Curve.EaseInOut }, () => {
        this.revealSlotGlow = 1;
        this.revealSlotGlowScale = 1.12;
      });
      // 2. 信封慢慢探出投递口
      this.scheduleReveal(() => {
        this.getUIContext().animateTo({ duration: 560, curve: Curve.Friction }, () => {
          this.revealSpriteOpacity = 1;
          this.revealSpriteY = peekY;
          this.revealSpriteScale = 0.94;
          this.revealSpriteRotate = -5;
          this.revealSpriteGlow = 0.4;
        });
        // 3. 悬停蓄力：抬升、放大、轻微回正
        this.scheduleReveal(() => {
          this.getUIContext().animateTo({ duration: 560, curve: Curve.EaseInOut }, () => {
            this.revealSpriteY = hoverY;
            this.revealSpriteScale = 1.04;
            this.revealSpriteRotate = -2;
            this.revealSpriteGlow = 1;
            this.revealSlotGlow = 0.45;
            this.revealSlotGlowScale = 1;
          });
          // 4. 沿弧线摆动飘落到列表顶部
          this.scheduleReveal(() => {
            this.getUIContext().animateTo({ duration: 320, curve: Curve.EaseIn }, () => {
              this.revealSpriteY = hoverY + (landY - hoverY) * 0.45;
              this.revealSpriteX = 16;
              this.revealSpriteRotate = 5;
              this.revealSpriteScale = 0.99;
              this.revealSlotGlow = 0.2;
            });
            this.scheduleReveal(() => {
              this.getUIContext().animateTo({ duration: 400, curve: Curve.EaseOut }, () => {
                this.revealSpriteY = landY;
                this.revealSpriteX = 0;
                this.revealSpriteRotate = 0;
                this.revealSpriteScale = 0.92;
                this.revealSlotGlow = 0;
              });
              // 5. 落入置顶区：置顶卡展开回弹 + 光晕脉冲 + 涟漪扩散
              this.scheduleReveal(() => {
                this.revealRippleVisible = true;
                this.revealRippleOpacity = 0.5;
                this.revealRippleScale = 0.55;
                this.getUIContext().animateTo({ duration: 520, curve: Curve.EaseOut }, () => {
                  this.revealSpriteOpacity = 0;
                  this.revealSpriteScale = 0.86;
                  this.revealSpriteGlow = 0;
                  if (!this.revealedIds.includes(next.id)) {
                    this.revealedIds = [next.id, ...this.revealedIds];
                  }
                  this.pinnedAreaHeight = this.pinnedLetters().length * MAILBOX_PINNED_WRAPPER_HEIGHT;
                  this.revealPulseId = next.id;
                  this.revealPulseRadius = 22;
                });
                this.scheduleReveal(() => {
                  this.getUIContext().animateTo({ duration: 620, curve: Curve.EaseOut }, () => {
                    this.revealRippleOpacity = 0;
                    this.revealRippleScale = 1.55;
                  });
                }, 40);
                this.scheduleReveal(() => {
                  this.finishReveal(next);
                }, 580);
              }, 420);
            }, 340);
          }, 600);
        }, 600);
      }, 460);
    }, 60);
  }

  /** 完成当前掉落：记录已展示并继续队列中的下一封。 */
  private finishReveal(letter: TimeLetter): void {
    const rest = this.revealSeenIds.filter((id: string): boolean => id !== letter.id);
    rest.push(letter.id);
    this.revealSeenIds = rest;
    saveMailboxRevealSeen(this.contextForLetters(), this.revealSeenIds);
    this.revealCurrent = undefined;
    this.revealAnimating = false;
    this.resetRevealVisuals();
    if (this.revealPulseRadius > 0) {
      this.getUIContext().animateTo({ duration: 900, curve: Curve.EaseOut }, () => {
        this.revealPulseRadius = 0;
      });
    }
    if (this.revealQueue.length > 0) {
      this.scheduleReveal(() => { this.startNextReveal(); }, 400);
    }
  }

  /** 动画期间点击跳过：直接落到最终态并继续后续队列。 */
  private skipRevealAnimation(): void {
    if (!this.revealAnimating || !this.revealCurrent) return;
    const current = this.revealCurrent;
    this.clearRevealTimers();
    this.getUIContext().animateTo({ duration: 140, curve: Curve.EaseOut }, () => {
      this.resetRevealVisuals();
      if (!this.revealedIds.includes(current.id)) {
        this.revealedIds = [current.id, ...this.revealedIds];
      }
      this.pinnedAreaHeight = this.pinnedLetters().length * MAILBOX_PINNED_WRAPPER_HEIGHT;
      this.revealPulseId = current.id;
      this.revealPulseRadius = 22;
    });
    this.finishReveal(current);
  }

  private hasDraft(item: TimeLetter): boolean {
    return !!item.title || !!item.content || getLetterPhotoPaths(item).length > 0 || this.draftEdited ||
      this.letters.some((l: TimeLetter) => l.id === item.id);
  }



  private async persist(item: TimeLetter, remove: boolean = false, automatic: boolean = false,
    readOnlyChange: boolean = false): Promise<boolean> {
    if (!this.ready || this.busy || (remove && this.visible)) return false;
    this.pendingWrites++;
    const version = ++this.writeVersion;
    if (!automatic) this.busy = true;
    const existing = this.letters.some((l: TimeLetter) => l.id === item.id);
    try {
      const next = await saveLetters(this.contextForLetters(), item, remove, existing, readOnlyChange);
      const saved = next !== undefined;
      // 串行写入时，每次成功都推进已保存快照，版本号只用于抑制过期的错误提示。
      if (next !== undefined && !this.detached) {
        this.letters = next;
        this.arrivalDirty = false;
        this.retryArrivalAfter = 0;
        const ctx: common.UIAbilityContext = this.contextForLetters();
        if (remove) {
          removeLetterPhotoDir(ctx, item.id).catch((err: Error) => {
            console.error('Failed to remove letter photo dir: ' + JSON.stringify(err));
          });
        } else if (!readOnlyChange) {
          const keepPaths: Set<string> = new Set<string>(getLetterPhotoPaths(item));
          if (this.visible && this.active.id === item.id) {
            for (const path of getLetterPhotoPaths(this.active)) {
              keepPaths.add(path);
            }
          }
          for (const path of this.pendingPhotoPaths) {
            keepPaths.add(path);
          }
          // 清理为异步执行：删除前再确认当前草稿与在途复制路径，避免误删保存后新增的副本。
          cleanupLetterPhotoDir(ctx, item.id, keepPaths, (path: string): boolean => {
            if (this.pendingPhotoPaths.has(path)) {
              return true;
            }
            return this.visible && this.active.id === item.id &&
              getLetterPhotoPaths(this.active).includes(path);
          }).catch((err: Error) => {
            console.error('Failed to cleanup letter photo dir: ' + JSON.stringify(err));
          });
        }
        if (!automatic) {
          syncLetterReminders(ctx, next,
            !remove && !readOnlyChange && item.status === 'waiting').catch((err: Error) => {
            console.error('Failed to sync letter reminders: ' + JSON.stringify(err));
          });
        }
      }
      if (!saved && version === this.writeVersion && !this.detached) {
        this.toast($r('app.string.time_save_error'));
      }
      return saved;
    } finally {
      this.pendingWrites--;
      if (!automatic && !this.detached) this.busy = false;
    }
  }

  private changed(): void {
    clearTimeout(this.autosave);
    if (this.closing || this.detached || !this.visible || this.active.status !== 'draft') return;
    this.draftEdited = true;
    const id = this.active.id;
    this.autosave = setTimeout(() => {
      if (this.detached || this.closing || !this.visible || this.active.id !== id ||
        this.active.status !== 'draft' || !this.hasDraft(this.active)) return;
      this.persist(this.active, false, true);
    }, 500);
  }

  private paper(id: string): TimePaperTemplate {
    return this.papers.find((p: TimePaperTemplate) => p.id === id) ?? this.papers[0];
  }

  private delivery(p: TimePaperTemplate): number {
    const d = new Date();
    if (p.days === 0) {
      d.setMonth(d.getMonth() + 1, 0);
      d.setHours(23, 59, 0, 0);
      if (d.getTime() < getMinimumArriveTime()) d.setMonth(d.getMonth() + 2, 0);
    } else {
      if (p.days === 365 || p.days === 180 || p.days === 90) {
        const months = p.days === 365 ? 12 : p.days / 30;
        const day = d.getDate();
        d.setMonth(d.getMonth() + months + 1, 0);
        d.setDate(Math.min(day, d.getDate()));
      } else {
        d.setDate(d.getDate() + p.days);
      }
      d.setHours(9, 0, 0, 0);
    }
    return d.getTime();
  }

  private compose(template?: TimePaperTemplate, date?: number): void {
    if (!this.ready || this.busy) return;
    if (this.revealAnimating) this.skipRevealAnimation();
    const p = template ?? this.papers[0];
    this.openLetter(createDraft('', '', date ?? this.delivery(p), p.id, 'calm'));
    if (template) this.changed();
  }

  private async openWritingReminder(date: string): Promise<void> {
    this.openingWritingReminder = true;
    try {
      const day = parseSolarDate(date);
      const recommendations: TimePaperRecommendation[] = day === null ? [] :
        getPaperRecommendations(loadSelfCard(this.contextForLetters()),
          new Date(day.year, day.month - 1, day.day), true);
      const targetId: string = pendingWritingReminderRecommendationId();
      const recommendation: TimePaperRecommendation | undefined = recommendations.find(
        (item: TimePaperRecommendation): boolean => item.id === targetId) ?? recommendations[0];
      if (this.visible && this.active.status === 'draft') {
        if (recommendation !== undefined && this.activePaperRecommendation?.id === recommendation.id) {
          clearWritingReminderDate(date);
          return;
        }
        if (this.hasDraft(this.active)) {
          this.closing = true;
          clearTimeout(this.autosave);
          let saved: boolean;
          try {
            saved = await this.persist(copyLetter(this.active));
          } finally {
            this.closing = false;
          }
          if (!saved) {
            clearWritingReminderDate(date);
            return;
          }
        }
      }
      if (this.detached || !this.pageActive || !this.appVisible || !this.isTimePageOnTop() ||
        pendingWritingReminderDate() !== date) {
        return;
      }
      clearWritingReminderDate(date);
      const defaultPaper: TimePaperTemplate = this.papers[0];
      const paper: TimePaperTemplate = recommendation === undefined ? defaultPaper : this.paper(recommendation.paperId);
      this.openLetter(createDraft('', '', this.delivery(defaultPaper), paper.id, 'calm'));
      this.activePaperRecommendation = recommendation;
    } finally {
      this.openingWritingReminder = false;
    }
  }

  private openLetter(item: TimeLetter): void {
    if (!this.ready || item.status === 'waiting' || this.busy) return;
    if (this.revealAnimating) this.skipRevealAnimation();
    this.draftEdited = false;
    this.activePaperRecommendation = undefined;
    this.replyOriginTime = 0;
    this.photoMultiSelect = false;
    this.letterPreviewVisible = false;
    this.letterPreviewPhotos = [];
    this.active = copyLetter(item);
    // List 实例复用/输入框抢焦点都会把位置带到别处：布局完成后再把新开信件拉回顶部（信头可见）。
    setTimeout(() => {
      this.letterScroller.scrollEdge(Edge.Top);
    }, 80);
    this.visible = true;
    this.sheet = false;
    this.panelKind = 'paper';
    if (item.status === 'draft') {
      loadPhotos(this.contextForLetters()).then((photos: TravelPhoto[]) => {
        this.photos = photos;
        this.refreshComposeThumbs();
      }).catch(() => this.toast($r('app.string.time_refresh_failed')));
      // 写信与草稿直接进入编辑器。
    }
    // 到达信件同样直接进入正文，不播放信纸展开动画。
  }

  private markRead(): void {
    if (!this.visible || this.active.status !== 'arrived' || this.active.isRead) return;
    const opened = copyLetter(this.active);
    opened.isRead = true;
    this.persist(opened, false, false, true).then((saved: boolean) => {
      if (saved && this.active.id === opened.id) this.active.isRead = true;
    });
  }

  private async closeLetter(seal: boolean): Promise<void> {
    if (this.detached || this.busy || this.closing || !this.visible) return;
    if (this.active.status !== 'draft') {
      this.letterPreviewVisible = false;
      this.letterPreviewPhotos = [];
      this.visible = false;
      this.checkMailboxReveal();
      return;
    }
    const item = copyLetter(this.active);
    // 封存要求标题与正文；草稿允许内容为空直接保存。
    if (seal && (!item.title.trim() || !item.content.trim())) {
      this.toast($r('app.string.time_required'));
      return;
    }
    if (seal) {
      if (this.active.quickMinute === true) {
        item.arriveAt = getMinimumArriveTime();
        item.quickMinute = false;
      } else if (!Number.isFinite(item.arriveAt) || item.arriveAt < getMinimumArriveTime()) {
        this.toast($r('app.string.time_past'));
        this.openTimeSheet();
        return;
      }
    }
    clearTimeout(this.autosave);
    if (seal) item.status = 'waiting';
    // 草稿无条件持久化：内容为空也保存（封存仍走上方校验）。
    this.closing = true;
    const saved = await this.persist(item);
    if (this.detached) return;
    this.closing = false;
    if (!saved) {
      if (!seal) {
        this.getUIContext().showAlertDialog({
          message: $r('app.string.time_exit_save_failed'),
          systemMaterial: currentConfirmDialogMaterial(),
          primaryButton: { value: $r('app.string.time_keep_editing'), action: () => {} },
          secondaryButton: { value: $r('app.string.time_discard_exit'), action: () => {
            clearTimeout(this.autosave);
            this.visible = false;
            this.checkMailboxReveal();
          } }
        });
      }
      return;
    }
    if (seal) {
      // 持久化和列表使用独立副本，封存过渡只保留信封所需信息。
      item.content = '';
      item.photoPath = undefined;
      item.photoPaths = undefined;
      item.photoSourceIds = undefined;
    }
    this.active = item;
    if (seal) this.toast($r('app.string.time_sent'));
    this.visible = false;
    this.checkMailboxReveal();
  }

  private async favorite(): Promise<void> {
    const previous = copyLetter(this.active);
    const item = copyLetter(this.active);
    item.isFavorited = !item.isFavorited;
    this.active = item;
    this.playFavoriteIconScale(item.isFavorited);
    const saved = await this.persist(item);
    if (!saved && !this.detached && this.active.id === item.id) {
      this.active = previous;
      this.favoriteIconScale = 1;
    }
  }

  /** 收藏/取消收藏：收藏胶囊先放大或收缩再回弹，同时切换实心/空心星标与文案。 */
  private playFavoriteIconScale(favorited: boolean): void {
    const ui = this.getUIContext();
    ui.animateTo({
      duration: 140,
      curve: Curve.EaseOut,
      onFinish: () => {
        if (this.detached) return;
        ui.animateTo({ duration: 320, curve: Curve.Friction }, () => {
          this.favoriteIconScale = 1;
        });
      }
    }, () => {
      this.favoriteIconScale = favorited ? 1.08 : 0.92;
    });
  }

  private scrollTop(): void {
    const index = this.currentColumnIndex;
    this.columnScrollers[index].scrollTo({ xOffset: 0, yOffset: -TITLE_LIST_START_OFFSET, animation: true });
  }

  private getMailboxStats(): TimeMailboxStats {
    return calculateMailboxStats(this.letters);
  }

  /** 已抵达且未读的信封数（待开启徽标）；读信写回 isRead 后随 this.letters 自动减一。 */
  private unreadArrivedCount(): number {
    return this.letters.filter((l: TimeLetter) => l.status === 'arrived' && l.isRead !== true).length;
  }

  private getFilteredLetters(): TimeLetter[] {
    return filterLetters(this.letters, this.mailboxFilter);
  }

  /** 回到今天：日历选中重置到今天 9 点（按钮仅在日历栏显示，不再跳栏）。 */
  private goToday(): void {
    const d = new Date();
    this.day = new Date(d.getFullYear(), d.getMonth(), d.getDate(), 9).getTime();
  }

  private mailboxDefaultName(): string {
    try {
      return this.contextForLetters().resourceManager.getStringSync($r('app.string.time_mailbox_title').id);
    } catch {
      return '';
    }
  }

  private mailboxDisplayName(): string {
    return this.mailboxName.length > 0 ? this.mailboxName : this.mailboxDefaultName();
  }

  private openMailboxNameEditor(): void {
    this.mailboxNameDraft = this.mailboxDisplayName();
    this.mailboxNameSheetVisible = true;
  }

  private saveMailboxName(): void {
    saveMailboxNameSetting(this.contextForLetters(), this.mailboxNameDraft);
    this.mailboxNameSheetVisible = false;
    this.toast($r('app.string.settings_mailbox_name_saved'));
  }

  /** 收藏页默认视图变更（从二级设置页返回或远程更新）时同步当前收藏子页。 */
  private onCollectionDefaultTabChange(): void {
    this.collectionSubTab = normalizeCollectionDefaultTab(this.collectionDefaultTab);
  }

  /** 系统打开方式传入文件：稍后消费待打开队列，由时光页完成导入或备份恢复准备。 */
  private onOpenFileImportTickChange(): void {
    this.scheduleOpenFileConsume(0);
  }

  private scheduleOpenFileConsume(delay: number): void {
    if (this.openFileRetryTimer !== -1) {
      return;
    }
    this.openFileRetryTimer = setTimeout((): void => {
      this.openFileRetryTimer = -1;
      this.consumePendingOpenFiles().catch((err: Error): void => {
        console.info(`[MinePage] open file failed: ${JSON.stringify(err)}`);
      });
    }, delay);
  }

  private async consumePendingOpenFiles(): Promise<void> {
    if (this.openFileProcessing) {
      return;
    }
    if (!this.ready || this.mailboxBusy || this.busy) {
      this.scheduleOpenFileConsume(250);
      return;
    }
    const files: PendingOpenFile[] = takePendingOpenFiles();
    if (files.length === 0) {
      return;
    }
    this.openFileProcessing = true;
    try {
      for (let i = 0; i < files.length; i++) {
        if (!this.ready || this.mailboxBusy || this.busy) {
          requeuePendingOpenFiles(files.slice(i));
          this.scheduleOpenFileConsume(250);
          return;
        }
        await this.handleOpenedFile(files[i]);
      }
    } finally {
      this.openFileProcessing = false;
    }
  }

  private isLikelyBackupFileUri(uri: string): boolean {
    let clean: string = uri;
    try {
      clean = decodeURIComponent(uri);
    } catch {
      // 保持原始 URI。
    }
    const query: number = clean.indexOf('?');
    if (query >= 0) clean = clean.substring(0, query);
    const lower: string = clean.toLowerCase();
    return lower.endsWith('.yiguangbackup') ||
      (lower.endsWith('.yiguang') && !lower.endsWith('.yiguangletter'));
  }

  private openBackupRestorePage(session: BackupRestoreSession): void {
    setPendingBackupRestoreSession(session);
    this.getUIContext().getRouter().pushUrl({ url: 'pages/BackupRestorePage' }).catch((): void => {
      clearPendingBackupRestoreSession();
      discardBackupRestore(session).catch((): void => {});
      this.toast($r('app.string.backup_restore_invalid'));
    });
  }

  private async handleOpenedFile(file: PendingOpenFile): Promise<void> {
    const context: common.UIAbilityContext = this.contextForLetters();
    if (this.isLikelyBackupFileUri(file.uri)) {
      try {
        const session: BackupRestoreSession = await prepareBackupRestoreFromUri(context, file.uri);
        this.openBackupRestorePage(session);
        return;
      } catch (backupErr) {
        console.info(`[MinePage] open as backup failed: ${JSON.stringify(backupErr)}`);
      }
    }
    try {
      const result: LetterShareImportResult = await importLetterSharePackageFromUri(context, file.uri);
      this.applyLetterImportResult(result, true);
      return;
    } catch (letterErr) {
      console.info(`[MinePage] open as letter package failed: ${JSON.stringify(letterErr)}`);
    }
    if (!this.isLikelyBackupFileUri(file.uri)) {
      try {
        const session: BackupRestoreSession = await prepareBackupRestoreFromUri(context, file.uri);
        this.openBackupRestorePage(session);
        return;
      } catch (backupErr) {
        console.info(`[MinePage] open as backup fallback failed: ${JSON.stringify(backupErr)}`);
      }
    }
    this.toast($r('app.string.time_letter_import_failed'));
  }

  private applyLetterImportResult(result: LetterShareImportResult, switchToMailbox: boolean): void {
    if (result.imported.length === 0) {
      if (result.skipped > 0) {
        this.toast($r('app.string.time_letter_import_duplicates'));
      }
      return;
    }
    const importedArrivedIds: string[] = arrivedImportedLetterIds(result.imported);
    this.cancelRevealAnimation();
    if (importedArrivedIds.length > 0) {
      // 新导入的已抵达信件按新信处理：清除历史已播/置顶记录，重新掉落并置顶到最上方。
      const nextSeen: string[] = withoutLetterIds(this.revealSeenIds, importedArrivedIds);
      if (nextSeen.length !== this.revealSeenIds.length) {
        this.revealSeenIds = nextSeen;
        saveMailboxRevealSeen(this.contextForLetters(), this.revealSeenIds);
      }
      this.revealedIds = withoutLetterIds(this.revealedIds, importedArrivedIds);
    }
    this.letters = result.letters;
    this.initRevealed();
    this.syncPinnedHeight();
    if (switchToMailbox) {
      this.currentColumnIndex = 0;
      try {
        this.pageTabsController.changeIndex(0);
      } catch {
        // controller 尚未绑定：currentColumnIndex 已置为 0，首帧即显示信箱。
      }
    }
    if (importedArrivedIds.length > 0 && this.mailboxFilter !== 'arrived') {
      this.mailboxFilter = 'arrived';
    }
    this.checkMailboxReveal();
    if (result.skipped > 0) {
      this.toast($r('app.string.time_letter_import_partial', result.imported.length, result.skipped));
    } else {
      this.toast($r('app.string.time_letter_import_success', result.imported.length));
    }
  }

  /** 更多菜单中的「收藏页默认视图」：打开与首页默认页签同款的二级设置页。 */
  private openCollectionDefaultViewSetting(): void {
    this.getUIContext().getRouter().pushUrl({
      url: 'pages/MaterialSettingsPage',
      params: { settingKey: KEY_COLLECTION_DEFAULT_TAB }
    }).catch((err: BusinessError): void => {
      console.info(`[MinePage] openCollectionDefaultViewSetting failed: code=${err.code}, message=${err.message}`);
    });
  }

  /** 系统菜单项图标：与首页更多菜单统一为 20vp。 */
  private menuIcon(symbol: Resource): SymbolGlyphModifier {
    const icon: SymbolGlyphModifier = new SymbolGlyphModifier(symbol);
    icon.fontSize(20);
    return icon;
  }

  /** 时光页右上角更多菜单：承载「时光」设置（邮箱名称、收藏页默认视图）。 */
  @Builder
  moreMenuContent() {
    Menu() {
      MenuItem({
        content: $r('app.string.settings_mailbox_name'),
        symbolStartIcon: this.menuIcon($r('sys.symbol.envelope_fill'))
      })
        .contentFont({ size: 14 })
        .onClick((): void => {
          this.openMailboxNameEditor();
        })
      MenuItem({
        content: $r('app.string.time_collection_default_view'),
        symbolStartIcon: this.menuIcon($r('sys.symbol.star'))
      })
        .contentFont({ size: 14 })
        .onClick((): void => {
          this.openCollectionDefaultViewSetting();
        })
    }
  }

  /** 时光页更多按钮：系统 ohos_ic_public_more 图标 + 下拉菜单。 */
  @Builder
  moreAction() {
    Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      Image($r('sys.media.ohos_ic_public_more'))
        .width(20)
        .height(20)
        .fillColor($r('sys.color.icon_emphasize'))
    }
    .width(40)
    .height(40)
    .padding(0)
    .accessibilityText($r('app.string.time_more_actions'))
    .bindMenu(this.moreMenuContent(), {
      placement: Placement.BottomRight,
      systemMaterial: this.sheetMaterial()
    })
  }

  /** 邮箱名称编辑半模态面板（自设置页迁入，保持原面板布局与保存逻辑）。 */
  @Builder
  mailboxNameEditorSheet() {
    Column({ space: 14 }) {
      Column({ space: 6 }) {
        Text($r('app.string.settings_mailbox_name_edit_title'))
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
          .width('100%')
        Text($r('app.string.settings_mailbox_name_edit_detail'))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Column({ space: 6 }) {
        TextInput({ text: this.mailboxNameDraft, placeholder: $r('app.string.time_mailbox_title') })
          .maxLength(MAILBOX_NAME_MAX_LENGTH)
          .height(48)
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))
          .placeholderColor($r('sys.color.font_secondary'))
          .backgroundColor(Color.Transparent)
          .borderRadius(0)
          .padding(0)
          .width('100%')
          .onChange((value: string): void => {
            this.mailboxNameDraft = value;
          })
        Text($r('app.string.settings_mailbox_name_hint', this.mailboxDefaultName()))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
      }
      .width('100%')
      .padding(16)
      .borderRadius($r('sys.float.corner_radius_level8'))
      .backgroundColor($r('app.color.floating_card_bg'))
      .alignItems(HorizontalAlign.Start)

      Row({ space: 10 }) {
        Button($r('app.string.time_cancel'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .layoutWeight(1)
          .height(44)
          .onClick((): void => {
            this.mailboxNameSheetVisible = false;
          })
        Button($r('app.string.settings_mailbox_name_save'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .layoutWeight(1)
          .height(44)
          .onClick((): void => {
            this.saveMailboxName();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  /** 外部（如系统返回键）退出多选时，同步清理选择状态。 */
  private onMailboxSelectingChange(): void {
    if (this.mailboxSelecting) {
      this.syncLetterKnockShare();
      return;
    }
    this.selectedLetterIds = new Set<string>();
    this.syncLetterKnockShare();
    if (this.mailboxFilter === 'arrived') {
      this.checkMailboxReveal();
    }
  }

  /** 进入/退出信箱多选模式；多选期间不播放新信掉落动画，离开信箱栏时自动清空选择。 */
  private enterMailboxSelection(): void {
    if (this.mailboxBusy) return;
    this.cancelRevealAnimation();
    this.mailboxSelecting = true;
    this.selectedLetterIds = new Set<string>();
  }

  private exitMailboxSelection(): void {
    if (!this.mailboxSelecting) return;
    this.mailboxSelecting = false;
  }

  /** 多选态分享：未选信件时分享应用介绍与下载链接，已选信件时打包分享。 */
  private async shareMailboxAction(): Promise<void> {
    if (this.mailboxBusy) return;
    if (this.selectedLetterIds.size === 0) {
      const ctx: common.UIAbilityContext = this.contextForLetters();
      try {
        await shareAppIntro(ctx);
      } catch (err) {
        console.info(`[MinePage] shareAppIntro failed: ${JSON.stringify(err)}`);
        this.toast($r('app.string.home_share_failed'));
      }
      return;
    }
    await this.shareSelectedLetters();
  }

  private toggleMailboxSelection(letterId: string): void {
    if (this.mailboxBusy) return;
    const next: Set<string> = new Set<string>(this.selectedLetterIds);
    if (next.has(letterId)) {
      next.delete(letterId);
    } else {
      next.add(letterId);
    }
    this.selectedLetterIds = next;
  }

  private allFilteredLettersSelected(): boolean {
    const ids: TimeLetter[] = this.getFilteredLetters();
    return ids.length > 0 && ids.every((letter: TimeLetter): boolean => this.selectedLetterIds.has(letter.id));
  }

  private toggleSelectAllFilteredLetters(): void {
    if (this.mailboxBusy) return;
    const ids: string[] = this.getFilteredLetters().map((letter: TimeLetter): string => letter.id);
    if (ids.length === 0) return;
    const next: Set<string> = new Set<string>(this.selectedLetterIds);
    const clear: boolean = ids.every((id: string): boolean => next.has(id));
    for (const id of ids) {
      if (clear) {
        next.delete(id);
      } else {
        next.add(id);
      }
    }
    this.selectedLetterIds = next;
  }

  /** 当前选中且可收藏的已抵达信件（等待中/草稿不支持收藏）。 */
  private selectedArrivedForFavorite(): TimeLetter[] {
    return this.letters.filter((letter: TimeLetter): boolean =>
      this.selectedLetterIds.has(letter.id) && letter.status === 'arrived');
  }

  private canFavoriteSelectedLetters(): boolean {
    return this.selectedArrivedForFavorite().length > 0;
  }

  private allSelectedArrivedFavorited(): boolean {
    const targets: TimeLetter[] = this.selectedArrivedForFavorite();
    return targets.length > 0 && targets.every((letter: TimeLetter): boolean => letter.isFavorited);
  }

  private async toggleSelectedLettersFavorite(): Promise<void> {
    if (this.mailboxBusy || this.busy) return;
    const targets: TimeLetter[] = this.selectedArrivedForFavorite();
    if (targets.length === 0) return;
    const unfavorite: boolean = targets.every((letter: TimeLetter): boolean => letter.isFavorited);
    const targetIds: Set<string> = new Set<string>(targets.map((letter: TimeLetter): string => letter.id));
    const nextLetters: TimeLetter[] = this.letters.map((letter: TimeLetter): TimeLetter => {
      if (!targetIds.has(letter.id)) return letter;
      const next: TimeLetter = copyLetter(letter);
      next.isFavorited = !unfavorite;
      return next;
    });
    this.mailboxBusy = true;
    try {
      const saved: TimeLetter[] | undefined = await saveLettersSnapshot(this.contextForLetters(), nextLetters);
      if (!saved) {
        this.toast($r('app.string.time_save_error'));
        return;
      }
      if (this.detached) return;
      this.letters = saved;
      this.toast(unfavorite ?
        $r('app.string.time_unfavorite_selected_done', targets.length) :
        $r('app.string.time_favorite_selected_done', targets.length));
    } finally {
      this.mailboxBusy = false;
    }
  }

  private async shareSelectedLetters(): Promise<void> {
    if (this.mailboxBusy || this.selectedLetterIds.size === 0) return;
    const selected: TimeLetter[] = this.letters.filter((letter: TimeLetter): boolean =>
      this.selectedLetterIds.has(letter.id));
    if (selected.length === 0) return;
    this.mailboxBusy = true;
    try {
      const ctx: common.UIAbilityContext = this.contextForLetters();
      const exported: LetterShareExportResult = await exportLetterSharePackage(ctx, selected);
      const record: systemShare.SharedRecord = {
        utd: uniformTypeDescriptor.UniformDataType.FILE,
        uri: fileUri.getUriFromPath(exported.filePath),
        title: ctx.resourceManager.getStringSync($r('app.string.time_letter_share_title').id),
        description: ctx.resourceManager.getStringSync(
          $r('app.string.time_letter_share_description').id, exported.manifest.letterCount)
      };
      const data: systemShare.SharedData = new systemShare.SharedData(record);
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      await controller.show(ctx, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DEFAULT
      });
      this.exitMailboxSelection();
    } catch (err) {
      console.info(`[MinePage] shareSelectedLetters failed: ${JSON.stringify(err)}`);
      this.toast($r('app.string.time_letter_share_failed'));
    } finally {
      this.mailboxBusy = false;
    }
  }

  private async importSharedLetters(): Promise<void> {
    if (this.mailboxBusy) return;
    this.mailboxBusy = true;
    try {
      const ctx: common.UIAbilityContext = this.contextForLetters();
      const result: LetterShareImportResult | undefined = await chooseAndImportLetterSharePackage(ctx);
      if (result === undefined) {
        return;
      }
      this.applyLetterImportResult(result, false);
    } catch (err) {
      console.info(`[MinePage] importSharedLetters failed: ${JSON.stringify(err)}`);
      this.toast($r('app.string.time_letter_import_failed'));
    } finally {
      this.mailboxBusy = false;
    }
  }

  /** 信箱栏右上角胶囊：普通态「多选 / 导入 / 更多」；多选态「全选 / 收藏 / 分享」。 */
  @Builder
  mailboxCapsuleActions() {
    Row() {
      if (this.mailboxSelecting) {
        Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
          SymbolGlyph(this.allFilteredLettersSelected() ? $r('sys.symbol.checkmark_circle_fill') :
            $r('sys.symbol.checkmark_square_on_square'))
            .fontSize(20)
            .fontColor([$r('sys.color.icon_emphasize')])
        }
        .width(40)
        .height(40)
        .padding(0)
        .enabled(!this.mailboxBusy)
        .accessibilityText(this.allFilteredLettersSelected() ?
          $r('app.string.time_deselect_all_letters') : $r('app.string.time_select_all_letters'))
        .onClick((): void => { this.toggleSelectAllFilteredLetters(); })

        Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
          SymbolGlyph(this.allSelectedArrivedFavorited() ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
            .fontSize(20)
            .fontColor([$r('sys.color.icon_emphasize')])
        }
        .width(40)
        .height(40)
        .padding(0)
        .enabled(this.canFavoriteSelectedLetters() && !this.mailboxBusy)
        .opacity(this.canFavoriteSelectedLetters() && !this.mailboxBusy ? 1 : 0.4)
        .accessibilityText(this.allSelectedArrivedFavorited() ?
          $r('app.string.time_unfavorite_selected') : $r('app.string.time_favorite_selected'))
        .onClick((): void => { void this.toggleSelectedLettersFavorite(); })

        Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
          SymbolGlyph($r('sys.symbol.share'))
            .fontSize(20)
            .fontColor([$r('sys.color.icon_emphasize')])
        }
        .width(40)
        .height(40)
        .padding(0)
        .enabled(!this.mailboxBusy)
        .opacity(this.mailboxBusy ? 0.4 : 1)
        .accessibilityText($r('app.string.time_share_letters'))
        .onClick((): void => { void this.shareMailboxAction(); })
      } else {
        Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
          SymbolGlyph($r('sys.symbol.checkmark_square'))
            .fontSize(20)
            .fontColor([$r('sys.color.icon_emphasize')])
        }
        .width(40)
        .height(40)
        .padding(0)
        .enabled(!this.mailboxBusy)
        .accessibilityText($r('app.string.home_multi_select'))
        .onClick((): void => { this.enterMailboxSelection(); })

        Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(20)
            .fontColor([$r('sys.color.icon_emphasize')])
        }
        .width(40)
        .height(40)
        .padding(0)
        .enabled(!this.mailboxBusy)
        .opacity(this.mailboxBusy ? 0.4 : 1)
        .accessibilityText($r('app.string.home_import_photos'))
        .onClick((): void => { void this.importSharedLetters(); })

        this.moreAction()
      }
    }
    .height('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 0, right: 0 })
  }

  /** 日历栏右上角胶囊内容：120×40 单胶囊内三个 40×40 按钮（今/新建日程/更多），无水平内边距，更多按钮中心距右边缘 20vp。 */
  @Builder
  calendarCapsuleActions() {
    Row() {
      Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
        // 系统 symbol 库无字符字形（sysResource 核对），以文字「今」作按钮内容。
        Text($r('app.string.time_back_today_short'))
          .fontSize(16)
          .fontColor($r('sys.color.icon_emphasize'))
      }
      .width(40)
      .height(40)
      .padding(0)
      .accessibilityText($r('app.string.time_back_today'))
      .onClick(() => {
        this.goToday();
      })

      Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
        SymbolGlyph($r('sys.symbol.calendar_badge_plus'))
          .fontSize(20)
          .fontColor([$r('sys.color.icon_emphasize')])
      }
      .width(40)
      .height(40)
      .padding(0)
      .accessibilityText($r('app.string.schedule_create'))
      .onClick(() => {
        const params: ScheduleEditRouteParams = { day: this.day };
        this.getUIContext().getRouter().pushUrl({ url: 'pages/ScheduleEditPage', params: params })
          .catch((): void => {});
      })

      this.moreAction()
    }
    .height('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 0, right: 0 })
  }

  /** 信箱列表项 */
  @Builder
  letterItem(letter: TimeLetter) {
    Row({ space: 12 }) {
      this.letterCover(letter, 68, 62, 12)
      Column({ space: 4 }) {
        Text(letter.title || $r('app.string.time_untitled'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row({ space: 8 }) {
          Text(letter.status === 'arrived' ? $r('app.string.time_status_arrived') :
            letter.status === 'draft' ? $r('app.string.time_status_draft') :
            $r('app.string.time_status_waiting'))
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))

          if (letter.status === 'waiting') {
            Text(formatCountdown(letter.arriveAt, this.now))
              .fontSize(12)
              .fontColor($r('sys.color.icon_emphasize'))
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('sys.color.font_secondary')])
    }
    .width('100%')
    .padding(12)
    .borderRadius(14)
    .backgroundColor($r('app.color.floating_card_bg'))
    .onClick(() => {
      this.handleLetterClick(letter);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.confirmDeleteLetter(letter);
    }))
  }

  private handleLetterClick(letter: TimeLetter): void {
    if (this.mailboxSelecting) {
      this.toggleMailboxSelection(letter.id);
      return;
    }
    if (letter.status === 'waiting') {
      this.toastDate(letter);
      return;
    }
    const current = this.letters.find((l: TimeLetter) => l.id === letter.id);
    if (current) this.openLetter(current);
  }

  private confirmDeleteLetter(letter: TimeLetter): void {
    if (this.mailboxSelecting) {
      return;
    }
    this.getUIContext().showAlertDialog({
      message: $r('app.string.time_delete'),
      systemMaterial: currentConfirmDialogMaterial(),
      primaryButton: { value: $r('app.string.time_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.time_remove'), action: () => { this.persist(letter, true); } }
    });
  }

  private letterImage(letter: TimeLetter): ResourceStr {
    const paths: string[] = getLetterPhotoPaths(letter);
    return letter.status !== 'waiting' && paths.length > 0 ? 'file://' + paths[0] : this.paper(letter.paperId).image;
  }

  /** 收藏角标随缩略图短边缩放：约 0.30 倍，限制 16–22vp；百分比宽度时以高度作为短边。 */
  private favoriteBadgeSize(coverWidth: number | string, coverHeight: number): number {
    const side: number = typeof coverWidth === 'number' ? Math.min(coverWidth, coverHeight) : coverHeight;
    return Math.min(22, Math.max(16, Math.round(side * 0.30)));
  }

  private favoriteBadgeIconSize(coverWidth: number | string, coverHeight: number): number {
    return Math.max(8, Math.round(this.favoriteBadgeSize(coverWidth, coverHeight) * 0.55));
  }

  private favoriteBadgeInset(coverWidth: number | string, coverHeight: number): number {
    return Math.max(4, Math.round(this.favoriteBadgeSize(coverWidth, coverHeight) * 0.27));
  }

  @Builder
  favoriteBadge(coverWidth: number | string, coverHeight: number) {
    Row() {
      SymbolGlyph($r('sys.symbol.star_fill'))
        .fontSize(this.favoriteBadgeIconSize(coverWidth, coverHeight))
        .fontColor([$r('app.color.on_accent')])
        .accessibilityText($r('app.string.time_favorited'))
    }
    .width(this.favoriteBadgeSize(coverWidth, coverHeight))
    .height(this.favoriteBadgeSize(coverWidth, coverHeight))
    .borderRadius(this.favoriteBadgeSize(coverWidth, coverHeight) / 2)
    .backgroundColor($r('sys.color.icon_emphasize'))
    .justifyContent(FlexAlign.Center)
    .margin({
      top: this.favoriteBadgeInset(coverWidth, coverHeight),
      right: this.favoriteBadgeInset(coverWidth, coverHeight)
    })
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  letterCover(letter: TimeLetter, coverWidth: number | string, coverHeight: number, cornerRadius: number) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Image(this.letterImage(letter))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .borderRadius(cornerRadius)
        .hitTestBehavior(HitTestMode.None)
      if (letter.isFavorited) {
        this.favoriteBadge(coverWidth, coverHeight)
      }
    }
    .width(coverWidth)
    .height(coverHeight)
    .hitTestBehavior(HitTestMode.None)
  }

  private statusLabel(letter: TimeLetter): Resource {
    if (letter.status === 'arrived') return $r('app.string.time_status_arrived');
    if (letter.status === 'draft') return $r('app.string.time_status_draft');
    return $r('app.string.time_status_waiting');
  }

  private isUnreadArrived(letter: TimeLetter): boolean {
    return letter.status === 'arrived' && letter.isRead !== true;
  }

  /** 行右侧状态图标：待开启/已抵达=信封、等待=时钟、草稿=文档（系统 symbol 优先）。 */
  private letterStatusIcon(letter: TimeLetter): Resource {
    if (letter.status === 'waiting') return $r('sys.symbol.clock');
    if (letter.status === 'draft') return $r('sys.symbol.doc_text');
    return $r('sys.symbol.envelope_fill');
  }

  /** 状态图标颜色：未读抵达强调色，其余次色。 */
  private letterStatusIconColor(letter: TimeLetter): Resource {
    if (this.isUnreadArrived(letter)) return $r('sys.color.icon_emphasize');
    return $r('sys.color.font_secondary');
  }

  private formatShortDay(timestamp: number): string {
    const d = new Date(timestamp);
    return `${d.getMonth() + 1}/${d.getDate()}`;
  }

  private letterTimeText(letter: TimeLetter): ResourceStr {
    if (letter.status === 'waiting') return formatCountdown(letter.arriveAt, this.now);
    if (letter.status === 'arrived') return this.formatShortDay(letter.arriveAt);
    return this.formatShortDay(letter.createdAt);
  }

  private letterTimeColor(letter: TimeLetter): Resource {
    return letter.status === 'waiting' ? $r('sys.color.icon_emphasize') : $r('sys.color.font_secondary');
  }

  private mailboxFilters(): TimeMailboxFilter[] {
    return ['waiting', 'arrived', 'draft'];
  }

  private statLabel(filter: TimeMailboxFilter): Resource {
    const stats = this.getMailboxStats();
    if (filter === 'waiting') return $r('app.string.time_stat_waiting', stats.waiting);
    if (filter === 'arrived') return $r('app.string.time_stat_arrived', stats.arrived);
    return $r('app.string.time_stat_draft', stats.draft);
  }

  /** 信箱封面右上角状态：有待开启 > 等待中 > 暂无来信（草稿不计入来信状态）。 */
  private mailboxStatusLabel(): Resource {
    if (this.unreadArrivedCount() > 0) return $r('app.string.time_mailbox_status_pending');
    if (this.getMailboxStats().waiting > 0) return $r('app.string.time_mailbox_status_waiting');
    return $r('app.string.time_mailbox_status_empty');
  }

  private mailboxStatusColor(): Resource {
    if (this.unreadArrivedCount() > 0) return $r('sys.color.icon_emphasize');
    return $r('sys.color.font_secondary');
  }

  private letterKey(letter: TimeLetter): string {
    const photoKey: string = letter.status === 'waiting' ? '' : getLetterPhotoPaths(letter).join('|');
    return letter.id + ':' + letter.status + ':' + letter.arriveAt.toString() + ':' + letter.title + ':' +
      photoKey + ':' + letter.paperId + ':' +
      letter.isFavorited.toString() + ':' + String(letter.isRead === true);
  }

  private wallPairs(items: TimeLetter[]): TimeLetter[][] {
    const pairs: TimeLetter[][] = [];
    for (let i = 0; i < items.length; i += 2) {
      pairs.push(items.slice(i, i + 2));
    }
    return pairs;
  }

  private wallPairKey(pair: TimeLetter[]): string {
    return pair.map((letter: TimeLetter): string => this.letterKey(letter)).join('|');
  }

  private toastDate(letter: TimeLetter): void {
    this.getUIContext().getPromptAction().showToast({
      message: formatDateTime(letter.arriveAt)
    })
  }

  @Builder
  mailboxStatusBadge() {
    Row({ space: 6 }) {
      Column()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor(this.mailboxStatusColor())
      Text(this.mailboxStatusLabel())
        .fontSize(12)
        .fontColor(this.mailboxStatusColor())
        .maxLines(1)
    }
    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
    .borderRadius(14)
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  filterChips() {
    Row({ space: 6 }) {
      ForEach(this.mailboxFilters(), (filter: TimeMailboxFilter) => {
        Text(this.statLabel(filter))
          .fontSize(12)
          .fontColor(this.mailboxFilter === filter ?
            $r('sys.color.font_emphasize') : $r('sys.color.font_secondary'))
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 4, right: 4, top: 7, bottom: 7 })
          .layoutWeight(1)
          .borderRadius(13)
          .backgroundColor(this.mailboxFilter === filter ?
            $r('app.color.discover_selected_card_bg') : $r('app.color.floating_page_bg'))
          .accessibilitySelected(this.mailboxFilter === filter)
          .onClick(() => { this.mailboxFilter = filter; })
      }, (filter: TimeMailboxFilter) => filter)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  emptyState() {
    ListItem() {
      Text($r('app.string.time_empty')).width('100%').textAlign(TextAlign.Center).padding(20)
        .fontColor($r('sys.color.font_secondary'))
    }
  }



  /** 邮箱式列表项：内容卡行（缩略图 + 文案 + 右侧状态图标）。 */
  @Builder
  mailRow(letter: TimeLetter) {
    Row() {
      Row({ space: 10 }) {
        this.letterCover(letter, 52, 52, 10)
        Column({ space: 4 }) {
          Text(letter.status === 'waiting' ?
            $r('app.string.time_waiting_arrive_at', formatDateTime(letter.arriveAt)) :
            (letter.title || $r('app.string.time_untitled')))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.floating_card_text'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Row({ space: 6 }) {
            Text(this.statusLabel(letter)).fontSize(12).fontColor($r('sys.color.font_secondary'))
            Text(this.letterTimeText(letter))
              .fontSize(12)
              .fontColor(this.letterTimeColor(letter))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        // 多选态显示勾选圈，否则显示信件状态图标。
        if (this.mailboxSelecting) {
          SymbolGlyph(this.selectedLetterIds.has(letter.id) ?
            $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.circle'))
            .fontSize(20)
            .fontColor([this.selectedLetterIds.has(letter.id) ?
              $r('sys.color.icon_emphasize') : $r('sys.color.font_secondary')])
        } else {
          SymbolGlyph(this.letterStatusIcon(letter))
            .fontSize(18)
            .fontColor([this.letterStatusIconColor(letter)])
        }
      }
      .layoutWeight(1)
      .height(MAILBOX_PINNED_CARD_HEIGHT)
      .padding({ left: 12, right: 12 })
      .borderRadius(14)
      .alignItems(VerticalAlign.Center)
      // 固定边框宽度，选中只改变颜色，避免勾选时卡片高度变化推动下方信件。
      .border({
        width: 1.5,
        color: this.mailboxSelecting && this.selectedLetterIds.has(letter.id) ?
          $r('sys.color.icon_emphasize') : Color.Transparent
      })
      .backgroundColor($r('app.color.floating_card_bg'))
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .onClick(() => {
      if (this.revealAnimating) {
        this.skipRevealAnimation();
      } else {
        this.handleLetterClick(letter);
      }
    })
    .gesture(LongPressGesture().onAction(() => {
      if (this.revealAnimating) {
        this.skipRevealAnimation();
      } else {
        this.confirmDeleteLetter(letter);
      }
    }))
  }

  /** 集邮小卡（收藏页专用）：星标角标 + 首图 + 标题 + 心情/日期。 */
  @Builder
  wallCard(letter: TimeLetter) {
    Column({ space: 6 }) {
      this.letterCover(letter, '100%', 84, 10)
      Text(letter.title || $r('app.string.time_untitled'))
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.floating_card_text'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Row({ space: 4 }) {
        SymbolGlyph(this.moodById(letter.moodId).icon)
          .fontSize(12)
          .fontColor([$r('sys.color.font_secondary')])
        Text(this.moodById(letter.moodId).name)
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(1)
        Blank()
        Text(this.formatShortDay(letter.arriveAt))
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .layoutWeight(1)
    .padding(10)
    .borderRadius(14)
    .backgroundColor($r('app.color.floating_card_bg'))
    .onClick(() => { this.handleLetterClick(letter); })
    // 识别长按以拦截抬手产生的单击，不绑定长按动作。
    .priorityGesture(LongPressGesture())
  }

  /** 双列卡片行：收藏页集邮小卡共用（末项单卡时补占位保持等宽）。 */
  @Builder
  wallPairRow(pair: TimeLetter[]) {
    Row({ space: 10 }) {
      this.wallCard(pair[0])
      if (pair.length > 1) {
        this.wallCard(pair[1])
      } else {
        Column().layoutWeight(1)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  /** 信箱封面：16:9 比例、左上标题、右上三态状态、底部投递口。 */
  @Builder
  mailboxCover() {
    Column() {
      Row({ space: 8 }) {
        Text(this.mailboxName.length > 0 ? this.mailboxName : $r('app.string.time_mailbox_title'))
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        this.mailboxStatusBadge()
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16 })
      .alignItems(VerticalAlign.Center)

      Blank()

      // 信箱投递口：深色内凹口 + 细高光边；来信时背后光晕呼吸亮起。
      Stack({ alignContent: Alignment.Center }) {
        Row()
          .width(142)
          .height(24)
          .borderRadius(12)
          .backgroundColor($r('sys.color.icon_emphasize'))
          .opacity(this.revealSlotGlow * 0.3)
          .scale({ x: this.revealSlotGlowScale, y: this.revealSlotGlowScale })
          .shadow({
            radius: 18 * this.revealSlotGlow,
            color: $r('sys.color.icon_emphasize'),
            offsetX: 0,
            offsetY: 0
          })
        // 投递口：仅保留粗线（116×12），下方细线（88×2）已按需求删除。
        Row()
          .width(116)
          .height(12)
          .borderRadius(6)
          .backgroundColor($r('app.color.time_paper_text'))
      }
      .margin({ bottom: MAILBOX_SLOT_BOTTOM_MARGIN })
    }
    .width('100%')
    .aspectRatio(MAILBOX_COVER_ASPECT_RATIO)
    .borderRadius(18)
    .linearGradient({
      angle: 165,
      colors: [[$r('app.color.discover_selected_card_bg'), 0], [$r('app.color.floating_card_bg'), 1]]
    })
    .clip(true)
    .onAreaChange((_oldValue: Area, newValue: Area): void => {
      const h = Number(newValue.height);
      if (Number.isFinite(h) && h > 0) {
        this.mailboxCoverHeight = h;
      }
    })
  }

  /** 五种布局共用页头：16:9 封面 + 三档筛选。 */
  @Builder
  mailboxHeaderBlock() {
    Column({ space: 10 }) {
      this.mailboxCover()
      this.filterChips()
    }
    .width('100%')
  }

  /** 掉落动画中的信封精灵（贴合投递口与落点居中）。 */
  @Builder
  revealEnvelope() {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        Column() {
          Image(this.revealSpriteImage)
            .width(48)
            .height(26)
            .objectFit(ImageFit.Cover)
            .borderRadius(3)
        }
        .width(64)
        .height(42)
        .justifyContent(FlexAlign.Center)
        .borderRadius(8)
        .backgroundColor($r('app.color.time_paper_bg'))
        .border({ width: 1.5, color: $r('sys.color.icon_emphasize') })
        .shadow({
          radius: 10 + this.revealSpriteGlow * 16,
          color: $r('app.color.time_paper_line'),
          offsetX: 0,
          offsetY: 3 + this.revealSpriteGlow * 3
        })
      }
    }
    .width('100%')
    .height(MAILBOX_SPRITE_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .opacity(this.revealSpriteOpacity)
    .translate({ x: this.revealSpriteX, y: this.revealSpriteY })
    .scale({ x: this.revealSpriteScale, y: this.revealSpriteScale })
    .rotate({ angle: this.revealSpriteRotate })
    .hitTestBehavior(HitTestMode.None)
  }

  /** 邮箱式置顶卡：新抵达信件落到列表最上方后的稳定形态（尺寸与 mailRow 一致）。 */
  @Builder
  mailboxPinnedCard(letter: TimeLetter) {
    Row({ space: 10 }) {
      this.letterCover(letter, 52, 52, 10)
      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(letter.title || $r('app.string.time_untitled'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.floating_card_text'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.isUnreadArrived(letter)) {
            Text($r('app.string.time_pending_open'))
              .fontSize(11)
              .fontColor($r('sys.color.icon_emphasize'))
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(10)
              .backgroundColor($r('app.color.discover_selected_card_bg'))
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        Row({ space: 6 }) {
          Text(this.statusLabel(letter)).fontSize(12).fontColor($r('sys.color.font_secondary'))
          Text(this.letterTimeText(letter))
            .fontSize(12)
            .fontColor(this.letterTimeColor(letter))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (this.mailboxSelecting) {
        SymbolGlyph(this.selectedLetterIds.has(letter.id) ?
          $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.circle'))
          .fontSize(20)
          .fontColor([this.selectedLetterIds.has(letter.id) ?
            $r('sys.color.icon_emphasize') : $r('sys.color.font_secondary')])
      } else {
        SymbolGlyph($r('sys.symbol.envelope_fill'))
          .fontSize(18)
          .fontColor([this.isUnreadArrived(letter) ? $r('sys.color.icon_emphasize') : $r('sys.color.font_secondary')])
      }
    }
    .width('100%')
    .height(MAILBOX_PINNED_CARD_HEIGHT)
    .padding({ left: 12, right: 12 })
    .borderRadius(14)
    // 与普通列表行一致：固定边框宽度，选中只改变颜色，不改变卡片尺寸。
    .border({
      width: 1.5,
      color: (this.mailboxSelecting && this.selectedLetterIds.has(letter.id)) || this.isUnreadArrived(letter) ?
        $r('sys.color.icon_emphasize') : Color.Transparent
    })
    .backgroundColor($r('app.color.floating_card_bg'))
    .onClick(() => { this.handleLetterClick(letter); })
    .gesture(LongPressGesture().onAction(() => { this.confirmDeleteLetter(letter); }))
  }

  /** 邮箱式首个列表项：封面 + 筛选 + 置顶区，信封精灵与点击跳过层叠在最上方。 */
  @Builder
  mailboxRevealItem() {
    Stack({ alignContent: Alignment.Top }) {
      // 阴影脉冲画在置顶区裁切容器外层，避免被 clip(true) 裁掉；位于置顶卡下方不挡内容。
      if (this.revealPulseId !== '' && this.revealPulseRadius > 0) {
        Row()
          .width('100%')
          .height(MAILBOX_PINNED_CARD_HEIGHT)
          .borderRadius(14)
          .backgroundColor($r('app.color.floating_card_bg'))
          .shadow({
            radius: this.revealPulseRadius,
            color: $r('sys.color.icon_emphasize'),
            offsetX: 0,
            offsetY: 0
          })
          .translate({ y: this.mailboxHeadHeight + 10 })
          .hitTestBehavior(HitTestMode.None)
      }
      Column() {
        Column({ space: 10 }) {
          this.mailboxCover()
          this.filterChips()
        }
        .width('100%')
        .onAreaChange((_oldValue: Area, newValue: Area): void => {
          const h = Number(newValue.height);
          if (Number.isFinite(h) && h > 0) {
            this.mailboxHeadHeight = h;
          }
        })

        Stack({ alignContent: Alignment.Top }) {
          Column() {
            ForEach(this.pinnedLetters(), (letter: TimeLetter) => {
              Column() {
                this.mailboxPinnedCard(letter)
              }
              .width('100%')
              .height(MAILBOX_PINNED_WRAPPER_HEIGHT)
              .padding({ top: 10 })
            }, (letter: TimeLetter) => 'pinned:' + this.letterKey(letter))
          }
          .width('100%')
        }
        .width('100%')
        .height(this.pinnedAreaHeight)
        .clip(true)
      }
      .width('100%')

      if (this.revealRippleVisible) {
        Row()
          .width(120)
          .height(120)
          .borderRadius(60)
          .border({ width: 2, color: $r('sys.color.icon_emphasize') })
          .opacity(this.revealRippleOpacity)
          .scale({ x: this.revealRippleScale, y: this.revealRippleScale })
          .translate({ y: this.mailboxHeadHeight - 8 })
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.revealSpriteVisible) {
        this.revealEnvelope()
      }
      if (this.revealAnimating) {
        Column()
          .width('100%')
          .height(this.mailboxHeadHeight + this.pinnedAreaHeight)
          .backgroundColor(Color.Transparent)
          .onClick(() => { this.skipRevealAnimation(); })
      }
    }
    .width('100%')
  }

  /** 邮箱式布局（置顶已掉落的新抵达信件 + 其余信件列表，唯一信箱布局）。 */
  @Builder
  mailboxRevealColumn() {
    ListItem() {
      this.mailboxRevealItem()
    }
    if (this.getFilteredLetters().length === 0) {
      this.emptyState()
    }
    ForEach(this.mailboxListLetters(), (letter: TimeLetter) => {
      ListItem() {
        this.mailRow(letter)
      }
    }, (letter: TimeLetter) => this.letterKey(letter))
  }

  @Builder
  rows(items: TimeLetter[]) {
    if (items.length === 0) {
      this.emptyState()
    }
    ForEach(items, (letter: TimeLetter) => {
      ListItem() {
        this.letterItem(letter)
      }
    }, (letter: TimeLetter) => this.letterKey(letter))
  }

  private daysFor(base: number): number[] {
    const d = new Date(base);
    const first = new Date(d.getFullYear(), d.getMonth(), 1, 9);
    const result: number[] = [];
    for (let n = 0; n < first.getDay(); n++) result.push(-n);
    while (first.getMonth() === d.getMonth()) {
      result.push(first.getTime());
      first.setDate(first.getDate() + 1);
    }
    return result;
  }

  private days(): number[] {
    return this.daysFor(this.day);
  }

  private sameDay(a: number, b: number): boolean {
    return new Date(a).toDateString() === new Date(b).toDateString();
  }

  /** 日历只取已抵达信件：草稿与等待中信件不在日历页展示。 */
  private onDay(day: number): TimeLetter[] {
    return this.letters.filter((l: TimeLetter): boolean =>
      l.status === 'arrived' && this.sameDay(l.arriveAt, day));
  }

  private dayLetters(): TimeLetter[] {
    return this.onDay(this.day);
  }

  /** 日历日期下划线：当日有已抵达信件或日程（含驿光日程/系统日历日程）即标注。 */
  private dayHasScheduleOrLetter(day: number): boolean {
    return this.onDay(day).length > 0 || systemEventsOnDay(this.systemEvents, day).length > 0;
  }

  private calendarMonthKey(): string {
    const d: Date = new Date(this.day);
    return d.getFullYear().toString() + '-' + (d.getMonth() + 1).toString();
  }

  private calendarMonthRange(): number[] {
    const d: Date = new Date(this.day);
    const start: number = new Date(d.getFullYear(), d.getMonth(), 1).getTime();
    const end: number = new Date(d.getFullYear(), d.getMonth() + 1, 1).getTime();
    return [start, end];
  }

  private daySystemEvents(): SystemCalendarEvent[] {
    return systemEventsOnDay(this.systemEvents, this.day);
  }

  /** 行渲染 key：包含可变字段，系统日历编辑标题/地点/时间后即使 event.key 不变也会重建该行。 */
  private systemEventRowKey(event: SystemCalendarEvent): string {
    return event.key + '|' + event.endTime.toString() + '|' + (event.isAllDay ? '1' : '0') + '|' +
      event.title + '|' + event.location;
  }

  /** 读取当前月系统日历日程：首次进入日历栏请求权限，拒绝后由卡片按钮重新授权。 */
  private async syncSystemCalendarEvents(force: boolean = false): Promise<void> {
    if (this.detached || !this.pageActive || this.currentColumnIndex !== 1) {
      return;
    }
    const ctx: common.UIAbilityContext = this.contextForLetters();
    let granted: boolean = isCalendarReadPermissionGranted(ctx);
    if (!this.calendarPermissionRequested) {
      this.calendarPermissionRequested = true;
      if (!hasWholeCalendarReadPermission(ctx)) {
        // 若清单声明并获批 READ_WHOLE_CALENDAR（AGC ACL），先申请可读取所有应用创建的日程；
        // 未声明/未获批时静默回退普通 READ_CALENDAR（仅本应用创建的日程）。
        const wholeGranted: boolean = await requestWholeCalendarReadPermission(ctx);
        if (this.detached) {
          return;
        }
        if (wholeGranted) {
          granted = true;
        } else if (!granted) {
          granted = await requestCalendarReadPermission(ctx);
          if (this.detached) {
            return;
          }
        }
      } else if (!granted) {
        granted = await requestCalendarReadPermission(ctx);
        if (this.detached) {
          return;
        }
      }
    }
    this.calendarPermissionGranted = granted;
    this.calendarPermissionDenied = !granted;
    if (!granted) {
      this.systemEvents = [];
      this.calendarLoadedMonth = '';
      return;
    }
    const monthKey: string = this.calendarMonthKey();
    if (!force && this.calendarLoadedMonth === monthKey) {
      return;
    }
    if (this.calendarLoadedMonth !== monthKey) {
      this.systemEvents = [];
      this.calendarLoadedMonth = '';
    }
    const seq: number = ++this.calendarLoadSeq;
    const range: number[] = this.calendarMonthRange();
    try {
      const events: SystemCalendarEvent[] = await loadSystemCalendarEvents(ctx, range[0], range[1]);
      if (this.detached || seq !== this.calendarLoadSeq || monthKey !== this.calendarMonthKey()) {
        return;
      }
      this.systemEvents = events;
      this.calendarLoadedMonth = monthKey;
      syncSchedulesFromCalendar(ctx).then((synced: boolean): void => {
        if (synced) {
          refreshHomeCardForms(ctx).catch((): void => {});
        }
      }).catch((): void => {});
    } catch (err) {
      console.info(`[MinePage] load system calendar failed: ${JSON.stringify(err)}`);
    }
  }

  private async retryCalendarPermission(): Promise<void> {
    const ctx: common.UIAbilityContext = this.contextForLetters();
    let granted: boolean = isCalendarReadPermissionGranted(ctx);
    if (!granted) {
      if (!this.calendarPermissionRequested) {
        this.calendarPermissionRequested = true;
        granted = await requestCalendarReadPermission(ctx);
      } else {
        granted = await requestCalendarReadPermissionOnSetting(ctx);
      }
    }
    if (this.detached) {
      return;
    }
    this.calendarPermissionGranted = granted;
    this.calendarPermissionDenied = !granted;
    if (granted) {
      await this.syncSystemCalendarEvents(true);
    }
  }

  private async openSystemEventItem(event: SystemCalendarEvent): Promise<void> {
    const ok: boolean = await openSystemCalendarEvent(this.contextForLetters(), event.calendarId, event.eventId);
    if (this.detached) {
      return;
    }
    if (!ok) {
      this.toast($r('app.string.time_calendar_event_open_failed'));
      return;
    }
    // openEventEditPage 的 Promise 在系统编辑页关闭后 resolve：立即重读当前月日程并刷新卡片缓存。
    await this.syncSystemCalendarEvents(true);
  }

  private deletingSystemEventKey: string = '';

  /** 日程行长按：驿光创建的日程可确认删除；其它日历来源引导到系统日历处理。 */
  private handleSystemEventLongPress(event: SystemCalendarEvent): void {
    if (isYiguangCalendarEvent(event)) {
      this.getUIContext().showAlertDialog({
        message: $r('app.string.time_calendar_delete_confirm'),
        systemMaterial: currentConfirmDialogMaterial(),
        primaryButton: { value: $r('app.string.time_cancel'), action: () => {} },
        secondaryButton: {
          value: $r('app.string.time_remove'),
          action: () => {
            this.deleteSystemEventItem(event).catch(() => {});
          }
        }
      });
      return;
    }
    this.getUIContext().showAlertDialog({
      message: $r('app.string.time_calendar_delete_other_source'),
      systemMaterial: currentConfirmDialogMaterial(),
      primaryButton: { value: $r('app.string.time_cancel'), action: () => {} },
      secondaryButton: {
        value: $r('app.string.time_calendar_open_system'),
        action: () => {
          this.openSystemEventItem(event).catch(() => {});
        }
      }
    });
  }

  /** 删除驿光创建的日程：写系统日历、同步本地缓存并刷新界面与桌面卡片。 */
  private async deleteSystemEventItem(event: SystemCalendarEvent): Promise<void> {
    if (this.deletingSystemEventKey.length > 0) {
      return;
    }
    this.deletingSystemEventKey = event.key;
    const ctx: common.UIAbilityContext = this.contextForLetters();
    try {
      let granted: boolean = isCalendarWritePermissionGranted(ctx);
      if (!granted) {
        granted = await requestScheduleCalendarPermissions(ctx);
      }
      if (!granted) {
        if (!this.detached) {
          this.toast($r('app.string.time_calendar_delete_permission_denied'));
        }
        return;
      }
      const deleted: boolean = await deleteYiguangSchedule(ctx, event.calendarId, event.eventId);
      if (this.detached) {
        return;
      }
      if (!deleted) {
        this.toast($r('app.string.time_calendar_delete_failed'));
        return;
      }
      this.systemEvents = this.systemEvents.filter(
        (item: SystemCalendarEvent): boolean => item.key !== event.key);
      this.toast($r('app.string.time_calendar_delete_success'));
      await refreshHomeCardForms(ctx);
      if (!this.detached) {
        await this.syncSystemCalendarEvents(true);
      }
    } catch (err) {
      if (!this.detached) {
        this.toast($r('app.string.time_calendar_delete_failed'));
      }
    } finally {
      this.deletingSystemEventKey = '';
    }
  }

  @Builder
  systemCalendarPermissionCard() {
    ListItem() {
      Column({ space: 8 }) {
        Text($r('app.string.time_calendar_sync_title'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
          .width('100%')
        Text($r('app.string.time_calendar_sync_permission_hint'))
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
        Button($r('app.string.time_calendar_sync_allow'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .height(36)
          .fontSize(14)
          .onClick(() => {
            this.retryCalendarPermission().catch(() => {});
          })
      }
      .width('100%')
      .padding(12)
      .borderRadius(16)
      .backgroundColor($r('app.color.floating_card_bg'))
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  systemCalendarEventRow(event: SystemCalendarEvent) {
    Row({ space: 10 }) {
      Column() {
        if (event.isAllDay) {
          Text($r('app.string.time_calendar_all_day'))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.icon_emphasize'))
        } else {
          Text(formatSystemEventTimeRange(event))
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .maxLines(2)
          }
      }
      .width(92)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 4 }) {
        Text(event.title.length > 0 ? event.title : $r('app.string.time_calendar_event_untitled'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        if (event.location.length > 0) {
          Text(event.location)
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('sys.color.font_secondary')])
    }
    .width('100%')
    .padding(12)
    .borderRadius(14)
    .backgroundColor($r('app.color.floating_card_bg'))
    .onClick(() => {
      this.openSystemEventItem(event).catch(() => {});
    })
    .gesture(LongPressGesture().onAction(() => {
      this.handleSystemEventLongPress(event);
    }))
  }

  @Builder
  systemCalendarSection() {
    if (this.calendarPermissionDenied && !this.calendarPermissionGranted) {
      this.systemCalendarPermissionCard()
    } else if (this.calendarPermissionGranted) {
      if (this.daySystemEvents().length > 0) {
        ListItem() {
          Row() {
            Text($r('app.string.time_calendar_system_events'))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_secondary'))
            Blank()
            Text(this.daySystemEvents().length.toString())
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .padding({ left: 4, right: 4 })
        }
        ForEach(this.daySystemEvents(), (event: SystemCalendarEvent) => {
          ListItem() {
            this.systemCalendarEventRow(event)
          }
        }, (event: SystemCalendarEvent) => this.systemEventRowKey(event))
      }
    }
  }

  @Builder
  calendarColumn() {
    ListItem() {
      Column({ space: 10 }) {
        // 顶部日期区点击拉起日历选择 sheet 切换日期；行高 56vp 同标题行约定，保证 tap target。
        Row() {
          Text(formatDateTime(this.day).slice(0, 7).replace('-', '年') + '月').fontSize(24).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.floating_card_text'))
        }.width('100%')
        .height(56)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          // 系统对话框确定按钮 SDK 不可禁用：用 onChange 跟踪显式选日，未选过时点确定不应用。
          this.calPicked = false;
          CalendarPickerDialog.show({
            selected: new Date(this.day),
            systemMaterial: currentPopupMaterial(),
            onChange: (value: Date) => {
              this.calPicked = true;
            },
            onAccept: (value: Date) => {
              if (!this.calPicked) {
                this.toast($r('app.string.time_cal_no_pick'));
                return;
              }
              const d = new Date(value);
              this.day = new Date(d.getFullYear(), d.getMonth(), d.getDate(), 9).getTime();
              this.syncSystemCalendarEvents(false).catch(() => {});
            }
          });
        })
        Grid() {
          ForEach(this.contextForLetters().resourceManager.getStringSync($r('app.string.time_week').id).split(''),
            (name: string) => {
              GridItem() { Text(name).fontSize(12).fontColor($r('sys.color.font_secondary')) }
            })
          ForEach(this.days(), (d: number) => {
            GridItem() {
              if (d > 0) {
                // 44vp 包裹层垂直居中：选中圆缩到 32vp 时行内位置不变；点按区整行。
                Column() {
                  Text(this.sameDay(d, this.now) ? $r('app.string.time_grid_today') : new Date(d).getDate().toString())
                    .fontSize(15).textAlign(TextAlign.Center)
                    .height(this.sameDay(d, this.day) ? 32 : 44)
                    .width(this.sameDay(d, this.day) ? 32 : '100%')
                    .decoration({ type: this.dayHasScheduleOrLetter(d) ?
                      TextDecorationType.Underline : TextDecorationType.None })
                    .borderRadius(this.sameDay(d, this.day) ? 16 : 12)
                    .backgroundColor(this.sameDay(d, this.day) ?
                      $r('sys.color.icon_emphasize') : Color.Transparent)
                    .fontColor(this.sameDay(d, this.day) ? $r('app.color.on_accent') : $r('app.color.floating_card_text'))
                }.width('100%').height(44).justifyContent(FlexAlign.Center)
                .onClick(() => { this.day = d; })
              }
            }
          }, (d: number) => d.toString())
        }.columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr').rowsGap(4).width('100%')
      }.padding(12).borderRadius(16).backgroundColor($r('app.color.floating_card_bg'))
    }
    this.systemCalendarSection()
    if (this.dayLetters().length === 0 && this.daySystemEvents().length === 0) {
      this.emptyState()
    } else {
      ForEach(this.dayLetters(), (letter: TimeLetter) => {
        ListItem() {
          this.letterItem(letter)
        }
      }, (letter: TimeLetter) => this.letterKey(letter))
    }
  }



  private favoriteCount(): number {
    return this.letters.filter((l: TimeLetter): boolean => l.isFavorited && l.status === 'arrived').length;
  }

  private favoriteRows(): TimeLetter[][] {
    return this.wallPairs(getStampPreview(this.letters));
  }

  private hasStamp(id: string): boolean {
    return this.letters.some((l: TimeLetter): boolean =>
      l.isFavorited && l.status === 'arrived' && l.moodId === id);
  }

  private collectedMoodCount(): number {
    let count = 0;
    for (const m of this.moods) {
      if (this.hasStamp(m.id)) count++;
    }
    return count;
  }

  private moodById(id: string): TimeMood {
    return this.moods.find((m: TimeMood): boolean => m.id === id) ?? this.moods[0];
  }

  private mood(): TimeMood {
    return this.moodById(this.active.moodId);
  }

  private collectionSubTabs(): string[] {
    return ['letters', 'footprints'];
  }

  private collectionSubTabLabel(tab: string): Resource {
    return tab === 'footprints' ? $r('app.string.time_collection_footprints') :
      $r('app.string.time_album');
  }

  private formatTimelineDate(timestamp: number): string {
    const d = new Date(timestamp);
    const month = (d.getMonth() + 1).toString().padStart(2, '0');
    const day = d.getDate().toString().padStart(2, '0');
    return `${d.getFullYear()}.${month}.${day}`;
  }

  @Builder
  collectionEmptyState() {
    ListItem() {
      Column({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.star'))
          .fontSize(28)
          .fontColor([$r('sys.color.icon_secondary')])
        Text($r('app.string.time_collection_empty_title'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
        Text($r('app.string.time_collection_empty_hint'))
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .textAlign(TextAlign.Center)
        Button($r('app.string.time_collection_empty_action'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .height(36)
          .fontSize(14)
          .onClick(() => { this.pageTabsController.changeIndex(0); })
      }
      .width('100%')
      .padding(20)
      .borderRadius(16)
      .backgroundColor($r('app.color.floating_card_bg'))
      .alignItems(HorizontalAlign.Center)
    }
  }

  @Builder
  footprintEmptyState() {
    ListItem() {
      Column({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.clock'))
          .fontSize(28)
          .fontColor([$r('sys.color.icon_secondary')])
        Text($r('app.string.time_footprint_empty_title'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
        Text($r('app.string.time_footprint_empty_hint'))
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .textAlign(TextAlign.Center)
        Button($r('app.string.time_collection_empty_action'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .height(36)
          .fontSize(14)
          .onClick(() => { this.pageTabsController.changeIndex(0); })
      }
      .width('100%')
      .padding(20)
      .borderRadius(16)
      .backgroundColor($r('app.color.floating_card_bg'))
      .alignItems(HorizontalAlign.Center)
    }
  }

  @Builder
  footprintTimelineColumn() {
    if (this.footprintDataSource.totalCount() === 0) {
      this.footprintEmptyState()
    } else {
      ListItem() {
        Row() {
          Text($r('app.string.time_footprint_timeline_title'))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.floating_card_text'))
          Blank()
          Text($r('app.string.time_footprint_timeline_hint'))
            .fontSize(11)
            .fontColor($r('sys.color.font_secondary'))
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 4, bottom: 10 })
        .alignItems(VerticalAlign.Center)
      }
      LazyForEach(this.footprintDataSource, (letter: TimeLetter, index: number) => {
        ListItem() {
          FootprintTimelineCard({
            letter: letter,
            isLast: index === this.footprintDataSource.totalCount() - 1,
            dateText: this.formatTimelineDate(letter.arriveAt),
            moodName: this.moodById(letter.moodId).name,
            moodIcon: this.moodById(letter.moodId).icon,
            onOpen: (item: TimeLetter): void => { this.handleLetterClick(item); }
          })
        }
      }, (letter: TimeLetter): string => 'footprint-' + this.letterKey(letter))
    }
  }

  @Builder
  collectionColumn() {
    ListItem() {
      Column({ space: 12 }) {
        Row() {
          Text($r('app.string.time_collection_stamps'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.floating_card_text'))
          Blank()
          Text($r('app.string.time_collection_stamps_progress', this.collectedMoodCount(), this.moods.length))
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        Grid() {
          ForEach(this.moods, (m: TimeMood) => {
            GridItem() {
              Column({ space: 4 }) {
                Column() {
                  SymbolGlyph(m.icon)
                    .fontSize(20)
                    .fontColor([this.hasStamp(m.id) ? $r('sys.color.icon_emphasize') : $r('sys.color.icon_secondary')])
                }
                .width(34)
                .height(34)
                .borderRadius(17)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .backgroundColor(this.hasStamp(m.id) ?
                  $r('app.color.discover_selected_card_bg') : $r('app.color.floating_page_bg'))
                Text(m.name)
                  .fontSize(10)
                  .fontColor(this.hasStamp(m.id) ?
                    $r('app.color.floating_card_text') : $r('sys.color.font_secondary'))
                  .maxLines(1)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Center)
            }
          }, (m: TimeMood) => m.id)
        }
        .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr')
        .rowsGap(10)
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .margin({ bottom: 10 })
      .borderRadius(16)
      .backgroundColor($r('app.color.floating_card_bg'))
    }
    ListItem() {
      Row({ space: 6 }) {
        ForEach(this.collectionSubTabs(), (tab: string) => {
          Text(this.collectionSubTabLabel(tab))
            .fontSize(13)
            .fontWeight(this.collectionSubTab === tab ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.collectionSubTab === tab ?
              $r('sys.color.font_emphasize') : $r('sys.color.font_secondary'))
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .padding({ left: 4, right: 4, top: 8, bottom: 8 })
            .layoutWeight(1)
            .borderRadius(13)
            .backgroundColor(this.collectionSubTab === tab ?
              $r('app.color.discover_selected_card_bg') : $r('app.color.floating_page_bg'))
            .accessibilitySelected(this.collectionSubTab === tab)
            .onClick(() => { this.collectionSubTab = tab; })
        }, (tab: string) => tab)
      }
      .width('100%')
      .margin({ bottom: 10 })
      .alignItems(VerticalAlign.Center)
    }
    if (this.collectionSubTab === 'footprints') {
      this.footprintTimelineColumn()
    } else if (this.favoriteCount() === 0) {
      this.collectionEmptyState()
    } else {
      ListItem() {
        Text($r('app.string.time_collection_letters_header'))
          .width('100%')
          .padding({ left: 4, right: 4, top: 4 })
          .margin({ bottom: 10 })
          .fontSize(14)
          .fontColor($r('sys.color.font_secondary'))
      }
      ForEach(this.favoriteRows(), (pair: TimeLetter[]) => {
        ListItem() {
          Column() {
            this.wallPairRow(pair)
          }
          .padding({ bottom: 10 })
        }
      }, (pair: TimeLetter[]) => this.wallPairKey(pair))
    }
  }

  private schedule(t: number, quick: boolean = false): void {
    const earliest = getMinimumArriveTime();
    if (!quick && (!Number.isFinite(t) || t < earliest)) {
      this.toast($r('app.string.time_past'));
      return;
    }
    // active 是 @State 对象：嵌套字段修改不会触发刷新，整体替换副本以同步底部时间胶囊。
    const next: TimeLetter = copyLetter(this.active);
    next.arriveAt = quick ? earliest : t;
    next.quickMinute = quick;
    this.active = next;
    this.sheet = false;
    this.changed();
  }


  private confirmSeal(): void {
    if (this.active.quickMinute !== true &&
      (!Number.isFinite(this.active.arriveAt) || this.active.arriveAt < getMinimumArriveTime())) {
      this.toast($r('app.string.time_past'));
      this.openTimeSheet();
      return;
    }
    this.getUIContext().showAlertDialog({
      message: this.active.quickMinute === true ? $r('app.string.time_confirm_quick') :
        $r('app.string.time_confirm', formatDateTime(this.active.arriveAt)),
      systemMaterial: currentConfirmDialogMaterial(),
      primaryButton: { value: $r('app.string.time_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.time_seal'), action: () => { this.closeLetter(true); } }
    });
  }

  private choosePaper(p: TimePaperTemplate, closePanel: boolean,
    recommendation?: TimePaperRecommendation): void {
    // 引导语只在当前编辑会话的信头显示，正文与投递时间沿用原信件。
    this.activePaperRecommendation = recommendation;
    const next: TimeLetter = copyLetter(this.active);
    if (next.paperId !== p.id) {
      next.paperId = p.id;
      this.active = next;
      this.changed();
    }
    if (closePanel) this.sheet = false;
  }

  private formatShortDateTime(timestamp: number): string {
    const d = new Date(timestamp);
    const month = (d.getMonth() + 1).toString().padStart(2, '0');
    const day = d.getDate().toString().padStart(2, '0');
    const hour = d.getHours().toString().padStart(2, '0');
    const minute = d.getMinutes().toString().padStart(2, '0');
    return `${month}-${day} ${hour}:${minute}`;
  }

  private arrivalText(): ResourceStr {
    return this.active.quickMinute === true ? $r('app.string.time_after_seal') : formatDateTime(this.active.arriveAt);
  }

  private openPanel(kind: string): void {
    this.panelKind = kind;
    if (kind === 'paper') {
      this.paperRecommendations = getPaperRecommendations(loadSelfCard(this.contextForLetters()), new Date());
    } else if (kind === 'photo') {
      this.photoMultiSelect = false;
      this.refreshComposeThumbs();
    }
    this.sheet = true;
  }

  /** 第四胶囊：系统 showDatePickerDialog（UIContext）选送达日期时间，确定后写回 arriveAt。 */
  private openTimeSheet(): void {
    const earliest = getMinimumArriveTime();
    const selected: number = this.active.quickMinute === true || !Number.isFinite(this.active.arriveAt) ?
      earliest : Math.max(this.active.arriveAt, earliest);
    this.getUIContext().showDatePickerDialog({
      selected: new Date(selected),
      start: new Date(earliest),
      end: new Date(2100, 11, 31),
      showTime: true,
      useMilitaryTime: true,
      systemMaterial: currentPopupMaterial(),
      onDateAccept: (value: Date): void => {
        this.schedule(value.getTime());
      }
    });
  }

  private selectMood(id: string, closePanel: boolean): void {
    const next: TimeLetter = copyLetter(this.active);
    next.moodId = id;
    this.active = next;
    this.changed();
    if (closePanel) this.sheet = false;
  }

  /** 当前信件附图列表（只包含信件目录内的独立副本路径）。 */
  private activePhotoPaths(): string[] {
    return getLetterPhotoPaths(this.active);
  }

  private activePhotoSources(): string[] {
    return getLetterPhotoSourceIds(this.active);
  }

  /** 首页照片是否已作为当前信件附图（按来源 ID 回显，兼容旧路径/未迁移数据）。 */
  private isPhotoSelected(photo: TravelPhoto): boolean {
    const sources: string[] = this.activePhotoSources();
    if (sources.includes(photo.id)) {
      return true;
    }
    return this.activePhotoPaths().includes(photo.path);
  }

  private selectedCopyIndex(photo: TravelPhoto): number {
    const paths: string[] = this.activePhotoPaths();
    const sources: string[] = this.activePhotoSources();
    for (let i: number = 0; i < paths.length; i++) {
      if (sources[i] === photo.id) {
        return i;
      }
    }
    for (let i: number = 0; i < paths.length; i++) {
      if (paths[i] === photo.path) {
        return i;
      }
    }
    return -1;
  }

  /** 更新当前信件附图：同步 photoPaths/photoPath/photoSourceIds，并整体替换 active 触发刷新。 */
  private applyActivePhotos(paths: string[], sources: string[]): void {
    const next: TimeLetter = copyLetter(this.active);
    applyLetterPhotoSelection(next, paths, sources);
    this.active = next;
    this.changed();
  }

  /** 把首页照片复制到当前信件独立目录并追加（replaceAll 为普通态单选替换全部）。 */
  private async attachHomePhoto(photo: TravelPhoto, replaceAll: boolean, closeOnPick: boolean): Promise<void> {
    if (this.photoCopying || this.active.status !== 'draft') {
      return;
    }
    this.photoCopying = true;
    const ctx: common.UIAbilityContext = this.contextForLetters();
    const letterId: string = this.active.id;
    let dest: string = '';
    try {
      dest = await allocateLetterPhotoPath(ctx, letterId, photo.path);
      this.pendingPhotoPaths.add(dest);
      await copyPhotoToPath(photo.path, dest);
      if (this.detached || !this.visible || this.active.id !== letterId || this.active.status !== 'draft') {
        await deleteFileQuietly(dest);
        return;
      }
      const paths: string[] = replaceAll ? [] : this.activePhotoPaths().slice();
      const sources: string[] = replaceAll ? [] : this.activePhotoSources().slice();
      paths.push(dest);
      sources.push(photo.id);
      this.applyActivePhotos(paths, sources);
      if (closeOnPick) {
        this.sheet = false;
      }
    } catch {
      if (dest !== '') {
        await deleteFileQuietly(dest);
      }
      this.toast($r('app.string.time_photo_copy_failed'));
    } finally {
      if (dest !== '') {
        this.pendingPhotoPaths.delete(dest);
      }
      this.photoCopying = false;
    }
  }

  /** 取消勾选首页照片对应的信件副本，保留从系统图库追加等未匹配的附图。 */
  private detachHomePhotos(photos: TravelPhoto[]): void {
    const photoIds: Set<string> = new Set(photos.map((photo: TravelPhoto): string => photo.id));
    const photoPaths: Set<string> = new Set(photos.map((photo: TravelPhoto): string => photo.path));
    const paths: string[] = this.activePhotoPaths();
    const sources: string[] = this.activePhotoSources();
    const nextPaths: string[] = [];
    const nextSources: string[] = [];
    for (let i: number = 0; i < paths.length; i++) {
      const matched: boolean = photoIds.has(sources[i]) || photoPaths.has(paths[i]);
      if (!matched) {
        nextPaths.push(paths[i]);
        nextSources.push(sources[i] ?? '');
      }
    }
    this.applyActivePhotos(nextPaths, nextSources);
  }

  /** 影像库网格点按：多选态切换该照片是否作为信件附图；普通态单选并关闭弹窗。 */
  private onPhotoTap(photo: TravelPhoto, closeOnPick: boolean): void {
    if (this.photoCopying) {
      return;
    }
    if (this.photoMultiSelect) {
      if (this.isPhotoSelected(photo)) {
        this.detachHomePhotos([photo]);
      } else {
        this.attachHomePhoto(photo, false, false);
      }
      return;
    }
    const index: number = this.selectedCopyIndex(photo);
    if (index >= 0) {
      const paths: string[] = this.activePhotoPaths();
      const sources: string[] = this.activePhotoSources();
      this.applyActivePhotos([paths[index]], [sources[index] ?? photo.id]);
      if (closeOnPick) {
        this.sheet = false;
      }
      return;
    }
    this.attachHomePhoto(photo, true, closeOnPick);
  }

  /** 移除当前信件全部附图（只删除信件目录副本，不删除影像库/系统相册原图）。 */
  private removeActivePhotos(closePanel: boolean): void {
    if (this.photoCopying) {
      return;
    }
    this.applyActivePhotos([], []);
    if (closePanel) {
      this.sheet = false;
    }
  }

  /** 全选首页影像库：为尚未附着的照片逐个复制副本，保留已有副本/来源映射。 */
  private async selectAllHomePhotos(): Promise<void> {
    if (this.photoCopying || this.active.status !== 'draft') {
      return;
    }
    const missing: TravelPhoto[] = this.photos.filter((photo: TravelPhoto): boolean => !this.isPhotoSelected(photo));
    if (missing.length === 0) {
      return;
    }
    this.photoCopying = true;
    const ctx: common.UIAbilityContext = this.contextForLetters();
    const letterId: string = this.active.id;
    const basePaths: string[] = this.activePhotoPaths().slice();
    const baseSources: string[] = this.activePhotoSources().slice();
    const addedPaths: string[] = [];
    const addedSources: string[] = [];
    const createdPaths: string[] = [];
    let failed: boolean = false;
    try {
      for (const photo of missing) {
        if (this.detached || !this.visible || this.active.id !== letterId || this.active.status !== 'draft') {
          break;
        }
        let dest: string = '';
        try {
          dest = await allocateLetterPhotoPath(ctx, letterId, photo.path);
          this.pendingPhotoPaths.add(dest);
          await copyPhotoToPath(photo.path, dest);
          createdPaths.push(dest);
          addedPaths.push(dest);
          addedSources.push(photo.id);
        } catch {
          failed = true;
          if (dest !== '') {
            await deleteFileQuietly(dest);
            this.pendingPhotoPaths.delete(dest);
          }
        }
      }
      const canApply: boolean = !this.detached && this.visible && this.active.id === letterId &&
        this.active.status === 'draft' && addedPaths.length > 0;
      if (canApply) {
        this.applyActivePhotos(basePaths.concat(addedPaths), baseSources.concat(addedSources));
      } else {
        for (const path of createdPaths) {
          await deleteFileQuietly(path);
        }
      }
      if (failed) {
        this.toast($r('app.string.time_photo_copy_failed'));
      }
    } finally {
      for (const path of createdPaths) {
        this.pendingPhotoPaths.delete(path);
      }
      this.photoCopying = false;
    }
  }

  /** 从系统图库直接选择照片，只复制为当前信件附图，不写入旅行影像库。 */
  private async pickComposePhotosFromGallery(): Promise<void> {
    if (this.photoImporting || this.photoCopying || this.active.status !== 'draft') {
      return;
    }
    this.photoImporting = true;
    const ctx: common.UIAbilityContext = this.contextForLetters();
    const letterId: string = this.active.id;
    let createdPaths: string[] = [];
    let failedCount: number = 0;
    try {
      const options: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = 50;
      const result = await new photoAccessHelper.PhotoViewPicker().select(options);
      const uris: string[] = result.photoUris ?? [];
      if (uris.length === 0) {
        return;
      }
      if (this.detached || !this.visible || this.active.id !== letterId || this.active.status !== 'draft') {
        return;
      }
      this.photoCopying = true;
      const basePaths: string[] = this.activePhotoPaths().slice();
      const baseSources: string[] = this.activePhotoSources().slice();
      const addedPaths: string[] = [];
      for (const uri of uris) {
        if (this.detached || !this.visible || this.active.id !== letterId || this.active.status !== 'draft') {
          break;
        }
        let dest: string = '';
        try {
          dest = await allocateLetterPhotoPath(ctx, letterId, uri.split('?')[0]);
          this.pendingPhotoPaths.add(dest);
          await copyUriToPath(uri, dest);
          createdPaths.push(dest);
          addedPaths.push(dest);
        } catch {
          failedCount++;
          if (dest !== '') {
            await deleteFileQuietly(dest);
          }
        } finally {
          if (dest !== '') {
            this.pendingPhotoPaths.delete(dest);
          }
        }
      }
      const canApply: boolean = !this.detached && this.visible && this.active.id === letterId &&
        this.active.status === 'draft' && addedPaths.length > 0;
      if (canApply) {
        const addedSources: string[] = addedPaths.map((): string => '');
        this.applyActivePhotos(basePaths.concat(addedPaths), baseSources.concat(addedSources));
        createdPaths = [];
        this.sheet = false;
      }
      if (failedCount > 0) {
        this.toast($r('app.string.time_photo_copy_failed'));
      }
    } catch {
      this.toast($r('app.string.time_photo_copy_failed'));
    } finally {
      for (const path of createdPaths) {
        await deleteFileQuietly(path);
      }
      this.photoCopying = false;
      this.photoImporting = false;
    }
  }



  private isPaperTileSelected(paperId: string, recommendation?: TimePaperRecommendation): boolean {
    return recommendation === undefined ? this.active.paperId === paperId :
      this.activePaperRecommendation?.id === recommendation.id;
  }

  @Builder
  paperGroupTitle(title: Resource) {
    Text(title)
      .fontSize(12)
      .fontColor($r('sys.color.font_secondary'))
      .width('100%')
  }

  @Builder
  paperTile(p: TimePaperTemplate, closeOnPick: boolean, recommendation?: TimePaperRecommendation) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: 6 }) {
        Image(p.image)
          .width('100%')
          .height(62)
          .objectFit(ImageFit.Cover)
          .borderRadius(10)
        Text(recommendation?.title ?? p.name)
          .fontSize(12)
          .fontColor($r('app.color.floating_card_text'))
          .maxLines(recommendation === undefined ? 1 : 2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .width('100%')
      .padding(6)
      .borderRadius(14)
      .backgroundColor(this.isPaperTileSelected(p.id, recommendation) ?
        $r('app.color.discover_selected_card_bg') : $r('app.color.floating_page_bg'))
      .border({
        width: this.isPaperTileSelected(p.id, recommendation) ? 2 : 0,
        color: $r('sys.color.icon_emphasize')
      })
      if (this.isPaperTileSelected(p.id, recommendation)) {
        SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
          .fontSize(18)
          .fontColor([$r('sys.color.icon_emphasize')])
          .margin({ top: 2, right: 2 })
      }
    }
    .width('100%')
    .accessibilitySelected(this.isPaperTileSelected(p.id, recommendation))
    .onClick(() => { this.choosePaper(p, closeOnPick, recommendation); })
  }

  @Builder
  paperCategoryRow(paperIds: string[], closeOnPick: boolean) {
    Row({ space: 8 }) {
      ForEach([0, 1, 2, 3], (column: number) => {
        Column() {
          if (column < paperIds.length) {
            this.paperTile(this.paper(paperIds[column]), closeOnPick)
          }
        }
        .layoutWeight(1)
      }, (column: number): string => column.toString())
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  recommendedPaperRow(recommendations: TimePaperRecommendation[], closeOnPick: boolean) {
    Row({ space: 8 }) {
      ForEach(recommendations, (recommendation: TimePaperRecommendation) => {
        Column() {
          this.paperTile(this.paper(recommendation.paperId), closeOnPick, recommendation)
        }
        .layoutWeight(1)
      }, (recommendation: TimePaperRecommendation): string => recommendation.id)
      if (recommendations.length === 1) {
        Column().layoutWeight(1)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  private paperRows<T>(items: T[], columns: number): T[][] {
    const rows: T[][] = [];
    for (let start: number = 0; start < items.length; start += columns) {
      rows.push(items.slice(start, start + columns));
    }
    return rows;
  }

  @Builder
  moodChoices(closeOnPick: boolean) {
    Grid() {
      ForEach(getTimeMoods(), (m: TimeMood) => {
        GridItem() {
          Row({ space: 6 }) {
            SymbolGlyph(m.icon)
              .fontSize(22)
              .fontColor([this.active.moodId === m.id ?
                $r('sys.color.icon_emphasize') : $r('sys.color.font_secondary')])
            Text(m.name)
              .fontSize(14)
              .fontWeight(this.active.moodId === m.id ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.active.moodId === m.id ?
                $r('sys.color.icon_emphasize') : $r('app.color.floating_card_text'))
            if (this.active.moodId === m.id) {
              SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                .fontSize(16)
                .fontColor([$r('sys.color.icon_emphasize')])
            }
          }
          .width('100%')
          .height(60)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .borderRadius(14)
          .backgroundColor(this.active.moodId === m.id ?
            $r('app.color.discover_selected_card_bg') : $r('app.color.floating_page_bg'))
          .border({
            width: this.active.moodId === m.id ? 2 : 0,
            color: $r('sys.color.icon_emphasize')
          })
          .accessibilitySelected(this.active.moodId === m.id)
          .onClick(() => { this.selectMood(m.id, closeOnPick); })
        }
      }, (m: TimeMood) => m.id)
    }
    .columnsTemplate('1fr 1fr 1fr')
    .columnsGap(8)
    .rowsGap(8)
    .width('100%')
  }

  /** 预取影像库缩略图（沿用首页 200×200 缓存），并等待在途解码完成后刷新网格。 */
  private async refreshComposeThumbs(): Promise<void> {
    const list: TravelPhoto[] = this.photos.slice();
    if (list.length === 0) {
      return;
    }
    const preloader: PhotoPreloader = PhotoPreloader.getInstance();
    try {
      await preloader.preload(list, 100);
      await preloader.waitForPhotos(list);
    } catch {
      // 预解码失败时回退原图路径加载，不阻塞选择。
    }
    if (!this.detached) {
      this.photoThumbsTick++;
    }
  }

  private photoThumbSource(photo: TravelPhoto): image.PixelMap | string {
    if (this.photoThumbsTick >= 0) {
      const cached: image.PixelMap | null = PhotoPreloader.getInstance().getCached(photo.id);
      if (cached !== null) {
        return cached;
      }
    }
    return 'file://' + photo.path;
  }

  /** 影像库弹窗按首页同一分类规则分组（时间/地点/主题）。 */
  private photoGroups(): PhotoGroup[] {
    return resolvePhotoGroups(this.photos, this.photoDimension);
  }

  @Builder
  photoDimensionTab(label: ResourceStr, dim: number) {
    Column() {
      Text(label)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.photoDimension === dim
          ? $r('sys.color.font_emphasize') : $r('app.color.floating_card_text'))
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .opacity(this.photoDimension === dim ? 1 : INACTIVE_TITLE_OPACITY)
    }
    .height(36)
    .constraintSize({ minWidth: 62 })
    .padding({ left: 10, right: 10 })
    .justifyContent(FlexAlign.Center)
    .accessibilitySelected(this.photoDimension === dim)
    .onClick(() => { this.photoDimension = dim; })
  }

  @Builder
  photoCell(photo: TravelPhoto, position: number, closeOnPick: boolean) {
    GridItem() {
      Stack({ alignContent: Alignment.TopEnd }) {
        Image(this.photoThumbSource(photo))
          .width('100%')
          .aspectRatio(1)
          .objectFit(ImageFit.Cover)
          .borderRadius(12)
          .autoResize(true)
          .interpolation(ImageInterpolation.Medium)
          .border({
            width: this.isPhotoSelected(photo) ? 2 : 0,
            color: $r('sys.color.icon_emphasize')
          })
        if (this.isPhotoSelected(photo)) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(18)
            .fontColor([$r('sys.color.icon_emphasize')])
            .margin({ top: 4, right: 4 })
        }
      }
      .width('100%')
      .accessibilityText(photoLabel(photo, position))
      .focusable(true)
      .accessibilitySelected(this.isPhotoSelected(photo))
      .onClick(() => { this.onPhotoTap(photo, closeOnPick); })
    }
  }

  @Builder
  photoGroupSection(group: PhotoGroup, dim: number, closeOnPick: boolean) {
    Column({ space: 8 }) {
      if (dim === PHOTO_DIM_THEME && group.showBasisHeader) {
        Text(themeBasisTitle(group.basisId))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
          .padding({ top: 8 })
      }
      Text(photoGroupTitle(group, dim))
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.floating_card_text'))
        .width('100%')
      Grid() {
        ForEach(group.photos, (photo: TravelPhoto, position: number) => {
          this.photoCell(photo, position, closeOnPick)
        }, (photo: TravelPhoto) => photo.id)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr')
      .columnsGap(10)
      .rowsGap(10)
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  photoChoices(closeOnPick: boolean) {
    if (this.photos.length > 0) {
      Column({ space: 16 }) {
        ForEach(this.photoGroups(), (group: PhotoGroup, index: number) => {
          this.photoGroupSection(group, this.photoDimension, closeOnPick)
        }, (group: PhotoGroup, index: number): string =>
          `${this.photoDimension}:${photoGroupKey(group, index)}`)
      }
      .width('100%')
    } else {
      Column({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.picture_fill'))
          .fontSize(32)
          .fontColor([$r('sys.color.font_secondary')])
        Text($r('app.string.time_none'))
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding({ top: 32, bottom: 32 })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
  }

  @Builder
  paperPanel(closeOnPick: boolean) {
    // 半模态内只保留一个纵向滚动面。卡片仅用 Row 排版，避免长推荐网格占用手势和可视区。
    List({ space: 10 }) {
      if (this.paperRecommendations.length > 0) {
        ListItem() {
          this.paperGroupTitle($r('app.string.time_paper_group_recommended'))
        }
        ForEach(this.paperRows<TimePaperRecommendation>(this.paperRecommendations, 2),
          (recommendations: TimePaperRecommendation[]) => {
            ListItem() {
              this.recommendedPaperRow(recommendations, closeOnPick)
            }
          }, (recommendations: TimePaperRecommendation[]): string =>
            recommendations.map((recommendation: TimePaperRecommendation): string => recommendation.id).join('|'))
      }
      ForEach(this.paperCategories, (category: TimePaperCategory) => {
        ListItem() {
          this.paperGroupTitle(category.title)
        }
        ForEach(this.paperRows<string>(category.paperIds, 4), (paperIds: string[]) => {
          ListItem() {
            this.paperCategoryRow(paperIds, closeOnPick)
          }
        }, (paperIds: string[]): string => paperIds.join('|'))
      }, (category: TimePaperCategory): string => category.id)
    }
    .width('100%')
    .height('100%')
    .padding({ left: BOTTOM_SHEET_SIDE_PADDING, right: BOTTOM_SHEET_SIDE_PADDING })
    .contentStartOffset(this.editorSheetContentInset)
    .contentEndOffset(bottomSheetContentEndOffset(this.navigationIndicatorHeight))
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
  }

  @Builder
  moodPanel(closeOnPick: boolean) {
    Scroll() {
      Column() {
        this.moodChoices(closeOnPick)
      }
      .width('100%')
      .padding({
        left: BOTTOM_SHEET_SIDE_PADDING, right: BOTTOM_SHEET_SIDE_PADDING,
        top: this.editorSheetContentInset,
        bottom: bottomSheetContentEndOffset(this.navigationIndicatorHeight)
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
  }

  /** 影像库弹窗标题行图标按钮（与首页标题胶囊的操作图标规格一致：20fp 系统 symbol / 40×36 命中区）。
   *  仅传静态 kind，动态状态在构建函数内现取，避免 @Builder 按值传参不刷新。 */
  private allPhotosSelected(): boolean {
    if (this.photos.length === 0) return false;
    return this.photos.every((photo: TravelPhoto): boolean => this.isPhotoSelected(photo));
  }

  /** 首页同款多选入口：未多选时进入多选；多选态再次点击按“全选/取消全选”切换全部照片。 */
  private onPhotoMultiAction(): void {
    if (!this.photoMultiSelect) {
      this.photoMultiSelect = true;
      return;
    }
    if (this.photoCopying) {
      return;
    }
    if (this.allPhotosSelected()) {
      this.detachHomePhotos(this.photos);
    } else {
      this.selectAllHomePhotos();
    }
  }

  private photoActionIcon(kind: string): Resource {
    if (kind === 'multi') {
      if (!this.photoMultiSelect || this.photos.length === 0) return $r('sys.symbol.checkmark_square');
      return this.allPhotosSelected() ? $r('sys.symbol.checkmark_circle_fill') :
        $r('sys.symbol.checkmark_square_on_square');
    }
    if (kind === 'import') {
      return this.photoMultiSelect ? $r('sys.symbol.checkmark') : $r('sys.symbol.plus');
    }
    return $r('sys.symbol.minus_circle');
  }

  private photoActionLabel(kind: string): Resource {
    if (kind === 'multi') {
      if (!this.photoMultiSelect) return $r('app.string.home_multi_select');
      return this.allPhotosSelected() ? $r('app.string.home_deselect_all_photos') :
        $r('app.string.home_select_all_photos');
    }
    if (kind === 'import') {
      return this.photoMultiSelect ? $r('app.string.time_done') : $r('app.string.time_photo_choose_gallery');
    }
    return $r('app.string.time_clear');
  }

  private photoActionEnabled(kind: string): boolean {
    if (this.photoCopying) {
      return false;
    }
    if (kind === 'remove') {
      return !this.photoImporting && this.activePhotoPaths().length > 0;
    }
    if (kind === 'import' && this.photoMultiSelect) {
      return true;
    }
    return !this.photoImporting;
  }

  private onPhotoAction(kind: string): void {
    if (this.photoCopying) {
      return;
    }
    if (kind === 'multi') {
      this.onPhotoMultiAction();
    } else if (kind === 'import') {
      if (this.photoMultiSelect) {
        // 多选态「完成」：结束多选并关闭弹窗（已选附图已实时写入 active）。
        this.photoMultiSelect = false;
        this.sheet = false;
      } else {
        this.pickComposePhotosFromGallery();
      }
    } else {
      this.removeActivePhotos(true);
    }
  }

  @Builder
  photoPanelAction(kind: string) {
    Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      SymbolGlyph(this.photoActionIcon(kind))
        .fontSize(20)
        .fontColor([this.photoActionEnabled(kind) ? $r('sys.color.icon_emphasize') : $r('sys.color.font_secondary')])
    }
    .width(40)
    .height(36)
    .padding(0)
    .enabled(this.photoActionEnabled(kind))
    .opacity(this.photoActionEnabled(kind) ? 1 : 0.4)
    .backgroundColor(Color.Transparent)
    .accessibilityText(this.photoActionLabel(kind))
    .onClick(() => { this.onPhotoAction(kind); })
  }

  @Builder
  photoPanel(closeOnPick: boolean) {
    Column({ space: 12 }) {
      Row({ space: 4 }) {
        Text($r('app.string.time_photo'))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.floating_card_text'))
        Blank()
        this.photoPanelAction('multi')
        this.photoPanelAction('import')
        this.photoPanelAction('remove')
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      Row() {
        this.photoDimensionTab($r('app.string.time_photo_dim_time'), PHOTO_DIM_TIME)
        this.photoDimensionTab($r('app.string.time_photo_dim_place'), PHOTO_DIM_PLACE)
        this.photoDimensionTab($r('app.string.time_photo_dim_theme'), PHOTO_DIM_THEME)
      }
      .width('100%')
      .height(36)
      .alignItems(VerticalAlign.Center)
      Scroll() {
        this.photoChoices(closeOnPick)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .align(Alignment.Top)
      .backgroundColor(Color.Transparent)
    }
    .padding({ left: 16, right: 16, top: 12, bottom: 0 })
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }

  @Builder
  editorSheet() {
    if (this.panelKind === 'paper' || this.panelKind === 'mood') {
      BottomSheetScrollLayout({
        sheetHeader: (): void => this.editorSheetHeader(),
        sheetContent: (): void => this.editorSheetContent(),
        onContentInsetChange: (inset: number): void => { this.editorSheetContentInset = inset; }
      })
    } else {
      this.photoPanel(true)
    }
  }

  @Builder
  editorSheetHeader() {
    BottomSheetHeader({
      heading: this.panelKind === 'paper' ? $r('app.string.time_paper') : $r('app.string.time_mood')
    })
  }

  @Builder
  editorSheetContent() {
    if (this.panelKind === 'paper') {
      this.paperPanel(true)
    } else {
      this.moodPanel(true)
    }
  }

  /** 「确认封存」图标内容：信封 symbol（系统图标优先），材质由外层 GlassCapsule THICK 档承载。 */
  @Builder
  sealCapsuleContent() {
    SymbolGlyph($r('sys.symbol.envelope_fill'))
      .fontSize(20)
      .fontColor([$r('sys.color.icon_emphasize')])
  }

  @Builder
  letterTitleBar() {
    if (this.active.status === 'draft') {
      Row({ space: 8 }) {
        Blank()
        // 确认封存：圆形玻璃图标按钮（信封 symbol），THICK 档沉浸材质与底部胶囊同源；
        // 返回按钮已移除，关闭走系统返回手势 / 侧滑（bindContentCover onWillDismiss → closeLetter）。
        GlassCapsule({
          capsuleWidth: 40,
          capsuleHeight: 40,
          hitTestTransparent: true,
          useFixedStyle: true,
          fixedStyle: uiMaterial.ImmersiveStyle.THICK,
          content: (): void => { this.sealCapsuleContent(); }
        })
        .accessibilityText($r('app.string.time_seal'))
        .enabled(!this.busy && !this.closing)
        .onClick(() => { this.confirmSeal(); })
      }
      .width('100%')
      .height('100%')
      .alignItems(VerticalAlign.Center)
    }
  }

  @Builder
  paperLetterhead() {
    Row({ space: 12 }) {
      Image(this.paper(this.active.paperId).image)
        .width(92)
        .height(74)
        .borderRadius(12)
        .objectFit(ImageFit.Cover)
      Column({ space: 4 }) {
        Text(this.active.status === 'draft' ?
          this.activePaperRecommendation?.title ?? this.paper(this.active.paperId).name :
          this.paper(this.active.paperId).name)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.time_paper_text'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.active.status === 'draft' ?
          this.activePaperRecommendation?.opening ?? this.paper(this.active.paperId).opening :
          this.paper(this.active.paperId).opening)
          .fontSize(12)
          .lineHeight(17)
          .fontColor($r('app.color.time_paper_muted'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(12)
    // 信纸头卡四角圆角（上圆下圆）。
    .borderRadius(16)
    .backgroundColor($r('app.color.time_paper_bg'))
    .border({ width: 1, color: $r('app.color.time_paper_line') })
  }

  // 半模态材质只建一次并复用：bindSheet 的 options 每次渲染都会重算，若这里 new 材质，
  // 面板内每次点选（状态变化）都会重新下发材质、材质层重算一次 → 实机表现为面板轻微抖动。
  private sheetMaterialCache: uiMaterial.Material | undefined = undefined;
  private sheetMaterialCacheKey: string = '';

  /**
   * 半模态面板/菜单材质：与胶囊同源（共享工厂），按「弹窗材质」设置选择档位（默认厚 THICK）。
   * interactive 传 false：大面板若开启交互形变/光感反馈，点选面板内容时整块面板会跟着形变（同样是抖动来源）。
   */
  private sheetMaterial(): uiMaterial.Material {
    const style: string = normalizeSheetStyle(this.sheetStyleKey);
    const key: string = `sheet-${style}`;
    if (this.sheetMaterialCache === undefined || this.sheetMaterialCacheKey !== key) {
      this.sheetMaterialCache = immersiveCapsuleMaterial(style, undefined, false);
      this.sheetMaterialCacheKey = key;
    }
    return this.sheetMaterialCache;
  }



  // 胶囊图标/文案在渲染时按 kind 从 active 现取：@Builder 实参按值传递，若把选中值当参数传入，
  // 面板里改选后胶囊不会刷新；只传静态 kind，状态读取留在构建函数内才能同步（同 columnItems 注释）。
  private dockIcon(kind: string): Resource {
    if (kind === 'paper') return $r('sys.symbol.doc_text');
    if (kind === 'mood') return this.mood().icon;
    if (kind === 'photo') return $r('sys.symbol.picture_fill');
    return $r('sys.symbol.clock');
  }

  private dockText(kind: string): ResourceStr {
    if (kind === 'paper') return this.activePaperRecommendation?.title ?? this.paper(this.active.paperId).name;
    if (kind === 'mood') return this.mood().name;
    if (kind === 'photo') {
      return this.activePhotoPaths().length > 0 ? $r('app.string.time_photo_chosen') : $r('app.string.time_photo');
    }
    return this.active.quickMinute === true ? $r('app.string.time_quick') : this.formatShortDateTime(this.active.arriveAt);
  }

  /** 胶囊显示状态键：任一值变化即为该胶囊换 ForEach key，强制重建 GlassCapsule 内部内容。 */
  private dockKey(kind: string): string {
    if (kind === 'paper') return this.activePaperRecommendation?.id ?? this.active.paperId;
    if (kind === 'mood') return this.active.moodId;
    if (kind === 'photo') return this.activePhotoPaths().join('|') || '0';
    return this.active.quickMinute === true ? 'quick' : this.active.arriveAt.toString();
  }

  private dockLabel(kind: string): Resource {
    if (kind === 'paper') return $r('app.string.time_paper');
    if (kind === 'mood') return $r('app.string.time_mood');
    if (kind === 'photo') return $r('app.string.time_photo');
    return $r('app.string.time_delivery_time');
  }

  /** 底部悬浮胶囊公共内容行：图标 + 文案，固定宽度内居中（写信工具条与回信页共用）。 */
  @Builder
  dockCapsuleRow(icon: Resource, text: ResourceStr) {
    Row({ space: 5 }) {
      SymbolGlyph(icon)
        .fontSize(15)
        .fontColor([$r('sys.color.icon_emphasize')])
      Text(text)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.floating_card_text'))
        .maxLines(1)
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  /** 底部工具条胶囊内容：图标 + 文案，固定宽度内居中。 */
  @Builder
  panelCapsuleContent(kind: string) {
    this.dockCapsuleRow(this.dockIcon(kind), this.dockText(kind))
  }

  /** 底部工具条胶囊：GlassCapsule 承载材质（与半模态面板同源 THICK 档），宽度固定；kind 决定内容与点击行为。 */
  @Builder
  panelCapsule(kind: string, width: number) {
    GlassCapsule({
      capsuleHeight: 38,
      capsuleWidth: width,
      hitTestTransparent: true,
      useFixedStyle: true,
      fixedStyle: uiMaterial.ImmersiveStyle.THICK,
      content: (): void => { this.panelCapsuleContent(kind); }
    })
    .accessibilityText(this.dockLabel(kind))
    .onClick(() => { if (kind === 'time') { this.openTimeSheet(); } else { this.openPanel(kind); } })
  }

  @Builder
  dockSlot(kind: string, width: number) {
    // GlassCapsule 内部 Navigation title 不随父级状态刷新：按当前显示值换 key 重建胶囊。
    ForEach([this.dockKey(kind)], (key: string) => {
      this.panelCapsule(kind, width)
    }, (key: string) => kind + ':' + key)
  }

  @Builder
  paperDock() {
    // 全出血横滚行：负 margin 让裁切落在屏幕边，内层 Row 恢复 16vp 留白（editor() 同配方）。
    Scroll() {
      Row({ space: 4 }) {
        // 四胶囊宽度与间距按最窄手机宽度收紧：80+56+80+104+3×4+2×16=364vp，366vp 屏（Mate 80 Pro）可四枚同屏；
        // 更窄机型仍由外层横向 Scroll 兜底。文案最长：信纸/照片 4 字，时间「12-23 09:00」。
        this.dockSlot('paper', 80)
        this.dockSlot('mood', 56)
        this.dockSlot('photo', 80)
        this.dockSlot('time', 104)
      }.padding({ left: 16, right: 16 })
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    }
    .margin({ left: -16, right: -16 })
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .width('100%')
    .align(Alignment.Start)
    // 去掉浅灰底带：透明背景让信纸/沉浸材质直接透出，不再有白边遮挡。
    .padding({ top: 8, bottom: 10 + this.navigationIndicatorHeight })
    .backgroundColor(Color.Transparent)
  }

  @Builder
  paperEditor() {
    Stack({ alignContent: Alignment.Bottom }) {
      List({ scroller: this.letterScroller }) {
        ListItem() {
          Column({ space: 10 }) {
            this.paperLetterhead()
            if (this.replyOriginTime > 0) {
              Text($r('app.string.time_reply_original', formatDateTime(this.replyOriginTime)))
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
            }
            TextInput({ text: this.active.title, placeholder: $r('app.string.time_title') })
              .maxLength(80)
              .height(52)
              .fontSize(22)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.floating_card_text'))
              .placeholderColor($r('sys.color.font_secondary'))
              .backgroundColor(Color.Transparent)
              // 去掉输入框默认圆角，避免透明背景时左上/左下圆角裁切文字。
              .borderRadius(0)
              .padding({ left: 0, right: 0 })
              .onChange((v: string) => { this.active.title = v; this.changed(); })
            // 正文不设固定高度/layoutWeight：TextArea 高度随内容自适应，滚动交给外层 List，
            // 否则 TextArea 内部滚动会在松手后回跳到光标处，长文无法滑回顶部。
            TextArea({ text: this.active.content, placeholder: $r('app.string.time_body'), controller: this.bodyController })
              .id('letterBody')
              .maxLength(20000)
              .constraintSize({ minHeight: 280 })
              .fontSize(16)
              .lineHeight(28)
              .fontColor($r('app.color.floating_card_text'))
              .placeholderColor($r('sys.color.font_secondary'))
              .backgroundColor(Color.Transparent)
              // 去掉输入框默认圆角，避免透明背景时左上/左下圆角裁切文字。
              .borderRadius(0)
              .padding({ left: 0, right: 0, top: 0, bottom: 0 })
              .onFocus((): void => {
                this.bodyFocused = true;
                this.revealCaret();
              })
              .onBlur((): void => {
                this.bodyFocused = false;
                clearTimeout(this.caretRevealTimer);
                this.caretRevealTimer = -1;
              })
              // 滚动交给 List 后系统不再自动把光标带入视野：输入/点选移动光标后自行带回可视区。
              .onChange((v: string) => {
                this.active.content = v;
                this.changed();
                this.revealCaret();
              })
              .onTextSelectionChange((_selectionStart: number, _selectionEnd: number): void => {
                this.revealCaret();
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .enabled(!this.closing)
        }
      }
      .id('letterList')
      .width('100%')
      .height('100%')
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      .clip(true)
      .contentStartOffset(this.listStartOffset())
      // 末尾留白让开工具条、手势区，以及 List 仍布局在键盘背后的部分。
      .contentEndOffset(100 + this.navigationIndicatorHeight + this.editorKeyboardInset)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .transition(heroSwitchTransition(this.motion))

      this.paperDock()
    }
    .width('100%')
    .height('100%')
    // showClose:false 去掉系统半模态右上角关闭按钮；下拉/返回手势仍可关闭。
    // systemMaterial 让面板与底部胶囊同材质（共享工厂 THICK 档）；高度 MEDIUM=窗口 60%（手机推荐规格）。
    .bindSheet($$this.sheet, this.editorSheet(), {
      height: SheetSize.MEDIUM,
      dragBar: true,
      showClose: false,
      systemMaterial: this.sheetMaterial()
    })
  }

  @Builder
  reader() {
    Text(this.active.title).fontSize(22).fontWeight(FontWeight.Bold)
    Text(formatDateTime(this.active.arriveAt)).fontSize(13).fontColor($r('sys.color.font_secondary'))
    ForEach(getTimeMoods().filter((m: TimeMood) => m.id === this.active.moodId), (m: TimeMood) => {
      Row({ space: 6 }) {
        SymbolGlyph(m.icon).fontSize(18).fontColor([$r('sys.color.icon_emphasize')])
        Text(m.name).fontSize(13)
      }
    }, (m: TimeMood) => m.id)
    Text(this.active.content).fontSize(16).lineHeight(28).width('100%')
      .onAppear(() => { this.markRead(); })
  }

  private readerDockIcon(kind: string): Resource {
    if (kind === 'photo') {
      return $r('sys.symbol.picture_fill');
    }
    if (kind === 'favorite') {
      return this.active.isFavorited ? $r('sys.symbol.star_fill') : $r('sys.symbol.star');
    }
    return $r('sys.symbol.arrowshape_turn_up_left');
  }

  private readerDockText(kind: string): Resource {
    if (kind === 'photo') {
      return $r('app.string.time_photo_count', this.readerPhotoPaths().length);
    }
    if (kind === 'favorite') {
      return this.active.isFavorited ? $r('app.string.time_undo') : $r('app.string.time_favorite');
    }
    return $r('app.string.time_reply');
  }

  private readerPhotoPaths(): string[] {
    return getLetterPhotoPaths(this.active);
  }

  private readerCapsuleScale(): number {
    const rawScale: number = this.contextForLetters().config.fontSizeScale ?? 1;
    if (!Number.isFinite(rawScale) || rawScale < 1) {
      return 1;
    }
    return rawScale;
  }

  private readerCapsuleWidth(): number {
    const scale: number = this.readerCapsuleScale();
    const count: number = this.readerPhotoPaths().length > 0 ? 3 : 2;
    let windowWidth: number = this.viewportWidth;
    if (!Number.isFinite(windowWidth) || windowWidth <= 0) {
      windowWidth = 366;
    }
    const limitedWidth: number = Math.min(windowWidth, CONTENT_MAX_WIDTH);
    const innerWidth: number = limitedWidth - 2 * 16 - (count - 1) * 6;
    const shared: number = Math.floor(innerWidth / count);
    const capped: number = Math.min(160, shared);
    const minWidth: number = 100 * scale;
    return Math.max(capped, minWidth);
  }

  private readerCapsuleHeight(): number {
    return 38 * this.readerCapsuleScale();
  }

  private readerFavoriteKey(): string {
    return `${this.active.isFavorited ? '1' : '0'}-${this.readerCapsuleWidth()}`;
  }

  /** 打开收信页影像库：以信件附图构建临时预览列表（全屏查看/左右滑/双指缩放）。 */
  private openLetterPhotos(): void {
    const paths: string[] = this.readerPhotoPaths();
    if (paths.length === 0) {
      return;
    }
    this.letterPreviewPhotos = paths.map((path: string, index: number): TravelPhoto => ({
      id: this.active.id + '_photo_' + index.toString(),
      path: path,
      takenDate: '',
      place: '',
      theme: ''
    }));
    this.letterPreviewIndex = 0;
    this.letterPreviewVisible = true;
  }

  @Builder
  letterPhotoPreview() {
    PhotoPreview({
      isShow: this.letterPreviewVisible,
      photos: this.letterPreviewPhotos,
      initialIndex: this.letterPreviewIndex,
      onPreviewDisappear: (): void => {
        this.letterPreviewVisible = false;
      }
    })
  }

  @Builder
  readerCapsuleContent(kind: string) {
    this.dockCapsuleRow(this.readerDockIcon(kind), this.readerDockText(kind))
  }

  /** 回信页底部悬浮胶囊：与写信工具条同源 THICK 玻璃材质/高度/文案规格；按底部胶囊数量自适应宽度。 */
  @Builder
  readerCapsule(kind: string, width: number) {
    GlassCapsule({
      capsuleHeight: this.readerCapsuleHeight(),
      capsuleWidth: width,
      hitTestTransparent: true,
      useFixedStyle: true,
      fixedStyle: uiMaterial.ImmersiveStyle.THICK,
      content: (): void => { this.readerCapsuleContent(kind); }
    })
    .accessibilityText(this.readerDockText(kind))
    .focusable(true)
    .enabled(!this.busy && !this.closing)
    .scale({
      x: kind === 'favorite' ? this.favoriteIconScale : 1,
      y: kind === 'favorite' ? this.favoriteIconScale : 1
    })
    .onClick(() => {
      if (kind === 'favorite') {
        this.favorite();
      } else if (kind === 'photo') {
        this.openLetterPhotos();
      } else {
        if (!this.ready || this.busy || this.closing) return;
        const original = this.active;
        this.openLetter(createReplyDraft(original));
        this.replyOriginTime = original.arriveAt;
        this.changed();
      }
    })
  }

  @Builder
  readerDock() {
    Scroll() {
      Row({ space: 6 }) {
        ForEach([this.readerFavoriteKey()], (key: string) => {
          this.readerCapsule('favorite', this.readerCapsuleWidth())
        }, (key: string) => `reader-favorite-${key}`)
        this.readerCapsule('reply', this.readerCapsuleWidth())
        if (this.readerPhotoPaths().length > 0) {
          ForEach([this.readerPhotoPaths().join('|')], (photoKey: string) => {
            this.readerCapsule('photo', this.readerCapsuleWidth())
          }, (photoKey: string) => `reader-photo-${photoKey}`)
        }
      }
      .padding({ left: 16, right: 16 })
    }
    .margin({ left: -16, right: -16 })
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .width('100%')
    .align(Alignment.Center)
    .padding({ top: 8, bottom: 10 + this.navigationIndicatorHeight })
    .backgroundColor(Color.Transparent)
  }

  @Builder
  letterScreen() {
    // 与标签页同一沉浸配方（BlurredTitlePage）：
    // HdsNavigation 渐变模糊标题栏浮于内容之上；各写信样式自带 List 滚动面，
    // expandSafeArea 扩展进状态栏与手势区，contentStartOffset/contentEndOffset 定位首末项。
    BlurredTitlePage({
      scrollers: [this.letterScroller],
      titleTopInset: this.statusBarHeight,
      titleContent: (): void => this.letterTitleBar(),
      pageContent: (): void => this.letterPage()
    })
  }

  @Builder
  readerPage() {
    Stack({ alignContent: Alignment.Bottom }) {
      List({ scroller: this.letterScroller }) {
        ListItem() {
          Column({ space: 14 }) {
            this.paperLetterhead()
            this.reader()
          }.width('100%')
          // 左右留白放在内容 Column 上：横向滚动行随留白内缩，不再贴屏幕边被裁切。
          .padding({ left: 16, right: 16 })
          .enabled(!this.closing)
        }
      }.width('100%')
      .height('100%')
      .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
      .clip(true)
      .contentStartOffset(this.listStartOffset())
      // 末尾留白让开底部悬浮胶囊与手势区（同写信页工具条）。
      .contentEndOffset(62 + this.readerCapsuleHeight() + this.navigationIndicatorHeight)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .transition(heroSwitchTransition(this.motion))

      this.readerDock()
    }
    .width('100%')
    .height('100%')
    .bindContentCover($$this.letterPreviewVisible, this.letterPhotoPreview(), {
      transition: fullScreenFadeTransition(),
      onDisappear: (): void => {
        if (!this.letterPreviewVisible) {
          this.letterPreviewPhotos = [];
        }
      }
    })
  }

  @Builder
  letterPage() {
    if (this.active.status === 'draft') {
      // 写信页固定为沉浸信纸（其余样式已随设置移除）。
      this.paperEditor()
    } else if (this.active.status === 'arrived') {
      this.readerPage()
    }
  }

  @State private mailboxRevision: number = 0;

  private onMailboxChange(): void {
    this.mailboxRevision++;
    this.footprintDataSource.notifyDataReload(getFootprintLetters(this.letters));
    this.syncPinnedHeight();
    try {
      refreshHomeCardForms(this.contextForLetters()).catch((): void => {});
    } catch {
      // 卡片刷新失败不影响信箱页面。
    }
  }

  // Builder 实参按值传递，数据变化时同步更新统计与列表，保留外层滚动容器。
  @Builder
  columnItems(index: number) {
    ForEach([this.mailboxRevision], (revision: number) => {
      if (index === 0) {
        ForEach([this.mailboxFilter], (filter: TimeMailboxFilter) => {
          this.mailboxRevealColumn()
        }, (filter: TimeMailboxFilter) => filter)
      } else if (index === 1) {
        ForEach([this.day], (day: number) => {
          this.calendarColumn()
        }, (day: number) => day.toString())
      } else {
        this.collectionColumn()
      }
    }, (revision: number) => revision.toString())
  }

  @Builder
  refreshableColumn(index: number) {
    RefreshableList({
      refreshEnabled: false,
      bottomInset: this.bottomInset,
      listItemSpacing: index === 2 ? 0 : 10,
      listStartOffset: TITLE_LIST_START_OFFSET,
      endOffsetExtra: index === 0 ? 68 : 0,
      scroller: this.columnScrollers[index],
      listItems: (): void => this.columnItems(index)
    })
  }

  @Builder
  columnTitles() {
    ScrollableTitleTabs({
      labels: this.titleLabels,
      activeIndex: this.currentColumnIndex,
      onSelect: (index: number): void => this.pageTabsController.changeIndex(index),
      actions: (): void => this.columnTitleActions()
    })
  }

  @Builder
  columnTitleActions() {
    if (this.currentColumnIndex === 1) {
      GlassCapsule({
        capsuleWidth: 120,
        capsuleHeight: 40,
        content: (): void => this.calendarCapsuleActions()
      })
    } else if (this.currentColumnIndex === 0) {
      GlassCapsule({
        capsuleWidth: 120,
        capsuleHeight: 40,
        content: (): void => this.mailboxCapsuleActions()
      })
    } else {
      GlassCapsule({
        capsuleWidth: 40,
        capsuleHeight: 40,
        content: (): void => this.moreAction()
      })
    }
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
    TabContent() {
      this.refreshableColumn(2)
    }
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  columnPager() {
    TitlePageTabs({
      controller: this.pageTabsController,
      initialIndex: this.currentColumnIndex,
      pages: (): void => this.titlePages(),
      onPageChange: (index: number): void => {
        const alreadySelected: boolean = this.currentColumnIndex === index;
        this.currentColumnIndex = index;
        if (index !== 0 && this.mailboxSelecting) {
          this.mailboxSelecting = false;
        }
        if (alreadySelected) {
          return;
        }
        if (index === 0) {
          this.checkMailboxReveal();
        } else {
          this.cancelRevealAnimation();
          if (index === 1) {
            this.syncSystemCalendarEvents(true).catch(() => {});
          }
        }
        this.syncLetterKnockShare();
      }
    })
  }

  @Builder
  writeAction() {
    Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      // 纯 ＋ 图标（「写信」文字随按钮移除，无障碍文案保留）。
      SymbolGlyph($r('sys.symbol.plus'))
        .fontSize(28)
        .fontColor([$r('sys.color.icon_emphasize')])
    }
    .width('100%')
    .height('100%')
    .padding(0)
    .enabled(this.ready && !this.busy)
    .accessibilityText($r('app.string.time_write'))
    .onClick(() => {
      if (this.writeFabDragging || Date.now() - this.writeFabLastDragEndAt < 250) return;
      this.compose();
    })
  }

  /** 信箱栏侧边浮动写信按钮：圆形玻璃材质 56×56，可拖动并跟随智感握姿。 */
  @Builder
  writeFab() {
    GlassCapsule({
      capsuleWidth: WRITE_FAB_SIZE,
      capsuleHeight: WRITE_FAB_SIZE,
      content: (): void => { this.writeAction(); }
    })
  }

  @Builder
  writeFabHost() {
    Stack() {
      this.writeFab()
    }
    .width(WRITE_FAB_SIZE)
    .height(WRITE_FAB_SIZE)
    .id('mailboxWriteFab')
    .position({ left: this.currentWriteFabLeft(), bottom: this.currentWriteFabBottom() })
    .translate({ x: this.writeFabDragX, y: this.writeFabDragY })
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.All, distance: 5 })
        .onActionStart(() => { this.startWriteFabDrag(); })
        .onActionUpdate((event: GestureEvent) => { this.updateWriteFabDrag(event); })
        .onActionEnd(() => { this.endWriteFabDrag(true); })
        .onActionCancel(() => { this.endWriteFabDrag(false); })
    )
  }

  build() {
    // bindContentCover（写信/读信）与 bindSheet（邮箱名称编辑）不能挂同一节点：拆成内外两层 Stack 各自承载，
    // 否则打开写信（visible=true）时覆盖层不会显示。
    Stack({ alignContent: Alignment.BottomEnd }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        BlurredTitlePage({
          scrollers: this.columnScrollers,
          titleContent: (): void => this.columnTitles(),
          pageContent: (): void => this.columnPager()
        })
        // 浮动写信按钮仅信箱栏显示。
        if (this.currentColumnIndex === 0) {
          this.writeFabHost()
        }
      }
      .width('100%')
      .height('100%')
      .onAreaChange((_oldValue: Area, newValue: Area): void => {
        this.onRootAreaChange(newValue);
      })
      .bindContentCover($$this.visible, this.letterScreen(), {
        modalTransition: ModalTransition.DEFAULT,
        onWillDismiss: () => { this.closeLetter(false); }
      })
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.mailboxNameSheetVisible, this.mailboxNameEditorSheet(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      systemMaterial: this.sheetMaterial()
    })
  }
}
