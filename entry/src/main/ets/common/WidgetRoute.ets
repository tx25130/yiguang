import { Want } from '@kit.AbilityKit';

/** 桌面卡片 router 事件传递的目标参数。 */
export const WIDGET_ROUTE_TARGET_KEY: string = 'target';
/** 点击桌面卡片后跳转到时光页日历栏。 */
export const WIDGET_ROUTE_TIME_CALENDAR: string = 'time_calendar';
/** UI 层监听：递增表示收到一次打开时光页日历栏的请求。 */
export const KEY_WIDGET_NAV_TICK: string = 'widgetNavTick';
/** Index 已处理的 tick，避免组件重建时重复跳转。 */
export const KEY_WIDGET_TIME_HANDLED_TICK: string = 'widgetNavTimeHandledTick';
/** MinePage 已处理的 tick，避免组件重建时重复切栏。 */
export const KEY_WIDGET_CALENDAR_HANDLED_TICK: string = 'widgetNavCalendarHandledTick';

/** 解析 Want 参数是否为桌面卡片跳转时光日历请求。 */
export function isTimeCalendarWidgetTarget(parameters: Record<string, Object> | undefined): boolean {
  if (parameters === undefined) {
    return false;
  }
  return parameters[WIDGET_ROUTE_TARGET_KEY] === WIDGET_ROUTE_TIME_CALENDAR;
}

/** 判断本次启动/热启动的 Want 是否来自桌面卡片跳转时光日历。 */
export function isTimeCalendarWidgetWant(want: Want): boolean {
  return isTimeCalendarWidgetTarget(want.parameters);
}

/** 通知 UI 层切换到时光页日历栏（AppStorage tick 可跨 Ability/页面传递）。 */
export function notifyOpenTimeCalendar(): void {
  const current: number = AppStorage.get<number>(KEY_WIDGET_NAV_TICK) ?? 0;
  AppStorage.setOrCreate<number>(KEY_WIDGET_NAV_TICK, current + 1);
}
