import { calendarManager } from '@kit.CalendarKit';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  YIGUANG_CALENDAR_ACCOUNT_NAME,
  deleteYiguangSystemCalendarEvent,
  isCalendarReadPermissionGranted
} from './SystemCalendar';

const DOMAIN: number = 0x0000;
const TAG: string = 'ScheduleStore';
const PREF_NAME: string = 'my_app_settings';
const KEY_SCHEDULES: string = 'yiguangSchedules';
const CALENDAR_DISPLAY_NAME: string = '驿光';
const SYNC_FUTURE_DAYS: number = 730;

/** 驿光创建的本地日程缓存项（真实数据同时写入系统日历）。 */
export interface YiguangSchedule {
  id: number;
  title: string;
  startTime: number;
  endTime: number;
  isAllDay: boolean;
}

export interface NewScheduleInput {
  title: string;
  startTime: number;
  endTime: number;
  isAllDay: boolean;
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
    return a.id - b.id;
  });
  return result;
}

/** 解析本地日程缓存；非法/损坏数据返回空列表。 */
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
        typeof item.isAllDay !== 'boolean') {
        continue;
      }
      result.push({
        id: item.id,
        title: item.title,
        startTime: item.startTime,
        endTime: item.endTime > item.startTime ? item.endTime : item.startTime + 1,
        isAllDay: item.isAllDay
      });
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
 * 从系统日历同步本应用创建的日程到本地缓存（供桌面卡片读取）。
 * 未授予 READ_CALENDAR 时返回 false 且不改动缓存。
 */
export async function syncSchedulesFromCalendar(context: common.UIAbilityContext): Promise<boolean> {
  if (!isCalendarReadPermissionGranted(context)) {
    return false;
  }
  try {
    const calendar: calendarManager.Calendar | undefined = await findYiguangCalendar(context);
    if (calendar === undefined) {
      saveCachedSchedules(context, []);
      return true;
    }
    const now: number = Date.now();
    const events: calendarManager.Event[] = await calendar.queryEventInstances(startOfDay(now), scheduleRangeEnd(now));
    const list: YiguangSchedule[] = [];
    for (const event of events) {
      if (event.id === undefined || !Number.isFinite(event.startTime) || !Number.isFinite(event.endTime)) {
        continue;
      }
      const startTime: number = typeof event.instanceStartTime === 'number' ? event.instanceStartTime : event.startTime;
      const endTime: number = typeof event.instanceEndTime === 'number' ? event.instanceEndTime : event.endTime;
      if (!Number.isFinite(startTime) || !Number.isFinite(endTime)) {
        continue;
      }
      list.push({
        id: event.id,
        title: typeof event.title === 'string' ? event.title.trim() : '',
        startTime: startTime,
        endTime: endTime > startTime ? endTime : startTime + 1,
        isAllDay: event.isAllDay === true
      });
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
  const eventId: number = await calendar.addEvent(event);
  if (!(eventId > 0)) {
    throw new Error('Create schedule failed');
  }
  const created: YiguangSchedule = {
    id: eventId,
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
      (item: YiguangSchedule): boolean => item.id !== eventId);
    if (remaining.length !== current.length) {
      saveCachedSchedules(context, remaining);
    }
  }
  return true;
}
