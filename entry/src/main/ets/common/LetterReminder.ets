import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { common } from '@kit.AbilityKit';
import { TimeLetter, loadLetters } from './TimeLetter';
import { AgentReminderTask, isAgentReminderEnabled } from './AgentReminder';

const LETTER_REMINDER_GROUP_PREFIX: string = 'letter:';

let reminderSync: Promise<void> = Promise.resolve();

function reminderGroupId(letterId: string): string {
  return LETTER_REMINDER_GROUP_PREFIX + letterId;
}

/** 用信件 id 生成稳定的通知 id，避免同 id 提醒互相覆盖。 */
function reminderNotificationId(letterId: string): number {
  let hash = 0;
  for (let i = 0; i < letterId.length; i++) {
    hash = (hash * 31 + letterId.charCodeAt(i)) & 0x7fffffff;
  }
  return hash > 0 ? hash : 1;
}

function isLetterReminder(reminderReq: reminderAgentManager.ReminderRequest): boolean {
  return typeof reminderReq.groupId === 'string' &&
    reminderReq.groupId.startsWith(LETTER_REMINDER_GROUP_PREFIX);
}

function reminderMatches(reminderReq: reminderAgentManager.ReminderRequest, arriveAt: number): boolean {
  if (reminderReq.reminderType !== reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR) return false;
  const calendar = reminderReq as reminderAgentManager.ReminderRequestCalendar;
  const dateTime = calendar.dateTime;
  if (!dateTime) return false;
  const trigger = new Date(dateTime.year, dateTime.month - 1, dateTime.day, dateTime.hour,
    dateTime.minute, dateTime.second ?? 0).getTime();
  return Math.abs(trigger - arriveAt) < 1000;
}

function buildReminderRequest(context: common.UIAbilityContext,
  letter: TimeLetter): reminderAgentManager.ReminderRequestCalendar {
  const target = new Date(letter.arriveAt);
  return {
    reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
    dateTime: {
      year: target.getFullYear(),
      month: target.getMonth() + 1,
      day: target.getDate(),
      hour: target.getHours(),
      minute: target.getMinutes(),
      second: target.getSeconds()
    },
    actionButton: [{
      title: context.resourceManager.getStringSync($r('app.string.letter_reminder_close').id),
      type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE
    }],
    wantAgent: {
      pkgName: context.abilityInfo.bundleName,
      abilityName: context.abilityInfo.name
    },
    ringDuration: 0,
    title: context.resourceManager.getStringSync($r('app.string.letter_reminder_title').id),
    content: context.resourceManager.getStringSync($r('app.string.letter_reminder_content').id),
    notificationId: reminderNotificationId(letter.id),
    slotType: notificationManager.SlotType.SERVICE_INFORMATION,
    groupId: reminderGroupId(letter.id)
  };
}

async function ensureReminderSlot(): Promise<void> {
  try {
    await reminderAgentManager.addNotificationSlot({
      notificationType: notificationManager.SlotType.SERVICE_INFORMATION
    });
  } catch (err) {
    // 通知渠道已存在或系统不需要重复创建时忽略，继续发布提醒。
    console.info('[LetterReminder] addNotificationSlot skipped: ' + JSON.stringify(err));
  }
}

async function syncLetterRemindersNow(context: common.UIAbilityContext, letters: TimeLetter[],
  requestPermission: boolean): Promise<void> {
  const now = Date.now();
  const enabled: boolean = isAgentReminderEnabled(context);
  const targets: TimeLetter[] = enabled ? letters.filter((letter: TimeLetter): boolean =>
    letter.status === 'waiting' && Number.isFinite(letter.arriveAt) && letter.arriveAt > now) : [];

  if (enabled && !notificationManager.isNotificationEnabledSync()) {
    if (!requestPermission || targets.length === 0) return;
    try {
      await notificationManager.requestEnableNotification(context);
    } catch (err) {
      console.error('[LetterReminder] requestEnableNotification failed: ' + JSON.stringify(err));
      return;
    }
    if (!notificationManager.isNotificationEnabledSync()) return;
  }

  let existing: reminderAgentManager.ReminderInfo[];
  try {
    existing = await reminderAgentManager.getAllValidReminders();
  } catch (err) {
    console.error('[LetterReminder] getAllValidReminders failed: ' + JSON.stringify(err));
    return;
  }

  const targetById: Map<string, TimeLetter> = new Map<string, TimeLetter>();
  for (const letter of targets) {
    targetById.set(reminderGroupId(letter.id), letter);
  }

  const scheduledGroups: Set<string> = new Set<string>();
  for (const info of existing) {
    if (!isLetterReminder(info.reminderReq)) continue;
    const groupId = info.reminderReq.groupId as string;
    const target = targetById.get(groupId);
    if (target !== undefined && !scheduledGroups.has(groupId) &&
      reminderMatches(info.reminderReq, target.arriveAt)) {
      scheduledGroups.add(groupId);
      continue;
    }
    try {
      await reminderAgentManager.cancelReminder(info.reminderId);
    } catch (err) {
      console.error('[LetterReminder] cancel stale reminder failed: ' + JSON.stringify(err));
    }
  }

  if (targets.length === 0) return;
  await ensureReminderSlot();
  for (const letter of targets) {
    const groupId = reminderGroupId(letter.id);
    if (scheduledGroups.has(groupId)) continue;
    try {
      const reminderId = await reminderAgentManager.publishReminder(buildReminderRequest(context, letter));
      console.info('[LetterReminder] published ' + letter.id + ' reminderId=' + reminderId);
    } catch (err) {
      console.error('[LetterReminder] publish failed for ' + letter.id + ': ' + JSON.stringify(err));
    }
  }
}

/** 将信箱内待开启信件的系统代理提醒与当前数据对齐；删除/已抵达信件的提醒会被取消。 */
export function syncLetterReminders(context: common.UIAbilityContext, letters: TimeLetter[],
  requestPermission: boolean = false): Promise<void> {
  const snapshot: TimeLetter[] = letters.map((letter: TimeLetter): TimeLetter => {
    const copy = JSON.parse(JSON.stringify(letter)) as TimeLetter;
    return copy;
  });
  reminderSync = reminderSync
    .then(() => syncLetterRemindersNow(context, snapshot, requestPermission))
    .catch((err: Error) => {
      console.error('[LetterReminder] sync failed: ' + JSON.stringify(err));
    });
  return reminderSync;
}

class LetterAgentReminderTask implements AgentReminderTask {
  key: string = 'letter-arrival';

  async sync(context: common.UIAbilityContext, enabled: boolean, requestPermission: boolean): Promise<void> {
    if (!enabled) {
      await syncLetterReminders(context, [], requestPermission);
      return;
    }
    try {
      const letters: TimeLetter[] = await loadLetters(context);
      await syncLetterReminders(context, letters, requestPermission);
    } catch (err) {
      console.error('[LetterReminder] load letters failed: ' + JSON.stringify(err));
    }
  }
}

/** 信件抵达提醒的代理提醒任务：接入总开关，关闭时取消全部信件提醒。 */
export const letterAgentReminderTask: AgentReminderTask = new LetterAgentReminderTask();
