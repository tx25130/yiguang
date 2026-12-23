import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';
export const KEY_FIRST_LAUNCH_GUIDE_SHOWN: string = 'firstLaunchGuideShown';

/**
 * 首次启动引导页是否已展示过（读取现有 my_app_settings 的 firstLaunchGuideShown 标记）。
 * 缺省/非法按未展示处理；存储读取异常时按已展示处理，避免每次启动都卡在引导页。
 */
export function isFirstLaunchGuideShown(context: common.UIAbilityContext): boolean {
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored: preferences.ValueType = pref.getSync(KEY_FIRST_LAUNCH_GUIDE_SHOWN, false);
    return typeof stored === 'boolean' && stored;
  } catch {
    return true;
  }
}

/** 记录首次启动引导页已展示（复用现有 my_app_settings，不新增存储文件/权限）。 */
export function markFirstLaunchGuideShown(context: common.UIAbilityContext): void {
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_FIRST_LAUNCH_GUIDE_SHOWN, true);
    pref.flush();
  } catch {
    // 存储失败不影响进入首页；下次启动会再次显示引导页。
  }
}
