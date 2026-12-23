import { hilog } from '@kit.PerformanceAnalysisKit';
import { DiscoverCategory } from './DiscoverPlaces';
import { DiscoverPlaceDto } from './DiscoverDto';
import { HttpJsonResponse, requestJson } from './HttpClient';

const LOG_DOMAIN: number = 0x0000;
const PERF_TAG: string = 'DiscoverPerf';
const PLACE_CONNECT_TIMEOUT_MS: number = 3000;
const PLACE_READ_TIMEOUT_MS: number = 5000;

export const BAIDU_PLACE_SEARCH_BASE_URL: string = 'https://api.map.baidu.com/place/v2/search';

const DEFAULT_PAGE: number = 1;
const DEFAULT_PAGE_SIZE: number = 6;
const DEFAULT_NEARBY_RADIUS_METERS: number = 5000;
const DEFAULT_QUERY: string = '景点';
const BAIDU_SCOPE_DETAIL: number = 2;

/** 响应结构非法（非对象/缺少 status/status 非数字）的内部错误码。 */
export const DISCOVER_API_ERROR_INVALID_RESPONSE: number = -1;
/** 请求参数非法（空 AK/缺坐标/缺城市/分页非法）的内部错误码。 */
export const DISCOVER_API_ERROR_INVALID_REQUEST: number = -2;

export type DiscoverApiColumn = 'nearby' | 'city_hot';

export interface DiscoverApiRequest {
  column: DiscoverApiColumn;
  /** nearby 必填，BD-09 纬度 */
  latitude?: number;
  /** nearby 必填，BD-09 经度 */
  longitude?: number;
  /** city_hot 城市名 */
  region?: string;
  /** 对应百度 page_num，默认 1 */
  page?: number;
  /** 对应百度 page_size，默认 6 */
  pageSize?: number;
}

export interface DiscoverApiResult {
  items: DiscoverPlaceDto[];
  hasMore: boolean;
  total: number;
}

/** 百度业务错误/响应错误；code 保留百度原始 status（内部校验错误用负数常量）。 */
export class DiscoverApiError extends Error {
  code: number;

  constructor(code: number, message?: string) {
    super(message !== undefined && message.length > 0 ? message : 'Discover API error (code ' + code.toString() + ')');
    this.name = 'DiscoverApiError';
    this.code = code;
  }
}

function isValidCoordinate(lat: number, lng: number): boolean {
  return Number.isFinite(lat) && Number.isFinite(lng) &&
    lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
}

function resolvePositiveInt(value: number | undefined, fallback: number, fieldName: string): number {
  if (value === undefined) {
    return fallback;
  }
  if (!Number.isFinite(value) || value % 1 !== 0 || value < 1) {
    throw new DiscoverApiError(DISCOVER_API_ERROR_INVALID_REQUEST, 'Invalid ' + fieldName);
  }
  return value;
}

/**
 * 构造百度 Place API 2.0 请求 URL（不发起网络请求）。
 * AK 由调用方传入，不硬编码；空 AK 抛 DiscoverApiError。
 */
export function buildBaiduPlaceUrl(request: DiscoverApiRequest, ak: string): string {
  if (typeof ak !== 'string' || ak.trim().length === 0) {
    throw new DiscoverApiError(DISCOVER_API_ERROR_INVALID_REQUEST, 'Missing Baidu AK');
  }
  const page: number = resolvePositiveInt(request.page, DEFAULT_PAGE, 'page');
  const pageSize: number = resolvePositiveInt(request.pageSize, DEFAULT_PAGE_SIZE, 'pageSize');

  let params: string = 'query=' + encodeURIComponent(DEFAULT_QUERY);
  if (request.column === 'nearby') {
    const latitude: number | undefined = request.latitude;
    const longitude: number | undefined = request.longitude;
    if (latitude === undefined || longitude === undefined || !isValidCoordinate(latitude, longitude)) {
      throw new DiscoverApiError(DISCOVER_API_ERROR_INVALID_REQUEST, 'Invalid nearby coordinates');
    }
    params += '&location=' + latitude.toString() + ',' + longitude.toString();
    params += '&radius=' + DEFAULT_NEARBY_RADIUS_METERS.toString();
  } else if (request.column === 'city_hot') {
    const region: string | undefined = request.region;
    if (region === undefined || region.trim().length === 0) {
      throw new DiscoverApiError(DISCOVER_API_ERROR_INVALID_REQUEST, 'Missing city region');
    }
    params += '&region=' + encodeURIComponent(region);
  } else {
    throw new DiscoverApiError(DISCOVER_API_ERROR_INVALID_REQUEST, 'Unknown discover column');
  }
  params += '&scope=' + BAIDU_SCOPE_DETAIL.toString();
  params += '&output=json';
  params += '&ak=' + encodeURIComponent(ak);
  params += '&page_num=' + page.toString();
  params += '&page_size=' + pageSize.toString();
  return BAIDU_PLACE_SEARCH_BASE_URL + '?' + params;
}

