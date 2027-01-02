import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { AgentReminderTask, isAgentReminderEnabled } from './AgentReminder';
import { formatIsoDate, loadSelfCard, normalizeSelfCard, SelfCard, SelfEvent } from './SelfCard';
import { getPaperRecommendations, TimePaperRecommendation } from './TimePaper';
import { REMINDER_ROUTE_TIME_WRITE } from './ReminderRoute';

const GROUP_PREFIX: string = 'writing:';
const BACKFILL_GROUP_PREFIX: string = 'writing-backfill:';
const REMINDER_HOUR: number = 9;
const SEARCH_DAYS: number = 366;
const MAX_UPCOMING_DATES: number = 8;
// API 26 普通应用上限 64。给既有信件抵达提醒预留空间。
const TOTAL_WITH_HEADROOM: number = 56;
const PREF_NAME: string = 'my_app_settings';
const KEY_BACKFILL_NOTIFIED_EVENTS: string = 'writingBackfillNotifiedEvents';
const BACKFILL_NOTIFICATION_DELAY_SECONDS: number = 300;

export interface WritingReminderDay {
  date: string;
  fireAt: number;
}

export interface WritingBackfillReminder {
  eventId: string;
  date: string;
  recommendationId: string;
  title: Resource;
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

/** 当天每个补录事件（recordedOn 为本地今天）各生成一条立即通知任务。 */
export function planBackfillWritingReminders(card: SelfCard, now: Date): WritingBackfillReminder[] {
  const result: WritingBackfillReminder[] = [];
  if (!Number.isFinite(now.getTime())) {
    return result;
  }
  const dateKey: string = formatIsoDate(now.getFullYear(), now.getMonth() + 1, now.getDate());
  const safeCard: SelfCard = normalizeSelfCard(card);
  const backfilled: SelfEvent[] = safeCard.events.filter((event: SelfEvent): boolean =>
    event.recordedOn === dateKey);
  if (backfilled.length === 0) {
    return result;
  }
  const recommendations: TimePaperRecommendation[] = getPaperRecommendations(safeCard, now, true);
  for (const event of backfilled) {
    const prefix: string = 'event:' + event.id + ':';
    const recommendation: TimePaperRecommendation | undefined = recommendations.find(
      (item: TimePaperRecommendation): boolean => item.id.startsWith(prefix));
    if (recommendation === undefined) {
      continue;
    }
    result.push({
      eventId: event.id,
      date: dateKey,
      recommendationId: recommendation.id,
      title: recommendation.title
    });
  }
  return result;
}

function backfillToken(date: string, eventId: string): string {
  return date + '|' + eventId;
}

function backfillGroupId(date: string, eventId: string): string {
  return BACKFILL_GROUP_PREFIX + date + ':' + eventId;
}

function backfillNotificationId(date: string, eventId: string): number {
  const key: string = backfillToken(date, eventId);
  let hash: number = 0;
  for (let i: number = 0; i < key.length; i++) {
    hash = (hash * 31 + key.charCodeAt(i)) & 0x7fffffff;
  }
  return 1800000000 + (hash % 100000000);
}

function readBackfillNotifiedTokens(context: common.UIAbilityContext): string[] {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const raw: preferences.ValueType = pref.getSync(KEY_BACKFILL_NOTIFIED_EVENTS, '');
    if (typeof raw !== 'string' || raw.trim().length === 0) {
      return [];
    }
    const parsed: string[] = JSON.parse(raw) as string[];
    if (!Array.isArray(parsed)) {
      return [];
    }
    return parsed.filter((item: string): boolean => typeof item === 'string' && item.length > 0);
  } catch {
    return [];
  }
}

function saveBackfillNotifiedTokens(context: common.UIAbilityContext, tokens: string[]): void {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_BACKFILL_NOTIFIED_EVENTS, JSON.stringify(tokens));
    pref.flushSync();
  } catch {
    // 标记写入失败只影响去重，不阻断通知发布。
  }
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

/** 补录通知使用短时倒计时提醒（短时日历请求会报 Parameter error），每个事件独立分组与通知 id。 */
function buildBackfillWritingReminderRequest(context: common.UIAbilityContext,
  item: WritingBackfillReminder): reminderAgentManager.ReminderRequestTimer {
  const titleText: string = context.resourceManager.getStringSync(item.title.id);
  const content: string = titleText.length > 0 ?
    context.resourceManager.getStringSync($r('app.string.writing_reminder_backfill_content').id, titleText) :
    context.resourceManager.getStringSync($r('app.string.writing_reminder_content').id);
  return {
    reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_TIMER,
    triggerTimeInSeconds: BACKFILL_NOTIFICATION_DELAY_SECONDS,
    wantAgent: {
      pkgName: context.abilityInfo.bundleName,
      abilityName: context.abilityInfo.name,
      parameters: {
        target: REMINDER_ROUTE_TIME_WRITE,
        recommendationDate: item.date,
        recommendationId: item.recommendationId
      }
    },
    title: context.resourceManager.getStringSync($r('app.string.writing_reminder_title').id),
    content: content,
    ringDuration: 0,
    slotType: notificationManager.SlotType.SERVICE_INFORMATION,
    groupId: backfillGroupId(item.date, item.eventId),
    notificationId: backfillNotificationId(item.date, item.eventId)
  };
}

