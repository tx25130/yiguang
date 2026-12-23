import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { geoLocationManager } from '@kit.LocationKit';
import { GeoPoint, wgs84ToBd09 } from './CoordinateTransform';

const LOG_DOMAIN: number = 0x0000;
const PERF_TAG: string = 'DiscoverPerf';
const LOCATION_PERMISSIONS: Permissions[] = [
  'ohos.permission.APPROXIMATELY_LOCATION',
  'ohos.permission.LOCATION'
];
const LOCATION_TIMEOUT_MS: number = 3000;
// 内存坐标缓存新鲜期：期内复用同一次定位结果，避免同进程多次定位。
const COORDINATE_CACHE_TTL_MS: number = 2 * 60 * 1000;
// 系统最后已知定位的最大可接受年龄，超龄视为不可用。
const LAST_LOCATION_MAX_AGE_MS: number = 10 * 60 * 1000;

let cachedCoordinates: GeoPoint | null = null;
let cachedCoordinatesAt: number = 0;
// 并发调用共享同一次定位（发现页「附近」与「本城热门」同时加载时只定位一次）。
let pendingCoordinates: Promise<GeoPoint | null> | null = null;

// 本任务内只用内存标记：进入发现页首次需要附近数据时申请一次，拒绝后不再反复弹窗。
let permissionRequested: boolean = false;
let permissionGranted: boolean = false;
// 并发调用共享同一次权限申请（发现页两栏同时加载时，后调用方不会误读初始 false）。
let permissionRequest: Promise<boolean> | null = null;

async function performPermissionRequest(context: common.Context): Promise<boolean> {
  const started: number = Date.now();
  let granted: boolean = false;
  try {
    const manager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    const result = await manager.requestPermissionsFromUser(context, LOCATION_PERMISSIONS);
    const authResults: number[] = result.authResults;
    granted = authResults.length > 0 && authResults[0] === 0;
  } catch {
    granted = false;
  }
  permissionGranted = granted;
  hilog.info(LOG_DOMAIN, PERF_TAG, 'step=permission ms=%{public}d granted=%{public}d',
    Date.now() - started, granted ? 1 : 0);
  return granted;
}

/**
 * 申请定位权限（近似 + 精确）；近似权限被授予即可用。
 * 会话内只弹窗一次，之后返回缓存结果，避免循环权限弹窗；并发调用复用同一次申请。
 */
export async function requestLocationPermissions(context: common.Context): Promise<boolean> {
  if (permissionRequested) {
    if (permissionRequest !== null) {
      return permissionRequest;
    }
    return permissionGranted;
  }
  permissionRequested = true;
  const pending: Promise<boolean> = performPermissionRequest(context);
  permissionRequest = pending;
  try {
    return await pending;
  } finally {
    if (permissionRequest === pending) {
      permissionRequest = null;
    }
  }
}

/** 检查系统定位开关是否开启；异常按关闭处理。 */
export function checkLocationEnabled(): boolean {
  try {
    return geoLocationManager.isLocationEnabled();
  } catch {
    return false;
  }
}

function isValidCoordinate(point: GeoPoint): boolean {
  return typeof point.latitude === 'number' && typeof point.longitude === 'number' &&
    Number.isFinite(point.latitude) && Number.isFinite(point.longitude) &&
    point.latitude >= -90 && point.latitude <= 90 &&
    point.longitude >= -180 && point.longitude <= 180;
}

function toBd09Point(latitude: number, longitude: number): GeoPoint | null {
  const wgsPoint: GeoPoint = { latitude: latitude, longitude: longitude };
  if (!isValidCoordinate(wgsPoint)) {
    return null;
  }
  const bdPoint: GeoPoint = wgs84ToBd09(wgsPoint.latitude, wgsPoint.longitude);
  return isValidCoordinate(bdPoint) ? bdPoint : null;
}

