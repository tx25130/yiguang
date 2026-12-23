import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';

const RAW_FILE_NAME: string = 'discover_config.json';

/** 发现页远程配置（来自 rawfile/discover_config.json；AK 不打印、不入库）。 */
export interface DiscoverRemoteConfig {
  ak: string;
  city?: string;
}

function isObjectRecord(value: Object | null | undefined): boolean {
  return value !== undefined && value !== null && typeof value === 'object' && !Array.isArray(value);
}

/** 解析配置 JSON 文本（纯函数）；缺失/空/解析失败/缺 AK 返回 null。 */
export function parseDiscoverConfig(text: string): DiscoverRemoteConfig | null {
  if (typeof text !== 'string' || text.trim().length === 0) {
    return null;
  }
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(text) as Object | null;
  } catch {
    return null;
  }
  if (!isObjectRecord(parsed)) {
    return null;
  }
  const root: Record<string, Object> = parsed as Record<string, Object>;
  const akValue: Object | undefined = root['ak'];
  if (typeof akValue !== 'string') {
    return null;
  }
  const ak: string = (akValue as string).trim();
  if (ak.length === 0) {
    return null;
  }
  const config: DiscoverRemoteConfig = { ak: ak };
  const cityValue: Object | undefined = root['city'];
  if (typeof cityValue === 'string') {
    const city: string = (cityValue as string).trim();
    if (city.length > 0) {
      config.city = city;
    }
  }
  return config;
}

/** 读取 rawfile/discover_config.json；缺失/空/解析失败返回 null，不打印 AK。 */
export async function loadDiscoverConfig(context: common.Context): Promise<DiscoverRemoteConfig | null> {
  try {
    const content: Uint8Array = await context.resourceManager.getRawFileContent(RAW_FILE_NAME);
    if (content.length === 0) {
      return null;
    }
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    const text: string = decoder.decodeToString(content, { stream: false });
    return parseDiscoverConfig(text);
  } catch {
    return null;
  }
}
