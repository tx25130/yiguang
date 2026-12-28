import { common } from '@kit.AbilityKit';
import { uiMaterial } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';
import { IMMERSIVE_STYLE_OPTIONS, MaterialLevelOption } from './BottomBarMaterial';
import { immersiveCapsuleMaterial } from './ImmersiveMaterial';

const PREF_NAME: string = 'my_app_settings';

export const KEY_SHEET_STYLE: string = 'sheetMaterialStyle';
export const DEFAULT_SHEET_STYLE: string = 'regular';
export const KEY_CONFIRM_DIALOG_STYLE: string = 'confirmDialogMaterialStyle';
export const DEFAULT_CONFIRM_DIALOG_STYLE: string = 'thick';

/** 弹窗/确认弹窗材质档：沿用沉浸样式 5 档（极薄/薄/常规/厚/超厚）。 */
export const SHEET_STYLE_OPTIONS: MaterialLevelOption[] = IMMERSIVE_STYLE_OPTIONS;
export const CONFIRM_DIALOG_STYLE_OPTIONS: MaterialLevelOption[] = IMMERSIVE_STYLE_OPTIONS;

export function normalizeSheetStyle(raw: string): string {
  return SHEET_STYLE_OPTIONS.some((option: MaterialLevelOption): boolean => option.key === raw) ? raw : DEFAULT_SHEET_STYLE;
}

export function normalizeConfirmDialogStyle(raw: string): string {
  return CONFIRM_DIALOG_STYLE_OPTIONS.some((option: MaterialLevelOption): boolean => option.key === raw)
    ? raw : DEFAULT_CONFIRM_DIALOG_STYLE;
}

/** 读取当前生效的弹窗材质档位（以 AppStorage 为准，避免页面隐藏时未刷新）。 */
export function resolveSheetStyle(): string {
  const stored: string | undefined = AppStorage.get<string>(KEY_SHEET_STYLE);
  return normalizeSheetStyle(typeof stored === 'string' ? stored : DEFAULT_SHEET_STYLE);
}

/** 读取当前生效的确认弹窗材质档位，缺省为「厚」。 */
export function resolveConfirmDialogStyle(): string {
  const stored: string | undefined = AppStorage.get<string>(KEY_CONFIRM_DIALOG_STYLE);
  return normalizeConfirmDialogStyle(typeof stored === 'string' ? stored : DEFAULT_CONFIRM_DIALOG_STYLE);
}

/** 按当前「弹窗材质」设置创建非交互沉浸材质，供 bindSheet / 菜单 / 选择器 / 操作表等非确认弹窗使用。 */
export function currentPopupMaterial(): uiMaterial.Material {
  return immersiveCapsuleMaterial(resolveSheetStyle(), undefined, false);
}

/** 按当前「确认弹窗」设置创建非交互沉浸材质（默认「厚」），供 showAlertDialog 等确认弹窗使用。 */
export function currentConfirmDialogMaterial(): uiMaterial.Material {
  return immersiveCapsuleMaterial(resolveConfirmDialogStyle(), undefined, false);
}

/** 按指定档位创建非交互弹窗材质（bindMenu 等需要响应式绑定的场景）。 */
export function popupMaterial(styleKey: string): uiMaterial.Material {
  return immersiveCapsuleMaterial(normalizeSheetStyle(styleKey), undefined, false);
}

/** 启动时加载弹窗材质档位到 AppStorage，缺省为「常规」。 */
export function loadSheetMaterialSetting(context: common.UIAbilityContext): string {
  let value: string = DEFAULT_SHEET_STYLE;
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored: preferences.ValueType = pref.getSync(KEY_SHEET_STYLE, DEFAULT_SHEET_STYLE);
    value = normalizeSheetStyle(typeof stored === 'string' ? stored : DEFAULT_SHEET_STYLE);
  } catch {
    value = DEFAULT_SHEET_STYLE;
  }
  AppStorage.setOrCreate(KEY_SHEET_STYLE, value);
  return value;
}

/** 启动时加载确认弹窗材质档位到 AppStorage，缺省为「厚」。 */
export function loadConfirmDialogMaterialSetting(context: common.UIAbilityContext): string {
  let value: string = DEFAULT_CONFIRM_DIALOG_STYLE;
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored: preferences.ValueType = pref.getSync(KEY_CONFIRM_DIALOG_STYLE, DEFAULT_CONFIRM_DIALOG_STYLE);
    value = normalizeConfirmDialogStyle(typeof stored === 'string' ? stored : DEFAULT_CONFIRM_DIALOG_STYLE);
  } catch {
    value = DEFAULT_CONFIRM_DIALOG_STYLE;
  }
  AppStorage.setOrCreate(KEY_CONFIRM_DIALOG_STYLE, value);
  return value;
}

/** 保存弹窗材质档位并同步 AppStorage，立即影响已打开/后续弹窗。 */
export function saveSheetMaterialSetting(context: common.UIAbilityContext, value: string): void {
  const stored: string = normalizeSheetStyle(value);
  AppStorage.setOrCreate(KEY_SHEET_STYLE, stored);
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_SHEET_STYLE, stored);
    pref.flush();
  } catch {
    // 存储失败仍保留本次会话 AppStorage 生效。
  }
}

/** 保存确认弹窗材质档位并同步 AppStorage。 */
export function saveConfirmDialogMaterialSetting(context: common.UIAbilityContext, value: string): void {
  const stored: string = normalizeConfirmDialogStyle(value);
  AppStorage.setOrCreate(KEY_CONFIRM_DIALOG_STYLE, stored);
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_CONFIRM_DIALOG_STYLE, stored);
    pref.flush();
  } catch {
    // 存储失败仍保留本次会话 AppStorage 生效。
  }
}
