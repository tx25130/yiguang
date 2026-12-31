import { Want } from '@kit.AbilityKit';

/**
 * 信件到达代理通知的点击跳转参数与 AppStorage 信号。
 * Reminder wantAgent.parameters 传入 target=time_mailbox；
 * EntryAbility 解析后递增 tick，Index 切到时光页，MinePage 切到信箱栏。
 */
export const REMINDER_ROUTE_TARGET_KEY: string = 'target';
export const REMINDER_ROUTE_TIME_MAILBOX: string = 'time_mailbox';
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

/** 通知 UI 层切换到「时光 → 信箱」（AppStorage tick 可跨 Ability/页面传递）。 */
export function notifyOpenTimeMailbox(): void {
  const current: number = AppStorage.get<number>(KEY_REMINDER_MAILBOX_NAV_TICK) ?? 0;
  AppStorage.setOrCreate<number>(KEY_REMINDER_MAILBOX_NAV_TICK, current + 1);
}