function isWritingReminder(request: reminderAgentManager.ReminderRequest): boolean {
  return typeof request.groupId === 'string' &&
    (request.groupId.startsWith(GROUP_PREFIX) || request.groupId.startsWith(BACKFILL_GROUP_PREFIX));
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
  const nowTime: number = now.getTime();
  const todayKey: string = formatIsoDate(now.getFullYear(), now.getMonth() + 1, now.getDate());
  let card: SelfCard = loadSelfCard(context);
  let targets: WritingReminderDay[] = enabled ? planWritingReminderDays(card, now) : [];
  let backfills: WritingBackfillReminder[] = enabled ? planBackfillWritingReminders(card, now) : [];
  let notified: string[] = readBackfillNotifiedTokens(context)
    .filter((token: string): boolean => token.startsWith(todayKey + '|'));
  if (enabled && requestPermission &&
    (targets.some((target: WritingReminderDay): boolean => target.fireAt > nowTime) ||
      backfills.some((item: WritingBackfillReminder): boolean =>
        !notified.includes(backfillToken(todayKey, item.eventId)))) &&
    !notificationManager.isNotificationEnabledSync()) {
    await notificationManager.requestEnableNotification(context).catch((): void => {});
    enabled = isAgentReminderEnabled(context);
    card = loadSelfCard(context);
    targets = enabled ? planWritingReminderDays(card, now) : [];
    backfills = enabled ? planBackfillWritingReminders(card, now) : [];
    notified = readBackfillNotifiedTokens(context)
      .filter((token: string): boolean => token.startsWith(todayKey + '|'));
  }

  // 补录当天用事件级立即倒计时通知替代当日 09:00 日历提醒，避免同一天发两条。
  if (backfills.length > 0) {
    targets = targets.filter((target: WritingReminderDay): boolean => target.date !== todayKey);
  }
  const pendingBackfills: WritingBackfillReminder[] = backfills.filter(
    (item: WritingBackfillReminder): boolean => !notified.includes(backfillToken(todayKey, item.eventId)));
  const preservedBackfillGroups: Set<string> = new Set<string>();
  for (const item of backfills) {
    if (notified.includes(backfillToken(todayKey, item.eventId))) {
      preservedBackfillGroups.add(backfillGroupId(todayKey, item.eventId));
    }
  }

  const existing: reminderAgentManager.ReminderInfo[] = await reminderAgentManager.getAllValidReminders();
  const otherCount: number = existing.filter((info: reminderAgentManager.ReminderInfo): boolean =>
    !isWritingReminder(info.reminderReq)).length;
  let remaining: number = Math.max(0, TOTAL_WITH_HEADROOM - otherCount);
  const desired: Map<string, WritingReminderDay> = new Map<string, WritingReminderDay>();
  for (const target of targets) {
    // 今日已经响过的提醒保留到日期变化或用户关闭总开关，不再重新发布。
    if (target.fireAt <= nowTime || remaining-- > 0) {
      desired.set(GROUP_PREFIX + target.date, target);
    }
  }

  const scheduled: Set<string> = new Set<string>();
  for (const info of existing) {
    if (!isWritingReminder(info.reminderReq)) {
      continue;
    }
    const key: string = info.reminderReq.groupId ?? '';
    if (key.startsWith(BACKFILL_GROUP_PREFIX)) {
      if (preservedBackfillGroups.has(key) && !scheduled.has(key)) {
        scheduled.add(key);
      } else {
        await reminderAgentManager.cancelReminder(info.reminderId).catch((): void => {});
      }
      continue;
    }
    const target: WritingReminderDay | undefined = desired.get(key);
    if (target !== undefined && matchesTime(info.reminderReq, target) && !scheduled.has(key)) {
      scheduled.add(key);
    } else {
      await reminderAgentManager.cancelReminder(info.reminderId).catch((): void => {});
    }
  }
  if (!enabled || !notificationManager.isNotificationEnabledSync()) {
    return;
  }
  const needCalendarPublish: boolean = Array.from(desired.values()).some((target: WritingReminderDay): boolean =>
    target.fireAt > nowTime && !scheduled.has(GROUP_PREFIX + target.date));
  const needBackfillPublish: boolean = pendingBackfills.length > 0 && remaining > 0;
  if (!needCalendarPublish && !needBackfillPublish) {
    return;
  }
  await reminderAgentManager.addNotificationSlot({
    notificationType: notificationManager.SlotType.SERVICE_INFORMATION
  }).catch((): void => {});
  for (const target of desired.values()) {
    if (!isAgentReminderEnabled(context)) {
      return;
    }
    if (target.fireAt > nowTime && !scheduled.has(GROUP_PREFIX + target.date)) {
      try {
        await reminderAgentManager.publishReminder(buildWritingReminderRequest(context, target));
        console.info('[WritingReminder] scheduled ' + target.date);
      } catch (err) {
        console.error('[WritingReminder] publish failed: ' + JSON.stringify(err));
      }
    }
  }
  const newlyNotified: string[] = [];
  for (const item of pendingBackfills) {
    if (!isAgentReminderEnabled(context) || remaining <= 0) {
      break;
    }
    remaining--;
    try {
      await reminderAgentManager.publishReminder(buildBackfillWritingReminderRequest(context, item));
      newlyNotified.push(backfillToken(todayKey, item.eventId));
      console.info('[WritingReminder] backfill notified ' + item.recommendationId);
    } catch (err) {
      console.error('[WritingReminder] backfill publish failed: ' + JSON.stringify(err));
    }
  }
  if (newlyNotified.length > 0) {
    saveBackfillNotifiedTokens(context, notified.concat(newlyNotified));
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

export const writingRecommendationReminderTask: WritingRecommendationReminderTask =
  new WritingRecommendationReminderTask();
