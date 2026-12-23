import { common, abilityAccessCtrl, Permissions, PermissionRequestResult } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { preferences } from '@kit.ArkData';

export interface TravelPhoto {
  id: string;
  path: string;
  takenDate: string;
  place: string;
  theme: string;
}

/**
 * 旅行影像库的统一分组结构（时间/地点/主题三个维度共用）。
 * basisId / showBasisHeader 仅「主题」维度使用：标记所属分组依据以及是否渲染依据分区标题。
 */
export interface PhotoGroup {
  name: string;
  photos: TravelPhoto[];
  basisId: string;
  showBasisHeader: boolean;
}

const PREF_NAME: string = 'my_app_settings';
const INDEX_KEY: string = 'travelLibraryIndex';
const DIR_NAME: string = 'travel_photos';
const MEDIA_LOCATION: Permissions = 'ohos.permission.MEDIA_LOCATION';
const UNKNOWN_DATE: string = '未知日期';
const UNKNOWN_PLACE: string = '未标注地点';

export function formatDateSec(sec: number): string {
  const date: Date = new Date(sec * 1000);
  if (!Number.isFinite(date.getTime())) {
    return UNKNOWN_DATE;
  }
  const year: string = date.getFullYear().toString().padStart(4, '0');
  const month: string = (date.getMonth() + 1).toString().padStart(2, '0');
  const day: string = date.getDate().toString().padStart(2, '0');
  return year + '-' + month + '-' + day;
}

export function seasonOf(dateStr: string): string {
  const month: number = Number(dateStr.split('-')[1]);
  if (month >= 3 && month <= 5) {
    return '春';
  }
  if (month >= 6 && month <= 8) {
    return '夏';
  }
  if (month >= 9 && month <= 11) {
    return '秋';
  }
  if (month === 12 || month === 1 || month === 2) {
    return '冬';
  }
  return '旅行影像';
}

export async function requestLocationPermission(context: common.UIAbilityContext): Promise<boolean> {
  try {
    const manager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    const result: PermissionRequestResult = await manager.requestPermissionsFromUser(context, [MEDIA_LOCATION]);
    return result.authResults[0] === 0;
  } catch {
    return false;
  }
}

export async function loadPhotos(context: common.UIAbilityContext): Promise<TravelPhoto[]> {
  try {
    const pref: preferences.Preferences = await preferences.getPreferences(context, PREF_NAME);
    const stored: preferences.ValueType = await pref.get(INDEX_KEY, '[]');
    if (typeof stored !== 'string') {
      return [];
    }
    const list: TravelPhoto[] = JSON.parse(stored) as TravelPhoto[];
    if (!Array.isArray(list) || !list.every((photo: TravelPhoto): boolean =>
      photo !== null && typeof photo.id === 'string' && typeof photo.path === 'string' &&
      typeof photo.takenDate === 'string' && typeof photo.place === 'string' && typeof photo.theme === 'string')) {
      return [];
    }
    return list;
  } catch {
    return [];
  }
}

export async function savePhotos(context: common.UIAbilityContext, list: TravelPhoto[]): Promise<void> {
  const pref: preferences.Preferences = await preferences.getPreferences(context, PREF_NAME);
  await pref.put(INDEX_KEY, JSON.stringify(list));
  await pref.flush();
}

function parseGps(value: string): number | null {
  const parts: string[] = value.split(',');
  if (parts.length !== 3) {
    return null;
  }

  const components: number[] = [];
  for (const part of parts) {
    const fraction: string[] = part.trim().split('/');
    if (fraction.length > 2 || fraction[0].trim() === '' ||
      (fraction.length === 2 && fraction[1].trim() === '')) {
      return null;
    }
    const numerator: number = Number(fraction[0]);
    const denominator: number = fraction.length === 2 ? Number(fraction[1]) : 1;
    if (!Number.isFinite(numerator) || numerator < 0 || !Number.isFinite(denominator) || denominator <= 0) {
      return null;
    }
    const component: number = numerator / denominator;
    if (!Number.isFinite(component)) {
      return null;
    }
    components.push(component);
  }
  return components[0] + components[1] / 60 + components[2] / 3600;
}

