import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const SELF_CARD_PREF_NAME: string = 'my_app_settings';
const SELF_CARD_PREF_KEY: string = 'selfCard';
const NICKNAME_MAX_LENGTH: number = 20;
const EVENT_NAME_MAX_LENGTH: number = 20;
const MIN_SUPPORTED_YEAR: number = 1900;
const MAX_SUPPORTED_YEAR: number = 2100;

export type BirthdayCalendar = 'solar' | 'lunar';
export type SelfEventType = 'school_start' | 'graduation' | 'work_start' | 'retirement' | 'marriage' | 'custom';
export const SELF_EVENT_TYPES: SelfEventType[] = [
  'school_start', 'graduation', 'work_start', 'retirement', 'marriage', 'custom'
];
export const DEFAULT_SELF_CARD_NICKNAME: string = '我';

export interface SelfEvent {
  id: string;
  type: SelfEventType;
  /** 仅 custom 使用；内置事件类型保存为空串。 */
  name: string;
  /** 公历 YYYY-MM-DD。 */
  date: string;
  /** 新建历史事件的设备本地日期，用于补录当天的站内推荐。 */
  recordedOn?: string;
}

export interface SelfCard {
  nickName: string;
  /** 未填写为空串；calendar 为 lunar 时按农历年-月-日填写。 */
  birthday: string;
  birthdayCalendar: BirthdayCalendar;
  /** 农历生日是否在闰月；阳历时固定 false。 */
  birthdayLeapMonth: boolean;
  events: SelfEvent[];
}

export interface SolarDate {
  year: number;
  month: number;
  day: number;
}

export interface LunarDateParts {
  year: number;
  month: number;
  day: number;
  leapMonth: boolean;
}

export type LetterRecommendationKind =
  'birthday' | 'turning_eighteen' | 'decade_birthday' |
  'school_start' | 'graduation' | 'work_start' | 'retirement' | 'marriage' | 'custom';

export interface LetterRecommendationTrigger {
  /** 同一天同一触发条件保持稳定，便于推荐收件人去重。 */
  id: string;
  kind: LetterRecommendationKind;
  /** 触发评估的本地日期 YYYY-MM-DD。 */
  date: string;
  /** 生日为周岁年龄；事件为周年数（事件当天或补录推荐为 0）。 */
  years: number;
  eventId: string;
  eventType: SelfEventType | '';
  eventName: string;
  birthdayCalendar: BirthdayCalendar | '';
}

export function createDefaultSelfCard(): SelfCard {
  return {
    nickName: DEFAULT_SELF_CARD_NICKNAME,
    birthday: '',
    birthdayCalendar: 'solar',
    birthdayLeapMonth: false,
    events: []
  };
}

export function copySelfEvent(event: SelfEvent): SelfEvent {
  return { id: event.id, type: event.type, name: event.name, date: event.date, recordedOn: event.recordedOn };
}

export function copySelfCard(card: SelfCard): SelfCard {
  return {
    nickName: card.nickName,
    birthday: card.birthday,
    birthdayCalendar: card.birthdayCalendar,
    birthdayLeapMonth: card.birthdayLeapMonth,
    events: card.events.map((event: SelfEvent): SelfEvent => copySelfEvent(event))
  };
}

function pad2(value: number): string {
  return value < 10 ? '0' + value.toString() : value.toString();
}

export function formatIsoDate(year: number, month: number, day: number): string {
  return year.toString().padStart(4, '0') + '-' + pad2(month) + '-' + pad2(day);
}

/** 严格解析公历 YYYY-MM-DD；仅接受 1900–2100。 */
export function parseSolarDate(value: string): SolarDate | null {
  const match: RegExpExecArray | null = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value.trim());
  if (match === null) {
    return null;
  }
  const year: number = Number(match[1]);
  const month: number = Number(match[2]);
  const day: number = Number(match[3]);
  if (year < MIN_SUPPORTED_YEAR || year > MAX_SUPPORTED_YEAR || month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }
  const date: Date = new Date(Date.UTC(year, month - 1, day));
  if (date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 || date.getUTCDate() !== day) {
    return null;
  }
  return { year, month, day };
}

