import { curves } from '@kit.ArkUI';

/**
 * 页面/全屏覆盖层淡入淡出时长（ms）：名义参数。
 * 使用 interpolatingSpring 时 ArkUI 会忽略 duration，实际节奏由下方弹簧刚度/阻尼决定。
 */
export const PAGE_FADE_DURATION: number = 200;

/** 页面/全屏覆盖层淡入淡出弹簧：临界阻尼附近、约 0.17s 收敛，避免长拖尾。 */
export const PAGE_FADE_CURVE = curves.interpolatingSpring(0, 1, 900, 54);

/** 底部主导航淡出/淡入弹簧：更紧的弹簧，两段合计控制在约 0.3s 内。 */
export const TAB_FADE_CURVE = curves.interpolatingSpring(0, 1, 1200, 65);

/** 全屏覆盖层/页面淡入淡出转场：入场 0→1、离场 1→0，仅透明度变化，无位移/缩放。 */
export function fadeSpringTransition(): TransitionEffect {
  return TransitionEffect.asymmetric(
    TransitionEffect.opacity(0).animation({ duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }),
    TransitionEffect.opacity(0).animation({ duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE })
  );
}
