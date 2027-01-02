import { common } from '@kit.AbilityKit';
import { HdsListItemCard, SuffixCustomBuilder } from '@kit.UIDesignKit';
import { SettingsPageLayout } from '../components/SettingsPageLayout';
import { currentPopupMaterial } from '../common/SheetMaterial';
import { syncWritingRecommendationReminders } from '../common/WritingRecommendationReminder';
import {
  SelfCard, SelfEvent, SelfEventType, DEFAULT_SELF_CARD_NICKNAME, SELF_EVENT_TYPES,
  copySelfCard, createDefaultSelfCard, formatIsoDate, isValidSolarDateString, loadSelfCard, parseSolarDate, saveSelfCard,
  selfCardSolarBirthday, selfEventTypeTitle
} from '../common/SelfCard';

type SelfCardDateField = 'birthday' | 'event';

const SELF_CARD_TEXT_SAVE_DELAY_MS: number = 300;

@Entry
@Component
struct SelfCardSettingsPage {
  @State private selfCardNickDraft: string = '';
  @State private selfCardBirthdayDraft: string = '';
  @State private selfCardEvents: SelfEvent[] = [];
  @State private selfCardEventFormVisible: boolean = false;
  @State private selfCardEventIdDraft: string = '';
  @State private selfCardEventTypeDraft: SelfEventType = 'school_start';
  @State private selfCardEventNameDraft: string = '';
  @State private selfCardEventDateDraft: string = '';
  private selfCardEventSeq: number = 0;
  private savedCard: SelfCard = createDefaultSelfCard();
  private textSaveTimer: number = -1;

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context) {
      this.savedCard = loadSelfCard(context);
      this.selfCardNickDraft = this.savedCard.nickName;
      this.selfCardBirthdayDraft = selfCardSolarBirthday(this.savedCard);
      this.selfCardEvents = this.savedCard.events;
    }
  }

  onPageHide(): void {
    this.flushTextSave();
  }

  aboutToDisappear(): void {
    this.flushTextSave();
  }

  private scheduleTextSave(): void {
    if (this.textSaveTimer !== -1) {
      clearTimeout(this.textSaveTimer);
    }
    this.textSaveTimer = setTimeout((): void => { this.flushTextSave(); }, SELF_CARD_TEXT_SAVE_DELAY_MS);
  }

  private flushTextSave(): void {
    if (this.textSaveTimer === -1) {
      return;
    }
    clearTimeout(this.textSaveTimer);
    this.textSaveTimer = -1;
    const nickName: string = this.selfCardNickDraft.trim() || DEFAULT_SELF_CARD_NICKNAME;
    if (nickName !== this.savedCard.nickName) {
      const card: SelfCard = copySelfCard(this.savedCard);
      card.nickName = nickName;
      this.persistCard(card, false);
    }
    this.autoSaveEvent();
  }

  private persistCard(card: SelfCard, refreshReminders: boolean = true): boolean {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    const saved: SelfCard | undefined = context ? saveSelfCard(context, card) : undefined;
    if (saved === undefined) {
      this.getUIContext().getPromptAction().showToast({
        message: $r('app.string.settings_self_card_save_failed')
      });
      return false;
    }
    this.savedCard = saved;
    this.selfCardEvents = saved.events;
    if (refreshReminders && context) {
      syncWritingRecommendationReminders(context, true);
    }
    return true;
  }

  private updateBirthday(birthday: string): void {
    if (birthday.length > 0 && !isValidSolarDateString(birthday)) {
      return;
    }
    if (this.savedCard.birthday === birthday && this.savedCard.birthdayCalendar === 'solar') {
      return;
    }
    const card: SelfCard = copySelfCard(this.savedCard);
    card.birthday = birthday;
    card.birthdayCalendar = 'solar';
    card.birthdayLeapMonth = false;
    if (this.persistCard(card)) {
      this.selfCardBirthdayDraft = birthday;
    }
  }

  private selfCardEventTitle(event: SelfEvent): ResourceStr {
    return event.type === 'custom' ? event.name : selfEventTypeTitle(event.type);
  }

  private resetSelfCardEventForm(): void {
    this.selfCardEventFormVisible = false;
    this.selfCardEventIdDraft = '';
    this.selfCardEventTypeDraft = 'school_start';
    this.selfCardEventNameDraft = '';
    this.selfCardEventDateDraft = '';
  }

  private closeSelfCardEventForm(): void {
    this.flushTextSave();
    this.resetSelfCardEventForm();
  }

  private openNewSelfCardEvent(): void {
    this.closeSelfCardEventForm();
    this.selfCardEventFormVisible = true;
  }

  private editSelfCardEvent(event: SelfEvent): void {
    this.closeSelfCardEventForm();
    this.selfCardEventIdDraft = event.id;
    this.selfCardEventTypeDraft = event.type;
    this.selfCardEventNameDraft = event.name;
    this.selfCardEventDateDraft = event.date;
    this.selfCardEventFormVisible = true;
  }

  private deleteSelfCardEvent(eventId: string): void {
    const card: SelfCard = copySelfCard(this.savedCard);
    card.events = card.events.filter((event: SelfEvent): boolean => event.id !== eventId);
    this.persistCard(card);
  }

  private newSelfCardEventId(): string {
    this.selfCardEventSeq++;
    return 'self_event_' + Date.now().toString() + '_' + this.selfCardEventSeq.toString();
  }

  private autoSaveEvent(): void {
    if (!this.selfCardEventFormVisible || !isValidSolarDateString(this.selfCardEventDateDraft)) {
      return;
    }
    const type: SelfEventType = this.selfCardEventTypeDraft;
    const name: string = type === 'custom' ? this.selfCardEventNameDraft.trim() : '';
    if (type === 'custom' && name.length === 0) {
      return;
    }
    const date: string = this.selfCardEventDateDraft;
    const current: SelfEvent | undefined = this.savedCard.events.find((event: SelfEvent): boolean =>
      event.id === this.selfCardEventIdDraft);
    if (current !== undefined && current.type === type && current.name === name && current.date === date) {
      return;
    }
    const id: string = current?.id ?? this.newSelfCardEventId();
    const event: SelfEvent = { id, type, name, date, recordedOn: current?.recordedOn };
    if (current === undefined) {
      const now: Date = new Date();
      const today: string = formatIsoDate(now.getFullYear(), now.getMonth() + 1, now.getDate());
      if (date < today) {
        event.recordedOn = today;
      }
    }
    const card: SelfCard = copySelfCard(this.savedCard);
    card.events = current === undefined ? card.events.concat(event) :
      card.events.map((item: SelfEvent): SelfEvent => item.id === id ? event : item);
    if (this.persistCard(card) && current === undefined) {
      this.resetSelfCardEventForm();
    }
  }

  private dateDraft(field: SelfCardDateField): string {
    return field === 'birthday' ? this.selfCardBirthdayDraft : this.selfCardEventDateDraft;
  }

  private showDateCalendar(field: SelfCardDateField): void {
    const existing = parseSolarDate(this.dateDraft(field));
    const selected: Date = existing !== null ? new Date(existing.year, existing.month - 1, existing.day) :
      (field === 'birthday' ? new Date(1990, 0, 1) : new Date());
    CalendarPickerDialog.show({
      selected,
      start: new Date(1900, 0, 1),
      end: new Date(2100, 11, 31),
      systemMaterial: currentPopupMaterial(),
      onAccept: (value: Date): void => {
        const date: Date = new Date(value);
        const chosen: string = formatIsoDate(date.getFullYear(), date.getMonth() + 1, date.getDate());
        if (field === 'birthday') {
          this.updateBirthday(chosen);
        } else {
          this.selfCardEventDateDraft = chosen;
          if (this.selfCardEventIdDraft.length === 0 && this.selfCardEventTypeDraft === 'custom' &&
            this.selfCardEventNameDraft.trim().length === 0) {
            this.getUIContext().getPromptAction().showToast({
              message: $r('app.string.settings_self_card_event_name_placeholder')
            });
          }
          this.autoSaveEvent();
        }
      }
    });
  }

  @Builder
  dateFieldCard(title: Resource, field: SelfCardDateField) {
    HdsListItemCard({
      textItem: { primaryText: { text: title } },
      suffixItem: new SuffixCustomBuilder(() => {
        this.dateFieldActions(field);
      }),
      cardHeight: 68,
      cardBorderRadius: $r('sys.float.corner_radius_level8'),
      cardBackgroundColor: $r('app.color.floating_card_bg'),
      cardPrefixMargin: 0,
      cardSuffixMargin: 0
    })
    .width('100%')
  }

  @Builder
  dateFieldActions(field: SelfCardDateField) {
    Row({ space: 4 }) {
      if (field === 'birthday' && this.selfCardBirthdayDraft.length > 0) {
        Button($r('app.string.settings_self_card_clear_date'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize(13)
          .height(44)
          .padding({ left: 8, right: 8 })
          .onClick((): void => { this.updateBirthday(''); })
      }

      Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
        Row({ space: 8 }) {
          if (this.dateDraft(field).length > 0) {
            Text(this.dateDraft(field))
              .fontSize(16)
              .fontColor($r('app.color.floating_card_text'))
          }
          SymbolGlyph($r('sys.symbol.calendar_fill'))
            .fontSize(20)
            .fontColor([$r('sys.color.icon_emphasize')])
        }
      }
      .height(44)
      .constraintSize({ minWidth: 44 })
      .padding({ left: 8, right: 8 })
      .accessibilityText($r('app.string.settings_self_card_pick_date'))
      .onClick((): void => { this.showDateCalendar(field); })
    }
    .alignItems(VerticalAlign.Center)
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
        this.autoSaveEvent();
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
  selfCardNicknameFieldCard() {
    HdsListItemCard({
      textItem: {
        primaryText: { text: $r('app.string.settings_self_card_nickname') }
      },
      suffixItem: new SuffixCustomBuilder(() => {
        this.selfCardNicknameInput();
      }),
      cardHeight: 68,
      cardBorderRadius: $r('sys.float.corner_radius_level8'),
      cardBackgroundColor: $r('app.color.floating_card_bg'),
      cardPrefixMargin: 0,
      cardSuffixMargin: 0
    })
      .width('100%')
  }

  @Builder
  selfCardNicknameInput() {
    TextInput({
      text: this.selfCardNickDraft,
      placeholder: $r('app.string.settings_self_card_nickname_placeholder')
    })
      .maxLength(20)
      .width(168)
      .height(44)
      .fontSize(16)
      .textAlign(TextAlign.End)
      .fontColor($r('app.color.floating_card_text'))
      .placeholderColor($r('sys.color.font_secondary'))
      .backgroundColor(Color.Transparent)
      .borderRadius(0)
      .padding({ left: 0, right: 8 })
      .onChange((value: string): void => {
        this.selfCardNickDraft = value;
        this.scheduleTextSave();
      })
  }

  @Builder
  selfCardEventTypeFieldCard() {
    HdsListItemCard({
      textItem: {
        customBuilder: (): void => {
          this.selfCardEventTypeSelector();
        }
      },
      cardHeight: 140,
      cardBorderRadius: $r('sys.float.corner_radius_level8'),
      cardBackgroundColor: $r('app.color.floating_card_bg'),
      cardPrefixMargin: 0,
      cardSuffixMargin: 0
    })
      .width('100%')
  }

  @Builder
  selfCardEventTypeSelector() {
    Column({ space: 8 }) {
      Text($r('app.string.settings_self_card_event_type'))
        .width('100%')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.floating_card_text'))
      this.selfCardEventTypeRow(SELF_EVENT_TYPES.slice(0, 3))
      this.selfCardEventTypeRow(SELF_EVENT_TYPES.slice(3))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  selfCardEventNameFieldCard() {
    HdsListItemCard({
      textItem: {
        primaryText: { text: $r('app.string.settings_self_card_event_name') }
      },
      suffixItem: new SuffixCustomBuilder(() => {
        this.selfCardEventNameInput();
      }),
      cardHeight: 68,
      cardBorderRadius: $r('sys.float.corner_radius_level8'),
      cardBackgroundColor: $r('app.color.floating_card_bg'),
      cardPrefixMargin: 0,
      cardSuffixMargin: 0
    })
      .width('100%')
  }

  @Builder
  selfCardEventNameInput() {
    TextInput({
      text: this.selfCardEventNameDraft,
      placeholder: $r('app.string.settings_self_card_event_name_placeholder')
    })
      .maxLength(20)
      .width(168)
      .height(44)
      .fontSize(16)
      .textAlign(TextAlign.End)
      .fontColor($r('app.color.floating_card_text'))
      .placeholderColor($r('sys.color.font_secondary'))
      .backgroundColor(Color.Transparent)
      .borderRadius(0)
      .padding({ left: 0, right: 8 })
      .onChange((value: string): void => {
        this.selfCardEventNameDraft = value;
        this.scheduleTextSave();
      })
  }

  @Builder
  selfCardEventRowActions(event: SelfEvent) {
    Row({ space: 0 }) {
      Button($r('app.string.settings_self_card_edit'))
        .type(ButtonType.Capsule)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontSize(12)
        .height(32)
        .padding({ left: 6, right: 6 })
        .onClick((): void => { this.editSelfCardEvent(event); })
      Button($r('app.string.settings_self_card_delete_event'))
        .type(ButtonType.Capsule)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontColor($r('sys.color.warning'))
        .fontSize(12)
        .height(32)
        .padding({ left: 6, right: 6 })
        .onClick((): void => { this.deleteSelfCardEvent(event.id); })
    }
    .padding({ right: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  selfCardEventRow(event: SelfEvent) {
    HdsListItemCard({
      textItem: {
        primaryText: { text: this.selfCardEventTitle(event) },
        secondaryText: { text: event.date }
      },
      suffixItem: new SuffixCustomBuilder(() => {
        this.selfCardEventRowActions(event);
      }),
      cardHeight: 68,
      cardBorderRadius: $r('sys.float.corner_radius_level8'),
      cardBackgroundColor: $r('app.color.floating_card_bg'),
      cardPrefixMargin: 0,
      cardSuffixMargin: 0
    })
      .width('100%')
  }

  @Builder
  selfCardEventsEmptyFieldCard() {
    HdsListItemCard({
      textItem: {
        primaryText: { text: $r('app.string.settings_self_card_events_empty') }
      },
      cardHeight: 56,
      cardBorderRadius: $r('sys.float.corner_radius_level8'),
      cardBackgroundColor: $r('app.color.floating_card_bg'),
      cardPrefixMargin: 0,
      cardSuffixMargin: 0
    })
      .width('100%')
  }

  @Builder
  selfCardEventEditor() {
    Column({ space: 12 }) {
      Row() {
        Text(this.selfCardEventIdDraft.length > 0 ? $r('app.string.settings_self_card_edit_event') :
          $r('app.string.settings_self_card_new_event'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
        Blank()
        Button($r('app.string.settings_self_card_close_event'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize(13)
          .height(36)
          .onClick((): void => { this.closeSelfCardEventForm(); })
      }
      .width('100%')

      this.selfCardEventTypeFieldCard()

      if (this.selfCardEventTypeDraft === 'custom') {
        this.selfCardEventNameFieldCard()
      }

      this.dateFieldCard($r('app.string.settings_self_card_event_date'), 'event')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  eventsHeader() {
    Row({ space: 8 }) {
      Text($r('app.string.settings_self_card_events'))
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
      Blank()
      Button($r('app.string.settings_self_card_add_event'))
        .type(ButtonType.Capsule)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontSize(13)
        .height(36)
        .onClick((): void => { this.openNewSelfCardEvent(); })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  editorList() {
    ListItem() {
      this.selfCardNicknameFieldCard()
    }
    ListItem() {
      this.dateFieldCard($r('app.string.settings_self_card_birthday'), 'birthday')
    }
    ListItem() {
      this.eventsHeader()
    }
    if (this.selfCardEvents.length === 0 && !this.selfCardEventFormVisible) {
      ListItem() {
        this.selfCardEventsEmptyFieldCard()
      }
    }
    ForEach(this.selfCardEvents, (event: SelfEvent) => {
      if (!this.selfCardEventFormVisible || this.selfCardEventIdDraft !== event.id) {
        ListItem() {
          this.selfCardEventRow(event)
        }
      }
    }, (event: SelfEvent): string => `${event.id}:${event.type}:${event.name}:${event.date}`)
    if (this.selfCardEventFormVisible) {
      ListItem() {
        this.selfCardEventEditor()
      }
    }
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: $r('app.string.settings_self_card_title'),
        listContent: (): void => this.editorList()
      })
    }
    .width('100%')
    .height('100%')
  }
}