function parseLunarInputDate(value: string): SolarDate | null {
  const match: RegExpExecArray | null = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value.trim());
  if (match === null) {
    return null;
  }
  const year: number = Number(match[1]);
  const month: number = Number(match[2]);
  const day: number = Number(match[3]);
  if (year < MIN_SUPPORTED_YEAR || year > MAX_SUPPORTED_YEAR || month < 1 || month > 12 || day < 1 || day > 30) {
    return null;
  }
  return { year, month, day };
}

let lunarFormatter: Intl.DateTimeFormat | undefined = undefined;

function getLunarFormatter(): Intl.DateTimeFormat {
  if (lunarFormatter === undefined) {
    lunarFormatter = new Intl.DateTimeFormat('en-US-u-ca-chinese', {
      year: 'numeric',
      month: 'numeric',
      day: 'numeric',
      timeZone: 'Asia/Shanghai'
    });
  }
  return lunarFormatter;
}

interface LunarMonthParts {
  month: number;
  leap: boolean;
}

function parseLunarMonth(raw: string): LunarMonthParts | null {
  const text: string = raw.trim();
  const digits: string = text.replace(/[^0-9]/g, '');
  if (digits.length === 0) {
    return null;
  }
  const month: number = Number(digits);
  if (month < 1 || month > 12) {
    return null;
  }
  return { month, leap: text.includes('bis') || text.includes('闰') };
}

/**
 * 将公历日期换算为农历（用于生日周年）；日期按北京时间中午取样，避免时区跨日。
 * 依赖运行环境 ICU 的中国农历数据。
 */
export function lunarDatePartsForSolar(year: number, month: number, day: number): LunarDateParts | null {
  if (year < MIN_SUPPORTED_YEAR || year > MAX_SUPPORTED_YEAR + 1 || month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }
  const solar: Date = new Date(Date.UTC(year, month - 1, day, 4, 0, 0));
  if (solar.getUTCFullYear() !== year || solar.getUTCMonth() !== month - 1 || solar.getUTCDate() !== day) {
    return null;
  }
  try {
    const parts: Intl.DateTimeFormatPart[] = getLunarFormatter().formatToParts(solar);
    let lunarYear: number = NaN;
    let lunarMonth: number = NaN;
    let lunarDay: number = NaN;
    let lunarLeap: boolean = false;
    for (const part of parts) {
      const partType: string = part.type;
      if (partType === 'relatedYear') {
        lunarYear = Number(part.value);
      } else if (partType === 'month') {
        const parsed = parseLunarMonth(part.value);
        if (parsed === null) {
          return null;
        }
        lunarMonth = parsed.month;
        lunarLeap = parsed.leap;
      } else if (partType === 'day') {
        lunarDay = Number(part.value);
      }
    }
    if (!Number.isFinite(lunarYear) || !Number.isFinite(lunarMonth) || !Number.isFinite(lunarDay)) {
      return null;
    }
    if (lunarMonth < 1 || lunarMonth > 12 || lunarDay < 1 || lunarDay > 30) {
      return null;
    }
    return { year: lunarYear, month: lunarMonth, day: lunarDay, leapMonth: lunarLeap };
  } catch {
    return null;
  }
}

const lunarYearIndexes: Map<number, Map<string, SolarDate>> = new Map<number, Map<string, SolarDate>>();

function lunarKey(month: number, day: number, leap: boolean): string {
  return (leap ? 'L' : '') + month.toString() + '-' + day.toString();
}

