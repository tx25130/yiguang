import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DiscoverApiRequest, DiscoverApiResult, buildStaticMapImageUrl, fetchDiscoverPlaces } from './DiscoverApi';
import {
  DISCOVER_CACHE_TTL_MS,
  DiscoverCachedPlaces,
  isDiscoverCacheFresh,
  loadCachedPlaces,
  saveCachedPlaces
} from './DiscoverCache';
import { DiscoverRemoteConfig } from './DiscoverConfig';
import { DiscoverPlaceDto } from './DiscoverDto';
import { getOrFetchCurrentCity } from './DiscoverGeocode';
import { getNearbyCoordinates } from './DiscoverLocation';
import { DiscoverPlace } from './DiscoverPlaces';
import {
  DISCOVER_COLUMN_CITY_HOT,
  DISCOVER_COLUMN_NEARBY,
  loadLocalDiscoverColumn
} from './DiscoverRepository';
import { sortCityHot } from './DiscoverSort';
import { DiscoverPlaceView, viewFromDto, viewFromLocal } from './DiscoverView';

const LOG_DOMAIN: number = 0x0000;
const PERF_TAG: string = 'DiscoverPerf';
const REMOTE_PAGE_SIZE: number = 6;

/** 单栏 View 数据加载器（远程/本地统一返回 DiscoverPlaceView）。 */
export type DiscoverViewLoader = (columnIndex: number, revision: number) => Promise<DiscoverPlaceView[]>;

/** 单栏 View 首屏加载结果：places 为最终数据，usedFallback 标记是否发生本地回退。 */
export interface DiscoverViewLoadResult {
  places: DiscoverPlaceView[];
  usedFallback: boolean;
}

/** 本地回退数据 → View（经 context 读取 Resource 文案）。 */
export async function loadLocalDiscoverColumnView(columnIndex: number, revision: number,
  context: common.Context): Promise<DiscoverPlaceView[]> {
  const localPlaces: DiscoverPlace[] = await loadLocalDiscoverColumn(columnIndex, revision);
  return localPlaces.map((place: DiscoverPlace): DiscoverPlaceView => viewFromLocal(place, context));
}

/** 有 loader 用 loader，否则本地 View。 */
export async function loadDiscoverColumnView(columnIndex: number, revision: number,
  context: common.Context, loader?: DiscoverViewLoader): Promise<DiscoverPlaceView[]> {
  if (loader !== undefined) {
    return loader(columnIndex, revision);
  }
  return loadLocalDiscoverColumnView(columnIndex, revision, context);
}

/** 首屏加载：loader 失败回退本地 View 并标记 usedFallback=true。 */
export async function loadDiscoverColumnViewWithFallback(columnIndex: number, revision: number,
  context: common.Context, loader?: DiscoverViewLoader): Promise<DiscoverViewLoadResult> {
  try {
    const places: DiscoverPlaceView[] = await loadDiscoverColumnView(columnIndex, revision, context, loader);
    return { places: places, usedFallback: false };
  } catch {
    const fallbackPlaces: DiscoverPlaceView[] = await loadLocalDiscoverColumnView(columnIndex, revision, context);
    return { places: fallbackPlaces, usedFallback: true };
  }
}

function mapDtosToViews(items: DiscoverPlaceDto[], savedAt?: number): DiscoverPlaceView[] {
  return items.map((item: DiscoverPlaceDto): DiscoverPlaceView => viewFromDto(item, undefined, savedAt));
}

/** 磁盘缓存转 View 的结果：fresh 表示仍在新鲜期内（期内可直接用缓存，不自动刷新）。 */
export interface DiscoverCachedViewResult {
  places: DiscoverPlaceView[];
  savedAt: number;
  fresh: boolean;
}

