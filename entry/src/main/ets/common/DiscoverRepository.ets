import { DiscoverPlace, discoverPlacesForBatch } from './DiscoverPlaces';

/** 发现页栏目索引：0=附近，1=本城市热门。 */
export const DISCOVER_COLUMN_NEARBY: number = 0;
export const DISCOVER_COLUMN_CITY_HOT: number = 1;

/** 单栏数据加载器；默认使用本地数据，阶段 3 可替换为远程加载。 */
export type DiscoverColumnLoader = (columnIndex: number, revision: number) => Promise<DiscoverPlace[]>;

/**
 * 加载某一栏的发现数据。
 * 当前默认返回本地回退数据；接入远程数据时可注入 loader，页面无需感知。
 * 未知栏目返回空数组；loader 失败原样抛错。
 */
export async function loadDiscoverColumn(columnIndex: number, revision: number,
  loader?: DiscoverColumnLoader): Promise<DiscoverPlace[]> {
  if (columnIndex !== DISCOVER_COLUMN_NEARBY && columnIndex !== DISCOVER_COLUMN_CITY_HOT) {
    return [];
  }
  if (loader !== undefined) {
    return loader(columnIndex, revision);
  }
  return discoverPlacesForBatch(columnIndex, revision);
}

/** 加载本地回退数据（仅本地池，不发起远程请求）。用于首屏失败回退。 */
export async function loadLocalDiscoverColumn(columnIndex: number, revision: number): Promise<DiscoverPlace[]> {
  if (columnIndex !== DISCOVER_COLUMN_NEARBY && columnIndex !== DISCOVER_COLUMN_CITY_HOT) {
    return [];
  }
  return discoverPlacesForBatch(columnIndex, revision);
}

/** 单栏首屏加载结果：places 为最终数据，usedFallback 标记是否发生本地回退。 */
export interface DiscoverColumnLoadResult {
  places: DiscoverPlace[];
  usedFallback: boolean;
}

/** 首屏加载：loader 失败时回退本地数据并标记 usedFallback=true。 */
export async function loadDiscoverColumnWithFallback(columnIndex: number, revision: number,
  loader?: DiscoverColumnLoader): Promise<DiscoverColumnLoadResult> {
  try {
    const places: DiscoverPlace[] = await loadDiscoverColumn(columnIndex, revision, loader);
    return { places: places, usedFallback: false };
  } catch {
    const fallbackPlaces: DiscoverPlace[] = await loadLocalDiscoverColumn(columnIndex, revision);
    return { places: fallbackPlaces, usedFallback: true };
  }
}

/** 应用某栏加载结果：places 为应用后的列表，selectedId 为新选中项 id。 */
export interface DiscoverColumnApplyResult {
  places: DiscoverPlace[];
  selectedId: string | undefined;
}

/**
 * 只有 requestId === latestRequestId 才应用新列表；过期结果原样保留旧数据与旧选中 id。
 */
export function applyDiscoverColumnLoad(currentPlaces: DiscoverPlace[],
  currentSelectedId: string | undefined, nextPlaces: DiscoverPlace[],
  requestId: number, latestRequestId: number): DiscoverColumnApplyResult {
  if (requestId !== latestRequestId) {
    return { places: currentPlaces, selectedId: currentSelectedId };
  }
  const selectedId: string | undefined = resolveSelectedPlaceId(
    currentSelectedId,
    nextPlaces.map((place: DiscoverPlace): string => place.id)
  );
  return { places: nextPlaces, selectedId: selectedId };
}

/**
 * 根据上一选中 id 和下一批列表解析新的选中 id：
 * 仍存在则保留，否则回退首个；空列表返回 undefined。
 */
export function resolveSelectedPlaceId(previousId: string | undefined, nextIds: string[]): string | undefined {
  if (nextIds.length === 0) {
    return undefined;
  }
  if (previousId !== undefined && nextIds.indexOf(previousId) >= 0) {
    return previousId;
  }
  return nextIds[0];
}
