import { common } from '@kit.AbilityKit';
import { uiMaterial } from '@kit.ArkUI';
import {
  BlurredTitlePage, CONTENT_MAX_WIDTH, PAGE_SIDE_PADDING, TITLE_BAR_HEIGHT, TITLE_LIST_START_OFFSET
} from '../components/BlurredTitlePage';
import { markFirstLaunchGuideShown } from '../common/FirstLaunchGuide';
import {
  isFirstLaunchLetterDelivered, requestOpenFirstLaunchLetter, seedFirstLaunchLetterIfNeeded
} from '../common/FirstLaunchLetter';
import { currentPopupMaterial } from '../common/SheetMaterial';
import { syncWritingRecommendationReminders } from '../common/WritingRecommendationReminder';
import {
  SelfCard, SelfEvent, SelfEventType, SELF_EVENT_TYPES, copySelfCard, createDefaultSelfCard,
  formatIsoDate, isValidSolarDateString, loadSelfCard, parseSolarDate, saveSelfCard,
  selfCardSolarBirthday, selfEventTypeTitle
} from '../common/SelfCard';

const GUIDE_BOTTOM_INSET: number = 32;
const HERO_ICON_SIZE: number = 84;
const HERO_ICON_FONT_SIZE: number = 36;
const CARD_PADDING: number = 16;
const AUTHOR_MESSAGE_LINE_HEIGHT: number = 24;
const FEATURE_SLIDE_HEIGHT: number = 432;
const SELF_CARD_EVENT_AREA_HEIGHT: number = 86;
const SELF_CARD_DEFAULT_BIRTH_YEAR: number = 1990;
const SELF_CARD_EVENT_NAME_MAX_LENGTH: number = 20;
const SELF_CARD_BIRTHDAY_MIN_DATE: Date = new Date(1900, 0, 1);
const SELF_CARD_BIRTHDAY_MAX_DATE: Date = new Date(2100, 11, 31);

/** 首次启动功能特性轮播的一屏内容；五条能力按「每个特性条目一屏」拆分展示。 */
interface GuideFeatureSlide {
  section: Resource;
  title: Resource;
  detail: Resource;
  icon: Resource;
}

/**
 * 首次启动引导页：首次启动（preferences 无 firstLaunchGuideShown 标记）由 EntryAbility 加载；
 * 先展示五屏「功能特性介绍」轮播（末屏为本人卡片填写：出生日期必填、重要事件可选、仅本地保存），
 * 再进入欢迎页与「作者想说的话」；点击「开始使用」沿用既有逻辑写入标记并 replaceUrl 进入 pages/Index。
 */
