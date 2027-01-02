import { common } from '@kit.AbilityKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { AgentReminderTask, isAgentReminderEnabled } from './AgentReminder';
import { formatIsoDate, loadSelfCard, SelfCard } from './SelfCard';
import { getPaperRecommendations } from './TimePaper';
import { REMINDER_ROUTE_TIME_WRITE } from './ReminderRoute';

const GROUP_PREFIX: string = 'writing:';
const REMINDER_HOUR: number = 9;
const SEARCH_DAYS: number = 366;
const MAX_UPCOMING_DATES: number = 8;
// API 26 普通应用上限 64。给既有信件抵达提醒预留空间。
const TOTAL_WITH_HEADROOM: number = 56;

export interface WritingReminderDay {
  date: string;
  fireAt: number;
}

/** 扫描本地日历日期，一天只安排一次，不补发已经过了 09:00 的提醒。 */
export function planWritingReminderDays(card: SelfCard, now: Date): WritingReminderDay[] {
  const result: WritingReminderDay[] = [];
  let upcoming: number = 0;
  if (!Number.isFinite(now.getTime()) || (card.birthday.length === 0 && card.events.length === 0)) {
    return result;
  }
  for (let offset: number = 0; offset < SEARCH_DAYS && upcoming < MAX_UPCOMING_DATES; offset++) {
    const day: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset, REMINDER_HOUR);
    if (getPaperRecommendations(card, day, false).length === 0) {
      continue;
    }
    const date: string = formatIsoDate(day.getFullYear(), day.getMonth() + 1, day.getDate());
    const fireAt: number = day.getTime();
    result.push({ date, fireAt });
    if (fireAt > now.getTime()) {
      upcoming++;
    }
  }
  return result;
}

export function buildWritingReminderRequest(context: common.UIAbilityContext,
  target: WritingReminderDay): reminderAgentManager.ReminderRequestCalendar {
  const time: Date = new Date(target.fireAt);
  return {
    reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
    dateTime: {
      year: time.getFullYear(),
      month: time.getMonth() + 1,
      day: time.getDate(),
      hour: time.getHours(),
      minute: time.getMinutes(),
      second: time.getSeconds()
    },
    wantAgent: {
      pkgName: context.abilityInfo.bundleName,
      abilityName: context.abilityInfo.name,
      parameters: { target: REMINDER_ROUTE_TIME_WRITE, recommendationDate: target.date }
    },
    title: context.resourceManager.getStringSync($r('app.string.writing_reminder_title').id),
    content: context.resourceManager.getStringSync($r('app.string.writing_reminder_content').id),
    ringDuration: 0,
    slotType: notificationManager.SlotType.SERVICE_INFORMATION,
    groupId: GROUP_PREFIX + target.date,
    notificationId: 2000000000 + Number(target.date.replace(/-/g, ''))
  };
}

function isWritingReminder(request: reminderAgentManager.ReminderRequest): boolean {
  return typeof request.groupId === 'string' && request.groupId.startsWith(GROUP_PREFIX);
}

function matchesTime(request: reminderAgentManager.ReminderRequest, target: WritingReminderDay): boolean {
  if (request.reminderType !== reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR) {
    return false;
  }
  const dateTime = (request as reminderAgentManager.ReminderRequestCalendar).dateTime;
  return dateTime !== undefined && new Date(dateTime.year, dateTime.month - 1, dateTime.day,
    dateTime.hour, dateTime.minute, dateTime.second ?? 0).getTime() === target.fireAt;
}

async function syncWritingRemindersNow(context: common.UIAbilityContext, requestPermission: boolean): Promise<void> {
  let enabled: boolean = isAgentReminderEnabled(context);
  const now: Date = new Date();
  let targets: WritingReminderDay[] = enabled ? planWritingReminderDays(loadSelfCard(context), now) : [];
  if (enabled && requestPermission && targets.some((target: WritingReminderDay): boolean => target.fireAt > now.getTime())
    && !notificationManager.isNotificationEnabledSync()) {
    await notificationManager.requestEnableNotification(context).catch((): void => {});
    enabled = isAgentReminderEnabled(context);
    targets = enabled ? planWritingReminderDays(loadSelfCard(context), now) : [];
  }

  const existing: reminderAgentManager.ReminderInfo[] = await reminderAgentManager.getAllValidReminders();
  const otherCount: number = existing.filter((info: reminderAgentManager.ReminderInfo): boolean =>
    !isWritingReminder(info.reminderReq)).length;
  let remaining: number = Math.max(0, TOTAL_WITH_HEADROOM - otherCount);
  const desired: Map<string, WritingReminderDay> = new Map<string, WritingReminderDay>();
  for (const target of targets) {
    // 今日已经响过的提醒保留到日期变化或用户关闭总开关，不再重新发布。
    if (target.fireAt <= now.getTime() || remaining-- > 0) {
      desired.set(GROUP_PREFIX + target.date, target);
    }
  }

  const scheduled: Set<string> = new Set<string>();
  for (const info of existing) {
    if (!isWritingReminder(info.reminderReq)) {
      continue;
    }
    const key: string = info.reminderReq.groupId ?? '';
    const target: WritingReminderDay | undefined = desired.get(key);
    if (target !== undefined && matchesTime(info.reminderReq, target) && !scheduled.has(key)) {
      scheduled.add(key);
    } else {
      await reminderAgentManager.cancelReminder(info.reminderId).catch((): void => {});
    }
  }
  if (!enabled || !notificationManager.isNotificationEnabledSync() ||
    !Array.from(desired.values()).some((target: WritingReminderDay): boolean =>
      target.fireAt > Date.now() && !scheduled.has(GROUP_PREFIX + target.date))) {
    return;
  }
  await reminderAgentManager.addNotificationSlot({
    notificationType: notificationManager.SlotType.SERVICE_INFORMATION
  }).catch((): void => {});
  for (const target of desired.values()) {
    if (!isAgentReminderEnabled(context)) {
      return;
    }
    if (target.fireAt > Date.now() && !scheduled.has(GROUP_PREFIX + target.date)) {
      try {
        await reminderAgentManager.publishReminder(buildWritingReminderRequest(context, target));
        console.info('[WritingReminder] scheduled ' + target.date);
      } catch (err) {
        console.error('[WritingReminder] publish failed: ' + JSON.stringify(err));
      }
    }
  }
}

let syncQueue: Promise<void> = Promise.resolve();

export function syncWritingRecommendationReminders(context: common.UIAbilityContext,
  requestPermission: boolean = false): Promise<void> {
  syncQueue = syncQueue.then((): Promise<void> => syncWritingRemindersNow(context, requestPermission))
    .catch((err: Error): void => {
      console.error('[WritingReminder] sync failed: ' + JSON.stringify(err));
    });
  return syncQueue;
}

class WritingRecommendationReminderTask implements AgentReminderTask {
  key: string = 'writing-recommendation';

  sync(context: common.UIAbilityContext, _enabled: boolean, requestPermission: boolean): Promise<void> {
    return syncWritingRecommendationReminders(context, requestPermission);
  }
}

export const writingRecommendationReminderTask: AgentReminderTask = new WritingRecommendationReminderTask();
