# 代理提醒（Agent-powered Reminder）

- 适用版本：API 26.0.0
- 快照日期：2026-12-25
- 来源URL：https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/agent-powered-reminder
- 适用模块：entry（时光 · 信箱待开启信件抵达通知）

## 摘要

应用在后台发布系统级定时提醒（倒计时、日历、闹钟），到达设定时间由系统弹出通知，无需应用进程存活或服务端推送。

## 关键接口 / 属性

```ts
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';

// 权限：ohos.permission.PUBLISH_AGENT_REMINDER（module.json5 requestPermissions）
// 系统通知开关：用户需先同意通知授权
await notificationManager.requestEnableNotification(context);
if (!notificationManager.isNotificationEnabledSync()) return; // 未开启则不发布

// 可选：添加提醒使用的通知渠道
await reminderAgentManager.addNotificationSlot({
  notificationType: notificationManager.SlotType.SERVICE_INFORMATION
});

const req: reminderAgentManager.ReminderRequestCalendar = {
  reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
  dateTime: { year, month, day, hour, minute, second },
  title: '信件已抵达',
  content: '你封存的信件已到开启时间，点击查看',
  wantAgent: { pkgName: bundleName, abilityName: abilityName },
  actionButton: [{
    title: '知道了',
    type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE
  }],
  ringDuration: 0,
  notificationId,
  slotType: notificationManager.SlotType.SERVICE_INFORMATION,
  groupId: 'letter:' + letterId
};
const reminderId: number = await reminderAgentManager.publishReminder(req);
const valid: reminderAgentManager.ReminderInfo[] = await reminderAgentManager.getAllValidReminders();
await reminderAgentManager.cancelReminder(reminderId);
```

## 最小示例

```ts
// 同步逻辑见 entry/src/main/ets/common/LetterReminder.ets：
// getAllValidReminders() 读取本应用有效提醒 -> 按 groupId('letter:'+id) 与 arriveAt 比对
// -> cancelReminder() 清理已删除/已抵达/时间不匹配的旧提醒 -> publishReminder() 补发缺失提醒。
```

## 与项目的关系

- `entry/src/main/ets/common/LetterReminder.ets`：待开启信件（`status === 'waiting' && arriveAt > now`）与代理提醒对齐；`groupId` 绑定信件、`notificationId` 由信件 id 哈希得到，避免重复注册。
- `entry/src/main/ets/pages/MinePage.ets`：`reload()` 校准提醒；`persist()` 在保存/删除/封存待开启信件后触发校准，新封存待开启信件时请求通知授权。
- `entry/src/main/module.json5`：声明 `ohos.permission.PUBLISH_AGENT_REMINDER`。
- `entry/src/main/resources/base/element/string.json`：`letter_reminder_title` / `letter_reminder_content` / `letter_reminder_close`。

## 注意 / 版本差异

- 发布提醒需同时满足：声明 `ohos.permission.PUBLISH_AGENT_REMINDER`、用户已允许应用通知、AGC 项目已申请并开通「代理提醒」开放能力权益（未开通时普通应用提醒配额为 0，`publishReminder` 可能返回 `1700002 - The number of reminders exceeds the limit.`，并可能需要在 AGC 重新生成/更新签名 Profile）。
- API 26.0.0 及以上单个普通应用有效/未过期提醒上限 64 个（API 25 及以下为 30 个）；全系统所有应用有效提醒总数上限 12000 个。
- 常见错误码：`201 Permission denied`、`1700001 Notification is not enabled`、`1700002` 超出限制、`1700003` 提醒不存在、`1700004` 包名不存在。
- `wantAgent` 仅声明拉起应用的包名与 Ability，未附加页面参数时点击通知默认打开应用入口；本项目未实现直达具体信件。
- 本项目工具链为 26.0.0；不引用 26.0.1 文档/接口变更。
