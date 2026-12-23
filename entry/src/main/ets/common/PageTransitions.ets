import { curves } from '@kit.ArkUI';

/** 页面/全屏覆盖层淡入淡出统一时长（ms）。 */
export const PAGE_FADE_DURATION: number = 250;

/** 页面/全屏覆盖层淡入淡出统一弹簧曲线，与既有图片预览浮层保持同源。 */
export const PAGE_FADE_CURVE = curves.interpolatingSpring(0, 1, 228, 22);

/** 底部主导航淡出/淡入使用的较紧弹簧，避免两段转场总时长过长。 */
export const TAB_FADE_CURVE = curves.interpolatingSpring(0, 1, 520, 36);

/** 全屏覆盖层/页面淡入淡出转场：入场 0→1、离场 1→0，仅透明度变化，无位移/缩放。 */
export function fadeSpringTransition(): TransitionEffect {
  return TransitionEffect.asymmetric(
    TransitionEffect.opacity(0).animation({ duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }),
    TransitionEffect.opacity(0).animation({ duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE })
  );
}
