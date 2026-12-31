import { calendarManager } from '@kit.CalendarKit';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  YIGUANG_CALENDAR_ACCOUNT_NAME,
  deleteYiguangSystemCalendarEvent,
  hasWholeCalendarReadPermission,
  isCalendarReadPermissionGranted,
  normalizeAllDayEventRange
} from './SystemCalendar';
import { isHolidayCalendar } from './HolidayCalendar';

const DOMAIN: number = 0x0000;
const TAG: string = 'ScheduleStore';
const PREF_NAME: string = 'my_app_settings';
const KEY_SCHEDULES: string = 'yiguangSchedules';
const CALENDAR_DISPLAY_NAME: string = '驿光';
/** 卡片只展示今日与未来 7 个自然日内的日程，同步查询覆盖到第 8 天零点。 */
const SYNC_FUTURE_DAYS: number = 8;

/** 桌面日程卡片缓存项（驿光账户日程或其他可读日历的只读日程）。 */
export interface YiguangSchedule {
  id: number;
  /** 来源系统日历 ID；跨日历同日历事件 ID 可能相同，用于去重与删除兜底隔离。 */
  calendarId?: number;
  title: string;
  startTime: number;
  endTime: number;
  isAllDay: boolean;
}

/** 单个日程实例的缓存去重键：日历 + 事件 + 本次实例开始时间。 */
export function scheduleCacheKey(calendarId: number, eventId: number, startTime: number): string {
  return calendarId.toString() + ':' + eventId.toString() + ':' + startTime.toString();
}

/** 日程提醒选项 key，对应系统日历「添加提醒」预设（好记且便于持久化/测试）。 */
export type ScheduleReminderKey = 'none' | 'at_start' | '5m' | '10m' | '15m' | '30m' | '1h' | '2h' | '1d' | '2d' | '1w';

/** 日程重复选项 key，对应系统日历「重复」预设。 */
export type ScheduleRepeatKey = 'none' | 'daily' | 'weekly' | 'monthly' | 'yearly';

/** 新建日程默认提醒与系统日历一致：提前 10 分钟；默认不重复。 */
export const DEFAULT_SCHEDULE_REMINDER_KEY: ScheduleReminderKey = '10m';
export const DEFAULT_SCHEDULE_REPEAT_KEY: ScheduleRepeatKey = 'none';

/** 新建日程页路由参数：日历页当前选中的日期（毫秒时间戳）。 */
export interface ScheduleEditRouteParams {
  day?: number;
}

/** 新建日程成功后写入的待消费信号：应用内日历应跳转/刷新到的日期。 */
export const KEY_SCHEDULE_CREATED_DAY: string = 'scheduleCreatedDay';

export interface NewScheduleInput {
  title: string;
  startTime: number;
  endTime: number;
  isAllDay: boolean;
  reminderKey?: ScheduleReminderKey;
  repeatKey?: ScheduleRepeatKey;
}

/** 提醒选项 key → 系统日历 Event.reminderTime（提前分钟数）；none 返回 undefined 表示不写提醒。 */
export function reminderMinutesBefore(key: ScheduleReminderKey): number | undefined {
  switch (key) {
    case 'at_start':
      return 0;
    case '5m':
      return 5;
    case '10m':
      return 10;
    case '15m':
      return 15;
    case '30m':
      return 30;
    case '1h':
      return 60;
    case '2h':
      return 120;
    case '1d':
      return 1440;
    case '2d':
      return 2880;
    case '1w':
      return 10080;
    default:
      return undefined;
  }
}

