import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';
export const KEY_WRITE_FAB_LEFT: string = 'mailboxWriteFabLeft';
export const KEY_WRITE_FAB_BOTTOM: string = 'mailboxWriteFabBottom';
export const WRITE_FAB_SIZE: number = 56;
export const WRITE_FAB_SIDE_INSET: number = 20;
export const WRITE_FAB_TOP_RESERVE: number = 56;

export interface MailboxWriteFabPosition {
  left?: number;
  bottom?: number;
}

/** 读取信箱写信按钮位置（preferences 持久化，缺省返回空对象走默认右下位置）。 */
export function loadMailboxWriteFabPosition(context: common.UIAbilityContext): MailboxWriteFabPosition {
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const rawLeft = pref.getSync(KEY_WRITE_FAB_LEFT, -1);
    const rawBottom = pref.getSync(KEY_WRITE_FAB_BOTTOM, -1);
    const left = typeof rawLeft === 'number' && Number.isFinite(rawLeft) && rawLeft >= 0
      ? rawLeft : undefined;
    const bottom = typeof rawBottom === 'number' && Number.isFinite(rawBottom) && rawBottom >= 0
      ? rawBottom : undefined;
    return { left, bottom };
  } catch {
    return {};
  }
}

/** 保存信箱写信按钮位置（拖动结束或智感握姿切换后调用）。 */
export function saveMailboxWriteFabPosition(context: common.UIAbilityContext, left: number, bottom: number): void {
  if (!Number.isFinite(left) || !Number.isFinite(bottom) || left < 0 || bottom < 0) return;
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_WRITE_FAB_LEFT, left);
    pref.putSync(KEY_WRITE_FAB_BOTTOM, bottom);
    pref.flush();
  } catch {
    // 位置持久化失败不影响当前会话拖动与点击。
  }
}