const BAIDU_STATIC_IMAGE_BASE_URL: string = 'https://api.map.baidu.com/staticimage/v2';
const STATIC_MAP_WIDTH: number = 512;
const STATIC_MAP_HEIGHT: number = 288;
const STATIC_MAP_ZOOM: number = 15;
const STATIC_MAP_SCALE: number = 2;

/**
 * 构造百度静态图 URL（纯函数）：center/markers 均为「经度,纬度」（百度顺序），
 * width/height 512x288 且 scale=2 → 1024x576（16:9）。
 * AK 为空/坐标非法时返回空串；调用方不得记录 AK 或完整 URL。
 */
export function buildStaticMapImageUrl(ak: string, latitude: number, longitude: number): string {
  if (typeof ak !== 'string' || ak.trim().length === 0) {
    return '';
  }
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude) ||
    latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    return '';
  }
  const center: string = longitude.toString() + ',' + latitude.toString();
  let params: string = 'ak=' + encodeURIComponent(ak.trim());
  params += '&center=' + encodeURIComponent(center);
  params += '&width=' + STATIC_MAP_WIDTH.toString();
  params += '&height=' + STATIC_MAP_HEIGHT.toString();
  params += '&zoom=' + STATIC_MAP_ZOOM.toString();
  params += '&scale=' + STATIC_MAP_SCALE.toString();
  params += '&markers=' + encodeURIComponent(center);
  return BAIDU_STATIC_IMAGE_BASE_URL + '?' + params;
}

function containsAny(text: string, keywords: string[]): boolean {
  for (let i = 0; i < keywords.length; i++) {
    if (text.indexOf(keywords[i]) >= 0) {
      return true;
    }
  }
  return false;
}

/** 百度 tag/type 关键词 → 项目五类；未知回退 park（§7.3 已确认）。 */
export function mapBaiduCategory(tag?: string, type?: string): DiscoverCategory {
  const source: string = (tag !== undefined ? tag : '') + ' ' + (type !== undefined ? type : '');
  if (containsAny(source, ['美食', '餐饮', '餐厅', '小吃', '饭店', '咖啡'])) {
    return 'food';
  }
  if (containsAny(source, ['博物馆', '展览', '科技馆', '图书馆', '文化'])) {
    return 'museum';
  }
  if (containsAny(source, ['地标', '大厦', '建筑', '遗址'])) {
    return 'landmark';
  }
  if (containsAny(source, ['景区', '风景', '景点', '旅游'])) {
    return 'scenic';
  }
  if (containsAny(source, ['公园', '绿地', '广场'])) {
    return 'park';
  }
  return 'park';
}

function readString(record: Record<string, Object>, key: string): string | undefined {
  const value: Object | undefined = record[key];
  if (typeof value === 'string') {
    return value as string;
  }
  return undefined;
}

function isObjectRecord(value: Object | undefined): boolean {
  return value !== undefined && value !== null && typeof value === 'object' && !Array.isArray(value);
}

function parseOverallRating(value: Object | undefined): number | undefined {
  if (typeof value === 'number') {
    const numeric: number = value as number;
    return Number.isFinite(numeric) ? numeric : undefined;
  }
  if (typeof value === 'string') {
    const text: string = (value as string).trim();
    if (text.length === 0) {
      return undefined;
    }
    const numeric: number = Number(text);
    return Number.isFinite(numeric) ? numeric : undefined;
  }
  return undefined;
}

function mapPlace(record: Record<string, Object>): DiscoverPlaceDto {
  const uid: string | undefined = readString(record, 'uid');
  const name: string | undefined = readString(record, 'name');
  const address: string | undefined = readString(record, 'address');
  let tag: string | undefined = undefined;
  let typeText: string | undefined = undefined;
  let distanceMeters: number | undefined = undefined;
  let rating: number | undefined = undefined;
  let latitude: number | undefined = undefined;
  let longitude: number | undefined = undefined;

  // 百度顶层 location（BD-09 坐标）：仅当 lat/lng 均为有限数字时采用。
  const locationValue: Object | undefined = record['location'];
  if (isObjectRecord(locationValue)) {
    const location: Record<string, Object> = locationValue as Record<string, Object>;
    const latValue: Object | undefined = location['lat'];
    const lngValue: Object | undefined = location['lng'];
    if (typeof latValue === 'number' && Number.isFinite(latValue as number) &&
      typeof lngValue === 'number' && Number.isFinite(lngValue as number)) {
      latitude = latValue as number;
      longitude = lngValue as number;
    }
  }

  const detailValue: Object | undefined = record['detail_info'];
  if (isObjectRecord(detailValue)) {
    const detail: Record<string, Object> = detailValue as Record<string, Object>;
    tag = readString(detail, 'tag');
    const typeValue: Object | undefined = detail['type'];
    if (typeof typeValue === 'string') {
      typeText = typeValue as string;
    } else if (typeof typeValue === 'number') {
      typeText = (typeValue as number).toString();
    }
    const distanceValue: Object | undefined = detail['distance'];
    if (typeof distanceValue === 'number' && Number.isFinite(distanceValue as number)) {
      distanceMeters = distanceValue as number;
    }
    rating = parseOverallRating(detail['overall_rating']);
  }

  let summary: string | undefined = undefined;
  if (tag !== undefined && tag.length > 0) {
    summary = tag;
  } else if (address !== undefined && address.length > 0) {
    summary = address;
  }

  const dto: DiscoverPlaceDto = {
    id: uid !== undefined ? uid : '',
    name: name !== undefined ? name : '',
    category: mapBaiduCategory(tag, typeText)
  };
  if (summary !== undefined) {
    dto.summary = summary;
  }
  if (distanceMeters !== undefined) {
    dto.distanceMeters = distanceMeters;
  }
  if (rating !== undefined) {
    dto.rating = rating;
  }
  if (latitude !== undefined && longitude !== undefined) {
    dto.latitude = latitude;
    dto.longitude = longitude;
  }
  return dto;
}