async function readGpsProperty(source: image.ImageSource, key: image.PropertyKey): Promise<string> {
  try {
    return await source.getImageProperty(key, { index: 0, defaultValue: '' });
  } catch {
    return '';
  }
}

/** 读取 EXIF 拍摄时间（YYYY:MM:DD HH:MM:SS），返回 YYYY-MM-DD；缺失或非法时返回空串。 */
async function readTakenDate(path: string): Promise<string> {
  try {
    const source: image.ImageSource = image.createImageSource(path);
    try {
      const value: string = await readGpsProperty(source, image.PropertyKey.DATE_TIME_ORIGINAL);
      const match: RegExpMatchArray | null = value.trim().match(/^(\d{4}):(\d{2}):(\d{2})/);
      if (match === null) {
        return '';
      }
      return match[1] + '-' + match[2] + '-' + match[3];
    } finally {
      await source.release();
    }
  } catch {
    return '';
  }
}

async function readPlace(path: string): Promise<string> {
  try {
    const source: image.ImageSource = image.createImageSource(path);
    try {
      const latitude: number | null = parseGps(await readGpsProperty(source, image.PropertyKey.GPS_LATITUDE));
      const longitude: number | null = parseGps(await readGpsProperty(source, image.PropertyKey.GPS_LONGITUDE));
      const latRef: string = (await readGpsProperty(source, image.PropertyKey.GPS_LATITUDE_REF)).trim().toUpperCase();
      const lonRef: string = (await readGpsProperty(source, image.PropertyKey.GPS_LONGITUDE_REF)).trim().toUpperCase();
      if (latitude === null || longitude === null || latitude > 90 || longitude > 180) {
        return UNKNOWN_PLACE;
      }
      const signedLatitude: number = latRef === 'S' || latRef === '83' ? -latitude : latitude;
      const signedLongitude: number = lonRef === 'W' || lonRef === '87' ? -longitude : longitude;
      return signedLatitude.toFixed(3) + ',' + signedLongitude.toFixed(3);
    } finally {
      await source.release();
    }
  } catch {
    return UNKNOWN_PLACE;
  }
}

export async function importFromUris(context: common.UIAbilityContext, uris: string[]): Promise<TravelPhoto[]> {
  const dir: string = context.filesDir + '/' + DIR_NAME;
  if (!fileIo.accessSync(dir)) {
    fileIo.mkdirSync(dir, true);
  }

  const photos: TravelPhoto[] = [];
  for (let idx: number = 0; idx < uris.length; idx++) {
    const uri: string = uris[idx];
    const uriPath: string = uri.split('?')[0];
    const dot: number = uriPath.lastIndexOf('.');
    const suffix: string = dot > uriPath.lastIndexOf('/') ? uriPath.slice(dot + 1) : '';
    const ext: string = /^[a-zA-Z0-9]+$/.test(suffix) ? suffix : 'jpg';
    const id: string = Date.now().toString() + '_' + idx;
    const dest: string = dir + '/' + id + '.' + ext;
    try {
      const src: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      try {
        fileIo.copyFileSync(src.fd, dest);
      } finally {
        fileIo.closeSync(src);
      }
    } catch {
      try {
        if (fileIo.accessSync(dest)) {
          fileIo.unlinkSync(dest);
        }
      } catch {
        // Continue importing the remaining photos if cleanup fails.
      }
      continue;
    }

    let takenDate: string = await readTakenDate(dest);
    if (takenDate === '') {
      try {
        takenDate = formatDateSec(fileIo.statSync(dest).mtime);
      } catch {
        takenDate = UNKNOWN_DATE;
      }
    }
    const place: string = await readPlace(dest);
    const theme: string = seasonOf(takenDate);
    photos.push({ id, path: dest, takenDate, place, theme });
  }
  return photos;
}
