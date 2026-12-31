import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { calendarManager } from '@kit.CalendarKit';
import { isHolidayCalendar } from './HolidayCalendar';

// 普通权限 READ_CALENDAR 仅能读取本应用创建的日程；读取系统日历/其他应用创建的日程需要受限权限
// READ_WHOLE_CALENDAR（system_basic，需 AGC ACL 审批并写入签名 Profile）。
// 本地或未获批 ACL 的构建仅声明 READ_CALENDAR；若后续在 module.json5 声明 READ_WHOLE_CALENDAR，本模块会自动优先申请。
export const CALENDAR_READ_WHOLE_PERMISSION: Permissions = 'ohos.permission.READ_WHOLE_CALENDAR';
export const CALENDAR_READ_PERMISSION: Permissions = 'ohos.permission.READ_CALENDAR';
export const CALENDAR_WRITE_PERMISSION: Permissions = 'ohos.permission.WRITE_CALENDAR';
/** 驿光创建的本地日历账户名；仅该账户下的日程允许在应用内删除。 */
export const YIGUANG_CALENDAR_ACCOUNT_NAME: string = 'com.tx.yiguang.schedule';

const DAY_MS: number = 24 * 60 * 60 * 1000;

/** 全天日程日期归一化：系统日历可能以 UTC 零点或本地零点存储全天日期，统一还原为本地自然日零点。 */
function allDayDateStart(timestamp: number): number {
  const d: Date = new Date(timestamp);
  if (timestamp % DAY_MS === 0) {
    return new Date(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()).getTime();
  }
  return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
}

/** 全天日程时间范围归一化为 [起始日 00:00, 结束日 00:00)，至少覆盖一天。 */
export function normalizeAllDayEventRange(startTime: number, endTime: number): number[] {
  const start: number = allDayDateStart(startTime);
  let end: number = allDayDateStart(endTime);
  if (end <= start) {
    end = start + DAY_MS;
  }
  return [start, end];
}

/** 从系统日历读取到的单次日程实例（周期日程已展开为具体实例）。 */
export interface SystemCalendarEvent {
  key: string;
  calendarId: number;
  eventId: number;
  calendarName: string;
  accountName: string;
  title: string;
  startTime: number;
  endTime: number;
  isAllDay: boolean;
  location: string;
}

function hasPermission(context: common.Context, permission: Permissions): boolean {
  try {
    const bundleInfo = bundleManager.getBundleInfoForSelfSync(
      bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION
    );
    const manager = abilityAccessCtrl.createAtManager();
    const status: abilityAccessCtrl.GrantStatus =
      manager.checkAccessTokenSync(bundleInfo.appInfo.accessTokenId, permission);
    return status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
  } catch {
    return false;
  }
}

export function hasWholeCalendarReadPermission(context: common.Context): boolean {
  return hasPermission(context, CALENDAR_READ_WHOLE_PERMISSION);
}

export function isCalendarReadPermissionGranted(context: common.Context): boolean {
  return hasPermission(context, CALENDAR_READ_WHOLE_PERMISSION) ||
    hasPermission(context, CALENDAR_READ_PERMISSION);
}

export function isCalendarWritePermissionGranted(context: common.Context): boolean {
  return hasPermission(context, CALENDAR_WRITE_PERMISSION);
}

/** 创建日程前申请缺失的日历读写权限（普通 user_grant，无需 READ_WHOLE_CALENDAR）。 */
export async function requestScheduleCalendarPermissions(context: common.UIAbilityContext): Promise<boolean> {
  const missing: Permissions[] = [];
  if (!isCalendarReadPermissionGranted(context)) {
    missing.push(CALENDAR_READ_PERMISSION);
  }
  if (!isCalendarWritePermissionGranted(context)) {
    missing.push(CALENDAR_WRITE_PERMISSION);
  }
  if (missing.length === 0) {
    return true;
  }
  try {
    const manager = abilityAccessCtrl.createAtManager();
    await manager.requestPermissionsFromUser(context, missing);
    return isCalendarReadPermissionGranted(context) && isCalendarWritePermissionGranted(context);
  } catch {
    return false;
  }
}