/** 读取某栏上次成功的远程结果（同步）；无缓存/空列表返回 null。 */
export function loadCachedDiscoverColumnView(columnIndex: number,
  context: common.Context): DiscoverCachedViewResult | null {
  if (columnIndex !== DISCOVER_COLUMN_NEARBY && columnIndex !== DISCOVER_COLUMN_CITY_HOT) {
    return null;
  }
  const cached: DiscoverCachedPlaces | null = loadCachedPlaces(context, columnIndex);
  if (cached === null || cached.items.length === 0) {
    return null;
  }
  return {
    places: mapDtosToViews(cached.items, cached.savedAt),
    savedAt: cached.savedAt,
    fresh: isDiscoverCacheFresh(cached.savedAt, DISCOVER_CACHE_TTL_MS)
  };
}

/**
 * 构建远程 loader：nearby 需定位坐标（失败抛错）、city_hot 优先配置城市否则按定位逆地理编码取城市
 * （仍为空抛错）；分页 page = revision + 1、pageSize = 6；不记录/输出 AK 与完整 URL。
 */
export function createRemoteDiscoverLoader(context: common.Context,
  config: DiscoverRemoteConfig): DiscoverViewLoader {
  return async (columnIndex: number, revision: number): Promise<DiscoverPlaceView[]> => {
    if (columnIndex !== DISCOVER_COLUMN_NEARBY && columnIndex !== DISCOVER_COLUMN_CITY_HOT) {
      return [];
    }
    const ak: string = config.ak.trim();
    if (ak.length === 0) {
      throw new Error('Missing Baidu AK');
    }
    const started: number = Date.now();
    const page: number = revision + 1;
    const request: DiscoverApiRequest = {
      column: columnIndex === DISCOVER_COLUMN_NEARBY ? 'nearby' : 'city_hot',
      page: page,
      pageSize: REMOTE_PAGE_SIZE
    };

    if (columnIndex === DISCOVER_COLUMN_NEARBY) {
      const point = await getNearbyCoordinates(context);
      if (point === null) {
        hilog.info(LOG_DOMAIN, PERF_TAG, 'step=remote column=%{public}d page=%{public}d result=no_location totalMs=%{public}d',
          columnIndex, page, Date.now() - started);
        throw new Error('Location unavailable');
      }
      request.latitude = point.latitude;
      request.longitude = point.longitude;
    } else {
      const cityValue: string | undefined = await getOrFetchCurrentCity(context, config);
      const city: string = cityValue !== undefined ? cityValue.trim() : '';
      if (city.length === 0) {
        hilog.info(LOG_DOMAIN, PERF_TAG, 'step=remote column=%{public}d page=%{public}d result=no_city totalMs=%{public}d',
          columnIndex, page, Date.now() - started);
        throw new Error('Missing city');
      }
      request.region = city;
    }

    const prepareDone: number = Date.now();
    const result: DiscoverApiResult = await fetchDiscoverPlaces(request, ak);
    const done: number = Date.now();
    const orderedItems: DiscoverPlaceDto[] = columnIndex === DISCOVER_COLUMN_CITY_HOT ?
      sortCityHot(result.items) : result.items;
    // 无图的地点用百度静态图兜底（AK/URL 不落日志；无坐标或构造失败保留无图，由 UI 占位处理）。
    for (let i = 0; i < orderedItems.length; i++) {
      const item: DiscoverPlaceDto = orderedItems[i];
      const hasImage: boolean = item.imageUrl !== undefined && item.imageUrl.length > 0;
      if (!hasImage && item.latitude !== undefined && item.longitude !== undefined) {
        const mapUrl: string = buildStaticMapImageUrl(ak, item.latitude, item.longitude);
        if (mapUrl.length > 0) {
          item.imageUrl = mapUrl;
        }
      }
    }
    const items: DiscoverPlaceView[] = mapDtosToViews(orderedItems);
    saveCachedPlaces(context, columnIndex, orderedItems);
    hilog.info(LOG_DOMAIN, PERF_TAG,
      'step=remote column=%{public}d page=%{public}d result=ok prepareMs=%{public}d placeMs=%{public}d totalMs=%{public}d items=%{public}d',
      columnIndex, page, prepareDone - started, done - prepareDone, done - started, items.length);
    return items;
  };
}
