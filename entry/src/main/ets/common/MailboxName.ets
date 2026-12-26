import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';

export const KEY_MAILBOX_NAME: string = 'mailboxName';
export const MAILBOX_NAME_MAX_LENGTH: number = 20;

/** 规范化邮箱名称：去首尾空白、限制长度；留空返回空串，由界面回退默认名称资源。 */
export function normalizeMailboxName(raw: string): string {
  const trimmed: string = raw.trim();
  if (trimmed.length === 0) {
    return '';
  }
  return trimmed.length > MAILBOX_NAME_MAX_LENGTH ? trimmed.slice(0, MAILBOX_NAME_MAX_LENGTH) : trimmed;
}

/** 保存邮箱名称；留空即恢复默认名称（不写入空字符串）。 */
export function saveMailboxNameSetting(context: common.UIAbilityContext, value: string): string {
  const stored: string = normalizeMailboxName(value);
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    if (stored.length > 0) {
      pref.putSync(KEY_MAILBOX_NAME, stored);
    } else {
      pref.deleteSync(KEY_MAILBOX_NAME);
    }
    pref.flush();
  } catch {
    // 存储失败仍同步 AppStorage，保证本次会话生效。
  }
  AppStorage.setOrCreate(KEY_MAILBOX_NAME, stored);
  return stored;
}

/** 启动时加载邮箱名称（空串表示使用默认名称资源）。 */
export function loadMailboxNameSetting(context: common.UIAbilityContext): string {
  let value: string = '';
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored: preferences.ValueType = pref.getSync(KEY_MAILBOX_NAME, '');
    value = typeof stored === 'string' ? normalizeMailboxName(stored) : '';
  } catch {
    value = '';
  }
  AppStorage.setOrCreate(KEY_MAILBOX_NAME, value);
  return value;
}
