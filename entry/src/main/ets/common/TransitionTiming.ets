import { display } from '@kit.ArkUI';

/** 文档 2.1.5.2.2 全屏页面转场动效最短时长分档（ms）。 */
export const MIN_FULLSCREEN_TRANSITION_PHONE_MS: number = 200;
export const MIN_FULLSCREEN_TRANSITION_TABLET_MS: number = 250;
export const MIN_FULLSCREEN_TRANSITION_LARGE_MS: number = 300;

/**
 * 按物理屏幕对角线英寸返回全屏页面转场的最短时长：
 * < 8.5 英寸 -> 200ms；8.5–12 英寸 -> 250ms；>= 12 英寸 -> 300ms。
 * 读取失败时回退到最保守的 300ms，避免大屏不达标。
 */
export function minFullScreenTransitionDuration(): number {
  try {
    const d: display.Display = display.getDefaultDisplaySync();
    const diagonalPx: number = Math.hypot(d.width, d.height);
    if (d.densityDPI > 0 && diagonalPx > 0) {
      const inches: number = diagonalPx / d.densityDPI;
      if (inches < 8.5) {
        return MIN_FULLSCREEN_TRANSITION_PHONE_MS;
      }
      if (inches < 12) {
        return MIN_FULLSCREEN_TRANSITION_TABLET_MS;
      }
      return MIN_FULLSCREEN_TRANSITION_LARGE_MS;
    }
  } catch (err) {
    // 能力异常或无显示信息时走保守兜底。
  }
  return MIN_FULLSCREEN_TRANSITION_LARGE_MS;
}

/**
 * 全屏图片预览淡入淡出转场。
 * 弹簧曲线会忽略 duration，无法保证三档最短时长，故这里用可计时的 EaseOut + 自适应最短时长。
 */
export function fullScreenFadeTransition(): TransitionEffect {
  const duration: number = minFullScreenTransitionDuration();
  return TransitionEffect.asymmetric(
    TransitionEffect.opacity(0).animation({ duration: duration, curve: Curve.EaseOut }),
    TransitionEffect.opacity(0).animation({ duration: duration, curve: Curve.EaseOut })
  );
}