/**
 * 解析百度响应 JSON 为统一结果；非法响应或 status !== 0 抛 DiscoverApiError。
 * 错误 message 只包含固定描述/状态码，不拼接 AK、URL 或响应中的敏感文本。
 * page/pageSize 用于计算 hasMore，缺省按 1/6。
 */
export function parseBaiduPlaceResponse(json: Object, page?: number, pageSize?: number): DiscoverApiResult {
  if (json === null || json === undefined || typeof json !== 'object' || Array.isArray(json)) {
    throw new DiscoverApiError(DISCOVER_API_ERROR_INVALID_RESPONSE, 'Invalid Baidu Place API response');
  }
  const root: Record<string, Object> = json as Record<string, Object>;
  const statusValue: Object | undefined = root['status'];
  if (typeof statusValue !== 'number' || statusValue !== 0) {
    const code: number = typeof statusValue === 'number' ? statusValue as number : DISCOVER_API_ERROR_INVALID_RESPONSE;
    throw new DiscoverApiError(code, 'Baidu Place API error (status ' + code.toString() + ')');
  }

  const resultsValue: Object | undefined = root['results'];
  if (!Array.isArray(resultsValue)) {
    return { items: [], hasMore: false, total: 0 };
  }
  const results: Object[] = resultsValue as Object[];
  if (results.length === 0) {
    return { items: [], hasMore: false, total: 0 };
  }

  let total: number = 0;
  const totalValue: Object | undefined = root['total'];
  if (typeof totalValue === 'number' && Number.isFinite(totalValue as number) && (totalValue as number) > 0) {
    total = Math.floor(totalValue as number);
  }

  const items: DiscoverPlaceDto[] = [];
  for (let i = 0; i < results.length; i++) {
    const itemValue: Object = results[i];
    if (!isObjectRecord(itemValue)) {
      continue;
    }
    items.push(mapPlace(itemValue as Record<string, Object>));
  }

  const safePage: number = page !== undefined && Number.isFinite(page) && page >= 1 ? Math.floor(page) : DEFAULT_PAGE;
  const safePageSize: number = pageSize !== undefined && Number.isFinite(pageSize) && pageSize >= 1 ?
    Math.floor(pageSize) : DEFAULT_PAGE_SIZE;
  const hasMore: boolean = total > (safePage - 1) * safePageSize + results.length;
  return { items: items, hasMore: hasMore, total: total };
}

/** 网络请求：构造 URL → HttpClient.requestJson → 解析。不记录/输出 AK 与完整 URL。 */
export async function fetchDiscoverPlaces(request: DiscoverApiRequest, ak: string): Promise<DiscoverApiResult> {
  const started: number = Date.now();
  const url: string = buildBaiduPlaceUrl(request, ak);
  const page: number = request.page !== undefined ? request.page : DEFAULT_PAGE;
  const pageSize: number = request.pageSize !== undefined ? request.pageSize : DEFAULT_PAGE_SIZE;
  let response: HttpJsonResponse;
  try {
    response = await requestJson(url, {
      connectTimeout: PLACE_CONNECT_TIMEOUT_MS,
      readTimeout: PLACE_READ_TIMEOUT_MS
    });
  } catch (err) {
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=place result=http_error totalMs=%{public}d', Date.now() - started);
    const error: Error = err as Error;
    throw error;
  }
  const httpDone: number = Date.now();
  if (response.json === null) {
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=place result=invalid httpMs=%{public}d totalMs=%{public}d',
      httpDone - started, Date.now() - started);
    throw new DiscoverApiError(DISCOVER_API_ERROR_INVALID_RESPONSE, 'Invalid Baidu Place API response');
  }
  const result: DiscoverApiResult = parseBaiduPlaceResponse(response.json, page, pageSize);
  hilog.info(LOG_DOMAIN, PERF_TAG, 'step=place result=ok httpMs=%{public}d parseMs=%{public}d totalMs=%{public}d items=%{public}d',
    httpDone - started, Date.now() - httpDone, Date.now() - started, result.items.length);
  return result;
}
