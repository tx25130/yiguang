/**
 * 坐标转换纯函数：WGS-84 → GCJ-02 → BD-09。
 * 非法输入（非有限数/超范围）原值返回，不抛错、不崩溃；调用方可通过数值范围自行判断无效。
 */

export interface GeoPoint {
  latitude: number;
  longitude: number;
}

const PI: number = Math.PI;
const GCJ_A: number = 6378245.0;
const GCJ_EE: number = 0.00669342162296594323;
const BD_X_PI: number = Math.PI * 3000.0 / 180.0;

function isValidCoordinate(lat: number, lng: number): boolean {
  return typeof lat === 'number' && typeof lng === 'number' &&
    Number.isFinite(lat) && Number.isFinite(lng) &&
    lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
}

function outOfChina(lat: number, lng: number): boolean {
  return lng < 72.004 || lng > 137.8347 || lat < 0.8293 || lat > 55.8271;
}

function transformLat(x: number, y: number): number {
  let ret: number = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * Math.sqrt(Math.abs(x));
  ret += (20.0 * Math.sin(6.0 * x * PI) + 20.0 * Math.sin(2.0 * x * PI)) * 2.0 / 3.0;
  ret += (20.0 * Math.sin(y * PI) + 40.0 * Math.sin(y / 3.0 * PI)) * 2.0 / 3.0;
  ret += (160.0 * Math.sin(y / 12.0 * PI) + 320.0 * Math.sin(y * PI / 30.0)) * 2.0 / 3.0;
  return ret;
}

function transformLng(x: number, y: number): number {
  let ret: number = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * Math.sqrt(Math.abs(x));
  ret += (20.0 * Math.sin(6.0 * x * PI) + 20.0 * Math.sin(2.0 * x * PI)) * 2.0 / 3.0;
  ret += (20.0 * Math.sin(x * PI) + 40.0 * Math.sin(x / 3.0 * PI)) * 2.0 / 3.0;
  ret += (150.0 * Math.sin(x / 12.0 * PI) + 300.0 * Math.sin(x / 30.0 * PI)) * 2.0 / 3.0;
  return ret;
}

function wgs84ToGcj02(lat: number, lng: number): GeoPoint {
  if (outOfChina(lat, lng)) {
    return { latitude: lat, longitude: lng };
  }
  let dLat: number = transformLat(lng - 105.0, lat - 35.0);
  let dLng: number = transformLng(lng - 105.0, lat - 35.0);
  const radLat: number = lat / 180.0 * PI;
  let magic: number = Math.sin(radLat);
  magic = 1 - GCJ_EE * magic * magic;
  const sqrtMagic: number = Math.sqrt(magic);
  dLat = (dLat * 180.0) / ((GCJ_A * (1 - GCJ_EE)) / (magic * sqrtMagic) * PI);
  dLng = (dLng * 180.0) / (GCJ_A / sqrtMagic * Math.cos(radLat) * PI);
  return { latitude: lat + dLat, longitude: lng + dLng };
}

function gcj02ToBd09(lat: number, lng: number): GeoPoint {
  const z: number = Math.sqrt(lng * lng + lat * lat) + 0.00002 * Math.sin(lat * BD_X_PI);
  const theta: number = Math.atan2(lat, lng) + 0.000003 * Math.cos(lng * BD_X_PI);
  return {
    latitude: z * Math.sin(theta) + 0.006,
    longitude: z * Math.cos(theta) + 0.0065
  };
}

/** WGS-84 → BD-09（先 GCJ-02 再 BD-09，纯函数，可单测）。非法输入原值返回。 */
export function wgs84ToBd09(lat: number, lng: number): GeoPoint {
  if (!isValidCoordinate(lat, lng)) {
    return { latitude: lat, longitude: lng };
  }
  const gcj: GeoPoint = wgs84ToGcj02(lat, lng);
  return gcj02ToBd09(gcj.latitude, gcj.longitude);
}