@Entry
@Component
struct GuidePage {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  private pageScroller: Scroller = new Scroller();
  private featureSwiperController: SwiperController = new SwiperController();
  private starting: boolean = false;
  @State private showFeatureIntro: boolean = true;
  @State private featureIndex: number = 0;
  @State private selfCardBirthday: string = '';
  @State private selfCardEvents: SelfEvent[] = [];
  @State private selfCardEventSheetVisible: boolean = false;
  @State private selfCardEventEditId: string = '';
  @State private selfCardEventTypeDraft: SelfEventType = 'school_start';
  @State private selfCardEventNameDraft: string = '';
  @State private selfCardEventDateDraft: string = '';
  private savedSelfCard: SelfCard = createDefaultSelfCard();
  private selfCardEventSeq: number = 0;
  private selfCardEventSheetMaterialCache: uiMaterial.Material | undefined = undefined;
  private features: GuideFeatureSlide[] = [
    {
      section: $r('app.string.guide_features_home'),
      title: $r('app.string.guide_features_import_title'),
      detail: $r('app.string.guide_features_import_detail'),
      icon: $r('sys.symbol.picture')
    },
    {
      section: $r('app.string.guide_features_time'),
      title: $r('app.string.guide_features_letter_title'),
      detail: $r('app.string.guide_features_letter_detail'),
      icon: $r('sys.symbol.paperplane_fill')
    },
    {
      section: $r('app.string.guide_features_time'),
      title: $r('app.string.guide_features_schedule_title'),
      detail: $r('app.string.guide_features_schedule_detail'),
      icon: $r('sys.symbol.calendar_fill')
    },
    {
      section: $r('app.string.guide_features_time'),
      title: $r('app.string.guide_features_card_title'),
      detail: $r('app.string.guide_features_card_detail'),
      icon: $r('sys.symbol.rectangle_grid_1x2')
    },
    {
      section: $r('app.string.guide_features_mine'),
      title: $r('app.string.guide_features_self_card_title'),
      detail: $r('app.string.guide_features_self_card_detail'),
      icon: $r('sys.symbol.person_badge_heart_fill')
    }
  ];

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context) {
      this.savedSelfCard = loadSelfCard(context);
      this.selfCardBirthday = selfCardSolarBirthday(this.savedSelfCard);
      this.selfCardEvents = this.savedSelfCard.events;
    }
  }

  private async startExperience(): Promise<void> {
    if (this.starting) {
      return;
    }
    this.starting = true;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (context) {
      await seedFirstLaunchLetterIfNeeded(context);
      markFirstLaunchGuideShown(context);
      if (isFirstLaunchLetterDelivered(context)) {
        requestOpenFirstLaunchLetter();
      }
    }
    this.getUIContext().getRouter().replaceUrl({ url: 'pages/Index' }).catch(() => {
      this.starting = false;
    });
  }

  private persistSelfCard(card: SelfCard): boolean {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context === undefined) {
      return false;
    }
    const saved: SelfCard | undefined = saveSelfCard(context, card);
    if (saved === undefined) {
      this.getUIContext().getPromptAction().showToast({
        message: $r('app.string.settings_self_card_save_failed')
      });
      return false;
    }
    this.savedSelfCard = saved;
    this.selfCardBirthday = selfCardSolarBirthday(saved);
    this.selfCardEvents = saved.events;
    syncWritingRecommendationReminders(context, true);
    return true;
  }

  private updateSelfCardBirthday(birthday: string): void {
    if (birthday.length > 0 && !isValidSolarDateString(birthday)) {
      return;
    }
    if (this.savedSelfCard.birthday === birthday && this.savedSelfCard.birthdayCalendar === 'solar') {
      this.selfCardBirthday = birthday;
      return;
    }
    const card: SelfCard = copySelfCard(this.savedSelfCard);
    card.birthday = birthday;
    card.birthdayCalendar = 'solar';
    card.birthdayLeapMonth = false;
    this.persistSelfCard(card);
  }

  private showSelfCardBirthdayPicker(): void {
    const existing = parseSolarDate(this.selfCardBirthday);
    const selected: Date = existing !== null ? new Date(existing.year, existing.month - 1, existing.day) :
      new Date(SELF_CARD_DEFAULT_BIRTH_YEAR, 0, 1);
    CalendarPickerDialog.show({
      selected,
      start: SELF_CARD_BIRTHDAY_MIN_DATE,
      end: SELF_CARD_BIRTHDAY_MAX_DATE,
      systemMaterial: currentPopupMaterial(),
      onAccept: (value: Date): void => {
        const date: Date = new Date(value);
        const chosen: string = formatIsoDate(date.getFullYear(), date.getMonth() + 1, date.getDate());
        this.updateSelfCardBirthday(chosen);
      }
    });
  }

  private selfCardEventSheetMaterial(): uiMaterial.Material {
    if (this.selfCardEventSheetMaterialCache === undefined) {
      this.selfCardEventSheetMaterialCache = currentPopupMaterial();
    }
    return this.selfCardEventSheetMaterialCache;
  }

  private resetSelfCardEventDraft(): void {
    this.selfCardEventEditId = '';
    this.selfCardEventTypeDraft = 'school_start';
    this.selfCardEventNameDraft = '';
    this.selfCardEventDateDraft = '';
  }

  private openSelfCardEventEditor(event?: SelfEvent): void {
    if (event !== undefined) {
      this.selfCardEventEditId = event.id;
      this.selfCardEventTypeDraft = event.type;
      this.selfCardEventNameDraft = event.name;
      this.selfCardEventDateDraft = event.date;
    } else {
      this.resetSelfCardEventDraft();
    }
    this.selfCardEventSheetVisible = true;
  }

  private closeSelfCardEventEditor(): void {
    this.selfCardEventSheetVisible = false;
  }

  private newSelfCardEventId(): string {
    this.selfCardEventSeq++;
    return 'self_event_' + Date.now().toString() + '_' + this.selfCardEventSeq.toString();
  }

  private selfCardEventTitle(event: SelfEvent): ResourceStr {
    return event.type === 'custom' ? event.name : selfEventTypeTitle(event.type);
  }

  private showSelfCardEventDatePicker(): void {
    const existing = parseSolarDate(this.selfCardEventDateDraft);
    const selected: Date = existing !== null ? new Date(existing.year, existing.month - 1, existing.day) : new Date();
    CalendarPickerDialog.show({
      selected,
      start: SELF_CARD_BIRTHDAY_MIN_DATE,
      end: SELF_CARD_BIRTHDAY_MAX_DATE,
      systemMaterial: currentPopupMaterial(),
      onAccept: (value: Date): void => {
        const date: Date = new Date(value);
        this.selfCardEventDateDraft = formatIsoDate(date.getFullYear(), date.getMonth() + 1, date.getDate());
      }
    });
  }

  private saveSelfCardEventFromSheet(): void {
    if (!isValidSolarDateString(this.selfCardEventDateDraft)) {
      this.getUIContext().getPromptAction().showToast({
        message: $r('app.string.guide_self_card_event_date_required')
      });
      return;
    }
    const type: SelfEventType = this.selfCardEventTypeDraft;
    const name: string = type === 'custom' ? this.selfCardEventNameDraft.trim() : '';
    if (type === 'custom' && name.length === 0) {
      this.getUIContext().getPromptAction().showToast({
        message: $r('app.string.guide_self_card_event_name_required')
      });
      return;
    }
    const date: string = this.selfCardEventDateDraft;
    const current: SelfEvent | undefined = this.savedSelfCard.events.find((event: SelfEvent): boolean =>
      event.id === this.selfCardEventEditId);
    const id: string = current !== undefined ? current.id : this.newSelfCardEventId();
    const event: SelfEvent = { id, type, name, date, recordedOn: current?.recordedOn };
    if (current === undefined) {
      const now: Date = new Date();
      const today: string = formatIsoDate(now.getFullYear(), now.getMonth() + 1, now.getDate());
      if (date < today) {
        event.recordedOn = today;
      }
    }
    const card: SelfCard = copySelfCard(this.savedSelfCard);
    card.events = current === undefined ? card.events.concat(event) :
      card.events.map((item: SelfEvent): SelfEvent => item.id === id ? event : item);
    if (this.persistSelfCard(card)) {
      this.closeSelfCardEventEditor();
    }
  }

  private deleteSelfCardEvent(eventId: string): void {
    const card: SelfCard = copySelfCard(this.savedSelfCard);
    card.events = card.events.filter((event: SelfEvent): boolean => event.id !== eventId);
    this.persistSelfCard(card);
  }

  private featureCarouselHeight(): number {
    return FEATURE_SLIDE_HEIGHT;
  }

  private nextFeature(): void {
    if (this.featureIndex < this.features.length - 1) {
      this.featureSwiperController.showNext();
      return;
    }
    if (!isValidSolarDateString(this.selfCardBirthday)) {
      this.getUIContext().getPromptAction().showToast({
        message: $r('app.string.guide_self_card_birthday_required')
      });
      return;
    }
    this.showFeatureIntro = false;
    setTimeout((): void => {
      try {
        this.pageScroller.scrollTo({ xOffset: 0, yOffset: -TITLE_LIST_START_OFFSET, animation: false });
      } catch {
        // 页面切换瞬间列表尚未挂载时忽略回到顶部。
      }
    }, 0);
  }

  @Builder
  titleRow() {
    // 左上角不显示标题文字，仅保留标题栏高度占位以维持整页沉浸布局。
    Row()
      .height(TITLE_BAR_HEIGHT)
      .width('100%')
  }

  @Builder
  heroSection() {
    Column({ space: 10 }) {
      Stack() {
        SymbolGlyph($r('sys.symbol.envelope_fill'))
          .fontSize(HERO_ICON_FONT_SIZE)
          .fontColor([$r('sys.color.icon_emphasize')])
      }
      .width(HERO_ICON_SIZE)
      .height(HERO_ICON_SIZE)
      .borderRadius(HERO_ICON_SIZE / 2)
      .backgroundColor($r('app.color.home_grid_icon_bg'))

      Text($r('app.string.guide_hero_title'))
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.floating_card_text'))

      Text($r('app.string.guide_hero_subtitle'))
        .fontSize(13)
        .fontColor($r('sys.color.font_secondary'))
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 20, bottom: 12 })
  }

  @Builder
  authorCard() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.heart_fill'))
          .fontSize(18)
          .fontColor([$r('sys.color.icon_emphasize')])
        Text($r('app.string.guide_author_title'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text($r('app.string.guide_author_message'))
        .width('100%')
        .fontSize(14)
        .lineHeight(AUTHOR_MESSAGE_LINE_HEIGHT)
        .fontColor($r('app.color.floating_card_text'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(CARD_PADDING)
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
  }

  @Builder
  startAction() {
    Button($r('app.string.guide_start_action'))
      .type(ButtonType.Capsule)
      .buttonStyle(ButtonStyleMode.EMPHASIZED)
      .width('100%')
      .height(48)
      .fontSize(16)
      .enabled(!this.starting)
      .onClick(() => {
        this.startExperience();
      })
  }

  @Builder
  featureHeader() {
    Column({ space: 6 }) {
      Text($r('app.string.guide_features_title'))
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.floating_card_text'))
      Text($r('app.string.guide_features_subtitle'))
        .fontSize(13)
        .lineHeight(19)
        .fontColor($r('sys.color.font_secondary'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 20, bottom: 8 })
  }

  /** 五屏特性介绍共用同一套标题/分区/正文样式，保证切换时视觉一致。 */
  @Builder
  featureHeading(slide: GuideFeatureSlide) {
    Row({ space: 8 }) {
      SymbolGlyph(slide.icon)
        .fontSize(20)
        .fontColor([$r('sys.color.icon_emphasize')])
      Text(slide.section)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_secondary'))
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)

    Text(slide.title)
      .width('100%')
      .fontSize(20)
      .fontWeight(FontWeight.Bold)
      .fontColor($r('app.color.floating_card_text'))

    Text(slide.detail)
      .width('100%')
      .fontSize(15)
      .lineHeight(24)
      .fontColor($r('app.color.floating_card_text'))
  }

  @Builder
  featureSlide(slide: GuideFeatureSlide) {
    Column({ space: 12 }) {
      this.featureHeading(slide)
    }
    .width('100%')
    .height('100%')
    .padding(CARD_PADDING)
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Start)
    .accessibilityGroup(true)
  }

  @Builder
  selfCardBirthdayRow() {
    Row({ space: 8 }) {
      Text($r('app.string.settings_self_card_birthday'))
        .fontSize(15)
        .fontColor($r('app.color.floating_card_text'))
      Text($r('app.string.guide_self_card_required'))
        .fontSize(11)
        .fontColor($r('sys.color.font_emphasize'))
        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        .borderRadius(8)
        .backgroundColor($r('app.color.discover_selected_card_bg'))
      Blank()
      Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
        Row({ space: 6 }) {
          Text(this.selfCardBirthday.length > 0 ? this.selfCardBirthday :
            $r('app.string.guide_self_card_birthday_placeholder'))
            .fontSize(15)
            .fontColor(this.selfCardBirthday.length > 0 ?
              $r('app.color.floating_card_text') : $r('sys.color.font_secondary'))
          SymbolGlyph($r('sys.symbol.calendar_fill'))
            .fontSize(20)
            .fontColor([$r('sys.color.icon_emphasize')])
        }
      }
      .height(44)
      .padding({ left: 6, right: 8 })
      .accessibilityText($r('app.string.settings_self_card_pick_date'))
      .onClick((): void => {
        this.showSelfCardBirthdayPicker();
      })
    }
    .width('100%')
    .height(52)
    .padding({ left: 12, right: 4 })
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_page_bg'))
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  selfCardEventRow(event: SelfEvent) {
    Row({ space: 4 }) {
      Text(this.selfCardEventTitle(event))
        .fontSize(14)
        .fontColor($r('app.color.floating_card_text'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(event.date)
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
      Button($r('app.string.settings_self_card_edit'))
        .type(ButtonType.Capsule)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontSize(12)
        .height(32)
        .padding({ left: 6, right: 6 })
        .onClick((): void => {
          this.openSelfCardEventEditor(event);
        })
      Button($r('app.string.settings_self_card_delete_event'))
        .type(ButtonType.Capsule)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontColor($r('sys.color.warning'))
        .fontSize(12)
        .height(32)
        .padding({ left: 6, right: 6 })
        .onClick((): void => {
          this.deleteSelfCardEvent(event.id);
        })
    }
    .width('100%')
    .height(40)
    .padding({ left: 12, right: 4 })
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_page_bg'))
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  selfCardSlide(slide: GuideFeatureSlide) {
    Column({ space: 12 }) {
      this.featureHeading(slide)

      this.selfCardBirthdayRow()

      Row({ space: 8 }) {
        Text($r('app.string.guide_self_card_events_optional'))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
        Blank()
        Button($r('app.string.settings_self_card_add_event'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize(13)
          .height(32)
          .onClick((): void => {
            this.openSelfCardEventEditor();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.selfCardEvents.length === 0) {
        Row() {
          Text($r('app.string.guide_self_card_events_hint'))
            .width('100%')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('sys.color.font_secondary'))
        }
        .width('100%')
        .height(SELF_CARD_EVENT_AREA_HEIGHT)
        .alignItems(VerticalAlign.Center)
      } else {
        List({ space: 6 }) {
          ForEach(this.selfCardEvents, (event: SelfEvent) => {
            ListItem() {
              this.selfCardEventRow(event)
            }
          }, (event: SelfEvent): string => `${event.id}:${event.type}:${event.name}:${event.date}`)
        }
        .width('100%')
        .height(SELF_CARD_EVENT_AREA_HEIGHT)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      }

      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.info_circle'))
          .fontSize(15)
          .fontColor([$r('sys.color.font_secondary')])
        Text($r('app.string.guide_self_card_privacy_note'))
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('sys.color.font_secondary'))
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .padding(CARD_PADDING)
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  featureCarousel() {
    Swiper(this.featureSwiperController) {
      ForEach(this.features, (slide: GuideFeatureSlide, index: number) => {
        if (index === this.features.length - 1) {
          this.selfCardSlide(slide)
        } else {
          this.featureSlide(slide)
        }
      }, (_slide: GuideFeatureSlide, index: number): string => index.toString())
    }
    .width('100%')
    .height(this.featureCarouselHeight())
    .indicator(false)
    .loop(false)
    .cachedCount(1)
    .onChange((index: number | string): void => {
      this.featureIndex = typeof index === 'number' ? index : Number(index);
    })
  }

  @Builder
  featureIndicator() {
    Row({ space: 8 }) {
      Row({ space: 6 }) {
        ForEach(this.features, (_slide: GuideFeatureSlide, index: number) => {
          Row()
            .width(index === this.featureIndex ? 18 : 6)
            .height(6)
            .borderRadius(3)
            .backgroundColor(index === this.featureIndex ?
              $r('sys.color.icon_emphasize') : $r('sys.color.icon_secondary'))
        }, (_slide: GuideFeatureSlide, index: number): string => index.toString())
      }
      .alignItems(VerticalAlign.Center)

      Text($r('app.string.guide_features_indicator', this.featureIndex + 1, this.features.length))
        .fontSize(13)
        .fontColor($r('sys.color.font_secondary'))
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  featureNextAction() {
    Button($r('app.string.guide_features_next'))
      .type(ButtonType.Capsule)
      .buttonStyle(ButtonStyleMode.EMPHASIZED)
      .width('100%')
      .height(48)
      .fontSize(16)
      .enabled(!this.starting)
      .onClick((): void => {
        this.nextFeature();
      })
  }

  @Builder
  selfCardEventTypeChip(type: SelfEventType) {
    Text(selfEventTypeTitle(type))
      .fontSize(13)
      .fontWeight(this.selfCardEventTypeDraft === type ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.selfCardEventTypeDraft === type ?
        $r('sys.color.font_emphasize') : $r('sys.color.font_secondary'))
      .textAlign(TextAlign.Center)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .padding({ left: 2, right: 2, top: 8, bottom: 8 })
      .layoutWeight(1)
      .borderRadius(13)
      .backgroundColor(this.selfCardEventTypeDraft === type ?
        $r('app.color.discover_selected_card_bg') : $r('app.color.floating_page_bg'))
      .accessibilitySelected(this.selfCardEventTypeDraft === type)
      .onClick((): void => {
        this.selfCardEventTypeDraft = type;
      })
  }

  @Builder
  selfCardEventTypeRow(types: SelfEventType[]) {
    Row({ space: 6 }) {
      ForEach(types, (type: SelfEventType) => {
        this.selfCardEventTypeChip(type)
      }, (type: SelfEventType): string => type)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  selfCardEventNameField() {
    Column({ space: 2 }) {
      Text($r('app.string.settings_self_card_event_name'))
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')
      TextInput({
        text: this.selfCardEventNameDraft,
        placeholder: $r('app.string.settings_self_card_event_name_placeholder')
      })
        .maxLength(SELF_CARD_EVENT_NAME_MAX_LENGTH)
        .width('100%')
        .height(40)
        .fontSize(15)
        .fontColor($r('app.color.floating_card_text'))
        .placeholderColor($r('sys.color.font_secondary'))
        .backgroundColor(Color.Transparent)
        .borderRadius(0)
        .padding(0)
        .onChange((value: string): void => {
          this.selfCardEventNameDraft = value;
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 4 })
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  selfCardEventDateField() {
    Row({ space: 8 }) {
      Text($r('app.string.settings_self_card_event_date'))
        .fontSize(15)
        .fontColor($r('app.color.floating_card_text'))
      Blank()
      Text(this.selfCardEventDateDraft.length > 0 ? this.selfCardEventDateDraft :
        $r('app.string.settings_self_card_pick_date'))
        .fontSize(15)
        .fontColor(this.selfCardEventDateDraft.length > 0 ?
          $r('app.color.floating_card_text') : $r('sys.color.font_secondary'))
      SymbolGlyph($r('sys.symbol.calendar_fill'))
        .fontSize(20)
        .fontColor([$r('sys.color.icon_emphasize')])
    }
    .width('100%')
    .height(48)
    .padding({ left: 12, right: 12 })
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(VerticalAlign.Center)
    .accessibilityText($r('app.string.settings_self_card_pick_date'))
    .onClick((): void => {
      this.showSelfCardEventDatePicker();
    })
  }

  @Builder
  selfCardEventSheet() {
    Column({ space: 12 }) {
      Row() {
        Text(this.selfCardEventEditId.length > 0 ? $r('app.string.settings_self_card_edit_event') :
          $r('app.string.settings_self_card_new_event'))
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
        Blank()
        Button($r('app.string.settings_self_card_close_event'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize(13)
          .height(36)
          .onClick((): void => {
            this.closeSelfCardEventEditor();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Column({ space: 8 }) {
        Text($r('app.string.settings_self_card_event_type'))
          .width('100%')
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
        this.selfCardEventTypeRow(SELF_EVENT_TYPES.slice(0, 3))
        this.selfCardEventTypeRow(SELF_EVENT_TYPES.slice(3))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      if (this.selfCardEventTypeDraft === 'custom') {
        this.selfCardEventNameField()
      }

      this.selfCardEventDateField()

      Row({ space: 10 }) {
        Button($r('app.string.time_cancel'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .layoutWeight(1)
          .height(44)
          .onClick((): void => {
            this.closeSelfCardEventEditor();
          })
        Button($r('app.string.guide_self_card_event_save'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .layoutWeight(1)
          .height(44)
          .onClick((): void => {
            this.saveSelfCardEventFromSheet();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  featureIntroBody() {
    List({ space: 12, scroller: this.pageScroller }) {
      ListItem() {
        this.featureHeader()
      }
      ListItem() {
        this.featureCarousel()
      }
      ListItem() {
        this.featureIndicator()
      }
      ListItem() {
        this.featureNextAction()
      }
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING })
    .contentStartOffset(TITLE_LIST_START_OFFSET)
    .contentEndOffset(GUIDE_BOTTOM_INSET)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  guideContent() {
    if (this.showFeatureIntro) {
      this.featureIntroBody()
    } else {
      this.pageBody()
    }
  }

  @Builder
  pageBody() {
    List({ space: 12, scroller: this.pageScroller }) {
      ListItem() {
        this.heroSection()
      }
      ListItem() {
        this.authorCard()
      }
      ListItem() {
        this.startAction()
      }
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING })
    .contentStartOffset(TITLE_LIST_START_OFFSET)
    .contentEndOffset(GUIDE_BOTTOM_INSET)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  build() {
    Column() {
      BlurredTitlePage({
        scrollers: [this.pageScroller],
        statusBarContentColor: this.isDarkMode ? '#FFFFFFFF' : '#FF000000',
        titleContent: (): void => this.titleRow(),
        pageContent: (): void => this.guideContent()
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.floating_page_bg'))
    .bindSheet($$this.selfCardEventSheetVisible, this.selfCardEventSheet(), {
      height: SheetSize.FIT_CONTENT,
      keyboardAvoidMode: SheetKeyboardAvoidMode.RESIZE_ONLY,
      dragBar: true,
      showClose: false,
      systemMaterial: this.selfCardEventSheetMaterial(),
      onDisappear: (): void => {
        this.resetSelfCardEventDraft();
      }
    })
  }
}