export async function requestWholeCalendarReadPermission(context: common.UIAbilityContext): Promise<boolean> {
  try {
    const manager = abilityAccessCtrl.createAtManager();
    const result = await manager.requestPermissionsFromUser(context, [CALENDAR_READ_WHOLE_PERMISSION]);
    return result.authResults.length > 0 && result.authResults[0] === 0;
  } catch {
    return false;
  }
}

export async function requestCalendarReadPermission(context: common.UIAbilityContext): Promise<boolean> {
  try {
    const manager = abilityAccessCtrl.createAtManager();
    const result = await manager.requestPermissionsFromUser(context, [CALENDAR_READ_PERMISSION]);
    return result.authResults.length > 0 && result.authResults[0] === 0;
  } catch {
    return false;
  }
}

export async function requestCalendarReadPermissionOnSetting(context: common.UIAbilityContext): Promise<boolean> {
  try {
    const manager = abilityAccessCtrl.createAtManager();
    try {
      const wholeResult = await manager.requestPermissionOnSetting(context, [CALENDAR_READ_WHOLE_PERMISSION]);
      if (wholeResult.length > 0 && wholeResult[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
        return true;
      }
    } catch {
      // 当前包未声明 READ_WHOLE_CALENDAR 时回退普通日历权限。
    }
    const result = await manager.requestPermissionOnSetting(context, [CALENDAR_READ_PERMISSION]);
    return result.length > 0 && result[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
  } catch {
    return false;
  }
}

/** 读取指定时间范围内所有系统日历账户的日程实例（读取失败的单账户跳过，不阻断其它账户）。 */
export async function loadSystemCalendarEvents(context: common.UIAbilityContext,
  startTime: number, endTime: number): Promise<SystemCalendarEvent[]> {
  const manager = calendarManager.getCalendarManager(context);
  const calendars: calendarManager.Calendar[] = await manager.getAllCalendars();
  const result: SystemCalendarEvent[] = [];
  for (const calendar of calendars) {
    try {
      const account: calendarManager.CalendarAccount = calendar.getAccount();
      const accountName: string = typeof account.name === 'string' ? account.name : '';
      if (isHolidayCalendar(accountName, String(account.type), account.displayName ?? '')) {
        continue;
      }
      const calendarName: string = account.displayName !== undefined && account.displayName.length > 0 ?
        account.displayName : accountName;
      const events: calendarManager.Event[] = await calendar.queryEventInstances(startTime, endTime);
      for (const event of events) {
        if (event.id === undefined || !Number.isFinite(event.startTime) || !Number.isFinite(event.endTime)) {
          continue;
        }
        const isAllDay: boolean = event.isAllDay === true;
        let eventStart: number = typeof event.instanceStartTime === 'number' ?
          event.instanceStartTime : event.startTime;
        let eventEnd: number = typeof event.instanceEndTime === 'number' ?
          event.instanceEndTime : event.endTime;
        if (!Number.isFinite(eventStart) || !Number.isFinite(eventEnd)) {
          continue;
        }
        if (isAllDay) {
          const normalized: number[] = normalizeAllDayEventRange(eventStart, eventEnd);
          eventStart = normalized[0];
          eventEnd = normalized[1];
        } else if (eventEnd <= eventStart) {
          eventEnd = eventStart + 1;
        }
        let title: string = '';
        if (typeof event.title === 'string') {
          title = event.title.trim();
        }
        let location: string = '';
        if (event.location !== undefined && typeof event.location.location === 'string') {
          location = event.location.location.trim();
        }
        const key: string = calendar.id.toString() + ':' + event.id.toString() + ':' + eventStart.toString();
        result.push({
          key: key,
          calendarId: calendar.id,
          eventId: event.id,
          calendarName: calendarName,
          accountName: accountName,
          title: title,
          startTime: eventStart,
          endTime: eventEnd,
          isAllDay: isAllDay,
          location: location
        });
      }
    } catch (err) {
      console.info(`[SystemCalendar] skip unreadable calendar: ${JSON.stringify(err)}`);
    }
  }
  return sortSystemEvents(result);
}

export function calendarDayBounds(day: number): number[] {
  const d: Date = new Date(day);
  const start: number = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
  const end: number = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1).getTime();
  return [start, end];
}

export function systemEventOverlapsDay(event: SystemCalendarEvent, day: number): boolean {
  const bounds: number[] = calendarDayBounds(day);
  const eventStart: number = event.startTime;
  const eventEnd: number = event.endTime > event.startTime ? event.endTime : event.startTime + 1;
  return eventStart < bounds[1] && eventEnd > bounds[0];
}

export function sortSystemEvents(events: SystemCalendarEvent[]): SystemCalendarEvent[] {
  const list: SystemCalendarEvent[] = events.slice();
  list.sort((a: SystemCalendarEvent, b: SystemCalendarEvent): number => {
    if (a.isAllDay !== b.isAllDay) {
      return a.isAllDay ? -1 : 1;
    }
    if (a.startTime !== b.startTime) {
      return a.startTime - b.startTime;
    }
    if (a.endTime !== b.endTime) {
      return a.endTime - b.endTime;
    }
    if (a.title !== b.title) {
      return a.title < b.title ? -1 : 1;
    }
    if (a.key === b.key) {
      return 0;
    }
    return a.key < b.key ? -1 : 1;
  });
  return list;
}

export function systemEventsOnDay(events: SystemCalendarEvent[], day: number): SystemCalendarEvent[] {
  return sortSystemEvents(events.filter((event: SystemCalendarEvent): boolean =>
    systemEventOverlapsDay(event, day)));
}

export function formatSystemEventTimeRange(event: SystemCalendarEvent): string {
  if (event.isAllDay) {
    return '';
  }
  const start: Date = new Date(event.startTime);
  const end: Date = new Date(event.endTime);
  const pad = (value: number): string => value.toString().padStart(2, '0');
  const startClock: string = pad(start.getHours()) + ':' + pad(start.getMinutes());
  const endClock: string = pad(end.getHours()) + ':' + pad(end.getMinutes());
  const sameDate: boolean = start.getFullYear() === end.getFullYear() &&
    start.getMonth() === end.getMonth() && start.getDate() === end.getDate();
  if (sameDate) {
    return startClock + ' - ' + endClock;
  }
  const startDate: string = pad(start.getMonth() + 1) + '-' + pad(start.getDate());
  const endDate: string = pad(end.getMonth() + 1) + '-' + pad(end.getDate());
  return startDate + ' ' + startClock + ' - ' + endDate + ' ' + endClock;
}

/** 是否为驿光本地日历账户创建的日程（可用于应用内删除/编辑）。 */
export function isYiguangCalendarEvent(event: SystemCalendarEvent): boolean {
  return event.accountName === YIGUANG_CALENDAR_ACCOUNT_NAME;
}

/**
 * 删除系统日历中由驿光账户创建的日程。
 * 仅当目标日历属于驿光账户且已授予 WRITE_CALENDAR 时执行，其它来源日程一律返回 false。
 */
export async function deleteYiguangSystemCalendarEvent(context: common.UIAbilityContext,
  calendarId: number, eventId: number): Promise<boolean> {
  if (!Number.isFinite(calendarId) || !Number.isFinite(eventId) || eventId <= 0 ||
    !isCalendarWritePermissionGranted(context)) {
    return false;
  }
  try {
    const manager: calendarManager.CalendarManager = calendarManager.getCalendarManager(context);
    const calendars: calendarManager.Calendar[] = await manager.getAllCalendars();
    const target: calendarManager.Calendar | undefined = calendars.find(
      (calendar: calendarManager.Calendar): boolean => calendar.id === calendarId);
    if (target === undefined) {
      return false;
    }
    const account: calendarManager.CalendarAccount = target.getAccount();
    if (account.name !== YIGUANG_CALENDAR_ACCOUNT_NAME) {
      return false;
    }
    await target.deleteEvent(eventId);
    return true;
  } catch (err) {
    console.info(`[SystemCalendar] delete event failed: ${JSON.stringify(err)}`);
    return false;
  }
}

/** 打开系统日程详情/编辑页；找不到对应账户或系统拒绝时返回 false。 */
export async function openSystemCalendarEvent(context: common.UIAbilityContext,
  calendarId: number, eventId: number): Promise<boolean> {
  try {
    const manager = calendarManager.getCalendarManager(context);
    const calendars: calendarManager.Calendar[] = await manager.getAllCalendars();
    const target: calendarManager.Calendar | undefined = calendars.find(
      (calendar: calendarManager.Calendar): boolean => calendar.id === calendarId);
    if (target === undefined) {
      return false;
    }
    await target.openEventEditPage(eventId);
    return true;
  } catch {
    return false;
  }
}