/** 重复选项 key → 系统日历 Event.recurrenceRule；none 返回 undefined 表示不重复。 */
export function recurrenceRuleFor(key: ScheduleRepeatKey): calendarManager.RecurrenceRule | undefined {
  if (key === 'daily') {
    return { recurrenceFrequency: calendarManager.RecurrenceFrequency.DAILY };
  }
  if (key === 'weekly') {
    return { recurrenceFrequency: calendarManager.RecurrenceFrequency.WEEKLY };
  }
  if (key === 'monthly') {
    return { recurrenceFrequency: calendarManager.RecurrenceFrequency.MONTHLY };
  }
  if (key === 'yearly') {
    return { recurrenceFrequency: calendarManager.RecurrenceFrequency.YEARLY };
  }
  return undefined;
}

export interface ScheduleClockTime {
  hour: number;
  minute: number;
}

const MINUTES_PER_DAY: number = 24 * 60;
const LAST_MINUTE_OF_DAY: number = MINUTES_PER_DAY - 1;

/**
 * 新建日程默认结束时间：开始时间 +1 小时。
 * 现有表单为同一自然日模型，接近午夜时按当日 23:59 封顶，避免出现结束早于开始的时间。
 */
export function defaultEndClock(startHour: number, startMinute: number): ScheduleClockTime {
  const totalMinutes: number = Math.min(
    startHour * 60 + startMinute + 60, LAST_MINUTE_OF_DAY);
  return {
    hour: Math.floor(totalMinutes / 60),
    minute: totalMinutes % 60
  } as ScheduleClockTime;
}

function sortSchedules(list: YiguangSchedule[]): YiguangSchedule[] {
  const result: YiguangSchedule[] = list.slice();
  result.sort((a: YiguangSchedule, b: YiguangSchedule): number => {
    if (a.startTime !== b.startTime) {
      return a.startTime - b.startTime;
    }
    if (a.endTime !== b.endTime) {
      return a.endTime - b.endTime;
    }
    if (a.id !== b.id) {
      return a.id - b.id;
    }
    return (a.calendarId ?? 0) - (b.calendarId ?? 0);
  });
  return result;
}

/** 解析本地日程缓存；非法/损坏数据返回空列表（兼容旧版无 calendarId 的缓存项）。 */
export function parseScheduleList(raw: string): YiguangSchedule[] {
  try {
    const parsed: YiguangSchedule[] = JSON.parse(raw) as YiguangSchedule[];
    if (!Array.isArray(parsed)) {
      return [];
    }
    const result: YiguangSchedule[] = [];
    for (const item of parsed) {
      if (!item || typeof item !== 'object' || typeof item.id !== 'number' || !Number.isFinite(item.id) ||
        typeof item.title !== 'string' || typeof item.startTime !== 'number' || !Number.isFinite(item.startTime) ||
        typeof item.endTime !== 'number' || !Number.isFinite(item.endTime) ||
        typeof item.isAllDay !== 'boolean' ||
        (item.calendarId !== undefined &&
          (typeof item.calendarId !== 'number' || !Number.isFinite(item.calendarId)))) {
        continue;
      }
      const entry: YiguangSchedule = {
        id: item.id,
        title: item.title,
        startTime: item.startTime,
        endTime: item.endTime > item.startTime ? item.endTime : item.startTime + 1,
        isAllDay: item.isAllDay
      };
      if (typeof item.calendarId === 'number') {
        entry.calendarId = item.calendarId;
      }
      result.push(entry);
    }
    return sortSchedules(result);
  } catch {
    return [];
  }
}

export function loadCachedSchedules(context: common.Context): YiguangSchedule[] {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const raw: preferences.ValueType = pref.getSync(KEY_SCHEDULES, '[]');
    return typeof raw === 'string' ? parseScheduleList(raw) : [];
  } catch {
    return [];
  }
}

export function saveCachedSchedules(context: common.Context, list: YiguangSchedule[]): void {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_SCHEDULES, JSON.stringify(sortSchedules(list)));
    pref.flushSync();
  } catch (err) {
    hilog.error(DOMAIN, TAG, 'saveCachedSchedules failed: %{public}s', JSON.stringify(err));
  }
}

