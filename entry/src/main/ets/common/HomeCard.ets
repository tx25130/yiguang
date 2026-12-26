import { common } from '@kit.AbilityKit';
import { formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { preferences } from '@kit.ArkData';
import { TimeLetter, parseLetters } from './TimeLetter';
import { YiguangSchedule, loadCachedSchedules } from './ScheduleStore';

const PREF_NAME: string = 'my_app_settings';
const KEY_TIME_LETTERS: string = 'time_letters';
const KEY_CARD_FORM_IDS: string = 'yiguangHomeCardFormIds';
const KEY_CARD_WIDTH_PREFIX: string = 'yiguangHomeCardWidth_';
const MAX_CARD_FORM_IDS: number = 60;

const COMPACT_CARD_PADDING_H: number = 16;
const COMPACT_ROW_SPACE: number = 4;
const COMPACT_DIVIDER_WIDTH: number = 1;
const COMPACT_LETTERS_COLUMN_WIDTH: number = 22;
export const COMPACT_TITLE_FONT_SIZE: number = 12;
export const COMPACT_DEFAULT_CARD_WIDTH_VP: number = 150;

export interface HomeCardSchedulePick {
  today: YiguangSchedule[];
  next?: YiguangSchedule;
  /** next 距今天的自然日天数（1..7），仅非当日最近日程存在。 */
  nextDays?: number;
}

const CARD_NEXT_DAY_LIMIT: number = 7;

function dayBounds(now: number): number[] {
  const d: Date = new Date(now);
  const start: number = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
  const end: number = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1).getTime();
  return [start, end];
}

/** 两个时间点之间的本地自然日差（to 的日期 - from 的日期）。 */
function calendarDayDiff(from: number, to: number): number {
  const a: Date = new Date(from);
  const b: Date = new Date(to);
  const fromDay: number = Date.UTC(a.getFullYear(), a.getMonth(), a.getDate());
  const toDay: number = Date.UTC(b.getFullYear(), b.getMonth(), b.getDate());
  return Math.round((toDay - fromDay) / (24 * 60 * 60 * 1000));
}

export function selectHomeCardSchedules(schedules: YiguangSchedule[], now: number): HomeCardSchedulePick {
  const bounds: number[] = dayBounds(now);
  const sorted: YiguangSchedule[] = schedules.slice();
  sorted.sort((a: YiguangSchedule, b: YiguangSchedule): number => {
    if (a.startTime !== b.startTime) {
      return a.startTime - b.startTime;
    }
    if (a.endTime !== b.endTime) {
      return a.endTime - b.endTime;
    }
    return a.id - b.id;
  });
  // 当日仅保留尚未结束的日程（未开始或进行中），已结束日程不再展示。
  const today: YiguangSchedule[] = sorted.filter((event: YiguangSchedule): boolean =>
    event.startTime < bounds[1] && event.endTime > bounds[0] && event.endTime > now);
  if (today.length > 0) {
    return { today: today };
  }
  // 无当日有效日程时，取未来 7 个自然日内最近的日程。
  let next: YiguangSchedule | undefined = undefined;
  let nextDays: number = 0;
  for (const event of sorted) {
    if (event.startTime < bounds[1] || event.endTime <= now) {
      continue;
    }
    const days: number = calendarDayDiff(now, event.startTime);
    if (days >= 1 && days <= CARD_NEXT_DAY_LIMIT) {
      next = event;
      nextDays = days;
      break;
    }
  }
  return { today: [], next: next, nextDays: next === undefined ? undefined : nextDays };
}

/** 今日信件：抵达时间落在今天的已抵达信件；到点但尚未被应用刷新为 arrived 的等待中信件也视为已抵达。 */
export function todayArrivedLetters(letters: TimeLetter[], now: number): TimeLetter[] {
  const bounds: number[] = dayBounds(now);
  return letters
    .filter((letter: TimeLetter): boolean => {
      if (letter.arriveAt < bounds[0] || letter.arriveAt >= bounds[1]) {
        return false;
      }
      return letter.status === 'arrived' || (letter.status === 'waiting' && letter.arriveAt <= now);
    })
    .slice()
    .sort((a: TimeLetter, b: TimeLetter): number => {
      if (a.arriveAt !== b.arriveAt) {
        return a.arriveAt - b.arriveAt;
      }
      return a.createdAt - b.createdAt;
    });
}

function res0(context: common.Context, id: Resource): string {
  try {
    return context.resourceManager.getStringSync(id.id);
  } catch {
    return '';
  }
}