function lunarYearIndex(year: number): Map<string, SolarDate> {
  const cached: Map<string, SolarDate> | undefined = lunarYearIndexes.get(year);
  if (cached !== undefined) {
    return cached;
  }
  const index: Map<string, SolarDate> = new Map<string, SolarDate>();
  const start: number = Date.UTC(year, 0, 1, 4, 0, 0);
  for (let offset: number = 0; offset < 430; offset++) {
    const current: Date = new Date(start + offset * 86400000);
    const solarYear: number = current.getUTCFullYear();
    const solarMonth: number = current.getUTCMonth() + 1;
    const solarDay: number = current.getUTCDate();
    const parts: LunarDateParts | null = lunarDatePartsForSolar(solarYear, solarMonth, solarDay);
    if (parts !== null && parts.year === year) {
      const key: string = lunarKey(parts.month, parts.day, parts.leapMonth);
      if (!index.has(key)) {
        index.set(key, { year: solarYear, month: solarMonth, day: solarDay });
      }
    }
  }
  lunarYearIndexes.set(year, index);
  return index;
}

/** 农历日期是否存在（含闰月）；用于生日输入校验。 */
export function isValidLunarDate(year: number, month: number, day: number, leapMonth: boolean): boolean {
  if (year < MIN_SUPPORTED_YEAR || year > MAX_SUPPORTED_YEAR || month < 1 || month > 12 || day < 1 || day > 30) {
    return false;
  }
  return lunarYearIndex(year).has(lunarKey(month, day, leapMonth));
}

/** 农历生日对应的公历日期；不存在时返回 null。 */
export function findLunarSolarDate(year: number, month: number, day: number, leapMonth: boolean): SolarDate | null {
  if (year < MIN_SUPPORTED_YEAR || year > MAX_SUPPORTED_YEAR || month < 1 || month > 12 || day < 1 || day > 30) {
    return null;
  }
  const found: SolarDate | undefined = lunarYearIndex(year).get(lunarKey(month, day, leapMonth));
  return found === undefined ? null : found;
}

export function isValidSolarDateString(value: string): boolean {
  return parseSolarDate(value) !== null;
}

/** 为只支持阳历的编辑页换算旧卡片的出生日期。 */
export function selfCardSolarBirthday(card: SelfCard): string {
  if (card.birthdayCalendar === 'solar') {
    return card.birthday;
  }
  const lunar: SolarDate | null = parseLunarInputDate(card.birthday);
  if (lunar === null) {
    return '';
  }
  const solar: SolarDate | null = findLunarSolarDate(lunar.year, lunar.month, lunar.day, card.birthdayLeapMonth);
  return solar === null ? '' : formatIsoDate(solar.year, solar.month, solar.day);
}

export function isValidBirthdayDate(value: string, calendar: BirthdayCalendar, leapMonth: boolean): boolean {
  if (calendar === 'lunar') {
    const lunar: SolarDate | null = parseLunarInputDate(value);
    return lunar !== null && isValidLunarDate(lunar.year, lunar.month, lunar.day, leapMonth);
  }
  return parseSolarDate(value) !== null;
}

function parseSelfEventType(value: string): SelfEventType | '' {
  if (value === 'school_start') return 'school_start';
  if (value === 'graduation') return 'graduation';
  if (value === 'work_start') return 'work_start';
  if (value === 'retirement') return 'retirement';
  if (value === 'marriage') return 'marriage';
  if (value === 'custom') return 'custom';
  return '';
}

/**
 * 归一化本人卡片：昵称空值回退「我」；非法日期清空；自定义事件必须有名称；内置事件丢弃冗余名称。
 * 该函数同时用于本地读取、界面保存前与触发计算，保证缺失/非法字段不会参与推荐。
 */