async function findYiguangCalendar(context: common.UIAbilityContext): Promise<calendarManager.Calendar | undefined> {
  const manager: calendarManager.CalendarManager = calendarManager.getCalendarManager(context);
  const calendars: calendarManager.Calendar[] = await manager.getAllCalendars();
  for (const calendar of calendars) {
    try {
      const account: calendarManager.CalendarAccount = calendar.getAccount();
      if (account.name === YIGUANG_CALENDAR_ACCOUNT_NAME) {
        return calendar;
      }
    } catch {
      // 跳过不可读账户。
    }
  }
  return undefined;
}

async function ensureYiguangCalendar(context: common.UIAbilityContext): Promise<calendarManager.Calendar> {
  const existing: calendarManager.Calendar | undefined = await findYiguangCalendar(context);
  if (existing !== undefined) {
    return existing;
  }
  const manager: calendarManager.CalendarManager = calendarManager.getCalendarManager(context);
  const account: calendarManager.CalendarAccount = {
    name: YIGUANG_CALENDAR_ACCOUNT_NAME,
    type: calendarManager.CalendarType.LOCAL,
    displayName: CALENDAR_DISPLAY_NAME
  };
  const calendar: calendarManager.Calendar = await manager.createCalendar(account);
  try {
    await calendar.setConfig({ enableReminder: true, color: '#3478F6' });
  } catch {
    // 配置样式失败不影响日程创建。
  }
  return calendar;
}

function scheduleRangeEnd(now: number): number {
  const d: Date = new Date(now);
  return new Date(d.getFullYear(), d.getMonth(), d.getDate() + SYNC_FUTURE_DAYS).getTime();
}

function startOfDay(now: number): number {
  const d: Date = new Date(now);
  return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
}

/**
 * 从系统日历同步日程到本地缓存（供桌面卡片读取）：
 * 已授予 READ_WHOLE_CALENDAR 时收录全部可读日历的只读日程；否则仅收录驿光账户日程。
 * 未授予任何日历读权限时返回 false 且不改动缓存。
 */
export async function syncSchedulesFromCalendar(context: common.Context): Promise<boolean> {
  if (!isCalendarReadPermissionGranted(context)) {
    return false;
  }
  try {
    const manager: calendarManager.CalendarManager = calendarManager.getCalendarManager(context);
    const allCalendars: calendarManager.Calendar[] = await manager.getAllCalendars();
    const readAll: boolean = hasWholeCalendarReadPermission(context);
    const calendars: calendarManager.Calendar[] = readAll ? allCalendars : allCalendars.filter(
      (calendar: calendarManager.Calendar): boolean => {
        try {
          return calendar.getAccount().name === YIGUANG_CALENDAR_ACCOUNT_NAME;
        } catch {
          return false;
        }
      });
    const now: number = Date.now();
    const start: number = startOfDay(now);
    const end: number = scheduleRangeEnd(now);
    const list: YiguangSchedule[] = [];
    const seen: Set<string> = new Set<string>();
    for (const calendar of calendars) {
      try {
        const account: calendarManager.CalendarAccount = calendar.getAccount();
        if (isHolidayCalendar(account.name, String(account.type), account.displayName ?? '')) {
          continue;
        }
        const events: calendarManager.Event[] = await calendar.queryEventInstances(start, end);
        for (const event of events) {
          if (event.id === undefined || !Number.isFinite(event.startTime) || !Number.isFinite(event.endTime)) {
            continue;
          }
          const isAllDay: boolean = event.isAllDay === true;
          let startTime: number = typeof event.instanceStartTime === 'number' ?
            event.instanceStartTime : event.startTime;
          let endTime: number = typeof event.instanceEndTime === 'number' ?
            event.instanceEndTime : event.endTime;
          if (!Number.isFinite(startTime) || !Number.isFinite(endTime)) {
            continue;
          }
          if (isAllDay) {
            const normalized: number[] = normalizeAllDayEventRange(startTime, endTime);
            startTime = normalized[0];
            endTime = normalized[1];
          } else if (endTime <= startTime) {
            endTime = startTime + 1;
          }
          const key: string = scheduleCacheKey(calendar.id, event.id, startTime);
          if (seen.has(key)) {
            continue;
          }
          seen.add(key);
          list.push({
            id: event.id,
            calendarId: calendar.id,
            title: typeof event.title === 'string' ? event.title.trim() : '',
            startTime: startTime,
            endTime: endTime,
            isAllDay: isAllDay
          });
        }
      } catch (err) {
        // 单个日历不可读时跳过，不影响其它日历同步。
        console.info(`[ScheduleStore] skip unreadable calendar ${calendar.id}: ${JSON.stringify(err)}`);
      }
    }
    saveCachedSchedules(context, list);
    return true;
  } catch (err) {
    hilog.error(DOMAIN, TAG, 'syncSchedulesFromCalendar failed: %{public}s', JSON.stringify(err));
    return false;
  }
}

