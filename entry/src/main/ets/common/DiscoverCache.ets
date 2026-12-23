import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { DiscoverCategory } from './DiscoverPlaces';
import { DiscoverPlaceDto } from './DiscoverDto';

const PREF_NAME: string = 'discover_cache';
const KEY_PLACES_PREFIX: string = 'places_v1_';
const KEY_CITY: string = 'city_v1';

/** 发现页结果缓存新鲜期：期内直接用缓存不自动刷新，过期则先展示缓存再后台刷新。 */
export const DISCOVER_CACHE_TTL_MS: number = 5 * 60 * 1000;
/** 逆地理编码所得城市的缓存新鲜期。 */
export const DISCOVER_CITY_CACHE_TTL_MS: number = 30 * 60 * 1000;

export interface DiscoverCachedPlaces {
  items: DiscoverPlaceDto[];
  savedAt: number;
}

export interface DiscoverCachedCity {
  city: string;
  savedAt: number;
}

function isObjectRecord(value: Object | null | undefined): boolean {
  return value !== undefined && value !== null && typeof value === 'object' && !Array.isArray(value);
}

function readString(record: Record<string, Object>, key: string): string | undefined {
  const value: Object | undefined = record[key];
  if (typeof value === 'string') {
    return value as string;
  }
  return undefined;
}

function readFiniteNumber(record: Record<string, Object>, key: string): number | undefined {
  const value: Object | undefined = record[key];
  if (typeof value === 'number' && Number.isFinite(value as number)) {
    return value as number;
  }
  return undefined;
}

function isDiscoverCategory(value: string): boolean {
  return value === 'park' || value === 'museum' || value === 'landmark' ||
    value === 'scenic' || value === 'food';
}

function parseDto(value: Object): DiscoverPlaceDto | null {
  if (!isObjectRecord(value)) {
    return null;
  }
  const record: Record<string, Object> = value as Record<string, Object>;
  const id: string | undefined = readString(record, 'id');
  const name: string | undefined = readString(record, 'name');
  const categoryText: string | undefined = readString(record, 'category');
  if (id === undefined || id.length === 0 || name === undefined || name.length === 0 ||
    categoryText === undefined || !isDiscoverCategory(categoryText)) {
    return null;
  }
  const dto: DiscoverPlaceDto = {
    id: id,
    name: name,
    category: categoryText as DiscoverCategory
  };
  const summary: string | undefined = readString(record, 'summary');
  if (summary !== undefined) {
    dto.summary = summary;
  }
  const distanceMeters: number | undefined = readFiniteNumber(record, 'distanceMeters');
  if (distanceMeters !== undefined) {
    dto.distanceMeters = distanceMeters;
  }
  const rating: number | undefined = readFiniteNumber(record, 'rating');
  if (rating !== undefined) {
    dto.rating = rating;
  }
  const hotRank: number | undefined = readFiniteNumber(record, 'hotRank');
  if (hotRank !== undefined && Number.isInteger(hotRank) && hotRank >= 1) {
    dto.hotRank = hotRank;
  }
  const imageUrl: string | undefined = readString(record, 'imageUrl');
  if (imageUrl !== undefined && imageUrl.length > 0) {
    dto.imageUrl = imageUrl;
  }
  const latitude: number | undefined = readFiniteNumber(record, 'latitude');
  if (latitude !== undefined) {
    dto.latitude = latitude;
  }
  const longitude: number | undefined = readFiniteNumber(record, 'longitude');
  if (longitude !== undefined) {
    dto.longitude = longitude;
  }
  return dto;
}

/** 解析缓存的栏目 JSON（纯函数）；非法 JSON/字段类型不符返回 null，非法条目跳过。 */
export function parseCachedPlaces(text: string): DiscoverCachedPlaces | null {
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
  const savedAtValue: Object | undefined = root['savedAt'];
  if (typeof savedAtValue !== 'number' || !Number.isFinite(savedAtValue as number) ||
    (savedAtValue as number) <= 0) {
    return null;
  }
  const itemsValue: Object | undefined = root['items'];
  if (!Array.isArray(itemsValue)) {
    return null;
  }
  const rawItems: Object[] = itemsValue as Object[];
  const items: DiscoverPlaceDto[] = [];
  for (let i = 0; i < rawItems.length; i++) {
    const dto: DiscoverPlaceDto | null = parseDto(rawItems[i]);
    if (dto !== null) {
      items.push(dto);
    }
  }
  return { items: items, savedAt: savedAtValue as number };
}

/** 解析缓存的城市 JSON（纯函数）；非法返回 null。 */
export function parseCachedCity(text: string): DiscoverCachedCity | null {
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
  const savedAtValue: Object | undefined = root['savedAt'];
  if (typeof savedAtValue !== 'number' || !Number.isFinite(savedAtValue as number) ||
    (savedAtValue as number) <= 0) {
    return null;
  }
  const cityValue: string | undefined = readString(root, 'city');
  if (cityValue === undefined) {
    return null;
  }
  const city: string = cityValue.trim();
  if (city.length === 0) {
    return null;
  }
  return { city: city, savedAt: savedAtValue as number };
}

/** savedAt 是否仍在 TTL 内（纯函数；未来时间戳视为无效）。 */
export function isDiscoverCacheFresh(savedAt: number, ttlMs: number, now: number = Date.now()): boolean {
  if (!Number.isFinite(savedAt) || savedAt <= 0 || !Number.isFinite(ttlMs) || ttlMs < 0) {
    return false;
  }
  const age: number = now - savedAt;
  return age >= 0 && age <= ttlMs;
}

/** 读取某栏已缓存的地点 DTO；无缓存/解析失败返回 null。 */
export function loadCachedPlaces(context: common.Context, columnIndex: number): DiscoverCachedPlaces | null {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored: preferences.ValueType = pref.getSync(KEY_PLACES_PREFIX + columnIndex.toString(), '');
    if (typeof stored !== 'string' || stored.length === 0) {
      return null;
    }
    return parseCachedPlaces(stored);
  } catch {
    return null;
  }
}

/** 写入某栏地点 DTO 缓存（仅保存远程成功结果；写入失败不影响展示）。 */
export function saveCachedPlaces(context: common.Context, columnIndex: number, items: DiscoverPlaceDto[]): void {
  try {
    const entry: DiscoverCachedPlaces = { items: items, savedAt: Date.now() };
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_PLACES_PREFIX + columnIndex.toString(), JSON.stringify(entry));
    pref.flush();
  } catch {
    // 缓存写入失败不影响本次展示，下次重新请求。
  }
}

/** 读取已缓存的城市；无缓存/解析失败返回 null。 */
export function loadCachedCity(context: common.Context): DiscoverCachedCity | null {
  try {
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored: preferences.ValueType = pref.getSync(KEY_CITY, '');
    if (typeof stored !== 'string' || stored.length === 0) {
      return null;
    }
    return parseCachedCity(stored);
  } catch {
    return null;
  }
}

/** 写入逆地理编码所得城市缓存。 */
export function saveCachedCity(context: common.Context, city: string): void {
  const trimmed: string = city.trim();
  if (trimmed.length === 0) {
    return;
  }
  try {
    const entry: DiscoverCachedCity = { city: trimmed, savedAt: Date.now() };
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_CITY, JSON.stringify(entry));
    pref.flush();
  } catch {
    // 缓存写入失败不影响本次展示。
  }
}
