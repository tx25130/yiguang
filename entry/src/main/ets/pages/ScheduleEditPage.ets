import { common } from '@kit.AbilityKit';
import { SettingsPageLayout } from '../components/SettingsPageLayout';
import { requestScheduleCalendarPermissions } from '../common/SystemCalendar';
import {
  createScheduleEvent,
  defaultEndClock,
  DEFAULT_SCHEDULE_REMINDER_KEY,
  DEFAULT_SCHEDULE_REPEAT_KEY,
  KEY_SCHEDULE_CREATED_DAY,
  ScheduleClockTime,
  ScheduleEditRouteParams,
  ScheduleReminderKey,
  ScheduleRepeatKey
} from '../common/ScheduleStore';
import { refreshHomeCardForms } from '../common/HomeCard';
import { currentPopupMaterial } from '../common/SheetMaterial';

interface ScheduleReminderOption {
  key: ScheduleReminderKey;
  label: Resource;
}

interface ScheduleRepeatOption {
  key: ScheduleRepeatKey;
  label: Resource;
}

@Entry
@Component
struct ScheduleEditPage {
  @State private title: string = '';
  @State private day: number = Date.now();
  @State private allDay: boolean = false;
  @State private startHour: number = 9;
  @State private startMinute: number = 0;
  @State private endHour: number = 10;
  @State private endMinute: number = 0;
  @State private reminderKey: ScheduleReminderKey = DEFAULT_SCHEDULE_REMINDER_KEY;
  @State private repeatKey: ScheduleRepeatKey = DEFAULT_SCHEDULE_REPEAT_KEY;
  @State private saving: boolean = false;

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as ScheduleEditRouteParams | undefined;
    const selectedDay: number | undefined = params?.day;
    if (typeof selectedDay === 'number' && Number.isFinite(selectedDay)) {
      const d: Date = new Date(selectedDay);
      this.day = new Date(d.getFullYear(), d.getMonth(), d.getDate(), 12).getTime();
    }
  }

  private toast(message: Resource): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (error) {
      // Toast 不可用时忽略。
    }
  }

  private dateLabel(): ResourceStr {
    const d: Date = new Date(this.day);
    return $r('app.string.card_date_year_month_day', d.getFullYear(), d.getMonth() + 1, d.getDate());
  }

  private pad2(value: number): string {
    return value.toString().padStart(2, '0');
  }

  private startTimeLabel(): string {
    return this.pad2(this.startHour) + ':' + this.pad2(this.startMinute);
  }

  private endTimeLabel(): string {
    return this.pad2(this.endHour) + ':' + this.pad2(this.endMinute);
  }

  private openDatePicker(): void {
    this.getUIContext().showDatePickerDialog({
      selected: new Date(this.day),
      start: new Date(2020, 0, 1),
      end: new Date(2100, 11, 31),
      systemMaterial: currentPopupMaterial(),
      onDateAccept: (value: Date): void => {
        this.day = new Date(value.getFullYear(), value.getMonth(), value.getDate(), 12).getTime();
      }
    });
  }

  private reminderOptions(): ScheduleReminderOption[] {
    return [
      { key: 'none', label: $r('app.string.schedule_reminder_none') },
      { key: 'at_start', label: $r('app.string.schedule_reminder_at_start') },
      { key: '5m', label: $r('app.string.schedule_reminder_5m') },
      { key: '10m', label: $r('app.string.schedule_reminder_10m') },
      { key: '15m', label: $r('app.string.schedule_reminder_15m') },
      { key: '30m', label: $r('app.string.schedule_reminder_30m') },
      { key: '1h', label: $r('app.string.schedule_reminder_1h') },
      { key: '2h', label: $r('app.string.schedule_reminder_2h') },
      { key: '1d', label: $r('app.string.schedule_reminder_1d') },
      { key: '2d', label: $r('app.string.schedule_reminder_2d') },
      { key: '1w', label: $r('app.string.schedule_reminder_1w') }
    ];
  }

  private repeatOptions(): ScheduleRepeatOption[] {
    return [
      { key: 'none', label: $r('app.string.schedule_repeat_none') },
      { key: 'daily', label: $r('app.string.schedule_repeat_daily') },
      { key: 'weekly', label: $r('app.string.schedule_repeat_weekly') },
      { key: 'monthly', label: $r('app.string.schedule_repeat_monthly') },
      { key: 'yearly', label: $r('app.string.schedule_repeat_yearly') }
    ];
  }

  private resourceText(label: Resource): string {
    try {
      const context = this.getUIContext().getHostContext();
      return context ? context.resourceManager.getStringSync(label.id) : '';
    } catch (error) {
      return '';
    }
  }

  private reminderLabel(): Resource {
    const option: ScheduleReminderOption | undefined = this.reminderOptions().find(
      (item: ScheduleReminderOption): boolean => item.key === this.reminderKey);
    return option ? option.label : $r('app.string.schedule_reminder_none');
  }

  private repeatLabel(): Resource {
    const option: ScheduleRepeatOption | undefined = this.repeatOptions().find(
      (item: ScheduleRepeatOption): boolean => item.key === this.repeatKey);
    return option ? option.label : $r('app.string.schedule_repeat_none');
  }

  private openReminderPicker(): void {
    const options: ScheduleReminderOption[] = this.reminderOptions();
    const selected: number = options.findIndex(
      (item: ScheduleReminderOption): boolean => item.key === this.reminderKey);
    this.getUIContext().showTextPickerDialog({
      range: options.map((item: ScheduleReminderOption): string => this.resourceText(item.label)),
      selected: selected >= 0 ? selected : 0,
      canLoop: false,
      systemMaterial: currentPopupMaterial(),
      onAccept: (value: TextPickerResult): void => {
        const index: number = typeof value.index === 'number' ? value.index : -1;
        if (index >= 0 && index < options.length) {
          this.reminderKey = options[index].key;
        }
      }
    });
  }

  private openRepeatPicker(): void {
    const options: ScheduleRepeatOption[] = this.repeatOptions();
    const selected: number = options.findIndex(
      (item: ScheduleRepeatOption): boolean => item.key === this.repeatKey);
    this.getUIContext().showTextPickerDialog({
      range: options.map((item: ScheduleRepeatOption): string => this.resourceText(item.label)),
      selected: selected >= 0 ? selected : 0,
      canLoop: false,
      systemMaterial: currentPopupMaterial(),
      onAccept: (value: TextPickerResult): void => {
        const index: number = typeof value.index === 'number' ? value.index : -1;
        if (index >= 0 && index < options.length) {
          this.repeatKey = options[index].key;
        }
      }
    });
  }

  private openTimePicker(isStart: boolean): void {
    const d: Date = new Date(this.day);
    const hour: number = isStart ? this.startHour : this.endHour;
    const minute: number = isStart ? this.startMinute : this.endMinute;
    this.getUIContext().showTimePickerDialog({
      useMilitaryTime: true,
      selected: new Date(d.getFullYear(), d.getMonth(), d.getDate(), hour, minute),
      systemMaterial: currentPopupMaterial(),
      onAccept: (value: TimePickerResult): void => {
        if (isStart) {
          this.startHour = value.hour;
          this.startMinute = value.minute;
          // 选择开始时间后结束时间默认 +1 小时，仍可再手动修改结束时间。
          const end: ScheduleClockTime = defaultEndClock(value.hour, value.minute);
          this.endHour = end.hour;
          this.endMinute = end.minute;
        } else {
          this.endHour = value.hour;
          this.endMinute = value.minute;
        }
      }
    });
  }

  private async saveSchedule(): Promise<void> {
    if (this.saving) {
      return;
    }
    const title: string = this.title.trim();
    if (title.length === 0) {
      this.toast($r('app.string.schedule_title_required'));
      return;
    }
    const d: Date = new Date(this.day);
    const year: number = d.getFullYear();
    const month: number = d.getMonth();
    const date: number = d.getDate();
    let startTime: number;
    let endTime: number;
    if (this.allDay) {
      startTime = new Date(year, month, date).getTime();
      endTime = new Date(year, month, date + 1).getTime();
    } else {
      startTime = new Date(year, month, date, this.startHour, this.startMinute).getTime();
      endTime = new Date(year, month, date, this.endHour, this.endMinute).getTime();
      if (endTime <= startTime) {
        this.toast($r('app.string.schedule_time_invalid'));
        return;
      }
    }
    const context: common.UIAbilityContext | undefined =
      this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (!context) {
      this.toast($r('app.string.schedule_create_failed'));
      return;
    }
    this.saving = true;
    try {
      const granted: boolean = await requestScheduleCalendarPermissions(context);
      if (!granted) {
        this.toast($r('app.string.schedule_permission_denied'));
        return;
      }
      await createScheduleEvent(context, {
        title: title,
        startTime: startTime,
        endTime: endTime,
        isAllDay: this.allDay,
        reminderKey: this.reminderKey,
        repeatKey: this.repeatKey
      });
      await refreshHomeCardForms(context);
      AppStorage.setOrCreate<number>(KEY_SCHEDULE_CREATED_DAY,
        new Date(year, month, date, 12).getTime());
      this.toast($r('app.string.schedule_create_success'));
      this.getUIContext().getRouter().back();
    } catch (error) {
      this.toast($r('app.string.schedule_create_failed'));
    } finally {
      this.saving = false;
    }
  }

  @Builder
  introCard() {
    ListItem() {
      Text($r('app.string.schedule_page_intro'))
        .width('100%')
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('sys.color.font_secondary'))
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .borderRadius($r('sys.float.corner_radius_level8'))
        .backgroundColor($r('app.color.floating_card_bg'))
    }
    .width('100%')
  }

  @Builder
  titleCard() {
    ListItem() {
      Column({ space: 6 }) {
        Text($r('app.string.schedule_title_label'))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
        TextInput({ text: this.title, placeholder: $r('app.string.schedule_title_placeholder') })
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))
          .placeholderColor($r('sys.color.font_secondary'))
          .backgroundColor(Color.Transparent)
          .padding(0)
          .borderRadius(0)
          .width('100%')
          .enabled(!this.saving)
          .onChange((value: string): void => {
            this.title = value;
          })
      }
      .width('100%')
      .padding(16)
      .borderRadius($r('sys.float.corner_radius_level8'))
      .backgroundColor($r('app.color.floating_card_bg'))
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
  }

  @Builder
  allDayRow() {
    ListItem() {
      Row({ space: 12 }) {
        Column({ space: 4 }) {
          Text($r('app.string.schedule_all_day_label'))
            .fontSize(16)
            .fontColor($r('app.color.floating_card_text'))
          Text($r('app.string.schedule_all_day_desc'))
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.allDay })
          .selectedColor($r('sys.color.icon_emphasize'))
          .enabled(!this.saving)
          .onChange((isOn: boolean): void => {
            this.allDay = isOn;
          })
      }
      .width('100%')
      .padding(16)
      .borderRadius($r('sys.float.corner_radius_level8'))
      .backgroundColor($r('app.color.floating_card_bg'))
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
  }

  @Builder
  dateRow() {
    ListItem() {
      Row({ space: 12 }) {
        Text($r('app.string.schedule_date_label'))
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))
        Blank()
        Text(this.dateLabel())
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
      .onClick((): void => {
        if (!this.saving) {
          this.openDatePicker();
        }
      })
    }
    .width('100%')
  }

  @Builder
  startTimeRow() {
    ListItem() {
      Row({ space: 12 }) {
        Text($r('app.string.schedule_start_label'))
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))
        Blank()
        Text(this.startTimeLabel())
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
      .onClick((): void => {
        if (!this.saving) {
          this.openTimePicker(true);
        }
      })
    }
    .width('100%')
  }

  @Builder
  endTimeRow() {
    ListItem() {
      Row({ space: 12 }) {
        Text($r('app.string.schedule_end_label'))
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))
        Blank()
        Text(this.endTimeLabel())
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
      .onClick((): void => {
        if (!this.saving) {
          this.openTimePicker(false);
        }
      })
    }
    .width('100%')
  }

  @Builder
  reminderRow() {
    ListItem() {
      Row({ space: 12 }) {
        Text($r('app.string.schedule_reminder_label'))
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))
        Blank()
        Text(this.reminderLabel())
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
      .onClick((): void => {
        if (!this.saving) {
          this.openReminderPicker();
        }
      })
    }
    .width('100%')
  }

  @Builder
  repeatRow() {
    ListItem() {
      Row({ space: 12 }) {
        Text($r('app.string.schedule_repeat_label'))
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))
        Blank()
        Text(this.repeatLabel())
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
      .onClick((): void => {
        if (!this.saving) {
          this.openRepeatPicker();
        }
      })
    }
    .width('100%')
  }

  @Builder
  savingRow() {
    ListItem() {
      Row({ space: 10 }) {
        LoadingProgress()
          .width(22)
          .height(22)
          .color($r('sys.color.icon_emphasize'))
        Text($r('app.string.schedule_saving'))
          .fontSize(14)
          .fontColor($r('app.color.floating_card_text'))
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 14 })
      .borderRadius($r('sys.float.corner_radius_level8'))
      .backgroundColor($r('app.color.floating_card_bg'))
    }
    .width('100%')
  }

  @Builder
  saveAction() {
    ListItem() {
      Button($r('app.string.schedule_save'))
        .type(ButtonType.Capsule)
        .buttonStyle(ButtonStyleMode.EMPHASIZED)
        .width('100%')
        .height(48)
        .fontSize(16)
        .enabled(!this.saving)
        .onClick((): void => {
          this.saveSchedule().catch((): void => {});
        })
    }
    .width('100%')
    .padding({ top: 4 })
  }

  @Builder
  listContent() {
    this.introCard()
    this.titleCard()
    this.allDayRow()
    this.dateRow()
    if (!this.allDay) {
      this.startTimeRow()
      this.endTimeRow()
    }
    this.reminderRow()
    this.repeatRow()
    if (this.saving) {
      this.savingRow()
    }
    this.saveAction()
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: $r('app.string.schedule_page_title'),
        listContent: (): void => this.listContent()
      })
    }
    .width('100%')
    .height('100%')
  }
}
