import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';

export const KEY_SHOW_DISCOVER_TAB: string = 'showDiscoverTab';
// 默认关闭：底部导航栏默认不显示发现页。
export const DEFAULT_SHOW_DISCOVER_TAB: boolean = false;

/**
 * 保存「底部导航栏显示发现页」开关。
 * @param context UIAbilityContext
 * @param value true 显示发现页签；false 隐藏
 */
export function saveShowDiscoverTabSetting(context: common.UIAbilityContext, value: boolean): void {
  const stored: boolean = value;
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_SHOW_DISCOVER_TAB, stored);
    pref.flush();
  } catch {
    // 存储失败仍同步 AppStorage，保证本次会话生效。
  }
  AppStorage.setOrCreate(KEY_SHOW_DISCOVER_TAB, stored);
}

/**
 * 加载「底部导航栏显示发现页」开关（启动时调用，同步 AppStorage 供 Index 读取）。
 * @param context UIAbilityContext
 * @returns 开关值，缺省/非法时回退 false
 */
export function loadShowDiscoverTabSetting(context: common.UIAbilityContext): boolean {
  let value: boolean = DEFAULT_SHOW_DISCOVER_TAB;
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored: preferences.ValueType = pref.getSync(KEY_SHOW_DISCOVER_TAB, DEFAULT_SHOW_DISCOVER_TAB);
    value = typeof stored === 'boolean' ? stored : DEFAULT_SHOW_DISCOVER_TAB;
  } catch {
    value = DEFAULT_SHOW_DISCOVER_TAB;
  }
  AppStorage.setOrCreate(KEY_SHOW_DISCOVER_TAB, value);
  return value;
}
