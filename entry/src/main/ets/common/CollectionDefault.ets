import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';

export const KEY_COLLECTION_DEFAULT_TAB: string = 'collectionDefaultTab';
export const COLLECTION_TAB_LETTERS: string = 'letters';
export const COLLECTION_TAB_FOOTPRINTS: string = 'footprints';
/** 收藏页默认视图：默认为「足迹」。 */
export const DEFAULT_COLLECTION_TAB: string = COLLECTION_TAB_FOOTPRINTS;

/** 规范化收藏页默认视图；非法值回退为足迹。 */
export function normalizeCollectionDefaultTab(value: string): string {
  return value === COLLECTION_TAB_LETTERS ? COLLECTION_TAB_LETTERS : COLLECTION_TAB_FOOTPRINTS;
}

/** 保存收藏页默认视图并同步 AppStorage。 */
export function saveCollectionDefaultTab(context: common.UIAbilityContext, value: string): string {
  const stored: string = normalizeCollectionDefaultTab(value);
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_COLLECTION_DEFAULT_TAB, stored);
    pref.flush();
  } catch {
    // 存储失败仍同步 AppStorage，保证本次会话生效。
  }
  AppStorage.setOrCreate(KEY_COLLECTION_DEFAULT_TAB, stored);
  return stored;
}

/** 启动时加载收藏页默认视图（缺省/非法回退足迹）。 */
export function loadCollectionDefaultTab(context: common.UIAbilityContext): string {
  let value: string = DEFAULT_COLLECTION_TAB;
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored: preferences.ValueType = pref.getSync(KEY_COLLECTION_DEFAULT_TAB, DEFAULT_COLLECTION_TAB);
    value = typeof stored === 'string' ? normalizeCollectionDefaultTab(stored) : DEFAULT_COLLECTION_TAB;
  } catch {
    value = DEFAULT_COLLECTION_TAB;
  }
  AppStorage.setOrCreate(KEY_COLLECTION_DEFAULT_TAB, value);
  return value;
}