export function normalizeSelfCard(card: SelfCard | null | undefined): SelfCard {
  if (card === null || card === undefined || typeof card !== 'object') {
    return createDefaultSelfCard();
  }
  const rawNick: string = typeof card.nickName === 'string' ? card.nickName.trim() : '';
  let nickName: string = rawNick.length === 0 ? DEFAULT_SELF_CARD_NICKNAME : rawNick;
  if (nickName.length > NICKNAME_MAX_LENGTH) {
    nickName = nickName.slice(0, NICKNAME_MAX_LENGTH);
  }
  const calendar: BirthdayCalendar = card.birthdayCalendar === 'lunar' ? 'lunar' : 'solar';
  const leapInput: boolean = calendar === 'lunar' && card.birthdayLeapMonth === true;
  let birthday: string = typeof card.birthday === 'string' ? card.birthday.trim() : '';
  if (birthday.length > 0 && !isValidBirthdayDate(birthday, calendar, leapInput)) {
    birthday = '';
  }
  const birthdayLeapMonth: boolean = birthday.length > 0 && calendar === 'lunar' && leapInput;
  const events: SelfEvent[] = [];
  const usedIds: Set<string> = new Set<string>();
  if (Array.isArray(card.events)) {
    for (let index: number = 0; index < card.events.length; index++) {
      const raw: SelfEvent = card.events[index];
      if (raw === null || raw === undefined || typeof raw !== 'object') {
        continue;
      }
      const type: SelfEventType | '' = parseSelfEventType(typeof raw.type === 'string' ? raw.type : '');
      if (type === '') {
        continue;
      }
      const date: string = typeof raw.date === 'string' ? raw.date.trim() : '';
      if (!isValidSolarDateString(date)) {
        continue;
      }
      let name: string = typeof raw.name === 'string' ? raw.name.trim() : '';
      if (type === 'custom') {
        if (name.length === 0) {
          continue;
        }
        if (name.length > EVENT_NAME_MAX_LENGTH) {
          name = name.slice(0, EVENT_NAME_MAX_LENGTH);
        }
      } else {
        name = '';
      }
      let id: string = typeof raw.id === 'string' ? raw.id.trim() : '';
      if (id.length === 0) {
        id = 'self_event_' + date + '_' + type + '_' + index.toString();
      }
      let uniqueId: string = id;
      let suffix: number = 1;
      while (usedIds.has(uniqueId)) {
        uniqueId = id + '_' + suffix.toString();
        suffix++;
      }
      usedIds.add(uniqueId);
      const recordedOn: string = typeof raw.recordedOn === 'string' ? raw.recordedOn.trim() : '';
      events.push({
        id: uniqueId, type, name, date,
        recordedOn: recordedOn > date && isValidSolarDateString(recordedOn) ? recordedOn : undefined
      });
    }
  }
  return { nickName, birthday, birthdayCalendar: calendar, birthdayLeapMonth, events };
}

export function parseSelfCard(raw: string): SelfCard {
  if (raw.trim().length === 0) {
    return createDefaultSelfCard();
  }
  try {
    const parsed: SelfCard = JSON.parse(raw) as SelfCard;
    return normalizeSelfCard(parsed);
  } catch {
    return createDefaultSelfCard();
  }
}

export function loadSelfCard(context: common.Context): SelfCard {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: SELF_CARD_PREF_NAME });
    const raw: preferences.ValueType = pref.getSync(SELF_CARD_PREF_KEY, '');
    return parseSelfCard(typeof raw === 'string' ? raw : '');
  } catch {
    return createDefaultSelfCard();
  }
}

/** 保存归一化后的卡片；失败时返回 undefined，调用方据此保留编辑态。 */
export function saveSelfCard(context: common.Context, card: SelfCard): SelfCard | undefined {
  const normalized: SelfCard = normalizeSelfCard(card);
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: SELF_CARD_PREF_NAME });
    pref.putSync(SELF_CARD_PREF_KEY, JSON.stringify(normalized));
    pref.flushSync();
    return normalized;
  } catch {
    return undefined;
  }
}

export function selfEventTypeTitle(type: SelfEventType): Resource {
  if (type === 'graduation') return $r('app.string.settings_self_card_event_graduation');
  if (type === 'work_start') return $r('app.string.settings_self_card_event_work_start');
  if (type === 'retirement') return $r('app.string.settings_self_card_event_retirement');
  if (type === 'marriage') return $r('app.string.settings_self_card_event_marriage');
  if (type === 'custom') return $r('app.string.settings_self_card_event_custom');
  return $r('app.string.settings_self_card_event_school_start');
}

