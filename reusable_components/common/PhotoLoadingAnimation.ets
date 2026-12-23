import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';

export const KEY_PHOTO_LOADING_ANIMATION: string = 'photoLoadingAnimation';

export const DEFAULT_PHOTO_LOADING_ANIMATION: string = 'placeholder';

export interface PhotoLoadingOption {
  key: string;
  label: string;
  description: string;
}

/** 照片加载动画：2 档（占位图+LoadingProgress / 骨架屏）。 */
export const PHOTO_LOADING_OPTIONS: PhotoLoadingOption[] = [
  { key: 'placeholder', label: '占位图+加载指示器', description: '显示占位图和旋转加载动画' },
  { key: 'skeleton', label: '骨架屏', description: '显示灰色占位块和闪烁动画' }
];

/**
 * 保存照片加载动画设置。
 * @param context UIAbilityContext
 * @param value 动画类型 key
 */
export function savePhotoLoadingSetting(context: common.UIAbilityContext, value: string): void {
  const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
  pref.putSync(KEY_PHOTO_LOADING_ANIMATION, value);
  pref.flush();
  AppStorage.setOrCreate(KEY_PHOTO_LOADING_ANIMATION, value);
}

/**
 * 加载照片加载动画设置。
 * @param context UIAbilityContext
 * @returns 动画类型 key
 */
export function loadPhotoLoadingSetting(context: common.UIAbilityContext): string {
  const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
  const value = pref.getSync(KEY_PHOTO_LOADING_ANIMATION, DEFAULT_PHOTO_LOADING_ANIMATION) as string;
  AppStorage.setOrCreate(KEY_PHOTO_LOADING_ANIMATION, value);
  return value;
}