/** 系统最后已知定位是否足够新（timeStamp 为 UTC，兼容秒/毫秒两种量级）。 */
function isLastLocationFresh(location: geoLocationManager.Location, now: number): boolean {
  const ts: number = typeof location.timeStamp === 'number' ? location.timeStamp : 0;
  if (!Number.isFinite(ts) || ts <= 0) {
    return false;
  }
  const tsMs: number = ts < 1000000000000 ? ts * 1000 : ts;
  const age: number = now - tsMs;
  return age >= 0 && age <= LAST_LOCATION_MAX_AGE_MS;
}

/** 实际取定位：权限/开关检查 → 优先系统最后已知（够新）→ 否则低功耗优先快速定位。 */
async function fetchCoordinates(context: common.Context): Promise<GeoPoint | null> {
  const started: number = Date.now();
  const granted: boolean = await requestLocationPermissions(context);
  const permDone: number = Date.now();
  if (!granted) {
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=location source=none result=denied permMs=%{public}d totalMs=%{public}d',
      permDone - started, Date.now() - started);
    return null;
  }
  if (!checkLocationEnabled()) {
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=location source=none result=disabled permMs=%{public}d totalMs=%{public}d',
      permDone - started, Date.now() - started);
    return null;
  }
  // 先试系统最后已知定位（同步、即时返回）；有且足够新则直接可用。
  const lastStart: number = Date.now();
  try {
    const last: geoLocationManager.Location = geoLocationManager.getLastLocation();
    if (isLastLocationFresh(last, lastStart)) {
      const lastPoint: GeoPoint | null = toBd09Point(last.latitude, last.longitude);
      if (lastPoint !== null) {
        hilog.info(LOG_DOMAIN, PERF_TAG,
          'step=location source=last result=ok permMs=%{public}d locateMs=%{public}d totalMs=%{public}d',
          permDone - started, Date.now() - lastStart, Date.now() - started);
        return lastPoint;
      }
    }
  } catch {
    // 无最后已知定位/不支持：继续走实时定位。
  }
  const locateStart: number = Date.now();
  try {
    const request: geoLocationManager.SingleLocationRequest = {
      locatingPriority: geoLocationManager.LocatingPriority.PRIORITY_LOCATING_SPEED,
      locatingTimeoutMs: LOCATION_TIMEOUT_MS
    };
    const location: geoLocationManager.Location = await geoLocationManager.getCurrentLocation(request);
    const point: GeoPoint | null = toBd09Point(location.latitude, location.longitude);
    hilog.info(LOG_DOMAIN, PERF_TAG,
      'step=location source=current result=%{public}s permMs=%{public}d locateMs=%{public}d totalMs=%{public}d',
      point !== null ? 'ok' : 'invalid', permDone - started, Date.now() - locateStart, Date.now() - started);
    return point;
  } catch {
    hilog.info(LOG_DOMAIN, PERF_TAG,
      'step=location source=current result=error permMs=%{public}d locateMs=%{public}d totalMs=%{public}d',
      permDone - started, Date.now() - locateStart, Date.now() - started);
    return null;
  }
}

/**
 * 获取当前定位并转换为百度 BD-09 坐标。
 * 优先复用内存缓存（TTL 内）与并发中的同一次定位；失败/拒绝/超时均返回 null，
 * 不抛错、不记录坐标，失败结果不缓存。
 */
export async function getNearbyCoordinates(context: common.Context): Promise<GeoPoint | null> {
  const now: number = Date.now();
  if (cachedCoordinates !== null && now - cachedCoordinatesAt <= COORDINATE_CACHE_TTL_MS) {
    hilog.info(LOG_DOMAIN, PERF_TAG, 'step=location source=memory result=ok ms=0');
    return cachedCoordinates;
  }
  if (pendingCoordinates !== null) {
    return pendingCoordinates;
  }
  const pending: Promise<GeoPoint | null> = fetchCoordinates(context);
  pendingCoordinates = pending;
  try {
    const point: GeoPoint | null = await pending;
    if (point !== null) {
      cachedCoordinates = point;
      cachedCoordinatesAt = Date.now();
    }
    return point;
  } finally {
    if (pendingCoordinates === pending) {
      pendingCoordinates = null;
    }
  }
}