export function birthdayCalendarTitle(calendar: BirthdayCalendar): Resource {
  return calendar === 'lunar' ? $r('app.string.settings_self_card_calendar_lunar') :
    $r('app.string.settings_self_card_calendar_solar');
}

function sameMonthDay(date: SolarDate, today: SolarDate): boolean {
  return date.month === today.month && date.day === today.day;
}

function appendBirthdayTriggers(card: SelfCard, today: SolarDate, dateKey: string,
  result: LetterRecommendationTrigger[]): void {
  if (card.birthday.length === 0) {
    return;
  }
  let age: number = -1;
  if (card.birthdayCalendar === 'lunar') {
    const lunarBirth: SolarDate | null = parseLunarInputDate(card.birthday);
    const lunarToday: LunarDateParts | null = lunarDatePartsForSolar(today.year, today.month, today.day);
    if (lunarBirth === null || lunarToday === null) {
      return;
    }
    if (lunarToday.month !== lunarBirth.month || lunarToday.day !== lunarBirth.day ||
      lunarToday.leapMonth !== card.birthdayLeapMonth) {
      return;
    }
    age = lunarToday.year - lunarBirth.year;
  } else {
    const solarBirth: SolarDate | null = parseSolarDate(card.birthday);
    if (solarBirth === null || !sameMonthDay(solarBirth, today)) {
      return;
    }
    age = today.year - solarBirth.year;
  }
  if (age <= 0) {
    return;
  }
  result.push({
    id: 'birthday:annual:' + dateKey,
    kind: 'birthday',
    date: dateKey,
    years: age,
    eventId: '',
    eventType: '',
    eventName: '',
    birthdayCalendar: card.birthdayCalendar
  });
  if (age === 18) {
    result.push({
      id: 'birthday:eighteen:' + dateKey,
      kind: 'turning_eighteen',
      date: dateKey,
      years: age,
      eventId: '',
      eventType: '',
      eventName: '',
      birthdayCalendar: card.birthdayCalendar
    });
  }
  if (age % 10 === 0) {
    result.push({
      id: 'birthday:decade:' + dateKey,
      kind: 'decade_birthday',
      date: dateKey,
      years: age,
      eventId: '',
      eventType: '',
      eventName: '',
      birthdayCalendar: card.birthdayCalendar
    });
  }
}

/**
 * 计算指定日期（按设备本地日历日）命中的写信推荐触发条件。
 * 同一事件的日历触发优先于补录触发；系统提醒只使用日历触发。
 */
export function collectLetterRecommendationTriggers(card: SelfCard | null | undefined,
  now: Date = new Date(), includeRecordedEvents: boolean = true): LetterRecommendationTrigger[] {
  const safeCard: SelfCard = normalizeSelfCard(card);
  if (!(now instanceof Date) || !Number.isFinite(now.getTime())) {
    return [];
  }
  const today: SolarDate = { year: now.getFullYear(), month: now.getMonth() + 1, day: now.getDate() };
  const dateKey: string = formatIsoDate(today.year, today.month, today.day);
  const result: LetterRecommendationTrigger[] = [];
  appendBirthdayTriggers(safeCard, today, dateKey, result);
  for (const event of safeCard.events) {
    const eventDate: SolarDate | null = parseSolarDate(event.date);
    if (eventDate === null) {
      continue;
    }
    const years: number = today.year - eventDate.year;
    // 退休保留实际退休日，其余事件保留记录当天和周年。
    const onCalendar: boolean = years >= 0 && sameMonthDay(eventDate, today) &&
      (event.type !== 'retirement' || years === 0);
    if (!onCalendar && !(includeRecordedEvents && event.recordedOn === dateKey)) {
      continue;
    }
    const displayYears: number = onCalendar ? years : 0;
    result.push({
      id: 'event:' + event.id + ':' + displayYears.toString() + ':' + dateKey,
      kind: event.type,
      date: dateKey,
      years: displayYears,
      eventId: event.id,
      eventType: event.type,
      eventName: event.name,
      birthdayCalendar: ''
    });
  }
  return result;
}
