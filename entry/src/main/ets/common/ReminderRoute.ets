import { Want } from '@kit.AbilityKit';
import { formatIsoDate, parseSolarDate } from './SelfCard';

/**
 * 信件到达代理通知的点击跳转参数与 AppStorage 信号。
 * Reminder wantAgent.parameters 传入 target=time_mailbox；
 * EntryAbility 解析后递增 tick，Index 切到时光页，MinePage 切到信箱栏。
 */
export const REMINDER_ROUTE_TARGET_KEY: string = 'target';
export const REMINDER_ROUTE_TIME_MAILBOX: string = 'time_mailbox';
export const REMINDER_ROUTE_TIME_WRITE: string = 'time_write_recommendation';
export const REMINDER_ROUTE_DATE_KEY: string = 'recommendationDate';
export const REMINDER_ROUTE_RECOMMENDATION_KEY: string = 'recommendationId';
const KEY_PENDING_WRITING_REMINDER_DATE: string = 'pendingWritingReminderDate';
const KEY_PENDING_WRITING_REMINDER_RECOMMENDATION: string = 'pendingWritingReminderRecommendationId';
export const KEY_REMINDER_MAILBOX_NAV_TICK: string = 'reminderMailboxNavTick';
/** Index 已处理的 tick，避免组件重建时重复切页签。 */
export const KEY_REMINDER_TIME_HANDLED_TICK: string = 'reminderTimeHandledTick';
/** MinePage 已处理的 tick，避免组件重建时重复切栏。 */
export const KEY_REMINDER_MAILBOX_HANDLED_TICK: string = 'reminderMailboxHandledTick';

/** 解析 Want 参数是否为代理通知跳转时光信箱请求。 */
export function isTimeMailboxReminderTarget(parameters: Record<string, Object> | undefined): boolean {
  return parameters !== undefined &&
    parameters[REMINDER_ROUTE_TARGET_KEY] === REMINDER_ROUTE_TIME_MAILBOX;
}

/** 判断本次启动/热启动 Want 是否来自信件到达代理通知点击。 */
export function isTimeMailboxReminderWant(want: Want): boolean {
  return isTimeMailboxReminderTarget(want.parameters);
}

/** 日期来自通知参数。仅接受可用的本地公历日期，写信主题在应用内重新计算。 */
export function writingReminderDate(parameters: Record<string, Object> | undefined): string {
  if (parameters === undefined || parameters[REMINDER_ROUTE_TARGET_KEY] !== REMINDER_ROUTE_TIME_WRITE) {
    return '';
  }
  const value = parameters[REMINDER_ROUTE_DATE_KEY];
  if (typeof value !== 'string') {
    return '';
  }
  const date = parseSolarDate(value);
  return date !== null && formatIsoDate(date.year, date.month, date.day) === value ? value : '';
}

/** 补录通知携带的推荐 id；缺省或非法时为空串，页面回退到当天第一条推荐。 */
export function writingReminderRecommendationId(parameters: Record<string, Object> | undefined): string {
  if (parameters === undefined || parameters[REMINDER_ROUTE_TARGET_KEY] !== REMINDER_ROUTE_TIME_WRITE) {
    return '';
  }
  const value = parameters[REMINDER_ROUTE_RECOMMENDATION_KEY];
  return typeof value === 'string' ? value : '';
}

export function notifyOpenWritingReminder(date: string, recommendationId: string = ''): void {
  AppStorage.setOrCreate<string>(KEY_PENDING_WRITING_REMINDER_DATE, date);
  AppStorage.setOrCreate<string>(KEY_PENDING_WRITING_REMINDER_RECOMMENDATION, recommendationId);
  notifyOpenTimeMailbox();
}

export function pendingWritingReminderDate(): string {
  return AppStorage.get<string>(KEY_PENDING_WRITING_REMINDER_DATE) ?? '';
}

export function pendingWritingReminderRecommendationId(): string {
  return AppStorage.get<string>(KEY_PENDING_WRITING_REMINDER_RECOMMENDATION) ?? '';
}

export function clearWritingReminderDate(date: string): void {
  if (pendingWritingReminderDate() === date) {
    AppStorage.setOrCreate<string>(KEY_PENDING_WRITING_REMINDER_DATE, '');
    AppStorage.setOrCreate<string>(KEY_PENDING_WRITING_REMINDER_RECOMMENDATION, '');
  }
}

/** 通知 UI 层切换到「时光 → 信箱」（AppStorage tick 可跨 Ability/页面传递）。 */
export function notifyOpenTimeMailbox(): void {
  const current: number = AppStorage.get<number>(KEY_REMINDER_MAILBOX_NAV_TICK) ?? 0;
  AppStorage.setOrCreate<number>(KEY_REMINDER_MAILBOX_NAV_TICK, current + 1);
}
