import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';

/** 首页 → 更多 → 一镜到底动画。仅影响首页网格进出预览的转场。 */
export const KEY_PREVIEW_LONG_TAKE: string = 'previewLongTake';
export const DEFAULT_PREVIEW_LONG_TAKE: boolean = false;

export function loadPreviewLongTakeSetting(context: common.UIAbilityContext): void {
  let enabled: boolean = DEFAULT_PREVIEW_LONG_TAKE;
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored = pref.getSync(KEY_PREVIEW_LONG_TAKE, DEFAULT_PREVIEW_LONG_TAKE);
    if (typeof stored === 'boolean') enabled = stored;
  } catch {
    // 偏好不可用时保留默认值。
  }
  AppStorage.setOrCreate(KEY_PREVIEW_LONG_TAKE, enabled);
}

export function savePreviewLongTakeSetting(context: common.UIAbilityContext, enabled: boolean): void {
  AppStorage.setOrCreate(KEY_PREVIEW_LONG_TAKE, enabled);
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_PREVIEW_LONG_TAKE, enabled);
    pref.flush().catch(() => {
      console.warn('[Preview] Failed to persist long take setting');
    });
  } catch {
    // 与发现页开关一致，存储失败时仍在当前会话生效。
    console.warn('[Preview] Long take setting is session-only');
  }
}

/** 图片预览背景方式（设置 → 首页 → 图片预览背景）。 */
export const KEY_PREVIEW_BACKDROP: string = 'previewBackdrop';
export const PREVIEW_BACKDROP_PAGE: string = 'page';
export const PREVIEW_BACKDROP_BLUR: string = 'blur';
export const PREVIEW_BACKDROP_NONE: string = 'none';
export const DEFAULT_PREVIEW_BACKDROP: string = PREVIEW_BACKDROP_NONE;
export const PREVIEW_BACKDROP_KEYS: string[] = [
  PREVIEW_BACKDROP_PAGE,
  PREVIEW_BACKDROP_BLUR,
  PREVIEW_BACKDROP_NONE
];

export interface PreviewBackdropOption {
  key: string;
  label: Resource;
  description: Resource;
}

/** 预览背景 3 档：页面底色遮罩 / 模糊遮罩 / 无遮罩。 */
export function getPreviewBackdropOptions(): PreviewBackdropOption[] {
  return [
    {
      key: PREVIEW_BACKDROP_PAGE,
      label: $r('app.string.preview_backdrop_page'),
      description: $r('app.string.preview_backdrop_page_desc')
    },
    {
      key: PREVIEW_BACKDROP_BLUR,
      label: $r('app.string.preview_backdrop_blur'),
      description: $r('app.string.preview_backdrop_blur_desc')
    },
    {
      key: PREVIEW_BACKDROP_NONE,
      label: $r('app.string.preview_backdrop_none'),
      description: $r('app.string.preview_backdrop_none_desc')
    }
  ];
}

/** 非法或未知 key 时回退默认档（无遮罩）。 */
export function isValidPreviewBackdropKey(key: string): boolean {
  return PREVIEW_BACKDROP_KEYS.includes(key);
}

export function normalizePreviewBackdropKey(key: string): string {
  return isValidPreviewBackdropKey(key) ? key : DEFAULT_PREVIEW_BACKDROP;
}

/**
 * 保存图片预览背景方式。
 * @param context UIAbilityContext
 * @param value 档位 key
 */
export function savePreviewBackdropSetting(context: common.UIAbilityContext, value: string): void {
  const stored: string = normalizePreviewBackdropKey(value);
  const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
  pref.putSync(KEY_PREVIEW_BACKDROP, stored);
  pref.flush();
  AppStorage.setOrCreate(KEY_PREVIEW_BACKDROP, stored);
}

/**
 * 加载图片预览背景方式（启动时同步 AppStorage）。
 * @param context UIAbilityContext
 * @returns 档位 key
 */
export function loadPreviewBackdropSetting(context: common.UIAbilityContext): string {
  let value: string = DEFAULT_PREVIEW_BACKDROP;
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored = pref.getSync(KEY_PREVIEW_BACKDROP, DEFAULT_PREVIEW_BACKDROP) as string;
    value = normalizePreviewBackdropKey(stored);
  } catch {
    value = DEFAULT_PREVIEW_BACKDROP;
  }
  AppStorage.setOrCreate(KEY_PREVIEW_BACKDROP, value);
  return value;
}
