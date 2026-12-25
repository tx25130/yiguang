/** 去掉版本标签前缀 v/V、首尾空白及预发布后缀，返回核心版本号。 */
export function normalizeVersionTag(tag: string): string {
  let value: string = tag.trim();
  if (value.startsWith('v') || value.startsWith('V')) {
    value = value.slice(1);
  }
  const dash: number = value.indexOf('-');
  if (dash >= 0) {
    value = value.slice(0, dash);
  }
  return value;
}

function parseVersionParts(version: string): number[] {
  const parts: string[] = normalizeVersionTag(version).split('.');
  const result: number[] = [];
  for (let i: number = 0; i < 3; i++) {
    const raw: string = i < parts.length ? parts[i] : '';
    const parsed: number = Number.parseInt(raw, 10);
    result.push(Number.isFinite(parsed) && parsed > 0 ? parsed : 0);
  }
  return result;
}

/** 比较两个版本号：a > b 返回 1，a < b 返回 -1，相同返回 0（缺省段按 0 处理）。 */
export function compareVersionNames(a: string, b: string): number {
  const left: number[] = parseVersionParts(a);
  const right: number[] = parseVersionParts(b);
  for (let i: number = 0; i < 3; i++) {
    if (left[i] > right[i]) {
      return 1;
    }
    if (left[i] < right[i]) {
      return -1;
    }
  }
  return 0;
}
