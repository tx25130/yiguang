import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';

export const KEY_HERO_SWITCH_ANIMATION: string = 'heroSwitchAnimation';

export const DEFAULT_HERO_SWITCH_ANIMATION: string = 'fade';

/** 顶部图片切换动画的统一时长（ms）。 */
export const HERO_SWITCH_DURATION: number = 280;

export interface HeroSwitchOption {
  key: string;
  label: ResourceStr;
  description: ResourceStr;
}

/** 发现页顶部图片切换动画：5 档（淡入淡出 / 缩放淡入 / 横向滑入 / 上浮淡入 / 无动画）。 */
export const HERO_SWITCH_OPTIONS: HeroSwitchOption[] = [
  {
    key: 'fade',
    label: $r('app.string.hero_switch_fade'),
    description: $r('app.string.hero_switch_fade_desc')
  },
  {
    key: 'zoom',
    label: $r('app.string.hero_switch_zoom'),
    description: $r('app.string.hero_switch_zoom_desc')
  },
  {
    key: 'slide',
    label: $r('app.string.hero_switch_slide'),
    description: $r('app.string.hero_switch_slide_desc')
  },
  {
    key: 'rise',
    label: $r('app.string.hero_switch_rise'),
    description: $r('app.string.hero_switch_rise_desc')
  },
  {
    key: 'none',
    label: $r('app.string.hero_switch_none'),
    description: $r('app.string.hero_switch_none_desc')
  }
];

const DISCOVER_FLOAT_FADE_DURATION: number = 320;

/** 首页展开图片左右滑动滑入：direction=1 下一张（从右侧滑入），direction=-1 上一张（从左侧滑入）。 */
export function previewSlideTransition(direction: number, distance: number): TransitionEffect {
  const range: number = distance > 0 ? distance : 360;
  const enterX: number = direction < 0 ? -range : range;
  const exitX: number = direction < 0 ? range : -range;
  return TransitionEffect.asymmetric(
    TransitionEffect.translate({ x: enterX })
      .animation({ duration: HERO_SWITCH_DURATION, curve: Curve.EaseOut }),
    TransitionEffect.translate({ x: exitX })
      .animation({ duration: HERO_SWITCH_DURATION, curve: Curve.EaseOut })
  );
}

/** 发现页顶部图片上下浮动淡入：新图自下方轻微上浮淡入，旧图向上淡出。 */
export function discoverFloatFadeTransition(): TransitionEffect {
  return TransitionEffect.asymmetric(
    TransitionEffect.translate({ y: 32 }).combine(TransitionEffect.OPACITY)
      .animation({ duration: DISCOVER_FLOAT_FADE_DURATION, curve: Curve.EaseOut }),
    TransitionEffect.translate({ y: -32 }).combine(TransitionEffect.OPACITY)
      .animation({ duration: DISCOVER_FLOAT_FADE_DURATION, curve: Curve.EaseOut })
  );
}

/** 非法或未知 key 时回退默认档（淡入淡出）。 */
export function isValidHeroSwitchKey(key: string): boolean {
  return HERO_SWITCH_OPTIONS.some((option: HeroSwitchOption): boolean => option.key === key);
}

/**
 * 按档位 key 生成发现页顶部图片的转场效果。
 * 淡入淡出/缩放/滑入/上浮均使用统一时长，保证观感节奏一致。
 */
export function heroSwitchTransition(key: string): TransitionEffect {
  if (key === 'zoom') {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.94, y: 0.94 }))
      .animation({ duration: HERO_SWITCH_DURATION, curve: Curve.EaseOut });
  }
  if (key === 'slide') {
    return TransitionEffect.asymmetric(
      TransitionEffect.translate({ x: 64 }).combine(TransitionEffect.OPACITY)
        .animation({ duration: HERO_SWITCH_DURATION, curve: Curve.EaseOut }),
      TransitionEffect.translate({ x: -64 }).combine(TransitionEffect.OPACITY)
        .animation({ duration: HERO_SWITCH_DURATION, curve: Curve.EaseOut })
    );
  }
  if (key === 'rise') {
    return TransitionEffect.asymmetric(
      TransitionEffect.translate({ y: 36 }).combine(TransitionEffect.OPACITY)
        .animation({ duration: HERO_SWITCH_DURATION, curve: Curve.EaseOut }),
      TransitionEffect.translate({ y: -24 }).combine(TransitionEffect.OPACITY)
        .animation({ duration: HERO_SWITCH_DURATION, curve: Curve.EaseOut })
    );
  }
  if (key === 'none') {
    return TransitionEffect.IDENTITY;
  }
  return TransitionEffect.OPACITY.animation({ duration: HERO_SWITCH_DURATION, curve: Curve.EaseOut });
}

/**
 * 保存顶部图片切换动画档位。
 * @param context UIAbilityContext
 * @param value 档位 key
 */
export function saveHeroSwitchSetting(context: common.UIAbilityContext, value: string): void {
  const stored: string = isValidHeroSwitchKey(value) ? value : DEFAULT_HERO_SWITCH_ANIMATION;
  const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
  pref.putSync(KEY_HERO_SWITCH_ANIMATION, stored);
  pref.flush();
  AppStorage.setOrCreate(KEY_HERO_SWITCH_ANIMATION, stored);
}

/**
 * 加载顶部图片切换动画档位（启动时调用，同步 AppStorage）。
 * @param context UIAbilityContext
 * @returns 档位 key
 */
export function loadHeroSwitchSetting(context: common.UIAbilityContext): string {
  let value: string = DEFAULT_HERO_SWITCH_ANIMATION;
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored = pref.getSync(KEY_HERO_SWITCH_ANIMATION, DEFAULT_HERO_SWITCH_ANIMATION) as string;
    value = isValidHeroSwitchKey(stored) ? stored : DEFAULT_HERO_SWITCH_ANIMATION;
  } catch {
    value = DEFAULT_HERO_SWITCH_ANIMATION;
  }
  AppStorage.setOrCreate(KEY_HERO_SWITCH_ANIMATION, value);
  return value;
}
