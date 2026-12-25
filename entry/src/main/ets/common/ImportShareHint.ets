import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';
export const KEY_HOME_IMPORT_SHARE_HINT_SHOWN: string = 'homeImportShareHintShown';

/**
 * 首页首次点击「导入」时的分享导入提示是否已展示过。
 * 缺省/非法按未展示处理；存储读取异常时按已展示处理，避免异常状态下反复阻断导入。
 */
export function isHomeImportShareHintShown(context: common.UIAbilityContext): boolean {
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored: preferences.ValueType = pref.getSync(KEY_HOME_IMPORT_SHARE_HINT_SHOWN, false);
    return typeof stored === 'boolean' && stored;
  } catch {
    return true;
  }
}

/** 记录首页分享导入提示已展示（复用 my_app_settings，不新增存储文件/权限）。 */
export function markHomeImportShareHintShown(context: common.UIAbilityContext): void {
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_HOME_IMPORT_SHARE_HINT_SHOWN, true);
    pref.flush();
  } catch {
    // 存储失败不影响导入；下次启动后会再次提示。
  }
}