function res1(context: common.Context, id: Resource, arg: string | number): string {
  try {
    return context.resourceManager.getStringSync(id.id, arg);
  } catch {
    return '';
  }
}

function res2(context: common.Context, id: Resource, arg1: string | number, arg2: string | number): string {
  try {
    return context.resourceManager.getStringSync(id.id, arg1, arg2);
  } catch {
    return '';
  }
}

function pad2(value: number): string {
  return value.toString().padStart(2, '0');
}

function clockText(timestamp: number): string {
  const d: Date = new Date(timestamp);
  return pad2(d.getHours()) + ':' + pad2(d.getMinutes());
}

function eventTitle(context: common.Context, event: YiguangSchedule): string {
  return event.title.trim().length > 0 ? event.title.trim() :
    res0(context, $r('app.string.card_event_untitled'));
}

function compactTimeText(context: common.Context, event: YiguangSchedule): string {
  return event.isAllDay ? res0(context, $r('app.string.card_all_day')) : clockText(event.startTime);
}

/** 1×2 卡片左栏可用宽度（vp）：扣除卡片内边距与右栏信件占位。 */
export function computeCompactLeftWidth(cardWidthVp: number, hasLetters: boolean): number {
  const width: number = cardWidthVp > 0 ? cardWidthVp : COMPACT_DEFAULT_CARD_WIDTH_VP;
  const reserved: number = hasLetters ? COMPACT_CARD_PADDING_H + COMPACT_ROW_SPACE * 2 +
    COMPACT_DIVIDER_WIDTH + COMPACT_LETTERS_COLUMN_WIDTH : COMPACT_CARD_PADDING_H;
  return Math.max(1, width - reserved);
}

/** 1×2 卡片左栏单行最大字符数：由卡片实际宽度与右栏是否显示决定，不再固定字数。 */
export function computeCompactMaxChars(cardWidthVp: number, hasLetters: boolean): number {
  return Math.max(1, Math.floor(computeCompactLeftWidth(cardWidthVp, hasLetters) / COMPACT_TITLE_FONT_SIZE));
}

/** 标题完整放入第二行（不超过单行最大字数）时返回 true；超出则从第一行与时间同排显示。 */
export function compactTitleOnSecondLine(title: string, maxChars: number): boolean {
  return title.trim().length <= maxChars;
}

function compactEventLine(context: common.Context, event: YiguangSchedule, hasLetters: boolean,
  cardWidthVp: number, daysLater: number = 0): string {
  let timeText: string = compactTimeText(context, event);
  if (daysLater > 0) {
    timeText = res2(context, $r('app.string.card_time_days_later'), timeText, daysLater);
  }
  const title: string = eventTitle(context, event);
  const maxChars: number = computeCompactMaxChars(cardWidthVp, hasLetters);
  // 非当日日程时间带 (N天后) 占宽，标题统一换到第二行；当日沿用原单行/两行规则。
  const titlePart: string = daysLater > 0 || compactTitleOnSecondLine(title, maxChars) ?
    '\n' + title : title;
  return res2(context, $r('app.string.card_event_line'), timeText, titlePart);
}

function loadCardLetters(context: common.Context): TimeLetter[] {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const raw: preferences.ValueType = pref.getSync(KEY_TIME_LETTERS, '[]');
    if (typeof raw !== 'string') {
      return [];
    }
    return parseLetters(raw);
  } catch {
    return [];
  }
}

/** 生成桌面卡片展示字段（字符串，供 FormBindingData 与卡片 LocalStorageProp 使用）。 */
export function buildHomeCardStrings(context: common.Context, now: number,
  cardWidthVp: number = COMPACT_DEFAULT_CARD_WIDTH_VP): Record<string, string> {
  const schedules: YiguangSchedule[] = loadCachedSchedules(context);
  const pick: HomeCardSchedulePick = selectHomeCardSchedules(schedules, now);
  const letters: TimeLetter[] = todayArrivedLetters(loadCardLetters(context), now);
  const hasLetters: boolean = letters.length > 0;
  const compactLeftMaxWidth: number = computeCompactLeftWidth(cardWidthVp, hasLetters);

  let compactScheduleLine1: string = '';
  if (pick.today.length > 0) {
    compactScheduleLine1 = compactEventLine(context, pick.today[0], hasLetters, cardWidthVp);
  } else if (pick.next !== undefined) {
    compactScheduleLine1 = compactEventLine(context, pick.next, hasLetters, cardWidthVp,
      pick.nextDays !== undefined ? pick.nextDays : 0);
  } else {
    compactScheduleLine1 = res0(context, $r('app.string.card_schedule_empty'));
  }

  let compactLettersHeading: string = '';
  let compactLettersCount: string = '';
  if (hasLetters) {
    compactLettersHeading = res0(context, $r('app.string.card_letters_label'));
    compactLettersCount = res1(context, $r('app.string.card_letters_count'), letters.length);
  }

  const data: Record<string, string> = {
    'compactScheduleLine1': compactScheduleLine1,
    'compactLeftMaxWidth': String(compactLeftMaxWidth),
    'compactLettersHeading': compactLettersHeading,
    'compactLettersCount': compactLettersCount
  };
  return data;
}

