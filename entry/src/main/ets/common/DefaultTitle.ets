import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';

export const KEY_DEFAULT_TITLE: string = 'defaultTitle';

// 默认地点：与首页历史默认（LOCATION_DIMENSION_INDEX）一致。
export const DEFAULT_TITLE_INDEX: number = 1;

export interface DefaultTitleOption {
  key: string;
  label: string;
  dimension: number;
}

/** 默认打开标题栏：3 档（时间/地点/主题），dimension 对应首页影像库维度索引。 */
export const DEFAULT_TITLE_OPTIONS: DefaultTitleOption[] = [
  { key: 'time', label: '时间', dimension: 0 },
  { key: 'place', label: '地点', dimension: 1 },
  { key: 'theme', label: '主题', dimension: 2 }
];

/** 非法或未知 key 时回退默认档（地点）。 */
export function isValidTitleKey(key: string): boolean {
  return DEFAULT_TITLE_OPTIONS.some((option: DefaultTitleOption): boolean => option.key === key);
}

export function titleIndexFromKey(key: string): number {
  const option: DefaultTitleOption | undefined =
    DEFAULT_TITLE_OPTIONS.find((item: DefaultTitleOption): boolean => item.key === key);
  return option ? option.dimension : DEFAULT_TITLE_INDEX;
}

/**
 * 保存默认打开标题栏设置。
 * @param context UIAbilityContext
 * @param value 档位 key（time/place/theme）
 */
export function saveDefaultTitleSetting(context: common.UIAbilityContext, value: string): void {
  const stored: string = isValidTitleKey(value) ? value : 'place';
  const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
  pref.putSync(KEY_DEFAULT_TITLE, stored);
  pref.flush();
  AppStorage.setOrCreate(KEY_DEFAULT_TITLE, stored);
}

/**
 * 加载默认打开标题栏设置（启动时调用，同步 AppStorage 供首页读取）。
 * @param context UIAbilityContext
 * @returns 档位 key
 */
export function loadDefaultTitleSetting(context: common.UIAbilityContext): string {
  let value: string = 'place';
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored = pref.getSync(KEY_DEFAULT_TITLE, 'place') as string;
    value = isValidTitleKey(stored) ? stored : 'place';
  } catch {
    value = 'place';
  }
  AppStorage.setOrCreate(KEY_DEFAULT_TITLE, value);
  return value;
}