/** 在系统日历的驿光本地账户中创建一条日程，并更新本地缓存。 */
export async function createScheduleEvent(context: common.UIAbilityContext,
  input: NewScheduleInput): Promise<YiguangSchedule> {
  const title: string = input.title.trim();
  if (title.length === 0) {
    throw new Error('Schedule title required');
  }
  if (!Number.isFinite(input.startTime) || !Number.isFinite(input.endTime) || input.endTime <= input.startTime) {
    throw new Error('Invalid schedule time');
  }
  const calendar: calendarManager.Calendar = await ensureYiguangCalendar(context);
  const event: calendarManager.Event = {
    type: calendarManager.EventType.NORMAL,
    title: title,
    startTime: input.startTime,
    endTime: input.endTime,
    isAllDay: input.isAllDay
  };
  const reminderMinutes: number | undefined = reminderMinutesBefore(input.reminderKey ?? 'none');
  if (reminderMinutes !== undefined) {
    event.reminderTime = [reminderMinutes];
  }
  const recurrenceRule: calendarManager.RecurrenceRule | undefined =
    recurrenceRuleFor(input.repeatKey ?? 'none');
  if (recurrenceRule !== undefined) {
    event.recurrenceRule = recurrenceRule;
  }
  const eventId: number = await calendar.addEvent(event);
  if (!(eventId > 0)) {
    throw new Error('Create schedule failed');
  }
  const created: YiguangSchedule = {
    id: eventId,
    calendarId: calendar.id,
    title: title,
    startTime: input.startTime,
    endTime: input.endTime,
    isAllDay: input.isAllDay
  };
  const synced: boolean = await syncSchedulesFromCalendar(context);
  if (!synced) {
    const current: YiguangSchedule[] = loadCachedSchedules(context);
    current.push(created);
    saveCachedSchedules(context, current);
  }
  return created;
}

/**
 * 删除驿光账户创建的日程：从系统日历移除后同步本地缓存（桌面卡片依赖该缓存）。
 * 目标不是驿光账户日程、系统删除失败或无写权限时返回 false。
 */
export async function deleteYiguangSchedule(context: common.UIAbilityContext, calendarId: number,
  eventId: number): Promise<boolean> {
  const deleted: boolean = await deleteYiguangSystemCalendarEvent(context, calendarId, eventId);
  if (!deleted) {
    return false;
  }
  const synced: boolean = await syncSchedulesFromCalendar(context);
  if (!synced) {
    const current: YiguangSchedule[] = loadCachedSchedules(context);
    const remaining: YiguangSchedule[] = current.filter(
      (item: YiguangSchedule): boolean => !(item.id === eventId &&
        (item.calendarId === undefined || item.calendarId === calendarId)));
    if (remaining.length !== current.length) {
      saveCachedSchedules(context, remaining);
    }
  }
  return true;
}
