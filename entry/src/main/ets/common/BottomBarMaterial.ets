import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { uiMaterial } from '@kit.ArkUI';
import { hdsMaterial } from '@kit.UIDesignKit';

const PREF_NAME: string = 'my_app_settings';

export const KEY_HDS_LEVEL: string = 'bottomBarMaterialLevel';
export const KEY_STYLE: string = 'immersiveStyle';

export const DEFAULT_HDS_LEVEL: string = 'system';
export const DEFAULT_STYLE: string = 'ultra_thin';
// 兼容旧引用
export const DEFAULT_LEVEL: string = DEFAULT_HDS_LEVEL;

export interface MaterialLevelOption {
  key: string;
  // 允许字符串或资源，新增档位文案统一走 resources。
  label: ResourceStr;
}

/** 底栏（HDS）材质档：4 档（含跟随系统）。 */
export const HDS_LEVEL_OPTIONS: MaterialLevelOption[] = [
  { key: 'exquisite', label: '强' },
  { key: 'gentle', label: '均衡' },
  { key: 'smooth', label: '弱' },
  { key: 'system', label: '跟随系统' }
];

/** 沉浸样式（uiMaterial ImmersiveStyle）：5 档。 */
export const IMMERSIVE_STYLE_OPTIONS: MaterialLevelOption[] = [
  { key: 'ultra_thin', label: '极薄' },
  { key: 'thin', label: '薄' },
  { key: 'regular', label: '常规' },
  { key: 'thick', label: '厚' },
  { key: 'ultra_thick', label: '超厚' }
];

/** 旧 7 档预设迁移到底栏 HDS 4 档。 */
export function normalizeHdsKey(key: string): string {
  if (key === 'ultra_thin' || key === 'thin') {
    return 'exquisite';
  }
  if (key === 'soft') {
    return 'gentle';
  }
  if (key === 'thick' || key === 'ultra_thick') {
    return 'smooth';
  }
  return key;
}

export function materialLevelFromKey(key: string): hdsMaterial.MaterialLevel {
  const normalized: string = normalizeHdsKey(key);
  if (normalized === 'exquisite') {
    return hdsMaterial.MaterialLevel.EXQUISITE;
  }
  if (normalized === 'smooth') {
    return hdsMaterial.MaterialLevel.SMOOTH;
  }
  if (normalized === 'system') {
    return hdsMaterial.MaterialLevel.ADAPTIVE;
  }
  return hdsMaterial.MaterialLevel.GENTLE;
}

export function levelFromKey(key: string): hdsMaterial.MaterialLevel {
  return materialLevelFromKey(key);
}

export function styleIndexFromKey(key: string): number {
  const idx: number = IMMERSIVE_STYLE_OPTIONS.findIndex(
    (option: MaterialLevelOption): boolean => option.key === key);
  return idx >= 0 ? idx : 2;
}

/** 沉浸样式 key → uiMaterial.ImmersiveStyle（极薄/薄/常规/厚/超厚）。 */
export function immersiveStyleFromKey(key: string): uiMaterial.ImmersiveStyle {
  const index: number = styleIndexFromKey(key);
  if (index <= 0) {
    return uiMaterial.ImmersiveStyle.ULTRA_THIN;
  }
  if (index === 1) {
    return uiMaterial.ImmersiveStyle.THIN;
  }
  if (index === 2) {
    return uiMaterial.ImmersiveStyle.REGULAR;
  }
  if (index === 3) {
    return uiMaterial.ImmersiveStyle.THICK;
  }
  return uiMaterial.ImmersiveStyle.ULTRA_THICK;
}

function isValid(options: MaterialLevelOption[], key: string): boolean {
  return options.some((option: MaterialLevelOption): boolean => option.key === key);
}

export async function loadBottomBarSettings(context: common.UIAbilityContext): Promise<void> {
  try {
    const pref: preferences.Preferences = await preferences.getPreferences(context, PREF_NAME);
    const level: preferences.ValueType = await pref.get(KEY_HDS_LEVEL, DEFAULT_HDS_LEVEL);
    const levelKey: string = normalizeHdsKey(typeof level === 'string' ? level : DEFAULT_HDS_LEVEL);
    AppStorage.setOrCreate(KEY_HDS_LEVEL, isValid(HDS_LEVEL_OPTIONS, levelKey) ? levelKey : DEFAULT_HDS_LEVEL);
    const style: preferences.ValueType = await pref.get(KEY_STYLE, DEFAULT_STYLE);
    const styleKey: string = typeof style === 'string' ? style : DEFAULT_STYLE;
    AppStorage.setOrCreate(KEY_STYLE, isValid(IMMERSIVE_STYLE_OPTIONS, styleKey) ? styleKey : DEFAULT_STYLE);
  } catch (err) {
    console.info(`[BottomBarMaterial] 读取设置失败: ${JSON.stringify(err)}`);
    AppStorage.setOrCreate(KEY_HDS_LEVEL, DEFAULT_HDS_LEVEL);
    AppStorage.setOrCreate(KEY_STYLE, DEFAULT_STYLE);
  }
}

export async function saveBottomBarSetting(context: common.UIAbilityContext, key: string,
  value: string): Promise<void> {
  let stored: string = value;
  if (key === KEY_HDS_LEVEL) {
    stored = normalizeHdsKey(value);
  }
  AppStorage.setOrCreate(key, stored);
  try {
    const pref: preferences.Preferences = await preferences.getPreferences(context, PREF_NAME);
    await pref.put(key, stored);
    await pref.flush();
  } catch (err) {
    console.info(`[BottomBarMaterial] 保存设置失败: ${JSON.stringify(err)}`);
  }
}