export function buildHomeCardBindingData(context: common.Context,
  cardWidthVp: number = COMPACT_DEFAULT_CARD_WIDTH_VP): formBindingData.FormBindingData {
  return formBindingData.createFormBindingData(buildHomeCardStrings(context, Date.now(), cardWidthVp));
}

/** 记录单个卡片实例的实际宽度（vp），供后续刷新/尺寸变化时计算单行最大字数。 */
export function saveHomeCardWidth(context: common.Context, formId: string, widthVp: number): void {
  if (formId.length === 0 || !(widthVp > 0)) {
    return;
  }
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_CARD_WIDTH_PREFIX + formId, widthVp);
    pref.flushSync();
  } catch {
    // 宽度缓存失败时仍可使用默认宽度展示。
  }
}

export function loadHomeCardWidth(context: common.Context, formId: string): number {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const raw: preferences.ValueType = pref.getSync(KEY_CARD_WIDTH_PREFIX + formId, 0);
    if (typeof raw === 'number' && raw > 0) {
      return raw;
    }
  } catch {
    // 读取失败回退默认宽度。
  }
  return COMPACT_DEFAULT_CARD_WIDTH_VP;
}

function parseFormIds(raw: preferences.ValueType): string[] {
  if (typeof raw !== 'string') {
    return [];
  }
  try {
    const parsed: string[] = JSON.parse(raw) as string[];
    if (!Array.isArray(parsed)) {
      return [];
    }
    return parsed.filter((id: string): boolean => typeof id === 'string' && id.length > 0);
  } catch {
    return [];
  }
}

export function loadHomeCardFormIds(context: common.Context): string[] {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    return parseFormIds(pref.getSync(KEY_CARD_FORM_IDS, '[]'));
  } catch {
    return [];
  }
}

function saveHomeCardFormIds(context: common.Context, ids: string[]): void {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_CARD_FORM_IDS, JSON.stringify(ids));
    pref.flushSync();
  } catch {
    // 卡片实例列表持久化失败不影响当前卡片展示。
  }
}

export function registerHomeCardFormId(context: common.Context, formId: string): void {
  if (formId.length === 0) {
    return;
  }
  const ids: string[] = loadHomeCardFormIds(context);
  if (ids.includes(formId)) {
    return;
  }
  ids.push(formId);
  const trimmed: string[] = ids.length > MAX_CARD_FORM_IDS ? ids.slice(ids.length - MAX_CARD_FORM_IDS) : ids;
  saveHomeCardFormIds(context, trimmed);
}

export function removeHomeCardFormId(context: common.Context, formId: string): void {
  const ids: string[] = loadHomeCardFormIds(context);
  const next: string[] = ids.filter((id: string): boolean => id !== formId);
  if (next.length !== ids.length) {
    saveHomeCardFormIds(context, next);
  }
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.deleteSync(KEY_CARD_WIDTH_PREFIX + formId);
    pref.flushSync();
  } catch {
    // 宽度缓存清理失败不影响卡片移除。
  }
}

/** 推送最新卡片数据到所有已注册的卡片实例（应用内创建日程/信件变化/启动时调用）。 */
export async function refreshHomeCardForms(context: common.Context): Promise<void> {
  const ids: string[] = loadHomeCardFormIds(context);
  if (ids.length === 0) {
    return;
  }
  for (const formId of ids) {
    try {
      let widthVp: number = loadHomeCardWidth(context, formId);
      try {
        const rect: formInfo.Rect = await formProvider.getFormRect(formId);
        if (rect.width > 0) {
          widthVp = rect.width;
          saveHomeCardWidth(context, formId, widthVp);
        }
      } catch {
        // 取不到实际尺寸时沿用上次缓存宽度。
      }
      const data: formBindingData.FormBindingData = buildHomeCardBindingData(context, widthVp);
      await formProvider.updateForm(formId, data);
    } catch {
      // 单个卡片更新失败不影响其它卡片。
    }
  }
}
