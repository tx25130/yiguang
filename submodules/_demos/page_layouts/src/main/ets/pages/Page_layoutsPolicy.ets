// 布局参数层：纯函数与断点常量，无导入、无副作用。
// 输入宽度单位为 vp。

export const COMPACT_WIDTH: number = 336;
export const WIDE_WIDTH: number = 600;
export const TIMELINE_RAIL_WIDTH: number = 64;

// 自适应等宽多列：<336vp 一列，336~600vp 两列，>=600vp 三列。
export function listLaneCount(width: number): number {
  if (width >= WIDE_WIDTH) {
    return 3;
  }
  return width >= COMPACT_WIDTH ? 2 : 1;
}

// 瀑布流列模板：<600vp 两列，>=600vp 三列。
export function waterfallColumns(width: number): string {
  return width >= WIDE_WIDTH ? '1fr 1fr 1fr' : '1fr 1fr';
}

// 分栏布局：>=600vp 左右分栏，否则上下堆叠。
export function isWideLayout(width: number): boolean {
  return width >= WIDE_WIDTH;
}

// 吸顶分组：前组取向上取整的一半，后组取其余。
export function stickyGroupSplit(cardCount: number): number {
  if (cardCount <= 0) {
    return 0;
  }
  return Math.ceil(cardCount / 2);
}

// 有效宽度：有限且大于 0 的 vp 宽度才可用于布局计算。
export function isValidWidth(width: number): boolean {
  return Number.isFinite(width) && width > 0;
}

// 横滑卡片宽度：上限 220vp，窄窗按可用宽度收敛。
export function horizontalCardWidth(availableWidth: number): number {
  const MAX_CARD_WIDTH: number = 220;
  const MIN_CARD_WIDTH: number = 120;
  if (!isValidWidth(availableWidth)) {
    return MAX_CARD_WIDTH;
  }
  return Math.max(MIN_CARD_WIDTH, Math.min(MAX_CARD_WIDTH, availableWidth));
}
