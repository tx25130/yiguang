import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GeoPoint } from './CoordinateTransform';
import { DiscoverRemoteConfig } from './DiscoverConfig';
import { DISCOVER_CITY_CACHE_TTL_MS, isDiscoverCacheFresh, loadCachedCity, saveCachedCity } from './DiscoverCache';
import { getNearbyCoordinates } from './DiscoverLocation';
import { HttpJsonResponse, requestJson } from './HttpClient';

const LOG_DOMAIN: number = 0x0000;
const PERF_TAG: string = 'DiscoverPerf';
const GEOCODE_CONNECT_TIMEOUT_MS: number = 3000;
const GEOCODE_READ_TIMEOUT_MS: number = 5000;

export const BAIDU_REVERSE_GEOCODE_BASE_URL: string = 'https://api.map.baidu.com/reverse_geocoding/v3/';

const CITY_CACHE_KEY_PREFIX: string = 'ak:';

// 会话内存缓存（不持久化）：按配置 AK 隔离，多页面共享同一会话结果；失败不写入缓存。
const cachedCityByKey: Map<string, string> = new Map<string, string>();

function isValidCoordinate(point: GeoPoint): boolean {
  return point !== null && point !== undefined &&
    typeof point.latitude === 'number' && typeof point.longitude === 'number' &&
    Number.isFinite(point.latitude) && Number.isFinite(point.longitude) &&
    point.latitude >= -90 && point.latitude <= 90 &&
    point.longitude >= -180 && point.longitude <= 180;
}

/**
 * 构造百度逆地理编码请求 URL（不发起网络请求）。
 * location 使用已转换的 BD-09 坐标；AK 经 URL 编码；空 AK/非法坐标抛错。
 * 错误信息不含 AK 与完整 URL，不打印 AK/URL。
 */
export function buildReverseGeocodeUrl(point: GeoPoint, ak: string): string {
  if (typeof ak !== 'string' || ak.trim().length === 0) {
    throw new Error('Missing Baidu AK');
  }
  if (!isValidCoordinate(point)) {
    throw new Error('Invalid reverse geocode coordinates');
  }
  const params: string = 'location=' + point.latitude.toString() + ',' + point.longitude.toString() +
    '&coordtype=bd09ll' +
    '&output=json' +
    '&ak=' + encodeURIComponent(ak);
  return BAIDU_REVERSE_GEOCODE_BASE_URL + '?' + params;
}

function isObjectRecord(value: Object | null | undefined): boolean {
  return value !== undefined && value !== null && typeof value === 'object' && !Array.isArray(value);
}

function readNonEmptyString(record: Record<string, Object>, key: string): string | undefined {
  const value: Object | undefined = record[key];
  if (typeof value === 'string') {
    const text: string = (value as string).trim();
    if (text.length > 0) {
      return text;
    }
  }
  return undefined;
}

/**
 * 解析逆地理编码响应（纯函数）：status === 0 时取 result.addressComponent.city；
 * city 为空/缺失时回退 province；均空或响应非法返回 undefined。
 */
export function parseReverseGeocodeCity(json: Object): string | undefined {
  if (!isObjectRecord(json)) {
    return undefined;
  }
  const root: Record<string, Object> = json as Record<string, Object>;
  const statusValue: Object | undefined = root['status'];
  if (typeof statusValue !== 'number' || statusValue !== 0) {
    return undefined;
  }
  const resultValue: Object | undefined = root['result'];
  if (!isObjectRecord(resultValue)) {
    return undefined;
  }
  const result: Record<string, Object> = resultValue as Record<string, Object>;
  const addressValue: Object | undefined = result['addressComponent'];
  if (!isObjectRecord(addressValue)) {
    return undefined;
  }
  const address: Record<string, Object> = addressValue as Record<string, Object>;
  const city: string | undefined = readNonEmptyString(address, 'city');
  if (city !== undefined) {
    return city;
  }
  return readNonEmptyString(address, 'province');
}

/**
 * 按定位坐标请求百度逆地理编码取城市名。
 * 任何失败（空 AK/坐标非法/网络异常/非 0 status/解析失败）均捕获并返回 undefined，不抛给调用方。
 */
export async function fetchCityByLocation(point: GeoPoint, ak: string): Promise<string | undefined> {
  const started: number = Date.now();
  try {
    const url: string = buildReverseGeocodeUrl(point, ak);
    const response: HttpJsonResponse = await requestJson(url, {
      connectTimeout: GEOCODE_CONNECT_TIMEOUT_MS,
      readTimeout: GEOCODE_READ_TIMEOUT_MS
    });
    const httpDone: number = Date.now();
    if (response.json === null) {
      hilog.info(LOG_DOMAIN, PERF_TAG, 'step=geocode result=invalid httpMs=%{public}d totalMs=%{public}d',
        httpDone - started, Date.now() - started);
      return undefined;
    }
    const city: string | undefined = parseReverseGeocodeCity(response.json);
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=geocode result=%{public}s httpMs=%{public}d totalMs=%{public}d',
      city !== undefined ? 'ok' : 'empty', httpDone - started, Date.now() - started);
    return city;
  } catch {
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=geocode result=error totalMs=%{public}d', Date.now() - started);
    return undefined;
  }
}

/**
 * 获取当前城市名：config.city（BAIDU_CITY）优先；否则查会话缓存城市；
 * 无缓存时取当前定位（已 BD-09）调逆地理编码，成功写入缓存，失败不缓存并返回 undefined。
 */
export async function getOrFetchCurrentCity(context: common.Context,
  config: DiscoverRemoteConfig): Promise<string | undefined> {
  const configuredCity: string = config.city !== undefined ? config.city.trim() : '';
  if (configuredCity.length > 0) {
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=city source=config ms=%{public}d', 0);
    return configuredCity;
  }
  const ak: string = config.ak.trim();
  if (ak.length === 0) {
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=city source=missing_ak ms=%{public}d', 0);
    return undefined;
  }
  const cacheKey: string = CITY_CACHE_KEY_PREFIX + ak;
  const cached: string | undefined = cachedCityByKey.get(cacheKey);
  if (cached !== undefined && cached.length > 0) {
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=city source=memory_hit ms=%{public}d', 0);
    return cached;
  }
  const cachedCity = loadCachedCity(context);
  if (cachedCity !== null && isDiscoverCacheFresh(cachedCity.savedAt, DISCOVER_CITY_CACHE_TTL_MS)) {
    cachedCityByKey.set(cacheKey, cachedCity.city);
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=city source=disk_hit ms=%{public}d', 0);
    return cachedCity.city;
  }
  const started: number = Date.now();
  const point: GeoPoint | null = await getNearbyCoordinates(context);
  const locateDone: number = Date.now();
  if (point === null) {
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=city source=locate_failed locateMs=%{public}d totalMs=%{public}d',
      locateDone - started, Date.now() - started);
    return undefined;
  }
  const city: string | undefined = await fetchCityByLocation(point, ak);
  const geocodeDone: number = Date.now();
  hilog.info(LOG_DOMAIN, PERF_TAG,
    'step=city source=fetch result=%{public}s locateMs=%{public}d geocodeMs=%{public}d totalMs=%{public}d',
    city !== undefined ? 'ok' : 'empty', locateDone - started, geocodeDone - locateDone, Date.now() - started);
  if (city === undefined) {
    return undefined;
  }
  cachedCityByKey.set(cacheKey, city);
  saveCachedCity(context, city);
  return city;
}
