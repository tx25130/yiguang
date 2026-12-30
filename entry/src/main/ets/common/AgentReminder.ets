import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';

export const KEY_AGENT_REMINDER_ENABLED: string = 'agentReminderEnabled';
export const DEFAULT_AGENT_REMINDER_ENABLED: boolean = true;

/** 代理提醒功能适配接口：后续功能需接入系统代理提醒时实现并注册该接口，由总开关统一驱动。 */
export interface AgentReminderTask {
  /** 任务唯一标识（重复注册时覆盖旧实现）。 */
  key: string;
  /**
   * 按总开关状态同步本功能的系统代理提醒。
   * enabled=false 时应取消本功能已发布的提醒；requestPermission 仅在开启时用于请求通知授权。
   */
  sync(context: common.UIAbilityContext, enabled: boolean, requestPermission: boolean): Promise<void>;
}

const agentReminderTasks: Map<string, AgentReminderTask> = new Map<string, AgentReminderTask>();

/** 注册代理提醒任务，供设置页总开关与后续功能统一调度。 */
export function registerAgentReminderTask(task: AgentReminderTask): void {
  agentReminderTasks.set(task.key, task);
}

/** 注销代理提醒任务（例如功能下线或测试清理）。 */
export function unregisterAgentReminderTask(key: string): void {
  agentReminderTasks.delete(key);
}

/** 加载「代理提醒」总开关（启动时调用，同时同步到 AppStorage 供界面读取）。 */
export function loadAgentReminderSetting(context: common.UIAbilityContext): boolean {
  let value: boolean = DEFAULT_AGENT_REMINDER_ENABLED;
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored: preferences.ValueType = pref.getSync(KEY_AGENT_REMINDER_ENABLED, DEFAULT_AGENT_REMINDER_ENABLED);
    value = typeof stored === 'boolean' ? stored : DEFAULT_AGENT_REMINDER_ENABLED;
  } catch {
    value = DEFAULT_AGENT_REMINDER_ENABLED;
  }
  AppStorage.setOrCreate<boolean>(KEY_AGENT_REMINDER_ENABLED, value);
  return value;
}

/** 保存「代理提醒」总开关；存储失败仍同步 AppStorage，保证本次会话生效。 */
export function saveAgentReminderSetting(context: common.UIAbilityContext, value: boolean): boolean {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_AGENT_REMINDER_ENABLED, value);
    pref.flush();
  } catch {
    // 存储失败仍同步 AppStorage，保证本次会话生效。
  }
  AppStorage.setOrCreate<boolean>(KEY_AGENT_REMINDER_ENABLED, value);
  return value;
}

/** 读取「代理提醒」总开关当前值；未加载时回退本地偏好或默认开启。 */
export function isAgentReminderEnabled(context: common.UIAbilityContext): boolean {
  const cached: boolean | undefined = AppStorage.get<boolean>(KEY_AGENT_REMINDER_ENABLED);
  if (typeof cached === 'boolean') {
    return cached;
  }
  return loadAgentReminderSetting(context);
}

/** 按总开关同步全部已注册的代理提醒任务；单个任务失败不影响其它任务。 */
export async function syncAgentReminders(context: common.UIAbilityContext,
  requestPermission: boolean = false): Promise<void> {
  const enabled: boolean = isAgentReminderEnabled(context);
  const tasks: AgentReminderTask[] = Array.from(agentReminderTasks.values());
  for (const task of tasks) {
    try {
      await task.sync(context, enabled, requestPermission);
    } catch (err) {
      console.error(`[AgentReminder] task ${task.key} sync failed: ${JSON.stringify(err)}`);
    }
  }
}
